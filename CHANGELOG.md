# Changelog

All notable changes to this project will be documented in this file.
Format based on [Keep a Changelog](https://keepachangelog.com/).

Discipline (#3177): keep an `[Unreleased]` section at the top; every
user-visible change lands there with its PR. Cutting a release means
renaming `[Unreleased]` to `[X.Y.Z] - date (Build N)` — the Play deploy
workflow refuses to ship a version that has no entry here. Release and
beta builds are tagged `vX.Y.Z+BUILD` by the workflows at dispatch, so an
About-screen build number always maps back to a commit.

## [Unreleased]

### Fixed

- Full-tank consumption stays exact when two purchases share a stop, fills
  are logged for the same day or an odometer reading is missing. Missing trip
  recordings no longer distort GPS calibration or the sensor warning (#4656).

## [6.1.0] - 2026-10-07 (Build 5139)

### Added

- Refuel decision engine: a refuel plan per route, cross-border offers and
  one comparison the driver builds; a station's real trip cost from road
  distances (#4089, #4348, #4359-#4363).
- Opportunities feed: alerts explain themselves, carry a confidence and
  share one attention budget (#4149-#4154, #4183).
- Fuel & Tank surface: per-vehicle fuel behaviour, a next-fill decision,
  fuzzy consumption and tank-blend engines, pump-anchored fuel gain
  (#3886, #4232, #4275-#4279, #4321).
- Vehicle comparisons: consumption, refuelling history, driving patterns and
  the same trip across selected vehicles (#4365-#4367).
- Fleet: company cars, refuel policy, expenses from receipts and a manager
  dashboard (#4212-#4219, #4399).
- Foreign currency kept as paid, with settled rates (#4428, #4462).
- A home that answers what the app can do right now; tabs named by intent
  (Find, Cost, Drive); one adaptive bottom bar (#4137, #4143, #4168).
- Privacy & Data area: consent enforced, complete erasure and export, every
  processor disclosed (#3865-#3875, #3907-#3912).
- Offline brand logos for European fuel brands and EV networks (#3930,
  #3940); in-app guide opened at the exact control (#4007).

### Changed

- Licence: AGPL-3.0-or-later, with a commercial exception (#4442).
- Faster start and search: the last results paint instantly, a GPS search no
  longer waits for the address lookup, radar mode no longer prices every
  station one by one, heavy decoding runs in the background (#4317-#4319,
  #4498-#4503).
- One visual grammar across the core screens (#3947).
- The F-Droid build reaches no developer-hosted endpoint (#3788).

### Fixed

- OBD2 recording: single-owner link, bounded recovery, engine-off handled as
  a car state, the ~40 min recording crash, lost trips on stop (#3758,
  #3775, #3855, #4162, #4311-#4314, #4383-#4386).
- Sync: queued deletions bound to the account that made them, the local copy
  kept as promised, trip-share grants bound to ownership (#4046-#4049,
  #4336-#4338, #4377).
- Storage: key-loss verdict before any key write; secure storage never
  self-wipes (#4341, #4350, #4372, #4373).
- The location consent no longer claims there is no server (#4509).

## [6.0.5] - 2026-08-10 (Build 5138)

### Added

- Tank level v2: a full fill anchors 100 %, the OBD2 sensor tracks between
  fills, and the E85/E10 tank mix is computed per fill-up (#3645-#3652).
- Reference-catalog tank capacities, auto-filled on add / via OBD2, with a
  "reset from vehicle database" action (#3651).
- Highway mode v2: exit-aware suggestions ("via exit 36 - +1.2 km") ordered
  by reachable-first along-track distance, from monthly OSM exit datasets
  (#3633).
- OBD2 "Reset connection" on the vehicle screen and the recording page -
  ATZ chip reset + full link recycle (#3676, #3678).
- Every delete asks first (one shared confirmation) and stays undoable for
  10 seconds (#3682, #3664).

### Fixed

- Startup no longer waits on the network: last-known stations paint within
  ~2 s and refresh in the background; last results survive long absences
  (#3668).
- Stopping a recording never hangs on a slow/unreachable sync server -
  "Saving to history" is local-only (#3670).
- Background reconnect can no longer burn CPU for minutes (whole-dial
  budget + no background scans) - the OS process kills are gone (#3671).

## [6.0.4] - 2026-07-06 (Build 5137)

### Changed

- F-Droid: standard per-ABI versionCode scheme (base×10+ABI) per catalog
  review — three ~40 MB APKs instead of one 124 MB universal APK.

## [6.0.3] - 2026-07-06 (Build 5136)

### Added

- Post-trip verdict prompt (smooth/moderate/aggressive) that calibrates the
  driving-analysis thresholds to how your trips actually feel.
- Phone motion sensors (IMU) now detect hard accel/brake/corner events on
  OBD2 trips too (previously GPS-only trips only), with cornering voice cues,
  severity-tiered coaching phrases and an optional spoken end-of-trip summary.
- Trip detail explains when and why engine data was missing (adapter dropped
  mid-trip / never delivered), instead of silently showing estimated fuel.

### Fixed

- Trip charts made readable: smoothed fuel-rate with an outlier-capped axis,
  altitude plotted relative to the trip start, and phantom "climb energy"
  from GPS altitude jitter eliminated.
- Removed four unused permissions libraries had merged into the app
  (microphone, phone state, legacy storage) — nothing in the app ever used them.
- Reconnection UX: the idle "Reconnecting…" banner no longer covers every
  screen — a pulsing status dot carries it; the failure strip is dismissible;
  the auto-record notification is now localized.

## [6.0.2] - 2026-07-05 (Build 5135)

### Added

- Weekly endpoint-canary CI that live-probes every country service's
  endpoint and tracks outages in a single issue, so a silent endpoint
  death is caught in days instead of months.
- F-Droid: the libre build is 100% catalog-clean — no Google Play Services,
  ML Kit, Play Core or Sentry code at all; QR scanning via the free ZXing
  library. Submitted to the official F-Droid catalog.

### Fixed

- South Korea: searches that the live OPINET API can never satisfy now
  surface a clear, classified error instead of a silently empty map
  (the full coordinate fix is tracked separately).
- OBD2 link-authority hardening from the deep post-arbiter review: a
  back-to-back stop/start can no longer strand a trip without reconnect
  ownership, and a timed-out native connect can no longer leave a ghost
  socket holding the adapter's only channel.
- Map freeze after searching in rare edge cases; tank-level estimate now
  uses the vehicle's real average consumption.

## [6.0.0] - 2026-06-07 (Build 5133)

First public production release.

### Added

- Engine-power-aware driving/eco scoring — low-power cars are scored proportionally for hard acceleration, with a per-vehicle power field (auto-filled from the catalogue, overridable).
- Route/itinerary map now shows the fuel stations along your trip with the route line.

### Fixed

- OBD2 reliability overhaul: reliable multi-adapter connection (BLE + Classic), automatic reconnection when the link drops, transport-aware connect (Classic adapters no longer waste time on a doomed BLE attempt), and robust `0100` protocol detection so live data (RPM/speed/fuel) actually flows.
- Driving analysis: no more phantom hard-brake/acceleration penalties from GPS noise; combustion-health magnitude corrected; trip distance no longer over-counted on GPS-only trips.

### Changed

- Unified, faster station-map rendering across all map views.

## [5.0.0] - 2026-05-03 (Build 5132)

First public open-testing release on Google Play (backfilled from the
commit log per #3177 — the 5.0.0 line ran builds 5000-5132 between
2026-04-15 and 2026-05-03; per-sideload build numbers below 5132 were
dev-device builds and are not individually listed).

### Added

- Hands-free trip logbook: automatic OBD2 trip recording (auto start/stop
  via a native Android bridge), OBD2 speed source, stale-trip recovery,
  and per-vehicle adapter pairing (incl. vLinker FS Bluetooth Classic).
- Driving insights: composite driving score, throttle/RPM histogram,
  engine-load sparkline, cold-start surcharge, gear-inference coaching,
  monthly insights, and real-time eco-coaching haptics.
- Consumption tracker upgrades: tank-level indicator, fuel cost on trip
  detail, trip-vs-pump reconciliation with correction fill-ups,
  full-tank toggle, and PNG trip sharing.
- Unified refuel search: fuel stations and EV charging in one result list
  with filter chips.
- Price alerts deep-link straight to the cheapest station; predictive
  price-drop widget nudges.
- Eco-routing (OSRM) with savings preview and cross-border search banner.
- Vehicle catalogue integration: auto-read VIN over OBD2, reference-
  catalog vehicle profiles, per-vehicle aggregates.
- Achievements and badges with a profile opt-out toggle.
- Full backup: XML-in-ZIP export with a published schema.
- Predictive maintenance hints from OBD2 trend analysis.
- Loyalty pilot: per-card discount overlay for fuel-club brands.
- Daily open-testing release pipeline (18:00 Paris).

### Fixed

- OBD2 silent-failure detection (adapter-not-responding feedback) and
  background-isolate error reporting with foreground replay.
