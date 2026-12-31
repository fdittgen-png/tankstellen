// Copyright (c) 2026 Florian DITTGEN
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tankstellen/core/widgets/page_scaffold.dart';
import 'package:tankstellen/app/shell/shell_bar_visibility.dart';
import 'package:tankstellen/features/feature_management/api.dart';
import 'package:tankstellen/features/trips/presentation/widgets/trajets_record_fab.dart';
import 'package:tankstellen/features/trips/domain/cold_start_baselines.dart';
import 'package:tankstellen/features/trips/domain/situation_classifier.dart';
import 'package:tankstellen/features/trips/presentation/screens/trip_recording_screen.dart';
import 'package:tankstellen/features/trips/providers/trip_recording_provider.dart';
import 'package:tankstellen/features/trips/providers/pending_trip_save_retry_provider.dart';
import 'package:tankstellen/features/trips/providers/wakelock_facade.dart';
import '../../../../helpers/silence_error_logger.dart';
import '../../../../helpers/recording_profile_override.dart';

import '../../../../helpers/pump_app.dart';

/// Regression: TripRecordingScreen must render its chrome via
/// [PageScaffold] (#923 phase 3m). Pause / Resume / Stop and the #891
/// pin toggle all flow through `PageScaffold.actions`, so their keys
/// must remain findable after the migration.
class _FakeTripRecording extends TripRecording {
  TripRecordingState _initial;
  _FakeTripRecording(this._initial);

  int resumeCalls = 0;
  int gpsStarts = 0;
  int cancels = 0;
  int resetCalls = 0;
  TripRecordingPhase get currentPhase => state.phase;
  TripRecordingPhase? failedStopPhase;

  @override
  Future<StoppedTripResult> stop({bool automatic = false}) async {
    final phase = failedStopPhase;
    if (phase == null) return const StoppedTripResult.empty();
    _initial = _initial.copyWith(phase: phase);
    state = _initial;
    return StoppedTripResult(
      summary: const StoppedTripResult.empty().summary,
      odometerStartKm: null,
      odometerLatestKm: null,
      saveFailed: true,
    );
  }

  @override
  void reset() {
    resetCalls++;
    _initial = const TripRecordingState();
    state = _initial;
  }

  @override
  TripRecordingState build() => _initial;

  @override
  void resume() => resumeCalls++;

  @override
  Future<Never> startGpsOnly() async {
    gpsStarts++;
    throw StateError('An existing session must not start another trip');
  }

  @override
  void cancelConnecting() {
    cancels++;
    _initial = const TripRecordingState();
    state = _initial;
  }
}

class _HiddenShellBar extends ShellBarHidden {
  @override
  bool build() => true;
}

class _GpsOnlyFlags extends FeatureFlags {
  @override
  Set<Feature> build() => <Feature>{};
}

class _FakeWakelockFacade implements WakelockFacade {
  @override
  Future<void> enable() async {}

  @override
  Future<void> disable() async {}
}

TripRecordingState _recordingState() {
  return const TripRecordingState(
    phase: TripRecordingPhase.recording,
    situation: DrivingSituation.highwayCruise,
    band: ConsumptionBand.normal,
  );
}

Future<void> _pumpRecordingScreen(WidgetTester tester) async {
  await pumpApp(
    tester,
    const TripRecordingScreen(),
    overrides: [
      tripRecordingProvider.overrideWith(
        () => _FakeTripRecording(_recordingState()),
      ),
      wakelockFacadeProvider.overrideWithValue(_FakeWakelockFacade()),
      recordingProfileOverride() as Object,
    ],
  );
}

