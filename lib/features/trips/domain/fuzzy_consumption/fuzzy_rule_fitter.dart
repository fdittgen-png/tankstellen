// Copyright (c) 2026 Florian DITTGEN
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:math' as math;

import 'package:meta/meta.dart';

import '../../../../core/domain/fuzzy_trip_rules.dart';
import 'fuzzy_regime_shares.dart';

/// One closed full-to-full tank as the fitter sees it.
@immutable
class FuzzyTankEvidence {
  const FuzzyTankEvidence({
    required this.shares,
    required this.pumpRatio,
    required this.coverage,
  });

  /// Regime shares of the tank's recorded raw litres, summing to 1.
  final List<double> shares;

  /// Pump L/100 km over raw recorded L/100 km — the truth to explain.
  final double pumpRatio;

  /// Recorded km over odometer km, `[0, 1]`.
  final double coverage;
}

/// Learns rule consequents from full tanks and proves them (ADR 0029).
///
/// Every tank gives one linear equation, `pumpRatio = Σ shareᵣ · factorᵣ`.
/// One tank cannot separate the regimes, several with different mixes can.
/// What the tanks do not determine is held at one common factor by a ridge
/// penalty, so with little evidence the result IS a single gain.
///
/// Proof is one-step-ahead: each tank is predicted from the earlier tanks
/// only, by the rules, by the single pump gain and by the same fit without
/// regimes ([commonFactor]). The rules must beat both: they average more tanks
/// than the gain does, and on noisy tanks that alone can look like a benefit.
/// Pure and deterministic.
abstract final class FuzzyRuleFitter {
  /// Tanks learned from before the first prediction is scored.
  static const int warmUpTanks = 3;

  /// Scored tanks needed before the rules may be used.
  static const int minTestedTanks = 5;

  /// Only the most recent predictions count, so rules that stop working
  /// (a repair, a changed sensor) are switched off again.
  static const int maxTestedTanks = 12;

  /// Over this many latest tanks the rules must not lose either, or a good past would keep them on after the car changed.
  static const int recentTanks = 4;

  /// The rules' error must be at most this share of the other method's.
  static const double maxErrorRatio = 0.85;

  /// …and lower by at least this much, so noise on a car that one factor
  /// already fits well does not switch them on.
  static const double minErrorDrop = 0.005;

  /// Older tanks say little about today's car.
  static const int maxTanks = 24;

  /// Prior spread of one regime around the common factor.
  static const double _regimeSpread = 0.15;

  /// Error of a fully recorded tank (nozzle shut-off, odometer)…
  static const double _pumpNoise = 0.02;

  /// …plus what the unrecorded km may have been like.
  static const double _gapNoise = 0.15;

  /// A weak pull of the common factor towards "the physics is right".
  static const double _physicsPrior = 4;

  /// Fit and judge [tanks], oldest first. Null when there are none.
  static FuzzyTripRules? learn(List<FuzzyTankEvidence> tanks) {
    if (tanks.isEmpty) return null;
    final used =
        tanks.length <= maxTanks ? tanks : tanks.sublist(tanks.length - maxTanks);
    final rulesErrors = <double>[], gainErrors = <double>[];
    final commonErrors = <double>[];
    for (var i = warmUpTanks; i < used.length; i++) {
      final past = used.sublist(0, i);
      final truth = used[i].pumpRatio;
      rulesErrors.add((ratioOf(fit(past), used[i].shares) / truth - 1).abs());
      gainErrors.add((singleGain(past) / truth - 1).abs());
      commonErrors.add((commonFactor(past) / truth - 1).abs());
    }
    final tested = math.min(rulesErrors.length, maxTestedTanks);
    final rules = _recentMean(rulesErrors, maxTestedTanks);
    final gain = _recentMean(gainErrors, maxTestedTanks);
    return FuzzyTripRules(
      factors: fit(used),
      sharesVersion: kFuzzySharesVersion,
      tanks: used.length,
      testedTanks: tested,
      rulesErrorPct: rules == null ? null : rules * 100,
      gainErrorPct: gain == null ? null : gain * 100,
      active: tested >= minTestedTanks &&
          _beats(rulesErrors, gainErrors) &&
          _beats(rulesErrors, commonErrors),
    );
  }

