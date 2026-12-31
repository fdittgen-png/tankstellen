// Copyright (c) 2026 Florian DITTGEN
// SPDX-License-Identifier: AGPL-3.0-or-later

part of 'trip_recording_provider.dart';

/// #3760 — the pause / resume / stop / reset lifecycle boundaries, the
/// #2274 connecting- and #2548 saving-phase transitions, and the
/// app-lifecycle hooks, split out of `trip_recording_provider.dart` as
/// a `part` mixin (move-only, behaviour preserved). Constrained `on`
/// the sibling mixins so the stop/resume salvage paths keep reaching
/// the recovered-snapshot finalisation and the WAL flush helpers.
mixin _TripRecordingLifecycle
    on
        _$TripRecording,
        _TripRecordingCore,
        _TripRecordingSnapshot,
        _TripRecordingPersist {
  /// #2274 concern 2 — enter the transient "connecting" phase so the
  /// recording screen can be pushed IMMEDIATELY (mirroring the GPS-only
  /// path) and resolve the connect+prime in-place, instead of the
  /// trajets tab blocking on connect before navigating. Records the
  /// vehicle id + start time up-front so the recording screen's
  /// auto-pin / unpinned-warning logic resolves the right vehicle while
  /// the link is still warming.
  ///
  /// No-op when a trip is already active or another start is in
  /// progress — the caller falls through to its already-active branch.
  int? enterConnecting({String? vehicleId}) {
    if (state.isActive || _startInProgress || _stopInFlight != null ||
        state.isConnecting) {
      return null;
    }
    final generation = ++_connectGeneration;
    _lastTrip.begin(
      vehicleId: vehicleId ?? _tryReadActiveVehicle()?.id,
      startedAt: DateTime.now(),
    );
    _publish(const TripRecordingState(
      phase: TripRecordingPhase.connecting,
      connectStage: TripStartStage.connectingAdapter,
    ), 'enterConnecting');
    return generation;
  }

  bool ownsConnectGeneration(int generation) => generation == _connectGeneration;

  bool isCurrentConnectAttempt(int generation) =>
      ref.mounted && generation == _connectGeneration && state.isConnecting;

  void setConnectAttemptStage(TripStartStage stage, int generation) {
    if (isCurrentConnectAttempt(generation)) setConnectStage(stage);
  }

  void cancelConnectAttempt(int generation) {
    if (isCurrentConnectAttempt(generation)) cancelConnecting();
  }

  /// #2274 concern 2 — advance the inline connect progress shown on the
  /// recording screen while [TripRecordingPhase.connecting]. No-op once
  /// the trip has gone active (the live metrics have taken over).
  void setConnectStage(TripStartStage stage) {
    if (state.phase != TripRecordingPhase.connecting) return;
    _publish(state.copyWith(connectStage: stage), 'setConnectStage');
  }

  /// #2548 — enter / advance the transient (non-active)
  /// [TripRecordingPhase.saving] phase shown while a stopped trip is
  /// wrapped up. The stop-side mirror of [setConnectStage]: each
  /// pipeline's `stop()` calls it before its major teardown beats. The
  /// final state write at the end of `stop()` is unchanged.
  void setSaveStage(TripSaveStage stage) {
    _publish(state.copyWith(phase: TripRecordingPhase.saving, saveStage: stage),
        'setSaveStage');
  }

  /// #2274 concern 2 — abandon a connecting session (connect failed, or
  /// the user backed out before the link came up). Returns to idle so
  /// the trajets tab CTA reverts to "Start recording". No-op once the
  /// trip has gone active.
  void cancelConnecting() {
    if (state.phase != TripRecordingPhase.connecting) return;
    ++_connectGeneration; // invalidates all older coordinator completions
    _publish(const TripRecordingState(), 'cancelConnecting');
    if (_startInProgress && _pipelineSlot.pipeline != null) unawaited(stop());
  }

  void pause() {
    if (!state.isActive) return;
    // #2227 — delegate the live pause to the active pipeline. The
    // GPS-only pipeline is a no-op (its position stream keeps running);
    // the OBD2 pipeline pauses the controller. Only flip the phase when a
    // live recording was actually paused.
    if (_pipelineSlot.pipeline?.pause() ?? false) {
      _publish(state.copyWith(phase: TripRecordingPhase.paused), 'pause');
    }
  }

  /// #3862 — "Keep": stay recording, do not ask again this session.
  void dismissParkedPrompt() {
    _pipelineSlot.pipeline?.dismissParkedPrompt();
    _publish(state.copyWith(parkedPromptDue: false), 'dismissParkedPrompt');
  }

  void resume() {
    // #2227 — a live pipeline owns the controller. Mirror the original
    // ordering exactly: the phase guard is checked BEFORE the controller
    // is resumed, so resume() is a no-op while recording.
    final obd2 = _obd2;
    if (obd2 != null && obd2.controller != null) {
      if (state.phase != TripRecordingPhase.paused &&
          state.phase != TripRecordingPhase.pausedDueToDrop) {
        return;
      }
      // The pipeline publishes the controller's actual state, including a
      // still-paused or GPS-degraded recording after a failed recovery.
      obd2.resume();
      return;
    }
    // #1347 — cold-start recovery left us with a snapshot but no
    // controller / pipeline. The pause banner's Resume button reaches us
    // here; without this path the tap is a silent no-op and the captured
    // samples are stranded in Hive forever. True "continue recording"
    // requires re-pairing the OBD2 adapter (out of scope — see the #1347
    // follow-up issue); the minimum correct behaviour is to finalise the
    // snapshot into trip history so the partial drive is preserved.
    if (_activeSnapshot != null &&
        state.phase == TripRecordingPhase.pausedDueToDrop) {
      unawaited(stop());
    }
  }

  /// Stop the polling loop, refresh the odometer one last time,
  /// release the service, and return the accumulated [TripSummary].
  /// Safe to call when no trip is active — returns a default empty
  /// summary so callers don't have to null-check.
  ///
  /// [automatic] flags the saved [TripHistoryEntry] as auto-recorded
  /// (#1004 phase 2a). Defaults to `false` so existing manual call
  /// sites keep their behaviour unchanged. The hands-free
  /// [AutoTripCoordinator] calls [stopAndSaveAutomatic] (the typed
  /// wrapper below) so the launcher-icon badge increments only when
  /// the coordinator was the one that decided to save.
  Future<StoppedTripResult>? _stopInFlight;

  Future<StoppedTripResult> stop({bool automatic = false}) =>
      _stopInFlight ??= _stopOnce(automatic: automatic).whenComplete(() {
        _stopInFlight = null;
      });

  Future<StoppedTripResult> _stopOnce({required bool automatic}) async {
    // #2190 / #2227 — both modes run a [RecordingPipeline] now (OBD2 and
    // GPS-only). Delegate the full teardown — the OBD2 pipeline owns the
    // controller / service / subscriptions and drives the WAL clear
    // through the host; the GPS-only pipeline owns its Geolocator stream.
    final pipeline = _pipelineSlot.pipeline;
    if (pipeline != null) {
      final autoFinalised = _obd2?.controller?.autoFinalisation != null;
      final result = await pipeline.stop(automatic: automatic);
      // Released only AFTER the teardown: the persist path inside `stop()`
      // reaches the live controller through the slot to read the captured
      // sample buffer, and an empty slot saves a trip with no samples.
      _pipelineSlot.release();
      _recordEndOdometer(result); // #3877
      if (result.saveFailed && (autoFinalised || _retryOnlySnapshot) && _activeSnapshot != null) {
        _retryOnlySnapshot = true;
        final id = _activeSnapshot!.id;
        final recovered = await _resolveActiveRepo()?.loadSnapshotWithSamples();
        if (recovered != null && recovered.id == id) {
          restoreFromSnapshot(recovered);
        } else {
          restoreFromSnapshot(_activeSnapshot!);
        }
      }
      return result;
    }
    // #1347 — cold-start recovery left us with a snapshot on disk but no
    // pipeline. The pause banner's End button reaches us here; without
    // this path the tap silently throws away the captured samples
    // (`StoppedTripResult.empty()` and a zero-state reset). Salvage the
    // snapshot into trip history so the user keeps their partial drive.
    if (_activeSnapshot != null &&
        state.phase == TripRecordingPhase.pausedDueToDrop) {
      return _finalizeRecoveredSnapshot();
    }
    // #4329 — a Stop on a trip the controller finished keeps its summary.
    if (state.phase != TripRecordingPhase.finished) {
      _publish(const TripRecordingState(), 'stop without a trip');
    }
    return const StoppedTripResult.empty();
  }

  /// #3877 — persist the end-of-trip odometer per vehicle so the next
  /// fill-up form can prefill it (the car's reading, or reading + distance
  /// driven since when the stop came with the engine already off).
  void _recordEndOdometer(StoppedTripResult result) {
    final km = result.endOdometerKm;
    final vehicleId = _lastTrip.vehicleId;
    if (km == null || vehicleId == null || vehicleId.isEmpty) return;
    unawaited(ref.read(vehicleOdometerSnapshotStoreProvider).write(
          vehicleId,
          VehicleOdometerSnapshot(
            km: km,
            at: ref.read(appClockProvider).now(),
            source: result.endOdometerIsReading
                ? VehicleOdometerSource.obd2
                : VehicleOdometerSource.obd2Estimate,
          ),
        ));
  }

  /// Typed entry point for the hands-free [AutoTripCoordinator]
  /// (#1004 phase 2a). Forwards to [stop] with `automatic: true` so
  /// the saved [TripHistoryEntry] is tagged as auto-recorded and the
  /// launcher-icon badge increments. Kept as a thin wrapper so the
  /// coordinator binds to a stable, no-arg `Future<void>` seam — the
  /// internal stop signature can grow more flags later without
  /// breaking the coordinator's call site.
  Future<void> stopAndSaveAutomatic() async {
    await stop(automatic: true);
  }

  /// Return to idle — used after the caller consumes the
  /// [StoppedTripResult] (saves as fill-up or discards).
  ///
  /// Keeps [lastTripVehicleId] / [lastTripStartedAt] intact so the
  /// subsequent fill-up save path can still resolve the link-window
  /// (#888) after the user lands back on the fill-up screen.
  void reset() {
    if (_stopInFlight != null || _retryOnlySnapshot) return; // never discard a failed save
    // #1303 — discarding a trip (a running one, or one handed back after a
    // process death) drops its WAL row, or the next launch hands it back.
    // #4328 — a STOPPED trip's rows are its save's: gone once the write
    // landed, KEPT after a failed one (the screen resets after every stop).
    final discards = _pipelineSlot.pipeline != null ||
        state.phase == TripRecordingPhase.pausedDueToDrop;
    _publish(const TripRecordingState(), 'reset');
    if (discards) unawaited(_clearActiveSnapshot());
  }

  /// Lifecycle hook entry point — called by the wiring layer's
  /// [WidgetsBindingObserver] when the host app transitions into
  /// the background. We force-flush so the latest sample buffer
  /// is on disk before the OS has a chance to kill us.
  ///
  /// No-op when no trip is active (the snapshot is null) so the
  /// hook is safe to fire on every backgrounding regardless of
  /// recording state.
  Future<void> onAppBackgrounded() async {
    if (!state.isActive) return;
    // #3438 — a GPS-only recording force-flushes its WAL too (previously
    // only the OBD2 snapshot below flushed; a kill lost the debounce
    // window). Concrete-type dispatch mirrors [debugAppendObd2SampleToGpsOnly].
    final pipeline = _pipelineSlot.pipeline;
    if (pipeline is GpsOnlyRecordingPipeline) pipeline.onAppBackgrounded();
    if (_obd2?.controller == null) return;
    await _flushActiveSnapshot(force: true);
  }
}
