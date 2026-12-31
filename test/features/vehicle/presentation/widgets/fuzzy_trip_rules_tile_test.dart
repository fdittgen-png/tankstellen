// Copyright (c) 2026 Florian DITTGEN
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #4660 — the calibration page says where the learned rules stand, and never
// claims they are in use before they are.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tankstellen/core/domain/fuzzy_trip_rules.dart';
import 'package:tankstellen/core/domain/vehicle_profile.dart';
import 'package:tankstellen/features/vehicle/presentation/widgets/fuzzy_trip_rules_tile.dart';
import 'package:tankstellen/features/vehicle/providers/vehicle_providers.dart';
import 'package:tankstellen/l10n/app_localizations.dart';

class _Vehicles extends VehicleProfileList {
  _Vehicles(this.rules);
  final Map<String, FuzzyTripRules> rules;
  @override
  List<VehicleProfile> build() =>
      [VehicleProfile(id: 'car', name: 'Car', fuzzyTripRules: rules)];
}

Future<String> _subtitle(
    WidgetTester tester, Map<String, FuzzyTripRules> rules) async {
  await tester.pumpWidget(ProviderScope(
    key: UniqueKey(),
    overrides: [vehicleProfileListProvider.overrideWith(() => _Vehicles(rules))],
    child: const MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(body: FuzzyTripRulesTile(vehicleId: 'car')),
    ),
  ));
  await tester.pumpAndSettle();
  final tile = tester.widget<ListTile>(find.byType(ListTile));
  return (tile.subtitle! as Text).data!;
}

void main() {
  const judged = FuzzyTripRules(
      testedTanks: 8, tanks: 11, rulesErrorPct: 2.14, gainErrorPct: 4);

  testWidgets('waiting, learning, not better, in use', (tester) async {
    expect(await _subtitle(tester, const {}), contains('60 %'));
    expect(
        await _subtitle(tester, const {
          '*': FuzzyTripRules(
              testedTanks: 2, rulesErrorPct: 1, gainErrorPct: 5),
        }),
        startsWith('Learning: 2 of 5'));
    expect(await _subtitle(tester, const {'*': judged}),
        contains('stay as they are'));
    final active =
        await _subtitle(tester, {'*': judged.copyWith(active: true)});
    expect(active, startsWith('In use.'));
    expect(active, contains('2,1 % off the pump instead of 4,0 %'),
        reason: 'numbers follow the active country, France by default');
  });

  testWidgets('a multi-fuel vehicle names each grade', (tester) async {
    final text = await _subtitle(
        tester, {'e85': judged.copyWith(active: true), 'e10': judged});
    expect(text, contains('E85: In use.'));
    expect(text, contains('E10: Tested on 8'));
  });
}
