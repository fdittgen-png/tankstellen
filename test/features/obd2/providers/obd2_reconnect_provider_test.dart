// Copyright (c) 2026 Florian DITTGEN
// SPDX-License-Identifier: AGPL-3.0-or-later
//
// #3529 (Epic #3527) — the Obd2Reconnect provider as the app-wide owner
// of THE Obd2LinkSupervisor. The old #3019 semantics this file used to
// lock (stand-down while a recording holds a lease, terminal-failed
// caps, mid-loop handover) were DELETED by design: there is exactly one
// reconnect authority now and it has no dead ends, so these tests lock
// the new contract instead.

import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:fake_async/fake_async.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tankstellen/features/obd2/data/transport/obd2_link_drop_signal.dart';
import 'package:tankstellen/features/obd2/data/transport/obd2_transport.dart';
import 'package:tankstellen/features/obd2/data/session/obd2_link_supervisor.dart';
import 'package:tankstellen/features/obd2/providers/obd2_reconnect_provider.dart';
import 'package:tankstellen/features/obd2/data/last_good_adapter_store.dart';
import 'package:tankstellen/features/obd2/data/session/obd2_connection_service.dart';
import 'package:tankstellen/features/obd2/data/session/obd2_service.dart';
import 'package:tankstellen/features/obd2/domain/obd2_engine_evidence.dart';
import 'package:tankstellen/features/obd2/domain/vehicle_power_state.dart';
import 'package:tankstellen/features/vehicle/providers/vehicle_providers.dart';
import 'package:tankstellen/core/domain/vehicle_profile.dart';
import '../../../helpers/silence_error_logger.dart';

