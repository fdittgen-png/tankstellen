// Copyright (c) 2026 Florian DITTGEN
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:hive/hive.dart';
import 'package:tankstellen/core/cache/cache_eviction_policy.dart';
import 'package:tankstellen/core/cache/cache_evictor.dart';
import 'package:tankstellen/core/services/service_result.dart';
import 'package:tankstellen/core/storage/hive_boxes.dart';
import 'package:tankstellen/core/storage/hive_storage.dart';
import 'package:tankstellen/core/time/app_clock.dart';

import '../../helpers/hive_temp_dir.dart';

final _now = DateTime.utc(2026, 12, 23, 12);

Future<int> _evict(HiveStorage storage) =>
    CacheEvictor(storage, clock: FixedClock(_now))
        .evictBounded(const CacheEvictionPolicy());

/// `HiveStorage` whose payload-copying read is off limits.
class _NoCopyStorage extends HiveStorage {
  @override
  Map<String, dynamic>? getCachedData(String key, {Duration? maxAge}) =>
      throw StateError('eviction copied the payload of $key');
}

/// Eviction against the real Hive store. The pass rules themselves are
/// covered with fakes in cache_manager_test.dart.
void main() {
  late Directory dir;
  late Box<dynamic> box;

  setUp(() async {
    dir = Directory.systemTemp.createTempSync('cache_evictor_');
    Hive.init(dir.path);
    box = await Hive.openBox<dynamic>(HiveBoxes.cache);
  });
  tearDown(() => closeHiveAndDeleteTemp(dir));

  Map<String, Object> entry({required Duration age, int bytes = 10}) => {
        'timestamp': 0,
        'data': {
          'payload': {'stations': <Object>[]},
          'storedAt':
              _now.subtract(age).millisecondsSinceEpoch,
          'source': ServiceSource.cache.name,
          'ttlMs': const Duration(minutes: 5).inMilliseconds,
          'bytes': bytes,
        },
      };

  test('decides from metadata, without copying a single payload', () async {
    await box.put('geo:expired', entry(age: const Duration(hours: 1)));
    await box.put('geo:fresh', entry(age: Duration.zero));

    expect(await _evict(_NoCopyStorage()), 1);
    expect(box.keys, ['geo:fresh']);
  });

  test('the default ceiling drops the oldest searches and keeps the rest',
      () async {
    const mb = 1024 * 1024;
    await box.put('search:old', entry(age: const Duration(days: 9), bytes: 2 * mb));
    await box.put('search:mid', entry(age: const Duration(days: 2), bytes: mb));
    await box.put('search:new', entry(age: Duration.zero, bytes: mb));
    // User data sharing the box: not a cache envelope, never a candidate.
    await box.put('itineraries', [
      {'id': 'saved-trip'},
    ]);

    expect(await _evict(HiveStorage()), 1);
    expect(box.keys,
        unorderedEquals(['search:mid', 'search:new', 'itineraries']));
    expect(HiveStorage().getItineraries().single['id'], 'saved-trip');
  });
}
