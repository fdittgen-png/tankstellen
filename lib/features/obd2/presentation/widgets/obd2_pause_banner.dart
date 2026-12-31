// Copyright (c) 2026 Florian DITTGEN
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/app_radius.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../trips/api.dart';
import '../../domain/vehicle_power_state.dart';
import '../../providers/vehicle_power_provider.dart';
import '../obd2_connection_reset_action.dart';
import 'obd2_auto_reset.dart';

/// Banner shown when the OBD2 Bluetooth link drops mid-recording
/// (#797 phase 2).
///
/// Phase 1 (#864) persists the partial trip and flips the recording
/// controller to [TripRecordingPhase.pausedDueToDrop]. This banner
/// surfaces that state to the user, with two escape hatches:
///
///   * **Resume recording** — re-enters the recording phase. Intended
///     for when the adapter reconnected on its own (phase 3 will add
///     the auto-reconnect scanner; until then the user initiates).
///   * **End recording** — stops the controller so the captured trip
///     is finalised and saved via the normal fill-up flow.
///
/// The widget renders zero-height unless the phase is
/// [TripRecordingPhase.pausedDueToDrop], so it's safe to drop into
/// any layout that always-on renders the trip chrome.
///
/// #1330 phase 3 — when the drop reason is
/// [TripDropReason.silentFailure] (adapter connected but every PID
/// parse returned null) the banner swaps copy to
/// `tripRecordingObd2NotResponding` so the user knows to try a
/// different adapter rather than wait for a Bluetooth reconnect that
/// never happens.
class Obd2PauseBanner extends ConsumerWidget {
  const Obd2PauseBanner({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Watching only the phase (via select) means unrelated state
    // changes — live readings, band transitions — don't rebuild the
    // banner. The wider TripRecordingBanner already rebuilds on those.
    final phase = ref.watch(tripRecordingProvider.select((s) => s.phase));
    if (phase != TripRecordingPhase.pausedDueToDrop) {
      return const SizedBox.shrink();
    }
    final dropReason = ref.watch(
      tripRecordingProvider.select((s) => s.dropReason),
    );

    final stopping = ref.watch(recordingStopBusyProvider);
    final recoveryExhausted = ref.watch(
      tripRecordingProvider.select((s) => s.recoveryExhausted),
    );
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final isSilentFailure = dropReason == TripDropReason.silentFailure;
    // #3860 — retry-with-reset only while the engine runs.
    final carAsleep =
        ref.watch(vehiclePowerProvider) == VehiclePowerState.asleep;
    // #4675 — this notice lives in the app's reserved status lane. The
    // localized actions wrap rather than competing for one horizontal
    // line, and End is first so recovery can never hide the escape hatch.
    return Semantics(
      liveRegion: true,
      child: Material(
        key: const Key('obd2PauseBanner'),
        color: theme.colorScheme.errorContainer,
        borderRadius: AppRadius.xl,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 8, 8, 4),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    isSilentFailure
                        ? Icons.report_gmailerrorred_outlined
                        : Icons.bluetooth_disabled,
                    size: 18,
                    color: theme.colorScheme.onErrorContainer,
                  ),
                  const SizedBox(width: 8),
                  Flexible(
                    child: Text(
                      isSilentFailure
                          ? (l.tripRecordingObd2NotResponding)
                          : (l.obd2PauseBannerTitle),
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: theme.colorScheme.onErrorContainer,
                      ),
                    ),
                  ),
                ],
              ),
              Wrap(
                alignment: WrapAlignment.start,
                spacing: 4,
                children: [
                  FilledButton.tonal(
                    key: const Key('obd2PauseBannerEnd'),
                    style: FilledButton.styleFrom(
                      minimumSize: const Size(48, 48),
                      tapTargetSize: MaterialTapTargetSize.padded,
                    ),
                    onPressed: stopping ? null : () => runRecordingStop(context, ref),
                    child: Text(l.obd2PauseBannerEnd),
                  ),
                  // #3781 (Epic #3775) — the reset, reachable exactly
                  // where the failure surfaces. Recording state is
                  // untouched; the link recycles through the supervisor.
                  // #3860 — only while the engine runs; with the car
                  // asleep its place says what is actually needed.
                  if (carAsleep)
                    Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      child: Text(
                        l.obd2StartEngineToReconnect,
                        key: const Key('obd2PauseBannerStartEngine'),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: theme.colorScheme.onErrorContainer,
                        ),
                      ),
                    )
                  else
                    TextButton(
                      key: const Key('obd2PauseBannerReset'),
                      style: TextButton.styleFrom(
                        minimumSize: const Size(48, 48),
                        tapTargetSize: MaterialTapTargetSize.padded,
                        foregroundColor: theme.colorScheme.onErrorContainer,
                      ),
                      onPressed: stopping ? null :
                          () => runObd2ConnectionReset(context, ref),
                      child: Text(l.obd2ResetConnection),
                    ),
                  TextButton(
                    key: const Key('obd2PauseBannerResume'),
                    style: TextButton.styleFrom(
                      minimumSize: const Size(48, 48),
                      tapTargetSize: MaterialTapTargetSize.padded,
                      foregroundColor: theme.colorScheme.onErrorContainer,
                    ),
                    onPressed: stopping ? null : () =>
                        ref.read(tripRecordingProvider.notifier).resume(),
                    child: Text(l.obd2PauseBannerResume),
                  ),
                ],
              ),
              // #3963 — the reset runs itself 5 s after the drop surfaces;
              // The explicit End action and route toolbar remain reachable
              // while the connection recovers.
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: Obd2AutoReset(
                  armed: !carAsleep && !recoveryExhausted && !stopping,
                  foreground: theme.colorScheme.onErrorContainer,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
