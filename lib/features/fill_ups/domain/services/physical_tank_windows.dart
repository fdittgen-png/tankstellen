// Copyright (c) 2026 Florian DITTGEN
// SPDX-License-Identifier: AGPL-3.0-or-later

import '../../../../core/domain/fuel_type.dart';
import '../../../../core/domain/fuel/fuel_quantity_unit.dart';
import '../entities/fill_up.dart';

// Existing report/reference plausibility guards, now shared (#4469).
const _minDistanceKm = 3.0;
const _maxDistanceKm = 3000.0;
const _minConsumption = 1.0;
const _maxConsumption = 35.0;

/// Why an interval cannot serve as pump-measured consumption (#4469).
enum PhysicalWindowRejection {
  missingFullAnchor,
  invalidQuantity,
  invalidOdometer,
  ambiguousFills,
  unsupportedTankCombination,
  implausibleConsumption,
}

/// One qualified physical interval. Corrections remain available for
/// accounting, but never enter [liters] or establish a boundary.
class PhysicalTankWindow {
  const PhysicalTankWindow(
    this.opening,
    this.closing,
    this.fills,
    this.distanceKm,
    this.liters,
  );

  final FillUp opening;
  final FillUp closing;
  final List<FillUp> fills;
  final double distanceKm;
  final double liters;
  double get lPer100Km => liters / distanceKm * 100;
}

/// Qualified windows, unfinished records and reasons evidence was withheld.
class PhysicalTankWindows {
  const PhysicalTankWindows(this.closed, this.pending, this.rejections);
  final List<PhysicalTankWindow> closed;
  final List<FillUp> pending;
  final Set<PhysicalWindowRejection> rejections;
}

/// A deterministic event order shared with accounting consumers.
///
/// Fills logged for one picked day share a timestamp. The odometer then
/// orders them, and at one stop the partial precedes the full tank.
int comparePhysicalFills(FillUp a, FillUp b) {
  final date = a.date.compareTo(b.date);
  if (date != 0) return date;
  final odometer = _odometerSortKey(a).compareTo(_odometerSortKey(b));
  if (odometer != 0) return odometer;
  if (a.isFullTank != b.isFullTank) return a.isFullTank ? 1 : -1;
  return a.id.compareTo(b.id);
}

double _odometerSortKey(FillUp f) =>
    hasOdometerReading(f) ? f.odometerKm : double.negativeInfinity;

/// Zero and below mean "not captured", as in the entry form (#4469).
bool hasOdometerReading(FillUp f) => f.odometerKm.isFinite && f.odometerKm > 0;

/// Longest pause between two purchases that still count as one stop.
const _sameStopWindow = Duration(hours: 12);

/// Two purchases with no driving between them, such as E85 followed by E10
/// at the next pump. A repeated reading much later is a typo, not a stop.
/// The calendar day counts too: a picked day is stored as midnight, while a
/// fill logged on the spot keeps its time.
bool isSameFuelStop(FillUp a, FillUp b) =>
    hasOdometerReading(a) &&
    a.odometerKm == b.odometerKm &&
    (a.date.difference(b.date).abs() <= _sameStopWindow ||
        _isSameLocalDay(a.date.toLocal(), b.date.toLocal()));

