// Copyright (c) 2026 Florian DITTGEN
// SPDX-License-Identifier: AGPL-3.0-or-later

part of 'trip_recording_controller.dart';

/// Adapts [TripRecordingController]'s recording loop to the narrow
/// [DroppedSessionHost] seam the drop-recovery state machine needs
/// (#2188). Lives in the same library as the controller so it can
/// delegate to its private lifecycle flags + collaborators without
/// widening the controller's public API.
///
/// Every method here is a thin pass-through; the behaviour-preserving
/// extraction lives in [DroppedSessionManager]. The adapter exists only
/// so the manager stays unit-testable against a fake host while
/// production wires the real controller.
class _DroppedSessionHostAdapter implements DroppedSessionHost {
  _DroppedSessionHostAdapter(this._c);

  final TripRecordingController _c;

  @override
  void stopScheduler() => _c._scheduler?.stop();

  // #3797 — the adapter mediates every scheduler gating call, so it is the
  // complete place to journal them: the manager's drop path AND any other
  // caller land here, and the timeline shows exactly when PID dispatch was
  // closed and re-opened relative to the drop that caused it.
  @override
  void pauseScheduler() {
    _c._sessionJournal.add(RecordingSessionEventKind.schedulerPaused);
    _c._scheduler?.pause();
  }

  @override
  void resumeScheduler() {
    _c._sessionJournal.add(RecordingSessionEventKind.schedulerResumed);
    _c._scheduler?.resume();
  }

  @override
  void disconnectDroppedService() {
    final svc = _c._service;
    _c._needsReattach = true;
    _c._awaitingFreshEngineData = true;
    ++_c._serviceGeneration;
    // #3776 (Epic #3775) — a supervisor-owned link is NEVER closed by
    // the trip layer: the deliberate close is suppressed from the drop
    // signal, so the owner would keep believing a dead socket is ready
    // (the exact guard the auto-record layer has always had — see
    // auto_trip_session_opener). Hand the corpse to the owner instead:
    // it closes the socket and redials through its own ladder.
    if (_c._reportSupervisedLinkDead?.call(svc, 'trip-drop') ?? false) {
      return;
    }
    // #2524 — unsupervised link: fail the dead transport's stranded
    // `_pending` + close its channel off the hot path. Best-effort; the
    // link is already gone.
    unawaited(() async {
      try {
        await svc.disconnect();
      } catch (e, st) {
        log.warn('TripRecordingController: dropped-service disconnect failed '
            '(already dead)',
            error: e, stack: st, layer: ErrorLayer.other);
      }
    }());
  }

  @override
  void startScheduler() =>
      // #3783 — the manager's reconnect-resume restarts polling on a
      // freshly-redialed link; the cadence must wait for a negotiated
      // vehicle protocol or it livelocks the ELM auto-search (#3577).
      _c._startSchedulerWithProtocolGate('reconnect-resume');

  @override
  void resetDropDetector() => _c._dropDetector.reset();

  @override
  void clearDropDetectorErrorWindow() => _c._dropDetector.clearErrorWindow();

  @override
  void noteSessionEvent(RecordingSessionEventKind kind, {String? detail}) =>
      _c._sessionJournal.add(kind, detail: detail);

  @override
  void emitState() => _c._emitState();

  @override
  void resumeFromReconnect() => _c.resume();

  @override
  TripSummary buildInProgressSummary() => _c._recorder.buildSummary();

  @override
  TripSummary buildFinalSummary() => _c._finaliseSummary();

  @override
  bool get pausedDueToDrop => _c._run.pausedDueToDrop;
  @override
  set pausedDueToDrop(bool value) => _c._run.setPausedDueToDrop(value);

  @override
  bool get degradedGpsOnly => _c._run.degradedGpsOnly;
  @override
  set degradedGpsOnly(bool value) => _c._run.setDegradedGpsOnly(value);

  @override
  bool get gpsAlive => GpsOnlySampleBuilder.gpsAlive(
        lastGpsFixAt: _c._gpsEndedAt,
        now: _c._now(),
        window: TripRecordingController._gpsAliveWindow,
      );

  @override
  bool get stopped => _c._run.stopped;

  @override
  bool get started => _c._run.started;
  @override
  void finalise() => _c._haltSampling(); // #4329 — not the run alone

  @override
  bool get paused => _c._run.paused;

  @override
  String? get sessionId => _c._sessionId;

  @override
  String? get vehicleId => _c._vehicleId;

  @override
  String? get vin => _c._vin;

  @override
  double? get odometerStartKm => _c._odometer.startKm;

  @override
  double? get odometerLatestKm => _c._odometer.latestKm;

  @override
  bool get automatic => _c._automatic;

  @override
  Future<List<TripSample>> collectAllSamples() async {
    final reader = _c._allSamplesReader; // #3878
    if (reader == null) return List.unmodifiable(_c._sampleBuffer.capturedSamples);
    return reader();
  }

  @override
  List<TripSample> get capturedSamples => _c._sampleBuffer.capturedSamples;

  @override
  List<GpsSampleDiagnostic> get capturedGpsSampleDiagnostics =>
      _c._sampleBuffer.capturedGpsSampleDiagnostics;
}
