// Copyright (c) 2026 Florian DITTGEN
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:tankstellen/features/trips/presentation/widgets/recording_app_bar_actions.dart';
import 'package:tankstellen/l10n/app_localizations.dart';

/// #2764 — the trip-recording AppBar dropped from 5 inline IconButtons
/// (which truncated the title to "Enr…") to 2 primary actions
/// (Pause + Stop) plus a single overflow kebab holding Pin / Help / PiP.
///
/// These tests pin the new shape: Pause + Stop visible, the
/// `recording_overflow_menu` kebab present, and opening it surfaces
/// Pin / Help / (PiP when supported) — each still firing its callback.
void main() {
  /// A captured-callback record so each item can prove it fires.
  late List<String> fired;

  Widget harness({
    bool pinned = false,
    bool pipSupported = true,
    bool isActive = true,
    bool isConnecting = false,
    bool isPaused = false,
    bool stopping = false,
  }) {
    return MaterialApp(
      localizationsDelegates: AppLocalizations.localizationsDelegates,
      supportedLocales: AppLocalizations.supportedLocales,
      home: Scaffold(
        // A real AppBar with a long title so we can prove the title is
        // NOT truncated once the actions collapse to 3 trailing items.
        appBar: AppBar(
          title: const Text(
            'Enregistrement du trajet en cours',
            key: Key('recordingTitle'),
          ),
          actions: [
            RecordingAppBarActions(
              pinned: pinned,
              pipSupported: pipSupported,
              isActive: isActive,
              isConnecting: isConnecting,
              isPaused: isPaused,
              stopping: stopping,
              onTogglePin: () => fired.add('pin'),
              onShowPinHelp: () => fired.add('help'),
              onEnterPip: () => fired.add('pip'),
              onTogglePause: () => fired.add('pause'),
              onStop: () => fired.add('stop'),
              onResetConnection: () => fired.add('reset'),
            ),
          ],
        ),
      ),
    );
  }

  setUp(() => fired = <String>[]);

  Future<void> openKebab(WidgetTester tester) async {
    await tester.tap(find.byKey(const Key('recording_overflow_menu')));
    await tester.pumpAndSettle();
  }

  group('RecordingAppBarActions (#2764)', () {
    testWidgets('Pause + Stop are primary; kebab present; title not truncated',
        (tester) async {
      await tester.pumpWidget(harness());
      await tester.pumpAndSettle();

      expect(find.byKey(const Key('tripPauseButton')), findsOneWidget);
      expect(find.byKey(const Key('tripStopButton')), findsOneWidget);
      expect(find.byKey(const Key('recording_overflow_menu')), findsOneWidget);

      // The full title renders (no clipping to "Enr…"). Reading the
      // RenderParagraph proves the text wasn't replaced by an ellipsis
      // run.
      final para = tester.renderObject<RenderParagraph>(
        find.descendant(
          of: find.byKey(const Key('recordingTitle')),
          matching: find.byType(RichText),
        ),
      );
      expect(para.text.toPlainText(),
          'Enregistrement du trajet en cours');
      expect(tester.takeException(), isNull,
          reason: 'no overflow with only 3 trailing actions');
    });

    testWidgets('Pin / Help / PiP live inside the kebab and each fires',
        (tester) async {
      await tester.pumpWidget(harness(pipSupported: true));
      await tester.pumpAndSettle();

      // Folded away until the kebab opens.
      expect(find.byKey(const Key('tripPinButton')), findsNothing);
      expect(find.byKey(const Key('tripPinHelpButton')), findsNothing);
      expect(find.byKey(const Key('tripMinimiseButton')), findsNothing);

      await openKebab(tester);
      expect(find.byKey(const Key('tripPinButton')), findsOneWidget);
      expect(find.byKey(const Key('tripPinHelpButton')), findsOneWidget);
      expect(find.byKey(const Key('tripMinimiseButton')), findsOneWidget);

      // Pin fires.
      await tester.tap(find.byKey(const Key('tripPinButton')));
      await tester.pumpAndSettle();
      expect(fired, ['pin']);

      // Help fires.
      await openKebab(tester);
      await tester.tap(find.byKey(const Key('tripPinHelpButton')));
      await tester.pumpAndSettle();
      expect(fired, ['pin', 'help']);

      // PiP fires.
      await openKebab(tester);
      await tester.tap(find.byKey(const Key('tripMinimiseButton')));
      await tester.pumpAndSettle();
      expect(fired, ['pin', 'help', 'pip']);
    });

    testWidgets('PiP item is absent when PiP is unsupported', (tester) async {
      await tester.pumpWidget(harness(pipSupported: false));
      await tester.pumpAndSettle();
      await openKebab(tester);

      expect(find.byKey(const Key('tripPinButton')), findsOneWidget);
      expect(find.byKey(const Key('tripPinHelpButton')), findsOneWidget);
      expect(find.byKey(const Key('tripMinimiseButton')), findsNothing,
          reason: 'PiP only renders where the platform can host it');
    });

    testWidgets('Pause + Stop fire their callbacks', (tester) async {
      await tester.pumpWidget(harness());
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('tripPauseButton')));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('tripStopButton')));
      await tester.pumpAndSettle();
      expect(fired, ['pause', 'stop']);
    });

    testWidgets('Pause + Stop are disabled when the trip is not active',
        (tester) async {
      await tester.pumpWidget(harness(isActive: false));
      await tester.pumpAndSettle();

      final pause =
          tester.widget<IconButton>(find.byKey(const Key('tripPauseButton')));
      final stop =
          tester.widget<IconButton>(find.byKey(const Key('tripStopButton')));
      expect(pause.onPressed, isNull);
      expect(stop.onPressed, isNull);
    });

    testWidgets('saving disables Pause, Stop and Reset', (tester) async {
      await tester.pumpWidget(harness(stopping: true));
      await tester.pumpAndSettle();
      for (final key in ['tripPauseButton', 'tripStopButton']) {
        expect(tester.widget<IconButton>(find.byKey(Key(key))).onPressed, isNull);
      }
      await openKebab(tester);
      final reset = tester.widget<PopupMenuItem<Object?>>(
        find.byKey(const Key('tripResetConnectionButton')),
      );
      expect(reset.enabled, isFalse);
      expect(fired, isEmpty);
    });

    testWidgets('pin item reflects the pinned state (filled icon + Unpin '
        'semantics)', (tester) async {
      await tester.pumpWidget(harness(pinned: true));
      await tester.pumpAndSettle();

      final handle = tester.ensureSemantics();
      await openKebab(tester);

      expect(
        find.descendant(
          of: find.byKey(const Key('tripPinButton')),
          matching: find.byIcon(Icons.push_pin),
        ),
        findsOneWidget,
        reason: 'pinned → filled push-pin icon',
      );
      expect(find.bySemanticsLabel('Unpin recording form'), findsOneWidget);
      handle.dispose();
    });
    testWidgets('Reset-connection item (#3678) lives in the kebab and '
        'fires — including while CONNECTING (isActive false), the hung '
        'start it exists for', (tester) async {
      await tester.pumpWidget(harness(isActive: false, isConnecting: true));
      await openKebab(tester);

      final reset = find.byKey(const Key('tripResetConnectionButton'));
      expect(reset, findsOneWidget);
      expect(find.text('Reset connection'), findsOneWidget);
      await tester.tap(reset);
      await tester.pumpAndSettle();
      expect(fired, contains('reset'));
    });

  });
}
