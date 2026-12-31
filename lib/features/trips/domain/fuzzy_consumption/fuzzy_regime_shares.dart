// Copyright (c) 2026 Florian DITTGEN
// SPDX-License-Identifier: AGPL-3.0-or-later

import '../road_grade_calculator.dart';
import '../trip_fuel_source.dart';
import '../trip_sample.dart';
import 'fuzzy_consumption_input.dart';
import 'production_fuzzy_engine.dart';

/// The driving regimes whose rule consequents are learned (ADR 0029).
///
/// The engine's rules are pooled: a handful of full tanks cannot
/// tell twenty consequents apart, but they can tell these apart.
enum FuzzyRegime { base, town, rural, motorway, effort, cold }

/// The regime a rule of the production rule base belongs to. Rules with no
/// distinct fuel signature of their own (overrun, braking, curves) stay with
/// the engine's default rule in [FuzzyRegime.base].
FuzzyRegime fuzzyRegimeOf(String ruleId) => switch (ruleId) {
      'idle' || 'idle-d' || 'urban-cruise' || 'stop-and-go' => FuzzyRegime.town,
      'rural-cruise' || 'rural-cruise-d' => FuzzyRegime.rural,
      'highway-cruise' ||
      'highway-cruise-d' ||
      'highway-high-rpm' =>
        FuzzyRegime.motorway,
      'accel-loaded' ||
      'accel-throttle-d' ||
      'accel-kinematic-d' ||
      'accel-heavy-vehicle' ||
      'climb-loaded' ||
      'climb-d' ||
      'climb-heavy-vehicle' =>
        FuzzyRegime.effort,
      'cold-engine' || 'cold-engine-oil-d' => FuzzyRegime.cold,
      _ => FuzzyRegime.base,
    };

/// Bump when the rule base, its pooling or the context below changes:
/// shares and factors of different versions never combine.
const int kFuzzySharesVersion = 1;

/// Longest gap between samples still integrated, seconds.
const double _maxGapSeconds = 60;

/// Window the acceleration is differenced over, seconds. Whole-km/h speed
/// steps between two neighbouring samples would read as hard acceleration.
const double _accelWindowSeconds = 3;
const double _stopWindowSeconds = 60;

/// How a finished trip's estimated litres split over the regimes, each in
/// `[0, 1]` and summing to 1; null when no estimated fuel was recorded.
///
/// This is the fuzzy inference itself, integrated over the trip. Per sample
/// the engine outputs `rate · (default·1 + Σ sᵢ·mᵢ) / (default + Σ sᵢ)`, which
/// is linear in the consequents `mᵢ`. So `litres · Σ shareᵣ · mᵣ` equals the
/// litres the engine would have produced with those consequents, and a trip
/// can be re-expressed under new rules without replaying it.
///
/// The recorded rate carries one constant pump gain per trip, which cancels.
List<double>? fuzzyRegimeSharesOf(List<TripSample> samples) {
  final litres = List<double>.filled(FuzzyRegime.values.length, 0);
  final stopTimes = <double>[];
  var accelFrom = 0;
  var km = 0.0;
  final slope = RoadGradeCalculator();
  var wasMoving = false;
  double seconds(int from, int to) =>
      samples[to].timestamp.difference(samples[from].timestamp).inMicroseconds /
      1e6;
  for (var i = 1; i < samples.length; i++) {
    final s = samples[i];
    final now = seconds(0, i);
    final dt = seconds(i - 1, i);
    if (dt <= 0) continue;
    if (dt > _maxGapSeconds) {
      accelFrom = i;
      stopTimes.clear();
      slope.reset();
      continue;
    }
    km += s.speedKmh * dt / 3600;
    slope.addSample(cumulativeDistanceKm: km, altitudeM: s.altitudeM);
    if (s.speedKmh > 5) {
      wasMoving = true;
    } else if (wasMoving && s.speedKmh < 1) {
      wasMoving = false;
      stopTimes.add(now);
    }
    stopTimes.removeWhere((t) => now - t > _stopWindowSeconds);
    while (accelFrom + 1 < i && seconds(accelFrom + 1, i) >= _accelWindowSeconds) {
      accelFrom++;
    }
    final rate = s.fuelRateLPerHour;
    if (rate == null || !kEstimatedFuelSourceTags.contains(s.fuelSource)) {
      continue;
    }
    final span = seconds(accelFrom, i);
    final grade = slope.current;
    final evidence = kProductionFuzzyEngine
        .infer(FuzzyConsumptionInput(
          physicsFuelRateLPerHour: FuzzyReading(rate),
          physicsBasis: s.fuelSource == 'speedDensity'
              ? FuzzyPhysicsBasis.speedDensity
              : FuzzyPhysicsBasis.maf,
          speedKmh: FuzzyReading(s.speedKmh),
          accelMps2: span <= 0
              ? null
              : FuzzyReading(
                  (s.speedKmh - samples[accelFrom].speedKmh) / 3.6 / span),
          gradePercent: grade.confident
              ? FuzzyReading(grade.gradeFraction * 100)
              : null,
          stopsPerMinute: FuzzyReading(stopTimes.length.toDouble()),
          rpm: _reading(s.rpm),
          engineLoadPercent: _reading(s.engineLoadPercent),
          throttlePercent: _reading(s.throttlePercent),
          coolantTempC: _reading(s.coolantTempC),
          oilTempC: _reading(s.oilTempC),
        ))
        .evidence;
    if (evidence.physicsStatus != FuzzyInputStatus.fresh) continue;
    var weight = evidence.defaultRuleStrength;
    for (final r in evidence.firedRules) {
      weight += r.strength;
    }
    final perWeight = rate * dt / 3600 / weight;
    litres[FuzzyRegime.base.index] += perWeight * evidence.defaultRuleStrength;
    for (final r in evidence.firedRules) {
      litres[fuzzyRegimeOf(r.id).index] += perWeight * r.strength;
    }
  }
  final total = litres.fold(0.0, (a, b) => a + b);
  if (!(total > 0) || !total.isFinite) return null;
  return [for (final l in litres) l / total];
}

FuzzyReading? _reading(double? value) =>
    value == null ? null : FuzzyReading(value);
