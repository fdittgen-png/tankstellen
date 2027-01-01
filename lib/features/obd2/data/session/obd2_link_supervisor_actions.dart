// Copyright (c) 2026 Florian DITTGEN
// SPDX-License-Identifier: AGPL-3.0-or-later

part of 'obd2_link_supervisor.dart';

/// #3676/#3035 — supervisor link actions (reset, park, wake).
extension Obd2LinkSupervisorActions on Obd2LinkSupervisor {
  /// Best-effort teardown; a failed disconnect never derails the loop.
  Future<void> _release(Obd2Service? dead, String where) {
    final prior = _releaseInFlight;
    if (dead == null) return prior ?? Future<void>.value();
    final pending = prior == null
        ? _releaseNow(dead, where)
        : prior.then((_) => _releaseNow(dead, where));
    _releaseInFlight = pending;
    return pending.whenComplete(() {
      if (identical(_releaseInFlight, pending)) _releaseInFlight = null;
    });
  }

  Future<void> _releaseNow(Obd2Service dead, String where) async {
    try {
      await dead.disconnect();
    } catch (e, st) {
      log.error(e, st, layer: ErrorLayer.other, context: {'where': 'Obd2LinkSupervisor.$where'});
    }
  }

  /// A multi-rung dial checks its captured intent before each next rung.
  bool Function() captureDialIntent() {
    final intent = _intent;
    return () => !_disposed && intent == _intent;
  }

  /// Keep ownership of a timed-out dial until its late result is closed.
  /// A Future timeout is not native socket cancellation (#4680).
  void holdDialDrain(Future<void> drain) {
    _dialDrain = drain;
    unawaited(drain.whenComplete(() {
      if (identical(_dialDrain, drain)) _dialDrain = null;
    }));
  }

  /// #3676/#4680 — bounded best-effort ATZ then a fresh user-intent dial.
  /// The obsolete attempt drains before a reset opens another socket.
  Future<Obd2Service?> resetLink({bool automatic = false,
      VoidCallback? onChipResetConfirmed}) {
    // The banner's automatic reset must not cancel the supervisor's own
    // dial, close, scheduled retry, or user/engine park. Only a manual
    // request supersedes a pending attempt.
    if (automatic && (!_mayAutoDial || inStandDown ||
        _attemptInFlight != null || _releaseInFlight != null ||
        _backoffTimer != null)) {
      return Future<Obd2Service?>.value();
    }
    if (_resetInFlight != null && _resetIntent == _intent) return _resetInFlight!;
    final intent = ++_intent;
    _resetIntent = intent;
    return _resetInFlight = _resetOnce(intent, onChipResetConfirmed).whenComplete(() {
      if (_resetIntent == intent) _resetInFlight = null;
    });
  }

  Future<Obd2Service?> _resetOnce(int intent, VoidCallback? confirmed) async {
    if (_disposed) return null;
    final live = _service;
    if (live != null) {
      try {
        final reply = await live.sendCommand('ATZ').timeout(const Duration(seconds: 4));
        // A recognized boot banner proves reset, not just a prompt or NO DATA.
        if (!_disposed && intent == _intent && RegExp(r'(?:^|[\r\n])\s*(?:ELM327|STN\d{4})\s+v\d',
            caseSensitive: false).hasMatch(reply)) {
          confirmed?.call();
        }
        BreadcrumbCollector.add('obd2: adapter chip reset (ATZ) sent');
      } catch (e, st) {
        // Best-effort by contract — the recycle below is the real reset;
        // breadcrumb (not ERROR) since a wedged link failing ATZ is the
        // very condition the reset exists for.
        debugPrint('Obd2LinkSupervisor.resetLink: ATZ not deliverable: '
            '$e\n$st');
        BreadcrumbCollector.add(
          'obd2: adapter chip reset (ATZ) not deliverable',
          detail: e.runtimeType.toString(),
        );
      }
    }
    if (_disposed || intent != _intent) return null;
    return connect();
  }