bool _isSameLocalDay(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

/// The full tank that opens the window ending at [closing], or null when
/// none is known. It needs an odometer reading, and an earlier purchase at
/// the closing stop itself is no boundary. Trip linking and reconciliation
/// use this so their window matches [physicalTankWindows]. It can share the
/// closing timestamp; no trip can be assigned between those two fills.
FillUp? openingFullTankFor(FillUp closing, Iterable<FillUp> fills) {
  FillUp? opening;
  for (final f in fills) {
    if (f.vehicleId != closing.vehicleId ||
        f.id == closing.id ||
        f.isCorrection ||
        !f.isFullTank ||
        !hasOdometerReading(f) ||
        comparePhysicalFills(f, closing) >= 0 ||
        isSameFuelStop(f, closing)) {
      continue;
    }
    if (opening == null || comparePhysicalFills(f, opening) > 0) opening = f;
  }
  return opening;
}

/// Reconstruct the existing full-to-full reference once for all consumers.
/// Histories with different vehicle identities are never joined. Identical
/// reimported IDs count once; conflicting copies are explicitly unqualified.
/// Same-family petrol blends remain valid aggregate measurements.
PhysicalTankWindows physicalTankWindows(
  Iterable<FillUp> fills, {
  bool liquidOnly = true,
}) {
  final unique = <String, FillUp>{};
  final rejected = <PhysicalWindowRejection>{};
  for (final f in fills) {
    final old = unique[f.id];
    if (old != null && old != f) {
      rejected.add(PhysicalWindowRejection.ambiguousFills);
    }
    unique[f.id] = f;
  }
  if (rejected.isNotEmpty) {
    return PhysicalTankWindows(const [], const [], rejected);
  }
  // Existing single-vehicle histories include legacy unassigned fills.
  // Never credit such an entry to several explicitly identified cars.
  final vehicles = unique.values.map((f) => f.vehicleId).nonNulls.toSet();
  final legacyVehicle = vehicles.length == 1 ? vehicles.single : null;
  final groups = <String?, List<FillUp>>{};
  for (final f in unique.values) {
    (groups[f.vehicleId ?? legacyVehicle] ??= []).add(f);
  }
  final closed = <PhysicalTankWindow>[];
  final pending = <FillUp>[];
  for (final group in groups.values) {
    group.sort(comparePhysicalFills);
    _walk(group, closed, pending, rejected, liquidOnly);
  }
  closed.sort((a, b) => comparePhysicalFills(a.closing, b.closing));
  pending.sort(comparePhysicalFills);
  return PhysicalTankWindows(closed, pending, rejected);
}

void _walk(
  List<FillUp> sorted,
  List<PhysicalTankWindow> closed,
  List<FillUp> pending,
  Set<PhysicalWindowRejection> rejected,
  bool liquidOnly,
) {
  FillUp? opening;
  final inside = <FillUp>[];
  // Fills at one instant are ordered by odometer. Without a reading their
  // order is unknown, and a partial could land on either side of a close.
  // Match compareTo/isAfter by instant, including mixed UTC/local values.
  final byInstant = <int, List<FillUp>>{};
  for (final f in sorted.where((f) => !f.isCorrection)) {
    (byInstant[f.date.microsecondsSinceEpoch] ??= []).add(f);
  }
  bool isAmbiguous(FillUp f) {
    final peers = byInstant[f.date.microsecondsSinceEpoch]!;
    return peers.length > 1 && !peers.every(hasOdometerReading);
  }

  final countedAtStop = <String>{};
  for (var i = 0; i < sorted.length; i++) {
    final fill = sorted[i];
    if (countedAtStop.contains(fill.id)) continue;
    final isPhysicalFull = !fill.isCorrection && fill.isFullTank;
    // The tank was not full yet if the same stop fills it again.
    final isToppedUp =
        isPhysicalFull &&
        sorted
            .skip(i + 1)
            .any(
              (f) =>
                  !f.isCorrection && f.isFullTank && isSameFuelStop(fill, f),
            );
    final isBoundary =
        isPhysicalFull && !isToppedUp && hasOdometerReading(fill);
    if (isPhysicalFull && !hasOdometerReading(fill)) {
      rejected.add(PhysicalWindowRejection.invalidOdometer);
    }
    if (isBoundary) {
      // A partial bought after the full tank at the same stop still belongs
      // to the distance already driven.
      for (final f in sorted.skip(i + 1)) {
        if (f.isCorrection || !isSameFuelStop(f, fill)) continue;
        countedAtStop.add(f.id);
        inside.add(f);
      }
    }
    if (opening == null) {
      if (isBoundary) {
        opening = fill;
        inside.clear();
      } else {
        inside.add(fill);
        if (!isToppedUp) {
          rejected.add(PhysicalWindowRejection.missingFullAnchor);
        }
      }
      continue;
    }
    inside.add(fill);
    if (!isBoundary) continue;
    final physical = [opening, ...inside.where((f) => !f.isCorrection)];
    final reason = physical.any(isAmbiguous)
        ? PhysicalWindowRejection.ambiguousFills
        : _rejection(physical, liquidOnly);
    if (reason == null) {
      closed.add(
        PhysicalTankWindow(
          opening,
          fill,
          List.unmodifiable(inside),
          fill.odometerKm - opening.odometerKm,
          inside
              .where((f) => !f.isCorrection)
              .fold(0.0, (n, f) => n + f.liters),
        ),
      );
    } else {
      rejected.add(reason);
    }
    opening = fill;
    inside.clear();
  }
  pending.addAll(inside);
}

PhysicalWindowRejection? _rejection(List<FillUp> physical, bool liquidOnly) {
  // The opening tank's own purchase was not burned in this window.
  final added = physical.skip(1);
  if (added.any((f) => !f.liters.isFinite || f.liters <= 0)) {
    return PhysicalWindowRejection.invalidQuantity;
  }
  final family = fuelCompatibilityFamily(physical.first.fuelType);
  final liquid = FuelQuantityUnit.fromPriceUnit(
    physical.first.fuelType.unit,
  ).isLitreBased;
  if (physical.any(
    (f) =>
        f.fuelType == FuelType.all ||
        (liquidOnly && !liquid) ||
        fuelCompatibilityFamily(f.fuelType) != family,
  )) {
    return PhysicalWindowRejection.unsupportedTankCombination;
  }
  // Only the two boundary readings enter the distance. One in between may
  // be missing or repeated, but a reading that runs backwards means one of
  // them is wrong, and nothing says which.
  final readings = [
    for (final f in physical)
      if (hasOdometerReading(f)) f.odometerKm,
  ];
  for (var i = 1; i < readings.length; i++) {
    if (readings[i] < readings[i - 1]) {
      return PhysicalWindowRejection.invalidOdometer;
    }
  }
  final km = physical.last.odometerKm - physical.first.odometerKm;
  if (km <= 0) return PhysicalWindowRejection.invalidOdometer;
  final liters = added.fold(0.0, (n, f) => n + f.liters);
  final rate = liters / km * 100;
  // A full tank without a reading merges two tanks into one window.
  final tanks = 1 + added.where((f) => f.isFullTank && !hasOdometerReading(f)).length;
  if (!liters.isFinite ||
      !km.isFinite ||
      !rate.isFinite ||
      (liquid &&
          (km <= _minDistanceKm ||
              km > _maxDistanceKm * tanks ||
              rate < _minConsumption ||
              rate > _maxConsumption))) {
    return PhysicalWindowRejection.implausibleConsumption;
  }
  return null;
}
