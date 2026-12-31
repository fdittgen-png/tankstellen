// Copyright (c) 2026 Florian DITTGEN
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';
import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:tankstellen/core/feedback/auto_record_badge_provider.dart';
import 'package:tankstellen/core/feedback/auto_record_badge_service.dart';
import 'package:tankstellen/core/storage/hive_boxes.dart';
import 'package:tankstellen/features/obd2/data/session/obd2_service.dart';
import 'package:tankstellen/features/obd2/data/transport/obd2_transport.dart';
import 'package:tankstellen/features/trips/data/trip_history_repository.dart';
import 'package:tankstellen/features/trips/providers/trip_recording_provider.dart';
import '../../../helpers/hive_temp_dir.dart';
import '../../../helpers/silence_error_logger.dart';

/// Tests for the public `automatic` flag plumbing through the trip
/// recording provider (#1004 phase 2a).
///
/// The flag piggy-backs on the existing `_saveToHistory(automatic:)`
/// path. Asserting it lands in the persisted [TripHistoryEntry] *and*
/// triggers a badge increment proves both halves of the plumbing —
/// the manual call sites that omit the flag must keep their old
/// behaviour, and the new `stopAndSaveAutomatic` wrapper must reach
/// the same code path as `stop(automatic: true)`.
///
/// We drive a real [TripRecording] notifier with a [FakeObd2Transport]
/// and inject a handful of samples via `debugController.debugInjectSample`
/// so the recorder sets `startedAt` and accumulates non-zero distance
/// — without that the empty-trip early-return inside `_saveToHistory`
/// would skip the badge bump entirely, and we'd be testing nothing.
void main() {
  silenceErrorLoggerSpool();
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tmpDir;

  setUp(() async {
    tmpDir = Directory.systemTemp.createTempSync('trip_auto_flag_test_');
    Hive.init(tmpDir.path);
    await Hive.openBox<String>(HiveBoxes.obd2TripHistory);
  });

  tearDown(() async {
    await Hive.box<String>(HiveBoxes.obd2TripHistory).deleteFromDisk();
    await closeHiveAndDeleteTemp(tmpDir);
  });

  Future<TripHistoryEntry> runOnce(
    ProviderContainer container, {
    required Future<void> Function(TripRecording notifier) stopper,
  }) async {
    final service = Obd2Service(FakeObd2Transport(_elmOk()));
    await service.connect();

    final notifier = container.read(tripRecordingProvider.notifier);
    await notifier.start(service);
    final ctl = notifier.debugController;
    expect(ctl, isNotNull,
        reason: 'provider must own a controller while recording');
    final start = DateTime.now();
    // Inject 5 deterministic samples so the summary has startedAt set
    // and the distance accumulator clears the 0.01 km early-return
    // floor in `_saveToHistory`. Without this the badge path is never
    // reached and we'd assert against a no-op.
    for (int i = 0; i < 5; i++) {
      ctl!.debugInjectSample(
        speedKmh: 50 + i.toDouble(),
        rpm: 2000 + i * 10,
        at: start.add(Duration(seconds: i)),
        fuelRateLPerHour: 6.0,
      );
      // Feed the virtual odometer so the summary clears the #1923
      // 0 km stub-discard floor in `_saveToHistory`.
      ctl.debugRecordSpeedSample(
        speedKmh: 50 + i.toDouble(),
        at: start.add(Duration(seconds: i)),
      );
    }
    await stopper(notifier);

    final repo = container.read(tripHistoryRepositoryProvider);
    expect(repo, isNotNull);
    final history = repo!.loadAll();
    expect(history, isNotEmpty,
        reason: 'stop() must have persisted a TripHistoryEntry — the '
            'sample-injection above guarantees a non-empty summary');
    return history.first;
  }

  test(
    'stop(automatic: true) marks the persisted entry as auto-recorded '
    'and increments the badge',
    () async {
      final fakeBadge = _FakeAutoRecordBadgeService();
      final container = ProviderContainer(overrides: [
        autoRecordBadgeServiceProvider.overrideWith((ref) async => fakeBadge),
      ]);
      addTearDown(container.dispose);

      final entry = await runOnce(
        container,
        stopper: (n) => n.stop(automatic: true),
      );

      expect(entry.automatic, isTrue,
          reason: 'stop(automatic: true) must persist '
              'TripHistoryEntry.automatic = true so the trip-detail '
              'screen knows to decrement the badge on view');
      await fakeBadge.incremented.future;
      expect(fakeBadge.incrementCalls, 1,
          reason: 'auto-recorded saves bump the launcher-icon badge');
    },
  );

  test(
    'stopAndSaveAutomatic() is the same path as stop(automatic: true)',
    () async {
      final fakeBadge = _FakeAutoRecordBadgeService();
      final container = ProviderContainer(overrides: [
        autoRecordBadgeServiceProvider.overrideWith((ref) async => fakeBadge),
      ]);
      addTearDown(container.dispose);

      final entry = await runOnce(
        container,
        stopper: (n) => n.stopAndSaveAutomatic(),
      );

      expect(entry.automatic, isTrue,
          reason: 'stopAndSaveAutomatic must reach _saveToHistory '
              'with automatic: true');
      await fakeBadge.incremented.future;
      expect(fakeBadge.incrementCalls, 1,
          reason: 'stopAndSaveAutomatic must increment the badge once');
    },
  );

  test('automatic stop persists while the launcher badge service is blocked', () async {
    final gate = Completer<AutoRecordBadgeService>();
    final container = ProviderContainer(overrides: [
      autoRecordBadgeServiceProvider.overrideWith((ref) => gate.future),
    ]);
    addTearDown(container.dispose);
    final entry = await runOnce(container, stopper: (n) => n.stop(automatic: true));
    expect(entry.automatic, isTrue);
    expect(gate.isCompleted, isFalse);
    final badge = _FakeAutoRecordBadgeService();
    gate.complete(badge);
    await badge.incremented.future;
    expect(badge.incrementCalls, 1);
  });

  test(
    '#1004 phase 2b-3 — startTrip(service:..., automatic: true) plumbs '
    'the flag through to the controller (orchestrator no-picker path)',
    () async {
      // Until the orchestrator no-picker call site lands,
      // startTrip(service:, automatic:) is the public entry point that
      // mirrors what the orchestrator will do directly. Verifying the
      // flag plumbing here pins the contract so the orchestrator can
      // wire up without re-discovering the seam.
      final fakeBadge = _FakeAutoRecordBadgeService();
      final container = ProviderContainer(overrides: [
        autoRecordBadgeServiceProvider.overrideWith((ref) async => fakeBadge),
      ]);
      addTearDown(container.dispose);

      final service = Obd2Service(FakeObd2Transport(_elmOk()));
      await service.connect();
      final notifier = container.read(tripRecordingProvider.notifier);
      final outcome = await notifier.startTrip(
        service: service,
        automatic: true,
      );
      expect(outcome.toString(), endsWith('.started'),
          reason: 'startTrip with a service should resolve to started');
      final ctl = notifier.debugController!;
      final start = DateTime.now();
      for (int i = 0; i < 5; i++) {
        ctl.debugInjectSample(
          speedKmh: 50 + i.toDouble(),
          rpm: 2000 + i * 10,
          at: start.add(Duration(seconds: i)),
          fuelRateLPerHour: 6.0,
        );
        // Feed the virtual odometer so the summary clears the #1923
        // 0 km stub-discard floor in `_saveToHistory`.
        ctl.debugRecordSpeedSample(
          speedKmh: 50 + i.toDouble(),
          at: start.add(Duration(seconds: i)),
        );
      }
      await notifier.stopAndSaveAutomatic();

      final repo = container.read(tripHistoryRepositoryProvider)!;
      final history = repo.loadAll();
      expect(history.first.automatic, isTrue,
          reason: 'startTrip(automatic: true) must make the resulting '
              'persisted entry inherit the auto-record provenance');
    },
  );

  test(
    'startTrip(service:..., automatic: false) stays manual',
    () async {
      final fakeBadge = _FakeAutoRecordBadgeService();
      final container = ProviderContainer(overrides: [
        autoRecordBadgeServiceProvider.overrideWith((ref) async => fakeBadge),
      ]);
      addTearDown(container.dispose);

      final service = Obd2Service(FakeObd2Transport(_elmOk()));
      await service.connect();
      final notifier = container.read(tripRecordingProvider.notifier);
      await notifier.startTrip(service: service);
      final ctl = notifier.debugController!;
      final start = DateTime.now();
      for (int i = 0; i < 5; i++) {
        ctl.debugInjectSample(
          speedKmh: 50 + i.toDouble(),
          rpm: 2000 + i * 10,
          at: start.add(Duration(seconds: i)),
          fuelRateLPerHour: 6.0,
        );
        // Feed the virtual odometer so the summary clears the #1923
        // 0 km stub-discard floor in `_saveToHistory`.
        ctl.debugRecordSpeedSample(
          speedKmh: 50 + i.toDouble(),
          at: start.add(Duration(seconds: i)),
        );
      }
      await notifier.stop();

      final repo = container.read(tripHistoryRepositoryProvider)!;
      expect(repo.loadAll().first.automatic, isFalse,
          reason: 'default automatic=false keeps the trip manual');
    },
  );

  test(
    'stop() with no automatic flag stays manual — no badge increment',
    () async {
      final fakeBadge = _FakeAutoRecordBadgeService();
      final container = ProviderContainer(overrides: [
        autoRecordBadgeServiceProvider.overrideWith((ref) async => fakeBadge),
      ]);
      addTearDown(container.dispose);

      final entry = await runOnce(
        container,
        stopper: (n) => n.stop(),
      );

      expect(entry.automatic, isFalse,
          reason: 'manual stop() must NOT mark the entry as automatic');
      expect(fakeBadge.incrementCalls, 0,
          reason: 'manual stops must not bump the badge — that\'s the '
              'whole reason the flag exists');
    },
  );
}

/// Fake badge service that records `increment` calls so the test can
/// assert the auto-record path bumped it without standing up a real
/// SharedPreferences mock.
class _FakeAutoRecordBadgeService implements AutoRecordBadgeService {
  final incremented = Completer<void>();
  int _count = 0;
  int incrementCalls = 0;
  int decrementCalls = 0;
  int markAllCalls = 0;

  @override
  int get count => _count;

  @override
  Future<void> increment() async {
    incrementCalls++;
    _count++;
    if (!incremented.isCompleted) incremented.complete();
  }

  @override
  Future<void> decrement() async {
    decrementCalls++;
    if (_count > 0) _count--;
  }

  @override
  Future<void> markAllAsRead() async {
    markAllCalls++;
    _count = 0;
  }
}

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
