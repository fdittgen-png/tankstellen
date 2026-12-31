// Copyright (c) 2026 Florian DITTGEN
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4660 / ADR 0029 — regime shares are the engine's own inference, the
// fitter recovers what several tanks determine, and nothing is used before
// it has out-predicted the single pump gain.
import 'dart:math';

import 'package:flutter_test/flutter_test.dart';
import 'package:tankstellen/features/fill_ups/domain/services/pump_gain_learner.dart';
import 'package:tankstellen/features/trips/domain/fuzzy_consumption/fuzzy_consumption_engine.dart';
import 'package:tankstellen/features/trips/domain/fuzzy_consumption/fuzzy_regime_shares.dart';
import 'package:tankstellen/features/trips/domain/fuzzy_consumption/fuzzy_rule_fitter.dart';
import 'package:tankstellen/features/trips/domain/trip_sample.dart';

final _t0 = DateTime.utc(2026, 8, 1, 8);

TripSample _s(int second, double kmh,
        {double? rate = 6, String? source = 'maf', double? coolant = 90}) =>
    TripSample(
      timestamp: _t0.add(Duration(seconds: second)),
      speedKmh: kmh,
      fuelRateLPerHour: rate,
      fuelSource: source,
      coolantTempC: coolant,
    );

/// Steady driving at [kmh].
List<TripSample> _steady(double kmh, {double coolant = 90}) =>
    [for (var i = 0; i < 120; i++) _s(i, kmh, coolant: coolant)];

FuzzyTankEvidence _tank(List<double> shares, List<double> truth,
        {double noise = 0}) =>
    FuzzyTankEvidence(
      shares: shares,
      pumpRatio: FuzzyRuleFitter.ratioOf(truth, shares) * (1 + noise),
      coverage: 1,
    );

/// Town / motorway mixes that differ from tank to tank.
List<double> _mix(double town) => [0.1, town, 0, 0.9 - town, 0, 0];

