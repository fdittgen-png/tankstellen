<!--
  Copyright (c) 2026 Florian DITTGEN
  SPDX-License-Identifier: AGPL-3.0-or-later
-->

# Architecture Decision Records

This directory contains Architecture Decision Records (ADRs) for the
Tankstellen project. ADRs capture important architectural choices alongside
their context and consequences so future contributors can understand *why*
the codebase is shaped the way it is.

## Format

Each ADR follows a consistent template:

| Section                | Purpose                                         |
|------------------------|-------------------------------------------------|
| **Title**              | Short noun phrase: "Use Riverpod for state"     |
| **Status**             | Proposed / Accepted / Deprecated / Superseded   |
| **Date**               | `YYYY-MM-DD` when the decision was accepted     |
| **Context**            | Forces at play, constraints, problem statement   |
| **Decision**           | What we decided and why                         |
| **Consequences**       | Trade-offs, follow-up work, risks               |
| **Alternatives Considered** | Options that were evaluated and rejected   |

## Numbering

ADRs are numbered sequentially (`0001`, `0002`, ...). Numbers are never
reused. If a decision is reversed, the original ADR is marked
**Superseded** with a link to the new one.

## Index

| #    | Title                              | Status   |
|------|------------------------------------|----------|
| 0001 | Use Riverpod over BLoC             | Accepted |
| 0002 | Local-first architecture           | Accepted |
| 0003 | No Firebase or Google Play Services| Accepted |
| 0004 | Hive for local storage             | Accepted |
| 0005 | Service chain fallback pattern     | Accepted |
| 0006 | 23-language i18n strategy          | Accepted |
| 0007 | MIT license choice                 | Superseded by 0028 |
| 0008 | Storage migration evaluation (v5.x) | Accepted |
| 0009 | Cross-platform default + plugin pattern | Accepted |
| 0010 | GPS driving-style calibration matrix | Accepted |
| 0011 | Approach-detection + speed-aware polling scheduler | Accepted |
| 0012 | GPS-only live consumption estimator | Accepted |
| 0013 | Map tile proxy + `initialCameraFit` camera + `bestDisplayPrice` markers | Accepted |
| 0014 | Per-fuel-type efficiency attribution (dominant-fuel, Epic #2881) | Superseded |
| 0015 | Per-fuel efficiency v2 — pure-vs-mix composition buckets (Epic #2881) | Accepted |
| 0016 | Vehicle power state — engine-off start/stop as a car state, not a link failure (Epic #3855) | Accepted |
| 0017 | Bounded-memory trip recording — live ring, WAL as source of truth, incremental aggregates, downsampled rendering (#3878) | Accepted |
| 0018 | Trip detail v2 — meta row + columnar 5-minute chunks, decoded off the UI isolate (#3882) | Accepted |
| 0019 | Settings information architecture — two-level topic tree, one home per parameter, scope labels (#3884) | Accepted |
| 0020 | The pump is the truth — a learned fuel gain anchors OBD2 consumption on full-tank fills (#3887) | Accepted |
| 0021 | One logging façade, one context-map contract — every trace through `log.*` (#3976) | Accepted |
| 0022 | One consumption contract — provenance, versions and the pump-gain rule travel with the number (#4230) | Accepted |
| 0023 | The fuzzy consumption engine — physics as input, measured passes through, neutral priors until the corpus is real (#4232) | Accepted |
| 0024 | Wiring the fuzzy engine — one per-sample stage, the gain once, the version on the trip (#4233) | Accepted |
| 0025 | Fleet tenancy and claims — org-scoped tables behind oracles, RPC-only writes, every fleet number declares what it is (#4212, #4219) | Accepted |
| 0026 | iOS recording lifecycle — what each transition promises, and the keychain accessibility it costs (#4357) | Accepted |
| 0027 | Legacy consumption estimators — deprecated, not removed; per-field policy gated on #4231 (#4234) | Accepted |
| 0028 | AGPL-3.0 with a commercial exception, and the name as a mark (#4442) | Accepted |
| 0029 | Fuzzy rules learned from full tanks — per-vehicle consequents, used only once they out-predict the pump gain (#4660) | Accepted |
