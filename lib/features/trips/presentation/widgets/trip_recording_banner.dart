// Copyright (c) 2026 Florian DITTGEN
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/domain/consumption_unit.dart';
import '../../../../core/providers/consumption_display_provider.dart';
import '../../../../core/services/approach_detector.dart';
import '../../../../core/utils/edge_to_edge.dart';
import '../../../approach/providers/effective_approach_state_provider.dart';
import '../../../approach/providers/nearest_station_radar_provider.dart';
import '../../../profile/providers/effective_fuel_type_provider.dart';
import '../../../profile/providers/profile_provider.dart';
import '../../../../core/domain/fuel_type.dart';
import '../../../../core/domain/station.dart';
import '../../../search/providers/radar_search_provider.dart';
import '../../../search/providers/search_filters_provider.dart';
import '../../../obd2/api.dart';
import '../../providers/live_activity_provider.dart';
import '../../providers/vehicle_odometer_tracker.dart';
import 'parked_prompt_pill.dart';
import '../../../fill_ups/api.dart';
import '../../providers/pip_mode_provider.dart';
import '../../providers/trip_recording_provider.dart';
import 'gps_degraded_banner.dart';
import 'trip_recording_banner_palette.dart';
import 'trip_recording_pip_price_layout.dart';
import 'trip_recording_pip_view.dart';

/// The app-wide recording wrapper (#726 + #768, emptied of chrome by
/// #3959).
///
/// It is mounted through `MaterialApp.builder`, so it sits above every
/// screen. In healthy recording it adds no app chrome. It arms the always-on
/// side-effects (iOS Live Activity sync, the OBD2 fuel-level and odometer
/// trackers), owns the Picture-in-Picture branch — the reduced tile IS this
/// widget — reserves a bounded notice lane for pause / GPS-degraded / parked status
/// without covering controls. Idle OBD2 connection feedback belongs to the
/// existing vehicle toolbar, not to an app-wide strip.
///
/// #3959 — the band-coloured efficiency strip it used to draw during a
/// recording is gone: that signal is the recording form's own
/// [LiveBandHeader] and the PiP tile's background colour.
class TripRecordingBanner extends ConsumerWidget {
  final Widget child;

  const TripRecordingBanner({super.key, required this.child});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // #3613 — this wrapper sits above EVERY screen and the recording
    // state emits at ~1 Hz, so watch only the fields the strip renders
    // (phase, situation, band, liveDeltaFraction, live reading); the
    // non-rendered fields each have their own widget and no longer
    // rebuild the whole app subtree (the record's == is structural).
    // The PiP branch below re-watches the full state: the PiP tile is
    // the ONLY thing on screen there, so selecting buys nothing.
    final view = ref.watch(
      tripRecordingProvider.select(
        (s) => (
          phase: s.phase,
          live: s.live,
          situation: s.situation,
          band: s.band,
          liveDeltaFraction: s.liveDeltaFraction,
          parkedPromptDue: s.parkedPromptDue,
        ),
      ),
    );
    // Re-assembled projection carrying exactly the rendered fields —
    // keeps TripRecordingBannerContent/_semanticsLabel signatures (and
    // behaviour) identical.
    final state = TripRecordingState(
      phase: view.phase,
      live: view.live,
      situation: view.situation,
      band: view.band,
      liveDeltaFraction: view.liveDeltaFraction,
      parkedPromptDue: view.parkedPromptDue,
    );

    // #3170 — arm the iOS Live Activity sync here, where every screen
    // passes through (MaterialApp.builder), so the lock-screen/Dynamic
    // Island surface tracks the trip no matter which route was visible
    // when the user switched to their navigation app. Inert no-op off
    // iOS (the provider subscribes to nothing); guarded like the PiP
    // watches below so a harness without the full graph never crashes.
    try {
      ref.watch(liveActivitySyncProvider);
    } on Object {
      // best-effort surface — never let it take the banner down
    }
    // #3647 — arm the OBD2 fuel-level tracker the same way: it persists
    // the live tank reading per vehicle so the Carburant card can show
    // the sensor truth BETWEEN drives (tank level v2 — fills anchor,
    // the sensor tracks, no trip simulation). Watching from the banner
    // keeps it alive for backgrounded recordings on every route.
    try {
      ref.watch(obd2FuelLevelTrackerProvider);
      ref.watch(vehicleOdometerTrackerProvider); // #3877
    } on Object {
      // best-effort — a harness without the recording graph skips it
    }

