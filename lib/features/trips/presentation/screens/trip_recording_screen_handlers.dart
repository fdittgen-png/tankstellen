// Copyright (c) 2026 Florian DITTGEN
// SPDX-License-Identifier: AGPL-3.0-or-later

part of 'trip_recording_screen.dart';

/// #3762 — recording event handlers of `_TripRecordingScreenState`
/// (stop / pause / delete / back-press / coach + broken-MAP SnackBars),
/// split out as a `part` mixin under the #1680 file-length
/// decomposition. Move-only: behaviour preserved, every member verbatim
/// from trip_recording_screen.dart.
///
/// #4037 — the pin state it used to inherit is now the State's owned
/// [TripRecordingPinController]; `_onStop` asks that collaborator to
/// release the lock instead of writing a field it shares with the
/// push-pin actions.
mixin _TripRecordingEventHandlers on ConsumerState<TripRecordingScreen> {
  bool _stopping = false;

  /// Owned by the State (abstract — the State's field satisfies it
  /// implicitly): the pin / wake-lock collaborator.
  TripRecordingPinController get _pin;

  /// Show the visual eco-coach SnackBar. Lifecycle-gated: this is
  /// only called while the recording screen is mounted because the
  /// stream subscription only exists between initState and dispose.
  /// The provider gates EMISSION on the haptic-eco-coach toggle, so
  /// no event reaches us when the toggle is off — no need to
  /// double-gate here.
  void _onCoachEvent(CoachEvent _) {
    if (!mounted) return;
    final l = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) return;
    messenger.hideCurrentSnackBar();
    // #2173 — iconated info row through the centralized helper (adds the
    // liveRegion announce; same icon/text/Key/duration as before).
    messenger.showSnackBar(
      SnackBarHelper.iconatedInfoSnackBar(
        Icons.eco,
        l.hapticEcoCoachSnackBarMessage,
        key: const Key('hapticEcoCoachSnackBar'),
        duration: const Duration(seconds: 4),
      ),
    );
  }

  /// #3963 — Stop SAVES and LEAVES. `stop()` already persisted the trip
  /// (#1185/#3582), so the summary screen that followed had one job: to be
  /// dismissed, by a driver. The screen pops instead and the trip is in the
  /// Trajets list; the delete that summary offered rides the confirmation
  /// snackbar, so a mis-stop is still one tap from gone.
  Future<void> _onStop() async {
    if (_stopping) return;
    final current = ref.read(tripRecordingProvider);
    if (current.isConnecting) {
      ref.read(tripRecordingProvider.notifier).cancelConnecting();
      leaveRecordingRoute<TripSaveResult?>(context);
      return;
    }
    if (!current.isActive) return;
    setState(() => _stopping = true);
    try {
      await runRecordingStop(
        context,
        ref,
        onStopped: (result) async {
          if (!mounted) return;
          if (_pin.isPinned) await _pin.disable();
          if (!mounted) return;
          _pin.clearPinned();
          // Never reset retained recovery after a failed/unknown save,
          // or a new session after an older stop completes.
          final current = ref.read(tripRecordingProvider);
          final confirmed = !result.saveFailed &&
              (result.entryId != null || result.discardedNoMovement);
          if (confirmed && current.phase == TripRecordingPhase.finished) {
            ref.read(tripRecordingProvider.notifier).reset();
          }
          final entryId = result.entryId;
          leaveRecordingRoute(
            context,
            entryId == null
                ? null
                : TripSaveResult(entryId: entryId, summary: result.summary),
          );
        },
      );
    } finally {
      if (mounted) setState(() => _stopping = false);
    }
  }

  void _togglePause() {
    final state = ref.read(tripRecordingProvider);
    if (_stopping || ref.read(recordingStopBusyProvider) || !state.isActive) {
      return;
    }
    final notifier = ref.read(tripRecordingProvider.notifier);
    if (state.phase == TripRecordingPhase.paused ||
        state.phase == TripRecordingPhase.pausedDueToDrop) {
      notifier.resume();
    } else {
      notifier.pause();
    }
  }

  /// #1273 — handle the back-press. If the trip is still recording
  /// AND the user has never seen the resume hint, show a SnackBar
  /// with the resume copy, persist the dismissal, then pop. Once the
  /// flag is set (in Hive) future back-outs pop immediately.
  Future<void> _onBackPressed() async {
    final current = ref.read(tripRecordingProvider);
    if (current.isConnecting) {
      // No captured trip exists yet: backing out is Cancel, not a
      // hidden live session that can start later behind the user's back.
      ref.read(tripRecordingProvider.notifier).cancelConnecting();
      leaveRecordingRoute<TripSaveResult?>(context);
      return;
    }
    if (current.isActive) {
      await showRecordingResumeHint(context, ref);
    }
    if (mounted) leaveRecordingRoute<TripSaveResult?>(context);
  }

  /// #1423 phase 5 — fire the broken-MAP snackbar exactly once per
  /// session per vehicle when its belief crosses into the warning band
  /// (0.7-0.9). The crossing is detected via [ref.listen]: only fires
  /// when the previous belief was BELOW the warning threshold AND the
  /// new belief is at or above it. The hard-disable band (>=0.9) does
  /// NOT re-fire — the persistent banner takes over for that level.
  ///
  /// Uses [BrokenMapWarnedVehicles.markIfFirst] as the per-session
  /// guard so a vehicle that crosses, decays back below 0.7, and
  /// crosses again only warns once.
  void _maybeFireBrokenMapSnackbar(
    String vehicleId,
    BrokenMapBand previousBand,
    BrokenMapBand currentBand,
  ) {
    if (currentBand != BrokenMapBand.warning) return;
    if (previousBand == BrokenMapBand.warning ||
        previousBand == BrokenMapBand.hardDisable) {
      return;
    }
    final warned = ref.read(brokenMapWarnedVehiclesProvider.notifier);
    if (!warned.markIfFirst(vehicleId)) return;
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger == null) return;
    final l = AppLocalizations.of(context);
    // #2173 — plain info through SnackBarHelper (Key + duration kept).
    messenger.showSnackBar(
      SnackBarHelper.infoSnackBar(
        l.brokenMapSnackbarUnreliable,
        key: const Key('brokenMapWarningSnackBar'),
        duration: const Duration(seconds: 8),
      ),
    );
  }
}
