// Copyright (c) 2026 Florian DITTGEN
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';

import '../../../../../core/theme/app_text.dart';
import '../../../../../l10n/app_localizations.dart';
import 'auto_pin_toggle.dart';

/// #1273 / #2274 — explains the pin and exposes the persisted auto-pin
/// choice. The parent owns the setting write and wake-lock side effect.
class RecordingPinHelpSheet extends StatelessWidget {
  const RecordingPinHelpSheet({super.key, required this.onAutoPinChanged});

  final ValueChanged<bool> onAutoPinChanged;

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    return SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.push_pin, size: 24),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    l.tripRecordingPinHelpTitle,
                    style: AppText.title(context),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Text(l.tripRecordingPinHelpBody),
            const SizedBox(height: 8),
            AutoPinToggle(onChanged: onAutoPinChanged),
            const SizedBox(height: 16),
            Align(
              alignment: AlignmentDirectional.centerEnd,
              child: TextButton(
                onPressed: () => Navigator.of(context).pop(),
                child: Text(l.tooltipBack),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