  /// Whether predictions with the errors [rules] are clearly better than
  /// those with the errors [other], and still no worse over the latest tanks.
  static bool _beats(List<double> rules, List<double> other) {
    final mine = _recentMean(rules, maxTestedTanks);
    final theirs = _recentMean(other, maxTestedTanks);
    return mine != null &&
        theirs != null &&
        mine <= theirs * maxErrorRatio &&
        theirs - mine >= minErrorDrop &&
        _recentMean(rules, recentTanks)! <= _recentMean(other, recentTanks)!;
  }

  /// The combined factor of [factors] over a trip or tank mix.
  static double ratioOf(List<double> factors, List<double> shares) {
    var sum = 0.0;
    for (var i = 0; i < shares.length; i++) {
      sum += shares[i] * factors[i];
    }
    return sum;
  }

  /// What `PumpGainLearner` would hold after [tanks] — the method the rules
  /// have to beat. Its weights are pinned to the learner's by a test.
  static double singleGain(List<FuzzyTankEvidence> tanks) {
    var gain = 1.0;
    for (var i = 0; i < tanks.length; i++) {
      final w = singleGainWeight(i);
      gain = (w * tanks[i].pumpRatio + (1 - w) * gain).clamp(0.5, 2.0);
    }
    return gain;
  }

  static double singleGainWeight(int samples) => switch (samples) {
        0 => 1.0,
        1 => 0.5,
        _ => 0.4,
      };

  /// [fit] without the regimes: one factor, same weights and prior.
  static double commonFactor(List<FuzzyTankEvidence> tanks) {
    var a = _physicsPrior, b = _physicsPrior;
    for (final t in tanks) {
      final w = _weight(t);
      a += w;
      b += w * t.pumpRatio;
    }
    return b / a;
  }

  static double _weight(FuzzyTankEvidence t) {
    final gap = _gapNoise * (1 - t.coverage);
    return 1 / (_pumpNoise * _pumpNoise + gap * gap);
  }

  /// Ridge least squares for a common factor plus one deviation per regime.
  static List<double> fit(List<FuzzyTankEvidence> tanks) {
    final n = FuzzyRegime.values.length + 1;
    final a = List.generate(n, (_) => List<double>.filled(n, 0));
    final b = List<double>.filled(n, 0);
    a[0][0] = _physicsPrior;
    b[0] = _physicsPrior;
    for (var i = 1; i < n; i++) {
      a[i][i] = 1 / (_regimeSpread * _regimeSpread);
    }
    for (final t in tanks) {
      final w = _weight(t);
      final x = [1.0, ...t.shares];
      for (var i = 0; i < n; i++) {
        for (var j = 0; j < n; j++) {
          a[i][j] += w * x[i] * x[j];
        }
        b[i] += w * x[i] * t.pumpRatio;
      }
    }
    final x = _solve(a, b);
    return [for (var i = 1; i < n; i++) x[0] + x[i]];
  }

  /// Gaussian elimination. The ridge makes [a] positive definite, so no
  /// pivoting is needed and no pivot is zero.
  static List<double> _solve(List<List<double>> a, List<double> b) {
    final n = b.length;
    for (var i = 0; i < n; i++) {
      for (var r = i + 1; r < n; r++) {
        final k = a[r][i] / a[i][i];
        for (var c = i; c < n; c++) {
          a[r][c] -= k * a[i][c];
        }
        b[r] -= k * b[i];
      }
    }
    final x = List<double>.filled(n, 0);
    for (var i = n - 1; i >= 0; i--) {
      var sum = b[i];
      for (var c = i + 1; c < n; c++) {
        sum -= a[i][c] * x[c];
      }
      x[i] = sum / a[i][i];
    }
    return x;
  }

  /// Mean of the last [count] values, or of all when there are fewer.
  static double? _recentMean(List<double> values, int count) {
    if (values.isEmpty) return null;
    final recent = values.sublist(math.max(0, values.length - count));
    return recent.reduce((a, b) => a + b) / recent.length;
  }
}