void main() {
  group('fuzzyRegimeSharesOf', () {
    test('sums to 1 and follows the driving', () {
      for (final (kmh, regime) in [
        (30.0, FuzzyRegime.town),
        (70.0, FuzzyRegime.rural),
        (120.0, FuzzyRegime.motorway),
      ]) {
        final shares = fuzzyRegimeSharesOf(_steady(kmh))!;
        expect(shares.fold(0.0, (a, b) => a + b), closeTo(1, 1e-9));
        expect(shares.indexOf(shares.reduce(max)), regime.index,
            reason: '$kmh km/h');
      }
    });

    test('a cold engine shows up beside the road regime', () {
      expect(fuzzyRegimeSharesOf(_steady(30, coolant: 20))![5],
          greaterThan(0.4));
      expect(fuzzyRegimeSharesOf(_steady(30))![5], 0);
    });

    test('a constant pump gain on the recording cancels', () {
      final mixed = [
        for (var i = 0; i < 200; i++) _s(i, i < 100 ? 30 : 120, rate: 4),
      ];
      final gained = [
        for (var i = 0; i < 200; i++) _s(i, i < 100 ? 30 : 120, rate: 5),
      ];
      final a = fuzzyRegimeSharesOf(mixed)!, b = fuzzyRegimeSharesOf(gained)!;
      for (var i = 0; i < a.length; i++) {
        expect(a[i], closeTo(b[i], 1e-9));
      }
    });

    test('a climb is told apart when the altitude is trustworthy', () {
      List<TripSample> climb(double metresPerSecond) => [
            for (var i = 0; i < 200; i++)
              TripSample(
                timestamp: _t0.add(Duration(seconds: i)),
                speedKmh: 72,
                fuelRateLPerHour: 9,
                fuelSource: 'maf',
                coolantTempC: 90,
                altitudeM: 100 + metresPerSecond * i,
              ),
          ];
      expect(fuzzyRegimeSharesOf(climb(0))![4], closeTo(0, 1e-9));
      expect(fuzzyRegimeSharesOf(climb(1.4))![4], greaterThan(0.3));
    });

    test('measured, GPS and missing fuel are never split', () {
      for (final source in ['pid5E', 'pid9D', null]) {
        expect(
            fuzzyRegimeSharesOf(
                [for (var i = 0; i < 60; i++) _s(i, 50, source: source)]),
            isNull);
      }
      expect(
          fuzzyRegimeSharesOf(
              [for (var i = 0; i < 60; i++) _s(i, 50, rate: null)]),
          isNull);
      expect(fuzzyRegimeSharesOf(const []), isNull);
    });

    test('a recording gap adds no litres', () {
      final gap = [_s(0, 30), _s(1, 30), _s(4000, 120), _s(4001, 120)];
      final shares = fuzzyRegimeSharesOf(gap)!;
      expect(shares[1], closeTo(shares[3], 0.05),
          reason: 'one second each side, not 4000 s of motorway');
    });

    test('every production rule is pooled on purpose', () {
      final base = [
        for (final r in FuzzyRuleBase.neutral.rules)
          if (fuzzyRegimeOf(r.id) == FuzzyRegime.base) r.id,
      ];
      expect(base,
          ['descent-overrun', 'overrun', 'braking-d', 'curve-transient']);
    });

    test('shares × factors IS the engine run with those consequents', () {
      const factors = [1.0, 1.3, 0.9, 0.8, 1.1, 1.2];
      final engine = FuzzyConsumptionEngine(
        ruleBase: FuzzyRuleBase(rulesVersion: 100, rules: [
          for (final r in FuzzyRuleBase.neutral.rules)
            FuzzyRule(
              id: r.id,
              antecedents: r.antecedents,
              onlyWhenUnavailable: r.onlyWhenUnavailable,
              consequent: FuzzyConsequent(
                  multiplier: factors[fuzzyRegimeOf(r.id).index]),
            ),
        ]),
      );
      // Held speeds: acceleration 0 and no stops, so the test can rebuild
      // the engine input without copying the production derivation.
      for (final kmh in [3.0, 30.0, 58.0, 80.0, 120.0]) {
        for (final coolant in [20.0, 55.0, 90.0]) {
          final shares = fuzzyRegimeSharesOf(_steady(kmh, coolant: coolant))!;
          final out = engine
              .infer(FuzzyConsumptionInput(
                physicsFuelRateLPerHour: const FuzzyReading(6),
                physicsBasis: FuzzyPhysicsBasis.maf,
                speedKmh: FuzzyReading(kmh),
                accelMps2: const FuzzyReading(0),
                stopsPerMinute: const FuzzyReading(0),
                coolantTempC: FuzzyReading(coolant),
              ))
              .fuelRateLPerHour!;
          expect(6 * FuzzyRuleFitter.ratioOf(factors, shares),
              closeTo(out, 1e-6),
              reason: '$kmh km/h, $coolant °C');
        }
      }
    });
  });

  group('FuzzyRuleFitter', () {
    const truth = [1.0, 1.25, 1.0, 0.85, 1.0, 1.0];
    final mixes = [0.2, 0.7, 0.4, 0.8, 0.1, 0.6, 0.3, 0.75, 0.5, 0.15];

    test('the method to beat is the pump gain learner\'s own', () {
      for (var i = 0; i < 6; i++) {
        expect(FuzzyRuleFitter.singleGainWeight(i),
            PumpGainLearner.blendWeight(i));
      }
    });

    test('identical mixes cannot separate regimes: one common factor', () {
      final f = FuzzyRuleFitter.fit(
          [for (var i = 0; i < 10; i++) _tank(_mix(0.45), truth)]);
      final ratio = FuzzyRuleFitter.ratioOf(truth, _mix(0.45));
      expect(FuzzyRuleFitter.ratioOf(f, _mix(0.45)), closeTo(ratio, 0.01));
      expect((f[1] - f[3]).abs(), lessThan(0.02));
    });

    test('varied mixes separate them, and the proof switches the rules on',
        () {
      final r =
          FuzzyRuleFitter.learn([for (final m in mixes) _tank(_mix(m), truth)])!;
      expect(r.factors[1], greaterThan(r.factors[3] + 0.2));
      expect(r.testedTanks, 7);
      expect(r.rulesErrorPct!, lessThan(r.gainErrorPct!));
      expect(r.active, isTrue);
    });

    test('never active before five tanks were predicted', () {
      for (var n = 1; n <= 7; n++) {
        final r = FuzzyRuleFitter.learn(
            [for (final m in mixes.take(n)) _tank(_mix(m), truth)])!;
        expect(r.active, isFalse, reason: '$n tanks');
      }
      expect(FuzzyRuleFitter.learn(const []), isNull);
    });

    test('a car the single gain already fits stays on the single gain', () {
      const flat = [1.1, 1.1, 1.1, 1.1, 1.1, 1.1];
      final noise = Random(4);
      final r = FuzzyRuleFitter.learn([
        for (final m in [...mixes, ...mixes])
          _tank(_mix(m), flat, noise: 0.01 * (noise.nextDouble() * 2 - 1)),
      ])!;
      expect(r.active, isFalse);
    });

    test('noisy tanks do not switch the rules on for a car one factor fits',
        () {
      // Averaging alone beats the single gain on noisy tanks. Against that
      // check only, about 3 in 10 of these cars switched on at some point.
      double gauss(Random r) =>
          sqrt(-2 * log(1 - r.nextDouble())) * cos(2 * pi * r.nextDouble());
      const cars = 200;
      for (final spread in [0.15, 0.8]) {
        var ever = 0, atEnd = 0;
        for (var seed = 0; seed < cars; seed++) {
          final r = Random(seed);
          final tanks = <FuzzyTankEvidence>[];
          var on = false, wasOn = false;
          for (var i = 0; i < 24; i++) {
            final litres = [
              for (final s in const [.1, .3, .2, .25, .1, .05])
                s * exp(spread * gauss(r)),
            ];
            final total = litres.reduce((a, b) => a + b);
            tanks.add(_tank([for (final l in litres) l / total],
                List.filled(6, 1.1),
                noise: 0.03 * gauss(r)));
            on = FuzzyRuleFitter.learn(tanks)!.active;
            wasOn |= on;
          }
          if (wasOn) ever++;
          if (on) atEnd++;
        }
        expect(ever / cars, lessThan(0.18), reason: 'spread $spread');
        expect(atEnd / cars, lessThan(0.03), reason: 'spread $spread');
      }
    });

    test('the common factor is the fit when the regimes cannot matter', () {
      const flat = [1.1, 1.1, 1.1, 1.1, 1.1, 1.1];
      final tanks = [for (final m in mixes) _tank(_mix(m), flat)];
      expect(FuzzyRuleFitter.commonFactor(tanks),
          closeTo(FuzzyRuleFitter.ratioOf(FuzzyRuleFitter.fit(tanks), _mix(.5)), 0.002));
    });

    test('rules that stop predicting are switched off again', () {
      final good = [for (final m in mixes) _tank(_mix(m), truth)];
      const reversed = [1.0, 0.85, 1.0, 1.25, 1.0, 1.0];
      expect(FuzzyRuleFitter.learn(good)!.active, isTrue);
      expect(
          FuzzyRuleFitter.learn([
            ...good,
            for (final m in mixes.take(6)) _tank(_mix(m), reversed),
          ])!
              .active,
          isFalse);
    });
  });
}
