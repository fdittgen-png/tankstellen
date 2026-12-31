// Copyright (c) 2026 Florian DITTGEN
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/widgets/snackbar_helper.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../feature_management/api.dart';
import '../../../vehicle/providers/vehicle_providers.dart';
import '../../../obd2/api.dart';
import '../../providers/trip_recording_provider.dart';
import '../screens/trip_recording_screen.dart';
import 'recording_start_coordinator.dart';

/// The "Start / Resume recording" FAB for the Trajets section (#2494).
///
/// Extracted out of [TrajetsTab] so the trajets list can route this FAB
/// through `PageScaffold.floatingActionButton` (the same Scaffold FAB slot
/// the Carburant tab already uses) rather than the old hand-rolled
/// `Stack + Positioned` overlay — which double-counted the system bottom
/// inset. This widget owns the #2274 recording-start orchestration (the
/// `RecordingStartCoordinator` pre-warm + start-now-connect-later flow);
/// the tab body is now a pure list.
class TrajetsRecordFab extends ConsumerStatefulWidget {
  const TrajetsRecordFab({super.key});

  @override
  ConsumerState<TrajetsRecordFab> createState() => _TrajetsRecordFabState();
}

class _TrajetsRecordFabState extends ConsumerState<TrajetsRecordFab> {
  /// #2274 — owns the pre-warm (concern 3) + start-now-connect-later
  /// (concern 2) orchestration.
  final RecordingStartCoordinator _starter = RecordingStartCoordinator();

