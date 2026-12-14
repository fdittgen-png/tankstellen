// Copyright (c) 2026 Florian DITTGEN
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tankstellen/app/theme.dart';
import 'package:tankstellen/core/domain/fuel_type.dart';
import 'package:tankstellen/core/theme/contrast_utils.dart';
import 'package:tankstellen/core/theme/spark_palette.dart';
import 'package:tankstellen/features/fill_ups/domain/entities/fill_up.dart';
import 'package:tankstellen/features/fill_ups/presentation/widgets/pump_trend.dart';

import '../helpers/pump_app.dart';

void main() {
  test('primary actions and gauge readings stay legible in every mode', () {
    for (final theme in [AppTheme.light(), AppTheme.dark(), AppTheme.eco()]) {
      final fab = theme.floatingActionButtonTheme;
      expect(ContrastUtils.meetsAA(fab.foregroundColor!, fab.backgroundColor!), isTrue);
      final gauge = SparkPalette.gauge(theme).colorScheme;
      for (final ink in [gauge.primary, gauge.onSurface, gauge.onSurfaceVariant, gauge.error]) {
        expect(ContrastUtils.meetsAA(ink, gauge.surfaceContainerLow), isTrue);
      }
    }
  });

  testWidgets('a trend needs two completed physical intervals', (tester) async {
    FillUp fill(int n) => FillUp(
      id: 'f$n',
      date: DateTime(2026, 1, n),
      odometerKm: 10000.0 + n * 500,
      liters: 30,
      totalCost: 45,
      fuelType: FuelType.e10,
      vehicleId: 'car',
    );
    final fills = [fill(1), fill(2), fill(3).copyWith(isCorrection: true)];
    final chart = find.byKey(const Key('pump_trend'));
    await pumpApp(tester, PumpTrend(fills: fills));
    expect(chart, findsNothing);
    await pumpApp(tester, PumpTrend(fills: [...fills, fill(4)]));
    expect(chart, findsOneWidget);
    await pumpApp(tester, PumpTrend(fills: [
      ...fills,
      fill(4),
      fill(5).copyWith(vehicleId: 'other'),
    ]));
    expect(chart, findsNothing);
  });
}
