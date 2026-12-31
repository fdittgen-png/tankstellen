// Copyright (c) 2026 Florian DITTGEN
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tankstellen/features/obd2/presentation/widgets/obd2_pause_banner.dart';
import 'package:tankstellen/features/trips/providers/trip_recording_provider.dart';
import 'package:tankstellen/features/trips/providers/pending_trip_save_retry_provider.dart';

import '../../../../helpers/pump_app.dart';
import '../../../../helpers/silence_error_logger.dart';

/// Fake notifier lets tests flip the phase imperatively while
/// counting how often the banner's Resume / End actions wire through
/// to the provider. Overriding the whole TripRecording class is
/// preferred over stubbing `resume()` / `stop()` since those methods
/// touch Obd2Service + Hive in production and we want neither
/// anywhere near a widget test.
class _FakeTripRecording extends TripRecording {
  _FakeTripRecording(this._initial);

  TripRecordingState _initial;
  int resumeCalls = 0;
  int stopCalls = 0;
  Completer<StoppedTripResult>? pendingStop;

  @override
  TripRecordingState build() => _initial;

  /// Flip the exposed state without touching the underlying
  /// controller. Simulates the phase transition the real provider
  /// would publish when the controller wakes from a BT drop.
  void setPhase(TripRecordingPhase phase) {
    _initial = _initial.copyWith(phase: phase);
    state = _initial;
  }

  @override
  void resume() {
    resumeCalls++;
  }

  @override
  Future<StoppedTripResult> stop({bool automatic = false}) async {
    stopCalls++;
    if (pendingStop != null) return pendingStop!.future;
    return const StoppedTripResult.empty();
  }
}

/// Wrapper so tests can grab the banner and a ScaffoldMessenger host
/// in one pumpApp call — MaterialBanner doesn't render outside of
/// one.
class _Host extends StatelessWidget {
  const _Host();

  @override
  Widget build(BuildContext context) {
    return const Column(
      children: [Obd2PauseBanner()],
    );
  }
}

