// Copyright (c) 2026 Florian DITTGEN
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_radius.dart';
import '../../../../l10n/app_localizations.dart';
// #3781 — the one guarded reset run (barrel import: boundary-exempt).
import '../../../obd2/api.dart' show Obd2AutoReset, runObd2ConnectionReset;
// `trip_recording_provider.dart` re-exports `TripRecordingPhase`.
import '../../providers/trip_recording_provider.dart';
import 'recording/recording_stop_action.dart';

/// Lightweight banner shown when the OBD2 link drops mid-trip but GPS is
/// still alive (#2565 — the GPS-DEGRADE half of the connection-resilience
/// work).
///
/// Unlike [Obd2PauseBanner], recording NEVER pauses in this state: the
/// trip keeps capturing GPS-only samples (live speed from the GPS latch,
/// a physics-derived L/100 km estimate) while the reconnect scanner tries
/// to re-attach the dongle. So this banner carries NO Resume / End
/// actions — recording continues automatically and the metric cards show
/// genuinely live GPS values. It surfaces only to tell the user WHY the
/// OBD2-derived readings briefly switched to GPS, and clears itself once
/// the dongle re-attaches.
///
/// Renders zero-height unless the phase is
/// [TripRecordingPhase.degradedGpsOnly], so it is safe to drop into any
/// layout that always-on renders the trip chrome. The pause banner and
/// this banner are mutually exclusive: the pause banner renders only for
/// [TripRecordingPhase.pausedDueToDrop] (BOTH sources gone), this one
/// only for [TripRecordingPhase.degradedGpsOnly] (OBD2 gone, GPS alive).
///
/// #3010 — flicker fix. The OBD2 reconnect scanner flips the recording
/// phase `recording <-> degradedGpsOnly` on *every* transient Bluetooth
/// blip. Reflecting that raw signal directly made the banner pop in/out
/// and jump the metrics/content below on each strobe. This widget now
/// debounces + animates the DISPLAYED state purely in the view layer
/// (the underlying reconnect logic is untouched):
///
///   * **Debounce** — the banner appears only after the link has stayed
///     degraded for [_appearDelay]; a degrade that clears before then is
///     ignored, so transient drops never flash.
///   * **Grace / hysteresis** — once shown, it lingers for [_hideGrace]
///     after the phase recovers, so a quick re-drop inside the grace
///     window keeps it up rather than strobing it off-then-on.
///   * **Fade** — the in/out transition softens the state change. The
///     hidden state is a true zero-size box, so it costs no layout when
///     idle. A real pause immediately supersedes visual recovery grace.
class GpsDegradedBanner extends ConsumerStatefulWidget {
  const GpsDegradedBanner({super.key, this.allowReset = true});

  /// False when this notice is offstage behind a parked/paused notice.
  final bool allowReset;

  /// How long the link must stay degraded before the banner appears.
  /// A transient drop+reconnect inside this window never surfaces it.
  static const Duration _appearDelay = Duration(milliseconds: 2500);

  /// How long the banner lingers after the phase recovers, so a quick
  /// re-drop keeps it up instead of strobing it off then back on.
  static const Duration _hideGrace = Duration(milliseconds: 1500);

  /// Ease duration of the fade in & out.
  static const Duration _animDuration = Duration(milliseconds: 220);

  @override
  ConsumerState<GpsDegradedBanner> createState() => _GpsDegradedBannerState();
}

class _GpsDegradedBannerState extends ConsumerState<GpsDegradedBanner> {
  /// Whether the banner is currently displayed (post-debounce, pre-grace).
  bool _visible = false;

  /// #3781 — reset action in flight (double-tap guard + busy spinner).
  bool _resetBusy = false;

