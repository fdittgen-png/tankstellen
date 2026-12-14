// Copyright (c) 2026 Florian DITTGEN
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';

/// Fixed contrast pairs for prominent controls and the fuel gauge.
abstract final class SparkPalette {
  static const petrol = Color(0xFF005746);
  static const lime = Color(0xFFD6FA84);
  static const ink = Color(0xFF062C26);
  static const night = Color(0xFF0B3438);
  static const mist = Color(0xFFD3EEE7);
  static const alert = Color(0xFFFFC1B8);

  static ThemeData gauge(ThemeData base) {
    final back = base.brightness == Brightness.dark ? night : petrol;
    return base.copyWith(
      colorScheme: base.colorScheme.copyWith(
        surfaceContainerLow: back,
        outlineVariant: back,
        onSurface: Colors.white,
        onSurfaceVariant: mist,
        primary: lime,
        onPrimary: ink,
        error: alert,
      ),
      progressIndicatorTheme: base.progressIndicatorTheme.copyWith(
        color: lime,
        linearTrackColor: Colors.white.withValues(alpha: 0.18),
      ),
      textButtonTheme: TextButtonThemeData(
        style: TextButton.styleFrom(foregroundColor: lime),
      ),
    );
  }
}
