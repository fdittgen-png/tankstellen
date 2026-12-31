// Copyright (c) 2026 Florian DITTGEN
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/domain/fuzzy_trip_rules.dart';
import '../../../../core/utils/unit_formatter.dart';
import '../../../../l10n/app_localizations.dart';
import '../../../trips/api.dart';
import '../../providers/vehicle_providers.dart';

/// What the fuzzy rules learned from this vehicle's full tanks, and whether
/// its trip estimates use them (#4660, ADR 0029). Status only: the proof
/// decides, not a switch.
class FuzzyTripRulesTile extends ConsumerWidget {
  const FuzzyTripRulesTile({super.key, required this.vehicleId});

  final String vehicleId;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l = AppLocalizations.of(context);
    final vehicle = ref
        .watch(vehicleProfileListProvider)
        .where((v) => v.id == vehicleId)
        .firstOrNull;
    if (vehicle == null) return const SizedBox.shrink();
    final rules = vehicle.fuzzyTripRules;
    final active = rules.values.any((r) => r.active);
    return ListTile(
      key: const Key('fuzzyTripRulesTile'),
      contentPadding: EdgeInsets.zero,
      leading: Icon(active ? Icons.auto_graph : Icons.hourglass_empty),
      title: Text(l.fuzzyTripRulesTitle),
      subtitle: Text(
        rules.isEmpty
            ? l.fuzzyTripRulesWaiting
            : [
                for (final e in rules.entries)
                  e.key == kAnyFuelRulesKey
                      ? _status(l, e.value)
                      : '${e.key.toUpperCase()}: ${_status(l, e.value)}',
              ].join('\n'),
      ),
    );
  }

  static String _status(AppLocalizations l, FuzzyTripRules r) {
    final rules = r.rulesErrorPct, gain = r.gainErrorPct;
    if (rules == null ||
        gain == null ||
        r.testedTanks < FuzzyRuleFitter.minTestedTanks) {
      return l.fuzzyTripRulesLearning(
          r.testedTanks, FuzzyRuleFitter.minTestedTanks);
    }
    final shown = UnitFormatter.formatDecimal(rules);
    final today = UnitFormatter.formatDecimal(gain);
    return r.active
        ? l.fuzzyTripRulesActive(r.testedTanks, shown, today)
        : l.fuzzyTripRulesNotBetter(r.testedTanks, shown, today);
  }
}
