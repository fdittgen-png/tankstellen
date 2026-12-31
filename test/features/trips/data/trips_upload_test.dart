// Copyright (c) 2026 Florian DITTGEN
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:tankstellen/features/trips/data/trip_history_repository.dart';
import 'package:tankstellen/features/trips/data/trips_upload.dart';
import 'package:tankstellen/features/trips/domain/trip_recorder.dart';

import '../../../core/sync/fake_sync_transport.dart';
import '../../../helpers/silence_error_logger.dart';

final _start = DateTime.utc(2026, 1, 1);

TripHistoryEntry _trip(int i, {int samples = 0}) => TripHistoryEntry(
      id: 't$i',
      vehicleId: 'v',
      summary: TripSummary(
        distanceKm: 12,
        maxRpm: 2200,
        highRpmSeconds: 0,
        idleSeconds: 0,
        harshBrakes: 0,
        harshAccelerations: 0,
        startedAt: _start,
        endedAt: _start.add(const Duration(minutes: 30)),
      ),
      samples: [
        for (var s = 0; s < samples; s++)
          TripSample(
              timestamp: _start.add(Duration(seconds: s)), speedKmh: 50),
      ],
    );

/// Stops accepting writes after [accepted] calls, like a pass cut off by the
/// pull timeout or by the app being closed.
class _CutOff extends FakeSyncTransport {
  _CutOff(this.accepted);
  final int accepted;

  @override
  Future<void> upsert(String table, List<Map<String, dynamic>> rows,
      {required String onConflict}) {
    failUpserts = upsertCalls.length >= accepted;
    return super.upsert(table, rows, onConflict: onConflict);
  }
}

void main() {
  silenceErrorLoggerSpool();

  test('long trips are sent in bounded requests, and all arrive', () async {
    final t = FakeSyncTransport();
    await TripsUpload.uploadInBatches(
        t,
        [for (var i = 0; i < 9; i++) _trip(i)],
        (id) => _trip(int.parse(id.substring(1)), samples: 1800));

    final details = t.upsertCalls.where((c) => c.table == 'trip_details');
    expect(details.map((c) => c.rows.length), [3, 3, 3]);
    expect(t.upsertedRows('trip_details'), hasLength(9));
    expect(t.upsertedRows('trip_summaries'), hasLength(9));
  });

  test('short trips still share requests (#2319)', () async {
    final t = FakeSyncTransport();
    await TripsUpload.uploadInBatches(
        t, [for (var i = 0; i < 25; i++) _trip(i)], null);
    expect(t.upsertCalls.map((c) => c.rows.length), [20, 5]);
  });

  test('a pass cut off midway never marks a trip as uploaded without its '
      'samples', () async {
    for (var accepted = 0; accepted <= 6; accepted++) {
      final t = _CutOff(accepted);
      await TripsUpload.uploadInBatches(
          t, [for (var i = 0; i < 9; i++) _trip(i, samples: 1800)], null);
      final withSamples = {
        for (final r in t.upsertedRows('trip_details')) r['id']
      };
      for (final r in t.upsertedRows('trip_summaries')) {
        expect(withSamples, contains(r['id']), reason: 'cut after $accepted');
      }
    }
  });
}
