// Copyright (c) 2026 Florian DITTGEN
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';
import 'dart:convert';
import 'dart:io';

import '../data/cache_maintenance_storage.dart';
import '../data/storage_repository.dart';
import '../logging/error_logger.dart';
import '../time/app_clock.dart';
import 'cache_eviction_policy.dart';

/// #2264 — bounded cache eviction, the body of `CacheManager.evictBounded`.
///
/// Decides on metadata only. A [CacheMaintenanceStorage] hands out the
/// stored envelope without copying the payload; any other store (test
/// fakes) falls back to [CacheStorage.getCachedData].
class CacheEvictor {
  const CacheEvictor(this._storage, {this._clock = const SystemClock()});

  final CacheStorage _storage;
  final AppClock _clock;

  /// Three passes, cheapest first: (1) expiry (> 3x TTL); (2) per-prefix
  /// budget — keep the newest [CacheEvictionPolicy.prefixBudget] entries per
  /// `type:` prefix, so one noisy prefix can't starve the rest; (3) global
  /// LRU byte ceiling — oldest-first by `storedAt` until under
  /// [CacheEvictionPolicy.maxBytes]. Returns the number of evicted entries;
  /// idempotent.
  Future<int> evictBounded(CacheEvictionPolicy policy) async {
    final doomed = <_Row>[];

    // Pass 1 — expiry (> 3x TTL). #3668 — `search:` entries are exempt
    // from the expiry sweep: they are the last-known results the
    // stale-first paint serves at startup (a week-old price list with the
    // stale banner beats a skeleton). Pass 2's per-prefix budget and
    // pass 3's byte ceiling still bound them.
    final now = _clock.now().millisecondsSinceEpoch;
    final byPrefix = <String, List<_Row>>{};
    for (final key in _storage.cacheKeys.whereType<String>().toList()) {
      final row = _rowFor(key);
      if (row == null) continue;
      if (!key.startsWith('search:') && now - row.storedAt > row.ttlMs * 3) {
        doomed.add(row);
      } else {
        byPrefix.putIfAbsent(_prefixOf(key), () => []).add(row);
      }
    }

    // Pass 2 — per-prefix budget (keep newest, evict oldest beyond budget).
    // `dataset:` survivors leave the sweep here: #3155 — they can never be
    // evicted by the byte ceiling, so they are neither sized nor counted.
    final evictable = <_Row>[];
    for (final MapEntry(key: prefix, value: group) in byPrefix.entries) {
      group.sort((a, b) => b.storedAt.compareTo(a.storedAt));
      doomed.addAll(group.skip(policy.prefixBudget));
      if (prefix != 'dataset:') evictable.addAll(group.take(policy.prefixBudget));
    }

    // Pass 3 — global LRU byte ceiling.
    var totalBytes = evictable.fold<int>(0, (sum, r) => sum + r.bytes);
    if (totalBytes > policy.maxBytes) {
      evictable.sort((a, b) => a.storedAt.compareTo(b.storedAt));
      for (final row in evictable) {
        if (totalBytes <= policy.maxBytes) break;
        doomed.add(row);
        totalBytes -= row.bytes;
      }
    }

    if (doomed.isEmpty) return 0;
    final storage = _storage;
    if (storage is CacheMaintenanceStorage) {
      final doomedBytes = doomed.fold<int>(0, (sum, r) => sum + r.bytes);
      await storage.deleteCacheEntries(
        doomed.map((r) => r.key).toList(),
        reclaimSpace: doomedBytes >= policy.reclaimBytes,
      );
    } else {
      for (final row in doomed) {
        await storage.deleteCacheEntry(row.key);
      }
    }
    return doomed.length;
  }

  _Row? _rowFor(String key) {
    final storage = _storage;
    final Map<dynamic, dynamic>? envelope;
    try {
      envelope = storage is CacheMaintenanceStorage
          ? storage.peekCacheEnvelope(key)
          : storage.getCachedData(key);
    } on FileSystemException catch (e, st) {
      unawaited(errorLogger.log(ErrorLayer.storage, e, st,
          context: {'where': 'CacheEvictor (closed box)', 'key': key}));
      return null;
    }
    if (envelope == null) return null;
    final Object? payload = envelope['payload'];
    if (payload == null) return null;
    return _Row(
      key,
      storedAt: envelope['storedAt'] as int? ?? 0,
      ttlMs: envelope['ttlMs'] as int? ?? 300000,
      stampedBytes: envelope['bytes'] as int?,
      payload: payload,
    );
  }

  /// The `type:` prefix of a cache key (everything up to and including the
  /// first colon), or the whole key when it carries no colon.
  static String _prefixOf(String key) {
    final i = key.indexOf(':');
    return i < 0 ? key : key.substring(0, i + 1);
  }

  /// JSON-encoded length of [payload]; 0 when it can't be encoded (an
  /// unencodable payload contributes nothing to the byte ceiling —
  /// pre-#3613 behaviour).
  static int encodedLength(Object payload) {
    try {
      return jsonEncode(payload).length;
    } catch (e, st) {
      unawaited(errorLogger.log(ErrorLayer.storage, e, st,
          context: const {'where': 'CacheEvictor: payload byte estimate'}));
      return 0;
    }
  }
}

/// What eviction needs to know about one entry.
class _Row {
  _Row(
    this.key, {
    required this.storedAt,
    required this.ttlMs,
    required this.stampedBytes,
    required this.payload,
  });

  final String key;
  final int storedAt;
  final int ttlMs;
  final int? stampedBytes;
  final Object payload;

  /// The byte length stamped at `put()` time (#3613), falling back to a
  /// one-off re-encode for entries persisted before the stamp existed.
  late final int bytes = stampedBytes ?? CacheEvictor.encodedLength(payload);
}
