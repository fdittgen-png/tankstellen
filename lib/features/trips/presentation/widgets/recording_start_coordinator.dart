// Copyright (c) 2026 Florian DITTGEN
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/telemetry/collectors/breadcrumb_collector.dart';
import '../../../feature_management/api.dart';
import '../../../vehicle/providers/vehicle_providers.dart';
import '../../../obd2/api.dart';
import '../../providers/trip_recording_provider.dart';

/// Owns the #2274 recording-start orchestration that the trajets tab
/// delegates to: the concern-3 BLE pre-warm and the concern-2
/// start-now-connect-later picker → connect → `start` sequence.
///
/// Extracted out of `TrajetsTab` so the tab widget stays under the
/// 400-line cap (#1680) and so the start logic is unit-testable without
/// pumping the whole tab. The coordinator is a plain object held by the
/// tab's `State`; it captures the [WidgetRef] per call (never stored)
/// and signals its host through narrow callbacks so it owns no widget
/// concerns of its own.
class RecordingStartCoordinator {
  /// #2274 concern 3 — pre-warm BLE connect. For a pinned/bonded
  /// adapter, a direct GATT connect is kicked the moment the tab opens
  /// so the link is already warm by the time the user taps Start. The
  /// in-flight future and its resolved service are held here; the start
  /// flow consumes the service when ready (skipping the picker's own
  /// connect), and [dispose] tears down an unconsumed warm link cleanly
  /// when the user backs out without starting a trip.
  Future<Obd2Service?>? _prewarm;
  Obd2Service? _prewarmedService;
  bool _prewarmConsumed = false;

  /// #3527 — THE one link supervisor, captured whenever a call site
  /// resolves it off the graph. Held as a field so the teardown paths
  /// ([dispose], the in-flight backout) can honour the KEEP-LINK rule:
  /// a service the supervisor owns is never disconnected here — the
  /// supervisor keeps the link healthy for whoever needs it next.
  Obd2LinkSupervisor? _supervisor;

  /// Set false once the host's `State` is disposed so the
  /// post-connect callbacks stop touching a dead widget.
  bool _alive = true;
  TripRecording? _attemptNotifier;
  ProviderContainer? _attemptContainer;
  int? _attemptGeneration;
  Obd2Service? _latestCandidate;

  /// Resolve THE app-wide [Obd2LinkSupervisor] (#3527), caching it in
  /// [_supervisor] for the teardown paths. Null when the reconnect
  /// graph can't resolve (widget tests that don't override it) — the
  /// callers then degrade to the direct legacy dial.
  Obd2LinkSupervisor? _resolveSupervisor(WidgetRef ref) {
    try {
      _supervisor = ref.read(obd2ReconnectProvider.notifier).supervisor;
    } catch (_) {
      // No reconnect graph (widget tests that don't override it) — the
      // supervisor is a best-effort integration, so degrade silently to
      // the direct dial, mirroring the connection-graph guard below.
      _supervisor = null;
    }
    return _supervisor;
  }

