// Copyright (c) 2026 Florian DITTGEN
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tankstellen/core/services/approach_detector.dart';
import 'package:tankstellen/core/theme/contrast_utils.dart';
import 'package:tankstellen/core/theme/fuel_colors.dart';
import 'package:tankstellen/features/approach/providers/effective_approach_state_provider.dart';
import 'package:tankstellen/core/domain/vehicle_profile.dart';
import 'package:tankstellen/features/obd2/data/session/obd2_link_supervisor.dart';
import 'package:tankstellen/features/obd2/data/session/trip_recording_controller.dart';
import 'package:tankstellen/features/trips/domain/cold_start_baselines.dart';
import 'package:tankstellen/features/trips/domain/situation_classifier.dart';
import 'package:tankstellen/features/obd2/presentation/widgets/obd2_pause_banner.dart';
import 'package:tankstellen/features/obd2/presentation/widgets/obd2_status_chip.dart';
import 'package:tankstellen/features/obd2/providers/obd2_connection_state_provider.dart';
import 'package:tankstellen/features/obd2/providers/obd2_reconnect_provider.dart';
import 'package:tankstellen/features/vehicle/providers/vehicle_providers.dart';
import 'package:tankstellen/features/trips/presentation/widgets/gps_degraded_banner.dart';
import 'package:tankstellen/features/trips/presentation/widgets/parked_prompt_pill.dart';
import 'package:tankstellen/features/trips/presentation/widgets/trip_recording_banner.dart';
import 'package:tankstellen/features/trips/presentation/widgets/trip_recording_pip_view.dart';
import 'package:tankstellen/features/trips/providers/pip_mode_provider.dart';
import 'package:tankstellen/features/trips/providers/trip_recording_provider.dart';
import 'package:tankstellen/l10n/app_localizations.dart';
import 'package:tankstellen/features/profile/providers/effective_fuel_type_provider.dart';
import 'package:tankstellen/core/domain/fuel_type.dart';
import 'package:tankstellen/core/domain/station.dart';

import '../../../../helpers/pump_app.dart';
import '../../../../helpers/silence_error_logger.dart';

/// Fake notifier lets tests pin the banner to an exact state without
/// spinning up an Obd2Service + controller + streams.
class _FakeTripRecording extends TripRecording {
  TripRecordingState _initial;
  _FakeTripRecording(this._initial);

  int stopCalls = 0;

  @override
  TripRecordingState build() => _initial;

  void setPhase(TripRecordingPhase phase, {bool parked = false}) {
    _initial = _initial.copyWith(phase: phase, parkedPromptDue: parked);
    state = _initial;
  }

  @override
  Future<StoppedTripResult> stop({bool automatic = false}) async {
    stopCalls++;
    return const StoppedTripResult.empty();
  }
}

class _FakeLinkState extends Obd2Reconnect {
  int builds = 0;
  @override
  Obd2LinkState build() {
    builds++;
    return Obd2LinkState.idle;
  }

  void setLinkState(Obd2LinkState value) => state = value;
}

class _NoActiveVehicle extends ActiveVehicleProfile {
  @override
  VehicleProfile? build() => null;
}

/// Fake [PipMode] notifier — pins the app's PiP-mode flag for a test.
class _FakePipMode extends PipMode {
  final bool _value;
  _FakePipMode(this._value);

  @override
  bool build() => _value;
}

TripRecordingState _activeState({
  ConsumptionBand band = ConsumptionBand.normal,
  DrivingSituation situation = DrivingSituation.highwayCruise,
  double? delta,
  double? distance,
  double? speedKmh,
  double? fuelRateLPerHour,
  double? gpsEstimatedLPer100Km,
}) {
  return TripRecordingState(
    phase: TripRecordingPhase.recording,
    situation: situation,
    band: band,
    liveDeltaFraction: delta,
    live: distance == null
        ? null
        : TripLiveReading(
            distanceKmSoFar: distance,
            elapsed: const Duration(minutes: 1),
            speedKmh: speedKmh,
            fuelRateLPerHour: fuelRateLPerHour,
            gpsEstimatedLPer100Km: gpsEstimatedLPer100Km,
          ),
  );
}

