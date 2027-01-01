// Copyright (c) 2026 Florian DITTGEN
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:tankstellen/features/obd2/presentation/obd2_connection_reset_action.dart';
import 'package:tankstellen/features/obd2/presentation/widgets/obd2_auto_reset.dart';
import 'package:tankstellen/features/obd2/data/session/obd2_link_supervisor.dart';
import 'package:tankstellen/features/obd2/providers/obd2_reconnect_provider.dart';

import '../../../../helpers/pump_app.dart';

// Observe the actual automatic request, not an outcome snackbar which
// used to falsely label an unattempted reset as completed.
class _FakeReconnect extends Obd2Reconnect {
  _FakeReconnect({this.status = Obd2LinkState.reconnecting,
    this.asleep = false, this.linked = false});
  final Obd2LinkState status;
  final bool asleep, linked;
  final requests = <bool>[];
  @override
  Obd2LinkState build() => status;
  @override
  bool get carAsleep => asleep;
  @override
  Future<bool> resetConnection({bool automatic = false,
      void Function()? onChipResetConfirmed}) async {
    requests.add(automatic);
    return linked;
  }
}

void main() {
  group('manual reset reports actual result (#4680)', () {
    for (final (owner, message, called) in [
      (_FakeReconnect(asleep: true), 'Engine is off — start it to reconnect', false),
      (_FakeReconnect(linked: true, status: Obd2LinkState.ready),
          'Adapter reset — connection re-established', true),
      (_FakeReconnect(status: Obd2LinkState.engineOff),
          'Start the engine to reconnect', true),
      (_FakeReconnect(status: Obd2LinkState.userDisconnected),
          'The OBD2 adapter disconnected. Reconnect and try again.', true),
    ]) {
      testWidgets(message, (tester) async {
        await pumpApp(tester, Consumer(builder: (context, ref, _) =>
            TextButton(
                onPressed: () => runObd2ConnectionReset(context, ref),
                child: const Text('Reset'))),
            overrides: [obd2ReconnectProvider.overrideWith(() => owner)]);
        await tester.tap(find.text('Reset'));
        await tester.pumpAndSettle();
        expect(find.text(message), findsOneWidget);
        expect(owner.requests, called ? [false] : isEmpty);
      });
    }
  });

  group('Obd2AutoReset (#3963)', () {
    testWidgets('runs the reset by itself after the delay, once', (
      tester,
    ) async {
      final owner = _FakeReconnect();
      await pumpApp(
        tester,
        const Obd2AutoReset(
          armed: true,
          delay: Duration(milliseconds: 300),
        ),
        overrides: [obd2ReconnectProvider.overrideWith(() => owner)],
        settle: false,
      );

      // Before the delay: the pending line, and nothing has run.
      expect(find.byKey(const Key('obd2AutoResetPending')), findsOneWidget);
      expect(owner.requests, isEmpty);

      await tester.pump(const Duration(milliseconds: 300));
      await tester.pump();
      expect(owner.requests, [true]);
      expect(find.byType(SnackBar), findsNothing);
      // Having fired, the pending line is gone — the episode is spent.
      expect(find.byKey(const Key('obd2AutoResetPending')), findsNothing);

      // It does NOT loop: the supervisor owns the retries from here.
      await tester.pump(const Duration(seconds: 2));
      expect(owner.requests, [true]);
      expect(find.byType(SnackBar), findsNothing);
    });

    testWidgets('disarmed, it neither shows a line nor runs', (tester) async {
      final owner = _FakeReconnect();
      await pumpApp(
        tester,
        const Obd2AutoReset(
          armed: false,
          delay: Duration(milliseconds: 100),
        ),
        overrides: [obd2ReconnectProvider.overrideWith(() => owner)],
        settle: false,
      );

      await tester.pump(const Duration(milliseconds: 300));
      expect(find.byKey(const Key('obd2AutoResetPending')), findsNothing);
      expect(owner.requests, isEmpty);
    });

    testWidgets('a link that heals before the delay never triggers a reset', (
      tester,
    ) async {
      final armed = ValueNotifier<bool>(true);
      addTearDown(armed.dispose);
      final owner = _FakeReconnect();
      await pumpApp(
        tester,
        ValueListenableBuilder<bool>(
          valueListenable: armed,
          builder: (_, value, _) => Obd2AutoReset(
            armed: value,
            delay: const Duration(milliseconds: 300),
          ),
        ),
        overrides: [obd2ReconnectProvider.overrideWith(() => owner)],
        settle: false,
      );

      await tester.pump(const Duration(milliseconds: 150));
      armed.value = false; // recovered
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 400));
      expect(owner.requests, isEmpty);
    });

    testWidgets('the NEXT drop re-arms it', (tester) async {
      final armed = ValueNotifier<bool>(true);
      addTearDown(armed.dispose);
      final owner = _FakeReconnect();
      await pumpApp(
        tester,
        ValueListenableBuilder<bool>(
          valueListenable: armed,
          builder: (_, value, _) => Obd2AutoReset(
            armed: value,
            delay: const Duration(milliseconds: 200),
          ),
        ),
        overrides: [obd2ReconnectProvider.overrideWith(() => owner)],
        settle: false,
      );

      await tester.pump(const Duration(milliseconds: 200));
      await tester.pump();
      expect(owner.requests, [true]);
      expect(find.byType(SnackBar), findsNothing);

      // Episode over, then a fresh drop.
      armed.value = false;
      await tester.pump();
      armed.value = true;
      await tester.pump();
      expect(find.byKey(const Key('obd2AutoResetPending')), findsOneWidget);

      await tester.pump(const Duration(milliseconds: 200));
      await tester.pump();
      expect(owner.requests, [true, true]);
      expect(find.byType(SnackBar), findsNothing);
    });
  });
}
