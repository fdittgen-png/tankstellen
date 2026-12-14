// Copyright (c) 2026 Florian DITTGEN
// SPDX-License-Identifier: AGPL-3.0-or-later

import 'package:flutter/material.dart';

import '../../../../l10n/app_localizations.dart';
import '../../data/obd2_diagnostics_summary.dart';
import '../../data/obd2_session_diagnostic.dart';
import '../../data/obd2_trip_evidence.dart';
import '../../data/protocol/frame_decode.dart';
import 'obd2_init_transcript_section.dart';
import 'obd2_trip_evidence_card.dart';
import 'obd2_reconnect_section.dart';

/// Read-only inspector card for one OBD2 communication-health session
/// (#2470, TAIL of Epic #2463) — the dev-tools analogue of
/// `GpsDiagnosticsCard`.
///
/// Renders the current [Obd2SessionDiagnostic] when [enabled] (the
/// `Obd2CommDiagnostics.instance.enabled` / `Feature.debugMode` gate) and
/// a session has been captured. When developer mode is off, or no session
/// exists yet, it renders a compact empty state instead — so a production
/// build (gate off) never shows a populated card.
///
/// The card is purely presentational. All math (per-PID worst-first
/// ordering, tri-state tally, per-tier rollup, header triple) lives in the
/// pure [computeObd2DiagnosticsSummary] helper so tests can assert the
/// numbers without pumping a widget tree.
///
/// Like `GpsDiagnosticsCard` it collapses by default; the collapsed header
/// gives the at-a-glance completeness · duty · drops triple and the
/// expanded body surfaces the full per-section breakdown the developer
/// clicks for.
class Obd2DiagnosticsCard extends StatelessWidget {
  /// The session to render — the live or last-finished
  /// `Obd2CommDiagnostics.snapshot()`.
  final Obd2SessionDiagnostic session;

  /// Whether the diagnostics collector is armed
  /// (`Obd2CommDiagnostics.instance.enabled`). When false the card always
  /// renders the empty state regardless of [session].
  final bool enabled;

  /// #3824 — what the TRIP RECORD proves about its OBD2 session, independent
  /// of the per-PID instrument.
  ///
  /// Without this the card printed "no OBD2 session recorded" on a trip with
  /// 324 engine samples at 99.7% coverage, because it treated a missing PID
  /// diagnostic as proof that nothing was recorded. Those are different
  /// facts, and only this one can answer the first question.
  final Obd2TripEvidence? tripEvidence;

  const Obd2DiagnosticsCard({
    super.key,
    required this.session,
    this.enabled = true,
    this.tripEvidence,
  });

