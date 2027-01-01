// Copyright (c) 2026 Florian DITTGEN
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';

import 'package:geolocator/geolocator.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/logging/error_logger.dart';
import '../../../core/logging/app_log.dart';
import '../../../core/providers/consumption_display_provider.dart';
import '../../driving/providers/live_harsh_event_bus_provider.dart';
import '../../obd2/api.dart';
import 'active_vehicle_read.dart';
import '../domain/entities/trip_save_stage.dart';
import '../domain/services/gps_live_estimate_folder.dart';
import '../domain/trip_recorder.dart';
import 'gps_only_live_window.dart';
import 'gps_only_trip_wal.dart';
import 'gps_movement_wake_nudge.dart';
import 'gps_trip_fuel_backfill.dart';
import 'gps_sample_diagnostics_recorder.dart';
import 'motion_gated_gps_source.dart';
import 'recording_pipeline.dart';
import 'trip_recording_phase.dart';
import 'trip_recording_state.dart';

/// #2025 GPS-only recording pipeline, extracted from the [TripRecording]
/// notifier behind the [RecordingPipeline] strategy seam (#2190).
///
/// Lets users record a trajet without an OBD2 dongle: samples come from
/// Geolocator, the [TripRecorder] accumulator runs the same harsh-event /
/// distance / idle integration it does for OBD2 trips, and the persisted
/// summary carries `kind: TripKind.gpsOnly` so downstream surfaces
/// (confidence-tier badge, recording-screen redesign) can adapt.
///
/// Owns (moved off the notifier verbatim): the [TripRecorder], the
/// Geolocator [StreamSubscription], the raw [TripSample] buffer +
/// trip-start timestamp, the per-fix ingest ([_onPosition]), and the
/// stop path (summary build, #2080 GPS-fuel imputation, persist).
///
/// Deliberately NOT owned:
/// Publishing the notifier's Riverpod `state`, the last-trip identity
/// fields, and the shared `_saveToHistory` write stay on the notifier and
/// are reached through the injected [RecordingPipelineHost] — exactly the
/// host-seam idiom [DroppedSessionManager] uses (#2188). Riverpod-backed
/// reads (the Geolocator wrapper, the active vehicle's calibration
/// matrix) go through [_ref], mirroring [TripGpsStreamController].
class GpsOnlyRecordingPipeline implements RecordingPipeline {
  GpsOnlyRecordingPipeline({
    required this._ref,
    required this._host,
    GpsOnlyTripWal? wal, // #3248 — injectable for tests
    GpsSampleDiagnosticsRecorder? gpsDiagnostics, // #3253 — injectable
  })  : _wal = wal ?? GpsOnlyTripWal(),
        _gpsDiagnostics = gpsDiagnostics ?? GpsSampleDiagnosticsRecorder();

  final Ref _ref;
  final RecordingPipelineHost _host;
  final GpsOnlyTripWal _wal; // #3248 — write-ahead log

  // #3253 — per-fix cadence diagnostics (#1458), OBD2 parity: lights up
  // the trip-detail GpsDiagnosticsCard for GPS-only trips too.
  final GpsSampleDiagnosticsRecorder _gpsDiagnostics;

  final GpsOnlyLiveWindow _liveWindow = GpsOnlyLiveWindow(); // #3883

  @override
  bool get isGpsOnly => true;

  /// GPS-only recording has no live engine loop to pause — the position
  /// stream keeps running (#2227). Returns false so the phase is untouched.
  @override
  bool pause() => false;

  @override
  bool resume() => false;

  @override
  bool dismissParkedPrompt() => false; // #3862 — no engine to be off

  /// #3438 — the app was backgrounded: force-flush the WAL immediately so
  /// an imminent OS kill loses at most the fixes since this write, not the
  /// whole debounce window. No-op between trips (the recorder is null).
  /// Never throws — a WAL write must not take the recording path down.
  void onAppBackgrounded() {
    final recorder = _recorder;
    if (recorder == null) return;
    try {
      _wal.flushNow(recorder.buildSummary());
    } catch (e, st) {
      log.error(e, st, layer: ErrorLayer.providers, context: const {
        'where': 'GpsOnlyRecordingPipeline.onAppBackgrounded'
      });
    }
  }

