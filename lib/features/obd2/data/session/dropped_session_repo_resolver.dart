// Copyright (c) 2026 Florian DITTGEN
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';

import 'package:hive/hive.dart';

import '../../../../core/logging/error_logger.dart';
import '../../../../core/logging/app_log.dart';
import '../../../../core/storage/hive_boxes.dart';
import '../../../trips/api.dart';
import '../active_trip_repository.dart';
import '../active_trip_sample_wal.dart';
import 'dropped_session_host.dart';
import '../paused_trip_repository.dart';

/// #2565 — resolves the paused-trips + trip-history Hive repositories the
/// [DroppedSessionManager] persists into, extracted into a tiny
/// collaborator so the manager stays under the 400-line file-length cap.
///
/// Production passes no overrides and both repos are resolved lazily from
/// the open Hive box on use (a closed box → null, which the manager
/// treats as "skip persistence"). Unit tests inject in-memory repos so
/// the persistence branches are exercised without Hive.
class DroppedSessionRepoResolver {
  DroppedSessionRepoResolver({
    this._pausedOverride,
    this._historyOverride,
    this._activeOverride,
  });

  final PausedTripRepository? _pausedOverride;
  final TripHistoryRepository? _historyOverride;
  final ActiveTripRepository? _activeOverride;

  PausedTripRepository? resolvePaused() {
    final override = _pausedOverride;
    if (override != null) return override;
    if (!Hive.isBoxOpen(HiveBoxes.obd2PausedTrips)) return null;
    try {
      return PausedTripRepository(
          box: Hive.box<String>(HiveBoxes.obd2PausedTrips));
    } catch (e, st) {
      log.error(e, st, layer: ErrorLayer.storage, context: const {'where': 'DroppedSessionManager paused repo'});
      return null;
    }
  }

  TripHistoryRepository? resolveHistory() {
    final override = _historyOverride;
    if (override != null) return override;
    if (!Hive.isBoxOpen(TripHistoryRepository.boxName)) return null;
    try {
      return TripHistoryRepository.fromOpenBox(TripHistoryRepository.boxName);
    } catch (e, st) {
      log.error(e, st, layer: ErrorLayer.storage, context: const {'where': 'DroppedSessionManager history repo'});
      return null;
    }
  }

  /// #3250 — the active-trip WAL box, so the grace-window finalise can CLEAR
  /// the WAL after writing to history (else next launch resurrects an
  /// already-saved trip).
  ActiveTripRepository? resolveActive() {
    final override = _activeOverride;
    if (override != null) return override;
    if (!Hive.isBoxOpen(ActiveTripRepository.boxName)) return null;
    try {
      return ActiveTripRepository(
        sampleWal: ActiveTripSampleWal.instance,
        box: Hive.box<String>(ActiveTripRepository.boxName),
      );
    } catch (e, st) {
      log.error(e, st, layer: ErrorLayer.storage, context: const {'where': 'DroppedSessionManager active repo'});
      return null;
    }
  }

  /// Persist the in-progress trip snapshot to the paused-trips box on drop
  /// (#797 phase 1). Fire-and-forget; Hive errors are logged by the repo
  /// and must not throw back into the scheduler callback.
  void savePausedSnapshot(DroppedSessionHost host, {required DateTime at}) {
    final repo = resolvePaused();
    final id = host.sessionId;
    if (repo == null || id == null) return;
    unawaited(repo.save(PausedTripEntry(
      id: id,
      vehicleId: host.vehicleId,
      vin: host.vin,
      summary: host.buildInProgressSummary(),
      odometerStartKm: host.odometerStartKm,
      odometerLatestKm: host.odometerLatestKm,
      pausedAt: at,
      // #1004 phase 4-WAL — flag persists so the launch-time recovery
      // service knows whether to bump the launcher-icon badge if the app
      // is killed before the grace timer fires.
      automatic: host.automatic,
    )));
  }

  /// Delete this session's paused-trips row — best-effort, no-op when
  /// the session has no id.
  void deletePausedRow(String? sessionId) {
    if (sessionId == null) return;
    unawaited(resolvePaused()?.delete(sessionId));
  }

  /// Grace-window finalisation persistence (#797): write the partial into
  /// trip-history (with the still-live buffer + GPS diagnostics + the
  /// automatic flag, #2291), then delete the paused row and clear the WAL.
  /// #4311 — the two deletes run ONLY once the history write landed: while
  /// the trip is not in history, those rows are the only copy a relaunch
  /// can recover. The lifecycle flag flips + emit stay on the manager.
  Future<bool> finaliseToHistory(
    DroppedSessionHost host, {
    String? dropReason,
  }) async {
    final id = host.sessionId;
    final historyRepo = resolveHistory();
    if (historyRepo == null || id == null) return false;
    try {
      final saved = await historyRepo.save(TripHistoryEntry(
        id: id,
        vehicleId: host.vehicleId,
        summary: host.buildFinalSummary(),
        samples: await host.collectAllSamples(), // #3878
        gpsSampleDiagnostics: host.capturedGpsSampleDiagnostics,
        automatic: host.automatic,
        // #3795 — the link never came back and the grace elapsed; the
        // drop reason that started it is the supplementary detail.
        termination: TripTermination(
          TripTerminationReason.graceWindowExpiry,
          detail: dropReason,
        ),
      ));
      if (!saved) return false;
    } catch (e, st) {
      log.error(e, st, layer: ErrorLayer.storage, context: const {'where': 'DroppedSessionManager grace finalise'});
      return false;
    }
    deletePausedRow(id);
    // #3250 — clear the active-trip WAL: this trip is now in history, so the
    // launch-time recovery must not resurrect it as a paused session.
    await resolveActive()?.clearSnapshot(expectedId: id);
    return true;
  }
}