void main() {
  silenceErrorLoggerSpool();

  group('Obd2Reconnect provider (#3529 / Epic #3527)', () {
    test(
        'builds + returns idle even when the Bluetooth/settings graph is '
        'not bootstrapped (degrades, never crashes the shell)', () {
      // A bare container has no Hive settings box / Bluetooth graph wired,
      // so the DIAL's dependency reads throw. The provider MUST tolerate
      // that — the app shell watches it — and the supervisor's dial
      // degrades to a miss rather than propagating the error.
      final container = ProviderContainer();
      addTearDown(container.dispose);

      expect(
        () => container.read(obd2ReconnectProvider),
        returnsNormally,
      );
      expect(container.read(obd2ReconnectProvider), Obd2LinkState.idle);
    });

    test('exposes THE supervisor for interactive dial routing', () {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      container.read(obd2ReconnectProvider);

      final supervisor =
          container.read(obd2ReconnectProvider.notifier).supervisor;

      // The same instance every time — one reconnect owner app-wide.
      expect(
        identical(
            supervisor,
            container.read(obd2ReconnectProvider.notifier).supervisor),
        isTrue,
      );
      expect(supervisor.userRequestedDisconnect, isFalse);
    });

    test(
        'a production drop signal starts the reconnect loop on the '
        'degraded graph WITHOUT throwing, and the state surfaces it',
        () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      expect(container.read(obd2ReconnectProvider), Obd2LinkState.idle);

      expect(
        () => Obd2LinkDropSignal.instance.notifyDrop(
            transportKind: 'classic', reason: 'classic-socket-error'),
        returnsNormally,
      );
      // The drop is delivered async over the broadcast stream.
      await pumpEventQueue();

      // The dial can't succeed on a bare graph (dependency reads throw →
      // classified as a miss) — the supervisor must be RECONNECTING, not
      // crashed and not in any terminal state (no dead ends, #3527).
      expect(
        container.read(obd2ReconnectProvider),
        Obd2LinkState.reconnecting,
      );
    });

    test('user disconnect parks the loop — a later drop is ignored',
        () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      container.read(obd2ReconnectProvider);
      final supervisor =
          container.read(obd2ReconnectProvider.notifier).supervisor;

      await supervisor.disconnect();
      await pumpEventQueue();
      expect(
        container.read(obd2ReconnectProvider),
        Obd2LinkState.userDisconnected,
      );

      Obd2LinkDropSignal.instance
          .notifyDrop(transportKind: 'ble', reason: 'disconnect-edge');
      await pumpEventQueue();

      expect(
        container.read(obd2ReconnectProvider),
        Obd2LinkState.userDisconnected,
        reason: 'intent wins — no auto-dial while user-parked',
      );
      expect(supervisor.userRequestedDisconnect, isTrue);
    });

    test('engine-off parks the loop; wake() re-arms it', () async {
      final container = ProviderContainer();
      addTearDown(container.dispose);
      container.read(obd2ReconnectProvider);
      final supervisor =
          container.read(obd2ReconnectProvider.notifier).supervisor;

      supervisor.noteEngineOff();
      await pumpEventQueue();
      expect(
          container.read(obd2ReconnectProvider), Obd2LinkState.engineOff);

      Obd2LinkDropSignal.instance
          .notifyDrop(transportKind: 'classic', reason: 'socket-done');
      await pumpEventQueue();
      expect(
        container.read(obd2ReconnectProvider),
        Obd2LinkState.engineOff,
        reason: 'no dialing a sleeping car',
      );

      supervisor.wake();
      await pumpEventQueue();
      expect(
        container.read(obd2ReconnectProvider),
        Obd2LinkState.reconnecting,
        reason: 'wake exits the parked state and dials',
      );
    });
  });

  group('default dial adapter identity (#3553)', () {
    ProviderContainer buildContainer({
      required _FakeConnection connection,
      required LastGoodAdapter? pinned,
      required VehicleProfile? vehicle,
    }) {
      final container = ProviderContainer(overrides: [
        obd2ConnectionProvider.overrideWith((_) => connection),
        lastGoodAdapterStoreProvider.overrideWithValue(_FakePinStore(pinned)),
        activeVehicleProfileProvider.overrideWith(() => _StubVehicle(vehicle)),
      ]);
      addTearDown(container.dispose);
      return container;
    }

    test(
        'the ACTIVE vehicle adapter is dialed FIRST when it differs from '
        'the stale last-good pin — the pin/rescan stay the fallbacks', () async {
      final connection = _FakeConnection();
      final container = buildContainer(
        connection: connection,
        pinned: const LastGoodAdapter(
            mac: 'D4:OLD', transportKind: 'classic', name: 'vLinker FS'),
        vehicle: const VehicleProfile(
          id: 'veh-2',
          name: 'Second car',
          obd2AdapterMac: 'DC:NEW',
          obd2AdapterName: 'vLinker BM-Android',
        ),
      );
      final sup = container.read(obd2ReconnectProvider.notifier).supervisor;

      final got = await sup.connect();

      expect(got, isNull, reason: 'every fake dial misses');
      expect(connection.calls.first, 'transport-aware:DC:NEW',
          reason: 'vehicle intent is authoritative — dialed before the pin');
      expect(connection.calls, contains('classic-direct:D4:OLD'),
          reason: 'the last-good pin remains the fallback');
    });

    test('#4680 old default dial cannot fall back after disconnect + connect',
        () async {
      final connection = _GatedConnection();
      final container = buildContainer(
        connection: connection,
        pinned: const LastGoodAdapter(
            mac: 'D4:OLD', transportKind: 'classic', name: 'vLinker FS'),
        vehicle: const VehicleProfile(
          id: 'veh-2',
          name: 'Second car',
          obd2AdapterMac: 'DC:NEW',
          obd2AdapterName: 'vLinker BM-Android',
        ),
      );
      final sup = container.read(obd2ReconnectProvider.notifier).supervisor;
      final first = sup.connect();
      await pumpEventQueue();
      expect(connection.calls, ['transport-aware:DC:NEW']);
      await sup.disconnect();
      final second = sup.connect();
      connection.first.complete(null);
      await first;
      await second;
      expect(connection.calls.take(2),
          ['transport-aware:DC:NEW', 'transport-aware:DC:NEW'],
          reason: 'obsolete rung cannot dial the old pin before new intent');
    });

    test('#4680 default adapter overrun drains before rescan or new dial', () {
      fakeAsync((async) {
        final connection = _GatedConnection();
        final container = buildContainer(
          connection: connection,
          pinned: const LastGoodAdapter(
              mac: 'D4:OLD', transportKind: 'classic', name: 'vLinker FS'),
          vehicle: const VehicleProfile(
            id: 'veh-2', name: 'Second car', obd2AdapterMac: 'DC:NEW',
          ),
        );
        final sup = container.read(obd2ReconnectProvider.notifier).supervisor;
        Object? error;
        unawaited(sup.connect().then<void>((_) => fail('expected deadline'),
            onError: (Object e, StackTrace _) => error = e));
        async.flushMicrotasks();
        expect(connection.calls, ['transport-aware:DC:NEW']);
        async.elapse(const Duration(seconds: 100));
        expect(error, isA<TimeoutException>());
        expect(connection.calls, ['transport-aware:DC:NEW']);
        connection.first.complete(null);
        async.flushMicrotasks();
        expect(connection.calls.take(2),
            ['transport-aware:DC:NEW', 'transport-aware:DC:NEW']);
        container.dispose();
        async.flushMicrotasks();
      });
    });

    test('#4680 BLE pin uses current vehicle adapter profile', () async {
      final connection = _FakeConnection();
      final container = buildContainer(
        connection: connection,
        pinned: const LastGoodAdapter(
            mac: 'D4:SAME', transportKind: 'ble', name: 'Old name'),
        vehicle: const VehicleProfile(
          id: 'veh-1', name: 'Clio', obd2AdapterMac: 'D4:SAME',
          obd2AdapterName: 'Current profile',
        ),
      );
      await container.read(obd2ReconnectProvider.notifier).supervisor.connect();
      expect(connection.calls.first, 'ble-direct:D4:SAME');
      expect(connection.bleNames.first, 'Current profile');
      expect(connection.bleFallbacks.first, isFalse);
    });

    test(
        'when the vehicle adapter and the pin AGREE, no extra dial is '
        'added — the pinned fast path runs first as before', () async {
      final connection = _FakeConnection();
      final container = buildContainer(
        connection: connection,
        pinned: const LastGoodAdapter(
            mac: 'D4:SAME', transportKind: 'classic', name: 'vLinker FS'),
        vehicle: const VehicleProfile(
          id: 'veh-1',
          name: 'Clio',
          obd2AdapterMac: 'D4:SAME',
        ),
      );
      final sup = container.read(obd2ReconnectProvider.notifier).supervisor;

      await sup.connect();

      expect(connection.calls.first, 'classic-direct:D4:SAME');
      expect(connection.classicNames.first, 'vLinker FS');
      expect(
        connection.calls.where((c) => c.startsWith('transport-aware:')),
        isEmpty,
        reason: 'an agreeing pin keeps the single pinned fast path',
      );
    });
  });

  group('#3780 reconnect engine-off gate (Epic #3775)', () {
    const silentResponses = {
      'ATZ': 'ELM327 v1.5>',
      'ATE0': 'OK>',
      'ATL0': 'OK>',
      'ATH0': 'OK>',
      'ATSP0': 'OK>',
      'ATI': 'ELM327 v1.5>',
      // The K-line failed-search livelock signature — produced with the
      // engine RUNNING (#3575), yet classified probedSilent.
      '0100': 'UNABLE TO CONNECT>',
      'ATDPN': 'A0>',
    };

    Future<Obd2Service> silentBusService({void Function()? onDisconnect}) async {
      final svc = Obd2Service(_MotionOnCloseTransport(
          Map.of(silentResponses), onDisconnect));
      await svc.connect();
      await svc.discoverSupportedPids();
      expect(svc.busProbe, Obd2BusProbeResult.probedSilent,
          reason: 'precondition: the dial result reads as a silent bus');
      return svc;
    }

    ProviderContainer buildContainer(_FakeConnectionWithService connection) {
      final container = ProviderContainer(overrides: [
        obd2ConnectionProvider.overrideWith((_) => connection),
        lastGoodAdapterStoreProvider.overrideWithValue(_FakePinStore(
            const LastGoodAdapter(
                mac: 'D4:7E', transportKind: 'classic', name: 'vLinker FS'))),
        activeVehicleProfileProvider.overrideWith(() => _StubVehicle(null)),
      ]);
      addTearDown(container.dispose);
      return container;
    }

    tearDown(Obd2EngineEvidence.instance.reset);
    tearDown(Obd2VehiclePower.instance.reset); // #3860 — process-wide model

    test('probedSilent WITH fresh engine evidence: one recovery pass, the '
        'link is KEPT — a mid-drive park is refused', () async {
      final svc = await silentBusService();
      final connection = _FakeConnectionWithService(svc);
      final container = buildContainer(connection);
      final sup = container.read(obd2ReconnectProvider.notifier).supervisor;

      Obd2EngineEvidence.instance.noteEngineOn();
      final got = await sup.connect();

      expect(got, same(svc),
          reason: 'evidence of a running engine outranks the silent '
              'verdict — parking here silenced the rest of a real drive');
      expect(sup.state.value, Obd2LinkState.ready);
      expect(svc.isConnected, isTrue);
    });

    test('#4680 silent bus with motion but no engine evidence must not park',
        () async {
      final svc = await silentBusService();
      final container = buildContainer(_FakeConnectionWithService(svc));
      final owner = container.read(obd2ReconnectProvider.notifier);
      Obd2EngineEvidence.instance.reset();
      Obd2VehiclePower.instance.noteMotion();
      expect(await owner.supervisor.connect(), same(svc));
      expect(owner.supervisor.state.value, Obd2LinkState.ready);
      expect(owner.carAsleep, isFalse);
      expect(Obd2VehiclePower.instance.engineRunning, isFalse,
          reason: 'motion is not proof of running engine');
    });

    test('#4680 motion during silent-link close cancels engine-off park',
        () async {
      final svc = await silentBusService(
          onDisconnect: Obd2VehiclePower.instance.noteMotion);
      final container = buildContainer(_FakeConnectionWithService(svc));
      final owner = container.read(obd2ReconnectProvider.notifier);
      Obd2EngineEvidence.instance.reset();
      Obd2VehiclePower.instance.reset();
      expect(await owner.supervisor.connect(), isNull);
      expect(Obd2VehiclePower.instance.motionFresh, isTrue);
      expect(owner.supervisor.state.value, Obd2LinkState.reconnecting);
      expect(owner.carAsleep, isFalse);
    });

    test('probedSilent WITHOUT evidence still parks (battery protection '
        'for a genuinely parked car — unchanged)', () async {
      final svc = await silentBusService();
      final connection = _FakeConnectionWithService(svc);
      final container = buildContainer(connection);
      final sup = container.read(obd2ReconnectProvider.notifier).supervisor;

      Obd2EngineEvidence.instance.reset();
      final got = await sup.connect();

      expect(got, isNull);
      expect(sup.state.value, Obd2LinkState.engineOff);
    });
  });
}

