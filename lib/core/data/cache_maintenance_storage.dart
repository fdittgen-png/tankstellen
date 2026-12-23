// Copyright (c) 2026 Florian DITTGEN
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'storage_repository.dart';

/// Cache stores that housekeeping can walk without paying for payloads.
///
/// [CacheStorage.getCachedData] deep-copies the entry it returns. Eviction
/// only reads an entry's age, TTL and size stamp, so walking the whole cache
/// through that method copied every cached station on the UI isolate at
/// every launch.
abstract interface class CacheMaintenanceStorage implements CacheStorage {
  /// The stored envelope itself, NOT a copy: read it, never modify or keep
  /// it. Null when the key is absent or does not hold a cache envelope.
  Map<dynamic, dynamic>? peekCacheEnvelope(String key);

  /// Deletes [keys] in one write, so the store compacts at most once. With
  /// [reclaimSpace] the store also shrinks its file right away, instead of
  /// leaving the dead bytes for the next launch to decode.
  Future<void> deleteCacheEntries(Iterable<String> keys,
      {bool reclaimSpace = false});
}
