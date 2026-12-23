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
/// only, by the rules and by the single pump gain. Pure and deterministic.
abstract final class FuzzyRuleFitter {
  /// Tanks learned from before the first prediction is scored.
  static const int warmUpTanks = 3;

  /// Scored tanks needed before the rules may be used.
  static const int minTestedTanks = 5;

  /// Only the most recent predictions count, so rules that stop working
  /// (a repair, a changed sensor) are switched off again.
  static const int maxTestedTanks = 12;

  /// Over this many latest tanks the rules must not lose to the single
  /// gain, or a good past would keep them on after the car changed.
  static const int recentTanks = 4;

  /// The rules' error must be at most this share of the single gain's.
  static const double maxErrorRatio = 0.85;

  /// …and lower by at least this much, so noise on a car whose single gain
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

  /// Fit and judge [tanks], oldest first. Null when there are none.
  static FuzzyTripRules? learn(List<FuzzyTankEvidence> tanks) {
    if (tanks.isEmpty) return null;
    final used =
        tanks.length <= maxTanks ? tanks : tanks.sublist(tanks.length - maxTanks);
    final rulesErrors = <double>[], gainErrors = <double>[];
    for (var i = warmUpTanks; i < used.length; i++) {
      final past = used.sublist(0, i);
      final truth = used[i].pumpRatio;
      rulesErrors.add((ratioOf(fit(past), used[i].shares) / truth - 1).abs());
      gainErrors.add((singleGain(past) / truth - 1).abs());
    }
    final from = math.max(0, rulesErrors.length - maxTestedTanks);
    final rules = _mean(rulesErrors.sublist(from));
    final gain = _mean(gainErrors.sublist(from));
    final tested = rulesErrors.length - from;
    final last = math.max(0, rulesErrors.length - recentTanks);
    final recentOk = (_mean(rulesErrors.sublist(last)) ?? 1) <=
        (_mean(gainErrors.sublist(last)) ?? 0);
    return FuzzyTripRules(
      factors: fit(used),
      sharesVersion: kFuzzySharesVersion,
      tanks: used.length,
      testedTanks: tested,
      rulesErrorPct: rules == null ? null : rules * 100,
      gainErrorPct: gain == null ? null : gain * 100,
      active: tested >= minTestedTanks &&
          recentOk &&
          rules != null &&
          gain != null &&
          rules <= gain * maxErrorRatio &&
          gain - rules >= minErrorDrop,
    );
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

  /// Ridge least squares for a common factor plus one deviation per regime.
  static List<double> fit(List<FuzzyTankEvidence> tanks) {
    final n = FuzzyRegime.values.length + 1;
    final a = List.generate(n, (_) => List<double>.filled(n, 0));
    final b = List<double>.filled(n, 0);
    // A weak pull of the common factor towards "the physics is right".
    a[0][0] = 4;
    b[0] = 4;
    for (var i = 1; i < n; i++) {
      a[i][i] = 1 / (_regimeSpread * _regimeSpread);
    }
    for (final t in tanks) {
      final gap = _gapNoise * (1 - t.coverage);
      final w = 1 / (_pumpNoise * _pumpNoise + gap * gap);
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

  static double? _mean(List<double> values) => values.isEmpty
      ? null
      : values.reduce((a, b) => a + b) / values.length;
}