  @override
  Widget build(BuildContext context) {
    final l = AppLocalizations.of(context);
    final theme = Theme.of(context);
    final summary = enabled
        ? computeObd2DiagnosticsSummary(session)
        : Obd2DiagnosticsSummary.empty;

    final title = l.obd2DiagnosticsTitle;

    if (!summary.presentable) {
      // The trip may still prove a healthy session even with no per-PID
      // diagnostic; say what actually happened rather than denying it.
      final evidence = tripEvidence;
      if (evidence != null && evidence.hasObd2) {
        return Obd2TripEvidenceCard(evidence: evidence);
      }
      return Card(
        margin: const EdgeInsets.fromLTRB(12, 8, 12, 8),
        child: ListTile(
          key: const Key('obd2_diagnostics_empty'),
          leading: const Icon(Icons.bluetooth_disabled_outlined),
          title: Text(title, style: theme.textTheme.titleMedium),
          subtitle: Text(
            l.obd2DiagnosticsEmpty,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ),
      );
    }

    final headerLine = l.obd2DiagnosticsHeader(
      summary.completenessPercent.toString(),
      summary.activeDutyPercent.toString(),
      summary.drops,
    );

    return Card(
      margin: const EdgeInsets.fromLTRB(12, 8, 12, 8),
      child: ExpansionTile(
        // Stable selector for widget tests.
        key: const Key('obd2_diagnostics_tile'),
        leading: CircleAvatar(
          backgroundColor: theme.colorScheme.primaryContainer,
          foregroundColor: theme.colorScheme.onPrimaryContainer,
          child: const Icon(Icons.monitor_heart_outlined),
        ),
        initiallyExpanded: false,
        tilePadding: const EdgeInsets.symmetric(horizontal: 16),
        childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 16),
        title: Text(title, style: theme.textTheme.titleMedium),
        subtitle: Text(
          headerLine,
          style: theme.textTheme.bodySmall?.copyWith(
            color: theme.colorScheme.onSurfaceVariant,
          ),
        ),
        children: [
          _adapterSection(context, l, theme),
          _connectionSection(context, l, theme, summary),
          if (summary.reconnectAttemptCount > 0 ||
              summary.transitionCount > 0 ||
              summary.fallbackActivated)
            Obd2ReconnectSection(summary: summary),
          _pidSection(context, l, theme, summary),
          _schedulerSection(context, l, theme),
          _completenessSection(context, l, theme, summary),
          _supportSection(context, l, theme, summary),
          if (summary.fuelTotal > 0) _fuelSection(context, l, theme, summary),
          if (session.initTranscript.isNotEmpty)
            Obd2InitTranscriptSection(
              session: session,
              supportedCount: summary.supportedCount,
            ),
          const SizedBox(height: 12),
          Text(
            l.obd2DiagnosticsExplain,
            style: theme.textTheme.bodySmall?.copyWith(
              color: theme.colorScheme.onSurfaceVariant,
            ),
          ),
        ],
      ),
    );
  }

  Widget _sectionHeader(ThemeData theme, String text) => Padding(
    padding: const EdgeInsets.only(top: 12, bottom: 4),
    child: Align(
      alignment: AlignmentDirectional.centerStart,
      child: Text(
        text,
        style: theme.textTheme.titleSmall?.copyWith(
          color: theme.colorScheme.primary,
          fontWeight: FontWeight.w700,
        ),
      ),
    ),
  );

  Widget _line(ThemeData theme, String text, {Key? key}) => Align(
    key: key,
    alignment: AlignmentDirectional.centerStart,
    child: Text(text, style: theme.textTheme.bodyMedium),
  );

