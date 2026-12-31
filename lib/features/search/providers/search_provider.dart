// Copyright (c) 2026 Florian DITTGEN
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';
import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart' show visibleForTesting;
import 'package:riverpod_annotation/riverpod_annotation.dart';
import '../../../core/error/exceptions.dart';
import '../../../core/feedback/in_app_review_service.dart';
import '../../../core/telemetry/collectors/app_state_collector.dart';
import '../../../core/location/user_position_provider.dart';
import '../../../core/services/service_providers.dart';
import '../../../core/services/service_result.dart';
import '../../../core/utils/geo_utils.dart';
import '../../widget/data/car_station_writer.dart';
import '../../../core/domain/search_params.dart';
import '../../../core/domain/fuel_type.dart';
import '../../../core/domain/search_result_item.dart';
import '../../../core/domain/station.dart';
// #727 — SearchState reads `searchLocationProvider` so we import
// filters_provider directly (re-exports don't surface symbols here).
import 'last_search_breadcrumb.dart';
import 'search_filters_provider.dart';
import 'launch_position_preview.dart';
import 'search_provider_orchestration.dart';
import 'search_result_helpers.dart';
import '../../../core/logging/run_scope.dart';

// #727 — re-export so `import 'search_provider.dart'` keeps resolving
// `SearchLocation`, `SelectedFuelType`, `SearchRadius`, `fuelStations`.
export 'search_filters_provider.dart';

part 'search_provider.g.dart';

/// Manages the station search lifecycle and exposes results as [AsyncValue].
///
/// Wraps every result in [ServiceResult] so the UI can display data source,
/// freshness age, and fallback information (e.g., "cache, 12 min ago").
/// Supports three search modes: [searchByGps], [searchByZipCode],
/// [searchByCoordinates]. All modes delegate to the country-appropriate
/// [StationService] via [stationServiceProvider] (fresh cache → API →
/// stale cache → error).
///
/// Pure helpers (result wrapping, distance recalc, postal-code
/// extraction, geocoding-error merging) live in
/// `search_result_helpers.dart`; orchestration helpers (EV dispatch,
/// fuel/radius resolution, error classification, GPS auto-update)
/// live in `search_provider_orchestration.dart`. This file keeps only
/// the public search entry points + state mutation.
@riverpod
class SearchState extends _$SearchState {
  CancelToken? _activeCancelToken;

  /// Replays the most recently issued search. `null` until the user has
  /// run at least one search. Used by [repeatLastSearch], which lets
  /// observers (e.g. MapScreen's app-resume handler, #1268) refresh
  /// stale data without knowing which search-by-X variant was invoked.
  /// A non-null `fuelType` replaces the replayed search's fuel — the
  /// fuel chip re-searches for the fuel just picked, not the old one.
  Future<void> Function(FuelType? fuelOverride)? _lastSearchReplay;

  /// Android Auto v1 (#2948) — mirrors each successful fuel search into the
  /// `car_search_json` SharedPreferences key the native car Search screen
  /// reads. Overridable so tests can assert the write without a platform
  /// channel; the headless-engine live bridge is the v2 rewrite (#2947).
  @visibleForTesting
  CarStationWriter carWriter = const CarStationWriter();

  /// #2948 — publish the just-fetched fuel stations to the Android Auto
  /// Search screen. EV searches are skipped (the car v1 surfaces fuel
  /// stations only). Never throws — [CarStationWriter] swallows write faults.
  void _publishCarSearch(List<Station> stations, FuelType fuel) {
    if (fuel == FuelType.electric) return;
    unawaited(carWriter.writeSearch(stations, fuel));
  }

  /// #3069 — a successful search that returned results is a genuine
  /// positive moment, so feed it to [InAppReviewService] (throttled there
  /// by a count threshold + 30-day cooldown). Fire-and-forget: the service
  /// never throws (it swallows even the libre build's missing-Play-Core
  /// fault), and we deliberately don't await it so it never blocks the UI
  /// from rendering the results. A genuinely empty result is NOT a positive
  /// moment, so [finalState] with no items is skipped.
  void _maybePromptReview(
    AsyncValue<ServiceResult<List<SearchResultItem>>> finalState,
  ) {
    if (finalState.value?.data.isNotEmpty != true) return;
    unawaited(ref.read(inAppReviewServiceProvider.notifier).recordPositiveSignal());
  }