void main() {
  silenceErrorLoggerSpool();
  TestWidgetsFlutterBinding.ensureInitialized();

  group('TripRecordingScreen — PageScaffold migration (#923 phase 3m)', () {
    testWidgets('chrome is rendered via PageScaffold', (tester) async {
      await _pumpRecordingScreen(tester);

      expect(find.byType(PageScaffold), findsOneWidget);
    });

    testWidgets('page title reads "Trip in progress" while actively recording (#3916)',
        (tester) async {
      await _pumpRecordingScreen(tester);

      // Title flows through PageScaffold → AppBar.title.
      expect(find.text('Trip in progress'), findsOneWidget);
    });

    testWidgets('pause / stop primary + pin (via overflow kebab) survive',
        (tester) async {
      await _pumpRecordingScreen(tester);

      // Pause + Stop stay primary, visible actions.
      expect(find.byKey(const Key('tripPauseButton')), findsOneWidget);
      expect(find.byKey(const Key('tripStopButton')), findsOneWidget);
      // #2764 — Pin moved into the trailing overflow kebab; it's reachable
      // once the kebab is opened (the pin item keeps its key).
      expect(find.byKey(const Key('recording_overflow_menu')), findsOneWidget);
      await tester.tap(find.byKey(const Key('recording_overflow_menu')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('tripPinButton')), findsOneWidget);
    });
    testWidgets('hidden shell chrome cannot hide Stop or drop Resume',
        (tester) async {
      final fake = _FakeTripRecording(
        const TripRecordingState(phase: TripRecordingPhase.pausedDueToDrop),
      );
      await pumpApp(
        tester,
        const TripRecordingScreen(),
        settle: false,
        overrides: [
          tripRecordingProvider.overrideWith(() => fake),
          shellBarHiddenProvider.overrideWith(_HiddenShellBar.new),
          wakelockFacadeProvider.overrideWithValue(_FakeWakelockFacade()),
          recordingProfileOverride() as Object,
        ],
      );
      await tester.pump(const Duration(milliseconds: 350));
      final stop = find.byKey(const Key('tripStopButton'));
      final resume = find.byKey(const Key('tripPauseButton'));
      expect(stop.hitTestable(), findsOneWidget);
      expect(resume.hitTestable(), findsOneWidget);
      expect(tester.widget<IconButton>(resume).tooltip, 'Resume');
      await tester.tap(resume);
      await tester.pump();
      expect(fake.resumeCalls, 1);
      expect(tester.takeException(), isNull);
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('GPS-only setting does not restart an existing dropped trip',
        (tester) async {
      final fake = _FakeTripRecording(
        const TripRecordingState(phase: TripRecordingPhase.pausedDueToDrop),
      );
      await pumpApp(
        tester,
        const TrajetsRecordFab(),
        overrides: [
          tripRecordingProvider.overrideWith(() => fake),
          featureFlagsProvider.overrideWith(_GpsOnlyFlags.new),
          wakelockFacadeProvider.overrideWithValue(_FakeWakelockFacade()),
          recordingProfileOverride() as Object,
        ],
      );
      await tester.tap(find.byKey(const Key('trajets_start_recording_button')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(fake.gpsStarts, 0);
      expect(find.byType(TripRecordingScreen), findsOneWidget);
      expect(find.byKey(const Key('tripStopButton')).hitTestable(), findsOneWidget);
      await tester.pumpWidget(const SizedBox.shrink());
    });

    testWidgets('return to an in-flight connection and cancel from toolbar',
        (tester) async {
      final fake = _FakeTripRecording(
        const TripRecordingState(phase: TripRecordingPhase.connecting),
      );
      await pumpApp(
        tester,
        const TrajetsRecordFab(),
        overrides: [
          tripRecordingProvider.overrideWith(() => fake),
          featureFlagsProvider.overrideWith(_GpsOnlyFlags.new),
          shellBarHiddenProvider.overrideWith(_HiddenShellBar.new),
          wakelockFacadeProvider.overrideWithValue(_FakeWakelockFacade()),
          recordingProfileOverride() as Object,
        ],
      );
      await tester.tap(find.byKey(const Key('trajets_start_recording_button')));
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 350));
      expect(find.byType(TripRecordingScreen), findsOneWidget);
      final cancel = find.byKey(const Key('tripStopButton'));
      expect(cancel.hitTestable(), findsOneWidget);
      expect(tester.widget<IconButton>(cancel).tooltip, 'Cancel');
      await tester.tap(cancel);
      await tester.pumpAndSettle();
      expect(fake.cancels, 1);
      expect(fake.gpsStarts, 0);
      expect(find.byType(TripRecordingScreen), findsNothing);
    });

    for (final recoveryPhase in [
      TripRecordingPhase.paused,
      TripRecordingPhase.finished,
    ]) {
      testWidgets('a failed stop never resets retained $recoveryPhase',
          (tester) async {
        final fake = _FakeTripRecording(_recordingState())
          ..failedStopPhase = recoveryPhase;
        await pumpApp(tester, const TrajetsRecordFab(), overrides: [
          tripRecordingProvider.overrideWith(() => fake),
          pendingTripSaveRetryProvider.overrideWithValue(() async => 1),
          featureFlagsProvider.overrideWith(_GpsOnlyFlags.new),
          wakelockFacadeProvider.overrideWithValue(_FakeWakelockFacade()),
          recordingProfileOverride() as Object,
        ]);
        await tester.tap(find.byKey(const Key('trajets_start_recording_button')));
        await tester.pump();
        await tester.pump(const Duration(milliseconds: 350));
        await tester.tap(find.byKey(const Key('tripStopButton')));
        // Stop finishes asynchronously; allow the reverse route animation
        // and snackbar entrance to complete before asserting visibility.
        await tester.pumpAndSettle();
        expect(fake.resetCalls, 0);
        expect(fake.currentPhase, recoveryPhase);
        expect(find.byType(TripRecordingScreen), findsNothing);
        expect(find.byKey(const Key('tripSaveFailedSnackBar')), findsOneWidget);
        expect(find.byKey(const Key('tripSavedSnackBar')), findsNothing);
        expect(fake.gpsStarts, 0);
        await tester.pumpWidget(const SizedBox.shrink());
      });
    }

    for (final phase in [TripRecordingPhase.connecting,
      TripRecordingPhase.degradedGpsOnly, TripRecordingPhase.saving]) {
      testWidgets('French 2x FAB remains reachable: $phase', (tester) async {
        tester.view.devicePixelRatio = 1;
        tester.view.physicalSize = const Size(384, 824);
        addTearDown(tester.view.resetDevicePixelRatio);
        addTearDown(tester.view.resetPhysicalSize);
        await pumpApp(tester, const MediaQuery(
          data: MediaQueryData(size: Size(384, 824),
            textScaler: TextScaler.linear(2)),
          child: TrajetsRecordFab(),
        ), locale: const Locale('fr'), settle: false, overrides: [
          tripRecordingProvider.overrideWith(() => _FakeTripRecording(
            TripRecordingState(phase: phase),
          )),
          featureFlagsProvider.overrideWith(_GpsOnlyFlags.new),
          shellBarHiddenProvider.overrideWith(_HiddenShellBar.new),
        ]);
        await tester.pump();
        final fab = find.byKey(const Key('trajets_start_recording_button'));
        expect(fab, findsOneWidget);
        final rect = tester.getRect(fab);
        expect(rect.left, greaterThanOrEqualTo(0));
        expect(rect.right, lessThanOrEqualTo(384));
        expect(rect.height, greaterThanOrEqualTo(48));
        expect(tester.takeException(), isNull);
        await tester.pumpWidget(const SizedBox.shrink());
      });
    }
  });
}
