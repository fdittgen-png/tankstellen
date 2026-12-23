// Copyright (c) 2026 Florian DITTGEN
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter_test/flutter_test.dart';
import 'package:tankstellen/core/domain/fuel_type.dart';
import 'package:tankstellen/features/fill_ups/domain/entities/consumption_stats.dart';
import 'package:tankstellen/features/fill_ups/domain/entities/fill_up.dart';
import 'package:tankstellen/features/fill_ups/domain/services/fill_anchored_consumption.dart';
import 'package:tankstellen/features/fill_ups/domain/services/tank_report.dart';
import 'package:tankstellen/features/fill_ups/domain/services/physical_tank_windows.dart';
import 'package:tankstellen/features/fill_ups/domain/services/eco_score_calculator.dart';
import 'package:tankstellen/features/fill_ups/domain/services/fuel_type_efficiency_aggregator.dart';

import '../../fixtures/physical_tank_fixtures.dart';

void main() {
  final consumers = <String, double? Function(List<FillUp>)>{
    'fill history consumption': (fills) =>
        EcoScoreCalculator.computeLitersPer100Km(
          current: fills.reduce((a, b) => a.date.isAfter(b.date) ? a : b),
          history: fills,
        ),
    'fuel efficiency': (fills) {
      final buckets = FuelTypeEfficiencyAggregator.byFuelType(fills);
      final km = buckets.fold(0.0, (sum, b) => sum + b.totalDistanceKm);
      return km > 0
          ? buckets.fold(
                  0.0,
                  (sum, b) => sum + (b.avgL100km ?? 0) * b.totalDistanceKm,
                ) /
                km
          : null;
    },
    'tank report': (fills) => buildTankReport(
      fillUps: fills,
      tripSummariesById: const {},
    ).latest?.lPer100Km,
    'fill anchored reference': (fills) =>
        fillAnchoredAvgLPer100Km(fills)?.avgLPer100Km,
    'consumption statistics': (fills) =>
        ConsumptionStats.fromFillUps(fills).avgConsumptionL100km,
  };
  for (final consumer in consumers.entries) {
    group(consumer.key, () {
      test('a first partial cannot establish pump truth', () {
        expect(
          consumer.value([
            physicalFill('a', 1, 15, 10000, full: false),
            physicalFill('b', 8, 27.2, 10597),
          ]),
          isNull,
        );
      });
      for (final invalid in [0.0, -1.0, double.nan, double.infinity]) {
        test('unusable odometer $invalid is never a measurement', () {
          expect(
            consumer.value([
              physicalFill('a', 1, 40, invalid),
              physicalFill('b', 8, 27.2, 10597),
            ]),
            isNull,
          );
        });
        test('unusable quantity $invalid is never a measurement', () {
          expect(
            consumer.value([
              physicalFill('a', 1, 40, 10000),
              physicalFill('p', 3, invalid, 10250, full: false),
              physicalFill('b', 8, 27.2, 10597),
            ]),
            isNull,
          );
        });
      }
      test('identical imports count once regardless of input order', () {
        final opening = physicalFill('a', 1, 40, 10000);
        final partial = physicalFill('p', 3, 15, 10250, full: false);
        final closing = physicalFill('b', 8, 27.2, 10597);
        expect(
          consumer.value([closing, partial, opening, partial]),
          closeTo(7.0686767169, 1e-9),
        );
      });
      test('conflicting copies of one fill are unqualified', () {
        final opening = physicalFill('a', 1, 40, 10000);
        final closing = physicalFill('b', 8, 27.2, 10597);
        expect(
          consumer.value([opening, closing, closing.copyWith(liters: 28)]),
          isNull,
        );
      });
      test('the odometer orders fills logged for the same picked day', () {
        final opening = physicalFill('z-opening', 1, 40, 10000);
        final closing = physicalFill('b', 8, 27.2, 10597);
        expect(
          consumer.value([
            opening,
            physicalFill('z-partial', 8, 15, 10300, full: false),
            closing,
          ]),
          closeTo(7.0686767169, 1e-9),
          reason: 'ID order must not hide a partial after the close',
        );
        expect(
          consumer.value([
            opening,
            physicalFill('z-partial', 8, 15, 0, full: false),
            closing,
          ]),
          isNull,
          reason: 'without a reading its side of the close is unknown',
        );
      });
      for (final firstIsFull in [false, true]) {
        test('two purchases at the closing stop add up, '
            'first full=$firstIsFull', () {
          expect(
            consumer.value([
              physicalFill('a', 1, 40, 10000),
              physicalFill('p', 8, 15, 10597, full: firstIsFull),
              physicalFill('b', 8, 27.2, 10597).copyWith(
                date: DateTime.utc(2026, 1, 8, 0, 5),
              ),
            ]),
            closeTo(7.0686767169, 1e-9),
          );
        });
      }
      for (final gap in const [
        Duration.zero,
        Duration(minutes: 5),
        Duration(hours: 18),
      ]) {
        test('a partial after the full tank adds up, $gap later', () {
          final fills = [
            physicalFill('a', 1, 40, 10000),
            physicalFill('p', 8, 15, 10597, full: false).copyWith(
              date: DateTime.utc(2026, 1, 8).add(gap),
            ),
            physicalFill('b', 8, 27.2, 10597),
          ];
          final value = consumer.key == 'fill history consumption'
              ? EcoScoreCalculator.computeLitersPer100Km(
                  current: fills.last,
                  history: fills,
                )
              : consumer.value(fills);
          expect(value, closeTo(7.0686767169, 1e-9));
        });
      }
      test('a second purchase at the opening stop is not burned later', () {
        expect(
          consumer.value([
            physicalFill('a', 1, 20, 10000),
            physicalFill('a2', 1, 20, 10000).copyWith(
              date: DateTime.utc(2026, 1, 1, 0, 5),
            ),
            physicalFill('b', 8, 42.2, 10597),
          ]),
          closeTo(7.0686767169, 1e-9),
        );
      });
      test('a reading repeated days later is a typo, not a stop', () {
        expect(
          consumer.value([
            physicalFill('a', 1, 40, 10000),
            physicalFill('b', 8, 42.2, 10000),
          ]),
          isNull,
        );
      });
      for (final missing in [0.0, double.nan]) {
        for (final full in [false, true]) {
          test('a fill without a reading ($missing, full=$full) keeps '
              'its litres in the tank', () {
            expect(
              consumer.value([
                physicalFill('a', 1, 40, 10000),
                physicalFill('p', 3, 15, missing, full: full),
                physicalFill('b', 8, 27.2, 10597),
              ]),
              closeTo(7.0686767169, 1e-9),
            );
          });
        }
      }
      test('an odometer running backwards withholds the figure', () {
        expect(
          consumer.value([
            physicalFill('a', 1, 40, 10000),
            physicalFill('p', 3, 15, 10900, full: false),
            physicalFill('b', 8, 27.2, 10597),
          ]),
          isNull,
        );
      });
      test('independent tank and vehicle identities cannot be combined', () {
        final opening = physicalFill('a', 1, 40, 10000);
        final closing = physicalFill('b', 8, 27.2, 10597);
        expect(
          consumer.value([opening, closing.copyWith(fuelType: FuelType.lpg)]),
          isNull,
        );
        expect(
          consumer.value([opening, closing.copyWith(vehicleId: 'another-car')]),
          isNull,
        );
      });
      test('UTC and local forms of one instant are ordered by odometer', () {
        final opening = physicalFill('a', 1, 40, 10000);
        final closing = physicalFill('b', 8, 27.2, 10597);
        final partial = physicalFill(
          'z-partial',
          8,
          15,
          10300,
          full: false,
        ).copyWith(date: closing.date.toLocal());
        expect(closing.date.isUtc, isTrue);
        expect(partial.date.isUtc, isFalse);
        expect(closing.date.isAtSameMomentAs(partial.date), isTrue);
        // Keep closing last in the supplied list so the history consumer
        // explicitly reads it; production sorts by odometer.
        expect(
          consumer.value([opening, partial, closing]),
          closeTo(7.0686767169, 1e-9),
        );
      });
      test('a petrol blend remains valid aggregate pump consumption', () {
        expect(
          consumer.value([
            physicalFill('a', 1, 40, 10000),
            physicalFill('p', 3, 15, 10250, full: false, fuel: FuelType.e85),
            physicalFill('b', 8, 27.2, 10597),
          ]),
          closeTo(7.0686767169, 1e-9),
        );
      });
      for (final syntheticFull in [false, true]) {
        test('42.2 L over 597 km ignores synthetic full=$syntheticFull', () {
          final fills = [
            physicalFill('a', 1, 40, 10000),
            physicalFill('p', 3, 15, 10250, full: false),
            physicalFill(
              'synthetic',
              4,
              6,
              10300,
              full: syntheticFull,
              correction: true,
            ),
            physicalFill('b', 8, 27.2, 10597),
          ];
          expect(consumer.value(fills), closeTo(7.0686767169, 1e-9));
          expect(
            fills[2].liters,
            6,
            reason: 'bookkeeping records are retained without mutation',
          );
        });
      }
    });
  }
  test('unequal windows are weighted by physical kilometres', () {
    final fills = [
      physicalFill('a', 1, 40, 10000),
      physicalFill('b', 4, 20, 10200),
      physicalFill('c', 8, 30, 10800),
    ];
    expect(fillAnchoredAvgLPer100Km(fills)!.avgLPer100Km, 6.25);
    expect(ConsumptionStats.fromFillUps(fills).avgConsumptionL100km, 6.25);
    expect(closedTankPeriods(fills).map((p) => p.lPer100Km), [10, 5]);
    expect(fillAnchoredAvgLPer100Km(fills, maxWindows: 0), isNull);
  });
  test('distance driven ignores a missing first reading', () {
    final stats = ConsumptionStats.fromFillUps([
      physicalFill('a', 1, 40, 0),
      physicalFill('b', 4, 20, 10000),
      physicalFill('c', 8, 30, 10600),
    ]);
    expect(stats.totalDistanceKm, 600);
  });
  test('the trip window opens where the measured window opens', () {
    final opening = physicalFill('a', 1, 40, 10000);
    final noReading = physicalFill('n', 3, 15, 0);
    final firstPump = physicalFill('b1', 8, 15, 10597);
    final closing = physicalFill(
      'b2',
      8,
      27.2,
      10597,
    ).copyWith(date: DateTime.utc(2026, 1, 8, 0, 5));
    final fills = [closing, firstPump, noReading, opening];
    expect(openingFullTankFor(closing, fills)?.id, 'a');
    expect(physicalTankWindows(fills).closed.single.opening.id, 'a');
    expect(openingFullTankFor(opening, fills), isNull);
  });
  test('a partial after the opening full tank is not burned later', () {
    final windows = physicalTankWindows([
      physicalFill('a', 1, 40, 10000),
      physicalFill('b', 8, 30, 10600),
      physicalFill('p', 8, 12, 10600, full: false).copyWith(
        date: DateTime.utc(2026, 1, 8, 0, 5),
      ),
      physicalFill('c', 15, 36, 11200),
    ]);
    expect(windows.closed.map((w) => w.liters), [42, 36]);
    expect(windows.pending, isEmpty);
  });
  test('another grade bought at the closing stop was not burned', () {
    final period = closedTankPeriods([
      physicalFill('a', 1, 40, 10000),
      physicalFill('p', 8, 15, 10597, full: false, fuel: FuelType.e85),
      physicalFill('b', 8, 27.2, 10597),
    ]).single;
    expect(period.liters, closeTo(42.2, 1e-9));
    expect(period.hasMixedPhysicalFuel, isFalse);
  });
  test('rejections state why an interval is not qualified', () {
    final opening = physicalFill('a', 1, 40, 10000);
    final closing = physicalFill('b', 8, 27.2, 10597);
    expect(
      physicalTankWindows([
        opening.copyWith(isFullTank: false),
        closing,
      ]).rejections,
      contains(PhysicalWindowRejection.missingFullAnchor),
    );
    expect(
      physicalTankWindows([
        opening.copyWith(odometerKm: 0),
        closing.copyWith(odometerKm: 500),
      ]).rejections,
      contains(PhysicalWindowRejection.invalidOdometer),
      reason: 'the shipped form and reference treat zero as an unset reading',
    );
    expect(
      physicalTankWindows([
        opening.copyWith(odometerKm: -1),
        closing,
      ]).rejections,
      contains(PhysicalWindowRejection.invalidOdometer),
    );
    expect(
      physicalTankWindows([
        opening,
        closing.copyWith(liters: double.nan),
      ]).rejections,
      contains(PhysicalWindowRejection.invalidQuantity),
    );
  });
}
