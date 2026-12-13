// Copyright (c) 2026 Florian DITTGEN
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:riverpod_annotation/riverpod_annotation.dart';

import '../../../core/storage/storage_keys.dart';
import '../../../core/storage/storage_providers.dart';
import '../data/diagnostics/obd2_diagnostic_recordings.dart';
import '../data/protocol/diagnostics/diagnostic_report_analyzer.dart';
import '../domain/diagnostics/diagnostic_report.dart';

// The presentation layer reads these types through this provider file.
export '../data/diagnostics/obd2_diagnostic_recordings.dart'
    show Obd2DiagnosticRecording;
export '../domain/diagnostics/diagnostic_report.dart';

part 'obd2_full_diagnostic_provider.g.dart';

/// Preserve both explicit legacy choices. A missing setting enables the
/// local driving trace without the identity scan or blocking snapshots.
enum DiagnosticMode {
  off(false),
  live(null),
  full(true);

  const DiagnosticMode(this.stored);
  final bool? stored;

  static DiagnosticMode decode(Object? value) => switch (value) {
    true => full,
    null => live,
    _ => off,
  };
}

@riverpod
class Obd2FullDiagnosticRecording extends _$Obd2FullDiagnosticRecording {
  @override
  DiagnosticMode build() => DiagnosticMode.decode(
    ref.watch(storageRepositoryProvider)
        .getSetting(StorageKeys.obd2FullDiagnosticRecordingEnabled),
  );

  Future<void> set(DiagnosticMode mode) async {
    await ref.read(storageRepositoryProvider)
        .putSetting(StorageKeys.obd2FullDiagnosticRecordingEnabled, mode.stored);
    if (ref.mounted) state = mode;
  }
}

/// #4551 — the stored full-diagnostic recordings, newest first.
/// Invalidate after a delete or when a trip ends.
@riverpod
Future<List<Obd2DiagnosticRecording>> obd2DiagnosticRecordings(Ref ref) =>
    Obd2DiagnosticRecordings.list();

/// #4552 — the per-system health report of the recording at [path],
/// analysed on a worker isolate (a long trace is tens of MB of NDJSON).
@riverpod
Future<DiagnosticReport> obd2DiagnosticReport(Ref ref, String path) async {
  final text = await File(path).readAsString();
  return compute(analyzeDiagnosticRecording, text);
}
