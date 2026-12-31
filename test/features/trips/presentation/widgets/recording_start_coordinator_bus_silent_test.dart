// Copyright (c) 2026 Florian DITTGEN
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tankstellen/features/obd2/domain/obd2_connection_errors.dart';
import 'package:tankstellen/features/obd2/data/transport/obd2_link_drop_signal.dart';
import 'package:tankstellen/features/obd2/data/session/obd2_link_supervisor.dart';
import 'package:tankstellen/features/obd2/data/session/obd2_service.dart';
import 'package:tankstellen/features/obd2/providers/obd2_reconnect_provider.dart';
import 'package:tankstellen/features/trips/presentation/widgets/recording_start_coordinator.dart';
import 'package:tankstellen/features/trips/providers/trip_recording_provider.dart';
import '../../../../helpers/silence_error_logger.dart';

/// #2892 — the coordinator must NOT start a degraded GPS-only trip when the
/// service connected but the vehicle bus never answered (`busAnswered ==
/// false`). It must instead surface the engine-off condition — #3009 reclassed
/// this from the adapter-blaming [Obd2AdapterUnresponsive] to the accurate
/// "start the engine" [Obd2EngineOff] (the adapter DID answer every AT; only
/// the engine is off) — roll the connecting phase back, and tear down the dead
/// link — never calling `notifier.start(service)`.
void main() {
  silenceErrorLoggerSpool();
  TestWidgetsFlutterBinding.ensureInitialized();

  /// Pump a bare [Consumer] inside a [ProviderScope] (overriding the trip
  /// recording notifier with [recordingFactory]) and hand the captured
  /// [WidgetRef] plus the MOUNTED spy notifier to [body]. Reading
  /// `.notifier` here mounts the spy so its base-class `state` access works.
  /// `connectAndStart` does not dereference `ref`, but it is a required typed
  /// parameter, so a real ref keeps the call honest.
  Future<void> withRef(
    WidgetTester tester,
    _SpyTripRecording Function() recordingFactory,
    Future<void> Function(WidgetRef ref, _SpyTripRecording notifier) body,
  ) async {
    late WidgetRef captured;
    late _SpyTripRecording notifier;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [tripRecordingProvider.overrideWith(recordingFactory)],
        child: Consumer(
          builder: (_, ref, _) {
            captured = ref;
            notifier = ref.read(tripRecordingProvider.notifier)
                as _SpyTripRecording;
            return const SizedBox.shrink();
          },
        ),
      ),
    );
    await body(captured, notifier);
  }

  testWidgets(
      '#3858 (Epic #3855) — a CONFIRMED engine-off connect (probedSilent) '
      'STARTS the trip GPS-first on the live link: no Obd2EngineOff, no '
      'teardown (supersedes the #2892/#3009 refusal)', (tester) async {
    // #3101 — only a `probedSilent` probe (ECU silent through every retry) is
    // a genuine engine-off. Before #3858 the coordinator refused to start here
    // ("start the engine and try again") and tore the link down — the driver
    // who wanted the recording running before turning the key got an error
    // and a retry loop that re-sent `0100` into a silent bus (#3575). Now the
    // recording starts and the controller waits for the engine.
    final service = _FakeObd2Service(
      busAnswered: false,
      busProbe: Obd2BusProbeResult.probedSilent,
    );
    final coordinator = RecordingStartCoordinator();
    final errors = <Object>[];
    late _SpyTripRecording recording;

    await withRef(tester, _SpyTripRecording.new, (ref, notifier) async {
      recording = notifier;
      // Mirror the live path: the screen is already in its connecting phase.
      final generation1 = notifier.enterConnecting()!;
      await coordinator.connectAndStart(
        ref,
        notifier: notifier,
        generation: generation1,
        openPicker: () async => service,
        onConnectionError: errors.add,
        isMounted: () => true,
      );
    });

    expect(errors, isEmpty,
        reason: 'an engine that is off is a recording condition, not a '
            'connection error');
    expect(recording.startCallCount, 1,
        reason: 'the trip starts GPS-first and waits for the engine');
    expect(recording.lastStartedService, same(service));
    expect(service.disconnectCallCount, 0,
        reason: 'the link is KEPT — its keepalive carries the voltage watch '
            'that will see the engine start');

    // #3551 — the verdict is still re-checked with ONE fresh probe first
    // (a stale silent verdict from a prewarm dial answers here at no cost).
    expect(service.reprobeCallCount, 1,
        reason: 'a silent verdict is re-probed once before the GPS-first start');
  });

  testWidgets(
      'a STALE silent verdict that answers on the fresh re-probe starts '
      'the trip — no engine-off error (#3551: prewarm dialed before the '
      'ignition was on; the user started the engine since)', (tester) async {
    final service = _FakeObd2Service(
      busAnswered: false,
      busProbe: Obd2BusProbeResult.probedSilent,
      busProbeAfterReprobe: Obd2BusProbeResult.answered,
    );
    final coordinator = RecordingStartCoordinator();
    final errors = <Object>[];
    late _SpyTripRecording recording;

    await withRef(tester, _SpyTripRecording.new, (ref, notifier) async {
      recording = notifier;
      final generation2 = notifier.enterConnecting()!;
      await coordinator.connectAndStart(
        ref,
        notifier: notifier,
        generation: generation2,
        openPicker: () async => service,
        onConnectionError: errors.add,
        isMounted: () => true,
      );
    });

    expect(service.reprobeCallCount, 1,
        reason: 'the stale silent verdict must trigger one fresh probe');
    expect(errors, isEmpty,
        reason: 'a bus that answers the re-probe is NOT engine-off');
    expect(recording.startCallCount, 1,
        reason: 'the trip must start once the fresh probe answered');
    expect(service.disconnectCallCount, 0,
        reason: 'a live, answering link must not be torn down');
  });

  testWidgets(
      'a connect whose bus answered starts the trip as normal (#2892)',
      (tester) async {
    final service = _FakeObd2Service(
      busAnswered: true,
      busProbe: Obd2BusProbeResult.answered,
    );
    final coordinator = RecordingStartCoordinator();
    final errors = <Object>[];
    late _SpyTripRecording recording;

    await withRef(tester, _SpyTripRecording.new, (ref, notifier) async {
      recording = notifier;
      final generation3 = notifier.enterConnecting()!;
      await coordinator.connectAndStart(
        ref,
        notifier: notifier,
        generation: generation3,
        openPicker: () async => service,
        onConnectionError: errors.add,
        isMounted: () => true,
      );
    });

    // The healthy path is untouched: no error, the trip starts, the link is
    // handed to the recording (NOT disconnected by the coordinator).
    expect(errors, isEmpty);
    expect(recording.startCallCount, 1,
        reason: 'a live bus must start the trip');
    expect(recording.lastStartedService, same(service));
    expect(service.disconnectCallCount, 0,
        reason: 'the live recording now owns the link');
  });

  testWidgets(
      '#3101 — a TRANSIENT probe (live-but-slow car, 0100 timed out: '
      'busAnswered=false but NOT engine-off) STARTS the trip, not bails',
      (tester) async {
    // The regression: a cache-miss first connect to a LIVE car whose `0100`
    // merely timed out during the protocol search. `busAnswered` is false
    // (no protocol digit, no PIDs yet) but `busProbe` is `transient`, NOT
    // `probedSilent`. The old gate bailed with Obd2EngineOff → "recording
    // won't start at all". The trip must start and the recording must own the
    // link so the scheduler picks up PIDs once the search converges.
    final service = _FakeObd2Service(
      busAnswered: false,
      busProbe: Obd2BusProbeResult.transient,
    );
    final coordinator = RecordingStartCoordinator();
    final errors = <Object>[];
    late _SpyTripRecording recording;

    await withRef(tester, _SpyTripRecording.new, (ref, notifier) async {
      recording = notifier;
      final generation4 = notifier.enterConnecting()!;
      await coordinator.connectAndStart(
        ref,
        notifier: notifier,
        generation: generation4,
        openPicker: () async => service,
        onConnectionError: errors.add,
        isMounted: () => true,
      );
    });

    expect(errors, isEmpty,
        reason: 'a transient probe is NOT engine-off — no error');
    expect(recording.startCallCount, 1,
        reason: 'a live-but-slow car must start the trip (#3101)');
    expect(recording.lastStartedService, same(service));
    expect(service.disconnectCallCount, 0,
        reason: 'the live recording now owns the link — do not tear it down');
  });

  testWidgets(
      '#3101 — a warm cache-hit (notProbed, busAnswered=true) starts normally',
      (tester) async {
    // A pinned/paired adapter cache-hit skips discovery: `busProbe` is
    // `notProbed` and `busAnswered` trips on the cached protocol/PID set.
    final service = _FakeObd2Service(
      busAnswered: true,
      busProbe: Obd2BusProbeResult.notProbed,
    );
    final coordinator = RecordingStartCoordinator();
    final errors = <Object>[];
    late _SpyTripRecording recording;

    await withRef(tester, _SpyTripRecording.new, (ref, notifier) async {
      recording = notifier;
      final generation5 = notifier.enterConnecting()!;
      await coordinator.connectAndStart(
        ref,
        notifier: notifier,
        generation: generation5,
        openPicker: () async => service,
        onConnectionError: errors.add,
        isMounted: () => true,
      );
    });

    expect(errors, isEmpty);
    expect(recording.startCallCount, 1);
  });

  testWidgets(
      '#3335 — Cancel during connect: a link that lands after the user backed '
      'out is torn down and NO trip is started', (tester) async {
    // Healthy bus, but the user hits Cancel (cancelConnecting → idle) while
    // the BLE connect is in flight. The connect then completes; the
    // coordinator must NOT start a trip and must disconnect the orphan link.
    final service = _FakeObd2Service(
      busAnswered: true,
      busProbe: Obd2BusProbeResult.answered,
    );
    final coordinator = RecordingStartCoordinator();
    final errors = <Object>[];
    late _SpyTripRecording recording;

    await withRef(tester, _SpyTripRecording.new, (ref, notifier) async {
      recording = notifier;
      final generation6 = notifier.enterConnecting()!;
      await coordinator.connectAndStart(
        ref,
        notifier: notifier,
        generation: generation6,
        // Simulate the user tapping Cancel mid-connect: the session leaves the
        // connecting phase just before the link comes up.
        openPicker: () async {
          notifier.cancelConnecting();
          return service;
        },
        onConnectionError: errors.add,
        isMounted: () => true,
      );
    });

    expect(errors, isEmpty, reason: 'a cancel is not a connection error');
    expect(recording.startCallCount, 0,
        reason: 'no trip may start once the user has cancelled');
    expect(service.disconnectCallCount, 1,
        reason: 'the orphaned link must be torn down');
  });

  for (final oldFails in [false, true]) {
    testWidgets('Cancel A then start B: stale picker ${oldFails ? 'error' : 'success'} cannot affect B',
        (tester) async {
      final oldService = _FakeObd2Service(
        busAnswered: true,
        busProbe: Obd2BusProbeResult.answered,
      );
      final freshService = _FakeObd2Service(
        busAnswered: true,
        busProbe: Obd2BusProbeResult.answered,
      );
      final coordinator = RecordingStartCoordinator();
      final errors = <Object>[];
      await withRef(tester, _SpyTripRecording.new, (ref, notifier) async {
        final oldPicker = Completer<Obd2Service?>();
        final freshPicker = Completer<Obd2Service?>();
        final a = notifier.enterConnecting()!;
        final first = coordinator.connectAndStart(
          ref,
          notifier: notifier,
          generation: a,
          openPicker: () => oldPicker.future,
          onConnectionError: errors.add,
          isMounted: () => true,
        );
        notifier.cancelConnecting();
        final b = notifier.enterConnecting()!;
        final second = coordinator.connectAndStart(
          ref,
          notifier: notifier,
          generation: b,
          openPicker: () => freshPicker.future,
          onConnectionError: errors.add,
          isMounted: () => true,
        );

        if (oldFails) {
          oldPicker.completeError(StateError('cancelled attempt failed late'));
        } else {
          oldPicker.complete(oldService);
        }
        await first;
        expect(notifier.isCurrentConnectAttempt(b), isTrue);
        expect(notifier.startCallCount, 0);
        expect(errors, isEmpty);
        if (!oldFails) expect(oldService.disconnectCallCount, 1);

        freshPicker.complete(freshService);
        await second;
        expect(notifier.startCallCount, 1);
        expect(notifier.lastStartedService, same(freshService));
        expect(errors, isEmpty);
      });
      coordinator.dispose();
    });
  }

  testWidgets(
      '#3571 — a REUSED supervisor link that stays silent after the re-probe '
      'gets ONE fresh dial before any engine-off verdict: a zombie socket '
      'recovers instead of false-reporting "engine off"', (tester) async {
    // The husk: a reused (supervisor-owned) service whose socket is dead —
    // every probe command times out, so the re-probe still reads silent.
    final husk = _FakeObd2Service(
      busAnswered: false,
      busProbe: Obd2BusProbeResult.probedSilent,
      busProbeAfterReprobe: Obd2BusProbeResult.probedSilent,
    );
    // The fresh dial lands on the live car: bus answers.
    final fresh = _FakeObd2Service(
      busAnswered: true,
      busProbe: Obd2BusProbeResult.answered,
    );
    final dials = <Obd2Service>[husk, fresh];
    final sup = Obd2LinkSupervisor(
      dial: () async => dials.removeAt(0),
      drops: const Stream<Obd2LinkDropEvent>.empty(),
    );
    addTearDown(sup.dispose);
    // Seed the supervisor with the husk so the coordinator's reuse path
    // sees identical(sup.service, service).
    await sup.connect();
    expect(identical(sup.service, husk), isTrue);

    final coordinator = RecordingStartCoordinator();
    final errors = <Object>[];
    late _SpyTripRecording recording;

    late WidgetRef capturedRef;
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          tripRecordingProvider.overrideWith(_SpyTripRecording.new),
          obd2ReconnectProvider
              .overrideWith(() => _SupervisorStubReconnect(sup)),
        ],
        child: Consumer(
          builder: (_, ref, _) {
            capturedRef = ref;
            recording =
                ref.read(tripRecordingProvider.notifier) as _SpyTripRecording;
            return const SizedBox.shrink();
          },
        ),
      ),
    );

    final generation7 = recording.enterConnecting()!;
    await coordinator.connectAndStart(
      capturedRef,
      notifier: recording,
      generation: generation7,
      openPicker: () async => husk,
      onConnectionError: errors.add,
      isMounted: () => true,
    );

    expect(errors, isEmpty,
        reason: 'a zombie reused link must recover, not report engine-off');
    expect(husk.reprobeCallCount, 1,
        reason: 'the #3551 re-probe still runs first');
    expect(recording.startCallCount, 1,
        reason: 'the trip starts on the freshly dialed service');
    expect(identical(recording.lastStartedService, fresh), isTrue,
        reason: 'the started service must be the fresh dial, not the husk');
  });
}

