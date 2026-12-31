// Copyright (c) 2026 Florian DITTGEN
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/logging/error_logger.dart';
import '../../../core/logging/app_log.dart';
import '../../../core/providers/consumption_display_provider.dart';
import '../../../core/sync/trips_sync_enabled_provider.dart';
import '../../driving/providers/live_harsh_event_bus_provider.dart';
import '../../../core/domain/vehicle_profile.dart';
import '../data/adapter_pin_resolution.dart';
import '../domain/obd2_connection_errors.dart';
import '../data/session/obd2_disconnect_quietly.dart';
import '../data/session/obd2_service.dart';
import '../domain/obd2_trip_start_budgets.dart';
import '../data/session/trip_recording_controller.dart';
import '../../trips/api.dart';
import '../domain/services/obd2_gps_estimate_fallback.dart';
import 'obd2_breadcrumb_provider.dart';
import 'obd2_controller_phase_mapper.dart';
import 'obd2_full_diagnostic_header.dart';
import 'obd2_reconnect_provider.dart';
import 'obd2_recording_movement_wake.dart';
import 'obd2_supervised_teardown.dart';
import '../data/obd2_comm_diagnostics.dart';

/// Concrete OBD2 recording strategy (#2227) behind the [RecordingPipeline]
/// seam (#2190): owns the [Obd2Service], the [TripRecordingController] +
/// its live/stateChanges subscriptions, the adapter-identity snapshot
/// (#1312), the capability-probe latch (#2261) and the reconnect-scanner
/// factory (#797/#2245); collaborators are injected from the notifier.
/// NOT owned (host seam): the Riverpod state, last-trip identity,
/// `_saveToHistory`, and the #1303 WAL (+#1347 recovery — it runs with no
/// pipeline at all).
class Obd2RecordingPipeline implements RecordingPipeline {
  Obd2RecordingPipeline({
    required this._ref,
    required this._host,
    required this._haptics,
    required this._gps,
    required this._baselines,
    required this._oemFuel,
    required this._readActiveVehicle,
    required this._readOemPidsFlag,
    required this._readDiagnosticCaptureFlag,
    this._startWatchdog = kObd2TripStartWatchdog, this._baselinesBudget = kObd2TripStartBaselinesBudget,
    Obd2RecordingMovementWake? movementWake, // #4383 — injectable for tests
  }) : _movementWakeOverride = movementWake;

  final Ref _ref;
  final Obd2RecordingPipelineHost _host;
  final TripHapticController _haptics;
  final TripGpsStreamController _gps;
  final TripBaselineRecorder _baselines;
  final TripOemFuelLevelController _oemFuel;
  final VehicleProfile? Function() _readActiveVehicle;
  final bool Function() _readOemPidsFlag;
  final bool Function() _readDiagnosticCaptureFlag; // #2459 debugMode flag
  final Duration _startWatchdog; // #3382 trip-start abort budgets
  final Duration _baselinesBudget;
  final Obd2RecordingMovementWake? _movementWakeOverride;
  // #4383 — the recording's GPS speed nudges the ONE owner's wake() and
  // stamps the power model's motion rung (same throttle as GPS-only).
  late final Obd2RecordingMovementWake _movementWake =
      _movementWakeOverride ?? Obd2RecordingMovementWake.forRef(_ref);

  Obd2Service? _service;
  // #3500 — per-trip IMU fusion (shared with the GPS-only pipeline); the
  // OBD2 path previously ran NO inertial detector (#2895/#3029 note).
  TripImuFusion? _imuFusion;
  TripRecordingController? _controller;
  StreamSubscription<TripLiveReading>? _liveSub;
  StreamSubscription<TripRecordingControllerState>? _stateSub;

  bool _capabilityReconcileKicked = false;

  String? _adapterMac;
  String? _adapterName;
  String? _adapterFirmware;

  @override
  bool get isGpsOnly => false;

  /// The live controller (WAL snapshots, pause/resume, debug hooks read it
  /// here). Null between trips / in the cold-start-recovered state.
  TripRecordingController? get controller => _controller;

  /// The vehicle id the current recording's baselines are scoped to —
  /// stamped onto the WAL snapshot + the saved entry by the notifier.
  String? get baselineVehicleId => _baselines.vehicleId;

  /// Adapter identity snapshotted at [start] (#1312) — survives the
  /// pre-save disconnect.
  String? get adapterMac => _adapterMac;
  String? get adapterName => _adapterName;
  String? get adapterFirmware => _adapterFirmware;

