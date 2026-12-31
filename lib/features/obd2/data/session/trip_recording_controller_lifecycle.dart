// Copyright (c) 2026 Florian DITTGEN
// SPDX-License-Identifier: AGPL-3.0-or-later

part of 'trip_recording_controller.dart';

/// Public lifecycle surface of [TripRecordingController], extracted
/// from the controller file as a `part` mixin so it keeps
/// private-member access while the controller stays under the #1680
/// file-length cap (sanctioned #3760 decomposition — move-only,
/// behaviour preserved): the live / state streams, [currentState],
/// [pause] / [resume], the #2524 [replaceService] swap, [start] and
/// [stop].
mixin _TripRecordingLifecycle
    on _TripRecordingTransportGuard, _TripRecordingEmit, _TripRecordingSummary {
  /// Live metrics stream — subscribe to update the recording UI.
  Stream<TripLiveReading> get live => _liveController.stream;

  /// State-transition stream (#797 phase 1). Emits the new state on
  /// every controller-driven transition (start → recording, pause →
  /// paused, drop → pausedDueToDrop, resume → recording, grace →
  /// stopped, manual stop → stopped). Phase 2 binds this to the UI
  /// reaction; phase 1 just needs it observable.
  Stream<TripRecordingControllerState> get stateChanges =>
      _stateController.stream;

  /// Current logical state. Mirrors [stateChanges] for callers that
  /// want a pull-style read (widget tests, initial value).
  /// #4162 — ONE precedence: this is a projection of [TripRunState.phase],
  /// which documents why the pauses outrank the #2565 degrade.
  TripRecordingControllerState get currentState => switch (_run.phase) {
        TripRunPhase.finished => TripRecordingControllerState.stopped,
        TripRunPhase.idle => TripRecordingControllerState.idle,
        TripRunPhase.pausedByDrop => TripRecordingControllerState.pausedDueToDrop,
        TripRunPhase.pausedByUser => TripRecordingControllerState.paused,
        TripRunPhase.degradedGpsOnly =>
          TripRecordingControllerState.degradedGpsOnly,
        TripRunPhase.running => TripRecordingControllerState.recording,
      };

  bool get isRecording => _run.isRecording;
  bool get isPaused => _run.isPaused;
  bool get isPausedDueToDrop => _run.pausedDueToDrop;
  bool get isActive => _run.started;

  /// Pause the polling loop without tearing down the recorder: the
  /// scheduler stops (no Bluetooth chatter while the user looks away), the
  /// emit timer keeps ticking so a frozen reading still flushes, and
  /// [resume] restarts it. Returns whether it paused (#4312) — false when
  /// not running, or already paused either way (a drop pause included).
  bool pause() {
    if (!_run.pauseByUser()) return false;
    ++_serviceGeneration; // reject reads from before this pause
    _fullDiag?.mark('pause');
    _scheduler?.stop();
    _emitState();
    return true;
  }

  /// Resume a paused recording. Works from both user-pause and
  /// drop-pause states. Idempotent; no-op if not paused.
  Obd2Service? _dropResumeWork;
  int? _dropResumeGeneration;

  void resume() {
    if (!_run.isPaused || _run.stopped) return;
    if (_run.pausedDueToDrop) {
      if (_needsReattach || !_service.isConnected) {
        _droppedSession.resumeWithGpsOrWait();
        if (!_run.pausedDueToDrop) {
          _run.clearUserPause();
          _emitState();
        }
        return;
      }
      if (_service.busProbe != Obd2BusProbeResult.answered) {
        final service = _service;
        if (identical(_dropResumeWork, service) &&
            _dropResumeGeneration == _serviceGeneration) {
          return;
        }
        _dropResumeWork = service;
        _dropResumeGeneration = _serviceGeneration;
        unawaited(_finishDropResume(service, _serviceGeneration));
        return;
      }
    }
    _resumeConfirmed();
  }

  Future<void> _finishDropResume(Obd2Service service, int generation) async {
    try {
      final answered = await _ensureVehicleProtocol(where: 'drop-resume');
      if (_run.stopped || !_run.pausedDueToDrop ||
          generation != _serviceGeneration || !identical(service, _service)) {
        return;
      }
      if (answered) {
        _resumeConfirmed();
      } else {
        _droppedSession.retryPausedRecovery();
      }
    } finally {
      if (identical(_dropResumeWork, service) &&
          _dropResumeGeneration == generation) {
        _dropResumeWork = null;
      }
    }
  }

  void _resumeConfirmed() {
    _fullDiag?.mark('resume', {'afterDrop': _run.pausedDueToDrop});
    if (_run.pausedDueToDrop) {
      // Cancel the grace timer + clear the drop-reaction reason.
      _droppedSession.cancelGrace();
      _run.clearDropPause();
      // #1330 phase 3 — clear the silent-failure latch so a
      // post-resume stretch of nulls can fire again. Without this,
      // a user who resumes after a silent-failure drop and then hits
      // a fresh silent failure would never get a second snackbar.
      _dropDetector.reset();
      // Stop any scanner still running after a manual resume.
      unawaited(_droppedSession.stopReconnectScanner());
      _droppedSession.clearPausedTripRow();
      // #2671 — a drop-pause gated the scheduler's dispatch (pauseScheduler);
      // the link is back, so re-open it + reset the per-PID failure streaks
      // before the timer resumes ticking.
      _scheduler?.resume();
    }
    _run.clearUserPause();
    // #3783 — a drop-resume runs on a freshly-redialed link whose
    // session may lack a negotiated protocol (warm cache ⇒ no 0100 at
    // connect); gate the cadence behind the quiet-window establishment.
    _startSchedulerWithProtocolGate('resume');
    _emitState();
  }

  /// Generous vs the ~2.5 s ISO 9141 5-baud init plus one #3575
  /// recovery pass.
  static const Duration _reconnectGrace = Duration(seconds: 8);

  void replaceService(Obd2Service service) {
    if (_run.stopped) return;
    ++_serviceGeneration;
    _needsReattach = false;
    _awaitingFreshEngineData = true;
    final old = _service;
    _service = service;
    _fullDiag?.mark('service-rebound');
    // #3784 — the snapshot layer holds its own reference; without the
    // rebind its support gates kept evaluating the dead original.
    _liveSampleSnapshot.rebindService(service);
    // Re-arm grace even when the adapter reconnects on the same instance.
    _reconnectGraceUntil = _now().add(_reconnectGrace);
    // #2907 — the reconnected link is healthy: clear the drop detector's
    // error window (incl. any dead-transport short-circuits the [_runTransport]
    // gate logged against the OLD service) so the first poll on the new live
    // transport starts clean instead of re-tripping a drop. The scanner resume
    // path also resets it, but doing it AT the swap makes recovery robust to
    // swap-vs-resume call ordering.
    _dropDetector.reset();
    // #3776 — re-arm the #3602 staleness fence with a fresh window: the
    // latch only clears on a real parse, so a reconnect onto a link that
    // ALSO stays silent could never fire a second drop (the trip froze
    // unhandled). Anchoring "fresh" at the swap gives the new link the
    // full staleness window, after which the fence fires again and the
    // recovery cycle re-runs — bounded, convergent.
    _engineFence.onFreshParse(_now());
    _sessionJournal.add(
      RecordingSessionEventKind.serviceRebound,
      detail: identical(old, service) ? 'same instance' : null,
    );
    if (identical(old, service)) return;
    // #3776 — never close a supervisor-owned link (the owner keeps
    // supervising it; a deliberate close here would be invisible to it).
    if (_isLinkSupervised?.call(old) ?? false) return;
    // Tear down the abandoned link off the hot path. `disconnect()` is
    // idempotent and never throws for the typed-closed states, but guard
    // anyway — the old transport is already dead, so any error here is
    // expected and must not reach the user error log.
    unawaited(() async {
      try {
        await old.disconnect();
      } catch (e, st) {
        log.warn('TripRecordingController.replaceService: old service disconnect '
            'failed (already dead)',
            error: e, stack: st, layer: ErrorLayer.other);
      }
    }());
  }

  /// Start polling. Reads the odometer and VIN ONCE to pin trip
  /// identity; subsequent ticks are scheduled per-PID by
  /// [PidScheduler]. Safe to call multiple times — no-op when already
  /// recording, or once stopped. #4344 — every await is [TripRunState.alive].
  Future<void> start() async {
    if (_run.started || _run.stopped) return;
    _run.begin();
    _startedAt = _now();
    // #3797 — anchor the lifecycle timeline at t=0 BEFORE any OBD work,
    // so a session that dies during protocol establishment or the
    // identity reads still exports a timeline that shows how far it got.
    // (the auto-vs-manual flag rides the entry + the export's session
    // block, so the timeline needn't repeat it)
    _sessionJournal.start(at: _startedAt);
    await _fullDiag?.begin(journal: _sessionJournal); // before any OBD work
    // #3858 (Epic #3855) — the vehicle's power state decides how a
    // recording begins. EVs have no rpm to trust; tell the model.
    final power = Obd2VehiclePower.instance;
    power.evMode = _vehicle?.type == VehicleType.ev;
    if (_service.busProbe == Obd2BusProbeResult.probedSilent) {
      power.noteBusSilent();
      if (!await _run.alive(_service.readBatteryVoltageV())) return;
    }
    if (_service.busProbe == Obd2BusProbeResult.probedSilent &&
        !power.engineRunning) {
      // Engine off at start: GPS-first. NO `0100` (the quiet-window
      // establishment would re-send it into a silent bus — the #3575
      // livelock trigger), no odometer / VIN / fuel-type reads (they are
      // bus traffic too and would only time out). The scheduler is built
      // and wired but NOT started; the emit loop records GPS samples and
      // watches the adapter's voltage, and the engine transition runs
      // the whole deferred start — protocol, identity, polling.
      BreadcrumbCollector.add(
        'OBD2 recording: engine off at start — GPS-first, waiting for '
        'the engine (#3858)',
        detail: power.detail,
      );
      _scheduler = _schedulerOverride ?? _buildScheduler();
      _subscribeAllTiers(_scheduler!);
      _parkedWatch.armEngineOffSince(_startedAt);
      _droppedSession.enterEngineOffWait();
      _emitTimer = Timer.periodic(_pollInterval, (_) => _emit());
      _emitState();
      return;
    }
    // #3783 — establish the vehicle protocol BEFORE any OBD read: with a
    // warm supported-PID cache the connect ran no `0100`, so the session
    // may have NO negotiated protocol — the odometer/VIN reads below
    // would then trigger the ELM auto-search, time out, burn ElmSession
    // timeout strikes, and the poll cadence would livelock the search
    // (#3577) for the rest of the trip. One quiet window here fixes all
    // of them at once. No-op when the bus is already confirmed.
    final protocolReady = await _ensureVehicleProtocol(where: 'trip-start');
    if (_run.stopped) return;
    if (!protocolReady) {
      _scheduler = _schedulerOverride ?? _buildScheduler();
      _subscribeAllTiers(_scheduler!);
      _emitTimer = Timer.periodic(_pollInterval, (_) => _emit());
      // With a silent ECU, no identity/diagnostic/ordinary PID reads are
      // valid. GPS can carry this trip; otherwise keep its paused snapshot.
      _droppedSession.handleDrop(reason: TripDropReason.silentFailure);
      return;
    }
    if (!await _run.alive(_readTripIdentity())) return;
    if (!await _run.alive(_fullDiagSnapshot('start'))) return; // #4550

    _scheduler = _schedulerOverride ?? _buildScheduler();
    _subscribeAllTiers(_scheduler!);
    _scheduler!.start();

    _emitTimer = Timer.periodic(_pollInterval, (_) => _emit());
    _emitState();
  }

  /// #3382 — odometer + VIN (#814) reads time-bounded
  /// (obd2_trip_start_budgets) so a slow/silent adapter degrades them to
  /// null and the trip still starts. #3858 — runs once per session, at
  /// start on a live bus or at the engine transition of a recording that
  /// began with the engine off.
  @override
  Future<void> _readTripIdentity() async {
    if (!_identity.claim()) return;
    final service = _service;
    final generation = _serviceGeneration;
    bool current() => !_run.stopped && !_run.isPaused &&
        generation == _serviceGeneration && identical(service, _service);
    final odometer = await boundedStartRead(
        service.readOdometerKm(), kObd2TripStartOdometerBudget);
    if (!current()) return;
    _odometer.recordStart(odometer, _now());
    final vin = await boundedStartRead(
        readTripVinOnce(service), kObd2TripStartVinBudget);
    if (!current()) return;
    _vin = vin;
    // #3429 — fuel-type discovery stays off the hot path.
    unawaited(boundedStartRead(service.readFuelType(),
        kObd2TripStartFuelTypeBudget).then((k) {
      if (current()) _liveSampleSnapshot.sessionFuelTypeKey = k;
    }));
  }

  /// #3862 — the driver answered "Keep" on the parked prompt: stay
  /// recording, do not ask again this session.
  void dismissParkedPrompt() {
    _parkedWatch.dismiss();
    _emitState();
  }

  /// Stop the polling loop and return the accumulated summary.
  /// Idempotent — calling twice returns the same summary.
  ///
  /// The returned [TripSummary] carries the final [currentDistanceKm]
  /// (#800) — which prefers the real odometer delta over the recorder's
  /// integrated-speed number — and a [TripSummary.distanceSource] flag
  /// distinguishing the two. This lets the fill-up flow and analytics
  /// decide whether the km figure is ground truth or an estimate.
  /// #3795/#3797 — record HOW this session ended, before [stop] tears the
  /// controller down. Idempotent-by-first-writer: the first attribution
  /// wins, so a specific cause (a grace expiry, a watchdog abort) is never
  /// overwritten by the generic user-stop that may follow it.
  void noteTermination(TripTermination termination) {
    if (_termination != null) return;
    _termination = termination;
    _sessionJournal.add(
      RecordingSessionEventKind.ended,
      detail: termination.detail == null
          ? termination.reason.name
          : '${termination.reason.name}: ${termination.detail}',
    );
  }

  /// The recorded end of this session, or null while it is still running
  /// (or if it ended without any site attributing a cause).
  TripTermination? get termination => _termination;

  Future<TripSummary>? _stopInFlight;
  bool _stopSnapshotRequested = false;

  /// Freeze the trip before the pipeline reads the final WAL and odometer.
  /// False means another terminal path already owns it.
  bool freezeForStop() {
    if (_run.stopped) return false;
    _stopSnapshotRequested = _run.isRecording && !_run.degradedGpsOnly;
    _haltSampling();
    return true;
  }

  Future<bool>? get autoFinalisation => _droppedSession.terminalFinalisation;

  Future<TripSummary> stop({List<TripSample>? allSamples}) =>
      _stopInFlight ??= _stopOnce(allSamples: allSamples);

  Future<TripSummary> _stopOnce({List<TripSample>? allSamples}) async {
    _allSamplesForFinalise = allSamples;
    // #1925 — finalise the opt-in OBD2 debug session so its summary
    // (duration, reconnects, data gaps) is complete for export.
    Obd2DebugSessionRecorder.endSession();
    freezeForStop();
    final automaticSave = autoFinalisation;
    if (automaticSave != null) await automaticSave;
    if (_stopSnapshotRequested) await _fullDiagSnapshot('stop'); // #4550
    await _droppedSession.stopReconnectScanner();
    _dropDetector.reset();
    _emitState();
    if (!_stateController.isClosed) {
      await _stateController.close();
    }
    if (!_liveController.isClosed) {
      await _liveController.close();
    }
    _distance.publishGateRejectionTally(); // #3253 — once-per-trip tally
    final summary = _finaliseSummary();
    await _fullDiag?.end(reason: _termination?.reason.name); // #4548
    return summary;
  }

  /// #4329 — the trip is over, and nothing samples it or fires after it
  /// (#1904/#2188 windows); `end()` clears the #2565 degrade too.
  void _haltSampling() {
    _run.end();
    _scheduler?.stop();
    _emitTimer?.cancel();
    _emitTimer = null;
    _droppedSession.cancelAllTimers();
  }

  @override
  void _emitState() {
    if (_stateController.isClosed) return;
    _stateController.add(currentState);
  }
}
