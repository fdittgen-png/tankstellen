// Copyright (c) 2026 Florian DITTGEN
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';
import 'dart:math' show Random;

import 'package:flutter/foundation.dart';

import '../../../../core/logging/error_logger.dart';
import '../../../../core/logging/app_log.dart';
import '../../../../core/telemetry/collectors/breadcrumb_collector.dart';
import '../transport/obd2_link_drop_signal.dart';
import '../../domain/obd2_link_state.dart';
import '../../domain/obd2_reconnect_stand_down.dart';
import '../../domain/obd2_engine_evidence.dart';
import '../../domain/vehicle_power_state.dart';
import 'obd2_service.dart';

export '../../domain/obd2_link_state.dart';

part 'obd2_link_supervisor_actions.dart';

/// How the supervisor obtains a live, initialized [Obd2Service]. The
/// closure encapsulates *how* to dial (direct-by-MAC, scan fallback,
/// cross-transport policy — owned by the connection service); the
/// supervisor owns *when*. Returns null for a clean "not found /
/// adapter not in range" miss; throws for a real fault. Both count as
/// a failed attempt.
typedef Obd2LinkDialer = Future<Obd2Service?> Function();

/// The one reconnect owner (#3529, Epic #3527).
/// Transports report drops upward; the supervisor alone decides when to dial.
/// Invariants: one dial and close at a time; user disconnect is explicit
/// intent; bounded backoff never terminates until parked by user/engine;
/// every recovery releases the old service before dialing a fresh one.
class Obd2LinkSupervisor {
  Obd2LinkSupervisor({
    required this._dial,
    Stream<Obd2LinkDropEvent>? drops,
    Duration initialBackoff = const Duration(milliseconds: 500),
    Duration maxBackoff = const Duration(seconds: 30),
    Duration stormBackoff = const Duration(minutes: 5),
    Random? jitter,
    DateTime Function()? now,
    Obd2EngineEvidence? engineEvidence,
    Obd2VehiclePower? vehiclePower,
  })  : _engineEvidence = engineEvidence ?? Obd2EngineEvidence.instance,
        _vehiclePower = vehiclePower ?? Obd2VehiclePower.instance,
        _standDown = ReconnectStandDown(now: now ?? DateTime.now),
        _backoff = ReconnectBackoff(
          initial: initialBackoff,
          max: maxBackoff,
          storm: stormBackoff,
          jitter: jitter ?? Random(),
        ) {
    _dropSubscription =
        (drops ?? Obd2LinkDropSignal.instance.drops).listen(_onDrop);
  }

  final Obd2LinkDialer _dial;
  final ReconnectStandDown _standDown;

  /// #3756 — engine-on recency stamped by successful engine-PID parses.
  final Obd2EngineEvidence _engineEvidence;

  /// #3859 (Epic #3855) — the fused vehicle power state. A drop on a car
  /// the model knows is asleep parks the loop instead of dialing.
  final Obd2VehiclePower _vehiclePower;
  final ReconnectBackoff _backoff;

  final ValueNotifier<Obd2LinkState> _state =
      ValueNotifier<Obd2LinkState>(Obd2LinkState.idle);
  final StreamController<Obd2LinkState> _states =
      StreamController<Obd2LinkState>.broadcast();

  StreamSubscription<Obd2LinkDropEvent>? _dropSubscription;
  Obd2Service? _service;
  Future<Obd2Service?>? _attemptInFlight;
  Future<Obd2Service?>? _resetInFlight;
  Future<void>? _releaseInFlight;
  Future<void>? _dialDrain;
  // #4343/#4680 — disconnect/reset invalidate earlier dial intent.
  int _intent = 0, _attemptInFlightIntent = 0, _resetIntent = -1;
  Timer? _backoffTimer;
  bool _userRequestedDisconnect = false;
  bool _disposed = false;

  /// Current state, listenable for UI (status dot, banners).
  ValueListenable<Obd2LinkState> get state => _state;

  /// State transitions as a stream, for non-widget consumers (the trip
  /// layer's LinkState subscription, #3531).
  Stream<Obd2LinkState> get states => _states.stream;

  /// The live service while [state] is [Obd2LinkState.ready]; null
  /// otherwise.
  Obd2Service? get service =>
      _state.value == Obd2LinkState.ready ? _service : null;

  /// Research rule 7 — the ONE flag distinguishing user intent from a
  /// drop. Read-only outside; mutated only by [connect] / [disconnect].
  bool get userRequestedDisconnect => _userRequestedDisconnect;

  int _attemptCount = 0;

  /// 1-based ordinal of the current reconnect attempt (telemetry /
  /// banner copy). Resets on success and on every parked state.
  int get attemptNumber => _attemptCount + 1;

