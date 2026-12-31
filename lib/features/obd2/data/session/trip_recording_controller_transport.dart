// Copyright (c) 2026 Florian DITTGEN
// SPDX-License-Identifier: AGPL-3.0-or-later

part of 'trip_recording_controller.dart';

/// Scheduler wiring + drop-detection transport guard for
/// [TripRecordingController], extracted from the controller file as a
/// `part` mixin so it keeps private-member access while the controller
/// stays under the #1680 file-length cap (sanctioned #3760 decomposition
/// — move-only, behaviour preserved): the [PidScheduler] construction,
/// the #3575 quiet-window protocol recovery, the #797/#1904 retrying
/// transport wrapper, and the silent-failure parse observer.
mixin _TripRecordingTransportGuard on _TripRecordingSessionState {
  /// #3625 — hold drop detectors while a freshly adopted K-line link
  /// establishes its vehicle protocol. The service swap is in lifecycle.dart.
  DateTime? _reconnectGraceUntil;

  // ---------------------------------------------------------------------------
  // Scheduler wiring
  // ---------------------------------------------------------------------------

  /// #3783 — reliability-first cadence (user directive 2026-08-25:
  /// reliability outranks sample rate). K-line buses (ELM DPN 3 =
  /// ISO 9141-2, 4/5 = KWP) run at 10.4 kbaud and sustain only ~4–6
  /// requests/s; the default 100 ms tick saturates the half-duplex
  /// queue, starves the keepalive, and pressures every recovery window.
  /// On a known K-line protocol the tick relaxes to 300 ms (~3 req/s —
  /// inside the bus's real budget); CAN keeps the fast cadence. A test
  /// override that is already slower is respected.
  static const Set<String> _kLineProtocolDigits = {'3', '4', '5'};
  static const Duration _kLineTickRate = Duration(milliseconds: 300);

  Duration get _effectiveSchedulerTickRate {
    final digit = _service.negotiatedProtocolDigit;
    final kLine = digit != null && _kLineProtocolDigits.contains(digit);
    if (kLine && _kLineTickRate > _schedulerTickRate) return _kLineTickRate;
    return _schedulerTickRate;
  }

  PidScheduler _buildScheduler() {
    final tick = _effectiveSchedulerTickRate;
    if (tick != _schedulerTickRate) {
      BreadcrumbCollector.add(
        'OBD2 recording: K-line cadence',
        detail: 'tick ${tick.inMilliseconds}ms (#3783 reliability-first)',
      );
    }
    return PidScheduler(
      transport: _runTransport,
      tickRate: tick,
      clock: _now,
      onNoProtocolEpisode: () => unawaited(_recoverVehicleProtocol()),
    );
  }

  /// #3575 — quiet-window protocol recovery for the UNABLE-TO-CONNECT
  /// livelock: the scheduler signalled a sustained no-protocol reply
  /// streak (adapter connected before ignition-on → failed auto search →
  /// every command errs instantly, and the polling cadence keeps
  /// interrupting a restarted search). Pause polling so the `0100`
  /// search finally gets an uninterrupted window, re-run discovery, and
  /// resume. Throttled to one attempt per [_protocolRecoveryInterval] —
  /// the scheduler episode re-signals while the condition persists, so a
  /// car whose engine starts mid-trip recovers within a minute instead
  /// of erring for the whole drive (field log 2026-07-13, 21 min of
  /// 100% err at 0% completeness).
  Future<void>? _quietWork;
  bool get _protocolWorkInFlight => _quietWork != null;
  DateTime? _lastProtocolRecoveryAt;
  static const Duration _protocolRecoveryInterval = Duration(seconds: 45);

  Future<void> _recoverVehicleProtocol() async {
    if (_protocolWorkInFlight || _run.stopped || _run.isPaused) return;
    final now = _now();
    if (!intervalElapsed(
        _lastProtocolRecoveryAt, now, _protocolRecoveryInterval)) {
      return;
    }
    _lastProtocolRecoveryAt = now;
    final service = _service;
    final generation = _serviceGeneration;
    await _runProtocolWork('no-protocol episode (#3575)');
    if (!_run.stopped && !_run.isPaused && !_run.degradedGpsOnly &&
        generation == _serviceGeneration && identical(service, _service) &&
        service.busProbe != Obd2BusProbeResult.answered) {
      _onSilentFailure();
    }
  }

  /// #3783 — protocol-establishment gate: with a WARM supported-PID
  /// cache no `0100` ever runs at connect time, so the poll cadence used
  /// to start on a session whose vehicle protocol was never negotiated —
  /// on a K-line car the first poll triggered the ELM auto-search, the
  /// cadence interrupted it (#3577 livelock), and every fresh dial died
  /// the same way. Runs the quiet-window recovery ONCE before polling
  /// whenever the bus is not yet confirmed answering. Single-flight,
  /// not throttled: a rebind must not inherit an older cooldown.
  Future<bool> _ensureVehicleProtocol({required String where}) async {
    final service = _service;
    final generation = _serviceGeneration;
    // Join the current quiet window, never start protocol traffic in parallel
    // or inherit its verdict when the owner has replaced the service.
    final pending = _quietWork;
    if (pending != null) await pending;
    if (_run.stopped || generation != _serviceGeneration ||
        !identical(service, _service) || !service.isConnected) {
      return false;
    }
    if (service.busProbe != Obd2BusProbeResult.answered) {
      await _runProtocolWork('protocol establishment ($where)');
    }
    return !_run.stopped && generation == _serviceGeneration &&
        identical(service, _service) && service.isConnected && service.busProbe == Obd2BusProbeResult.answered;
  }

  /// Shared body of the two protocol-work entry points: pause polling so
  /// the `0100` search gets an uninterrupted window, HOLD the drop
  /// detectors + the staleness fence for exactly the duration of the
  /// work, then re-anchor the fence for the new cadence.
  Future<void> _runProtocolWork(String label) {
    final service = _service;
    final generation = _serviceGeneration;
    return _quietWindow(() async {
      if (_run.stopped || generation != _serviceGeneration ||
          !identical(service, _service)) {
        return;
      }
      _sessionJournal.add(RecordingSessionEventKind.protocolEstablish,
          detail: label);
      final recovered = await service.recoverVehicleProtocol();
      if (_run.stopped || generation != _serviceGeneration ||
          !identical(service, _service)) {
        return;
      }
      _sessionJournal.add(RecordingSessionEventKind.protocolVerdict,
          detail: recovered ? 'answered' : 'silent');
      BreadcrumbCollector.add(
        'OBD2 recording: $label',
        detail: recovered
            ? 'bus answered — polling runs with a live protocol'
            : 'bus still silent — recovery remains unverified',
      );
    });
  }

  /// #4550 — the quiet window shared by protocol work and the
  /// full-diagnostic snapshot (`ATH1` … `ATH0` must not interleave a poll).
  Future<void> _quietWindow(Future<void> Function() body) {
    final pending = _quietWork;
    if (pending != null) return pending;
    final scheduler = _scheduler;
    final service = _service;
    final generation = _serviceGeneration;
    scheduler?.pause();
    // Mark ownership before body starts; a second recovery joins this work.
    final work = Future<void>.microtask(body).whenComplete(() {
      _quietWork = null;
      if (_run.stopped || _run.isPaused || generation != _serviceGeneration ||
          !identical(service, _service) || !identical(scheduler, _scheduler)) {
        return;
      }
      _engineFence.onFreshParse(_now());
      // Never reopen dispatch for an abandoned lifecycle.
      if (scheduler?.isRunning ?? false) scheduler?.resume();
    });
    _quietWork = work;
    return work;
  }

  /// #4550 — the start/stop snapshot on a live link; no-op when off.
  Future<void> _fullDiagSnapshot(String phase) async {
    final diag = _fullDiag;
    if (diag == null || diag.liveOnly || !_service.isConnected || _protocolWorkInFlight) return;
    final service = _service;
    await _quietWindow(
        () => diag.snapshot(phase, service.sendCommand, now: _now));
  }

  /// The trip tiers plus, when opted in, the #4549 health plan.
  void _subscribeAllTiers(PidScheduler s) {
    _liveSampleSnapshot.subscribeAllTiers(s);
    _fullDiag?.subscribe(s, advertised: _service.isPidKnownSupported);
  }

  /// Before a resumed polling cadence, prove the protocol on this exact
  /// service. The timer is stopped while the gate is pending; a stale
  /// completion after stop/rebind cannot restart it.
  void _startSchedulerWithProtocolGate(String where) {
    final scheduler = _scheduler;
    if (scheduler == null || _run.stopped || _run.isPaused) return;
    final service = _service;
    if (!_protocolWorkInFlight && _identity.done && service.isConnected &&
        service.busProbe == Obd2BusProbeResult.answered) {
      scheduler.resume();
      scheduler.start();
      return;
    }
    scheduler.pause();
    scheduler.stop();
    unawaited(_finishSchedulerGate(scheduler, service, _serviceGeneration, where));
  }

  Future<void> _finishSchedulerGate(
    PidScheduler scheduler, Obd2Service service, int generation, String where,
  ) async {
    final answered = await _ensureVehicleProtocol(where: where);
    if (_run.stopped || _run.isPaused || generation != _serviceGeneration ||
        !identical(service, _service) || !identical(scheduler, _scheduler)) {
      return;
    }
    if (!answered) {
      // The drop manager already owns verification/backoff while on GPS.
      // Outside degradation, route a failed gate back to that same owner.
      if (!_run.degradedGpsOnly) _onSilentFailure();
      return;
    }
    if (!_identity.done) await _readTripIdentity();
    if (_run.stopped || _run.isPaused || generation != _serviceGeneration ||
        !identical(service, _service) || !identical(scheduler, _scheduler) ||
        !service.isConnected) {
      return;
    }
    scheduler.resume();
    scheduler.start();
  }

  /// Wrap [Obd2Service.sendCommand] with drop-detection bookkeeping
  /// (#797 phase 1). Successful reads reset the consecutive-error
  /// counter; repeated failures in a short window flip the controller
  /// into [TripRecordingControllerState.pausedDueToDrop].
  ///
  /// The scheduler itself still swallows the exception (it logs and
  /// marks `lastReadAt` to keep other PIDs from starving) — we rethrow
  /// because throwing keeps the scheduler's "something went wrong"
  /// branch in play, but we *also* short-circuit by stopping the
  /// scheduler the moment we cross the threshold.
  Future<String> _runTransport(String command) async {
    final service = _service;
    final generation = _serviceGeneration;
    _checkTransportCurrent(service, generation);
    try {
      final response = await _sendOrShortCircuit(service, command);
      _checkTransportCurrent(service, generation);
      // A clean read is the only signal strong enough to clear the
      // error window; ELM327 NO DATA responses come back via the
      // response string, not an exception.
      _dropDetector.registerSuccess();
      return response;
    } catch (_) {
      // #1904 — one silent retry before a transport error counts
      // toward a drop. Bluetooth links hiccup briefly (a single lost
      // write, a momentary RF collision); retrying once after a short
      // pause absorbs that common transient case so it never reaches
      // the drop detector. Only a failure that survives the retry is
      // a real drop signal.
      _checkTransportCurrent(service, generation);
      await Future<void>.delayed(_transportRetryDelay);
      try {
        _checkTransportCurrent(service, generation);
        final response = await _sendOrShortCircuit(service, command);
        _checkTransportCurrent(service, generation);
        _dropDetector.registerSuccess();
        return response;
      // #3164 — kept: `rethrow` preserves the original stack.
      } catch (e, st) { // ignore: unused_catch_stack
        if (!_run.stopped && !_run.isPaused && generation == _serviceGeneration && identical(service, _service)) {
          _registerTransportError(e);
        }
        rethrow;
      }
    }
  }

  /// #2907 — never write into a DEAD transport. A drop disconnects the service
  /// (`isConnected == false`); the reconnect [replaceService]-swaps a fresh
  /// one. If a poll dereferences a service that is no longer connected — the
  /// orphaned-reconnect window, or a swap that hasn't landed — fail FAST with
  /// a recoverable typed disconnect instead of writing into a closed socket
  /// and waiting out the full per-command read timeout. Throwing here routes
  /// through [_runTransport]'s existing retry → [_registerTransportError]
  /// path unchanged, so the drop threshold + timing behaviour is identical to
  /// a real dead-link `sendCommand` throw — it just never spins the radio.
  void _checkTransportCurrent(Obd2Service service, int generation) {
    if (_run.stopped || _run.isPaused || generation != _serviceGeneration ||
        !identical(service, _service)) {
      throw const Obd2DisconnectedException('Recording session changed');
    }
  }

  Future<String> _sendOrShortCircuit(Obd2Service service, String command) {
    if (!service.isConnected) {
      throw const Obd2DisconnectedException(
        'TripRecordingController: transport not connected — link is recovering',
      );
    }
    return service.sendCommand(command);
  }

  /// #1904 — pause before the single transport retry, giving the
  /// Bluetooth link a moment to settle rather than hammering it.
  static const Duration _transportRetryDelay = Duration(milliseconds: 150);

  /// Funnel a transport error through the drop detector and react to
  /// its verdict (#797 phase 1). The lifecycle guard stays here — the
  /// detector counts, the controller owns the "are we already
  /// pausing?" state.
  /// #4073 — post-reconnect grace (#3625) or protocol work (#3783) owns the
  /// link: failures feed the protocol episode, never the drop verdict.
  bool get _linkQuietWindow => _inReconnectGrace || _protocolWorkInFlight;

  void _registerTransportError(Object error) {
    if (_run.pausedDueToDrop || _run.stopped) return;
    if (_linkQuietWindow) return; // see the getter

    if (_dropDetector.registerTransportError(error)) {
      _fullDiag?.mark('transport-drop');
      _droppedSession.handleDrop();
    }
  }

  bool get _inReconnectGrace {
    final until = _reconnectGraceUntil;
    return until != null && _now().isBefore(until);
  }

  /// Bookkeeping for the silent-failure heuristic (#1330 phase 3).
  ///
  /// Called from every high-priority PID callback right after the
  /// parser returned. A null parse increments the consecutive-null
  /// counter; ANY non-null parse resets it to zero — even from a
  /// different PID, because we're trying to detect "ECU is dead",
  /// not "this specific PID is unsupported".
  ///
  /// Once the counter reaches the silent-failure threshold AND the
  /// transport-error drop hasn't already fired, [_onSilentFailure]
  /// drives the same pause-with-grace path that the drop-recovery
  /// manager runs for transport errors, but stamps a
  /// [TripDropReason.silentFailure] reason so the UI can surface a
  /// different message.
  void _observeHighPriorityParse(Object? parsedValue) {
    if (_run.stopped || _run.isPaused) return;
    if (parsedValue != null) {
      _awaitingFreshEngineData = false;
      // ANY parse clears the window ("ECU is dead", not "PID unsupported"),
      // anchors the #3602 fence and completes a pending #4196 recovery.
      _engineFence.onFreshParse(_now());
      _dropDetector.observeHighPriorityParse(parsedValue);
      _droppedSession.onEngineData();
      return;
    }
    // The transport-error drop already paused us — don't let a stretch
    // of nulls double-fire into a second drop. The lifecycle guard
    // stays here; the detector just counts.
    if (_run.pausedDueToDrop || _run.stopped) return;
    // #3625 — bus-init nulls during the post-reconnect grace are the
    // K-line waking up, not a dead ECU. #3783 — same during protocol
    // work: the quiet window legitimately parses nothing.
    if (_inReconnectGrace || _protocolWorkInFlight) return;
    if (_dropDetector.observeHighPriorityParse(parsedValue)) {
      _onSilentFailure();
    }
  }

  /// Silent-failure handler (#1330 phase 3). Fired exactly once per
  /// recording session when the drop detector's consecutive-null
  /// counter crosses the threshold. Drives the same pause-with-grace
  /// recovery the drop-recovery manager runs for transport errors, but
  /// tags the drop with [TripDropReason.silentFailure] so the UI
  /// surfaces "OBD2 adapter connected but not returning data" instead
  /// of "OBD2 connection lost".
  void _onSilentFailure() {
    debugPrint(
      'TripRecordingController: silent-failure detected — '
      '${_dropDetector.consecutiveNullReads} consecutive null PID parses',
    );
    // #3859 (Epic #3855) — a silent bus is a MEASUREMENT of the car's
    // power state, so stamp it, then ask the fused model which of the two
    // very different things just happened: the ECU died on a running car
    // (a real silent failure), or the driver switched the engine off. The
    // classification needs voltage evidence (the ~10 s `ATRV` watch) to
    // call it engine-off — without any, the old verdict stands.
    // #4384 — and only when the car is not demonstrably moving: at road
    // speed a mute bus is a broken adapter, never an engine-off.
    final power = Obd2VehiclePower.instance;
    power.noteBusSilent();
    final engineOff =
        power.asleep && power.lastVoltageV != null && !power.motionFresh;
    BreadcrumbCollector.add(
      'OBD2 recording: silent bus',
      detail: engineOff
          ? 'engine off (${power.detail}) — waiting, not recovering'
          : 'silent failure (${power.detail})',
    );
    _fullDiag?.mark('silent-drop');
    _droppedSession.handleDrop(
      reason: engineOff
          ? TripDropReason.engineOff
          : TripDropReason.silentFailure,
    );
  }
}
