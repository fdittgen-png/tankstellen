// Copyright (c) 2026 Florian DITTGEN
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:tankstellen/core/storage/hive_boxes.dart';
import 'package:tankstellen/core/feedback/auto_record_badge_provider.dart';
import 'package:tankstellen/core/feedback/auto_record_badge_service.dart';
import 'package:tankstellen/features/obd2/data/active_trip_repository.dart';
import 'package:tankstellen/features/obd2/data/session/obd2_service.dart';
import 'package:tankstellen/features/obd2/data/transport/obd2_transport.dart';
import 'package:tankstellen/features/trips/data/trip_history_repository.dart';
import 'package:tankstellen/features/trips/domain/trip_recorder.dart';
import 'package:tankstellen/features/trips/providers/trip_recording_provider.dart';
import '../../../helpers/hive_temp_dir.dart';
import '../../../helpers/silence_error_logger.dart';

/// Tests for #1303 — the [TripRecording] provider's write-through
/// snapshot path.
///
/// Covers:
///   1. start() seeds an active snapshot (the wiring is alive even
///      before a single live sample lands),
///   2. an explicit `onAppBackgrounded()` force-flush writes the
///      latest captured-samples buffer to disk,
///   3. stop() clears the snapshot — a finalised trip must not
///      lure the recovery service into resurrecting it on next
///      cold start,
///   4. reset() clears the snapshot — a discarded trip must also
///      not survive into the next launch,
///   5. restoreFromSnapshot rehydrates the provider into a
///      pausedDueToDrop state with the stored vehicle id.
void main() {
  silenceErrorLoggerSpool();
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tmpDir;
  late Box<String> activeBox;
  late Box<String> historyBox;
  late ActiveTripRepository activeRepo;

  setUp(() async {
    tmpDir = Directory.systemTemp.createTempSync(
      'trip_recording_active_snapshot_test_',
    );
    Hive.init(tmpDir.path);
    final stamp = DateTime.now().microsecondsSinceEpoch;
    activeBox = await Hive.openBox<String>('active_$stamp');
    historyBox = await Hive.openBox<String>(HiveBoxes.obd2TripHistory);
    activeRepo = ActiveTripRepository(box: activeBox);
  });

  tearDown(() async {
    await activeBox.deleteFromDisk();
    await historyBox.deleteFromDisk();
    await closeHiveAndDeleteTemp(tmpDir);
  });

  Future<TripRecording> startTrip(ProviderContainer container) async {
    final service = Obd2Service(FakeObd2Transport(_elmOk()));
    await service.connect();
    final notifier = container.read(tripRecordingProvider.notifier);
    notifier.debugSetActiveRepo(activeRepo);
    await notifier.start(service);
    return notifier;
  }

  test('start() seeds an active snapshot on disk', () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    final notifier = await startTrip(container);
    addTearDown(() async {
      // Tear down the controller cleanly so its scheduler / emit
      // timer doesn't fire state changes after the provider is
      // disposed. Without this Riverpod throws "use after dispose"
      // from the still-running listeners.
      await notifier.stop();
    });
    expect(notifier.debugController, isNotNull);

    // The seed flush is async — yield once so the unawaited
    // `_flushActiveSnapshot(force: true)` completes.
    await Future<void>.delayed(Duration.zero);

    final stored = activeRepo.loadSnapshot();
    expect(stored, isNotNull,
        reason: 'start() must seed an initial snapshot so a process '
            'death before the first live sample is still recoverable');
    expect(stored!.phase, 'recording');
  });

  test(
    'onAppBackgrounded() force-flushes the captured-samples buffer',
    () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final notifier = await startTrip(container);
      addTearDown(() async {
        await notifier.stop();
      });
      final ctl = notifier.debugController!;

      // Populate the captured-samples buffer that
      // `_buildSnapshotFor` reads. We don't need to drive the
      // 4 Hz emit loop — the buffer is what gets serialised.
      final start = DateTime.now();
      for (int i = 0; i < 6; i++) {
        ctl.debugCaptureSample(_sampleFor(start, i));
      }

      // Force a flush via the lifecycle hook. The hook is async so
      // we await it directly.
      await notifier.onAppBackgrounded();

      final stored = activeRepo.loadSnapshot();
      expect(stored, isNotNull);
      expect(stored!.samples, isNotEmpty,
          reason: 'lifecycle force-flush must persist the captured '
              'samples buffer — without this a process kill mid-drive '
              'loses every emit since the last 5 s debounce window');
    },
  );

  test('stop() clears the snapshot', () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    final notifier = await startTrip(container);
    final ctl = notifier.debugController!;
    final start = DateTime.now();
    for (int i = 0; i < 6; i++) {
      // Drive both the recorder and the captured-samples buffer
      // so stop() finds enough state to persist a TripHistoryEntry
      // (the empty-trip early-return otherwise short-circuits and
      // the snapshot-clear path doesn't get exercised).
      ctl.debugInjectSample(
        speedKmh: 40 + i.toDouble(),
        rpm: 1800,
        at: start.add(Duration(seconds: i)),
        fuelRateLPerHour: 5.5,
      );
      ctl.debugCaptureSample(_sampleFor(start, i));
    }
    await notifier.onAppBackgrounded();
    expect(activeRepo.loadSnapshot(), isNotNull);

    await notifier.stop();

    expect(activeRepo.loadSnapshot(), isNull,
        reason: 'a finalised trip must not survive into the next '
            'cold start as a recoverable in-progress trip');
  });

  test('reset() clears the snapshot', () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    final notifier = await startTrip(container);
    addTearDown(() async {
      await notifier.stop();
    });
    await Future<void>.delayed(Duration.zero);
    expect(activeRepo.loadSnapshot(), isNotNull);

    notifier.reset();
    // reset() fires an unawaited clear — yield so it completes.
    await Future<void>.delayed(Duration.zero);

    expect(activeRepo.loadSnapshot(), isNull);
  });

  test(
    'restoreFromSnapshot rehydrates the provider into pausedDueToDrop',
    () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final notifier = container.read(tripRecordingProvider.notifier);
      notifier.debugSetActiveRepo(activeRepo);

      final start = DateTime.utc(2026, 4, 28, 9, 0);
      final snap = ActiveTripSnapshot(
        id: start.toIso8601String(),
        vehicleId: 'veh-restored',
        vin: 'VIN-RESTORED',
        automatic: true,
        phase: 'recording',
        summary: const _RestoredSummary().build(),
        samples: const [],
        odometerStartKm: 1000.0,
        odometerLatestKm: 1010.0,
        startedAt: start,
        lastFlushedAt: start.add(const Duration(minutes: 30)),
      );

      final applied = notifier.restoreFromSnapshot(snap);
      expect(applied, isTrue);
      expect(notifier.state.phase, TripRecordingPhase.pausedDueToDrop);
      expect(notifier.lastTripVehicleId, 'veh-restored');
      expect(notifier.lastTripStartedAt, start);
    },
  );

  test(
    'restoreFromSnapshot is a no-op when a trip is already active',
    () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final notifier = await startTrip(container);
      addTearDown(() async {
        await notifier.stop();
      });
      // Provider is now mid-trip; recovery must NOT clobber it.
      final start = DateTime.utc(2026, 4, 28, 9, 0);
      final snap = ActiveTripSnapshot(
        id: 'phantom',
        vehicleId: 'veh-phantom',
        vin: null,
        automatic: false,
        phase: 'recording',
        summary: const _RestoredSummary().build(),
        samples: const [],
        odometerStartKm: null,
        odometerLatestKm: null,
        startedAt: start,
        lastFlushedAt: start,
      );
      final applied = notifier.restoreFromSnapshot(snap);
      expect(applied, isFalse,
          reason: 'a fresh launch that already started a trip must not '
              'be hijacked by a stale recovery snapshot');
    },
  );

  // ---------------------------------------------------------------------------
  // #1347 — after cold-start recovery the controller is null. The
  // banner's Resume + End buttons must not silently no-op; the
  // captured samples already on disk must be preserved into trip
  // history so the user does not lose their interrupted drive.
  // ---------------------------------------------------------------------------

  test(
    'stop() after restoreFromSnapshot persists snapshot samples to '
    'history (#1347)',
    () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final notifier = container.read(tripRecordingProvider.notifier);
      notifier.debugSetActiveRepo(activeRepo);

      final start = DateTime.utc(2026, 5, 2, 10, 0);
      final samples = List<TripSample>.generate(
        6,
        (i) => _sampleFor(start, i),
      );
      final snap = ActiveTripSnapshot(
        id: start.toIso8601String(),
        vehicleId: 'veh-recovered',
        vin: 'VIN-RECOVERED',
        automatic: false,
        phase: 'pausedDueToDrop',
        summary: const TripSummary(
          distanceKm: 5.5,
          maxRpm: 3500,
          highRpmSeconds: 2,
          idleSeconds: 30,
          harshBrakes: 1,
          harshAccelerations: 0,
        ),
        samples: samples,
        odometerStartKm: 1000.0,
        odometerLatestKm: 1010.0,
        startedAt: start,
        lastFlushedAt: start.add(const Duration(minutes: 30)),
      );
      // Persist the snapshot to disk too — the salvage path must clear
      // the box, otherwise the recovery service would resurrect the
      // already-finalised trip on next launch.
      await activeRepo.saveSnapshot(snap);
      final restored = notifier.restoreFromSnapshot(snap);
      expect(restored, isTrue);
      expect(notifier.debugController, isNull,
          reason: 'restoreFromSnapshot deliberately leaves _controller '
              'null — that is the bug surface #1347 patches');

      // The user taps "End recording" on the OBD2 pause banner.
      final result = await notifier.stop();

      final historyRepo = TripHistoryRepository(box: historyBox);
      final entries = historyRepo.loadAll();
      expect(entries, hasLength(1),
          reason: 'stop() in the recovered-no-controller state must '
              'finalise the snapshot into trip history so the user does '
              'not silently lose their partial drive (#1347)');
      expect(entries.first.id, snap.id);
      expect(entries.first.vehicleId, 'veh-recovered');
      expect(entries.first.samples, hasLength(6));
      expect(entries.first.summary.distanceKm, closeTo(5.5, 0.001));

      expect(activeRepo.loadSnapshot(), isNull,
          reason: 'finalised snapshot must be cleared so the recovery '
              'service does not resurrect it on next launch');
      expect(notifier.state.phase, TripRecordingPhase.finished);
      expect(result.summary.distanceKm, closeTo(5.5, 0.001));
    },
  );

  test(
    'the salvaged summary is REBUILT from samples — fuel figure and '
    'high-RPM time survive a crash-ended trip (#3597)',
    () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);

      final notifier = container.read(tripRecordingProvider.notifier);
      notifier.debugSetActiveRepo(activeRepo);

      final start = DateTime.utc(2026, 7, 24, 17, 0);
      // 10 minutes at 1 Hz, 5.5 L/h — the WAL skeleton below carries
      // NONE of it (that is exactly the field bug: a 92 km measured
      // trip surfaced with avgLPer100Km null after a crash).
      final samples = List<TripSample>.generate(
        600,
        (i) => TripSample(
          timestamp: start.add(Duration(seconds: i)),
          speedKmh: 60,
          rpm: 3800,
          fuelRateLPerHour: i % 6 == 0 ? 5.5 : null,
        ),
      );
      final snap = ActiveTripSnapshot(
        id: start.toIso8601String(),
        vehicleId: 'veh-crashed',
        vin: 'VIN-CRASHED',
        automatic: false,
        phase: 'pausedDueToDrop',
        summary: const TripSummary(
          distanceKm: 10.0,
          maxRpm: 3800,
          highRpmSeconds: 0,
          idleSeconds: 0,
          harshBrakes: 0,
          harshAccelerations: 0,
          distanceSource: 'gps',
        ),
        samples: samples,
        odometerStartKm: 1000.0,
        odometerLatestKm: 1010.0,
        startedAt: start,
        lastFlushedAt: start.add(const Duration(minutes: 10)),
      );
      await activeRepo.saveSnapshot(snap);
      expect(notifier.restoreFromSnapshot(snap), isTrue);

      final result = await notifier.stop();

      expect(result.summary.fuelLitersConsumed, isNotNull,
          reason: 'the replay must integrate the persisted fuel rates');
      expect(result.summary.fuelLitersConsumed!, closeTo(0.91, 0.05));
      expect(result.summary.avgLPer100Km, isNotNull);
      expect(result.summary.avgLPer100Km!, closeTo(9.1, 0.6));
      expect(result.summary.highRpmSeconds, greaterThan(500));
      expect(result.summary.distanceKm, closeTo(10.0, 0.001),
          reason: 'the skeleton keeps the gap-capped live distance (#3251)');

      final historyRepo = TripHistoryRepository(box: historyBox);
      expect(historyRepo.loadAll().single.summary.avgLPer100Km, isNotNull,
          reason: 'the rebuilt summary — not the skeleton — is persisted');
    },
  );

  test(
    'resume() after restoreFromSnapshot also salvages snapshot to '
    'history (#1347)',
    () async {
      // The launcher badge can remain unresolved (e.g. a blocked platform
      // SharedPreferences call). It must not gate the durable stop.
      final badgeGate = Completer<AutoRecordBadgeService>();
      final container = ProviderContainer(overrides: [
        autoRecordBadgeServiceProvider.overrideWith((ref) => badgeGate.future),
      ]);
      addTearDown(container.dispose);

      final notifier = container.read(tripRecordingProvider.notifier);
      notifier.debugSetActiveRepo(activeRepo);

      final start = DateTime.utc(2026, 5, 2, 10, 0);
      final samples = List<TripSample>.generate(
        4,
        (i) => _sampleFor(start, i),
      );
      final snap = ActiveTripSnapshot(
        id: start.toIso8601String(),
        vehicleId: 'veh-resumed',
        vin: null,
        automatic: true, // auto-record path
        phase: 'pausedDueToDrop',
        summary: const TripSummary(
          distanceKm: 3.2,
          maxRpm: 3000,
          highRpmSeconds: 0,
          idleSeconds: 10,
          harshBrakes: 0,
          harshAccelerations: 0,
        ),
        samples: samples,
        odometerStartKm: null,
        odometerLatestKm: null,
        startedAt: start,
        lastFlushedAt: start.add(const Duration(minutes: 5)),
      );
      await activeRepo.saveSnapshot(snap);
      notifier.restoreFromSnapshot(snap);

      // The user taps "Resume recording" on the OBD2 pause banner. A
      // true continuation requires re-pairing the OBD2 adapter (out of
      // scope of #1347 — see follow-up issue); the minimum correct
      // behaviour is that the captured samples are not silently lost.
      notifier.resume();

      // Resume must claim the terminal save itself. The public Stop entry
      // then joins that same in-flight future, rather than guessing how
      // long Hive and badge callbacks may take on a busy CI worker.
      expect(notifier.state.phase, TripRecordingPhase.saving);
      final result = await notifier.stop();
      expect(result.saveFailed, isFalse);
      expect(result.entryId, snap.id);

      final historyRepo = TripHistoryRepository(box: historyBox);
      final entries = historyRepo.loadAll();
      expect(entries, hasLength(1),
          reason: 'resume() with no live controller must salvage the '
              'snapshot into history rather than silently no-op (#1347)');
      expect(entries.first.id, snap.id);
      expect(entries.first.automatic, isTrue,
          reason: 'auto-record provenance must survive the salvage path '
              'so the unseen-trip badge bookkeeping stays consistent');
      expect(entries.first.samples, hasLength(4));

      expect(activeRepo.loadSnapshot(), isNull);
      expect(notifier.state.phase, TripRecordingPhase.finished);
      expect(badgeGate.isCompleted, isFalse);
      final badge = _ControlledBadge();
      badgeGate.complete(badge);
      await badge.incremented.future;
      expect(badge.count, 1);
    },
  );
}

