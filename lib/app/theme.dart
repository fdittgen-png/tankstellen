// Copyright (c) 2026 Florian DITTGEN
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flex_color_scheme/flex_color_scheme.dart';
import 'package:flutter/material.dart';

import '../core/theme/app_radius.dart';
import '../core/theme/spark_palette.dart';
import '../core/theme/spacing.dart';
import '../core/theme/shell_metrics.dart';

/// Petrol anchors actions, lime marks the current selection.
const FlexSchemeColor _forestGreen = FlexSchemeColor(
  primary: SparkPalette.petrol,
  primaryContainer: SparkPalette.lime,
  secondary: Color(0xFF306863),
  secondaryContainer: Color(0xFFDDF2EB),
  tertiary: Color(0xFF845310),
  tertiaryContainer: Color(0xFFFFDEB1),
  appBarColor: Color(0xFFDDF2EB),
  error: Color(0xFFB3261E),
);

class AppTheme {
  AppTheme._();

  /// Shared post-processing overlaid on all three Flex-generated themes.
  ///
  /// **Floating SnackBars** (#2488): FlexColorScheme's `snackBarRadius` /
  /// `snackBarElevation` flow through `subThemesData`, but it never sets
  /// [SnackBarThemeData.behavior] — so SnackBars default to the docked
  /// (fixed) style, which clips against the bottom navigation bar on
  /// full-screen routes. [SnackBarBehavior.floating] is overlaid on the
  /// generated `snackBarTheme` (preserving Flex's colour/shape).
  ///
  /// **Two chip roles** (#3548, regrammared #3948 / Epic #3947): the
  /// search surfaces are chip-dense (mode toggle, fuel types, amenities,
  /// brands, sort row), and until #3948 the selected filter and the
  /// read-only criteria summary used the same pill, so a *selected filter*
  /// and a *summary of the search* looked identical. The theme now styles
  /// the **choice** role: outlined (`outlineVariant` hairline on a quiet
  /// `surface` fill) and, when selected, filled `primaryContainer` behind a
  /// `primary` stroke — the colour is the selected state, not the tick
  /// glyph alone. Padding is [Spacing.chipPadding] (8 / 4) so a 320 dp row
  /// holds one more chip. The **summary** role (tonal, borderless,
  /// `labelSmall`) is `SummaryChip` and never goes through `chipTheme`.
  /// Radius stays the canonical AppRadius.xl pill from `chipRadius` (#2494).
  ///
  /// **Card rhythm** (#3948): a bare `Card` inherits the grammar's outer
  /// margin [Spacing.surfaceMargin] (12 / 8) instead of Material's 4 dp
  /// all round, so a screen that has not yet migrated to `PrimaryCard` /
  /// `PanelCard` still keeps the page gutter and the card-to-card beat.
  /// Elevation stays per-theme (#2488) because `SectionCard` reads it.
  static ThemeData _polish(ThemeData theme) {
    final dark = theme.brightness == Brightness.dark;
    final cs = dark
        ? theme.colorScheme.copyWith(
            primary: const Color(0xFF86F1C0),
            onPrimary: const Color(0xFF00352F),
            primaryContainer: const Color(0xFF245949),
            onPrimaryContainer: const Color(0xFFE0FFB1),
            surface: const Color(0xFF071F24),
            surfaceContainerLowest: const Color(0xFF031419),
            surfaceContainerLow: const Color(0xFF0B2B30),
            surfaceContainer: const Color(0xFF103338),
            surfaceContainerHigh: const Color(0xFF153D41),
            surfaceContainerHighest: const Color(0xFF1B4548),
            onSurface: const Color(0xFFF2FFFB),
            onSurfaceVariant: const Color(0xFFBBD5D2),
            outlineVariant: const Color(0xFF416465),
          )
        : theme.colorScheme;
    final action = dark ? SparkPalette.lime : cs.primary;
    final ink = dark ? SparkPalette.ink : cs.onPrimary;
    final shape = RoundedRectangleBorder(borderRadius: AppRadius.lg);
    final type = theme.textTheme;
    final heading = type.titleLarge?.copyWith(
      fontWeight: FontWeight.w700,
      letterSpacing: -0.65,
    );
    return theme.copyWith(
      colorScheme: cs,
      scaffoldBackgroundColor:
          dark ? cs.surfaceContainerLowest : theme.scaffoldBackgroundColor,
      floatingActionButtonTheme: theme.floatingActionButtonTheme.copyWith(
        backgroundColor: action,
        foregroundColor: ink,
        elevation: 2,
        shape: shape,
        extendedTextStyle: type.labelLarge?.copyWith(fontWeight: FontWeight.w700),
      ),
      textTheme: type.copyWith(
        displaySmall: type.displaySmall?.copyWith(letterSpacing: -1.1),
        labelSmall: type.labelSmall?.copyWith(letterSpacing: 0.15),
        titleLarge: heading,
        titleMedium: type.titleMedium?.copyWith(fontWeight: FontWeight.w600),
        headlineSmall: type.headlineSmall?.copyWith(
          letterSpacing: -0.6,
          fontWeight: FontWeight.w700,
        ),
      ),
      dividerTheme: theme.dividerTheme.copyWith(
        color: cs.outlineVariant.withValues(alpha: 0.6),
        thickness: 1,
      ),
      bottomSheetTheme: theme.bottomSheetTheme.copyWith(
        shape: RoundedRectangleBorder(
          borderRadius: AppRadius.xxl.copyWith(
            bottomLeft: Radius.zero, bottomRight: Radius.zero,
          ),
        ),
        backgroundColor: cs.surface,
        surfaceTintColor: Colors.transparent,
      ),
      listTileTheme: theme.listTileTheme.copyWith(
        shape: RoundedRectangleBorder(borderRadius: AppRadius.lg),
        selectedTileColor: cs.primaryContainer,
        selectedColor: cs.onPrimaryContainer,
        iconColor: cs.onSurfaceVariant,
      ),
      filledButtonTheme: FilledButtonThemeData(
        style: (theme.filledButtonTheme.style ?? const ButtonStyle()).copyWith(
          backgroundColor: WidgetStateProperty.resolveWith((states) =>
              states.contains(WidgetState.disabled)
                  ? cs.onSurface.withValues(alpha: 0.12)
                  : action),
          foregroundColor: WidgetStateProperty.resolveWith((states) =>
              states.contains(WidgetState.disabled)
                  ? cs.onSurface.withValues(alpha: 0.38)
                  : ink),
          minimumSize: const WidgetStatePropertyAll(Size(64, kMinInteractiveDimension)),
          shape: WidgetStatePropertyAll(shape),
        ),
      ),
      inputDecorationTheme: theme.inputDecorationTheme.copyWith(
        filled: true,
        fillColor: cs.surfaceContainerLow,
        enabledBorder: OutlineInputBorder(
          borderRadius: AppRadius.xl,
          borderSide: BorderSide(color: cs.outlineVariant),
        ),
        focusedBorder: OutlineInputBorder(
          borderRadius: AppRadius.xl,
          borderSide: BorderSide(color: cs.primary, width: 2),
        ),
      ),
      // #4082 — one toolbar height for the whole app; SliverAppBars set it
      // explicitly since they do not read the theme's.
      appBarTheme: theme.appBarTheme.copyWith(
        toolbarHeight: kAppToolbarHeight,
        backgroundColor: dark ? cs.surfaceContainerLowest : theme.appBarTheme.backgroundColor,
        foregroundColor: dark ? cs.onSurface : theme.appBarTheme.foregroundColor,
        surfaceTintColor: Colors.transparent,
        titleTextStyle: heading?.copyWith(color: theme.appBarTheme.foregroundColor ?? cs.onSurface),
        elevation: 0,
        scrolledUnderElevation: 1,
      ),
      snackBarTheme: theme.snackBarTheme.copyWith(
        behavior: SnackBarBehavior.floating,
      ),
      cardTheme: theme.cardTheme.copyWith(
        margin: Spacing.surfaceMargin,
        color: cs.surfaceContainerLow,
        shape: RoundedRectangleBorder(borderRadius: AppRadius.xl),
        surfaceTintColor: Colors.transparent,
      ),
      chipTheme: theme.chipTheme.copyWith(
        backgroundColor: cs.surface,
        selectedColor: cs.primaryContainer,
        checkmarkColor: cs.onPrimaryContainer,
        padding: Spacing.chipPadding,
        side: WidgetStateBorderSide.resolveWith(
          (states) => states.contains(WidgetState.selected)
              ? BorderSide(color: cs.primary)
              : BorderSide(color: cs.outlineVariant),
        ),
        labelStyle: (theme.chipTheme.labelStyle ?? theme.textTheme.labelLarge)
            ?.copyWith(fontWeight: FontWeight.w600),
        elevation: 0,
        pressElevation: 0,
      ),
    );
  }