    // #1977 — once the OS shrinks the app into a Picture-in-Picture
    // tile, render ONLY the compact trip strip. This wrapper sits above
    // every screen, so collapsing here strips the shell chrome (the
    // bottom nav bar, app bars) out of the tile no matter which route
    // was visible when PiP fired.
    if (ref.watch(pipModeProvider)) {
      // #2163 — guard every watch: under tests that don't bootstrap
      // Hive the chain raises and would crash the PiP tile.
      ApproachState? approach;
      var fuel = FuelType.e10;
      // #2661 — the nearest priced radar station off the polling fallback,
      // plus the radar radius (for the proximity bar). Both guarded; a raise
      // leaves them null so the tile degrades to the consumption layout.
      Station? radarStation;
      double? radiusMeters;
      try {
        approach = ref.watch(effectiveApproachStateProvider);
      } on Object {
        /* fall back to null */
      }
      try {
        fuel = ref.watch(effectiveFuelTypeProvider);
      } on Object {
        /* keep e10 */
      }
      try {
        radarStation = ref.watch(nearestStationRadarProvider).value;
      } on Object {
        /* no radar station */
      }
      try {
        final p = ref.watch(activeProfileProvider);
        if (p != null) radiusMeters = p.approachRadiusKm * 1000.0;
      } on Object {
        /* no radius */
      }
      // #2677 — guarded fallback for the on-search Fuel Station Radar PiP
      // (no trip required): when the trip radar found nothing AND the
      // on-search radar is active, feed its nearest priced station into the
      // SAME price layout (the search radius is the proximity bar's radius).
      // Reuses TripRecordingPipPriceLayout + fuelStationRadarPalette unchanged
      // — no parallel PiP host.
      var searchRadarActive = false;
      if (radarStation == null) {
        try {
          if (ref.watch(radarSearchProvider).active) {
            searchRadarActive = true;
            radarStation = ref.watch(radarSearchNearestProvider);
            radiusMeters = ref.watch(searchRadiusProvider) * 1000.0;
          }
        } on Object {
          /* no on-search radar */
        }
      }
      // #2964 — tapping the floating PiP tile body restores the full app.
      // Built here where `ref` is in scope; the controller is the app-wide
      // singleton (PiP is Activity-bound) and bringToFront is an inert no-op
      // off Android, so the tile stays safe on every other platform.
      void onBodyTap() {
        try {
          unawaited(ref.read(pipControllerProvider).bringToFront());
        } on Object {
          // Best-effort: a failed reorder just leaves the tile in PiP.
        }
      }

      return _pipView(
        context,
        // #3613 — the tile is the whole UI in PiP: hand it the full state.
        ref.watch(tripRecordingProvider),
        approachState: approach,
        fuelType: fuel,
        radarStation: radarStation,
        radiusMeters: radiusMeters,
        searchRadarActive: searchRadarActive,
        onBodyTap: onBodyTap,
        unit: ref.watch(consumptionDisplaySettingProvider).unit, // #3883
      );
    }

    // #3529 — keep the single link supervisor alive on every route, even
    // when no trip is running. Its status is presented by Obd2StatusChip
    // in the existing vehicle toolbar; never reserve a global idle lane.
    ref.watch(obd2ReconnectProvider.notifier);