  /// Begin a recording backed by [service] (pipeline takes ownership;
  /// [stop] tears down). The re-entrancy guard stays on the notifier.
  Future<void> start(Obd2Service service, {bool automatic = false}) async {
    // #3527 — the one supervisor owns the link; this pipeline owns the trip.
    _service = service;
    _capabilityReconcileKicked = false; // #2261 — re-arm the probe.
    // #3808 — a trip REUSING the kept-alive link never calls connect(),
    // so it had no comm-diagnostics session and the health card claimed
    // "no OBD2 session" on a good recording. No-op on the dial path.
    Obd2CommDiagnostics.instance.beginSessionIfAbsent(
      linkKind: service.linkKind,
      redactedMac: redactObd2Mac(service.adapterMac),
    );
    // #1312 — snapshot adapter identity NOW (stop disconnects pre-save).
    _adapterMac = service.adapterMac;
    _adapterName = service.adapterName;
    _adapterFirmware = service.adapterFirmware;
    // #812/#797 — the active vehicle drives the live fuel-rate derivation
    // and tags any pause-on-drop snapshot.
    final activeVehicle = _readActiveVehicle();
    // #797/#3423 — reconnect pin: vehicle MAC, else the #3019 auto-pin.
    final pinnedMac = resolveAdapterPinMac(activeVehicle?.obd2AdapterMac,
        () => _ref.read(lastGoodAdapterStoreProvider).recall());
    // #1395 — per-trip breadcrumb sink; cleared for a fresh denominator.
    final breadcrumbs = _ref.read(obd2BreadcrumbsProvider.notifier);
    breadcrumbs.clear();
    final matchedReference = // #1422 — catalog η_v default; null on miss.
        tryMatchReferenceVehicle(_ref, activeVehicle);
    // #2506 — GPS-physics estimate + coaching folder.
    final gpsEstimateFolder = GpsLiveEstimateFolder.forVehicle(
      activeVehicle,
      activeVehicle?.gpsCalibration,
    );
    final ctl = TripRecordingController(
      service: service,
      vehicle: activeVehicle,
      referenceVehicle: matchedReference,
      vehicleId: activeVehicle?.id,
      pinnedAdapterMac: pinnedMac,
      automatic: automatic,
      diagnosticCapture: _readDiagnosticCaptureFlag(), // #2459, default off
      fullDiag: obd2FullDiagnostics(_ref, activeVehicle, service, automatic),
      reconnectScannerFactory: buildReconnectScannerFactory(
        ref: _ref,
        onConnected: (svc) {
          _service = svc;
          _controller?.replaceService(svc);
        },
        // #2565/#3014 — live transport kind + adapter name at handle-drop
        // time: same transport for the reconnect, adapter in the headline.
        readLinkKind: () => _service?.linkKind,
        readAdapterName: () => _service?.adapterName,
      ),
      // #3776 — the trip layer never closes a supervisor-owned link; a
      // dead one is handed to the owner, which closes + redials.
      isLinkSupervised: (svc) => supervisorOwnsService(_ref, svc),
      reportSupervisedLinkDead: (svc, reason) =>
          reportDeadLinkToSupervisor(_ref, svc, reason),
      breadcrumbCollector: breadcrumbs,
      gpsEstimateFolder: gpsEstimateFolder,
      allSamplesReader: _host.readAllCapturedSamples, // #3878
      // #2663 — forward every (de-noised, post-#2653) harsh event onto the
      // app-wide bus so the driving-coach voice listener can speak it live.
      onHarshEvent: _ref.read(liveHarshEventBusProvider.notifier).add,
    );
    _controller = ctl;
    // #3883 — the live "last N s" window length follows Settings live.
    ctl.readLiveConsumptionWindowSeconds = () =>
        _ref.read(consumptionDisplaySettingProvider).windowSeconds;

    // #3500 — shared per-trip IMU fusion: confirmed inertial episodes feed
    // the live harsh-event bus (spoken coaching on OBD2 trips too); sensor
    // failure is non-fatal (logged inside the fusion).
    final imuFusion = buildTripImuFusion(
      _ref,
      onEvent: _ref.read(liveHarshEventBusProvider.notifier).add,
      where: 'Obd2RecordingPipeline.start',
    )..start();
    _imuFusion = imuFusion;

    // #769 baselines + #3382 watchdog-bound init (obd2_trip_start_budgets): on
    // a stall ABORT cleanly (disconnect + recoverable error), never hang.
    try {
      await _baselines.load().timeout(_baselinesBudget);
      await ctl.start().timeout(_startWatchdog);
    } on TimeoutException {
      _controller = null;
      _imuFusion = null;
      // #4344 — a timeout cancels nothing: END the abandoned start, or it
      // polls, ticks and records when its held read finally answers.
      unawaited(ctl.stop());
      unawaited(imuFusion.stop());
      unawaited(service.disconnectQuietly());
      throw const Obd2AdapterUnresponsive();
    }
    if (!identical(_controller, ctl)) return; // #4344 — stopped mid-start
    // #1374/#1981 — GPS trip-path sampling; never blocks trip-start.
    unawaited(_gps.start(ctl));
    // #1615 — opt-in OEM-PID exact-fuel-level poll; no-op when off.
    _oemFuel.start(
      enabled: _readOemPidsFlag(),
      vin: ctl.vin,
      capability: service.capability,
      port: service,
      onLitres: ctl.updateOemFuelLevelLitres,
    );
    // #1303 — seed the active-trip WAL snapshot now the controller knows
    // its session id + odometer reads (stays on the notifier).
    _host.seedActiveSnapshot();
    _liveSub = ctl.live.listen((reading) {
      // #3500 — feed real vehicle speed to the fusion's min-speed gate.
      _imuFusion?.feedSpeedKmh(reading.speedKmh);
      _movementWake.onSpeed(reading.speedKmh); // #4383 — GPS while degraded
      // #2261 — deferred `0902` capability probe, one-shot fire-and-forget.
      if (!_capabilityReconcileKicked) {
        _capabilityReconcileKicked = true;
        unawaited(_service?.ensureCapabilityReconciled() ?? Future.value());
      }
      final classified = _baselines.recordAndClassify(reading);
      _haptics.fireForBandTransition(_host.state.band, classified.band);
      // #2506 — the GPS coaching hint of a no-fuel-PID tick; MinimalDrive-
      // Summary reads `state.gpsCoachingHint`. Null (measured / none) clears.
      final gpsHint = ctl.latestGpsCoachingHint;
      _host.state = _host.state.copyWith(
        phase: phaseForController(ctl),
        live: reading,
        situation: classified.situation,
        band: classified.band,
        liveDeltaFraction: classified.delta,
        gpsCoachingHint: gpsHint,
        clearGpsCoachingHint: gpsHint == null,
      );
      // #1303 — debounced write-through (cheap when the gate rejects).
      _host.maybeFlushActiveSnapshot();
    });
    // #797 phase 1 — listen to explicit state changes so the UI surfaces
    // "pausedDueToDrop" even when no TripLiveReading lands.
    _stateSub = ctl.stateChanges.listen((state) {
      _host.state = stateAfterControllerChange(_host.state, ctl);
      // #4329 — the controller ended the trip on its own: tear down as a
      // Stop would, now, instead of sampling a finished trip until one.
      if (state == TripRecordingControllerState.stopped) {
        return _host.tearDownFinalisedTrip();
      }
      // #1303 — phase transitions force an immediate snapshot.
      unawaited(_host.flushActiveSnapshot(force: true));
    });
    // The controller may already be GPS-degraded at start.
    _host.state = stateAfterControllerChange(_host.state, ctl)
        .copyWith(clearConnectStage: true);
  }