  /// Pure accumulator — same recorder the OBD2 path uses, so the
  /// distance / harsh-event / idle integration is byte-identical.
  TripRecorder? _recorder;

  /// #3319 — owns the recording GPS subscription and motion-gates its cadence
  /// (fine while moving, coarse once stationary). Null between trips; opened
  /// on [start], cancelled on [stop].
  MotionGatedGpsSource? _gpsSource;
  /// #3878 — the LIVE window only (the WAL holds the whole trip); the
  /// full list is retained only while the WAL is not writable.
  final List<TripSample> _samples = [];
  static const int kGpsOnlyLiveWindow = 900;
  DateTime? _startedAt;

  /// #2760/#3500 — per-trip IMU sensor-fusion lifecycle, now the SHARED
  /// [TripImuFusion] collaborator (the OBD2 pipeline runs the same one, so
  /// both paths carry the accurate inertial signal). The detector folds the
  /// ~50 Hz inertial stream into a handful of in-memory counters — it NEVER
  /// buffers raw samples (the aggregate-only constraint). Null between
  /// trips; opened on [start], stopped + harvested on [stop], mirroring the
  /// Geolocator [_sub] lifecycle.
  TripImuFusion? _imuFusion;

  /// #2389 / #2506 — shared GPS-physics live-estimate + coaching folder.
  /// Turns the same GPS speed stream into a live L/100 km figure (instant
  /// + running-average + litres) and the GPS coaching hint, folding both
  /// the OBD2 [TripRecordingController] and this pipeline through one
  /// implementation so they can't diverge (#2506). Resolved once at [start]
  /// from the active vehicle + its calibration matrix; null between trips.
  GpsLiveEstimateFolder? _estimateFolder;

  /// Open the Geolocator stream, prime the recorder, and seed recording state.
  /// Moved verbatim from `TripRecording.startGpsOnly`'s body — the re-entrancy
  /// guard + `alreadyActive` short-circuit stay on the notifier, so this entry
  /// point assumes it is clear to start.
  void start() {
    _recorder = TripRecorder(
      maxIntegrationGapSeconds: 30,
      // #2663 — harsh events onto the shared live bus (dongle-less coaching).
      onHarshEvent: _ref.read(liveHarshEventBusProvider.notifier).add,
    );
    _samples.clear();
    _gpsDiagnostics.clear(); // #3253
    _host.lastTripStartedAt = _startedAt = DateTime.now(); // one instant
    _host.lastTripVehicleId = _host.readActiveVehicleId();
    // #3248 — seed the WAL so an OS kill recovers (not loses) the trip.
    _wal.seed(startedAt: _startedAt!, automatic: false, vehicleId: _host.readActiveVehicleId());
    // #2389 / #2506 — build the shared live physics estimate + coaching
    // folder from the active vehicle + its calibration matrix (physicsScale
    // #2388). A null vehicle / matrix falls back to the population-default
    // class + cold-start scale, so the estimate still flows on a fresh
    // install — it just isn't yet OBD2-anchored.
    final vehicle = tryReadActiveVehicleProfile(_ref,
        where: 'GpsOnlyRecordingPipeline: active vehicle unavailable');
    final matrix = vehicle?.gpsCalibration;
    _estimateFolder = GpsLiveEstimateFolder.forVehicle(vehicle, matrix);
    // Subscribe to the position stream at high accuracy — the
    // post-trip map polyline + confidence-tier UX both want ~10 m
    // precision. Permission failure is non-fatal: the stream errors
    // and we log; the user sees an unmoving recording until they
    // grant permission or stop.
    // #2646 — subscribe to the SHARED, refcounted broadcast position source
    // rather than a fresh per-call `getPositionStream`. The live
    // ApproachDetector subscribes to the same source the instant the trip
    // flips active (approach_state_provider.dart); two independent
    // `getPositionStream` listeners contend on geolocator's single platform
    // EventChannel and starve one of them, which broke the fuel-station radar
    // + swipe in GPS-only recording. One underlying subscription, multiplexed,
    // feeds every fix to both consumers.
    // #2766 — open the SHARED source with the fine, foreground-service
    // promoted recording settings (Android ~1 s + foreground service;
    // iOS automotiveNavigation + background updates) so the OS stops the
    // ~5 s background batching that coarsened the trace + analytics. Marked
    // `recording: true` so these settings WIN the cadence on the shared
    // upstream even if the ApproachDetector opened the channel first with its
    // coarse settings. The notification copy comes from the already-merged
    // ARB keys, resolved for the active in-app language without a
    // BuildContext (this runs from the notifier, not a widget).
    _gpsSource = MotionGatedGpsSource(ref: _ref, onPosition: _onPosition)
      ..start();
    // #2760/#3500 — attach the shared per-trip IMU fusion. The detector
    // feeds confirmed accel/brake episodes onto the SAME live harsh-event
    // bus the OBD2 / GPS-speed paths use (mirroring the recorder's
    // onHarshEvent above), so spoken coaching fires without a dongle. Sensor
    // failure is non-fatal — logged inside the fusion; the trip still
    // records off GPS alone.
    _imuFusion = buildTripImuFusion(
      _ref,
      onEvent: _ref.read(liveHarshEventBusProvider.notifier).add,
      where: 'GpsOnlyRecordingPipeline.start',
    )..start();
    // Seed the state so the recording screen renders immediately
    // (the first GPS fix can be 1-3 s away on a cold start).
    _host.state = _host.state.copyWith(
      phase: TripRecordingPhase.recording,
      live: const TripLiveReading(
        elapsed: Duration.zero,
        distanceKmSoFar: 0,
      ),
    );
  }