    // The global wrapper must never draw over the actual Navigator, its
    // app bars, modal controls or system status bar. Reserve a bounded,
    // scrollable lane *in flow* while a notice is present instead. A
    // healthy recording still adds no app chrome. Keep the child in the
    // same Expanded slot across phases so a reconnect cannot remount the
    // navigation subtree. Consume the status-bar inset once (not again
    // inside the nested AppBar).
    final paused = state.phase == TripRecordingPhase.pausedDueToDrop;
    final theme = Theme.of(context);
    // #4678 — the SafeArea is above the Navigator's painted Scaffold. Paint
    // behind it explicitly, otherwise a transparent gap shows the native
    // window's black background whenever a recording consumes the inset.
    final background =
        theme.appBarTheme.backgroundColor ?? theme.colorScheme.surface;
    final brightness = ThemeData.estimateBrightnessForColor(background);
    // AppBar no longer covers the top inset while recording, so its
    // annotated region cannot determine status-icon contrast there.
    // Keep the normal transparent bars; only own icon contrast when active.
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: state.isActive
          ? EdgeToEdge.overlayStyle.copyWith(
              statusBarBrightness: brightness,
              statusBarIconBrightness: brightness == Brightness.dark
                  ? Brightness.light
                  : Brightness.dark,
            )
          : EdgeToEdge.overlayStyle,
      child: ColoredBox(
        key: const Key('recordingRootBackground'),
        color: background,
        child: SafeArea(
          top: state.isActive,
          bottom: false,
          left: false,
          right: false,
          child: LayoutBuilder(
            builder: (context, constraints) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                if (state.isActive)
                  ConstrainedBox(
                    key: const Key('recordingNoticeLane'),
                    // Even at large accessibility text sizes or in landscape,
                    // the route keeps the majority of the available height.
                    // Long notices scroll independently rather than moving
                    // the Stop/Back controls off-screen.
                    constraints: BoxConstraints(
                      maxHeight: constraints.maxHeight * 0.4,
                    ),
                    child: SafeArea(
                      top: false,
                      bottom: false,
                      child: SingleChildScrollView(
                        primary: false,
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            // One notice at a time: an actual recording pause
                            // wins over the parked prompt and GPS information.
                            // Keep the GPS widget mounted for its debounce/grace
                            // state machine; Offstage removes hits and semantics.
                            Offstage(
                              offstage: !paused,
                              child: const Obd2PauseBanner(),
                            ),
                            Offstage(
                              offstage: paused || !state.parkedPromptDue,
                              child: const ParkedPromptPill(),
                            ),
                            Offstage(
                              offstage: paused || state.parkedPromptDue,
                              child: GpsDegradedBanner(
                                allowReset: !paused && !state.parkedPromptDue,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                  )
                else
                  const SizedBox.shrink(),
                Expanded(child: child),
              ],
            ),
          ),
        ),
      ),
    );
  }

  /// Full-bleed PiP tile (#1977/#2068 — layout in [TripRecordingPipView]).
  Widget _pipView(
    BuildContext context,
    TripRecordingState state, {
    required ApproachState? approachState,
    required FuelType fuelType,
    required Station? radarStation,
    required double? radiusMeters,
    bool searchRadarActive = false,
    VoidCallback? onBodyTap,
    ConsumptionUnit unit = ConsumptionUnit.lPer100Km, // #3883
  }) {
    if (!state.isActive) {
      // #2677 — the on-search Fuel Station Radar runs WITHOUT a trip. When it
      // owns the PiP tile and has a nearest priced station, render the SAME
      // price layout (no trip state needed — the layout is paint-only) instead
      // of the neutral panel. Reuses TripRecordingPipPriceLayout +
      // fuelStationRadarPalette unchanged.
      if (searchRadarActive && radarStation != null) {
        final palette = fuelStationRadarPalette(fuelType);
        return TripRecordingPipPriceLayout(
          station: radarStation,
          fuel: fuelType,
          backgroundColor: palette.background,
          foregroundColor: palette.foreground,
          distanceMeters: radarStation.dist > 0
              ? radarStation.dist * 1000.0
              : null,
          radiusMeters: radiusMeters,
          onBodyTap: onBodyTap,
        );
      }
      // A trip ended while the app sat in PiP — the OS restores the
      // full window momentarily; a neutral panel avoids flashing the
      // shell (and its nav bar) back into the tile in the meantime.
      return Material(color: Theme.of(context).colorScheme.surface);
    }
    // #2382 — when the tile leads with a fuel price (in-radius/leaving OR the
    // #2661 polling radar station) it adopts the FUEL TYPE's colour so it
    // matches the same hue the fuel wears everywhere else (price columns, map
    // markers). Outside any radar lead it keeps the driving-band palette.
    final inRadius =
        approachState is ApproachInRadius || approachState is ApproachLeaving;
    final leadsWithRadar = inRadius || radarStation != null;
    final palette = leadsWithRadar
        ? fuelStationRadarPalette(fuelType)
        : bandPalette(context, state.band, state.phase);
    return TripRecordingPipView(
      state: state,
      backgroundColor: palette.background,
      foregroundColor: palette.foreground,
      unit: unit, // #3883
      // #2163 — null outside any radius → PiP keeps the default layout.
      approachState: approachState,
      fuelType: fuelType,
      // #2661 — the polling radar station + its distance + the radar radius.
      radarStation: inRadius ? null : radarStation,
      radarDistanceMeters: radarStation != null && radarStation.dist > 0
          ? radarStation.dist * 1000.0
          : null,
      radiusMeters: radiusMeters,
      onBodyTap: onBodyTap,
    );
  }

}