/// Tiny builder so the test can construct a minimal valid summary
/// without dragging the production constants in. Keeps the test
/// readable when the provider restoration assertion only cares
/// about identity / phase, not summary contents.
class _RestoredSummary {
  const _RestoredSummary();
  TripSummary build() => const TripSummary(
        distanceKm: 5.5,
        maxRpm: 3500,
        highRpmSeconds: 2,
        idleSeconds: 30,
        harshBrakes: 1,
        harshAccelerations: 0,
      );
}

/// Build a [TripSample] for the captured-buffer feed. Inlined so the
/// test stays focused on the provider behaviour without pulling more
/// imports than necessary.
TripSample _sampleFor(DateTime start, int i) => TripSample(
      timestamp: start.add(Duration(seconds: i)),
      speedKmh: 40 + i.toDouble(),
      rpm: 1800 + i * 5,
      fuelRateLPerHour: 5.5,
    );

/// Minimal ELM327 fake transport responses so a fresh
/// [Obd2Service.connect] succeeds without simulating the full
/// adapter handshake.
Map<String, String> _elmOk() => const {
      'ATZ': 'ELM327 v1.5>',
      'ATE0': 'OK>',
      'ATL0': 'OK>',
      'ATH0': 'OK>',
      'ATSP0': 'OK>',
      '0100': '41 00 FF FF FF FF>',
      '0120': '41 20 FF FF FF FF>',
      '0140': '41 40 FF FF FF FF>',
      '0160': '41 60 FF FF FF FF>',
      '0180': '41 80 FF FF FF FF>',
      '01A0': '41 A0 FF FF FF FF>',
      '01C0': '41 C0 FF FF FF FE>',
      '01A6': '41 A6 00 01 6A 2C>',
    };

/// A released badge future proves the detached increment still runs once.
class _ControlledBadge implements AutoRecordBadgeService {
  final incremented = Completer<void>();
  @override
  int count = 0;
  @override
  Future<void> increment() async {
    count++;
    if (!incremented.isCompleted) incremented.complete();
  }
  @override
  Future<void> decrement() async { if (count > 0) count--; }
  @override
  Future<void> markAllAsRead() async { count = 0; }
}
