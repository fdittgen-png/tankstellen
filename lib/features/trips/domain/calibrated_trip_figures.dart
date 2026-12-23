// Copyright (c) 2026 Florian DITTGEN
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/foundation.dart';

import '../../../core/domain/fuzzy_trip_rules.dart';
import '../../../core/domain/pump_gain_resolution.dart';
import '../../../core/domain/vehicle_profile.dart';
import 'fuzzy_consumption/fuzzy_consumption_engine.dart';
import 'fuzzy_consumption/fuzzy_regime_shares.dart';
import 'fuzzy_consumption/fuzzy_rule_fitter.dart';
import 'trip_fuel_source.dart';
import 'trip_summary.dart';

/// A trip's fuel figures re-expressed at the vehicle's CURRENT pump gain
/// (#3918, Epic #3914) — display only, stored data untouched.
///
/// A recording carries the gain it was integrated with
/// ([TripSummary.pumpGainApplied], null ≡ 1.0). When a later full fill
/// re-anchors the gain, the stored litres are stale by exactly the ratio
/// of the two gains, so:
///
///     shownLitres = storedLitres × gainNow / pumpGainApplied
///
/// When the vehicle's learned fuzzy rules are proven (ADR 0029), their
/// factor for this trip's driving mix takes the place of `gainNow`.
///
/// Only ESTIMATED fuel is eligible ([tripFuelSourceKind] ==
/// [TripFuelSourceKind.estimated]) — ECU-reported fuel was never
/// multiplied by a gain and must never be rescaled. The one helper every
/// surface (trip rows, trip detail, monthly card, tank report) goes
/// through, so they can never disagree on a number.
@immutable
class CalibratedTripFigures {
  const CalibratedTripFigures({
    required this.liters,
    required this.lPer100Km,
    required this.scale,
    required this.reExpressed,
    required this.kind,
    required this.resolution,
    required this.gainApplied,
    this.rulesFactor,
  });

  /// Litres to show (null when the trip has no fuel figure).
  final double? liters;

  /// L/100 km to show (null when the trip has none).
  final double? lPer100Km;

  /// `gainNow / pumpGainApplied` — 1.0 when nothing changed.
  final double scale;

  /// True when the shown figures differ from the stored ones.
  final bool reExpressed;
  final TripFuelSourceKind kind;

  /// The gain the vehicle applies NOW (the one the figures are
  /// expressed at).
  final PumpGainResolution resolution;

  /// The gain the trip was recorded with (null on legacy trips ≡ 1.0).
  final double? gainApplied;

  /// The learned fuzzy rules' factor on the raw estimate for this trip
  /// (ADR 0029); null when the single pump gain is what applies.
  final double? rulesFactor;

  /// The factor on the raw estimate the shown figures are expressed at.
  double get effectiveGain => reExpressed
      ? (rulesFactor ?? resolution.gain)
      : (gainApplied ?? 1.0);

  /// Whether the shown figures carry any pump calibration at all — a
  /// non-unity gain either recorded in or re-expressed to.
  bool get calibrated =>
      kind == TripFuelSourceKind.estimated &&
      ((gainApplied != null && gainApplied != 1.0) || reExpressed);

  /// Signed correction of the shown figures vs the raw estimator, in
  /// percent — the gain the figures are expressed at.
  int get correctionPercent {
    final g = kind == TripFuelSourceKind.estimated ? effectiveGain : 1.0;
    return ((g - 1.0) * 100).round();
  }

  /// Re-express [summary] at [vehicle]'s current gain for the fuel the trip
  /// was recorded on ([TripSummary.pumpGainFuelKey], #4220). [fuelKey]
  /// overrides it (the tank report passes its window's grade). A legacy
  /// trip without a key on a per-fuel vehicle is NOT re-expressed — which
  /// grade it burned is unknown, so the gain it carries stays the honest
  /// figure. A null [vehicle] passes the stored figures through unchanged.
  static CalibratedTripFigures of(
    TripSummary summary,
    VehicleProfile? vehicle, {
    String? fuelKey,
  }) {
    final kind = tripFuelSourceKind(summary);
    final tripFuelKey = fuelKey ?? summary.pumpGainFuelKey;
    final resolution = resolvePumpGain(
      vehicle,
      fuelKey: tripFuelKey ?? pumpGainFuelKeyFor(vehicle),
    );
    final gradeUnknown = tripFuelKey == null &&
        vehicle != null &&
        (vehicle.multiFuelCapable || vehicle.pumpGainByFuel.isNotEmpty);
    final applied = summary.pumpGainApplied;
    final storedLiters = summary.fuelLitersConsumed;
    final storedAvg = summary.avgLPer100Km;
    var scale = 1.0;
    double? rulesFactor;
    if (kind == TripFuelSourceKind.estimated &&
        vehicle != null &&
        !gradeUnknown) {
      final pg = applied ?? 1.0;
      rulesFactor =
          _rulesFactor(summary, vehicle, tripFuelKey, resolution.gain);
      final now = rulesFactor ?? resolution.gain;
      if (pg > 0 && (now - pg).abs() > 1e-6) {
        scale = now / pg;
      }
    }
    final reExpressed = scale != 1.0;
    return CalibratedTripFigures(
      liters: storedLiters == null ? null : storedLiters * scale,
      lPer100Km: storedAvg == null ? null : storedAvg * scale,
      scale: scale,
      reExpressed: reExpressed,
      kind: kind,
      resolution: resolution,
      gainApplied: applied,
      rulesFactor: rulesFactor,
    );
  }

  /// How far the rules may move a trip away from the single gain.
  static const double _maxRulesDeviation = 0.3;

  static double? _rulesFactor(TripSummary summary, VehicleProfile vehicle,
      String? tripFuelKey, double gain) {
    final shares = summary.regimeShares;
    if (shares == null || shares.isEmpty) return null;
    final key = fuzzyRulesKeyFor(vehicle, tripFuelKey);
    final FuzzyTripRules? rules = vehicle.fuzzyTripRules[key];
    if (rules == null ||
        !rules.active ||
        rules.sharesVersion != kFuzzySharesVersion ||
        rules.factors.length != shares.length) {
      return null;
    }
    final factor = FuzzyRuleFitter.ratioOf(rules.factors, shares);
    if (!factor.isFinite) return null;
    return factor
        .clamp(gain * (1 - _maxRulesDeviation), gain * (1 + _maxRulesDeviation))
        .clamp(FuzzyOutputBounds.minMultiplier, FuzzyOutputBounds.maxMultiplier);
  }
}

/// The key [vehicle]'s learned rules for [fuelKey] live under (ADR 0029):
/// per grade on a multi-fuel vehicle, one shared entry otherwise — the same
/// split the pump gain makes. Null when the grade is needed but unknown.
String? fuzzyRulesKeyFor(VehicleProfile vehicle, String? fuelKey) =>
    vehicle.multiFuelCapable
        ? normalizePumpGainFuelKey(fuelKey)
        : kAnyFuelRulesKey;
