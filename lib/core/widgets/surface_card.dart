// Copyright (c) 2026 Florian DITTGEN
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';

import '../theme/app_radius.dart';
import '../theme/spacing.dart';

abstract class SurfaceCard extends StatelessWidget {
  const SurfaceCard({
    super.key,
    required this.child,
    this.onTap,
    this.padding = Spacing.cardPadding,
    this.margin = Spacing.surfaceMargin,
  });

  /// The card body.
  final Widget child;

  /// Tap handler — when non-null the body sits inside an [InkWell].
  final VoidCallback? onTap;

  /// Inner padding, default [Spacing.cardPadding].
  final EdgeInsetsGeometry padding;

  /// Outer margin, default [Spacing.surfaceMargin].
  final EdgeInsetsGeometry margin;

  @protected
  Color fill(ColorScheme colors);

  @protected
  BorderSide edge(ColorScheme colors) => BorderSide.none;

  // Template Method: both card roles share hit testing, layout and clipping.
  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    final body = Padding(padding: padding, child: child);
    return Card(
      margin: margin,
      elevation: 0,
      clipBehavior: Clip.antiAlias,
      color: fill(scheme),
      surfaceTintColor: Colors.transparent,
      shape: RoundedRectangleBorder(
        borderRadius: AppRadius.lg,
        side: edge(scheme),
      ),
      child: onTap == null
          ? body
          : InkWell(onTap: onTap, borderRadius: AppRadius.lg, child: body),
    );
  }
}
