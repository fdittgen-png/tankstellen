// Copyright (c) 2026 Florian DITTGEN
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../../l10n/app_localizations.dart';
import '../../../vehicle/providers/vehicle_providers.dart';
import '../../data/session/obd2_link_supervisor.dart';
import '../../providers/obd2_connection_state_provider.dart';
import '../../providers/obd2_reconnect_provider.dart';
import 'obd2_adapter_picker.dart';
import 'obd2_status_dot.dart';

/// Existing vehicle toolbar's OBD2 connection action (#797, #4678).
/// Connected: Bluetooth icon and pairing sheet. Reconnecting, permission
/// denied or engine-off: the status dot and its contextual details, without
/// an extra global strip. Unconfigured: the pairing action.
class Obd2StatusChip extends ConsumerWidget {
  const Obd2StatusChip({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final snapshot = ref.watch(obd2ConnectionStatusProvider);
    final linkState = ref.watch(obd2ReconnectProvider);
    if (linkState == Obd2LinkState.reconnecting ||
        linkState == Obd2LinkState.engineOff ||
        snapshot.state == Obd2ConnectionState.permissionDenied) {
      return const Obd2StatusDot();
    }
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);

    if (snapshot.state == Obd2ConnectionState.connected) {
      final name = snapshot.adapterName ?? '';
      final tooltip = l.obd2ConnectedTooltip(name);
      return IconButton(
        key: const Key('obd2StatusChip'),
        tooltip: tooltip,
        icon: Icon(
          Icons.bluetooth_connected,
          size: 16,
          color: theme.colorScheme.primary,
        ),
        // Shrink the hit region to keep the icon visually compact but
        // leave the real tap target at 48 dp so
        // androidTapTargetGuideline still passes.
        constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
        padding: EdgeInsets.zero,
        onPressed: () => showObd2AdapterPicker(context),
      );
    }

    // #1695 — not connected. When no adapter is paired to the active
    // vehicle, surface a discoverable "pair adapter" entry. Keep an
    // existing adapter accessible even when it is temporarily disconnected.
    final pairedMac = ref.watch(activeVehicleProfileProvider)?.obd2AdapterMac;
    if (pairedMac != null && pairedMac.isNotEmpty) {
      return IconButton(
        key: const Key('obd2DisconnectedChip'),
        tooltip: l.obd2ErrorDisconnected,
        icon: Icon(
          Icons.bluetooth_disabled,
          size: 16,
          color: theme.colorScheme.onSurfaceVariant,
        ),
        constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
        padding: EdgeInsets.zero,
        onPressed: () => showObd2AdapterPicker(context),
      );
    }
    return IconButton(
      key: const Key('obd2PairChip'),
      tooltip: l.obd2PairChipTooltip,
      icon: Icon(
        Icons.bluetooth_searching,
        size: 16,
        color: theme.colorScheme.onSurfaceVariant,
      ),
      constraints: const BoxConstraints(minWidth: 48, minHeight: 48),
      padding: EdgeInsets.zero,
      onPressed: () => showObd2AdapterPicker(context),
    );
  }
}