void main() {
  silenceErrorLoggerSpool();
  group('Obd2PauseBanner (#797 phase 2)', () {
    testWidgets('not visible when phase is recording', (tester) async {
      final fake = _FakeTripRecording(
        const TripRecordingState(phase: TripRecordingPhase.recording),
      );
      await pumpApp(
        tester,
        const _Host(),
        overrides: [
          tripRecordingProvider.overrideWith(() => fake),
        ],
      );
      expect(find.byKey(const Key('obd2PauseBanner')), findsNothing);
    });

    testWidgets('appears on transition to pausedDueToDrop', (tester) async {
      final fake = _FakeTripRecording(
        const TripRecordingState(phase: TripRecordingPhase.recording),
      );
      await pumpApp(
        tester,
        const _Host(),
        overrides: [
          tripRecordingProvider.overrideWith(() => fake),
        ],
      );
      expect(find.byKey(const Key('obd2PauseBanner')), findsNothing);

      fake.setPhase(TripRecordingPhase.pausedDueToDrop);
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('obd2PauseBanner')), findsOneWidget);
      expect(
        find.text('OBD2 connection lost — recording paused'),
        findsOneWidget,
      );
    });

    testWidgets('Resume action calls provider.resume()', (tester) async {
      final fake = _FakeTripRecording(
        const TripRecordingState(phase: TripRecordingPhase.pausedDueToDrop),
      );
      await pumpApp(
        tester,
        const _Host(),
        overrides: [
          tripRecordingProvider.overrideWith(() => fake),
        ],
      );

      expect(fake.resumeCalls, 0);
      await tester.tap(find.byKey(const Key('obd2PauseBannerResume')));
      await tester.pumpAndSettle();
      expect(fake.resumeCalls, 1);
      expect(fake.stopCalls, 0);
    });

    testWidgets(
        '#3781 (Epic #3775) — a Reset-connection action is present and '
        'never touches the recording state', (tester) async {
      final fake = _FakeTripRecording(
        const TripRecordingState(phase: TripRecordingPhase.pausedDueToDrop),
      );
      await pumpApp(
        tester,
        const _Host(),
        overrides: [tripRecordingProvider.overrideWith(() => fake)],
      );

      expect(find.byKey(const Key('obd2PauseBannerReset')), findsOneWidget);
      await tester.tap(find.byKey(const Key('obd2PauseBannerReset')));
      await tester.pumpAndSettle();
      expect(fake.resumeCalls, 0,
          reason: 'the reset recycles only the link, not the recording');
      expect(fake.stopCalls, 0);
    });

    testWidgets('End action calls provider.stop()', (tester) async {
      final fake = _FakeTripRecording(
        const TripRecordingState(phase: TripRecordingPhase.pausedDueToDrop),
      );
      await pumpApp(
        tester,
        const _Host(),
        overrides: [
          tripRecordingProvider.overrideWith(() => fake),
        ],
      );

      expect(fake.stopCalls, 0);
      await tester.tap(find.byKey(const Key('obd2PauseBannerEnd')));
      await tester.pumpAndSettle();
      expect(fake.stopCalls, 1);
      expect(fake.resumeCalls, 0);
    });

    testWidgets('duplicate End taps share one flight and failed save is honest',
        (tester) async {
      final fake = _FakeTripRecording(const TripRecordingState(
        phase: TripRecordingPhase.pausedDueToDrop,
        recoveryExhausted: true,
      ))..pendingStop = Completer<StoppedTripResult>();
      await pumpApp(tester, const _Host(), overrides: [
        tripRecordingProvider.overrideWith(() => fake),
        pendingTripSaveRetryProvider.overrideWithValue(() async => 1),
      ]);
      expect(find.byKey(const Key('obd2AutoResetPending')), findsNothing);
      final end = find.byKey(const Key('obd2PauseBannerEnd'));
      await tester.tap(end);
      await tester.tap(end);
      await tester.pump();
      expect(fake.stopCalls, 1);
      expect(tester.widget<FilledButton>(end).onPressed, isNull);
      final resume = find.byKey(const Key('obd2PauseBannerResume'));
      expect(tester.widget<TextButton>(resume).onPressed, isNull);
      fake.pendingStop!.complete(StoppedTripResult(
        summary: const StoppedTripResult.empty().summary,
        odometerStartKm: null,
        odometerLatestKm: null,
        saveFailed: true,
      ));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.byKey(const Key('tripSaveFailedSnackBar')), findsOneWidget);
      expect(find.byKey(const Key('tripSavedSnackBar')), findsNothing);
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('384dp French at 2x wraps all actions and End is reachable',
        (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(384, 824);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      final fake = _FakeTripRecording(
        const TripRecordingState(phase: TripRecordingPhase.pausedDueToDrop),
      );
      await pumpScaledApp(
        tester,
        const _Host(),
        locale: const Locale('fr'),
        textScaleFactor: 2,
        overrides: [tripRecordingProvider.overrideWith(() => fake)],
      );

      for (final key in [
        'obd2PauseBannerEnd',
        'obd2PauseBannerResume',
        'obd2PauseBannerReset',
      ]) {
        final action = find.byKey(Key(key));
        expect(action.hitTestable(), findsOneWidget);
        final rect = tester.getRect(action);
        expect(rect.left, greaterThanOrEqualTo(0));
        expect(rect.right, lessThanOrEqualTo(384));
        expect(rect.height, greaterThanOrEqualTo(48));
      }
      await tester.tap(find.byKey(const Key('obd2PauseBannerEnd')));
      await tester.pump();
      expect(fake.stopCalls, 1);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('disappears when phase returns to recording', (tester) async {
      final fake = _FakeTripRecording(
        const TripRecordingState(phase: TripRecordingPhase.pausedDueToDrop),
      );
      await pumpApp(
        tester,
        const _Host(),
        overrides: [
          tripRecordingProvider.overrideWith(() => fake),
        ],
      );
      expect(find.byKey(const Key('obd2PauseBanner')), findsOneWidget);

      fake.setPhase(TripRecordingPhase.recording);
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('obd2PauseBanner')), findsNothing);
    });

    testWidgets('disappears when phase returns to idle after End',
        (tester) async {
      final fake = _FakeTripRecording(
        const TripRecordingState(phase: TripRecordingPhase.pausedDueToDrop),
      );
      await pumpApp(
        tester,
        const _Host(),
        overrides: [
          tripRecordingProvider.overrideWith(() => fake),
        ],
      );
      expect(find.byKey(const Key('obd2PauseBanner')), findsOneWidget);

      // The real provider's stop() completes by setting state to
      // finished. Simulate that here so the banner tears down.
      fake.setPhase(TripRecordingPhase.finished);
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('obd2PauseBanner')), findsNothing);
    });
  });
}