  /// Cancel any in-flight search and create a fresh [CancelToken].
  CancelToken _newCancelToken() {
    final old = _activeCancelToken;
    final fresh = CancelToken();
    _activeCancelToken = fresh;
    old?.cancel('New search started');
    return fresh;
  }

  @override
  AsyncValue<ServiceResult<List<SearchResultItem>>> build() {
    // #1321 — when the provider is disposed mid-flight (e.g. user
    // navigates away while searchByGps is awaiting), cancel the active
    // HTTP request so we drop the in-flight DioException via cancel
    // rather than letting it bubble into a disposed `state =` write.
    ref.onDispose(() => _activeCancelToken?.cancel('Provider disposed'));
    return AsyncValue.data(ServiceResult(
      data: const [],
      source: ServiceSource.cache,
      fetchedAt: DateTime.now(),
    ));
  }

  /// Re-runs the most recent search (whichever entry point — GPS, ZIP,
  /// coordinates) with the same parameters. No-op if no search has run
  /// yet or one is already in flight.
  ///
  /// Used by [MapScreen] to refresh stale tile + price data when the
  /// app returns from background after >10 s (#1268). Returns the same
  /// future the underlying search returns, or a completed future when
  /// no replay is available.
  ///
  /// [fuelType] overrides the replayed search's fuel (the fuel chip).
  Future<void> repeatLastSearch({FuelType? fuelType}) async {
    final replay = _lastSearchReplay;
    if (replay == null) return;
    if (state.isLoading) return;
    await replay(fuelType);
  }

  /// #2320 — record an anonymised breadcrumb of the most recent search
  /// onto [AppStateCollector] so search-failure error traces carry the
  /// search context (which entry point, fuel, radius, sort). Deliberately
  /// PII-free: coordinates, ZIP codes and location labels are NEVER
  /// included — only the search *mode* and the non-identifying filter
  /// knobs. Nulls fall back to "default" (the value will be resolved from
  /// the active profile inside the search closure).
  void _recordLastSearch(
    String mode, {
    FuelType? fuelType,
    double? radiusKm,
    SortBy? sortBy,
  }) {
    AppStateCollector.updateLastSearch(lastSearchBreadcrumb(mode,
        fuelType: fuelType, radiusKm: radiusKm, sortBy: sortBy));
  }

  /// Wraps a search closure with standard loading state + error
  /// handling. Cancellations are silently dropped; every other
  /// exception flows into [AsyncValue.error] via [classifySearchError]
  /// so the UI can surface a fallback summary.
  ///
  /// #1321 — every post-await `state =` write is guarded by
  /// `ref.mounted` to avoid the "set state on disposed provider" crash
  /// when the user navigates away (e.g. /search → /trip-recording)
  /// while a search future is in flight.
  Future<void> _runSearch(
    Future<void> Function(CancelToken cancelToken) search,
  ) async {
    if (!ref.mounted) return;
    state = const AsyncValue.loading();
    final cancelToken = _newCancelToken();
    try {
      await RunScope.run('search', () => search(cancelToken)); // #3980 runId
    } catch (e, st) {
      if (!ref.mounted) return;
      final classified = classifySearchError(e, st);
      if (classified != null) state = classified;
    }
  }