  /// Current backoff in milliseconds (telemetry).
  int get currentBackoffMs => _backoff.currentMs;

  /// True once the backoff has grown to its cap — the loop is in its
  /// calm long-wait cadence (#2767's "passive waiting" banner copy).
  bool get backoffAtCap => _backoff.atCap;

  /// #3603/#3756/#4680 — storm cadence only without fresh engine or
  /// motion evidence. A pairing-required streak always stands down.
  bool get inStandDown =>
      _standDown.active &&
      (_standDown.userActionRequired ||
          (!_engineEvidence.isFresh() && !_vehiclePower.motionFresh));

  /// User/policy-initiated connect. Clears the disconnect intent, exits
  /// any parked state, and dials now. Joins the in-flight attempt if
  /// one exists (single flight). Returns the live service, or null when
  /// the dial missed — in which case the backoff loop is already armed
  /// and will keep trying.
  Future<Obd2Service?> connect() {
    if (_disposed) return Future<Obd2Service?>.value();
    _userRequestedDisconnect = false;
    _standDown.reset(); // #3603 — user intent is a positive signal
    _cancelBackoffTimer();
    return _attempt(userInitiated: true);
  }

  /// One-shot dial override (picker/VIN/self-test) shares the single owner.
  /// Automated arms respect user park, scheduled retries and stand-down
  /// (#3642); they cannot reset the user's intent or start a competing dial.
  Future<Obd2Service?> connectWith(Obd2LinkDialer dialer,
      {bool automated = false}) {
    if (_disposed) return Future<Obd2Service?>.value();
    if (automated) {
      if (!_mayAutoDial) return Future<Obd2Service?>.value();
      if (inStandDown) {
        // Keep the hold: make sure a timer exists, but never dial now.
        if (_attemptInFlight == null && _backoffTimer == null) {
          _armBackoffTimer();
        }
        return Future<Obd2Service?>.value();
      }
      // Automated callers must not cancel an already scheduled retry
      // or chain another dial immediately after a shared miss.
      if (_attemptInFlight != null) {
        return _attemptInFlightIntent == _intent
            ? _attemptInFlight!
            : Future<Obd2Service?>.value();
      }
      if (_backoffTimer != null) return Future<Obd2Service?>.value();
      return _attempt(userInitiated: false, dialer: dialer);
    }
    _userRequestedDisconnect = false;
    _standDown.reset(); // #3603 — user intent is a positive signal
    _cancelBackoffTimer();
    return _attempt(userInitiated: true, dialer: dialer);
  }

  /// User-initiated disconnect: park the loop, tear the link down. No
  /// automatic dial happens until the next [connect].
  Future<void> disconnect() async {
    _userRequestedDisconnect = true;
    _intent++; // #4343 — fences every pending attempt out
    _cancelBackoffTimer();
    _attemptCount = 0;
    _standDown.reset(); // #3603
    final dead = _service;
    _service = null;
    final closing = _release(dead, 'disconnect');
    _setState(Obd2LinkState.userDisconnected);
    await closing;
  }

  /// The single intent gate (research rule 7): auto-dialing is allowed
  /// unless the user parked the link or the bus is classified off.
  bool get _mayAutoDial =>
      !_userRequestedDisconnect && _state.value != Obd2LinkState.engineOff;

  /// #3553/#4343/#4680 — one dial at a time; a newer intent waits for
  /// the old work to drain, never adopts its result.
  Future<Obd2Service?> _attempt(
      {required bool userInitiated, Obd2LinkDialer? dialer}) {
    final inFlight = _attemptInFlight;
    final intent = _intent;
    if (inFlight != null) {
      final sameIntent = _attemptInFlightIntent == intent;
      if (dialer == null && sameIntent) return inFlight;
      Future<Obd2Service?> next([Obd2Service? result, (Object, StackTrace)? fault]) {
        if (_disposed || intent != _intent) return Future<Obd2Service?>.value();
        if (sameIntent && fault != null) Error.throwWithStackTrace(fault.$1, fault.$2);
        if (sameIntent && result != null) return Future.value(result);
        return _attempt(userInitiated: userInitiated, dialer: dialer);
      }
      return inFlight.then<Obd2Service?>(
        next,
        onError: (Object error, StackTrace stack) => next(null, (error, stack)),
      );
    }
    final future = _attemptOnce(userInitiated: userInitiated, dialer: dialer);
    _attemptInFlight = future;
    _attemptInFlightIntent = intent;
    return future.whenComplete(() {
      if (identical(_attemptInFlight, future)) _attemptInFlight = null;
    });
  }

