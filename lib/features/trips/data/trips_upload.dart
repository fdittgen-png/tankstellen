// Copyright (c) 2026 Florian DITTGEN
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';

import '../../../core/logging/app_log.dart';
import '../../../core/logging/error_logger.dart';
import '../../../core/sync/sync_pull_lease.dart';
import '../../../core/sync/sync_transport.dart';
import 'trip_history_payload_reader.dart';
import 'trip_history_repository.dart';
import 'trips_sync_rows.dart';

/// Uploads the trips the server does not have yet, in bounded batches.
///
/// The request body is JSON-encoded on the UI isolate by the Supabase client.
/// One upsert for a whole history (#2319) made that a single block of about a
/// second for 100 recorded trips (a 40 MB body), during the launch, and an
/// upload that could not finish inside the pull timeout started over.
abstract final class TripsUpload {
  /// A batch is sent once it holds this many samples (roughly 1 MB of JSON),
  static const maxSamples = 4000;

  /// or this many trips.
  static const maxTrips = 20;

  /// Hydrates and uploads [entries]. A failed hydrate falls back to the
  /// summary-only entry (#3613).
  static Future<void> uploadInBatches(
    SyncTransport t,
    List<TripHistoryEntry> entries,
    FutureOr<TripHistoryEntry?> Function(String id)? loadFull,
  ) async {
    var batch = <TripHistoryEntry>[];
    var samples = 0;
    for (final entry in entries) {
      batch.addAll(await hydrateTripEntries([entry], loadFull));
      samples += batch.last.samples.length;
      if (samples < maxSamples && batch.length < maxTrips) continue;
      await _upload(t, batch);
      batch = [];
      samples = 0;
    }
    await _upload(t, batch);
  }

  /// Null-timestamp entries are skipped (NOT-NULL summary columns), entries
  /// with no samples/gpsd add no details row, and the two upserts are
  /// isolated so one failure never blocks the other.
  ///
  /// Details go first: the summary row is what marks a trip as uploaded, so
  /// a pass cut off in between repeats the batch instead of leaving the
  /// server without the samples.
  static Future<void> _upload(
      SyncTransport t, List<TripHistoryEntry> batch) async {
    SyncPullLease.current?.checkLive();
    await _upsert(t, 'trip_details',
        TripsSyncRows.buildDetailRows(batch, t.userId));
    await _upsert(t, 'trip_summaries',
        TripsSyncRows.buildSummaryRows(batch, t.userId));
  }

  /// A fenced upsert (#4337/#4377) is NOT isolated: it rethrows so the
  /// merge stops at once instead of trying the next table.
  static Future<void> _upsert(
    SyncTransport t,
    String table,
    List<Map<String, dynamic>> rows,
  ) async {
    if (rows.isEmpty) return;
    try {
      await t.upsert(table, rows, onConflict: 'user_id,id');
    } catch (e, st) {
      if (e is SyncFencedException || e is SyncPullAbandonedException) rethrow;
      log.error(e, st,
          layer: ErrorLayer.sync,
          context: {'where': 'TripsUpload._upsert $table FAILED'});
    }
  }
}