  /// Search for nearby stations using the device's current GPS position.
  /// Stores the position in [userPositionProvider] and delegates to
  /// [StationService.searchStations]. Missing params fall back to the
  /// active profile's defaults.
  /// Nothing waits on a step the result does not need (Epic #4498): an
  /// instant cached preview, fix reuse, and a non-blocking address label.
  Future<void> searchByGps({
    FuelType? fuelType,
    double? radiusKm,
    SortBy? sortBy,
  }) async {
    _lastSearchReplay = (fuelOverride) => searchByGps(
          fuelType: fuelOverride ?? fuelType,
          radiusKm: radiusKm,
          sortBy: sortBy,
        );
    _recordLastSearch('gps',
        fuelType: fuelType, radiusKm: radiusKm, sortBy: sortBy);
    await _runSearch((cancelToken) async {
      final resolved = resolveFuelAndRadius(ref, fuelType, radiusKm);
      final position = await fixWithPreview(ref,
          fuelType: resolved.fuelType, radiusKm: resolved.radiusKm,
          sortBy: sortBy ?? SortBy.price, cancelToken: cancelToken,
          publish: (p) => state = p);
      // Superseded while the fix resolved (fuel chip, refresh): drop it.
      if (!ref.mounted || cancelToken.isCancelled) return;
      // #2872 — defence-in-depth behind getCurrentPosition's own guard:
      // never persist a degenerate fix ((0,0)/(lat,0)) to
      // userPositionProvider — a poisoned user position would later seed a
      // route origin in the Gulf of Guinea. Surface the same "could not
      // determine your location" error (LocationException → errorLocation)
      // instead of storing it.
      if (!isUsableCoord(position.latitude, position.longitude)) {
        throw const LocationException(
          message: 'Degenerate GPS fix; refusing to search from null island.',
        );
      }
      ref.read(userPositionProvider.notifier).setFromGps(
            position.latitude, position.longitude,
          );

      // #1866 — EV runs concurrently ONLY for an EV-intent search; a
      // fuel search stays fuel-only (evFuture null → fuel-only feed).
      final evFuture = isEvSearch(resolved.fuelType)
          ? beginEvSearch(
              ref,
              lat: position.latitude,
              lng: position.longitude,
              radiusKm: resolved.radiusKm,
            )
          : null;

      // The address only labels the place; no source needs a postal code
      // for real coordinates (FR geo query is distance-ordered, #2966).
      labelSearchLocation(
          ref, position.latitude, position.longitude, cancelToken);

      final params = SearchParams(
        lat: position.latitude,
        lng: position.longitude,
        radiusKm: resolved.radiusKm,
        fuelType: resolved.fuelType,
        sortBy: sortBy ?? SortBy.price,
      );
      // #3618 — SWR: the last stations for this cell paint immediately;
      // the network result then replaces them in place.
      final result = await searchWithSwrPreview(
        ref,
        params,
        isFuelSearch: evFuture == null,
        cancelToken: cancelToken,
        publishPreview: (preview) => state = preview,
      );
      if (!ref.mounted || cancelToken.isCancelled) return;
      publishTravelOrigin(ref, params);
      _publishCarSearch(result.data, resolved.fuelType);
      final finalState = await finalizeUnifiedResult(ref, result, evFuture);
      if (!ref.mounted) return;
      state = finalState;
      _maybePromptReview(finalState);
    });
  }

