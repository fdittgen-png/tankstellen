// Copyright (c) 2026 Florian DITTGEN
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';

import 'surface_card.dart';

/// The **secondary** surface level of the visual grammar (#3948, Epic
/// #3947): a panel of supporting figures — the stat tiles under the tank
/// card, a month-over-month comparison, an alerts summary.
///
/// A panel is `surfaceContainerHighest` with NO outline and NO elevation,
/// so beside a [PrimaryCard] (outlined `surfaceContainerLow`) it reads as
/// ground rather than figure: the eye lands on the primary card first and
/// reads the panel second. See [PrimaryCard] for the full level table.
///
/// Geometry matches the primary card — margin `Spacing.surfaceMargin`,
/// padding `Spacing.cardPadding`, corner `AppRadius.lg` — so a stack of
/// the two levels keeps one rhythm down the page.
class PanelCard extends SurfaceCard {
  const PanelCard({
    super.key,
    required super.child,
    super.onTap,
    super.padding,
    super.margin,
  });

  @override
  Color fill(ColorScheme colors) => colors.surfaceContainerHighest;
}