  // #3570 — movement-wake nudge for a parked link ([GpsMovementWakeNudge]).
  late final GpsMovementWakeNudge _wakeNudge = GpsMovementWakeNudge(
    onSustainedMovement: Obd2VehiclePower.instance.noteMotion,
    wake: () {
      try {
        _ref.read(obd2ReconnectProvider.notifier).supervisor.wake();
      } catch (e, st) {
        log.error(e, st, layer: ErrorLayer.providers, context: const {
          'where': 'GpsOnlyRecordingPipeline: movement wake failed',
        });
      }
    },
  );

  void _onPosition(Position p) {
    final recorder = _recorder;
    final startedAt = _startedAt;
    if (recorder == null || startedAt == null) return;
    // Geolocator can report a stale fix in the first emit before the
    // GPS warms up — guard against speed = NaN / negative.
    final speedMps = p.speed.isFinite && p.speed >= 0 ? p.speed : 0.0;
    final sample = TripSample(
      timestamp: p.timestamp,
      speedKmh: speedMps * 3.6,
      rpm: null, // #2692 C4-G — GPS-only has no engine signal.
      latitude: p.latitude.isFinite ? p.latitude : null,
      longitude: p.longitude.isFinite ? p.longitude : null,
      altitudeM: p.altitude.isFinite ? p.altitude : null,
      hAccuracyM: p.accuracy.isFinite ? p.accuracy : null,
      bearingDeg: p.heading.isFinite ? p.heading : null,
    );
    // #3253 kept the FIX clock (OS batching visible); #3785 records BOTH
    // arrival and fixAt — their difference separates a stalled delivery
    // from genuinely lost reception.
    _gpsDiagnostics.record(fixAt: p.timestamp);
    // #2760 — the IMU detector's gates track the real speed (it has none).
    _imuFusion?.feedSpeedKmh(sample.speedKmh);
    // #3570 — sustained motion wakes a parked link without asserting engine power.
    _wakeNudge.onSpeed(sample.speedKmh);
    // #3319 — motion-gate the receiver (FGS-approved builds only).
    _gpsSource?.onSpeed(sample.speedKmh, DateTime.now().difference(startedAt));
    // #2653 — Doppler ground speed is differentiable: tag it `gps` so harsh
    // scoring stays gated-not-suppressed (unlike the `virtual` source).
    recorder.onSample(sample, distanceSource: kDistanceSourceGps);
    final summary = recorder.buildSummary();
    // #2389 / #2506 — the SHARED estimate + coaching folder (also the OBD2
    // live path); null at standstill / before warm-up, which is correct.
    final estimate = _estimateFolder?.fold(sample) ?? GpsLiveEstimate.none;
    // #3329 — stamp the per-fix GPS fuel estimate (L/h) onto the sample so
    // the trip-path heatmap colours by consumption; #3878 — BEFORE the
    // sample reaches the WAL (the saved trip is built from it).
    final instant = estimate.instantLPer100Km;
    final stamped = (instant != null && sample.speedKmh > 0)
        ? sample.copyWithEstimatedFuelRate(instant / 100.0 * sample.speedKmh)
        : sample;
    _samples.add(stamped);
    _wal.onSample(stamped, summary); // #3248 — debounced WAL flush
    if (_wal.walWritable && _samples.length > kGpsOnlyLiveWindow) {
      _samples.removeRange(0, _samples.length - kGpsOnlyLiveWindow);
    }
    final coaching = estimate.coachingHint;
    final live = TripLiveReading(
      speedKmh: sample.speedKmh,
      distanceKmSoFar: summary.distanceKm,
      elapsed: DateTime.now().difference(startedAt),
      gpsEstimatedLPer100Km: estimate.instantLPer100Km,
      gpsEstimatedAvgLPer100Km: estimate.avgLPer100Km,
      gpsEstimatedFuelLitersSoFar: estimate.fuelLitersSoFar,
    );
    _host.state = _host.state.copyWith(
      phase: TripRecordingPhase.recording,
      // #3883 — rolling "last N s" window stamped from the estimate.
      live: _liveWindow.stamp(live,
          sample: sample,
          instantLPer100Km: instant,
          windowSeconds:
              _ref.read(consumptionDisplaySettingProvider).windowSeconds),
      gpsCoachingHint: coaching,
      clearGpsCoachingHint: coaching == null,
    );
  }

