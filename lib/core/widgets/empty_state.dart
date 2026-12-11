// Copyright (c) 2026 Florian DITTGEN
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';

/// Reusable empty state widget with icon, title, optional subtitle, and action.
///
/// Replaces 5 ad-hoc empty state implementations across MapScreen,
/// InlineMap, FavoritesScreen, and AlertsScreen.
class EmptyState extends StatelessWidget {
  final IconData icon;
  final String title;
  final String? subtitle;
  final String? actionLabel;
  final VoidCallback? onAction;
  final double iconSize;

  /// Glyph on the primary action. Defaults to a search glass because the
  /// first empty states (map, favourites) all led to a search; a surface
  /// whose action is something else (add an alert, log a fill-up) passes
  /// its own so the button says what it does (#3951).
  final IconData actionIcon;

  /// Optional key on the primary action button, so a screen test can tap
  /// the action without depending on its label.
  final Key? actionKey;

  /// Bias the whole group upward on spacious screens. Keep the action
  /// adjacent to its explanation and scroll together on short displays.
  final bool topBiased;

  const EmptyState({
    super.key,
    required this.icon,
    required this.title,
    this.subtitle,
    this.actionLabel,
    this.onAction,
    this.iconSize = 64,
    this.topBiased = false,
    this.actionIcon = Icons.search,
    this.actionKey,
  });

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colorScheme = theme.colorScheme;

    final body = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        DecoratedBox(
          decoration: ShapeDecoration(
            color: colorScheme.primaryContainer,
            shape: const CircleBorder(),
          ),
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Icon(icon, size: iconSize, color: colorScheme.onPrimaryContainer),
          ),
        ),
        const SizedBox(height: 16),
        Text(
          title,
          style: theme.textTheme.titleLarge?.copyWith(
            color: colorScheme.onSurface,
          ),
          textAlign: TextAlign.center,
        ),
        if (subtitle != null) ...[
          const SizedBox(height: 8),
          Text(
            subtitle!,
            style: theme.textTheme.bodyMedium?.copyWith(
              color: colorScheme.onSurfaceVariant,
            ),
            textAlign: TextAlign.center,
          ),
        ],
      ],
    );

    final hasAction = actionLabel != null && onAction != null;
    final cta = hasAction
        ? FilledButton.icon(
            key: actionKey,
            onPressed: onAction,
            icon: Icon(actionIcon),
            label: Text(actionLabel!),
          )
        : null;

    // A scrollable fallback keeps the action reachable on split screens
    // and at large text sizes, including when a parent is already a list.
    return LayoutBuilder(builder: (context, constraints) {
      final height = constraints.hasBoundedHeight ? constraints.maxHeight : 0.0;
      return SingleChildScrollView(
        primary: false,
        child: ConstrainedBox(
          constraints: BoxConstraints(minHeight: height),
          child: Align(
            alignment: topBiased ? const Alignment(0, -0.4) : Alignment.center,
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 480),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    body,
                    if (cta != null) ...[
                      SizedBox(height: topBiased ? 32 : 20),
                      cta,
                    ],
                  ],
                ),
              ),
            ),
          ),
        ),
      );
    });
  }
}