class _MotionOnCloseTransport extends FakeObd2Transport {
  _MotionOnCloseTransport(super.responses, this.onDisconnect);
  final void Function()? onDisconnect;
  @override
  Future<void> disconnect() async {
    onDisconnect?.call();
    await super.disconnect();
  }
}

/// Dial fake whose every path returns one prepared service.
class _FakeConnectionWithService implements Obd2ConnectionService {
  _FakeConnectionWithService(this._service);
  final Obd2Service _service;

  @override
  Future<Obd2Service?> connectByMacTransportAware(
    String mac, {
    String? adapterName,
    bool fallbackToScan = true,
  }) async =>
      _service.isConnected ? _service : null;

  @override
  Future<Obd2Service?> connectByMacClassicDirect(String mac,
          {String? adapterName}) async =>
      _service.isConnected ? _service : null;

  @override
  Future<Obd2Service?> connectByMacDirect(
    String mac, {
    Duration? timeout,
    bool fallbackToScan = true,
    String? adapterName,
  }) async =>
      _service.isConnected ? _service : null;

  @override
  Future<Obd2Service?> connectByMac(
    String mac, {
    Duration timeout = const Duration(seconds: 5),
    String? adapterName,
  }) async =>
      _service.isConnected ? _service : null;

  @override
  Future<Obd2Service?> connectBest() async => _service.isConnected ? _service : null;

  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

/// Records every dial in order; all dials miss (return null) so the
/// #3553 ordering is observable without a live link.
class _FakeConnection implements Obd2ConnectionService {
  final List<String> calls = [];
  final List<String?> classicNames = [];
  final List<String?> bleNames = [];
  final List<bool> bleFallbacks = [];