  /// #4312 — true only when the controller actually paused: a drop pause
  /// refuses, and publishing `paused` over it hid the drop banner.
  @override
  bool pause() => _controller?.pause() ?? false;

  @override
  bool resume() {
    final ctl = _controller;
    if (ctl == null) return false;
    ctl.resume();
    _host.state = stateAfterControllerChange(_host.state, ctl);
    return !ctl.isPaused;
  }

  @override // #3862
  bool dismissParkedPrompt() =>
      (_controller?..dismissParkedPrompt()) != null;

  @override
  Future<StoppedTripResult> stop({bool automatic = false}) async {
    final ctl = _controller;
    final svc = _service;
    if (ctl == null || svc == null) {
      _host.state = const TripRecordingState();
      return const StoppedTripResult.empty();
    }
    // #4344 — stopped before the start went live: end that start (it then
    // creates nothing) and release what it took. No trip exists to save.
    if (_liveSub == null) {
      final imuFusion = _imuFusion;
      _controller = null;
      _imuFusion = null;
      await ctl.stop();
      await imuFusion?.stop();
      await teardownServiceRespectingSupervisor(_ref, svc);
      _service = null;
      _host.state = const TripRecordingState();
      return const StoppedTripResult.empty();
    }
    // #4311 F1 — the controller already ended this trip itself (grace
    // window, parked finalise) and saved it under its own id: a Stop now
    // tears down, it must not save the same drive a second time.
    final finalised = ctl.currentState == TripRecordingControllerState.stopped;
    // #4311 S1/S2 — the trip leaves the live loop HERE: nothing the loop or
    // the controller emits from now on may republish a phase mid-save.
    await _liveSub?.cancel();
    _liveSub = null;
    await _stateSub?.cancel();
    _stateSub = null;
    // #3795 — attribute the end BEFORE teardown. First-writer-wins, so
    // a cause already recorded (grace expiry, watchdog abort) survives.
    ctl.noteTermination(TripTermination(automatic
        ? TripTerminationReason.autoRecordDisconnect
        : TripTerminationReason.userStopped));
    final termination = ctl.termination;
    final sessionJournal = ctl.sessionJournal;
    if (!finalised) _host.setSaveStage(TripSaveStage.finalizingSummary);
    try {
      if (!finalised &&
          ctl.currentState == TripRecordingControllerState.recording) {
        await ctl.refreshOdometer();
      }
    } catch (e, st) {
      log.error(e, st, layer: ErrorLayer.providers, context: const {
        'where': 'Obd2RecordingPipeline.stop: refreshOdometer failed'
      });
    }
    // #1040/#1458 — snapshot both buffers BEFORE stop() tears the controller
    // down. #3878 — the whole trip comes back from the WAL (one isolate hop).
    final capturedSamples = await _host.readAllCapturedSamples();
    final capturedGpsDiagnostics =
        List<GpsSampleDiagnostic>.unmodifiable(ctl.capturedGpsSampleDiagnostics);
    // #2431 — GPS-estimate back-fill when no fuel PID; no-op otherwise.
    final filled = Obd2GpsEstimateFallback.fillWhenNoFuelPid(
      summary: await ctl.stop(allSamples: capturedSamples),
      samples: capturedSamples,
      vehicle: _readActiveVehicle(),
    );
    // #3500 — harvest the IMU fusion before the summary persists.
    final imuFusion = _imuFusion;
    _imuFusion = null;
    await imuFusion?.stop();
    final summary = imuFusion?.applyTo(filled.summary) ?? filled.summary;
    final odometerStartKm = ctl.odometerStartKm;
    final odometerLatestKm = ctl.odometerLatestKm;
    // #2509 — fix count BEFORE teardown (stationary-discard guard).
    final gpsFixCount = ctl.gpsFixCount;
    // #1374 phase 1 — tear down the Geolocator subscription. Best-effort.
    await _gps.stop();
    // #1615 — tear down the OEM-PID fuel-level poll. Best-effort.
    await _oemFuel.stop();
    _controller = null;
    var outcome = TripPersistOutcome.saved;
    if (!finalised) {
      // #2548 beat 2 / #726 — write to history (every trip, incl. discarded).
      _host.setSaveStage(TripSaveStage.savingToHistory);
      outcome = await _host.saveToHistory(
        summary,
        tripId: ctl.sessionId, // #4328 — the id its WAL row carries
        samples: filled.samples,
        gpsSampleDiagnostics: capturedGpsDiagnostics,
        automatic: automatic,
        vehicleId: _baselines.vehicleId,
        adapterMac: _adapterMac,
        adapterName: _adapterName,
        adapterFirmware: _adapterFirmware,
        gpsFixCount: gpsFixCount,
        // #3794 — how it ended + the lifecycle timeline, onto the trip.
        termination: termination,
        sessionJournal: sessionJournal,
      );
    }
    // #1303 / #4311 / #4328 — the WAL row goes once the write landed, never
    // after a failed one; a self-finalised trip's own save already retired it.
    if (!finalised && outcome.isSettled) await _host.clearActiveSnapshot();
    // #2548 — cloud upload is background work; the optional gate must not fail the save.
    try {
      if (!finalised && _ref.read(tripsSyncEnabledProvider)) {
        _host.setSaveStage(TripSaveStage.syncingToCloud);
      }
    } catch (e, st) {
      log.error(e, st, layer: ErrorLayer.providers, context: const {
        'where': 'Obd2RecordingPipeline.stop: sync-gate read'
      });
    }
    // #769 / #780 — flush learned baselines + sync before release.
    await _baselines.flushAndSync();
    // #1312 — clear the captured adapter identity once persisted.
    _adapterMac = _adapterName = _adapterFirmware = null;
    // #3527 keep-link (rationale in obd2_supervised_teardown.dart).
    await teardownServiceRespectingSupervisor(_ref, svc);
    _service = null;
    _host.state = _host.state.copyWith(
        phase: TripRecordingPhase.finished,
        clearSaveStage: true, // #4311 S2 — a save stage never outlives the save
        clearDropReason: true,
        reconnectPassiveWaiting: false,
        linkOwnerParked: false, // #4385
        parkedPromptDue: false);
    return StoppedTripResult(
      summary: summary,
      odometerStartKm: odometerStartKm,
      odometerLatestKm: odometerLatestKm,
      odometerLatestAt: ctl.odometerLatestAt, // #3877
      distanceKmAtOdometerLatest: ctl.distanceKmAtOdometerLatest,
      // #2509 — surface "no movement detected" only on a stationary discard.
      discardedNoMovement: outcome.isStationaryDiscard,
      entryId: outcome == TripPersistOutcome.saved ? ctl.sessionId : null,
      saveFailed: outcome == TripPersistOutcome.failed, // #4378
    );
  }
}