  /// Default light theme (#1757, retuned #1887, de-greyed #2375) — clean
  /// forest-green accent on a near-white surface.
  ///
  /// #2375 — #1887 had raised `blendLevel` 14 → 26 to make every surface a
  /// "soft sage-green-tinted off-white". In practice, blending the *dark,
  /// semi-desaturated* brand green `#2E7D32` into white at level 26 reads as
  /// muddy **grey-green** — on the scaffold and on every `surfaceContainer`
  /// card — not soft green. Repeated user feedback called the background
  /// "grey". So the surface blend is cut back hard (`blendLevel` 26 → 8,
  /// `blendOnLevel` 18 → 10): surfaces are now a clean, light off-white with
  /// only a faint green hint, while the forest-green *accent* (buttons,
  /// chrome, icons) is unchanged and now reads crisply against the clean
  /// background instead of being muddied into it. The deliberately
  /// green-forward look lives in [eco]; [light] is the clean default.
  static ThemeData light() {
    return _polish(FlexThemeData.light(
      colors: _forestGreen,
      surfaceMode: FlexSurfaceMode.levelSurfacesLowScaffold,
      blendLevel: 5,
      subThemesData: const FlexSubThemesData(
        blendOnLevel: 10,
        blendOnColors: false,
        useMaterial3Typography: true,
        useM2StyleDividerInM3: true,
        inputDecoratorBorderType: FlexInputBorderType.outline,
        inputDecoratorRadius: AppRadius.radiusXl,
        cardRadius: AppRadius.radiusXl,
        filledButtonRadius: 12.0,
        outlinedButtonRadius: 12.0,
        // #2494 — every Material Chip shares the canonical pill corner
        // (AppRadius.xl = 16), matching the bespoke SelectablePill/AppPill
        // shapes so chips read as one family across the app.
        chipRadius: AppRadius.radiusXl,
        // #2488 — light keeps its tint-only card separation: the near-white
        // scaffold (blendLevel 8) and `surfaceContainerLow` cards already
        // read apart, so no shadow (the M3 elevated-card default would be
        // 1 dp). [SectionCard]'s hairline outline reinforces it.
        cardElevation: 0.0,
        // Floating SnackBar geometry (#2488) — radius + elevation; the
        // floating behaviour itself is overlaid by [_polish].
        snackBarRadius: 12.0,
        snackBarElevation: 6.0,
      ),
      useMaterial3: true,
    ));
  }