  @override
  void initState() {
    super.initState();
    // #2274 concern 3 — kick the BLE pre-warm after the first frame so
    // it never competes with the tab's initial layout, and read
    // providers off a post-frame callback where `ref` is safe to use.
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => _starter.maybePrewarm(ref),
    );
  }

  @override
  void dispose() {
    _starter.dispose();
    super.dispose();
  }

  // A fast double tap, or an active trip appearing during GPS startup,
  // must not push multiple recording screens or begin a second session.
  bool _openingRecordingRoute = false;

  Future<void> _onStartRecording() async {
    if (_openingRecordingRoute) return;
    _openingRecordingRoute = true;
    try {
      await _startOrOpenRecording();
    } finally {
      _openingRecordingRoute = false;
    }
  }

  Future<void> _openRecordingRoute() async {
    if (!mounted) return;
    await Navigator.of(context).push<TripSaveResult?>(
      MaterialPageRoute(builder: (_) => const TripRecordingScreen()),
    );
  }

  Future<void> _startOrOpenRecording() async {
    final current = ref.read(tripRecordingProvider);
    // Session ownership takes priority over the current feature setting.
    // A user returning during a drop, GPS degradation or a pending start
    // must reopen that session, not start a new one or be locked out.
    if (current.isActive || current.isConnecting || current.isSaving) {
      await _openRecordingRoute();
      return;
    }

    final notifier = ref.read(tripRecordingProvider.notifier);
    // #2025 — when the user has disabled "Require OBD2 for trip
    // recording", start a GPS-only trip.
    final flags = ref.read(enabledFeaturesProvider);
    final obd2Required = flags.contains(Feature.obd2Optional);
    if (!obd2Required) {
      await notifier.startGpsOnly();
      await _openRecordingRoute();
      return;
    }
    // #2274 concern 2 — start-now-connect-later. Enter the transient
    // connecting phase and push the recording screen IMMEDIATELY (just
    // like the GPS-only path above), then run the connect + prime in the
    // background with the inline TripStartProgress resolving in-place on
    // the recording screen. The user lands in the recording mode at once
    // and the activity is foreground+active before they can leave to
    // Maps (which makes the onUserLeaveHint auto-PiP — concern 4 — fire
    // reliably). Previously the connect blocked here and the screen only
    // pushed after connect+prime completed.
    final generation = notifier.enterConnecting();
    if (generation == null) {
      final latest = ref.read(tripRecordingProvider);
      if (latest.isActive || latest.isConnecting || latest.isSaving) {
        await _openRecordingRoute();
      }
      return;
    }
    // Push the recording route FIRST. The picker can open synchronously
    // on a pre-warm miss, so starting the coordinator before this push
    // could bury its modal underneath the recording screen.
    final recordingRoute = MaterialPageRoute<TripSaveResult?>(
      builder: (_) => const TripRecordingScreen(),
    );
    final routeClosed = Navigator.of(context).push(recordingRoute);
    if (!mounted || !recordingRoute.isCurrent ||
        !notifier.isCurrentConnectAttempt(generation)) {
      notifier.cancelConnectAttempt(generation);
      await routeClosed;
      return;
    }
    // Connect concurrently with the now-foreground recording route.
    unawaited(
      _starter.connectAndStart(
        ref,
        notifier: notifier,
        generation: generation,
        isMounted: () => mounted,
        openPicker: () async {
          // A late pre-warm miss must never open a modal on a route the
          // user already left, or for a cancelled/replaced generation.
          if (!mounted || !recordingRoute.isCurrent ||
              !notifier.isCurrentConnectAttempt(generation)) {
            return null;
          }
          // #1188 — silent `connectByMac` fast path for a paired adapter;
          // the picker opens the modal sheet only when that fails. Plumbing
          // both the MAC + display name lets it surface a concrete fallback
          // snackbar ("Couldn't reach 'X' …") rather than a generic one.
          final activeVehicle = ref.read(activeVehicleProfileProvider);
          return showObd2AdapterPicker(
            context,
            pinnedMac: activeVehicle?.obd2AdapterMac,
            pinnedAdapterName: activeVehicle?.obd2AdapterName,
          );
        },
        onConnectionError: (error) {
          // Only an OBD2 connection error carries user-facing copy; other
          // failures are logged by the coordinator and stay silent.
          if (error is Obd2ConnectionError && mounted) {
            SnackBarHelper.showError(
              context,
              error.localizedMessage(AppLocalizations.of(context)),
            );
          }
        },
      ),
    );
    await routeClosed;
  }

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    // When a trip is already recording in the background (#1237), the
    // CTA changes shape: same `_onStartRecording` handler — which jumps
    // back into the live recording screen — but a different label + icon
    // so the user understands tapping returns them to the live trip
    // rather than starting a new one.
    // #3153 — select the two booleans this FAB renders from instead of
    // the whole trip state, so the 4 Hz live emits during a recording
    // don't rebuild the FAB 4×/s.
    final isRecordingActive = ref.watch(
      tripRecordingProvider.select((s) => s.isActive),
    );
    // #2274 concern 2 — while a start is connecting, the recording
    // screen is already foreground showing the inline progress; reflect
    // that on the CTA too so a glance at the tab matches.
    final isConnecting = ref.watch(
      tripRecordingProvider.select((s) => s.isConnecting),
    );
    final isSaving = ref.watch(
      tripRecordingProvider.select((s) => s.isSaving),
    );
    final label = isConnecting
        ? l.tripStartProgressConnectingAdapter
        : isSaving
            ? l.tripRecordingSavingTitle
            : isRecordingActive
                ? l.trajetsResumeRecordingButton
                : l.trajetsStartRecordingButton;
    final icon = Icon(
      isRecordingActive || isConnecting || isSaving
          ? Icons.visibility
          : Icons.fiber_manual_record,
    );
    final width = MediaQuery.sizeOf(context).width;
    final narrow = width < 360 ||
        MediaQuery.textScalerOf(context).scale(14) > 18;
    // At large accessibility text sizes the fixed-height extended FAB
    // cannot safely fit a long translation. Keep its full semantic label
    // and a large icon target rather than squeezing/clipping the words.
    if (narrow) {
      return FloatingActionButton(
        key: const Key('trajets_start_recording_button'),
        onPressed: _onStartRecording,
        tooltip: label,
        child: icon,
      );
    }
    return FloatingActionButton.extended(
      key: const Key('trajets_start_recording_button'),
      onPressed: _onStartRecording,
      tooltip: label,
      icon: icon,
      label: ConstrainedBox(
        constraints: BoxConstraints(maxWidth: width * 0.6),
        child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
      ),
    );

  }
}