  @override
  Future<Obd2Service?> connectByMacTransportAware(
    String mac, {
    String? adapterName,
    bool fallbackToScan = true,
  }) async {
    calls.add('transport-aware:$mac');
    return null;
  }

  @override
  Future<Obd2Service?> connectByMacClassicDirect(String mac,
      {String? adapterName}) async {
    calls.add('classic-direct:$mac');
    classicNames.add(adapterName);
    return null;
  }

  @override
  Future<Obd2Service?> connectByMacDirect(
    String mac, {
    Duration? timeout,
    bool fallbackToScan = true,
    String? adapterName,
  }) async {
    calls.add('ble-direct:$mac');
    bleNames.add(adapterName);
    bleFallbacks.add(fallbackToScan);
    return null;
  }

  @override
  Future<Obd2Service?> connectByMac(
    String mac, {
    Duration timeout = const Duration(seconds: 5),
    String? adapterName,
  }) async {
    calls.add('rescan:$mac');
    return null;
  }

  @override
  Future<Obd2Service?> connectBest() async {
    calls.add('connect-best');
    return null;
  }

  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _GatedConnection extends _FakeConnection {
  final first = Completer<Obd2Service?>();
  @override
  Future<Obd2Service?> connectByMacTransportAware(String mac,
      {String? adapterName, bool fallbackToScan = true}) {
    calls.add('transport-aware:$mac');
    return calls.length == 1 ? first.future : Future<Obd2Service?>.value();
  }
}

/// Pin store returning a fixed recall; writes are ignored.
class _FakePinStore implements LastGoodAdapterStore {
  _FakePinStore(this._pinned);
  final LastGoodAdapter? _pinned;

  @override
  LastGoodAdapter? recall() => _pinned;

  @override
  Future<void> record(LastGoodAdapter adapter) async {}

  @override
  noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _StubVehicle extends ActiveVehicleProfile {
  _StubVehicle(this._v);
  final VehicleProfile? _v;
  @override
  VehicleProfile? build() => _v;
}
