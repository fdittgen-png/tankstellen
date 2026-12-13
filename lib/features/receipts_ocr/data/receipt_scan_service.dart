// Copyright (c) 2026 Florian DITTGEN
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';

import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';
import 'package:image_picker/image_picker.dart';

import 'ocr/image_orientation.dart';
import 'ocr/ocr_trace_recorder.dart';
import 'ocr/pump_ocr_config.dart';
import 'ocr/impl/ocr_engine_factory.dart';
import 'ocr/mlkit_ocr_text_engine.dart';
import 'ocr/ocr_text_engine.dart';
import 'receipt_parser.dart';
import 'receipt_scan_outcomes.dart';
import '../../../core/logging/error_logger.dart';
import '../../../core/logging/run_scope.dart';

// Re-export the image-orientation helpers (#1711/#3766) so existing
// callers / tests that import them from this file keep resolving after
// they moved to `ocr/image_orientation.dart` for the #2478 split.
export 'ocr/image_orientation.dart'
    show bakeImageOrientation, prepareReceiptImageForOcr;

// Re-export the scan-outcome value type so existing importers that read
// `ReceiptScanOutcome` from this file keep resolving after it moved to
// `receipt_scan_outcomes.dart` (#2518).
export 'receipt_scan_outcomes.dart' show ReceiptScanOutcome;

/// Service that captures a photo and runs on-device OCR.
///
/// Uses [ImagePicker] for camera access and [TextRecognizer] from
/// Google ML Kit for on-device text recognition (no network calls).
/// [scanReceipt] parses a paper receipt with prose labels
/// (TOTAL, MONTANT, Prix/L, …). (#3765 removed the second capture
/// mode — the 7-segment pump-display scanner — which never read
/// reliably in the field.)
class ReceiptScanService {
  final ImagePicker _picker;

  /// #3052 — the OCR backend. iOS → Apple Vision, Android/host → ML Kit
  /// (selected by [createDefaultOcrTextEngine]). Tests inject `recognizer:`
  /// (wrapped in [MlKitOcrTextEngine]) so the ML Kit path stays covered.
  ///
  /// #3766 — lifecycle: when the service OWNS the engine (nothing was
  /// injected, or an [engineFactory] test seam is used) it is created
  /// lazily per scan and released again as soon as the scan finishes, so
  /// ML Kit's native recognizer + model memory does not sit resident for
  /// the whole life of the Add-fill-up screen. An injected [engine] /
  /// [recognizer] keeps the legacy service-lifetime contract (the caller
  /// owns something we must not recreate).
  OcrTextEngine? _engine;
  final OcrTextEngine Function() _engineFactory;
  final bool _ownsEnginePerScan;

  final ReceiptParser _parser;
  final PumpOcrConfig _ocrConfig;

  ReceiptScanService({
    ImagePicker? picker,
    TextRecognizer? recognizer,
    OcrTextEngine? engine,
    @visibleForTesting OcrTextEngine Function()? engineFactory,
    ReceiptParser? parser,
    PumpOcrConfig? ocrConfig,
  })  : _picker = picker ?? ImagePicker(),
        // An explicit [engine] wins; a legacy `recognizer:` (tests) keeps the
        // ML Kit path; otherwise the platform default (iOS Vision / else ML
        // Kit), created per scan via the factory (#3766).
        _engine = engine ??
            (recognizer != null
                ? MlKitOcrTextEngine(recognizer: recognizer)
                : null),
        _engineFactory = engineFactory ?? createDefaultOcrTextEngine,
        _ownsEnginePerScan =
            engine == null && recognizer == null,
        _parser = parser ?? const ReceiptParser(),
        _ocrConfig = ocrConfig ?? PumpOcrConfig();

  /// Opens the camera, captures a receipt photo, runs OCR, and parses
  /// the result. Returns null if the user cancels the camera or OCR
  /// fails. The captured photo is NOT deleted — callers hold the path
  /// from [ReceiptScanOutcome.imagePath] and delete when done (e.g.
  /// after the form is saved or after the user has shared a bad-scan
  /// report).
  ///
  /// #2273 — [country] (and, later, [brand]) thread the active region
  /// into the parser. The country's [OcrLocaleProfile] (from
  /// [PumpOcrConfig]) drives currency-aware extraction so GBP/£/p, kr,
  /// $ receipts read correctly. With no [country] the parser defaults
  /// to EUR, unchanged from before.
  /// #3980 — one ADR 0021 runId for everything this call logs.
  Future<ReceiptScanOutcome?> scanReceipt({
    String? country,
    String? brand,
    OcrTraceRecorder? trace,
  }) =>
      _run(() => _scanReceiptImpl(country: country, brand: brand, trace: trace));

  bool _busy = false;
  bool _disposed = false;
  bool _cancelled = false;
  bool get cancelled => _cancelled;

  Future<ReceiptScanOutcome?> _run(Future<ReceiptScanOutcome?> Function() scan) async {
    if (_busy || _disposed) return null;
    _busy = true;
    _cancelled = false;
    try {
      return await RunScope.run('ocr', scan);
    } finally {
      _busy = false;
      if (_disposed) dispose();
    }
  }

  Future<ReceiptScanOutcome?> _scanReceiptImpl({
    String? country,
    String? brand,
    OcrTraceRecorder? trace,
  }) async {
    trace?.input(country: country, brand: brand);
    final capture = await _capture();
    if (capture == null) {
      _cancelled = true;
      return null;
    }
    ReceiptScanOutcome? outcome;
    try {
      if (!_disposed) {
        outcome = await _parse(capture, country: country, brand: brand, trace: trace);
      }
      return outcome;
    } finally {
      if (outcome == null) await _tryDelete(capture);
    }
  }