/// #3571 — [Obd2Reconnect] stub whose supervisor is injected by the test.
/// `build` skips the production wiring (default dialer + state listener);
/// the coordinator only ever reads `.supervisor` off it.
class _SupervisorStubReconnect extends Obd2Reconnect {
  _SupervisorStubReconnect(this._sup);
  final Obd2LinkSupervisor _sup;

  @override
  Obd2LinkSupervisor get supervisor => _sup;

  @override
  Obd2LinkState build() => Obd2LinkState.idle;
}

/// Spy [TripRecording] that records the calls the coordinator makes. The
/// base-class `enterConnecting` / `cancelConnecting` mutate `state` for real
/// (cheap copyWith) so the connecting phase is observable; `start` is stubbed
/// to a counter so the heavy connect/prime pipeline never runs.
class _SpyTripRecording extends TripRecording {
  int startCallCount = 0;
  int cancelConnectingCallCount = 0;
  Obd2Service? lastStartedService;

  @override
  TripRecordingState build() => const TripRecordingState();

  @override
  Future<void> start(Obd2Service service, {bool automatic = false}) async {
    startCallCount++;
    lastStartedService = service;
    state = state.copyWith(
      phase: TripRecordingPhase.recording,
      clearConnectStage: true,
    );
  }

  @override
  void cancelConnecting() {
    cancelConnectingCallCount++;
    super.cancelConnecting();
  }
}