  /// Dark theme — the forest-green palette adjusted for a dark surface,
  /// kept coherent with [light] (#1757, retuned #1887).
  ///
  /// #1887 — the surface green-tint is lifted (`blendLevel` 16 → 22)
  /// in step with [light], so the dark surfaces carry the same
  /// deliberate green identity rather than reading as neutral charcoal.
  static ThemeData dark() {
    return _polish(FlexThemeData.dark(
      colors: _forestGreen.toDark(28),
      surfaceMode: FlexSurfaceMode.levelSurfacesLowScaffold,
      blendLevel: 22,
      subThemesData: const FlexSubThemesData(
        blendOnLevel: 20,
        useMaterial3Typography: true,
        useM2StyleDividerInM3: true,
        inputDecoratorBorderType: FlexInputBorderType.outline,
        inputDecoratorRadius: AppRadius.radiusXl,
        cardRadius: AppRadius.radiusXl,
        filledButtonRadius: 12.0,
        outlinedButtonRadius: 12.0,
        // #2494 — shared canonical chip corner (AppRadius.xl = 16).
        chipRadius: AppRadius.radiusXl,
        // #2488 — a 1 dp shadow is faint on a dark surface, so dark relies
        // on the hairline `surfaceContainerHighest` outline drawn by
        // [SectionCard] for card↔scaffold separation.
        cardElevation: 1.0,
        snackBarRadius: 12.0,
        snackBarElevation: 6.0,
      ),
      useMaterial3: true,
    ));
  }

