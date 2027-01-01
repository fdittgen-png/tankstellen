// Copyright (c) 2026 Florian DITTGEN
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart'
    show PostgrestException;
import 'package:tankstellen/features/trips/data/trip_history_repository.dart';
import 'package:tankstellen/features/trips/data/trips_sync.dart';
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

/// Fails single writes: [failure] sees the table, the rows and how many
/// writes came before.
class _Failing extends FakeSyncTransport {
  _Failing(this.failure);
  final Object? Function(
      String table, List<Map<String, dynamic>> rows, int call) failure;
  int calls = 0;

  @override
  Future<void> upsert(String table, List<Map<String, dynamic>> rows,
      {required String onConflict}) async {
    final error = failure(table, rows, calls++);
    // ignore: only_throw_errors
    if (error != null) throw error;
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

  Set<Object?> ids(FakeSyncTransport t, String table) =>
      {for (final r in t.tables[table] ?? const []) r['id']};

  test('one failed samples request holds its trips back, and the next launch '
      'sends them', () async {
    final trips = [for (var i = 0; i < 6; i++) _trip(i, samples: 1800)];
    final t = _Failing((table, rows, call) =>
        table == 'trip_details' && call == 0 ? Exception('network') : null);

    await TripsSync.merge(trips, transport: t);
    expect(ids(t, 'trip_details'), {'t3', 't4', 't5'});
    expect(ids(t, 'trip_summaries'), {'t3', 't4', 't5'});

    await TripsSync.merge(trips, transport: t);
    expect(ids(t, 'trip_details'), {for (final e in trips) e.id});
    expect(ids(t, 'trip_summaries'), {for (final e in trips) e.id});
  });

  test('a new trip whose samples failed after the recording is completed at '
      'the next launch', () async {
    final trip = _trip(0, samples: 1800);
    final t = _Failing((table, rows, call) =>
        table == 'trip_details' && call == 0 ? Exception('network') : null);

    await TripsSync.uploadSummary(trip, transport: t);
    expect(ids(t, 'trip_summaries'), isEmpty);

    await TripsSync.merge([trip], transport: t);
    expect(ids(t, 'trip_details'), {'t0'});
    expect(ids(t, 'trip_summaries'), {'t0'});
  });

  test('a new trip whose samples are refused for good still gets its summary',
      () async {
    final t = _Failing((table, rows, _) => table == 'trip_details'
        ? const PostgrestException(message: 'bad json', code: '22P05')
        : null);
    await TripsSync.uploadSummary(_trip(0, samples: 10), transport: t);
    expect(ids(t, 'trip_summaries'), {'t0'});
  });

  test('samples the server refuses for good cost only that trip its samples',
      () async {
    final trips = [for (var i = 0; i < 3; i++) _trip(i, samples: 1800)];
    final t = _Failing((table, rows, _) =>
        table == 'trip_details' && rows.any((r) => r['id'] == 't1')
            ? const PostgrestException(message: 'bad json', code: '22P05')
            : null);

    await TripsSync.merge(trips, transport: t);
    expect(ids(t, 'trip_details'), {'t0', 't2'});
    expect(ids(t, 'trip_summaries'), {'t0', 't1', 't2'});

    final calls = t.calls;
    await TripsSync.merge(trips, transport: t);
    expect(t.calls, calls, reason: 'nothing is resent at every launch');
  });

  test('login, permission and server trouble are not final', () {
    for (final code in ['401', '403', '408', '429', '500', '503', '42501',
      '57014', 'PGRST301', null]) {
      expect(
          TripsUpload.isRefusedForGood(
              PostgrestException(message: '', code: code)),
          isFalse,
          reason: '$code');
    }
    for (final code in ['22P05', '23514', '413', 'PGRST205', '42P01']) {
      expect(
          TripsUpload.isRefusedForGood(
              PostgrestException(message: '', code: code)),
          isTrue,
          reason: code);
    }
  });
}
