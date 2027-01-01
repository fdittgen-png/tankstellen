// Copyright (c) 2026 Florian DITTGEN
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tankstellen/features/obd2/presentation/widgets/obd2_auto_reset.dart';
import 'package:tankstellen/features/obd2/data/session/obd2_link_supervisor.dart';
import 'package:tankstellen/features/obd2/providers/obd2_reconnect_provider.dart';

import '../../../../helpers/pump_app.dart';

// Observe the actual automatic request, not an outcome snackbar which
// used to falsely label an unattempted reset as completed.
class _FakeReconnect extends Obd2Reconnect {
  final requests = <bool>[];
  @override
  Obd2LinkState build() => Obd2LinkState.reconnecting;
  @override
  bool get carAsleep => false;
  @override
  Future<bool> resetConnection({bool automatic = false,
      void Function()? onChipResetConfirmed}) async {
    requests.add(automatic);
    return false;
  }
}

void main() {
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
