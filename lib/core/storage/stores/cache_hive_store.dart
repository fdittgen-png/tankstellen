// Copyright (c) 2026 Florian DITTGEN
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';
import 'dart:io';

import 'package:hive_flutter/hive_flutter.dart';
import 'package:flutter/foundation.dart';

import '../../data/async_cache_storage.dart';
import '../../data/cache_maintenance_storage.dart';
import '../../data/storage_repository.dart';
import '../../logging/error_logger.dart';
import '../hive_boxes.dart';
import '../hive_map_coercion.dart';
import '../hive_cache_recovery.dart';
import '../hive_space_reclaim.dart';

/// Hive-backed implementation of [CacheStorage] and [ItineraryStorage].
///
/// Manages the API response cache and itinerary storage.
/// The [CacheManager] wraps this for TTL and metadata envelopes.
///
/// #2670 — every box access goes through [_boxOrNull], which returns null
/// when the `cache` box isn't open instead of throwing. A background scan
/// running in the foreground isolate can close the shared `cache` handle
/// mid-flight (`closeIsolateBoxes`); without this guard the next routine
/// `StationServiceChain` cache read threw `FileSystemException: File closed`
/// (43× in field). A closed box now degrades to a clean cache miss / no-op,
/// matching the other Hive stores (`RadiusAlertStore`, `PriceSnapshotStore`,
/// `VelocityAlertCooldown`). The root close-site is fixed in
/// [HiveBoxes.closeIsolateBoxes]; this is the belt-and-braces reader guard.
class CacheHiveStore
    implements AsyncCacheStorage, CacheMaintenanceStorage, ItineraryStorage {
  /// Recovery hook — [HiveCacheRecovery.recover] in production, a fake in
  /// tests (the dead-handle state can't be produced via Hive's public API).
  /// [boxName] selects which Hive box backs this store. Defaults to the
  /// network-response [HiveBoxes.cache]; #4110 added a second instance on
  /// [HiveBoxes.datasets] so the multi-MB national datasets are not
  /// deserialized inside `hive_init` on every cold start.
  CacheHiveStore({
    String boxName = HiveBoxes.cache,
    this.beforeAccess,
    @visibleForTesting Future<bool> Function()? recover,
  })  : _boxName = boxName,
        _recover =
            recover ?? (() => HiveCacheRecovery.recover(boxName: boxName));

  final String _boxName;
  final Future<void> Function()? beforeAccess;

  final Future<bool> Function() _recover;

  /// #3689 — write-path self-heal. A box whose FILE handle died (foreign
  /// compaction, #3689) still passes [_boxOrNull] (`isBoxOpen` is registry
  /// state) but throws `FileSystemException: File closed` on every write.
  /// Recover the box once and retry; on a second failure rethrow so the
  /// caller's storage-layer logging ([CacheManager.put]'s catch) records it.
  /// Public-for-testing: the dead-handle throw can't be produced through
  /// Hive's public API, so tests drive [op] directly with a throwing fake.
  @visibleForTesting
  Future<void> writeWithRecovery(
      Future<void> Function(Box<dynamic> box) op) async {
    await beforeAccess?.call();
    final box = _boxOrNull();
    if (box == null) return;
    try {
      await op(box);
    } on FileSystemException {
      if (!await _recover()) rethrow;
      final reopened = _boxOrNull();
      if (reopened == null) return;
      await op(reopened);
    }
  }

  Box<dynamic>? _boxOrNull() {
    try {
      if (!Hive.isBoxOpen(_boxName)) return null;
      return Hive.box(_boxName);
    } catch (e, st) {
      unawaited(errorLogger.log(ErrorLayer.storage, e, st,
          context: const {'where': 'CacheHiveStore: cache box unavailable'}));
      return null;
    }
  }

  // Cache
  @override
  Future<void> cacheData(String key, dynamic data) =>
      writeWithRecovery((box) => box.put(key, {
            'data': data,
            'timestamp': DateTime.now().millisecondsSinceEpoch,
          }));

  @override
  Map<String, dynamic>? getCachedData(String key, {Duration? maxAge}) {
    final box = _boxOrNull();
    if (box == null) return null;
    final cached = box.get(key);
    if (cached == null) return null;

    final map = toStringDynamicMap(cached);
    if (map == null) return null;

    if (maxAge != null) {
      final timestamp = map['timestamp'] as int?;
      if (timestamp != null) {
        final age = DateTime.now().millisecondsSinceEpoch - timestamp;
        if (age > maxAge.inMilliseconds) return null;
      }
    }
    final data = map['data'];
    if (data is Map) return toStringDynamicMap(data);
    return null;
  }

  @override
  Future<Map<String, dynamic>?> getCachedDataAsync(String key) async {
    await beforeAccess?.call();
    final raw = _boxOrNull()?.get(key);
    // Hive's nested maps must be normalized before model decoding. Doing
    // that here synchronously defeats PersistentDataset's compute boundary.
    return compute(_cachedPayload, raw);
  }

  static Map<String, dynamic>? _cachedPayload(dynamic raw) {
    if (raw is! Map) return null;
    return toStringDynamicMap(raw['data']);
  }

  @override
  Future<void> clearCache() => writeWithRecovery((box) => box.clear());

  @override
  Iterable<dynamic> get cacheKeys => _boxOrNull()?.keys ?? const [];

  @override
  Future<void> deleteCacheEntry(String key) =>
      writeWithRecovery((box) => box.delete(key));

  @override
  Map<dynamic, dynamic>? peekCacheEnvelope(String key) {
    final raw = _boxOrNull()?.get(key);
    final data = raw is Map ? raw['data'] : null;
    return data is Map ? data : null;
  }

  @override
  Future<void> deleteCacheEntries(Iterable<String> keys,
      {bool reclaimSpace = false}) async {
    await writeWithRecovery((box) => box.deleteAll(keys));
    final box = reclaimSpace ? _boxOrNull() : null;
    if (box != null) await HiveSpaceReclaim.compact(box);
  }

  @override
  int get cacheEntryCount => _boxOrNull()?.length ?? 0;

  // Itineraries (stored in cache box)
  @override
  List<Map<String, dynamic>> getItineraries() {
    final box = _boxOrNull();
    if (box == null) return [];
    final data = box.get('itineraries');
    if (data == null) return [];
    return (data as List)
        .map((e) => toStringDynamicMap(e))
        .whereType<Map<String, dynamic>>()
        .toList();
  }

  @override
  Future<void> saveItineraries(List<Map<String, dynamic>> itineraries) =>
      writeWithRecovery((box) => box.put('itineraries', itineraries));

  @override
  Future<void> addItinerary(Map<String, dynamic> itinerary) async {
    final list = getItineraries();
    final idx = list.indexWhere((i) => i['id'] == itinerary['id']);
    if (idx >= 0) {
      list[idx] = itinerary;
    } else {
      list.insert(0, itinerary);
    }
    await saveItineraries(list);
  }

  @override
  Future<void> deleteItinerary(String id) async {
    final list = getItineraries();
    list.removeWhere((i) => i['id'] == id);
    await saveItineraries(list);
  }
}
