// Copyright (c) 2026 Florian DITTGEN
// SPDX-License-Identifier: AGPL-3.0-or-later

import '../../../../core/domain/fuzzy_trip_rules.dart';
import '../../../../core/domain/pump_gain_resolution.dart';
import '../../../../core/domain/vehicle_profile.dart';
import '../../../trips/api.dart';
import '../entities/fill_up.dart';
import 'tank_report.dart';

/// Recorded distance a tank needs, km — `PumpGainLearner`'s own bar.
const double _minRecordedKm = 40;

/// A pump/recorded ratio outside this is a broken figure, not a lesson.
const double _minRatio = 0.5;
const double _maxRatio = 2;

/// The recordings of [period] the fuzzy rules may learn from: real drives
/// whose fuel was estimated from engine data.
Iterable<MapEntry<String, TripSummary>> _estimatedTrips(
  TankPeriod period,
  Map<String, TripSummary> trips,
) sync* {
  for (final id in period.closing.linkedTripIds.toSet()) {
    final t = trips[id];
    if (t == null ||
        t.isVirtual ||
        isEngineOffTransport(t) ||
        tripFuelSourceKind(t) != TripFuelSourceKind.estimated ||
        (t.fuelLitersConsumed ?? 0) <= 0 ||
        t.distanceKm <= 0) {
      continue;
    }
    yield MapEntry(id, t);
  }
}

/// The closed tanks to learn from, oldest first (ADR 0029). A tank opened
/// before [VehicleProfile.fuzzyTripRulesSince] belongs to the car as it was
/// before the driver reset its calibration.
List<TankPeriod> _periods(VehicleProfile vehicle, List<FillUp> fills) {
  final since = vehicle.fuzzyTripRulesSince;
  return [
    for (final p in closedTankPeriods(fills))
      if (!p.hasMixedPhysicalFuel &&
          (since == null || !p.opening.date.isBefore(since)))
        p,
  ];
}

/// Trips in a usable tank that were saved before regime shares existed.
List<String> tripsMissingRegimeShares({
  required VehicleProfile vehicle,
  required List<FillUp> fills,
  required Map<String, TripSummary> trips,
}) =>
    [
      for (final p in _periods(vehicle, fills))
        for (final t in _estimatedTrips(p, trips))
          if (t.value.regimeShares == null) t.key,
    ];

/// Rebuild [vehicle]'s fuzzy rules from its whole history: a pure function,
/// so an edited or deleted fill corrects itself at the next full tank.
///
/// The physical window — pump litres over odometer km — is the truth and is
/// only read here. Comparing per km keeps unrecorded trips from biasing it.
Map<String, FuzzyTripRules> learnFuzzyTripRules({
  required VehicleProfile vehicle,
  required List<FillUp> fills,
  required Map<String, TripSummary> trips,
}) {
  final byKey = <String, List<FuzzyTankEvidence>>{};
  for (final period in _periods(vehicle, fills)) {
    final evidence = _evidenceOf(period, trips);
    final key = fuzzyRulesKeyFor(vehicle, burnedFuelKey(period, trips));
    if (evidence == null || key == null) continue;
    (byKey[key] ??= []).add(evidence);
  }
  return {
    for (final e in byKey.entries) e.key: ?FuzzyRuleFitter.learn(e.value),
  };
}

FuzzyTankEvidence? _evidenceOf(
  TankPeriod period,
  Map<String, TripSummary> trips,
) {
  var km = 0.0, rawLitres = 0.0;
  final litres = List<double>.filled(FuzzyRegime.values.length, 0);
  final fuels = <String>{};
  for (final MapEntry(value: t) in _estimatedTrips(period, trips)) {
    final shares = t.regimeShares;
    if (shares == null || shares.length != litres.length) continue;
    final raw = t.fuelLitersConsumed! / tripPumpGainCarried(t);
    km += t.distanceKm;
    rawLitres += raw;
    for (var i = 0; i < litres.length; i++) {
      litres[i] += raw * shares[i];
    }
    final fuel = normalizePumpGainFuelKey(t.pumpGainFuelKey);
    if (fuel != null) fuels.add(fuel);
  }
  final coverage = (km / period.distanceKm).clamp(0.0, 1.0);
  if (fuels.length > 1 ||
      km < _minRecordedKm ||
      coverage < kTankCalibrationMinCoverage ||
      !(rawLitres > 0)) {
    return null;
  }
  final ratio = period.lPer100Km / (rawLitres / km * 100);
  if (!(ratio >= _minRatio && ratio <= _maxRatio)) return null;
  return FuzzyTankEvidence(
    shares: [for (final l in litres) l / rawLitres],
    pumpRatio: ratio,
    coverage: coverage,
  );
}
