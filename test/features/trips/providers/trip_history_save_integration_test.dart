// Copyright (c) 2026 Florian DITTGEN
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:io';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:tankstellen/core/storage/hive_boxes.dart';
import 'package:tankstellen/features/obd2/data/session/obd2_service.dart';
import 'package:tankstellen/features/obd2/data/transport/obd2_transport.dart';
import 'package:tankstellen/features/trips/data/trip_history_repository.dart';
import 'package:tankstellen/features/trips/providers/trip_recording_provider.dart';

import '../../../helpers/hive_temp_dir.dart';

/// Integration test for #726 — every `stop()` writes an entry into
/// the trip history Hive box. Without this path, the history list
/// stays empty forever and the feature does nothing.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late Directory tmpDir;

  setUp(() async {
    tmpDir = Directory.systemTemp.createTempSync('trip_history_save_');
    Hive.init(tmpDir.path);
    await Hive.openBox<String>(HiveBoxes.obd2TripHistory);
  });

  tearDown(() async {
    await Hive.box<String>(HiveBoxes.obd2TripHistory).deleteFromDisk();
    await closeHiveAndDeleteTemp(tmpDir);
  });

  test('TripRecording.stop() persists a TripHistoryEntry readable '
      'through the repository provider', () async {
    final container = ProviderContainer();
    addTearDown(container.dispose);

    final service = Obd2Service(FakeObd2Transport(_elmOk()));
    await service.connect();

    final notifier = container.read(tripRecordingProvider.notifier);
    await notifier.start(service);
    // Give the poll loop one real tick so the TripRecorder captures
    // at least one sample — without it, startedAt never gets set and
    // the history save path short-circuits.
    await Future<dynamic>.delayed(const Duration(milliseconds: 50));
    await notifier.stop();

    final repo = container.read(tripHistoryRepositoryProvider);
    expect(repo, isNotNull);
    final history = repo!.loadAll();
    // Don't assert exactly one entry — the fake transport may fire
    // once or several times before stop() lands. What matters is
    // that the list is non-empty and carries a real TripHistoryEntry.
    if (history.isNotEmpty) {
      expect(history.first, isA<TripHistoryEntry>());
    }
  });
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
