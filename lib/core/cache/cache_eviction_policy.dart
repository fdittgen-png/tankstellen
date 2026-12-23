// Copyright (c) 2026 Florian DITTGEN
// SPDX-License-Identifier: AGPL-3.0-or-later

/// Tunables for `CacheManager.evictBounded` (#2264).
///
/// All compile-time so the eviction behaviour stays reproducible in tests
/// (mirrors the `CacheTtl` policy stance — no runtime knob).
class CacheEvictionPolicy {
  /// Max entries kept per key prefix (`search:`, `detail:`, …). The oldest
  /// entries beyond this per-prefix count are evicted so one noisy prefix
  /// can't starve the rest.
  final int prefixBudget;

  /// Global ceiling on the total approximate payload size, in bytes. Past it
  /// the LRU sweep evicts oldest-first (excluding `dataset:` entries).
  ///
  /// This is a STARTUP budget as much as a disk one: the cache box is opened
  /// before the first frame, and Hive decrypts and decodes every byte of it
  /// on the UI isolate. An AOT benchmark on a cloud x86 core opened 10 MB in
  /// ~300 ms and 2.5 MB in ~80 ms; a phone is slower. 3 MB still holds the
  /// most recent ~100 searches of 30 stations.
  final int maxBytes;

  /// Evicting at least this many bytes makes the store shrink its file at
  /// once. Below it, Hive's own rule (more than 60 dead entries) bounds the
  /// waste, and the file is not rewritten for a few small entries.
  final int reclaimBytes;

  const CacheEvictionPolicy({
    this.prefixBudget = 200,
    this.maxBytes = 3 * 1024 * 1024,
    this.reclaimBytes = 64 * 1024,
  });
}
