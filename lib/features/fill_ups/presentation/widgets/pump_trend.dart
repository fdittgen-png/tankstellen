// Copyright (c) 2026 Florian DITTGEN
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:math' as math;

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../../core/theme/spacing.dart';
import '../../../../core/utils/unit_formatter.dart';
import '../../../../l10n/app_localizations.dart';
import '../../domain/entities/fill_up.dart';
import '../../domain/services/physical_tank_windows.dart';

/// A short history of measured intervals. No interpolation or trip estimates.
class PumpTrend extends StatelessWidget {
  const PumpTrend({super.key, required this.fills});

  final List<FillUp> fills;
  static const _limit = 8;

  @override
  Widget build(BuildContext context) {
    final receipts = fills.where((f) => !f.isCorrection);
    if (receipts.map((f) => f.vehicleId).nonNulls.toSet().length > 1) {
      return const SizedBox.shrink();
    }
    final windows = physicalTankWindows(receipts).closed;
    if (windows.length < 2) return const SizedBox.shrink();
    final values = windows
        .skip(math.max(0, windows.length - _limit))
        .map((w) => w.lPer100Km)
        .toList(growable: false);
    final theme = Theme.of(context);
    final l = AppLocalizations.of(context);
    final date = UnitFormatter.formatMediumDate(
      windows.last.closing.date,
      locale: Localizations.localeOf(context).toString(),
    );
    final readings = values
        .map((v) => UnitFormatter.formatDecimal(v, fractionDigits: 2))
        .join(' → ');
    return Padding(
      padding: const EdgeInsets.only(top: Spacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Wrap(
            alignment: WrapAlignment.spaceBetween,
            spacing: Spacing.md,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(l.pickStationLastFillUpAt(date), style: theme.textTheme.labelMedium),
              Text(
                l.ecoScoreConsumption(
                  UnitFormatter.formatDecimal(values.last, fractionDigits: 2),
                ),
                style: theme.textTheme.titleSmall?.copyWith(
                  color: theme.colorScheme.primary,
                  fontWeight: FontWeight.w700,
                ),
              ),
            ],
          ),
          const SizedBox(height: Spacing.sm),
          Semantics(
            image: true,
            label: l.consumptionStatsTrendsTitle,
            value: '$readings ${l.consumptionMetricPerHundred}',
            child: RepaintBoundary(
              child: CustomPaint(
                key: const Key('pump_trend'),
                size: const Size(double.infinity, 44),
                painter: _TrendPainter(values, theme.colorScheme.primary),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _TrendPainter extends CustomPainter {
  const _TrendPainter(this.values, this.color);

  final List<double> values;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    const inset = 5.0;
    if (size.width <= 2 * inset || size.height <= 2 * inset) return;
    final low = values.reduce(math.min);
    final high = values.reduce(math.max);
    final mid = (low + high) / 2;
    // Keep tiny pump rounding differences visually small.
    final span = math.max(1.0, high - low);
    final points = [
      for (var i = 0; i < values.length; i++)
        Offset(
          inset + i * (size.width - 2 * inset) / (values.length - 1),
          size.height / 2 - (values[i] - mid) / span * (size.height - 2 * inset),
        ),
    ];
    final path = Path()..addPolygon(points, false);
    final wash = Path.from(path)
      ..lineTo(points.last.dx, size.height)
      ..lineTo(points.first.dx, size.height)
      ..close();
    canvas.drawPath(wash, Paint()..color = color.withValues(alpha: 0.08));
    final pen = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeJoin = StrokeJoin.round
      ..strokeWidth = 2;
    canvas.drawPath(path, pen);
    pen.style = PaintingStyle.fill;
    for (final point in points) {
      canvas.drawCircle(point, point == points.last ? 4 : 2.5, pen);
    }
  }

  @override
  bool shouldRepaint(_TrendPainter oldDelegate) =>
      color != oldDelegate.color || !listEquals(values, oldDelegate.values);
}
