// Copyright (c) 2026 Florian DITTGEN
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../../../core/logging/app_log.dart';
import '../../../../../core/logging/error_logger.dart';
import '../../../../../core/navigation/app_routes.dart';
import '../../../../../core/storage/storage_keys.dart';
import '../../../../../core/storage/storage_providers.dart';
import '../../../../../core/widgets/snackbar_helper.dart';
import '../../../../../l10n/app_localizations.dart';

/// Back hides an active recording. Stop/cancel must already have been
/// requested explicitly by the caller before using this route helper.
void leaveRecordingRoute<T>(BuildContext context, [T? result]) {
  if (Navigator.canPop(context)) {
    Navigator.pop(context, result);
  } else {
    GoRouter.maybeOf(context)?.go(RoutePaths.search);
  }
}

/// #1273 — display the one-time hint only for a live recording. A
/// preference-storage failure cannot hold the driver on this route.
Future<void> showRecordingResumeHint(BuildContext context, WidgetRef ref) async {
  try {
    final settings = ref.read(settingsStorageProvider);
    if (settings.getSetting(StorageKeys.tripRecordingResumeHintShown) == true) {
      return;
    }
    final l = AppLocalizations.of(context);
    final messenger = ScaffoldMessenger.maybeOf(context);
    if (messenger != null) {
      messenger.hideCurrentSnackBar();
      messenger.showSnackBar(
        SnackBarHelper.infoSnackBar(
          l.tripRecordingResumeHintMessage,
          key: const Key('tripRecordingResumeHintSnackBar'),
          duration: const Duration(seconds: 5),
        ),
      );
    }
    await settings.putSetting(StorageKeys.tripRecordingResumeHintShown, true);
  } catch (e, st) {
    log.warn('TripRecordingScreen resume hint failed',
        error: e, stack: st, layer: ErrorLayer.ui);
  }
}
