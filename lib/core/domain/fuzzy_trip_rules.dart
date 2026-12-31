// Copyright (c) 2026 Florian DITTGEN
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:freezed_annotation/freezed_annotation.dart';

part 'fuzzy_trip_rules.freezed.dart';
part 'fuzzy_trip_rules.g.dart';

/// One vehicle's (and, on a multi-fuel vehicle, one grade's) fuzzy rule
/// consequents learned from full-to-full tanks (ADR 0029).
///
/// Derived data: rebuilt from the fill-up and trip history on every full
/// tank, so nothing is lost when it is absent. Stored inside the vehicle
/// profile's JSON, so TankSync carries it without a schema change.
@freezed
abstract class FuzzyTripRules with _$FuzzyTripRules {
  const factory FuzzyTripRules({
    /// Multiplier on the raw physics litres per driving regime, in
    /// `FuzzyRegime` order.
    @Default(<double>[]) List<double> factors,

    /// `kFuzzySharesVersion` the factors were fitted under.
    @Default(0) int sharesVersion,

    /// Full tanks the fit used.
    @Default(0) int tanks,

    /// Tanks predicted BEFORE they were learned from — the proof.
    @Default(0) int testedTanks,

    /// Mean absolute error over [testedTanks], in percent: the rules, and
    /// the single pump gain on exactly the same tanks.
    double? rulesErrorPct,
    double? gainErrorPct,

    /// The rules beat the single gain clearly enough to be used.
    @Default(false) bool active,
  }) = _FuzzyTripRules;

  factory FuzzyTripRules.fromJson(Map<String, dynamic> json) =>
      _$FuzzyTripRulesFromJson(json);
}

/// The key a single-fuel vehicle's rules live under: its fills may name
/// neighbouring grades (E5 / E10) that share one pump gain too.
const String kAnyFuelRulesKey = '*';