  // ---- Adapter identity -------------------------------------------------
  Widget _adapterSection(
    BuildContext context,
    AppLocalizations l,
    ThemeData theme,
  ) {
    const dash = '—';
    final identity = l.obd2DiagnosticsAdapterIdentity(
      session.redactedMac ?? dash,
      session.elmVersion ?? dash,
      session.protocolDigit ?? dash,
      session.mtu?.toString() ?? dash,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _sectionHeader(theme, l.obd2DiagnosticsAdapterSection),
        _line(theme, identity, key: const Key('obd2_diag_adapter_line')),
      ],
    );
  }

  // ---- Connection lifecycle --------------------------------------------
  Widget _connectionSection(
    BuildContext context,
    AppLocalizations l,
    ThemeData theme,
    Obd2DiagnosticsSummary summary,
  ) {
    const dash = '—';
    final conn = session.connection;
    final p50 = conn.timeToConnectP50Ms?.toString() ?? dash;
    final p95 = conn.timeToConnectP95Ms?.toString() ?? dash;
    final line = l.obd2DiagnosticsConnectionLine(
      conn.attempts,
      conn.successes,
      conn.drops,
      p50,
      p95,
    );
    final reconnects = l.obd2DiagnosticsReconnectLine(
      conn.silentReconnects,
      conn.visibleReconnects,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _sectionHeader(theme, l.obd2DiagnosticsConnectionSection),
        _line(theme, line, key: const Key('obd2_diag_connection_line')),
        const SizedBox(height: 4),
        _line(theme, reconnects),
      ],
    );
  }

  // ---- Per-PID outcome table -------------------------------------------
  Widget _pidSection(
    BuildContext context,
    AppLocalizations l,
    ThemeData theme,
    Obd2DiagnosticsSummary summary,
  ) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _sectionHeader(theme, l.obd2DiagnosticsPidSection),
        for (final row in summary.pidRows)
          _line(
            theme,
            _pidRowText(l, row),
            key: Key('obd2_diag_pid_${row.pid}'),
          ),
        // #4325 — frames that arrived but broke a plausibility bound are a
        // distinct outcome from NO DATA; shown only once one was seen.
        if (session.implausibleFrames.isNotEmpty)
          _line(
            theme,
            l.obd2DiagnosticsImplausibleFramesLine(
              _implausible(ImplausibleFrameKind.batteryVoltage),
              _implausible(ImplausibleFrameKind.odometer),
            ),
            key: const Key('obd2_diag_implausible_line'),
          ),
      ],
    );
  }

  int _implausible(ImplausibleFrameKind kind) =>
      session.implausibleFrames[kind.name] ?? 0;

  String _pidRowText(AppLocalizations l, Obd2PidRowView row) {
    final s = row.stat;
    final eff = s.effectiveHz.toStringAsFixed(2);
    final target = s.targetHz.toStringAsFixed(2);
    return l.obd2DiagnosticsPidRow(
      row.pid,
      s.polled,
      s.ok,
      s.noData,
      s.timeout,
      s.error,
      s.latencyP50Ms,
      s.latencyP95Ms,
      eff,
      target,
    );
  }

  // ---- Scheduler health -------------------------------------------------
  Widget _schedulerSection(
    BuildContext context,
    AppLocalizations l,
    ThemeData theme,
  ) {
    final sch = session.scheduler;
    final tickRate = sch.tickRateHz.toStringAsFixed(1);
    final line = l.obd2DiagnosticsSchedulerLine(
      tickRate,
      sch.backpressureSkips,
      sch.demotions,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _sectionHeader(theme, l.obd2DiagnosticsSchedulerSection),
        _line(theme, line, key: const Key('obd2_diag_scheduler_line')),
        if (sch.starved) ...[
          const SizedBox(height: 4),
          Align(
            key: const Key('obd2_diag_starved'),
            alignment: AlignmentDirectional.centerStart,
            child: Text(
              l.obd2DiagnosticsStarved,
              style: theme.textTheme.bodyMedium?.copyWith(
                color: theme.colorScheme.error,
              ),
            ),
          ),
        ],
      ],
    );
  }

  // ---- Completeness rollup ---------------------------------------------
  Widget _completenessSection(
    BuildContext context,
    AppLocalizations l,
    ThemeData theme,
    Obd2DiagnosticsSummary summary,
  ) {
    final overall = l.obd2DiagnosticsCompletenessLine(
      summary.completenessPercent.toString(),
      summary.activeDutyPercent.toString(),
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _sectionHeader(theme, l.obd2DiagnosticsCompletenessSection),
        _line(theme, overall, key: const Key('obd2_diag_completeness_line')),
        for (final entry in summary.perTierPercent.entries)
          _line(
            theme,
            l.obd2DiagnosticsTierLine(entry.key, entry.value.toString()),
            key: Key('obd2_diag_tier_${entry.key}'),
          ),
      ],
    );
  }

  // ---- Discovered-supported tri-state ----------------------------------
  Widget _supportSection(
    BuildContext context,
    AppLocalizations l,
    ThemeData theme,
    Obd2DiagnosticsSummary summary,
  ) {
    final line = l.obd2DiagnosticsSupportLine(
      summary.supportedCount,
      summary.unsupportedCount,
      summary.unknownCount,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _sectionHeader(theme, l.obd2DiagnosticsSupportSection),
        _line(theme, line, key: const Key('obd2_diag_support_line')),
      ],
    );
  }

  // ---- Fuel-tier rollup -------------------------------------------------
  Widget _fuelSection(
    BuildContext context,
    AppLocalizations l,
    ThemeData theme,
    Obd2DiagnosticsSummary summary,
  ) {
    final line = l.obd2DiagnosticsFuelLine(
      summary.fuelSuspicious,
      summary.fuelTotal,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _sectionHeader(theme, l.obd2DiagnosticsFuelSection),
        _line(theme, line, key: const Key('obd2_diag_fuel_line')),
      ],
    );
  }
}
