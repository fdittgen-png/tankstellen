// Copyright (c) 2026 Florian DITTGEN
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/error/guarded.dart';
import '../../../core/widgets/snackbar_helper.dart';
import '../../../l10n/app_localizations.dart';
import '../providers/obd2_reconnect_provider.dart';
import '../data/session/obd2_link_supervisor.dart';

/// #3676/#3678 — the ONE user-facing "reset the OBD2 connection" run,
/// shared by the vehicle screen's adapter card and the recording
/// screen's overflow kebab: ATZ chip reset on the dongle (best effort),
/// full link recycle, fresh dial — then an honest outcome snackbar
/// ("re-established" vs "reconnecting in the background").
///
/// Shell-safe (#2163): an unwired provider graph (isolated widget
/// tests) degrades to "no link", never a crash. The messenger and the
/// localized strings are captured BEFORE the await (SnackBarHelper
/// contract) so the feedback survives the caller's context dying
/// mid-reset (e.g. the user navigates off the recording screen while
/// the redial runs).
Future<void> runObd2ConnectionReset(BuildContext context, WidgetRef ref,
    {bool automatic = false}) async {
  final l = AppLocalizations.of(context);
  final messenger = ScaffoldMessenger.maybeOf(context);
  final container = ProviderScope.containerOf(context, listen: false);
  // #3860 (Epic #3855) — retry-with-reset only while the engine runs.
  // With the car asleep a reset is a dial ladder against a sleeping
  // dongle: say what is actually needed instead of spinning.
  final asleep = guard(
    () => ref.read(obd2ReconnectProvider.notifier).carAsleep,
    where: 'runObd2ConnectionReset power read failed',
    fallback: false,
  );
  if (asleep) {
    if (!automatic) {
      messenger?.showSnackBar(
          SnackBarHelper.infoSnackBar(l.obd2ResetConnectionEngineOff));
    }
    return;
  }
  // The supervisor continues the single-flight recycle if the visible
  // wait expires; never strand the reset button or claim ATZ succeeded.
  var chipConfirmed = false;
  final linked = await guardAsync(
    () => ref.read(obd2ReconnectProvider.notifier).resetConnection(
        automatic: automatic, onChipResetConfirmed: () => chipConfirmed = true)
        .timeout(const Duration(seconds: 30), onTimeout: () => false),
    where: 'runObd2ConnectionReset failed',
    fallback: false,
  );
  if (!automatic) {
    final status = guard(
      () => container.read(obd2ReconnectProvider),
      where: 'runObd2ConnectionReset state read failed',
      fallback: Obd2LinkState.idle,
    );
    final message = linked
        ? l.obd2ResetConnectionDone
        : switch (status) {
            Obd2LinkState.connecting || Obd2LinkState.reconnecting =>
              chipConfirmed ? l.obd2ResetConnectionNoLink : l.obd2ReconnectInProgress,
            Obd2LinkState.engineOff => l.obd2StartEngineToReconnect,
            _ => l.obd2ErrorDisconnected,
          };
    messenger?.showSnackBar(SnackBarHelper.infoSnackBar(message));
  }
}