  /// Park the loop for a classified-silent bus (#3035). The next
  /// [wake] or [connect] re-arms.
  void noteEngineOff() {
    if (_disposed || _state.value == Obd2LinkState.userDisconnected) return;
    _cancelBackoffTimer();
    final dead = _service;
    _service = null;
    unawaited(_release(dead, 'engineOff'));
    _attemptCount = 0;
    _standDown.reset(); // #3603 — the park itself is the stand-down
    // #3534 — the checklist's "engine-off parks the loop" line item.
    BreadcrumbCollector.add('OBD2 link parked', detail: 'engine off');
    _setState(Obd2LinkState.engineOff);
  }

  /// Exit [Obd2LinkState.engineOff] (movement detected / app resumed)
  /// and dial. A no-op in every other state — waking a user-parked or
  /// already-live link must do nothing.
  /// #3642 — it ALSO breaks an active stand-down hold: the escalated
  /// holds (5 → 15 → 60 min) exist for a parked car, and this positive
  /// signal must dial now, not wait out a 60-minute timer.
  void wake() {
    if (_disposed) return;
    if (_state.value == Obd2LinkState.engineOff) {
      _standDown.reset(); // #3603 — movement is a positive signal
      _backoff.reset();
      _setState(Obd2LinkState.reconnecting);
      unawaited(_attempt(userInitiated: false));
      return;
    }
    if (_state.value == Obd2LinkState.reconnecting && _standDown.active &&
        !_standDown.userActionRequired) {
      _standDown.reset(); // #3642 — movement exits the escalated hold
      _backoff.reset();
      if (_attemptInFlight == null) {
        _cancelBackoffTimer();
        unawaited(_attempt(userInitiated: false));
      }
    }
  }

  /// A drop or session death reported from below (channels via
  /// [Obd2LinkDropSignal], the ElmSession dead event via the provider
  /// wiring). Starts the reconnect loop unless the user or the engine
  /// parked the supervisor.
  void notifyDrop(String reason) {
    if (_disposed) return;
    // #3756 — read the dying session's traffic BEFORE releasing it: a
    // link that completed real OBD commands is proof the link works,
    // not the zero-traffic corpse-adopt shape the flap counter targets.
    final dead = _service;
    final trafficked = (dead?.sessionSuccessfulObdSends ?? 0) >=
        ReconnectStandDown.traffickedSendThreshold;
    _service = null;
    if (dead == null) {
      // The old socket can emit a second drop during its close, or
      // an attempted connection can emit its own failure edge. Neither
      // may start a competing dial or park a newer attempt.
      if (_releaseInFlight != null || _attemptInFlight != null) {
        return;
      }
      _dropTail(reason, trafficked: trafficked);
      return;
    }
    // #3915 — CLOSE the abandoned instance instead of merely forgetting
    // it. Nulling the reference left its socket open with the transport
    // flag still `true`: any consumer holding the same instance (the
    // trip's poll loop) kept reading "connected" on a link this owner had
    // already given up — one half of the 2026-09-01 re-adoption livelock.
    // State leaves `ready` synchronously (no consumer adopts the corpse
    // meanwhile); the socket closes FIRST (the adapter's single RFCOMM
    // channel is free before any redial), then the normal drop path runs.
    if (_mayAutoDial) _setState(Obd2LinkState.reconnecting);
    _releaseAfterDrop(dead, 'notifyDrop', reason, trafficked: trafficked);
  }

  /// #3776 — deliberate death of an owned link (trip/self-test/reset).
  /// The caller closes only a service the supervisor does not own.
  /// Remove ownership synchronously; close before the next dial.
  bool reportServiceDead(Obd2Service service, {required String reason}) {
    if (_disposed) return false;
    if (!identical(_service, service)) return false;
    final trafficked = service.sessionSuccessfulObdSends >=
        ReconnectStandDown.traffickedSendThreshold;
    _service = null;
    if (_mayAutoDial) _setState(Obd2LinkState.reconnecting);
    _releaseAfterDrop(service, 'reportServiceDead', 'external:$reason',
        trafficked: trafficked);
    return true;
  }

