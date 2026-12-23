// Copyright (c) 2026 Florian DITTGEN
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:tankstellen/core/data/storage_repository.dart';
import 'package:tankstellen/core/domain/gps_calibration_matrix.dart';
import 'package:tankstellen/core/domain/vehicle_profile.dart';
import 'package:tankstellen/core/storage/hive_boxes.dart';
import 'package:tankstellen/core/storage/storage_providers.dart';
import 'package:tankstellen/features/fill_ups/presentation/widgets/fill_up_reconciliation_launcher.dart';
import 'package:tankstellen/features/fill_ups/providers/consumption_providers.dart';
import 'package:tankstellen/features/fill_ups/providers/pending_reconciliation_provider.dart';
import 'package:tankstellen/features/trips/data/trip_history_repository.dart';
import 'package:tankstellen/features/trips/domain/gps_driving_features.dart';
import 'package:tankstellen/features/trips/domain/services/gps_matrix_reconciler.dart';
import 'package:tankstellen/features/trips/domain/trip_recorder.dart';
import 'package:tankstellen/features/vehicle/data/repositories/vehicle_profile_repository.dart';
import 'package:tankstellen/features/vehicle/providers/vehicle_providers.dart';

import '../../../helpers/hive_temp_dir.dart';
import '../../../helpers/silence_error_logger.dart';
import '../fixtures/physical_tank_fixtures.dart';

/// #4656 — every fill is logged, but not every trip. Each case saves real
/// fills through [FillUpList.add] with only part of the tank recorded.
void main() {
  silenceErrorLoggerSpool();
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tmpDir;
  late TripHistoryRepository trips;
  late VehicleProfileRepository vehicles;
  late ProviderContainer container;

  setUp(() async {
    tmpDir = Directory.systemTemp.createTempSync('partial_recording_');
    Hive.init(tmpDir.path);
    trips = TripHistoryRepository(
      box: await Hive.openBox<String>(HiveBoxes.obd2TripHistory),
    );
    final storage = _FakeSettingsStorage();
    vehicles = VehicleProfileRepository(storage);
    await vehicles.save(const VehicleProfile(id: 'car', name: 'Car'));
    container = ProviderContainer(
      overrides: [
        settingsStorageProvider.overrideWithValue(storage),
        vehicleProfileRepositoryProvider.overrideWithValue(vehicles),
      ],
    );
  });

  tearDown(() async {
    container.dispose();
    await Hive.box<String>(HiveBoxes.obd2TripHistory).deleteFromDisk();
    await closeHiveAndDeleteTemp(tmpDir);
  });

  Future<void> recordTrip(
    double km,
    double liters, {
    TripKind kind = TripKind.gpsPlusObd2,
    List<TripSample> samples = const [],
  }) {
    final start = DateTime.utc(2026, 1, 3);
    return trips.save(
      TripHistoryEntry(
        id: 'trip',
        vehicleId: 'car',
        samples: samples,
        summary: TripSummary(
          distanceKm: km,
          maxRpm: 0,
          highRpmSeconds: 0,
          idleSeconds: 0,
          harshBrakes: 0,
          harshAccelerations: 0,
          fuelLitersConsumed: liters,
          startedAt: start,
          endedAt: start.add(const Duration(minutes: 30)),
          kind: kind,
        ),
      ),
    );
  }

  /// A full tank, then [liters] pumped after [km] on the odometer.
  Future<void> driveTank({required double km, required double liters}) async {
    final fills = container.read(fillUpListProvider.notifier);
    await fills.add(physicalFill('open', 1, 40, 10000));
    await fills.add(physicalFill('close', 8, liters, 10000 + km));
  }

  test('one recorded trip in six is no evidence of a broken sensor', () async {
    await recordTrip(100, 5);
    await driveTank(km: 600, liters: 30);
    expect(container.read(brokenMapBeliefByVehicleProvider), isEmpty);
    expect(container.read(litersPer100KmForFillUpProvider('close')), 5);
  });

  test('matching recordings stay clean when a third is missing', () async {
    await recordTrip(400, 20);
    await driveTank(km: 600, liters: 30);
    final belief = container.read(brokenMapBeliefByVehicleProvider)['car']!;
    expect(belief.observationCount, 1);
    expect(belief.pointEstimate, lessThan(0.1));
  });

  for (final secondDay in [8, 9]) {
    test('a second, unrecorded tank teaches nothing, day $secondDay', () async {
      await recordTrip(300, 15);
      final fills = container.read(fillUpListProvider.notifier);
      await fills.add(physicalFill('open', 1, 40, 10000));
      await fills.add(physicalFill('z', 8, 15, 10300));
      await fills.add(physicalFill('close', secondDay, 36, 10600));
      expect(container.read(litersPer100KmForFillUpProvider('close')), 12);
      final car = vehicles.getById('car')!;
      expect(car.pumpGain, 1);
      expect(car.pumpGainSamples, 1);
      final belief = container.read(brokenMapBeliefByVehicleProvider)['car']!;
      expect(belief.observationCount, 1);
      expect(belief.pointEstimate, lessThan(0.1));
      expect(container.read(pendingReconciliationsProvider), isNull);
    });
  }

  test('the unrecorded drive is the odometer distance left over', () async {
    await recordTrip(420, 21);
    await driveTank(km: 600, liters: 30);
    final pending = container.read(pendingReconciliationsProvider)!;
    expect(pending.unrecordedKm, 180);
    expect(virtualDistanceEstimateKm(pending), 180);
  });

  test('a fully recorded tank converts the gap at its own rate', () async {
    await recordTrip(600, 24);
    await driveTank(km: 600, liters: 30);
    final pending = container.read(pendingReconciliationsProvider)!;
    expect(pending.unrecordedKm, 0);
    expect(virtualDistanceEstimateKm(pending), 120);
  });

  group('GPS calibration', () {
    // 80 km/h for 15 minutes: 20 km.
    final samples = [
      for (var i = 0; i <= 900; i++)
        TripSample(
          timestamp: DateTime.utc(2026, 1, 3).add(Duration(seconds: i)),
          speedKmh: 80,
          rpm: 0,
        ),
    ];

    test('learns the rate of the whole tank, not litres per recorded km',
        () async {
      await recordTrip(20, 1.2, kind: TripKind.gpsOnly, samples: samples);
      await driveTank(km: 25, liters: 1.5);
      final expected = GpsMatrixReconciler.reconcile(
        matrix: GpsCalibrationMatrix.coldStart(),
        trajets: [GpsDrivingFeatures.from(samples)!],
        actualLitersBurned: 6,
        totalDistanceKm: 100,
        recentResiduals: const [],
      )!;
      final learned = vehicles.getById('car')!.gpsCalibration!;
      expect(learned.fillUpReconciliationCount, 1);
      expect(learned.baseline, closeTo(expected.baseline, 1e-9));
    });

    test('ignores a tank that is mostly unrecorded', () async {
      await recordTrip(20, 1.2, kind: TripKind.gpsOnly, samples: samples);
      await driveTank(km: 200, liters: 12);
      expect(vehicles.getById('car')!.gpsCalibration, isNull);
    });
  });
}

class _FakeSettingsStorage implements SettingsStorage {
  final Map<String, dynamic> _data = {};

  @override
  dynamic getSetting(String key) => _data[key];

  @override
  Future<void> putSetting(String key, dynamic value) async =>
      _data[key] = value;

  @override
  bool get isSetupComplete => false;
  @override
  bool get isSetupSkipped => false;
  @override
  Future<void> skipSetup() async {}
  @override
  Future<void> resetSetupSkip() async {}
}