void main() {
  silenceErrorLoggerSpool();
  group('TripRecordingBanner a11y (#767)', () {
    testWidgets('idle state: no banner rendered — Semantics empty',
        (tester) async {
      await pumpApp(
        tester,
        const TripRecordingBanner(child: SizedBox(key: Key('child'))),
      );
      expect(find.byKey(const Key('tripRecordingBanner')), findsNothing);
      expect(find.byKey(const Key('child')), findsOneWidget);
    });

    // #3959 — a RECORDING draws no chrome above the app any more: the
    // band-coloured strip (situation, delta, distance, elapsed) moved
    // onto the recording form as `LiveBandHeader`, and the reduced tile
    // keeps the colour. What must stay true here is that the wrapper
    // costs the child NOTHING.
    testWidgets('an ACTIVE recording adds no height above the child',
        (tester) async {
      await pumpApp(
        tester,
        const TripRecordingBanner(child: SizedBox(key: Key('child'))),
        overrides: [
          tripRecordingProvider.overrideWith(
            () => _FakeTripRecording(_activeState(
              band: ConsumptionBand.heavy,
              delta: 0.08,
              distance: 5.2,
            )),
          ),
        ],
      );

      expect(find.byKey(const Key('tripRecordingBanner')), findsNothing);
      expect(tester.getTopLeft(find.byKey(const Key('child'))).dy, 0);
    });

    testWidgets('the transient notices remain mounted while healthy '
        'recording adds no notice height', (tester) async {
      await pumpApp(
        tester,
        const TripRecordingBanner(child: SizedBox(key: Key('child'))),
        overrides: [
          tripRecordingProvider.overrideWith(
            () => _FakeTripRecording(_activeState(distance: 1.0)),
          ),
        ],
      );

      // They render zero-size in this state; what matters is that the
      // wrapper keeps their state while inactive notices are offstage.
      expect(find.byType(GpsDegradedBanner, skipOffstage: false), findsOneWidget);
      expect(find.byType(ParkedPromptPill, skipOffstage: false), findsOneWidget);
      expect(find.byType(Obd2PauseBanner, skipOffstage: false), findsOneWidget);
    });
  });

  for (final brightness in Brightness.values) {
    testWidgets('#4678 ${brightness.name}: no idle connection strip, '
        'the recording inset is painted and counted once', (tester) async {
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(384, 824);
      addTearDown(tester.view.resetDevicePixelRatio);
      addTearDown(tester.view.resetPhysicalSize);
      final fake = _FakeTripRecording(const TripRecordingState());
      final link = _FakeLinkState();
      final header = brightness == Brightness.light
          ? const Color(0xFFF4F6F5)
          : const Color(0xFF202322);
      final theme = ThemeData(brightness: brightness);
      const page = Key('tripsPage');
      const root = Key('recordingRootBackground');
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            tripRecordingProvider.overrideWith(() => fake),
            obd2ReconnectProvider.overrideWith(() => link),
            activeVehicleProfileProvider.overrideWith(_NoActiveVehicle.new),
          ],
          child: MaterialApp(
            theme: theme.copyWith(
              appBarTheme: theme.appBarTheme.copyWith(backgroundColor: header),
            ),
            localizationsDelegates: AppLocalizations.localizationsDelegates,
            supportedLocales: AppLocalizations.supportedLocales,
            builder: (context, child) => MediaQuery(
              data: MediaQuery.of(context).copyWith(
                padding: const EdgeInsets.only(top: 28),
                viewPadding: const EdgeInsets.only(top: 28),
              ),
              child: TripRecordingBanner(child: child!),
            ),
            home: Scaffold(
              key: page,
              appBar: AppBar(
                title: const Text('Trajets'),
                actions: const [Obd2StatusChip()],
              ),
            ),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final idleTitleY = tester.getTopLeft(find.text('Trajets')).dy;
      final container = ProviderScope.containerOf(
        tester.element(find.byKey(page)),
      );
      expect(tester.getTopLeft(find.byKey(page)).dy, 0);
      expect(find.byKey(const Key('obd2StatusDot')), findsNothing);

      // Delayed adapter readiness must change only the toolbar icon, not
      // introduce the former 24 dp strip or consume a second top inset.
      await tester.pump(const Duration(seconds: 3));
      container
          .read(obd2ConnectionStatusProvider.notifier)
          .markConnected(adapterName: 'Test adapter');
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('obd2StatusChip')), findsOneWidget);
      expect(find.byKey(const Key('obd2StatusDot')), findsNothing);
      expect(tester.getTopLeft(find.byKey(page)).dy, 0);
      expect(tester.getTopLeft(find.text('Trajets')).dy, idleTitleY);

      for (final state in [
        Obd2LinkState.reconnecting,
        Obd2LinkState.engineOff,
      ]) {
        link.setLinkState(state);
        await tester.pump();
        final dot = find.byKey(const Key('obd2StatusDot'));
        expect(dot, findsOneWidget);
        expect(
          find.descendant(of: find.byKey(page), matching: dot),
          findsOneWidget,
        );
        expect(tester.getTopLeft(find.byKey(page)).dy, 0);
        expect(tester.getTopLeft(find.text('Trajets')).dy, idleTitleY);
      }
      link.setLinkState(Obd2LinkState.idle);
      container
          .read(obd2ConnectionStatusProvider.notifier)
          .markPermissionDenied();
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('obd2StatusDot')), findsOneWidget);
      expect(tester.getTopLeft(find.byKey(page)).dy, 0);
      expect(tester.getTopLeft(find.text('Trajets')).dy, idleTitleY);
      container
          .read(obd2ConnectionStatusProvider.notifier)
          .markConnected(adapterName: 'Test adapter');
      await tester.pumpAndSettle();

      fake.setPhase(TripRecordingPhase.recording);
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(find.byKey(page)).dy, 28);
      expect(tester.getTopLeft(find.text('Trajets')).dy, idleTitleY);
      expect(tester.widget<ColoredBox>(find.byKey(root)).color, header);
      final overlay = tester
          .widget<AnnotatedRegion<SystemUiOverlayStyle>>(
            find.ancestor(
              of: find.byKey(root),
              matching: find.byType(AnnotatedRegion<SystemUiOverlayStyle>),
            ),
          )
          .value;
      expect(overlay.statusBarColor, Colors.transparent);
      expect(
        overlay.statusBarIconBrightness,
        brightness == Brightness.dark ? Brightness.light : Brightness.dark,
      );
      expect(
        tester.getRect(find.byKey(root)).contains(const Offset(10, 10)),
        isTrue,
        reason: 'paint behind the system status-bar inset',
      );

      fake.setPhase(TripRecordingPhase.idle);
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(find.byKey(page)).dy, 0);
      expect(tester.getTopLeft(find.text('Trajets')).dy, idleTitleY);
      expect(find.byKey(const Key('obd2StatusDot')), findsNothing);
      expect(
        link.builds,
        1,
        reason: 'supervisor must not restart across phases',
      );
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
      '384dp French at 2x: degraded and paused notices never cover Stop',
      (tester) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(384, 824);
    addTearDown(tester.view.resetDevicePixelRatio);
    addTearDown(tester.view.resetPhysicalSize);
    final fake = _FakeTripRecording(
      const TripRecordingState(phase: TripRecordingPhase.degradedGpsOnly),
    );
    var toolbarStops = 0;
    await pumpApp(
      tester,
      MediaQuery(
        data: const MediaQueryData(
          size: Size(384, 824),
          padding: EdgeInsets.only(top: 28),
          textScaler: TextScaler.linear(2),
        ),
        child: TripRecordingBanner(
          child: Scaffold(
            appBar: AppBar(
              actions: [
                IconButton(
                  key: const Key('fixtureRecordingStop'),
                  tooltip: 'Stop',
                  onPressed: () => toolbarStops++,
                  icon: const Icon(Icons.stop),
                ),
              ],
            ),
            body: const SizedBox.expand(),
          ),
        ),
      ),
      locale: const Locale('fr'),
      settle: false,
      overrides: [tripRecordingProvider.overrideWith(() => fake)],
    );
    const lane = Key('recordingNoticeLane');
    const stop = Key('fixtureRecordingStop');

    Future<void> checkToolbar() async {
      final laneRect = tester.getRect(find.byKey(lane));
      final stopRect = tester.getRect(find.byKey(stop));
      expect(laneRect.top, greaterThanOrEqualTo(28));
      expect(laneRect.bottom, lessThanOrEqualTo(stopRect.top));
      expect(stopRect.bottom, lessThan(824));
      expect(find.byKey(stop).hitTestable(), findsOneWidget);
      await tester.tap(find.byKey(stop));
      await tester.pump();
      expect(tester.takeException(), isNull);
    }

    // Wait past the existing 2.5s debounce but not the independent
    // automatic reset timer.
    await tester.pump(const Duration(milliseconds: 2600));
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.byKey(const Key('gpsDegradedBanner')), findsOneWidget);
    await checkToolbar();

    expect(find.byKey(const Key('obd2AutoResetPending')), findsOneWidget);
    fake.setPhase(TripRecordingPhase.degradedGpsOnly, parked: true);
    await tester.pump();
    expect(find.byKey(const Key('parkedPromptPill')), findsOneWidget);
    expect(find.byKey(const Key('obd2AutoResetPending'), skipOffstage: false), findsNothing);

    fake.setPhase(TripRecordingPhase.pausedDueToDrop, parked: true);
    await tester.pump();
    expect(find.byKey(const Key('obd2PauseBanner')), findsOneWidget);
    expect(find.byKey(const Key('gpsDegradedBanner')), findsNothing);
    expect(find.byKey(const Key('parkedPromptPill')), findsNothing);
    await checkToolbar();
    expect(toolbarStops, 2);

    final end = find.byKey(const Key('obd2PauseBannerEnd'));
    await tester.ensureVisible(end);
    expect(end.hitTestable(), findsOneWidget);
    expect(tester.getRect(end).right, lessThanOrEqualTo(384));
    await tester.tap(end);
    await tester.pump();
    expect(fake.stopCalls, 1);
    expect(tester.takeException(), isNull);
    await tester.pumpWidget(const SizedBox.shrink());
  });

  group('TripRecordingBanner PiP mode (#1977)', () {
    testWidgets(
        'in PiP mode renders only the compact tile — the shell child '
        '(which carries the bottom nav bar) is dropped', (tester) async {
      await pumpApp(
        tester,
        const TripRecordingBanner(child: SizedBox(key: Key('shell-child'))),
        overrides: [
          tripRecordingProvider.overrideWith(
            () => _FakeTripRecording(_activeState(distance: 4.0)),
          ),
          pipModeProvider.overrideWith(() => _FakePipMode(true)),
        ],
      );

      expect(find.byKey(const Key('shell-child')), findsNothing,
          reason: 'PiP must not render the shell — that is what dragged '
              'the button bar into the tile (#1977)');
      // The compact trip strip is still shown. With distance=4.0 +
      // no fuel rate + no estimate, #2601's consumption-framed warm-up
      // branch leads with the "~" placeholder under the est. L/100 km
      // caption and demotes the distance ("4.0 km") to the secondary
      // row. Finding the distance value is enough proof the tile
      // didn't collapse to nothing.
      expect(find.text('~'), findsOneWidget);
      expect(find.text('4,0 km'), findsOneWidget);
    });

    testWidgets('outside PiP mode the shell child renders as usual',
        (tester) async {
      await pumpApp(
        tester,
        const TripRecordingBanner(child: SizedBox(key: Key('shell-child'))),
        overrides: [
          tripRecordingProvider.overrideWith(
            () => _FakeTripRecording(_activeState(distance: 4.0)),
          ),
          pipModeProvider.overrideWith(() => _FakePipMode(false)),
        ],
      );

      expect(find.byKey(const Key('shell-child')), findsOneWidget);
    });
  });

  // #2382 — in approach mode the PiP tile adopts the FUEL TYPE's colour
  // (matching the hue the fuel wears elsewhere in the app) with a
  // WCAG-contrasting foreground. Outside approach mode it keeps the
  // driving-band palette.
  group('TripRecordingBanner approach-overlay fuel-type colour (#2382)', () {
    const station = Station(
      id: 's-1',
      name: 'Carrefour Pézenas',
      brand: 'Carrefour',
      street: '12 ROUTE DE BÉZIERS',
      postCode: '34120',
      place: 'Pézenas',
      lat: 43.46,
      lng: 3.42,
      e85: 1.099,
      isOpen: true,
    );

    TripRecordingPipView pipView(WidgetTester tester) =>
        tester.widget<TripRecordingPipView>(
          find.byType(TripRecordingPipView),
        );

    Future<void> pumpInApproach(
      WidgetTester tester, {
      required ApproachState approach,
      required FuelType fuel,
    }) {
      return pumpApp(
        tester,
        const TripRecordingBanner(child: SizedBox()),
        overrides: [
          tripRecordingProvider.overrideWith(
            () => _FakeTripRecording(_activeState(distance: 4.0)),
          ),
          pipModeProvider.overrideWith(() => _FakePipMode(true)),
          effectiveApproachStateProvider.overrideWithValue(approach),
          effectiveFuelTypeProvider.overrideWithValue(fuel),
        ],
      );
    }

    testWidgets('ApproachInRadius → background is the fuel type colour',
        (tester) async {
      const fuel = FuelType.e85;
      await pumpInApproach(
        tester,
        approach: const ApproachInRadius(
          station: station,
          distanceMeters: 350,
        ),
        fuel: fuel,
      );

      final view = pipView(tester);
      expect(view.backgroundColor, FuelColors.forType(fuel),
          reason: 'approach mode must paint the tile in the fuel hue');
      // Foreground must clear WCAG AA-large against the fuel background.
      expect(
        ContrastUtils.meetsAALarge(view.foregroundColor, view.backgroundColor),
        isTrue,
        reason: 'the huge price figure must stay legible on the fuel hue',
      );
    });

    testWidgets('a DIFFERENT fuel type yields its OWN colour', (tester) async {
      const fuel = FuelType.diesel;
      await pumpInApproach(
        tester,
        approach: const ApproachLeaving(lastStation: station),
        fuel: fuel,
      );
      expect(pipView(tester).backgroundColor, FuelColors.forType(fuel));
    });

    testWidgets('outside approach mode the band palette wins — NOT the fuel '
        'colour', (tester) async {
      await pumpApp(
        tester,
        const TripRecordingBanner(child: SizedBox()),
        overrides: [
          tripRecordingProvider.overrideWith(
            () => _FakeTripRecording(_activeState(
              band: ConsumptionBand.eco,
              distance: 4.0,
            )),
          ),
          pipModeProvider.overrideWith(() => _FakePipMode(true)),
          effectiveApproachStateProvider
              .overrideWithValue(const ApproachIdle()),
          effectiveFuelTypeProvider.overrideWithValue(FuelType.e85),
        ],
      );
      expect(
        pipView(tester).backgroundColor,
        isNot(FuelColors.forType(FuelType.e85)),
        reason: 'no approach → the driving-band palette must win',
      );
    });
  });

  // #2390 — the banner strip mirrors the PiP: on a GPS-only trajet the
  // consumption slot (normally OBD2-only) shows the live physics
  // estimate as "~X.X L/100"; OBD2 trips stay tilde-free; warm-up
  // (null estimate) leaves the slot silent.
}
