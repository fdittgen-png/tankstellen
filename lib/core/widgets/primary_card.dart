// Copyright (c) 2026 Florian DITTGEN
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';

import 'surface_card.dart';

/// The **primary** surface level of the visual grammar (#3948, Epic #3947):
/// the ONE thing a screen is about — the tank level, the tank report, a
/// station in the results.
///
/// Before the grammar every card was a filled `Card` on a filled page of
/// almost the same tone, separated by a 2 dp shadow, so nothing on any
/// screen read as primary. The grammar gives the page three levels:
///
/// | Level | Widget | Fill | Edge | Elevation |
/// | --- | --- | --- | --- | --- |
/// | page | `Scaffold` | `surface` | — | — |
/// | primary | [PrimaryCard] | `surfaceContainerLow` | 1 dp `outlineVariant` | none |
/// | secondary | [PanelCard] | `surfaceContainerHighest` | none | none |
///
/// Elevation is reserved for things that float (FAB, sheets, snackbars),
/// so neither card casts a shadow — the outline is what makes the primary
/// card the figure and the panel the ground.
///
/// Geometry: outer margin `Spacing.surfaceMargin` (12 / 8), inner padding
/// `Spacing.cardPadding` (16), corner `AppRadius.lg`. Pass
/// `padding: EdgeInsets.zero` for a full-bleed body (a list, a table) and
/// let the body own its own padding.
///
/// [onTap] wraps the body in an [InkWell] sharing the card's radius, so a
/// tappable primary card ripples inside its own corners.
class PrimaryCard extends SurfaceCard {
  const PrimaryCard({
    super.key,
    required super.child,
    super.onTap,
    super.padding,
    super.margin,
  });

  @override
  Color fill(ColorScheme colors) => colors.surfaceContainerLow;

  @override
  BorderSide edge(ColorScheme colors) => BorderSide(color: colors.outlineVariant);
}