  /// #2274 concern 3 — begin a direct-connect-by-MAC for the active
  /// vehicle's pinned adapter when the tab opens. No-op when OBD2 is not
  /// required (GPS-only mode), when no adapter is pinned, when a trip is
  /// already active/connecting, or when a pre-warm is already running.
  void maybePrewarm(WidgetRef ref) {
    if (!_alive) return;
    if (_prewarm != null) return;
    // GPS-only mode never touches BLE — nothing to warm.
    final flags = ref.read(enabledFeaturesProvider);
    if (!flags.contains(Feature.obd2Optional)) return;
    final recordingState = ref.read(tripRecordingProvider);
    if (recordingState.isActive || recordingState.isConnecting) return;
    final activeVehicle = ref.read(activeVehicleProfileProvider);
    final mac = activeVehicle?.obd2AdapterMac;
    if (mac == null || mac.isEmpty) return;
    final Obd2ConnectionService connection;
    try {
      connection = ref.read(obd2ConnectionProvider);
    } catch (_) {
      // No connection graph (widget tests that don't override it) —
      // pre-warm is a best-effort optimisation, so skip silently.
      return;
    }
    // #3025 — TRANSPORT-AWARE pre-warm. The old call hard-wired the BLE
    // `connectByMacDirect`, so a Classic-SPP adapter (vLinker BM-Android) could
    // only 4 s-timeout AND the doomed BLE GATT to its MAC then poisoned the
    // RFCOMM socket the start flow's Classic fallback used (`read ret: -1`),
    // breaking firstConnect entirely. Routing through the transport-aware entry
    // (transport inferred from the paired adapter NAME via the registry) takes
    // the RFCOMM path for a Classic adapter and never opens the poisoning BLE
    // GATT. `fallbackToScan: false` — the pre-warm is a fast best-effort warm,
    // not a guaranteed connect; a miss just means the start flow connects
    // normally. A successful warm is held for the start flow to consume.
    // #3527 — the pre-warm routes through THE one link supervisor:
    // reuse its live service when one exists (never a second dial
    // against a link it owns), else join its single-flight machinery
    // via [Obd2LinkSupervisor.connectWith]. Falls back to the direct
    // dial when the supervisor graph can't resolve (widget tests).
    final sup = _resolveSupervisor(ref);
    Future<Obd2Service?> dial() => connection.connectByMacTransportAware(
          mac,
          adapterName: activeVehicle?.obd2AdapterName,
          fallbackToScan: false,
        );
    final live = sup?.service;
    final future = live != null
        ? Future<Obd2Service?>.value(live)
        : (sup != null ? sup.connectWith(dial) : dial());
    _prewarm = future;
    _prewarmConsumed = false;
    unawaited(future.then((svc) {
      if (!_alive) {
        // Backed out while the warm was in flight — disconnect it so we
        // don't leak an open GATT link. #3527 KEEP-LINK: a service the
        // supervisor owns stays up; it keeps the link healthy for
        // whoever needs it next.
        if (identical(_prewarm, future) && svc != null &&
            !identical(_supervisor?.service, svc)) {
          unawaited(svc.disconnectQuietly());
        }
        return;
      }
      // A start may have consumed this warm while it was in flight.
      if (identical(_prewarm, future)) _prewarmedService = svc;
    }).catchError((Object e, StackTrace st) {
      // #3561 — same #2745 triage as connectAndStart: an EXPECTED adapter
      // condition (unreachable / engine off / BT off) during the silent
      // pre-warm is a breadcrumb, never an ErrorLayer.ui trace. The two
      // paths share the helper so they can't drift (its doc's promise).
      recordObd2ConnectFailure(e, st, where: 'RecordingStart pre-warm');
    }));
  }

