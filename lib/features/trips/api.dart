// Copyright (c) 2026 Florian DITTGEN
// SPDX-License-Identifier: AGPL-3.0-or-later

/// Public API barrel of the `trips` feature (#3743, epic item 1).
///
/// Extracted from the `consumption` mega-feature (step 5/5 of the split,
/// refile of the half-done #3136): trip recording (pipeline, isolate
/// host, WAL, GPS/IMU fusion, live activity, PiP), trip history +
/// detail, trip domain models (samples, summaries, verdicts, baselines)
/// and the trips/baselines/trip_shares sync configs.
///
/// #3739 — the ONE canonical TripSummary/TripSample codec lives here.
/// The obd2 feature's WAL (active) + paused trip repositories delegate
/// to these functions through this barrel (the boundary test's
/// sanctioned seam) instead of maintaining drifted private copies.
///
/// Cross-feature consumers must import THIS file — never a path under
/// `data/`, `domain/`, `providers/` or `presentation/` of this feature.
/// Enforced by `test/lint/feature_boundary_test.dart` (epic #3129). The
/// export list is the contract measured at extraction time — wide, as
/// befits the former hub of 19 feature cycles; epic #3743 item 3
/// (barrel pruning) and item 2 (the TripSink inversion) shrink it. It
/// should only ever SHRINK.
library;

export 'data/baseline_sync.dart';
export 'data/baselines_sync.dart';
export 'data/pip_controller.dart';
export 'data/trip_dedup.dart';
export 'data/trip_history_repository.dart';
export 'data/trip_sample_codec.dart';
export 'data/trip_summary_codec.dart';
export 'data/trips_sync.dart';
export 'domain/accel_event_gate.dart';
export 'domain/climb_restart_detector.dart';
export 'domain/cold_start_baselines.dart';
export 'domain/direct_fuel_rate_detector.dart';
export 'domain/engine_power_factor.dart';
export 'domain/entities/gps_sample_diagnostic.dart';
// #3794 — recording-session transparency: the termination taxonomy and
// the lifecycle timeline are read by the obd2 feature (the controller
// records them) and by the export/UI surfaces.
export 'domain/entities/recording_session_event.dart';
export 'domain/entities/trip_termination.dart';
// #4352 (Epic #4351) — the protection contract: what native execution
// protection a session actually holds on THIS artifact. Read by the
// diagnostics export (driving_score) and, from S4/S5 on, by the owner
// implementation and the disclosure surface.
export 'domain/recording_protection.dart';
export 'domain/recording_protection_owner.dart';
export 'domain/recording_phase_codec.dart';
export 'domain/recording_session_journal.dart';
export 'domain/road_load_track.dart';
export 'domain/entities/trip_save_stage.dart';
export 'domain/fuel_event_attribution.dart';
export 'domain/gps_coverage_report.dart';
export 'domain/gps_driving_features.dart';
export 'domain/gps_track_distance.dart';
export 'domain/harsh_event.dart';
export 'domain/obd2_engine_coverage.dart';
export 'domain/obd2_trip_features.dart';
export 'domain/services/engine_off_transport.dart';
export 'domain/services/gear_inference.dart';
export 'domain/services/gps_live_estimate_folder.dart';
export 'domain/services/gps_live_fuel_estimator.dart';
export 'domain/services/gps_matrix_reconciler.dart';
export 'domain/services/speed_consumption_histogram.dart';
export 'domain/services/trip_consumed_liters.dart';
export 'domain/services/trip_consumption_reliability.dart';
export 'domain/services/trip_length_aggregator.dart';
export 'domain/situation_classifier.dart';
export 'domain/trip_recorder.dart';
export 'domain/trip_sample.dart';
export 'domain/trip_summary.dart';
export 'domain/trip_consumption_source_class.dart'; // #4230 / #4276
export 'domain/trip_fuel_source.dart'; // #3919
export 'domain/calibrated_trip_figures.dart'; // #3918
// #4233 — the per-sample fuzzy stage every estimated fuel rate passes
// through, and its one production engine (ADR 0024).
export 'domain/fuzzy_consumption/fuzzy_fuel_rate_stage.dart';
export 'domain/fuzzy_consumption/fuzzy_regime_shares.dart'; // ADR 0029
export 'domain/fuzzy_consumption/fuzzy_rule_fitter.dart';
export 'domain/trip_consumption_estimate.dart';
export 'domain/trip_consumption_provenance.dart';
export 'presentation/screens/trajets_map_screen.dart';
export 'presentation/screens/trip_detail_screen.dart';
export 'presentation/screens/trip_recording_screen.dart';
export 'presentation/widgets/broken_map_widgets.dart';
export 'presentation/widgets/consumption_display_settings_tiles.dart'; // #3883
export 'presentation/widgets/proximity_fill_bar.dart';
export 'presentation/widgets/trajets_record_fab.dart';
export 'presentation/widgets/trajets_tab.dart';
export 'presentation/widgets/trip_detail_charts.dart';
export 'presentation/widgets/trip_recording_banner.dart';
export 'presentation/widgets/recording/recording_stop_action.dart'
    show recordingStopBusyProvider, runRecordingStop;
export 'presentation/widgets/vehicle_adapter_section.dart';
export 'presentation/widgets/vehicle_baseline_section.dart';
export 'providers/auto_record_orchestrator.dart';
export 'providers/gps_movement_wake_nudge.dart'; // #4383
export 'providers/pip_mode_provider.dart';
export 'providers/reconnect_scanner_factory.dart';
export 'providers/recording_pipeline.dart';
export 'providers/reference_vehicle_match.dart';
export 'providers/speed_consumption_bins_provider.dart';
export 'providers/trip_baseline_recorder.dart';
export 'providers/trip_gps_stream_controller.dart';
export 'providers/trip_haptic_controller.dart';
export 'providers/trip_history_provider.dart';
export 'providers/trip_oem_fuel_level_controller.dart';
export 'providers/trip_recording_phase.dart';
export 'providers/trip_recording_provider.dart';
export 'providers/trip_recording_state.dart';
export 'providers/trip_tile_action_listener_provider.dart';
export 'providers/trip_ve_recompute_provider.dart';
export 'providers/wakelock_facade.dart';
// #3869 — the one-ZIP export writes one GPX per trip.
export 'data/exporters/gpx_exporter.dart' show buildGpxXml;

export 'domain/fuel_signal_evidence.dart';
export 'domain/imu_event_record.dart' show kImuEventRecordCap, kImuUnconfirmedRecordCap;