  /// A shared image belongs to the caller, including on failure.
  Future<ReceiptScanOutcome?> parseReceiptImage(
    String path, {
    String? country,
    String? brand,
    OcrTraceRecorder? trace,
  }) => _run(() => _parse(path, country: country, brand: brand, trace: trace));

  Future<ReceiptScanOutcome?> _parse(
    String path, {
    String? country,
    String? brand,
    OcrTraceRecorder? trace,
  }) async {
    trace?.input(country: country, brand: brand);
    final OcrTextResult? recognised;
    try {
      recognised = await _recognise(path, trace: trace);
    } finally {
      // #3766 — an owned engine is released the moment recognition is
      // done (success OR failure): ML Kit keeps tens of MB of native
      // model memory alive per open recognizer, and holding it until
      // screen dispose is what left the app crawling after a scan. The
      // next scan lazily creates a fresh engine.
      _releaseOwnedEngine();
    }
    if (_disposed || recognised == null || recognised.text.trim().isEmpty) {
      return null;
    }
    OcrLocaleProfile? profile;
    if (country != null) {
      await _ocrConfig.load();
      if (_disposed) return null;
      profile = _ocrConfig.profileFor(country);
    }
    // #2848 — pass ML Kit's block geometry to the parser so a fuel-station
    // receipt (Volume/Prix/TOT TTC row-aligned with their left-column labels)
    // routes to the label-anchored extractor; non-fuel receipts fall back.
    return ReceiptScanOutcome(
      parse: _parser.parseBlocks(recognised.blocks, recognised.text,
          profile: profile, trace: trace),
      ocrText: recognised.text,
      imagePath: path,
    );
  }

  Future<String?> _capture() async {
    final image = await _picker.pickImage(
      source: ImageSource.camera,
      preferredCameraDevice: CameraDevice.rear,
      // #3766 — bound BOTH dimensions (maxWidth alone left a portrait
      // shot at 1920×2560). 1920 keeps the on-disk capture sharp enough
      // for the bad-scan report; the OCR temp copy is downscaled further
      // to [kReceiptOcrMaxDimension] in the worker.
      maxWidth: 1920,
      maxHeight: 1920,
      imageQuality: 85,
    );
    return image?.path;
  }

  /// Runs ML Kit text recognition on the capture at [path].
  ///
  /// #1711 — `InputImage.fromFilePath` does not reliably honour a JPEG's
  /// EXIF orientation tag, so a portrait-held shot arrived rotated 90°
  /// (unreadable by ML Kit). We OCR an EXIF-upright temp copy and delete
  /// it immediately; [path] is untouched for the bad-scan reporting flow.
  Future<OcrTextResult?> _recognise(
    String path, {
    OcrTraceRecorder? trace,
  }) async {
    final recognised = await _recogniseRaw(path);
    if (recognised == null) return null;
    // #3610 — never print the recognised text itself: a receipt can carry
    // PII (card fragments, loyalty ids). Character count only.
    debugPrint('OCR text: ${recognised.text.length} chars');
    // #2848 — the engine already carries the per-line block geometry so the
    // receipt path can route a fuel-station receipt to the label-anchored
    // extractor (ML Kit via mapRecognizedText, Vision via the channel).
    trace?.blocks(recognised.text, recognised.blocks);
    return recognised;
  }

  /// Core ML Kit pass: writes the EXIF-upright temp copy, runs the
  /// recognizer, and returns the raw [RecognizedText]. Returns null
  /// on any decode/recognize error (logged).
  Future<OcrTextResult?> _recogniseRaw(String path) async {
    Directory? workspace;
    try {
      final bytes = await compute(_prepareFile, path);
      if (bytes == null || _disposed) return null;
      workspace = await Directory.systemTemp.createTemp('receipt-');
      final copy = await File('${workspace.path}/scan.jpg').writeAsBytes(bytes);
      if (_disposed) return null;
      final engine = _engine ??= _engineFactory();
      return await engine.recognize(copy.path);
    } catch (e, st) {
      unawaited(errorLogger.log(ErrorLayer.storage, e, st,
          context: const {'where': 'OCR scan failed'}));
      return null;
    } finally {
      if (workspace != null) {
        try {
          await workspace.delete(recursive: true);
        } catch (e, st) {
          unawaited(errorLogger.log(ErrorLayer.storage, e, st,
              context: const {'where': 'OCR temporary directory cleanup'}));
        }
      }
    }
  }

  static Future<Uint8List?> _prepareFile(String path) async {
    const maxBytes = 16 * 1024 * 1024;
    final file = await File(path).open();
    try {
      final size = await file.length();
      if (size <= 0 || size > maxBytes) return null;
      return prepareReceiptImageForOcr(await file.read(size));
    } finally {
      await file.close();
    }
  }

  Future<void> _tryDelete(String path) async {
    try {
      await File(path).delete();
    } catch (e, st) {
      unawaited(errorLogger.log(ErrorLayer.storage, e, st, context: {'where': 'OCR temp-file cleanup failed at $path'}));
    }
  }

  /// Deletes a captured photo file. Public so failure-flow handlers
  /// (#953) can drop the temp file when the user picks "Remove photo"
  /// after a parse fail. Wraps [_tryDelete] so cleanup errors are
  /// logged but never bubble up.
  Future<void> deleteCapturedImage(String path) => _tryDelete(path);

  /// #3766 — drops the current engine when this service owns it. No-op
  /// for injected engines/recognizers (their lifecycle belongs to the
  /// caller until [dispose]).
  void _releaseOwnedEngine() {
    if (!_ownsEnginePerScan) return;
    _engine?.dispose();
    _engine = null;
  }

  void dispose() {
    _disposed = true;
    if (_busy) return;
    _engine?.dispose();
    _engine = null;
  }
}