  /// The green **Eco** theme (#1712, redesigned #2244, de-inverted #2488) —
  /// the app's signature look, named for the fuel-savings identity in the
  /// app icon.
  ///
  /// It is a light-family theme (never dark — no harsh green-on-black) and
  /// remains *unmistakably* green (per #2244), but #2488 fixes the inverted
  /// surface ramp that the #2244 redesign introduced:
  ///
  ///   * It is built on the same brand [_forestGreen] palette as [light]
  ///     and [dark] — not the generic `FlexScheme.money` — so the identity
  ///     green is the literal `#2E7D32` from the app icon.
  ///   * **#2488 — de-inverted surface ramp.** The #2244 redesign used
  ///     [FlexSurfaceMode.highScaffoldLevelSurface] with `blendLevel: 40`,
  ///     which made the *scaffold more green than the cards on it* (scaffold
  ///     `#9dc29f`, cards `#d8e5d9`) — the ramp ran backwards, so green
  ///     content (cheap-price text, status dots) lost contrast against the
  ///     over-green page and [SectionCard]'s tint-only separation left cards
  ///     with no delta. Eco now uses the same
  ///     [FlexSurfaceMode.levelSurfacesLowScaffold] family as [light] and
  ///     [dark]: the scaffold is the *lightest* (near-white) base surface so
  ///     green content reads on it again, and the green tint lives in the
  ///     card/container surfaces instead — the canonical Material direction.
  ///   * `blendLevel` drops 40 → 20 — half the old blend, but the cards (and
  ///     the scaffold) stay clearly greener than [light]'s 8 (the #2244
  ///     "recognisably green" mandate is preserved), with a 1 dp
  ///     `cardElevation` plus [SectionCard]'s hairline outline adding a real
  ///     card↔scaffold delta on top of the tonal step.
  ///   * **#2488 — tonal AppBar.** The AppBar is filled with the brand
  ///     `primaryContainer` (`appBarBackgroundSchemeColor: primaryContainer`)
  ///     rather than full primary, harmonising the chrome with the
  ///     `PageScaffold` banner while still reading "eco" at a glance.
  ///   * `blendOnLevel` (24) keeps primary containers and accents carrying
  ///     brand green throughout the app.
  ///
  /// Scope: this brand-green-forward push is intentionally contained to
  /// eco. [light] and [dark] keep their surface-coloured app bars; a
  /// green-app-bar repaint of the default themes is a separate change.
  static ThemeData eco() {
    return _polish(FlexThemeData.light(
      colors: _forestGreen,
      surfaceMode: FlexSurfaceMode.levelSurfacesLowScaffold,
      blendLevel: 20,
      appBarStyle: FlexAppBarStyle.primary,
      appBarElevation: 0.0,
      subThemesData: const FlexSubThemesData(
        blendOnLevel: 24,
        blendOnColors: false,
        appBarBackgroundSchemeColor: SchemeColor.primaryContainer,
        useMaterial3Typography: true,
        useM2StyleDividerInM3: true,
        inputDecoratorBorderType: FlexInputBorderType.outline,
        inputDecoratorRadius: AppRadius.radiusXl,
        cardRadius: AppRadius.radiusXl,
        filledButtonRadius: 12.0,
        outlinedButtonRadius: 12.0,
        // #2494 — shared canonical chip corner (AppRadius.xl = 16).
        chipRadius: AppRadius.radiusXl,
        // #2488 — a real card↔scaffold delta on top of the lightness step.
        cardElevation: 1.0,
        snackBarRadius: 12.0,
        snackBarElevation: 6.0,
      ),
      useMaterial3: true,
    ));
  }
}