/// Fake [Obd2Service] whose `busAnswered` + `busProbe` are fixed by the test
/// and whose `disconnect` is counted. Everything else is unreachable here.
class _FakeObd2Service implements Obd2Service {
  _FakeObd2Service({
    required bool busAnswered,
    required Obd2BusProbeResult busProbe,
    this.busProbeAfterReprobe,
  })  : busAnsweredValue = busAnswered,
        busProbeValue = busProbe;

  final bool busAnsweredValue;
  Obd2BusProbeResult busProbeValue;

  /// #3551 — when non-null, [discoverSupportedPids] flips [busProbe] to
  /// this value, modelling a stale silent verdict refreshed by the
  /// start-gate's re-probe (engine turned on since the prewarm dial).
  final Obd2BusProbeResult? busProbeAfterReprobe;
  int disconnectCallCount = 0;
  int reprobeCallCount = 0;

  @override
  bool get busAnswered => busAnsweredValue;

  @override
  Obd2BusProbeResult get busProbe => busProbeValue;

  /// #3915 — a healthy link answers the adoption round-trip.
  @override
  Future<bool> probeLiveness(
          {Duration timeout = kObd2LivenessProbeTimeout}) async =>
      true;

  @override
  Future<Set<int>> discoverSupportedPids() async {
    reprobeCallCount++;
    final next = busProbeAfterReprobe;
    if (next != null) busProbeValue = next;
    return const <int>{};
  }

  @override
  Future<void> disconnect() async {
    disconnectCallCount++;
  }

  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}
