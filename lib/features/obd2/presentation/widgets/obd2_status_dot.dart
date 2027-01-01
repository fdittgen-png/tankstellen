// Copyright (c) 2026 Florian DITTGEN
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../core/theme/dark_mode_colors.dart';
import '../../../../l10n/app_localizations.dart';
import '../../data/session/obd2_link_supervisor.dart';
import '../../providers/obd2_connection_state_provider.dart';
import '../../providers/obd2_reconnect_provider.dart';

/// Compact contextual OBD2 connection indicator (#784, #4678).
///
/// Sits in the existing vehicle toolbar, never above the system status bar.
/// Renders as zero-size when no status needs attention.
///
/// Colours:
/// - green  = connected
/// - amber (pulsing) = idle auto-reconnect in flight (#3505 — the AMBIENT
///   replacement for the app-wide "Reconnecting…" strip)
/// - red    = permission denied
/// - hidden = idle (no saved adapter)
class Obd2StatusDot extends ConsumerWidget {
  const Obd2StatusDot({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final snapshot = ref.watch(obd2ConnectionStatusProvider);
    // #3505 — the idle reconnect loop surfaces HERE (pulsing amber +
    // the spoken/semantics label), not as an app-wide strip.
    final linkState = ref.watch(obd2ReconnectProvider);
    final (reconnecting, engineOff) = _linkPresentation(snapshot, linkState);
    // #3570 — the parked engineOff state was invisible: no dot case, so
    // the user drove with no hint that auto-reconnect was paused.
    if (!snapshot.hasVisibleIndicator && !reconnecting && !engineOff) {
      return const SizedBox.shrink();
    }
    final l = AppLocalizations.of(context);
    var (color, semanticsLabel) = _styleFor(context, snapshot, l);
    if (engineOff) {
      color = Colors.grey;
      semanticsLabel = l.obd2StatusEngineOff;
    }
    if (reconnecting) {
      color = Colors.amber;
      semanticsLabel = l.obd2ReconnectInProgress;
    }
    final dot = Container(
      width: 10,
      height: 10,
      decoration: BoxDecoration(color: color, shape: BoxShape.circle),
    );
    return Semantics(
      label: semanticsLabel,
      button: true,
      child: InkWell(
        key: const Key('obd2StatusDot'),
        customBorder: const CircleBorder(),
        onTap: () => _openSheet(context),
        child: SizedBox(
          width: 48,
          height: 48,
          child: Center(child: reconnecting ? _PulsingDot(child: dot) : dot),
        ),
      ),
    );
  }

  // A denied permission needs user action, even when the supervisor has
  // not yet left an earlier reconnect or engine-off state.
  (bool, bool) _linkPresentation(
    Obd2ConnectionSnapshot snapshot,
    Obd2LinkState linkState,
  ) {
    final denied = snapshot.state == Obd2ConnectionState.permissionDenied;
    return (
      !denied && linkState == Obd2LinkState.reconnecting,
      !denied && linkState == Obd2LinkState.engineOff,
    );
  }

  (Color, String) _styleFor(
    BuildContext context,
    Obd2ConnectionSnapshot s,
    AppLocalizations l,
  ) {
    switch (s.state) {
      case Obd2ConnectionState.connected:
        return (DarkModeColors.success(context), l.obd2StatusConnected);
      case Obd2ConnectionState.permissionDenied:
        return (DarkModeColors.error(context), l.obd2StatusPermissionDenied);
      case Obd2ConnectionState.idle:
        // Never reached — guarded by hasVisibleIndicator above.
        return (Colors.grey, '');
    }
  }

  void _openSheet(BuildContext context) {
    unawaited(
      showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        // The toolbar may replace the dot while this modal is open. The
        // modal owns its ref and follows the current state, not the
        // potentially disposed opening widget or its stale snapshot.
        builder: (_) => Consumer(
          builder: (ctx, sheetRef, _) {
            final l = AppLocalizations.of(ctx);
            final snapshot = sheetRef.watch(obd2ConnectionStatusProvider);
            final linkState = sheetRef.watch(obd2ReconnectProvider);
            final (reconnecting, engineOff) = _linkPresentation(
              snapshot,
              linkState,
            );
            final name = snapshot.adapterName ?? l.obd2StatusNoAdapter;
            final mac = snapshot.adapterMac;
            return SafeArea(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(name, style: Theme.of(ctx).textTheme.titleMedium),
                    if (mac != null) ...[
                      const SizedBox(height: 4),
                      Text(mac, style: Theme.of(ctx).textTheme.bodySmall),
                    ],
                    const SizedBox(height: 12),
                    Text(
                      engineOff
                          ? l.obd2StatusEngineOffBody
                          : reconnecting
                          ? l.obd2ReconnectInProgress
                          : _description(snapshot.state, l),
                      style: Theme.of(ctx).textTheme.bodyMedium,
                    ),
                    const SizedBox(height: 16),
                    Wrap(
                      alignment: WrapAlignment.end,
                      spacing: 8,
                      runSpacing: 4,
                      children: [
                        TextButton(
                          key: const Key('obd2StatusDotForget'),
                          onPressed: () {
                            sheetRef
                                .read(obd2ConnectionStatusProvider.notifier)
                                .markIdle();
                            Navigator.of(ctx).pop();
                          },
                          child: Text(l.obd2StatusForget),
                        ),
                        if (engineOff)
                          FilledButton(
                            key: const Key('obd2StatusDotWake'),
                            onPressed: () {
                              // #3570 — manual exit from the engineOff park:
                              // wake() re-arms the supervisor and dials.
                              sheetRef
                                  .read(obd2ReconnectProvider.notifier)
                                  .supervisor
                                  .wake();
                              Navigator.of(ctx).pop();
                            },
                            child: Text(l.obd2StatusReconnectNow),
                          ),
                      ],
                    ),
                  ],
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  String _description(Obd2ConnectionState s, AppLocalizations l) {
    switch (s) {
      case Obd2ConnectionState.connected:
        return l.obd2StatusConnectedBody;
      case Obd2ConnectionState.permissionDenied:
        return l.obd2StatusPermissionDeniedBody;
      case Obd2ConnectionState.idle:
        return '';
    }
  }
}

/// #3505 — gentle opacity pulse for the reconnecting dot: ambient enough
/// to ignore, alive enough to say "the app is on it". Pure animation
/// wrapper so the dot widget itself stays a ConsumerWidget.
class _PulsingDot extends StatefulWidget {
  final Widget child;

  const _PulsingDot({required this.child});

  @override
  State<_PulsingDot> createState() => _PulsingDotState();
}

class _PulsingDotState extends State<_PulsingDot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  )..repeat(reverse: true);

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
    opacity: Tween<double>(
      begin: 0.35,
      end: 1,
    ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeInOut)),
    child: widget.child,
  );
}
