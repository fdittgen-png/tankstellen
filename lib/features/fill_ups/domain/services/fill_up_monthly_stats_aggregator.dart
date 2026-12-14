// Copyright (c) 2026 Florian DITTGEN
// SPDX-License-Identifier: AGPL-3.0-or-later

import '../../../../core/domain/fuel_type.dart';
import '../entities/consumption_stats.dart';
import '../entities/fill_up.dart';
import 'physical_tank_windows.dart';

/// One calendar month's worth of fill-up statistics (#2698).
///
/// [month] is the first day of the month at 00:00 local time (the same
/// `DateTime(year, month)` bucket key used by `MonthlyAggregator.byMonth`).
/// [stats] is the FULL [ConsumptionStats] computed from that month's
/// fill-ups via the canonical [ConsumptionStats.fromFillUps] window
/// walker — so litres / spend / avg price-per-litre are always present,
/// while [ConsumptionStats.avgConsumptionL100km] / `avgCostPerKm` are
/// non-null ONLY when a closed plein-to-plein window closes inside the
/// month. Charts and the comparison card null-skip those metrics.
class MonthlyFuelStats {
  /// First day of the month at 00:00 local time.
  final DateTime month;

  /// Full stat set for the month, via [ConsumptionStats.fromFillUps].
  final ConsumptionStats stats;

  const MonthlyFuelStats({required this.month, required this.stats});
}

/// Pure aggregation of [FillUp] entries into per-month [MonthlyFuelStats]
/// (#2698).
///
/// Purchases belong to their receipt month. A measured interval belongs
/// to the month it closes, even if its opening or partials were earlier.
class FillUpMonthlyStatsAggregator {
  FillUpMonthlyStatsAggregator._();

  static DateTime _month(FillUp fill) => DateTime(fill.date.year, fill.date.month);

  // Filtering receipts before finding full tanks could silently bridge
  // a different grade and count its kilometres without its litres.
  static PhysicalTankWindows _select(
    PhysicalTankWindows history,
    FuelType? fuel,
    DateTime? month,
  ) {
    bool included(FillUp f) =>
        (month == null || _month(f) == month) &&
        (fuel == null || f.fuelType == fuel);
    return PhysicalTankWindows(
      [
        for (final w in history.closed)
          if (included(w.closing) &&
              (fuel == null ||
                  (w.opening.fuelType == fuel &&
                      w.fills.every((f) => f.isCorrection || f.fuelType == fuel))))
            w,
      ],
      history.pending.where(included).toList(),
      history.rejections,
    );
  }

  static ConsumptionStats forFuel(List<FillUp> fills, FuelType fuel) =>
      ConsumptionStats.fromFillUps(
        fills.where((f) => f.fuelType == fuel).toList(),
        measuredWindows: _select(physicalTankWindows(fills), fuel, null),
      );

  static List<MonthlyFuelStats> byMonth(List<FillUp> fillUps, {FuelType? fuel}) {
    final history = physicalTankWindows(fillUps);
    final buckets = <DateTime, List<FillUp>>{};
    for (final f in fillUps) {
      if (fuel != null && f.fuelType != fuel) continue;
      buckets.putIfAbsent(_month(f), () => <FillUp>[]).add(f);
    }
    final keys = buckets.keys.toList()..sort();
    return [
      for (final k in keys)
        MonthlyFuelStats(
          month: k,
          stats: ConsumptionStats.fromFillUps(
            buckets[k]!,
            measuredWindows: _select(history, fuel, k),
          ),
        ),
    ];
  }
}
