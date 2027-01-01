// Copyright (c) 2026 Florian DITTGEN
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart'
    show PostgrestException;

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
  /// with no samples/gpsd add no details row.
  ///
  /// The summary row is what marks a trip as uploaded, so it is only written
  /// once the samples are settled: stored, or refused by the server for good.
  /// A trip whose samples failed for any other reason is left out and tried
  /// again on the next pass, also when the pass is cut off in between.
  static Future<void> _upload(
      SyncTransport t, List<TripHistoryEntry> batch) async {
    SyncPullLease.current?.checkLive();
    final settled = await _uploadDetails(t, batch);
    try {
      await _upsert(t, 'trip_summaries',
          TripsSyncRows.buildSummaryRows(settled, t.userId));
    } catch (e, st) {
      if (_isFenced(e)) rethrow;
      _logFailure(e, st, 'trip_summaries');
    }
  }

  /// Sends the samples of [batch]; returns the trips whose summary may follow.
  /// One refused row fails the whole request, so a refused batch is repeated
  /// trip by trip: only the refused trip goes on without its samples, rather
  /// than being resent at every launch and missing on the other devices.
  static Future<List<TripHistoryEntry>> _uploadDetails(
      SyncTransport t, List<TripHistoryEntry> batch) async {
    try {
      await _upsert(t, 'trip_details',
          TripsSyncRows.buildDetailRows(batch, t.userId));
      return batch;
    } catch (e, st) {
      if (_isFenced(e)) rethrow;
      if (!isRefusedForGood(e)) {
        _logFailure(e, st, 'trip_details');
        // A trip without samples has nothing to wait for.
        return [
          for (final trip in batch)
            if (trip.samples.isEmpty && trip.gpsSampleDiagnostics.isEmpty) trip,
        ];
      }
      if (batch.length == 1) {
        _logFailure(e, st, 'trip_details');
        return batch;
      }
      return [
        for (final trip in batch) ...await _uploadDetails(t, [trip]),
      ];
    }
  }

  /// Whether the server answered that it will never take this row: bad data
  /// (SQLSTATE 22/23), too large, or no such table or column on an older
  /// self-hosted schema. Everything else (network, timeout, login, server
  /// trouble) may pass next time.
  @visibleForTesting
  static bool isRefusedForGood(Object error) {
    if (error is! PostgrestException) return false;
    final code = error.code ?? '';
    return RegExp(r'^(2[23]\w{3}|42P01|42703|PGRST20[45]|400|404|413)$')
        .hasMatch(code);
  }

  static Future<void> _upsert(
    SyncTransport t,
    String table,
    List<Map<String, dynamic>> rows,
  ) async {
    if (rows.isEmpty) return;
    await t.upsert(table, rows, onConflict: 'user_id,id');
  }

  /// A fenced upsert (#4337/#4377) stops the merge at once instead of trying
  /// the next table.
  static bool _isFenced(Object e) =>
      e is SyncFencedException || e is SyncPullAbandonedException;

  static void _logFailure(Object e, StackTrace st, String table) => log.error(
      e, st,
      layer: ErrorLayer.sync,
      context: {'where': 'TripsUpload $table FAILED'});
}
