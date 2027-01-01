// Copyright (c) 2026 Florian DITTGEN
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';

import 'package:dio/dio.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/cache/cache_manager.dart';
import '../../../core/country/country_provider.dart';
import '../../../core/domain/fuel_type.dart';
import '../../../core/domain/search_params.dart';
import '../../../core/domain/search_result_item.dart';
import '../../../core/error/guarded.dart';
import '../../../core/location/location_service.dart';
import '../../../core/location/user_position_provider.dart';
import '../../../core/logging/error_logger.dart';
import '../../../core/perf/startup_timer.dart';
import '../../../core/services/service_result.dart';
import '../../../core/services/station_search_peek.dart';
import '../../../core/time/app_clock.dart';
import '../../../core/utils/geo_utils.dart';
import 'search_provider_orchestration.dart';
import 'search_result_helpers.dart';

/// How the GPS search shows a result: what a launch paints while it is still
/// waiting for the location fix goes through the same callback as the rest.
typedef PublishSearch = void Function(
    AsyncValue<ServiceResult<List<SearchResultItem>>>);

/// A GPS fix at most this old is reused by the next GPS search instead
/// of asking the OS again — Refresh used to take two fixes back to back.
const kRecentFixReuseAge = Duration(seconds: 30);

/// The persisted GPS position seeds the instant launch preview only while
/// it is this recent, so a reopened app never paints another town. The
/// phone's own last known position follows the same rule.
const kLastPositionPreviewMaxAge = Duration(minutes: 30);

/// The persisted GPS position, when it came from a fix and is usable.
UserPositionData? _persistedFix(Ref ref, Duration maxAge) {
  final last = ref.read(userPositionProvider);
  if (last == null || last.source != 'GPS') return null;
  if (!isUsableCoord(last.lat, last.lng)) return null;
  final age = ref.read(appClockProvider).now().difference(last.updatedAt);
  return age <= maxAge ? last : null;
}

/// The position a GPS search runs from: the fix taken in the last
/// [kRecentFixReuseAge], or a fresh one from [LocationService].
///
/// A fresh fix can take many seconds (indoors, or after the phone was idle
/// for a while), and until it lands there is nothing to show. So while it is
/// pending, stations are published through [publish] from a position that is
/// already known: ours ([publishLastPositionPreview]), else the phone's
/// ([_previewFromPhonePosition]). The caller's search from the returned fix
/// then replaces them in place.
Future<({double latitude, double longitude})> fixWithPreview(
  Ref ref, {
  required FuelType fuelType,
  required double radiusKm,
  required SortBy sortBy,
  required CancelToken cancelToken,
  required PublishSearch publish,
}) async {
  final previewed = publishLastPositionPreview(ref,
      fuelType: fuelType, radiusKm: radiusKm, sortBy: sortBy, publish: publish);
  final recent = _persistedFix(ref, kRecentFixReuseAge);
  if (recent != null) return (latitude: recent.lat, longitude: recent.lng);

  var waiting = true;
  final timer = StartupTimer.instance;
  final startMs = timer.hasStarted ? timer.elapsedMsNow() : null;
  final fix = ref.read(locationServiceProvider).getCurrentPosition();
  if (!previewed && !isEvSearch(fuelType)) {
    unawaited(_previewFromPhonePosition(ref,
        fuelType: fuelType,
        radiusKm: radiusKm,
        sortBy: sortBy,
        cancelToken: cancelToken,
        publish: publish,
        stillWaiting: () =>
            waiting && ref.mounted && !cancelToken.isCancelled));
  }
  try {
    final p = await fix;
    return (latitude: p.latitude, longitude: p.longitude);
  } finally {
    waiting = false;
    if (startMs != null) _traceFirstFix(timer, startMs);
  }
}

/// Puts the launch's first wait for a fix on the startup trace, next to the
/// time-to-useful-map number it often explains.
void _traceFirstFix(StartupTimer timer, int startMs) {
  if (timer.spans.any((s) => s.name == kLocationFixSpan)) return;
  timer.addSpan(kLocationFixSpan,
      startMs: startMs, endMs: timer.elapsedMsNow());
}

const kLocationFixSpan = 'location_fix';

/// Searches around the phone's last known position while the fresh fix is
/// still pending. Best effort: a failure leaves the loading state alone,
/// because the search from the real fix reports its own errors.
Future<void> _previewFromPhonePosition(
  Ref ref, {
  required FuelType fuelType,
  required double radiusKm,
  required SortBy sortBy,
  required CancelToken cancelToken,
  required PublishSearch publish,
  required bool Function() stillWaiting,
}) async {
  try {
    final last =
        await ref.read(locationServiceProvider).getLastKnownPosition();
    if (last == null || !stillWaiting()) return;
    final age = ref.read(appClockProvider).now().difference(last.timestamp);
    if (age > kLastPositionPreviewMaxAge) return;
    final result = await searchWithSwrPreview(
      ref,
      SearchParams(
        lat: last.latitude,
        lng: last.longitude,
        radiusKm: radiusKm,
        fuelType: fuelType,
        sortBy: sortBy,
      ),
      isFuelSearch: true,
      cancelToken: cancelToken,
      publishPreview: (p) {
        if (stillWaiting()) publish(p);
      },
    );
    if (!stillWaiting() || result.data.isEmpty) return;
    publish(AsyncValue.data(wrapFuelResultAsSearchItems(result)));
  } catch (e, st) {
    if (cancelToken.isCancelled) return;
    logFailure(e, st,
        where: 'launch preview from the last known position',
        layer: ErrorLayer.providers);
  }
}

/// Instant paint for a GPS search: the cached stations of the last GPS
/// search cell (#3618 preview semantics — any age, honest freshness
/// banner), published BEFORE the fix resolves. The network result then
/// replaces it in place. No-op without a recent persisted fix or cache.
/// EV searches skip it: their feed comes from a different service.
/// Returns whether anything was published.
bool publishLastPositionPreview(
  Ref ref, {
  required FuelType fuelType,
  required double radiusKm,
  required SortBy sortBy,
  required PublishSearch publish,
}) {
  if (isEvSearch(fuelType)) return false;
  final last = _persistedFix(ref, kLastPositionPreviewMaxAge);
  if (last == null) return false;
  final cached = peekCachedStationSearch(
    cache: ref.read(cacheManagerProvider),
    countryCode: ref.read(activeCountryProvider).code,
    params: SearchParams(
      lat: last.lat,
      lng: last.lng,
      radiusKm: radiusKm,
      fuelType: fuelType,
      sortBy: sortBy,
    ),
  );
  if (cached == null) return false;
  publish(AsyncValue.data(wrapFuelResultAsSearchItems(cached)));
  return true;
}