  // Hold the close lease before yielding, even when a caller sees the
  // service reference already cleared. The tail belongs to this intent,
  // not to a later reset/stop or dial that joined the close.
  void _releaseAfterDrop(Obd2Service dead, String where, String reason,
      {required bool trafficked}) {
    final intent = _intent;
    final pending = _release(dead, where);
    unawaited(pending.then((_) {
      if (_disposed || intent != _intent || _service != null ||
          _attemptInFlight != null) {
        return;
      }
      _dropTail(reason, trafficked: trafficked);
    }));
  }

  /// #3777 — self-heal a ready state holding a dead or absent service.
  void ensureLive({String reason = 'ensureLive'}) {
    if (_disposed || _state.value != Obd2LinkState.ready) return;
    final svc = _service;
    if (svc == null) {
      // `ready` with no service is itself a corpse state — recycle.
      _dropTail('external:$reason-null-service', trafficked: false);
      return;
    }
    if (!svc.isConnected) {
      reportServiceDead(svc, reason: reason);
      return;
    }
    // #3915 — a connected FLAG is not liveness: the 2026-09-01 field
    // trip held, in `ready`, an instance whose flag said connected while
    // every command threw instantly, and this very check waved it
    // through for 43 minutes. Prove it with one round-trip; a mute
    // instance is recycled exactly like a dead-flag one.
    unawaited(_recycleUnlessProbeAnswers(svc, reason));
  }

  Future<void> _recycleUnlessProbeAnswers(
      Obd2Service svc, String reason) async {
    final live = await svc.probeLiveness();
    if (live || _disposed) return;
    // Re-check the level: the owner may have moved on while probing.
    if (!identical(_service, svc) || _state.value != Obd2LinkState.ready) {
      return;
    }
    BreadcrumbCollector.add(
      'OBD2 link probe failed (#3915)',
      detail: '$reason — connected flag but no reply, recycling',
    );
    reportServiceDead(svc, reason: '$reason-probe');
  }

  /// Shared tail of every drop path: stand-down bookkeeping, the #3534
  /// timeline breadcrumb, and the dial/backoff arming. The caller has
  /// already nulled `_service` (and captured its trafficked flag).
  void _dropTail(String reason, {required bool trafficked}) {
    if (!_mayAutoDial) {
      debugPrint('Obd2LinkSupervisor: drop ($reason) while parked '
          '(${_state.value}) — not dialing');
      return;
    }
    // #3859/#4384 — park only when the car is asleep AND motion has
    // expired. Road-speed silence is broken connectivity, not ignition-off.
    if (_vehiclePower.asleep && !_vehiclePower.motionFresh) {
      BreadcrumbCollector.add(
        'OBD2 link drop',
        detail: '$reason — car asleep (${_vehiclePower.detail}), '
            'parking without a dial (#3859)',
      );
      noteEngineOff();
      return;
    }
    _standDown.noteDrop(trafficked: trafficked); // #3603/#3756
    // #3534 — the per-drop timeline starts here (detect → dial →
    // recovered); the field-validation checklist reads this chain out
    // of the breadcrumb export after an induced-drop drive.
    BreadcrumbCollector.add('OBD2 link drop', detail: reason);
    _setState(Obd2LinkState.reconnecting);
    // Dial immediately on the first drop; backoff grows only on misses.
    if (_attemptInFlight == null && _backoffTimer == null) {
      if (_standDown.active && !inStandDown) {
        // #3756 — the streaks WOULD stand down, but fresh engine
        // evidence overrides: keep the fast ladder. One breadcrumb so
        // field exports show the suppression working.
        BreadcrumbCollector.add(
          'OBD2 stand-down suppressed',
          detail: 'engine evidence fresh — ${_standDown.detail}',
        );
      }
      if (inStandDown) {
        // #3603 — success-flap stand-down: the instant redial is what
        // burned 20 dial→adopt→drop cycles in the field. Hold the
        // storm cadence until a ready survives or the user acts.
        _armBackoffTimer();
        return;
      }
      _backoff.reset();
      unawaited(_attempt(userInitiated: false));
    }
  }
}
