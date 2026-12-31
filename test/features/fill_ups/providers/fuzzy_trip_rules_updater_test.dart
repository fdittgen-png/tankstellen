// Copyright (c) 2026 Florian DITTGEN
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4660 / ADR 0029 — saving a real full tank relearns the vehicle's fuzzy
// rules through the real fill-up list, trip history and profile store, and
// the proven rules reach the figure every trip surface shows.
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:tankstellen/core/data/storage_repository.dart';
import 'package:tankstellen/core/domain/fuel_type.dart';
import 'package:tankstellen/core/domain/fuzzy_trip_rules.dart';
import 'package:tankstellen/core/domain/vehicle_profile.dart';
import 'package:tankstellen/core/storage/storage_providers.dart';
import 'package:tankstellen/features/fill_ups/domain/entities/fill_up.dart';
import 'package:tankstellen/features/fill_ups/domain/services/fuzzy_tank_evidence.dart';
import 'package:tankstellen/features/fill_ups/providers/fuzzy_trip_rules_updater.dart';
import 'package:tankstellen/features/trips/api.dart';
import 'package:tankstellen/features/vehicle/providers/vehicle_providers.dart';

import '../../../helpers/hive_temp_dir.dart';
import '../../../helpers/silence_error_logger.dart';

final _t0 = DateTime.utc(2026, 1, 1, 8);
const _car = VehicleProfile(id: 'car', name: 'Car', pumpGain: 1.05, pumpGainSamples: 3);

/// Motorway km in each tank; the rest of its 500 km is town.
const _motorway = [100, 400, 200, 420, 60, 300, 150, 390, 250, 90];

TripSummary _trip(double km, double litres, List<double>? shares,
        {String? source = 'maf', TripKind kind = TripKind.gpsPlusObd2}) =>
    TripSummary(
      distanceKm: km,
      maxRpm: 3000,
      highRpmSeconds: 0,
      idleSeconds: 0,
      harshBrakes: 0,
      harshAccelerations: 0,
      avgLPer100Km: litres / km * 100,
      fuelLitersConsumed: litres,
      startedAt: _t0,
      dominantFuelSource: source,
      regimeShares: shares,
      kind: kind,
    );

const _town = <double>[0, 1, 0, 0, 0, 0];
const _mway = <double>[0, 0, 0, 1, 0, 0];

/// Truth: the estimate reads 25 % low in town and 15 % high on motorways.
({List<FillUp> fills, Map<String, TripSummary> trips}) _history({
  String? source = 'maf',
  bool withShares = true,
}) {
  final trips = <String, TripSummary>{};
  final fills = <FillUp>[_fill('f0', 0, 10000, 40, const [])];
  for (var i = 0; i < _motorway.length; i++) {
    final m = _motorway[i].toDouble(), t = 500 - m;
    trips['t$i'] = _trip(t, t * .08, withShares ? _town : null, source: source);
    trips['m$i'] = _trip(m, m * .06, withShares ? _mway : null, source: source);
    fills.add(_fill('f${i + 1}', i + 1, 10500.0 + 500 * i,
        t * .08 * 1.25 + m * .06 * .85, ['t$i', 'm$i']));
  }
  return (fills: fills, trips: trips);
}

FillUp _fill(String id, int week, double odo, double litres,
        List<String> trips, {bool full = true}) =>
    FillUp(
      id: id,
      date: _t0.add(Duration(days: 7 * week)),
      vehicleId: 'car',
      odometerKm: odo,
      liters: litres,
      totalCost: litres * 1.7,
      fuelType: FuelType.e10,
      isFullTank: full,
      linkedTripIds: trips,
    );

