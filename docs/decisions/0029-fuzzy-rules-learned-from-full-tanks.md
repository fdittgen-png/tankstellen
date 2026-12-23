<!--
  Copyright (c) 2026 Florian DITTGEN
  SPDX-License-Identifier: AGPL-3.0-or-later
-->

# ADR 0029: Fuzzy rules learned from full tanks, used only once proven (#4660)

**Status:** Accepted
**Date:** 2026-12-23
**Issue:** #4660
**Amends:** ADR 0023 §3 (what fill-ups can identify)
**Related:** ADR 0020 (pump gain), ADR 0022 (consumption contract), ADR 0024 (engine wiring)

## Context

The fuzzy engine shipped with neutral consequents, so it never changed a
figure. ADR 0023 left fitting to a corpus of native-fuel-rate traces, because
one full-to-full window yields one number and so identifies one gain. No
corpus was recorded and #4231 was closed.

One window identifies one gain. Several do not have that limit. Per sample the
engine outputs `rate · (default·1 + Σ sᵢ·mᵢ) / (default + Σ sᵢ)`, which is
**linear in the consequents** `mᵢ`. Integrated over a tank, that is one linear
equation per window: `pump / raw = Σ shareᵣ · mᵣ`. Tanks with different driving
mixes separate the regimes, and a ridge penalty holds what they do not
determine at one common factor.

## Decision

1. **Pool the rules into six regimes** (`FuzzyRegime`): town, rural, motorway,
   effort (acceleration and climbing), cold, and base (the default rule plus
   overrun, braking and curves). Twenty consequents are not identifiable from
   a car's tanks.
2. **Stamp regime shares on the trip** (`TripSummary.regimeShares`, codec key
   `fzs`, led by `kFuzzySharesVersion`). They come from the production engine
   run over the stored samples, with acceleration, stops and (when the altitude
   is trustworthy) grade derived from the recording. `rural-cruise-d` and
   `highway-cruise-d` join the rule base (rules version 2, still neutral):
   without a grade every steady kilometre used to fall to the default rule.
   The split runs once, when the trip is stored, off the UI thread for a long
   trip. Trips saved earlier are split when a full tank first needs them.
3. **Fit after every full tank**, from the vehicle's whole history
   (`learnFuzzyTripRules`), per grade on a multi-fuel vehicle. The rules are
   derived data: an edited fill corrects itself, and a backup need not carry
   them. It does carry the date of the last reset, which cannot be derived. A tank teaches only when `PumpGainLearner`'s bars are met by engine
   estimates alone: 60 % coverage, 40 km, one fuel.
4. **Prove before use** (`FuzzyRuleFitter.learn`). Each tank is predicted from
   earlier tanks only, by the rules, by the single gain, and by the same fit
   with one common factor and no regimes. The rules are used when at least 5
   of the last 12 predictions exist, their mean error is at least 15 % and
   0.5 points below **both** others, and they did not lose to either over the
   last 4. The common factor is needed because the fit averages all tanks while
   the gain gives the newest one 40 %: on noisy tanks averaging alone beats the
   gain, with no difference between the regimes to learn.
   Re-judged at every full tank, so they switch off again.
5. **Apply in `CalibratedTripFigures`**, where a trip is already re-expressed at
   today's gain. The rules' factor replaces the gain, bounded to ±30 % of it.
   By linearity this equals replaying the trip through an engine with those
   consequents, which a test pins. Stored litres never change.

The full-to-full pump figure is the truth: it is read and never adjusted.
Measured ECU fuel and GPS-only trips neither teach nor receive rules.

## Evidence

Simulation with the production engine and fitter: 80 invented cars per row,
whose drag, rolling resistance, efficiency, idle and cold-start enrichment
differ from the app's physics. Mean absolute error per trip on unseen trips,
all cars, today → with this gate, after 24 tanks:

| driving, km recorded | today | with this gate | cars using rules | of those, worse than today | used rules at any time |
|---|---|---|---|---|---|
| varied mix, 100 % | 5.4 % | 2.2 % | 53 | 0 | 68 |
| varied mix, 70 % | 5.3 % | 2.8 % | 43 | 0 | 53 |
| same routine, 100 % | 5.5 % | 3.5 % | 22 | 0 | 43 |
| same routine, 70 % | 5.5 % | 4.3 % | 16 | 0 | 27 |
| the physics is already exact, varied, 70 % | 0.8 % | 0.8 % | 0 | 0 | 3 |
| the physics is already exact, routine, 70 % | 0.9 % | 1.0 % | 1 | 1 | 1 |

A second simulation asks how often noise alone switches the rules on: 400 cars
per row that need exactly one factor, all km recorded, independent pump noise
per tank, 24 tanks. "Gain only" is the proof without the common factor.

| driving, pump noise | at any time, gain only → this gate | at the end, gain only → this gate |
|---|---|---|
| routine, 2 % | 7.0 % → 0 % | 2.3 % → 0 % |
| routine, 3 % | 29.3 % → 2.3 % | 9.8 % → 0 % |
| varied, 2 % | 14.5 % → 5.3 % | 1.8 % → 0 % |
| varied, 3 % | 28.8 % → 12.5 % | 6.3 % → 0.5 % |

The price is fewer useful activations, mostly for drivers with a fixed
routine. A car with nothing to correct can still be switched on by noise for a
while, because the proof is repeated at every tank. In the first table the one
such car was 4 points off per trip on average.

This shows the method can work and how often the gate is wrong. It uses ideal
sensors and is **not** evidence of accuracy on real cars; the per-vehicle
proof is what stands in for that.

## Consequences

- `kProductionFuzzyEngine` keeps its neutral rule base. The live figure while
  recording is unchanged, and the identity goldens still hold.
- `ConsumptionModelVersion.rules` reads 100 on a figure the rules expressed.
- Resetting the pump calibration also clears the rules and ignores every tank
  opened before the reset.
- Restored trips are split again from their samples; a trip without samples
  keeps the single gain.

## Alternatives Considered

- **Fit twenty consequents.** Rejected: not identifiable.
- **Apply the learned rules live, per sample.** Rejected for now: recordings
  would carry rules that later change, and the learner would have to undo them.
- **Switch on without proof.** Rejected: with few or uniform tanks the fit can
  be worse than the single gain.
