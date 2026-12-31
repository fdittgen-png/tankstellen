// Copyright (c) 2026 Florian DITTGEN
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:mocktail/mocktail.dart';
import 'package:tankstellen/core/domain/fuel_type.dart';
import 'package:tankstellen/core/domain/search_params.dart';
import 'package:tankstellen/core/domain/station.dart';
import 'package:tankstellen/core/location/geolocator_wrapper.dart';
import 'package:tankstellen/core/location/user_position_provider.dart';
import 'package:tankstellen/core/services/geocoding_chain.dart';
import 'package:tankstellen/core/services/service_providers.dart';
import 'package:tankstellen/core/services/service_result.dart';
import 'package:tankstellen/core/storage/hive_storage.dart';
import 'package:tankstellen/core/time/app_clock.dart';
import 'package:tankstellen/features/search/providers/search_provider.dart';

import '../../../fakes/fake_hive_storage.dart';
import '../../../helpers/silence_error_logger.dart';
import '../../../mocks/mocks.dart';

class _MockGeocoding extends Mock implements GeocodingChain {}

class _NoPosition extends UserPosition {
  @override
  UserPositionData? build() => null;
}

final _now = DateTime(2026, 6, 1, 12);

Position _at(double lat, {Duration age = Duration.zero}) => Position(
      latitude: lat,
      longitude: 2.35,
      timestamp: _now.subtract(age),
      accuracy: 20,
      altitude: 0,
      altitudeAccuracy: 0,
      heading: 0,
      headingAccuracy: 0,
      speed: 0,
      speedAccuracy: 0,
    );

/// A phone that knows [last] at once and takes until [fix] for a fresh fix.
class _SlowFix extends GeolocatorWrapper {
  _SlowFix({this.last, this.permission = LocationPermission.whileInUse});

  final Position? last;
  LocationPermission permission;
  final fix = Completer<Position>();

  @override
  Future<bool> isLocationServiceEnabled() async => true;
  @override
  Future<LocationPermission> checkPermission() async => permission;
  @override
  Future<LocationPermission> requestPermission() async =>
      permission = LocationPermission.whileInUse;
  @override
  Future<Position?> getLastKnownPosition() async => last;
  @override
  Future<Position> getCurrentPosition({LocationSettings? locationSettings}) =>
      fix.future;
}

Station _station(String id) => Station(
      id: id,
      name: id,
      brand: 'JET',
      street: '',
      postCode: '75001',
      place: 'Paris',
      lat: 48.85,
      lng: 2.35,
      isOpen: true,
      e10: 1.7,
    );

void main() {
  silenceErrorLoggerSpool();
  setUpAll(() => registerFallbackValue(
      const SearchParams(lat: 0, lng: 0, radiusKm: 1)));

  late MockStationService stations;
  late List<double> searchedLats;

  /// Each search answers with one station named after its latitude.
  ProviderContainer launch(_SlowFix phone) {
    stations = MockStationService();
    searchedLats = [];
    when(() => stations.searchStations(any(),
        cancelToken: any(named: 'cancelToken'))).thenAnswer((call) async {
      final lat = (call.positionalArguments.first as SearchParams).lat;
      searchedLats.add(lat);
      return ServiceResult(
        data: [_station('at-$lat')],
        source: ServiceSource.prixCarburantsApi,
        fetchedAt: _now,
      );
    });
    final geocoding = _MockGeocoding();
    when(() => geocoding.coordinatesToAddress(any(), any(),
        cancelToken: any(named: 'cancelToken'))).thenThrow(Exception('none'));
    final container = ProviderContainer(overrides: [
      appClockProvider.overrideWithValue(FixedClock(_now)),
      hiveStorageProvider.overrideWithValue(FakeHiveStorage()),
      stationServiceProvider.overrideWithValue(stations),
      geocodingChainProvider.overrideWithValue(geocoding),
      geolocatorWrapperProvider.overrideWithValue(phone),
      userPositionProvider.overrideWith(_NoPosition.new),
    ]);
    addTearDown(container.dispose);
    container.listen(searchStateProvider, (_, _) {});
    return container;
  }

  Future<void> settle() async {
    for (var i = 0; i < 30; i++) {
      await Future<void>.delayed(Duration.zero);
    }
  }

  List<String> shown(ProviderContainer c) =>
      [...?c.read(searchStateProvider).value?.data.map((i) => i.id)];

  Future<void> search(ProviderContainer c) => c
      .read(searchStateProvider.notifier)
      .searchByGps(fuelType: FuelType.e10, radiusKm: 10);

  test('stations around the phone\'s known position show while the fix is '
      'pending, and the fix replaces them', () async {
    final phone = _SlowFix(last: _at(48.8, age: const Duration(minutes: 5)));
    final c = launch(phone);
    final done = search(c);
    await settle();
    expect(shown(c), ['at-48.8']);
    expect(c.read(userPositionProvider), isNull,
        reason: 'a last known position is not stored as a GPS fix');

    phone.fix.complete(_at(48.9));
    await done;
    expect(shown(c), ['at-48.9']);
    expect(searchedLats, [48.8, 48.9]);
  });

  test('a position older than the preview window is not used', () async {
    final phone = _SlowFix(last: _at(48.8, age: const Duration(minutes: 31)));
    final c = launch(phone);
    final done = search(c);
    await settle();
    expect(c.read(searchStateProvider).isLoading, isTrue);
    phone.fix.complete(_at(48.9));
    await done;
    expect(searchedLats, [48.9]);
  });

  test('without a granted permission only the fix path asks', () async {
    final phone =
        _SlowFix(last: _at(48.8), permission: LocationPermission.denied);
    final c = launch(phone);
    final done = search(c);
    phone.fix.complete(_at(48.9));
    await done;
    expect(searchedLats, [48.9]);
  });

  test('a preview that answers after the fix never replaces its result',
      () async {
    final phone = _SlowFix(last: _at(48.8));
    final c = launch(phone);
    final slowPreview = Completer<void>();
    when(() => stations.searchStations(any(),
        cancelToken: any(named: 'cancelToken'))).thenAnswer((call) async {
      final lat = (call.positionalArguments.first as SearchParams).lat;
      if (lat == 48.8) await slowPreview.future;
      return ServiceResult(
        data: [_station('at-$lat')],
        source: ServiceSource.prixCarburantsApi,
        fetchedAt: _now,
      );
    });
    final done = search(c);
    await settle();
    phone.fix.complete(_at(48.9));
    await done;
    slowPreview.complete();
    await settle();
    expect(shown(c), ['at-48.9']);
  });

  test('a failed preview leaves the search from the fix alone', () async {
    final phone = _SlowFix(last: _at(48.8));
    final c = launch(phone);
    when(() => stations.searchStations(any(),
        cancelToken: any(named: 'cancelToken'))).thenAnswer((call) async {
      final lat = (call.positionalArguments.first as SearchParams).lat;
      if (lat == 48.8) throw Exception('offline');
      return ServiceResult(
        data: [_station('at-$lat')],
        source: ServiceSource.prixCarburantsApi,
        fetchedAt: _now,
      );
    });
    final done = search(c);
    await settle();
    expect(c.read(searchStateProvider).isLoading, isTrue);
    phone.fix.complete(_at(48.9));
    await done;
    expect(shown(c), ['at-48.9']);
  });
}