void main() {
  silenceErrorLoggerSpool();
  group('learnFuzzyTripRules', () {
    test('learns, proves, and moves each trip towards its own truth', () {
      final h = _history();
      final rules =
          learnFuzzyTripRules(vehicle: _car, fills: h.fills, trips: h.trips);
      expect(rules.keys, [kAnyFuelRulesKey]);
      expect(rules.values.single.active, isTrue);

      final car = _car.copyWith(fuzzyTripRules: rules);
      final town = CalibratedTripFigures.of(h.trips['t0']!, car);
      final mway = CalibratedTripFigures.of(h.trips['m0']!, car);
      expect(town.lPer100Km, closeTo(10, 0.5));
      expect(mway.lPer100Km, closeTo(5.1, 0.3));
      expect(town.rulesFactor, isNotNull);
      expect(town.correctionPercent, ((town.effectiveGain - 1) * 100).round());
      expect(tripConsumptionEstimate(h.trips['t0']!, car).pumpGain,
          town.effectiveGain);
    });

    test('unproven rules change no figure', () {
      final h = _history();
      final rules = learnFuzzyTripRules(
          vehicle: _car, fills: h.fills.take(6).toList(), trips: h.trips);
      expect(rules.values.single.active, isFalse);
      final with_ = CalibratedTripFigures.of(
          h.trips['t0']!, _car.copyWith(fuzzyTripRules: rules));
      final without = CalibratedTripFigures.of(h.trips['t0']!, _car);
      expect(with_.lPer100Km, without.lPer100Km);
      expect(with_.rulesFactor, isNull);
    });

    test('measured trips neither teach nor receive', () {
      final h = _history(source: 'pid5E');
      expect(
          learnFuzzyTripRules(vehicle: _car, fills: h.fills, trips: h.trips),
          isEmpty);
      final proven = learnFuzzyTripRules(
          vehicle: _car, fills: _history().fills, trips: _history().trips);
      final car = _car.copyWith(fuzzyTripRules: proven);
      expect(CalibratedTripFigures.of(h.trips['t0']!, car).lPer100Km, 8);
      final gps = _trip(100, 7, _town, source: null, kind: TripKind.gpsOnly);
      expect(CalibratedTripFigures.of(gps, car).scale, 1);
    });

    test('thin coverage teaches nothing', () {
      final h = _history();
      final fills = [
        for (final f in h.fills)
          f.copyWith(odometerKm: 10000 + (f.odometerKm - 10000) * 2),
      ];
      expect(learnFuzzyTripRules(vehicle: _car, fills: fills, trips: h.trips),
          isEmpty);
    });

    test('a reset leaves the tanks before it out', () {
      final h = _history();
      final car = _car.copyWith(
          fuzzyTripRulesSince: _t0.add(const Duration(days: 7 * 7)));
      final rules =
          learnFuzzyTripRules(vehicle: car, fills: h.fills, trips: h.trips);
      expect(rules.values.single.tanks, 3);
    });

    test('a multi-fuel vehicle keeps grades apart', () {
      final h = _history();
      final flex = _car.copyWith(multiFuelCapable: true);
      expect(
          learnFuzzyTripRules(vehicle: flex, fills: h.fills, trips: h.trips)
              .keys,
          ['e10']);
    });
  });

  group('updateFuzzyTripRules', () {
    late Directory dir;
    late Box<String> box;
    late ProviderContainer container;
    late TripHistoryRepository history;

    setUp(() async {
      dir = Directory.systemTemp.createTempSync('fuzzy_rules_');
      Hive.init(dir.path);
      box = await Hive.openBox<String>('trips');
      history = TripHistoryRepository(box: box);
      container = ProviderContainer(overrides: [
        settingsStorageProvider.overrideWithValue(_Settings()),
        tripHistoryRepositoryProvider.overrideWithValue(history),
      ]);
      await container.read(vehicleProfileRepositoryProvider).save(_car);
    });
    tearDown(() async {
      container.dispose();
      await closeHiveAndDeleteTemp(dir);
    });

    final run = FutureProvider.family<void, (FillUp, List<FillUp>)>(
        (ref, a) => updateFuzzyTripRules(ref, a.$1, a.$2));

    VehicleProfile car() =>
        container.read(vehicleProfileRepositoryProvider).getById('car')!;

    Future<void> seed(Map<String, TripSummary> trips) async {
      for (final e in trips.entries) {
        final kmh = e.key.startsWith('m') ? 120.0 : 30.0;
        expect(
            await history.save(TripHistoryEntry(
              id: e.key,
              vehicleId: 'car',
              summary: e.value,
              samples: [
                for (var i = 0; i < 90; i++)
                  TripSample(
                    timestamp: _t0.add(Duration(seconds: i)),
                    speedKmh: kmh,
                    fuelRateLPerHour: 5,
                    fuelSource: 'maf',
                    coolantTempC: 90,
                  ),
              ],
            )),
            isTrue);
      }
    }

    test('stores proven rules on the profile, keeping the pump gain', () async {
      final h = _history(withShares: false);
      await seed(h.trips);
      expect(history.loadSummaries().first.summary.regimeShares, hasLength(6),
          reason: 'stamped at save');
      await container.read(run((h.fills.last, h.fills)).future);
      expect(car().fuzzyTripRules.values.single.active, isTrue);
      expect(car().pumpGain, 1.05);
    });

    test('trips saved before the feature are split once from their samples',
        () async {
      final h = _history(withShares: false);
      await seed(h.trips);
      for (final id in h.trips.keys) {
        final raw = box.get(id)!;
        await box.put(id, raw.replaceFirst(RegExp(r',"fzs":\[[^\]]*\]'), ''));
      }
      expect(history.loadSummaries().every((t) => t.summary.regimeShares == null),
          isTrue);
      await container.read(run((h.fills.last, h.fills)).future);
      expect(car().fuzzyTripRules.values.single.active, isTrue);
      expect(history.loadSummaries().every((t) => t.summary.regimeShares != null),
          isTrue);
      expect(history.loadById('t0')!.samples, hasLength(90),
          reason: 'the samples are untouched');
    });

    test('a long trip is split off the UI thread, and only when stored',
        () async {
      final entry = TripHistoryEntry(
        id: 'long',
        vehicleId: 'car',
        summary: _trip(60, 4, null),
        samples: [
          for (var i = 0; i <= kTripSaveComputeSampleThreshold; i++)
            TripSample(
              timestamp: _t0.add(Duration(seconds: i)),
              speedKmh: 120,
              fuelRateLPerHour: 5,
              fuelSource: 'maf',
              coolantTempC: 90,
            ),
        ],
      );
      expect((entry.toJson()['summary'] as Map).containsKey('fzs'), isFalse);
      expect(await history.save(entry), isTrue);
      final shares = history.loadSummaries().single.summary.regimeShares!;
      expect(shares[3], greaterThan(0.8));
    });

    test('a trip with nothing to split is stored unchanged', () async {
      await history.save(TripHistoryEntry(
        id: 'gps',
        vehicleId: 'car',
        summary: _trip(1, .1, null, source: null, kind: TripKind.gpsOnly),
        samples: [
          for (var i = 0; i < 5; i++)
            TripSample(timestamp: _t0.add(Duration(seconds: i)), speedKmh: 50),
        ],
      ));
      expect(history.loadSummaries().single.summary.regimeShares, isNull);
    });

    test('a failing profile store never fails the save', () async {
      final h = _history();
      await seed(h.trips);
      final broken = ProviderContainer(overrides: [
        settingsStorageProvider.overrideWithValue(_ThrowingSettings()),
        tripHistoryRepositoryProvider.overrideWithValue(history),
      ]);
      addTearDown(broken.dispose);
      await expectLater(
          broken.read(run((h.fills.last, h.fills)).future), completes);
    });

    test('a partial fill or a correction changes nothing', () async {
      final h = _history();
      await seed(h.trips);
      for (final closing in [
        h.fills.last.copyWith(isFullTank: false),
        h.fills.last.copyWith(isCorrection: true),
      ]) {
        await container.read(run((closing, h.fills)).future);
        expect(car().fuzzyTripRules, isEmpty);
      }
    });
  });

  test('rules survive the profile and trip JSON round trip', () {
    const rules = FuzzyTripRules(
        factors: [1, 1.2, 1, .9, 1, 1],
        sharesVersion: 1,
        tanks: 9,
        testedTanks: 6,
        rulesErrorPct: 1.5,
        gainErrorPct: 4,
        active: true);
    final car = _car.copyWith(fuzzyTripRules: const {'*': rules});
    expect(VehicleProfile.fromJson(car.toJson()).fuzzyTripRules, {'*': rules});
    final trip = tripSummaryToJson(_trip(10, 1, _town));
    expect(tripSummaryFromJson(trip).regimeShares, _town);
    expect(tripSummaryToJson(_trip(10, 1, null)).containsKey('fzs'), isFalse);
    expect(tripSummaryFromJson({...trip, 'fzs': [99, 1, 0, 0, 0, 0, 0]})
        .regimeShares, isNull);
    expect(tripSummaryFromJson({...trip, 'fzs': 'x'}).regimeShares, isNull);
  });
}

class _Settings implements SettingsStorage {
  final _data = <String, dynamic>{};
  @override
  dynamic getSetting(String key) => _data[key];
  @override
  Future<void> putSetting(String key, dynamic value) async => _data[key] = value;
  @override
  dynamic noSuchMethod(Invocation i) => super.noSuchMethod(i);
}

class _ThrowingSettings extends _Settings {
  @override
  dynamic getSetting(String key) => throw StateError('store closed');
}