  /// Search for stations near a postal code. Geocodes [zipCode] via
  /// [GeocodingChain], reverse-geocodes for a city label, delegates to
  /// the station service, recalculates distances from the user's
  /// known GPS position, and merges geocoding errors/staleness into
  /// the final [ServiceResult].
  Future<void> searchByZipCode({
    required String zipCode,
    FuelType? fuelType,
    double? radiusKm,
    SortBy? sortBy,
  }) async {
    _lastSearchReplay = (fuelOverride) => searchByZipCode(
          zipCode: zipCode,
          fuelType: fuelOverride ?? fuelType,
          radiusKm: radiusKm,
          sortBy: sortBy,
        );
    // #2320 — zipCode itself is omitted on purpose: it is a coarse
    // location identifier and must not leak into error traces.
    _recordLastSearch('zip',
        fuelType: fuelType, radiusKm: radiusKm, sortBy: sortBy);
    await _runSearch((cancelToken) async {
      // The fix only re-measures distances at the end: refresh it alongside
      // (`ignore` = handled until the await below, which still rethrows).
      final positionRefresh = autoUpdatePositionIfEnabled(ref)..ignore();
      final geocoding = ref.read(geocodingChainProvider);
      final coordsResult = await geocoding.zipCodeToCoordinates(
        zipCode, cancelToken: cancelToken,
      );
      if (!ref.mounted) return;

      final resolved = resolveFuelAndRadius(ref, fuelType, radiusKm);
      // #1866 — EV merges only for an EV-intent search.
      final evFuture = isEvSearch(resolved.fuelType)
          ? beginEvSearch(
              ref,
              lat: coordsResult.data.lat,
              lng: coordsResult.data.lng,
              radiusKm: resolved.radiusKm,
            )
          : null;

      final cityName = await tryReverseGeocode(
        geocoding, coordsResult.data.lat, coordsResult.data.lng,
        cancelToken: cancelToken,
      );
      if (!ref.mounted) return;

      final locationLabel = '$zipCode ${cityName ?? ''}'.trim();
      ref.read(searchLocationProvider.notifier).set(locationLabel);

      final params = SearchParams(
        lat: coordsResult.data.lat,
        lng: coordsResult.data.lng,
        radiusKm: resolved.radiusKm,
        fuelType: resolved.fuelType,
        sortBy: sortBy ?? SortBy.price,
        postalCode: zipCode,
        locationName: locationLabel,
      );
      final result = await ref
          .read(stationServiceProvider)
          .searchStations(params, cancelToken: cancelToken);
      await positionRefresh;
      if (!ref.mounted) return;

      final adjustedStations =
          distancesFromTravelOrigin(ref, result.data, params);
      _publishCarSearch(adjustedStations, resolved.fuelType);

      final fuelResult = mergeGeocodingIntoStationResult(
        stationResult: result,
        geocodingErrors: coordsResult.errors,
        geocodingIsStale: coordsResult.isStale,
        adjustedStations: adjustedStations,
      );
      final finalState = await finalizeUnifiedResult(ref, fuelResult, evFuture);
      if (!ref.mounted) return;
      state = finalState;
      _maybePromptReview(finalState);
    });
  }

  /// Search for stations at exact coordinates with an optional postal
  /// code. Used by the city-name flow (Nominatim already resolved
  /// coordinates) and map-tap searches. Recalculates distances from
  /// the user's known position, not the search center.
  Future<void> searchByCoordinates({
    required double lat,
    required double lng,
    String? postalCode,
    String? locationName,
    FuelType? fuelType,
    double? radiusKm,
  }) async {
    _lastSearchReplay = (fuelOverride) => searchByCoordinates(
          lat: lat,
          lng: lng,
          postalCode: postalCode,
          locationName: locationName,
          fuelType: fuelOverride ?? fuelType,
          radiusKm: radiusKm,
        );
    // #2320 — lat/lng/postalCode/locationName are all location PII and
    // are intentionally excluded from the breadcrumb.
    _recordLastSearch('coordinates', fuelType: fuelType, radiusKm: radiusKm);
    await _runSearch((cancelToken) async {
      final positionRefresh = autoUpdatePositionIfEnabled(ref)..ignore();
      if (locationName != null) {
        ref.read(searchLocationProvider.notifier).set(locationName);
      }

      final resolved = resolveFuelAndRadius(ref, fuelType, radiusKm);
      // #1866 — EV merges only for an EV-intent search.
      final evFuture = isEvSearch(resolved.fuelType)
          ? beginEvSearch(
              ref,
              lat: lat,
              lng: lng,
              radiusKm: resolved.radiusKm,
            )
          : null;

      final params = SearchParams(
        lat: lat,
        lng: lng,
        radiusKm: resolved.radiusKm,
        fuelType: resolved.fuelType,
        postalCode: postalCode,
        locationName: locationName,
      );
      final result = await ref
          .read(stationServiceProvider)
          .searchStations(params, cancelToken: cancelToken);
      await positionRefresh;
      if (!ref.mounted) return;
      final adjustedStations =
          distancesFromTravelOrigin(ref, result.data, params);
      _publishCarSearch(adjustedStations, resolved.fuelType);

      final fuelResult = withStations(result, adjustedStations);
      final finalState = await finalizeUnifiedResult(ref, fuelResult, evFuture);
      if (!ref.mounted) return;
      state = finalState;
      _maybePromptReview(finalState);
    });
  }
}
