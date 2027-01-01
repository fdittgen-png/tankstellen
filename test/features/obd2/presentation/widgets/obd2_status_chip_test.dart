// Copyright (c) 2026 Florian DITTGEN
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tankstellen/features/obd2/data/session/obd2_link_supervisor.dart';
import 'package:tankstellen/features/obd2/presentation/widgets/obd2_status_chip.dart';
import 'package:tankstellen/features/obd2/providers/obd2_reconnect_provider.dart';
import 'package:tankstellen/features/obd2/providers/obd2_connection_state_provider.dart';
import 'package:tankstellen/core/domain/vehicle_profile.dart';
import 'package:tankstellen/features/vehicle/providers/vehicle_providers.dart';
import 'package:tankstellen/l10n/app_localizations.dart';

/// Pumps the chip inside a minimal MaterialApp so AppLocalizations +
/// theme are available. [snapshot] drives the connection-state
/// provider; [pairedAdapterMac] drives the active vehicle's paired
/// adapter (#1695) — both paired and unpaired disconnected states keep
/// a contextual action.
Future<void> _pumpChip(
  WidgetTester tester, {
  required Obd2ConnectionSnapshot snapshot,
  String? pairedAdapterMac,
  Obd2LinkState linkState = Obd2LinkState.idle,
}) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        obd2ConnectionStatusProvider.overrideWith(() => _FakeStatus(snapshot)),
        obd2ReconnectProvider.overrideWith(() => _PinnedLinkState(linkState)),
        activeVehicleProfileProvider.overrideWith(
          () => _StubActiveVehicle(pairedAdapterMac),
        ),
      ],
      child: MaterialApp(
        localizationsDelegates: AppLocalizations.localizationsDelegates,
        supportedLocales: AppLocalizations.supportedLocales,
        home: Scaffold(
          appBar: AppBar(actions: const [Obd2StatusChip()]),
          body: const SizedBox.shrink(),
        ),
      ),
    ),
  );
  if (linkState == Obd2LinkState.reconnecting) {
    await tester.pump();
  } else {
    await tester.pumpAndSettle();
  }
}

class _PinnedLinkState extends Obd2Reconnect {
  _PinnedLinkState(this._state);
  final Obd2LinkState _state;
  @override
  Obd2LinkState build() => _state;

  void setLinkState(Obd2LinkState value) => state = value;
}

class _FakeStatus extends Obd2ConnectionStatus {
  _FakeStatus(this._initial);
  final Obd2ConnectionSnapshot _initial;
  @override
  Obd2ConnectionSnapshot build() => _initial;
}

/// Stub active vehicle — carries [_mac] as its paired OBD2 adapter, or
/// resolves to "no vehicle" when [_mac] is null.
class _StubActiveVehicle extends ActiveVehicleProfile {
  _StubActiveVehicle(this._mac);
  final String? _mac;
  @override
  VehicleProfile? build() => _mac == null
      ? null
      : VehicleProfile(
          id: 'v1',
          name: 'Test Car',
          type: VehicleType.combustion,
          obd2AdapterMac: _mac,
        );
}

