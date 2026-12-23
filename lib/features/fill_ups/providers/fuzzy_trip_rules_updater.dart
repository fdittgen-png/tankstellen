// Copyright (c) 2026 Florian DITTGEN
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/foundation.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/logging/app_log.dart';
import '../../../core/logging/error_logger.dart';
import '../../../core/time/app_clock.dart';
import '../../trips/api.dart';
import '../../vehicle/api.dart';
import '../domain/entities/fill_up.dart';
import '../domain/services/fuzzy_tank_evidence.dart';

/// Relearn the vehicle's fuzzy trip rules after [closing] was saved
/// (ADR 0029). Only a real full tank teaches anything. Never throws: saving
/// a fill must not fail because a calibration did.
Future<void> updateFuzzyTripRules(
  Ref ref,
  FillUp closing,
  List<FillUp> allFills,
) async {
  final vehicleId = closing.vehicleId;
  if (vehicleId == null || !closing.isFullTank || closing.isCorrection) return;
  try {
    final repo = ref.read(vehicleProfileRepositoryProvider);
    final history = ref.read(tripHistoryRepositoryProvider);
    final vehicle = repo.getById(vehicleId);
    if (vehicle == null || history == null) return;
    final fills = [
      for (final f in allFills)
        if (f.vehicleId == vehicleId || f.vehicleId == null) f,
    ];
    final trips = <String, TripSummary>{
      for (final t in history.loadSummaries()) t.id: t.summary,
    };
    // Trips from before this feature: split their stored samples once.
    var added = false;
    for (final id in tripsMissingRegimeShares(
        vehicle: vehicle, fills: fills, trips: trips)) {
      final entry = await history.loadByIdAsync(id);
      if (entry == null) continue;
      final shares =
          await compute(fuzzyRegimeSharesOf, entry.samples) ?? const <double>[];
      trips[id] = trips[id]!.copyWith(regimeShares: shares);
      added = await history.saveRegimeShares(id, shares) || added;
    }
    // Read again: the awaits above let other calibrations write.
    final current = repo.getById(vehicleId);
    if (current == null) return;
    final rules =
        learnFuzzyTripRules(vehicle: current, fills: fills, trips: trips);
    if (!mapEquals(rules, current.fuzzyTripRules)) {
      await repo.save(current.copyWith(
        fuzzyTripRules: rules,
        updatedAt: ref.read(appClockProvider).now().toUtc(),
      ));
      if (ref.mounted) ref.invalidate(vehicleProfileListProvider);
    }
    if (added && ref.mounted) {
      ref.read(tripHistoryListProvider.notifier).refresh();
    }
  } catch (e, st) {
    log.error(e, st,
        layer: ErrorLayer.providers,
        context: const {'where': 'updateFuzzyTripRules'});
  }
}
