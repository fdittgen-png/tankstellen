// Copyright (c) 2026 Florian DITTGEN
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../../core/logging/app_log.dart';
import '../../../../../core/logging/error_logger.dart';
import '../../../../../core/widgets/snackbar_helper.dart';
import '../../../../../l10n/app_localizations.dart';
import '../../../data/trip_history_repository.dart';
import '../../../providers/pending_trip_save_retry_provider.dart';
import '../../../providers/trip_recording_provider.dart';
import '../trip_stop_snack_bar.dart';

/// One UI stop flight for the route toolbar, connection notice and parked
/// prompt. The provider owns the lock, so the guard survives a notice
/// disappearing while the stop is saving, or a second tap elsewhere.
final recordingStopBusyProvider =
    NotifierProvider<RecordingStopAction, bool>(RecordingStopAction.new);

Future<void> runRecordingStop(
  BuildContext context,
  WidgetRef ref, {
  Future<void> Function(StoppedTripResult result)? onStopped,
}) =>
    ref.read(recordingStopBusyProvider.notifier).run(
      context,
      onStopped: onStopped,
    );

class RecordingStopAction extends Notifier<bool> {
  @override
  bool build() => false;

  Future<void> run(
    BuildContext context, {
    Future<void> Function(StoppedTripResult result)? onStopped,
  }) async {
    if (state || !ref.read(tripRecordingProvider).isActive) return;
    state = true;
    final l = AppLocalizations.of(context);
    final scheme = Theme.of(context).colorScheme;
    final messenger = ScaffoldMessenger.maybeOf(context);
    messenger?.hideCurrentSnackBar();
    final notifier = ref.read(tripRecordingProvider.notifier);

    // Capture the report dependencies BEFORE stop: a globally mounted
    // notice can disappear as soon as the provider enters saving.
    TripHistoryRepository? repo;
    VoidCallback? refresh;
    Future<int> Function()? retry;
    try {
      retry = ref.read(pendingTripSaveRetryProvider);
      repo = ref.read(tripHistoryRepositoryProvider);
      refresh = ref.read(tripHistoryListProvider.notifier).refresh;
    } catch (e, st) {
      // A report dependency must never prevent stopping.
      log.warn('Recording stop report setup failed',
          error: e, stack: st, layer: ErrorLayer.ui);
    }

    try {
      final result = await notifier.stop();
      try {
        await onStopped?.call(result);
      } catch (e, st) {
        log.warn('Recording stop navigation failed',
            error: e, stack: st, layer: ErrorLayer.ui);
      }
      if (messenger == null || !messenger.mounted) return;
      messenger.hideCurrentSnackBar();
      // No entry and no explicit outcome is NOT a successful save.
      if (result.entryId == null &&
          !result.discardedNoMovement &&
          !result.saveFailed) {
        messenger.showSnackBar(
          SnackBarHelper.errorSnackBar(scheme, l.errorUnknown),
        );
      } else if (result.saveFailed && retry == null) {
        messenger.showSnackBar(
          SnackBarHelper.infoSnackBar(l.tripSaveFailedKept),
        );
      } else {
        messenger.showSnackBar(tripStopSnackBar(
          l,
          result: result,
          repo: repo,
          onRetry: retry ?? () async => 0,
          onRetried: refresh ?? () {},
        ));
      }
    } catch (e, st) {
      log.warn('Recording stop failed',
          error: e, stack: st, layer: ErrorLayer.ui);
      if (messenger != null && messenger.mounted) {
        messenger.hideCurrentSnackBar();
        messenger.showSnackBar(
          SnackBarHelper.errorSnackBar(scheme, l.errorUnknown),
        );
      }
    } finally {
      if (ref.mounted) state = false;
    }
  }
}