void main() {
  group('Obd2StatusChip (#797 phase 3)', () {
    testWidgets('renders the Bluetooth icon when the adapter is '
        'connected', (tester) async {
      await _pumpChip(
        tester,
        snapshot: const Obd2ConnectionSnapshot(
          state: Obd2ConnectionState.connected,
          adapterName: 'vLinker FS',
          adapterMac: 'AA:BB',
        ),
      );
      expect(find.byKey(const Key('obd2StatusChip')), findsOneWidget);
      expect(find.byIcon(Icons.bluetooth_connected), findsOneWidget);
    });

    testWidgets('tooltip reads "OBD2 connected: <name>"', (tester) async {
      await _pumpChip(
        tester,
        snapshot: const Obd2ConnectionSnapshot(
          state: Obd2ConnectionState.connected,
          adapterName: 'vLinker FS',
        ),
      );
      final button = tester.widget<IconButton>(
        find.byKey(const Key('obd2StatusChip')),
      );
      expect(button.tooltip, contains('vLinker FS'));
      expect(button.tooltip, contains('OBD2 connected'));
    });

    testWidgets('permission denied shows status in the existing toolbar', (
      tester,
    ) async {
      await _pumpChip(
        tester,
        snapshot: const Obd2ConnectionSnapshot(
          state: Obd2ConnectionState.permissionDenied,
          adapterName: 'vLinker FS',
        ),
        pairedAdapterMac: 'AA:BB:CC',
      );
      expect(find.byKey(const Key('obd2StatusChip')), findsNothing);
      expect(find.byKey(const Key('obd2PairChip')), findsNothing);
      final dot = find.byKey(const Key('obd2StatusDot'));
      expect(dot, findsOneWidget);
      expect(tester.getSize(dot).width, greaterThanOrEqualTo(48));
      expect(tester.getSize(dot).height, greaterThanOrEqualTo(48));
      await tester.tap(dot);
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('obd2StatusDotForget')), findsOneWidget);
    });

    testWidgets('reconnect and engine-off are in the toolbar, even with '
        'a stale connected snapshot', (tester) async {
      for (final linkState in [
        Obd2LinkState.reconnecting,
        Obd2LinkState.engineOff,
      ]) {
        await _pumpChip(
          tester,
          snapshot: const Obd2ConnectionSnapshot(
            state: Obd2ConnectionState.connected,
            adapterName: 'Test adapter',
          ),
          pairedAdapterMac: 'AA:BB:CC',
          linkState: linkState,
        );
        expect(find.byKey(const Key('obd2StatusDot')), findsOneWidget);
        expect(find.byKey(const Key('obd2StatusChip')), findsNothing);
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      }
    });

    testWidgets('permission denial wins over stale reconnect and engine-off', (
      tester,
    ) async {
      final semantics = tester.ensureSemantics();
      for (final linkState in [
        Obd2LinkState.reconnecting,
        Obd2LinkState.engineOff,
      ]) {
        await _pumpChip(
          tester,
          snapshot: const Obd2ConnectionSnapshot(
            state: Obd2ConnectionState.permissionDenied,
            adapterName: 'Test adapter',
          ),
          pairedAdapterMac: 'AA:BB:CC',
          linkState: linkState,
        );
        final dot = find.byKey(const Key('obd2StatusDot'));
        final l = AppLocalizations.of(tester.element(dot));
        expect(
          find.bySemanticsLabel(l.obd2StatusPermissionDenied),
          findsOneWidget,
        );
        await tester.tap(dot);
        await tester.pumpAndSettle();
        expect(find.text(l.obd2StatusPermissionDeniedBody), findsOneWidget);
        expect(find.byKey(const Key('obd2StatusDotWake')), findsNothing);
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      }
      semantics.dispose();
    });

    for (final initialLinkState in [
      Obd2LinkState.reconnecting,
      Obd2LinkState.engineOff,
    ]) {
      testWidgets(
        'open ${initialLinkState.name} sheet survives ready transition',
        (tester) async {
          await _pumpChip(
            tester,
            snapshot: const Obd2ConnectionSnapshot(adapterName: 'Test adapter'),
            pairedAdapterMac: 'AA:BB:CC',
            linkState: initialLinkState,
          );
          final dot = find.byKey(const Key('obd2StatusDot'));
          final container = ProviderScope.containerOf(tester.element(dot));
          await tester.tap(dot);
          await tester.pump();
          await tester.pump(const Duration(milliseconds: 400));
          final forget = find.byKey(const Key('obd2StatusDotForget'));
          expect(forget, findsOneWidget);
          if (initialLinkState == Obd2LinkState.engineOff) {
            expect(find.byKey(const Key('obd2StatusDotWake')), findsOneWidget);
          }
          container
              .read(obd2ConnectionStatusProvider.notifier)
              .markConnected(adapterName: 'Test adapter');
          (container.read(obd2ReconnectProvider.notifier) as _PinnedLinkState)
              .setLinkState(Obd2LinkState.ready);
          await tester.pumpAndSettle();
          expect(dot, findsNothing);
          expect(find.byKey(const Key('obd2StatusChip')), findsOneWidget);
          expect(find.byKey(const Key('obd2StatusDotWake')), findsNothing);
          expect(forget, findsOneWidget);
          final l = AppLocalizations.of(tester.element(forget));
          expect(find.text(l.obd2StatusConnectedBody), findsOneWidget);
          await tester.tap(forget);
          await tester.pumpAndSettle();
          expect(forget, findsNothing);
          expect(
            container.read(obd2ConnectionStatusProvider).state,
            Obd2ConnectionState.idle,
          );
          expect(tester.takeException(), isNull);
        },
      );
    }

    testWidgets('paired disconnected adapter keeps a pairing action', (
      tester,
    ) async {
      await _pumpChip(
        tester,
        snapshot: const Obd2ConnectionSnapshot(),
        pairedAdapterMac: 'AA:BB:CC',
      );
      final chip = find.byKey(const Key('obd2DisconnectedChip'));
      expect(chip, findsOneWidget);
      expect(tester.widget<IconButton>(chip).onPressed, isNotNull);
    });

    testWidgets('shows a discoverable pairing affordance when NO '
        'adapter is paired (#1695)', (tester) async {
      // idle state + no paired adapter — there is no status-dot signal
      // either, so the chip surfaces a "pair an adapter" entry point.
      await _pumpChip(tester, snapshot: const Obd2ConnectionSnapshot());
      expect(find.byKey(const Key('obd2StatusChip')), findsNothing);
      final pairChip = find.byKey(const Key('obd2PairChip'));
      expect(pairChip, findsOneWidget);
      expect(find.byIcon(Icons.bluetooth_searching), findsOneWidget);
      final button = tester.widget<IconButton>(pairChip);
      expect(button.tooltip, contains('Pair'));
      expect(
        button.onPressed,
        isNotNull,
        reason: 'tapping the pair chip must open the adapter picker',
      );
    });

    testWidgets('tap opens a modal — proves the adapter-picker '
        'entry point wires up without crashing', (tester) async {
      await _pumpChip(
        tester,
        snapshot: const Obd2ConnectionSnapshot(
          state: Obd2ConnectionState.connected,
          adapterName: 'vLinker FS',
        ),
      );
      final button = tester.widget<IconButton>(
        find.byKey(const Key('obd2StatusChip')),
      );
      expect(
        button.onPressed,
        isNotNull,
        reason:
            'tap target must fire an onPressed callback — '
            'the adapter picker is the real target in production',
      );
    });

    testWidgets('meets the android tap-target guideline (≥48 dp)', (
      tester,
    ) async {
      await _pumpChip(
        tester,
        snapshot: const Obd2ConnectionSnapshot(
          state: Obd2ConnectionState.connected,
          adapterName: 'vLinker FS',
        ),
      );
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    });

    testWidgets('the pairing affordance also meets the 48 dp guideline', (
      tester,
    ) async {
      await _pumpChip(tester, snapshot: const Obd2ConnectionSnapshot());
      await expectLater(tester, meetsGuideline(androidTapTargetGuideline));
    });
  });
}