  /// #2274 concern 2 — run the picker → connect → `start` sequence while
  /// the recording screen is already foreground in its connecting state.
  /// Advances the provider's [TripStartStage] so the inline progress
  /// card on the recording screen tracks the beat, and on any failure /
  /// cancellation rolls the connecting phase back to idle so the user
  /// isn't stranded on a spinner.
  ///
  /// [openPicker] surfaces the adapter picker (the host passes a closure
  /// that calls `showObd2AdapterPicker` with the screen context).
  /// [onConnectionError] surfaces a localized snackbar; [isMounted] lets
  /// the coordinator bail when the host context is gone.
  Future<void> connectAndStart(
    WidgetRef ref, {
    required TripRecording notifier,
    required int generation,
    required Future<Obd2Service?> Function() openPicker,
    required void Function(Object error) onConnectionError,
    required bool Function() isMounted,
  }) async {
    // #3527 — resolve (and cache) the supervisor so the teardown guards
    // below can honour KEEP-LINK even when [maybePrewarm] never ran.
    _attemptNotifier = notifier;
    _attemptContainer = ProviderScope.containerOf(ref.context, listen: false);
    _attemptGeneration = generation;
    _latestCandidate = null;
    final sup = _resolveSupervisor(ref);
    bool current() => _alive && isMounted() &&
        notifier.isCurrentConnectAttempt(generation);

    bool abandonIfStale([Obd2Service? service]) {
      if (current()) return false;
      if (_alive) notifier.cancelConnectAttempt(generation);
      // The supervisor owns its service; another attempt can already
      // have adopted the same instance. Only tear down our orphan.
      if (service != null && !identical(sup?.service, service) &&
          !(_attemptGeneration != generation &&
              identical(_latestCandidate, service))) {
        unawaited(service.disconnectQuietly());
      }
      return true;
    }

    Obd2Service? service;
    try {
      if (abandonIfStale()) return;
      // #3896 — reuse-live-first (#3527 rule 2): the supervisor's CURRENT
      // live link beats any cached pre-warm. The pre-warm is a snapshot
      // taken when the tab opened; this coordinator lives as long as the
      // process (the shell's IndexedStack never disposes the tab), so on
      // the SECOND trip of a session that snapshot was a closed corpse the
      // owner had long recycled — the trip started on it and degraded to
      // GPS-only until the app was restarted.
      service = sup?.service;
      // Take the warm before awaiting: an old attempt cannot clear a
      // later attempt's warm when its own Future eventually resolves.
      final warm = _prewarm;
      final cachedWarm = _prewarmedService;
      _prewarm = null;
      _prewarmedService = null;
      _prewarmConsumed = true;
      if (service == null) {
        // #2274 concern 3 — consume the pre-warmed link if one is ready.
        // Awaiting the in-flight warm here is cheap: if it has already
        // resolved we get the service immediately; if it's still
        // connecting we let it finish rather than firing a second connect.
        if (warm != null) {
          final warmed = cachedWarm ?? await warm;
          if (abandonIfStale(warmed)) return;
          // Trust it only while it is still THE supervised link (a
          // supervisor-owned warm that resolved after the check above),
          // or — with no supervisor graph — while it is still connected.
          if (warmed != null &&
              (sup != null
                  ? identical(sup.service, warmed)
                  : warmed.isConnected)) {
            service = warmed;
          }
        }
      }
      if (service == null) {
        // #1188 — pre-warm missed (no pinned adapter, out of range, or a
        // failed direct connect): fall back to the picker, which takes a
        // silent `connectByMac` fast path for a paired adapter.
        if (abandonIfStale()) return;
        service = await openPicker();
        if (abandonIfStale(service)) return;
      }
      if (service == null) {
        // User dismissed the picker without connecting — leave the
        // recording screen's connecting view and revert to idle.
        notifier.cancelConnectAttempt(generation);
        return;
      }
      _latestCandidate = service;
      // #3915 (Epic #3914) — a REUSED supervised link is adopted only
      // after a real round-trip. `isConnected` is a transport flag: the
      // 2026-09-01 field trip started on an owner-held instance whose
      // flag said connected while every command threw instantly, and
      // recorded 43 minutes with zero engine data. A mute link gets ONE
      // fresh dial through the owner's single flight (the #3571 rung's
      // shape: `connect` recycles the held corpse before dialing); a
      // link that answers proceeds untouched.
      if (sup != null && identical(sup.service, service)) {
        final live = await service.probeLiveness();
        if (abandonIfStale(service)) return;
        if (!live) {
          BreadcrumbCollector.add(
            'OBD2 start: reused link failed the liveness probe — '
            'fresh dial (#3915)',
          );
          final fresh = await sup.connect();
          if (abandonIfStale(fresh ?? service)) return;
          if (fresh != null) service = fresh;
          _latestCandidate = service;
        }
      }
      // #2892 — the ELM chip can connect cleanly (every AT OK) while the
      // vehicle bus is silent (ignition off / ECU asleep): ATDPN→NO DATA
      // caches no protocol and 0100→NO DATA leaves zero supported PIDs, yet
      // `connect()` still returned true. Starting here would yield a degraded
      // GPS-only trip with no telemetry and no explanation.
      //
      // #3009 — surface the ENGINE-OFF condition with an accurate
      // "start the engine" message ([Obd2EngineOff]), NOT the old
      // adapter-blaming [Obd2AdapterUnresponsive] ("the adapter did not
      // respond" — but it DID respond; only the engine is off). Roll the
      // connecting phase back and tear down the dead link.
      //
      // #3101 — gate on the FINER [Obd2Service.busProbe] tri-state, NOT the
      // coarse `busAnswered`. #3035 fixed this same false-engine-off in the
      // CONNECTION layer but this start gate was never migrated: on a
      // cache-miss first connect (post reset / reinstall) to a LIVE-but-slow
      // car, the `0100` probe merely TIMES OUT during the ELM protocol search
      // → no protocol digit, no PIDs → `busAnswered == false` though the
      // engine is ON. The old gate then bailed with engine-off and the trip
      // "won't start at all". Block ONLY a confirmed engine-off
      // ([Obd2BusProbeResult.probedSilent] — the ECU stayed silent through
      // EVERY retry); a `transient` / `answered` / `notProbed` (warm
      // cache-hit) connect starts and lets the scheduler pick up PIDs once the
      // protocol search converges.
      // #3551 — the verdict below may be STALE: with #3527 KEEP-LINK the
      // service is often REUSED (prewarm dialed when the screen opened, or
      // the supervisor kept the link up), so `busProbe` is a snapshot from
      // that earlier connect — typically taken before the user turned the
      // ignition on. Re-run the resilient #3035 probe ONCE before
      // concluding engine-off; a bus that answers now proceeds normally.
      // Only the silent path pays for this (the path that used to bail
      // instantly with a wrong error).
      if (service.busProbe == Obd2BusProbeResult.probedSilent) {
        BreadcrumbCollector.add(
          'OBD2 start: stale silent-bus verdict — re-probing',
        );
        try {
          await service.discoverSupportedPids();
          if (abandonIfStale(service)) return;
        } on Object catch (e, st) {
          if (abandonIfStale(service)) return;
          // A thrown probe is link weather, not a verdict — the gate
          // below re-reads whatever the probe left behind.
          recordObd2ConnectFailure(e, st,
              where: 'RecordingStart re-probe (#3551)');
        }
      }
      // #3571 — a REUSED link whose re-probe still reads silent is
      // ambiguous: a genuinely silent bus (engine off) and a ZOMBIE
      // socket (every probe command times out on a dead transport) look
      // identical from here, and the 2026-07-13 field log shows the
      // husk case producing a false "engine off" while the car was
      // running. Research rule 8: recovery = fresh socket. Make ONE
      // watchdogged redial through the supervisor's single flight; a
      // genuine engine-off fails the probe again on the fresh socket
      // and costs one ladder, a zombie link recovers.
      if (service.busProbe == Obd2BusProbeResult.probedSilent &&
          sup != null &&
          identical(sup.service, service)) {
        BreadcrumbCollector.add(
          'OBD2 start: still silent on a reused link — fresh dial (#3571)',
        );
        final fresh = await sup.connect();
        if (abandonIfStale(fresh ?? service)) return;
        if (fresh != null) service = fresh;
        _latestCandidate = service;
      }
      if (service.busProbe == Obd2BusProbeResult.probedSilent) {
        // #3858 (Epic #3855) — the bus is silent after every rung: the
        // engine is off. This used to be an ERROR that refused to start
        // ("start the engine and try again"), and every retry re-sent a
        // `0100` into a silent bus — the K-line livelock trigger. Now
        // the recording STARTS: GPS-first, the link held on its keepalive
        // with no bus traffic, and the controller attaches the engine
        // data itself on the power transition (alternator voltage / rpm
        // / the BT-ACL hint). The driver sees "waiting for the engine",
        // not a failure, and does nothing.
        BreadcrumbCollector.add(
          'OBD2 start: bus silent — starting GPS-first, waiting for the '
          'engine (#3858)',
        );
      }
      // Only this generation can change progress or start a trip.
      if (abandonIfStale(service)) return;
      notifier.setConnectAttemptStage(TripStartStage.readingVehicleData, generation);
      await notifier.startForConnectAttempt(service, generation);
      notifier.setConnectAttemptStage(TripStartStage.startingRecording, generation);
    } catch (e, st) {
      // A stale failure belongs to the cancelled attempt, never to the
      // new connection or its error banner.
      if (!_alive || !isMounted() || !notifier.ownsConnectGeneration(generation)) {
        abandonIfStale(service);
        return;
      }
      notifier.cancelConnectAttempt(generation);
      onConnectionError(e);
      // #2745 — the `onConnectionError` snackbar already surfaced this, so an
      // EXPECTED OBD2 connect condition is a breadcrumb, not an ERROR trace
      // (field trace #5); a genuine fault still ERROR-logs.
      recordObd2ConnectFailure(e, st, where: 'RecordingStart connectAndStart');
    }
  }

  /// Tear down a pre-warmed link the user never consumed (backed out
  /// without starting a trip). Best-effort + fire-and-forget — the
  /// host's `dispose` must stay synchronous.
  void dispose() {
    _alive = false;
    final generation = _attemptGeneration;
    final notifier = _attemptNotifier;
    final container = _attemptContainer;
    if (generation != null && notifier != null && container != null) {
      // The host may be unmounting inside Flutter's inactive-element pass.
      // A synchronous publish here would notify already-defunct consumers.
      // Defer the guarded cancel; a replacement generation is unaffected.
      scheduleMicrotask(() {
        if (container.disposed || !container.exists(tripRecordingProvider) ||
            !identical(container.read(tripRecordingProvider.notifier), notifier)) {
          return;
        }
        notifier.cancelConnectAttempt(generation);
      });
    }
    if (_prewarmConsumed) return;
    final svc = _prewarmedService;
    if (svc != null) {
      // #3527 KEEP-LINK — a warm the supervisor owns stays up.
      if (!identical(_supervisor?.service, svc)) {
        unawaited(svc.disconnectQuietly());
      }
    }
  }
}