  /// Pending appear (degrade still settling) / hide (grace) timer. Only
  /// one is ever live at a time — entering degraded cancels a pending
  /// hide and vice-versa, which is what gives the hysteresis.
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    // `ref.listen` (in build) fires only on a CHANGE, so seed the state
    // machine with the phase already present when this banner mounts —
    // e.g. the recording screen opening while the link is already
    // degraded. The same appear-debounce then applies, so even an
    // already-degraded mount eases in rather than popping.
    final phase = ref.read(tripRecordingProvider.select((s) => s.phase));
    if (phase == TripRecordingPhase.degradedGpsOnly) _onPhaseChanged(phase);
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  /// React to a raw phase change from the provider. Runs the debounce /
  /// grace state machine; only calls [setState] when the displayed
  /// visibility actually flips.
  void _onPhaseChanged(TripRecordingPhase phase) {
    // Grace applies only to recovery of a live recording. A real pause,
    // stop or save supersedes the informational GPS notice immediately;
    // never keep its reset action alive under a different state.
    if (phase != TripRecordingPhase.degradedGpsOnly &&
        phase != TripRecordingPhase.recording) {
      _timer?.cancel();
      _timer = null;
      if (_visible && mounted) setState(() => _visible = false);
      return;
    }
    if (phase == TripRecordingPhase.degradedGpsOnly) {
      // Entering / staying degraded: cancel any pending hide and, if not
      // already shown, arm the appear-debounce. A blip that clears before
      // the timer fires leaves the banner hidden (no flash).
      _timer?.cancel();
      _timer = null;
      if (_visible) return; // already up — a re-drop just keeps it up.
      _timer = Timer(GpsDegradedBanner._appearDelay, () {
        _timer = null;
        if (mounted) setState(() => _visible = true);
      });
    } else {
      // Recovered: if the appear-debounce was still pending, just drop it
      // (the degrade never lasted long enough to show). If already shown,
      // linger for the grace window before hiding so a quick re-drop keeps
      // it up rather than strobing.
      if (!_visible) {
        _timer?.cancel();
        _timer = null;
        return;
      }
      if (_timer != null) return; // hide already scheduled.
      _timer = Timer(GpsDegradedBanner._hideGrace, () {
        _timer = null;
        if (mounted) setState(() => _visible = false);
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    // Drive the debounce/grace state machine off the raw degraded signal.
    // `ref.listen` fires only on an ACTUAL change (not every rebuild), so
    // there's no post-frame churn and the timer logic runs exactly once
    // per real transition. Selecting just the boolean means unrelated
    // state changes — live readings, band transitions — don't fire it.
    ref.listen(
      tripRecordingProvider.select((s) => s.phase),
      (_, phase) => _onPhaseChanged(phase),
    );
    final stopping = ref.watch(recordingStopBusyProvider);
    final degradedNow = ref.watch(
      tripRecordingProvider.select(
        (s) => s.phase == TripRecordingPhase.degradedGpsOnly,
      ),
    );

    // #2767 — once the reconnect scanner exhausts its active-scan attempts
    // it drops to a passive autoConnect wait (it still periodically re-arms
    // an active scan). The trip keeps recording on GPS regardless, so this
    // is a calmer "we're still waiting" state, not a failure — surface a
    // distinct, less-urgent copy so the user isn't left reading
    // "reconnecting" forever. Only meaningful while the banner is shown.
    final passiveWaiting = ref.watch(
      tripRecordingProvider.select((s) => s.reconnectPassiveWaiting),
    );
    // #3859 (Epic #3855) — the engine is off, nothing is broken: the
    // calm "waiting for the engine" copy, and NO reset (a reset is a
    // dial ladder against a sleeping dongle — the user's rule is retry
    // only while the engine runs).
    final awaitingEngine = ref.watch(
      tripRecordingProvider.select((s) => s.awaitingEngine),
    );
    // #4386 (Epic #4195) — automatic recovery is exhausted: four
    // adoptions in a row proved the adapter and none proved the car.
    // Saying "reconnecting" for the rest of the drive would be a lie;
    // the pill says what is true and keeps the ONE action left (Reset,
    // #3676/#3678). GPS recording is untouched either way.
    final recoveryExhausted = ref.watch(
      tripRecordingProvider.select((s) => s.recoveryExhausted),
    );

    // The global notice lane now reserves real layout space. Preserve
    // debounce/grace and fade, without covering route controls.
    return AnimatedOpacity(
      duration: GpsDegradedBanner._animDuration,
      opacity: _visible ? 1.0 : 0.0,
      child: _visible
          ? _pill(context,
              degradedNow: degradedNow && widget.allowReset && !stopping,
              passiveWaiting: passiveWaiting,
              awaitingEngine: awaitingEngine,
              recoveryExhausted: recoveryExhausted)
          : const SizedBox.shrink(),
    );
  }

  Widget _pill(
    BuildContext context, {
    required bool degradedNow,
    required bool passiveWaiting,
    required bool awaitingEngine,
    required bool recoveryExhausted,
  }) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    // Informational surface, not an error: GPS capture continues. Keep
    // the text separate from the action so translations and large text
    // cannot push the reset button or message outside the available width.
    return Semantics(
      liveRegion: true,
      child: Material(
        key: const Key('gpsDegradedBanner'),
        color: theme.colorScheme.secondaryContainer,
        borderRadius: AppRadius.xl,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  Icon(
                    awaitingEngine
                        ? Icons.key_off_outlined
                        : recoveryExhausted
                            ? Icons.link_off
                            : passiveWaiting
                                ? Icons.bluetooth_searching
                                : Icons.gps_fixed,
                    size: 18,
                    color: theme.colorScheme.onSecondaryContainer,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      awaitingEngine
                          ? l.obd2WaitingForEngineBanner
                          : recoveryExhausted
                              ? l.obd2AdapterNotRespondingBanner
                              : passiveWaiting
                                  ? l.obd2GpsDegradedPassiveWaitingBanner
                                  : l.obd2GpsDegradedBannerTitle,
                      key: const Key('gpsDegradedBannerText'),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onSecondaryContainer,
                      ),
                    ),
                  ),
                ],
              ),
              if (!awaitingEngine)
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: TextButton(
                    key: const Key('gpsDegradedBannerReset'),
                    style: TextButton.styleFrom(
                      minimumSize: const Size(48, 48),
                      tapTargetSize: MaterialTapTargetSize.padded,
                      foregroundColor: theme.colorScheme.onSecondaryContainer,
                    ),
                    // Never reset a recovered connection during visual grace.
                    onPressed: _resetBusy || !degradedNow ? null : _runReset,
                    child: _resetBusy
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : Text(l.obd2ResetConnection),
                  ),
                ),
              // Manual reset is the action left after recovery is
              // exhausted. Do not start a parallel or stale reset timer.
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: Obd2AutoReset(
                  armed: degradedNow &&
                      !awaitingEngine &&
                      !recoveryExhausted &&
                      !_resetBusy,
                  foreground: theme.colorScheme.onSecondaryContainer,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _runReset() async {
    setState(() => _resetBusy = true);
    try {
      await runObd2ConnectionReset(context, ref);
    } finally {
      if (mounted) setState(() => _resetBusy = false);
    }
  }
}