  Future<Obd2Service?> _attemptOnce(
      {required bool userInitiated, Obd2LinkDialer? dialer}) async {
    final intent = _intent; // #4343 — re-checked after each await
    _cancelBackoffTimer();
    // Tear down whatever half-dead service is still around so the
    // adapter's single RFCOMM channel is free before the fresh dial
    // (research rule 8: recovery = full close + fresh socket).
    final dead = _service;
    _service = null;
    await _release(dead, 'recycle');
    await _dialDrain;
    if (_disposed || intent != _intent ||
        (!userInitiated && !_mayAutoDial)) {
      return null;
    }
    _setState(
        userInitiated ? Obd2LinkState.connecting : Obd2LinkState.reconnecting);
    // A synchronous state listener may have cancelled this dial.
    if (_disposed || intent != _intent || !_mayAutoDial) return null;
    Obd2Service? fresh;
    Object? failure;
    try {
      fresh = await (dialer ?? _dial)();
    } catch (e, st) {
      failure = e;
      // A dial fault is part of normal reconnect weather (adapter out
      // of range, socket refused) — breadcrumb-level, never an ERROR
      // surface. Real terminal faults reach the user via [connect]'s
      // returned null + the UI's link state.
      debugPrint('Obd2LinkSupervisor: dial failed: $e\n$st');
      BreadcrumbCollector.add(
        'OBD2 dial failed',
        detail: '${e.runtimeType} backoff=${_backoff.currentMs}ms',
      );
    }
    // Disposed, or the user disconnected mid-dial: intent wins the race —
    // #4343 even over the user's OWN earlier connect (the latest wins).
    if (_disposed || intent != _intent ||
        (fresh != null && !_mayAutoDial && !userInitiated)) {
      await _release(fresh, _disposed ? 'disposedDial' : 'parkedMidDial');
      return null;
    }
    if (fresh != null) {
      // #3534 — close the drop timeline with the recovery dial count.
      BreadcrumbCollector.add(
        'OBD2 link ready',
        detail: userInitiated && _attemptCount == 0
            ? 'first connect'
            : 'recovered after ${_attemptCount + 1} dial(s)',
      );
      _service = fresh;
      _backoff.reset();
      _attemptCount = 0;
      _standDown.noteReady(); // #3603 — clears misses, arms flap clock
      _setState(Obd2LinkState.ready);
      // A synchronous ready listener can immediately retire the service.
      return !_disposed && intent == _intent && identical(_service, fresh) &&
          _state.value == Obd2LinkState.ready ? fresh : null;
    }
    _attemptCount++;
    _standDown.noteMiss(failure); // #3603 — identical-signature streak
    // A miss rearms backoff while permitted; no terminal-failed state.
    if (_mayAutoDial) {
      _setState(Obd2LinkState.reconnecting);
      if (_disposed || intent != _intent || !_mayAutoDial) return null;
      _armBackoffTimer();
    }
    if (userInitiated && failure != null) {
      // The user asked and it faulted — let the caller see why.
      Error.throwWithStackTrace(failure, StackTrace.current);
    }
    return null;
  }

  void _armBackoffTimer() {
    _cancelBackoffTimer();
    final wasStandDown = inStandDown;
    final wait = _backoff.advance(standDown: wasStandDown);
    if (wasStandDown) {
      // #3603 / #3642 — one breadcrumb per storm-cadence arm, with the
      // ACTUAL hold (the escalation lengthens it 5 → 15 → 60 min).
      BreadcrumbCollector.add(
        'OBD2 reconnect stand-down',
        detail: '${_standDown.detail} — holding ${wait.inSeconds}s',
      );
    }
    _backoffTimer = Timer(wait, () {
      _backoffTimer = null;
      if (_disposed || !_mayAutoDial) return;
      unawaited(_attempt(userInitiated: false));
    });
  }

  void _cancelBackoffTimer() {
    _backoffTimer?.cancel();
    _backoffTimer = null;
  }

  void _setState(Obd2LinkState next) {
    if (_disposed || _state.value == next) return;
    if (!_states.isClosed) _states.add(next);
    _state.value = next;
  }

  /// Detach from the drop signal and stop all timers. The current
  /// service (if any) is torn down best-effort.
  Future<void> dispose() async {
    if (_disposed) return;
    _disposed = true;
    _cancelBackoffTimer();
    await _dropSubscription?.cancel();
    _dropSubscription = null;
    final dead = _service;
    _service = null;
    await _release(dead, 'dispose');
    _state.dispose();
    await _states.close();
  }

  void _onDrop(Obd2LinkDropEvent event) =>
      notifyDrop('${event.transportKind}:${event.reason}');
}