  @override
  Future<StoppedTripResult> stop({bool automatic = false}) async {
    final recorder = _recorder;
    await _gpsSource?.cancel();
    _gpsSource = null;
    // #2760/#3500 — tear down the IMU stream alongside the GPS one so no
    // inertial subscription survives between trips (the battery / lifecycle
    // bound). The fusion's counters stay readable for the harvest below.
    final imuFusion = _imuFusion;
    _imuFusion = null;
    await imuFusion?.stop();
    if (recorder == null) {
      _wal.clear();
      _host.state = const TripRecordingState();
      return const StoppedTripResult.empty();
    }
    // #3878 — the whole trip comes back from the WAL, not the live ring.
    final samples = List<TripSample>.unmodifiable(await _wal.readAll());
    // #2548 — staged save-progress: flip into the transient `saving` phase
    // so the recording screen shows the inline TripSaveProgress card
    // while the dongle-less trip is wrapped up. Building the summary
    // (+ #2080 GPS-fuel imputation) is the first beat. The GPS-only path
    // never uploads inline, so it has no `syncingToCloud` beat.
    _host.setSaveStage(TripSaveStage.finalizingSummary);
    // #2025 — derive `kind` from the actual sample stream rather than
    // hardcoding `gpsOnly`. If [appendObd2Sample] (or any future
    // mid-trip path) injected OBD2 samples into the buffer, the
    // resulting kind correctly flips to `gpsPlusObd2`.
    final kind = TripKind.fromSamples(samples);
    // #2760 — stamp the aggregate-only IMU event counts. THREE scalars; the
    // raw ~50 Hz inertial stream was folded into them in real time and is
    // never persisted.
    //
    // #2895 — PREFER the IMU counts for the `harshAccelerations` / `harshBrakes`
    // the driving score reads whenever the inertial sensor actually RAN —
    // INCLUDING when it counted zero. A direct inertial reading is the accurate
    // harsh-manoeuvre signal; the GPS speed-derivative the recorder used can
    // differentiate ~1 Hz Doppler noise into impossible >1 g spikes (the
    // #2895 Peugeot 107: IMU 0 vs GPS 16, maxAccelG 1.086). So a genuine IMU
    // zero must VETO the noisy GPS over-count — the old `(imuAccel > 0 ||
    // imuBrake > 0)` gate let the over-count win on exactly the smooth trip it
    // should have zeroed. We gate on the sensor having run, not on it being
    // non-zero, and on EITHER kind: the IMU detector runs in this dongle-less
    // pipeline regardless of whether OBD2 attached mid-trip (a gpsPlusObd2
    // trip that started dongle-less still has the accurate inertial counts).
    // `imuActive` is persisted so the trip-detail score recompute reconciles
    // the same way. When the sensor never ran (no IMU hardware / OBD2-from-the-
    // start), the (now physically-clamped) GPS-derived counts stay the source.
    var summary = recorder.buildSummary().copyWith(kind: kind);
    // #3500 — the stamp + #2895 veto now live on the shared fusion, so the
    // OBD2 pipeline applies the exact same semantics.
    if (imuFusion != null) summary = imuFusion.applyTo(summary);
    // #2080/#3252/#3576 — stop-time fuel backfill (batch estimate into
    // the measured fields, live-folder estimate into the `~` fields
    // when the batch declines); see [backfillGpsTripFuel].
    summary = backfillGpsTripFuel(
      summary,
      samples: samples,
      vehicleCalibration: tryReadActiveVehicleProfile(_ref,
              where: 'GpsOnlyRecordingPipeline: active vehicle unavailable')
          ?.gpsCalibration,
      liveFolder: _estimateFolder,
    );
    // #2548 — second beat: writing the finished trip to Hive history.
    _host.setSaveStage(TripSaveStage.savingToHistory);
    // #2509 — each GPS fix feeds one sample through the recorder, so the
    // GPS-fix count equals the captured-sample count here. Threaded so the
    // guard treats a genuinely-stationary GPS-only stop consistently and
    // the outcome can surface the "no movement" notice.
    final tripId = _wal.id; // #4328 — the id its WAL row carries
    final outcome = await _host.saveToHistory(
      summary,
      tripId: tripId,
      samples: samples,
      automatic: automatic,
      // #3253 — #1458 cadence diagnostics, OBD2 parity.
      gpsSampleDiagnostics: _gpsDiagnostics.snapshot,
      gpsFixCount: samples.length,
    );
    if (outcome.isSettled) _wal.clear(); // #4328 — kept after a failed write
    _recorder = null;
    _samples.clear();
    _gpsDiagnostics.clear();
    _startedAt = null;
    _estimateFolder = null;
    _host.state = const TripRecordingState();
    return StoppedTripResult(
      summary: summary,
      odometerStartKm: null,
      odometerLatestKm: null,
      // #2509 — surface a "no movement detected" notice when the
      // dongle-less trip was discarded as genuinely stationary.
      discardedNoMovement: outcome.isStationaryDiscard,
      entryId: outcome == TripPersistOutcome.saved ? tripId : null,
      saveFailed: outcome == TripPersistOutcome.failed, // #4378
    );
  }

  /// #2025 — mid-trip upgrade hook. Appends an externally-built
  /// [TripSample] (carrying OBD2 telemetry) to the in-progress buffer +
  /// recorder so the final [TripSummary.kind] flips to `gpsPlusObd2` via
  /// [TripKind.fromSamples].
  ///
  /// No-op once the pipeline has stopped (the recorder is null). Future
  /// UX surface (banner: "OBD2 detected — attach to current trip?")
  /// drives this; until then it exists so the acceptance scenario is
  /// testable + the data layer supports it the moment any caller starts
  /// producing OBD2-flavoured samples. Reached only through the notifier's
  /// `@visibleForTesting` `debugAppendObd2SampleToGpsOnly`.
  void appendObd2Sample(TripSample sample) {
    final recorder = _recorder;
    if (recorder == null) return;
    _samples.add(sample);
    recorder.onSample(sample);
    // #3878 — the WAL is what the saved trip is built from: every sample
    // that enters the ring enters the WAL too.
    _wal.onSample(sample, recorder.buildSummary());
    if (_wal.walWritable && _samples.length > kGpsOnlyLiveWindow) {
      _samples.removeRange(0, _samples.length - kGpsOnlyLiveWindow);
    }
  }
}
