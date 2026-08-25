# UASReady for iOS 🛰️✈️
**Deterministic Preflight Decision-Support & Operational Safety Engine for sUAS**

[![License: MIT](https://img.shields.io/badge/License-MIT-yellow.svg)](LICENSE)
[![Platform](https://img.shields.io/badge/Platform-iOS%2026%2B%20(iPhone%20%2B%20iPad)-brightgreen.svg)](https://developer.apple.com)
[![Swift](https://img.shields.io/badge/Swift-SwiftUI-orange.svg)](https://developer.apple.com/swift/)
[![Deterministic](https://img.shields.io/badge/Rules%20Engine-100%25%20Deterministic-orange.svg)]()

**UASReady** is a preflight flight-readiness assessment application for small Unmanned Aircraft Systems (sUAS). It evaluates live weather, NOAA space weather telemetry, FAA airspace rules, exact solar ephemeris, terrain-driven GNSS occlusion, and aircraft limitations to produce an immediate, explainable **GO / CAUTION / NO-GO** flight safety verdict.

This is the native iOS port of the Android app **[UASReady](https://github.com/cfd2474/uas_ready)**, built with SwiftUI as a universal iPhone + iPad app. The deterministic rules engine is a faithful port — identical thresholds, rule IDs, and rationale text.

---

## ⚡ Key Capabilities

- **100% Deterministic Safety Engine** — Zero opaque AI decisions. Every verdict is backed by transparent rule evaluations with human-readable rationales and explicit parameter thresholds, auditable per category and per rule.
- **Pilot Operating Authority Modes**
  - **Licensed Pilot (14 CFR Part 107)** — Full day and nighttime operational clearance (with 3 SM anti-collision lighting).
  - **Non-licensed** — Strict daylight window enforcement (30 minutes before sunrise to 30 minutes after sunset) with real-time daylight-remaining advisories.
- **Live Environmental Telemetry**
  - **Weather** — Open-Meteo current conditions + 24-hour hourly forecast (wind, gusts, temperature, visibility, precipitation, convective activity).
  - **Space Weather** — NOAA SWPC live planetary Kp index with geomagnetic storm (G-scale) classification and GNSS risk modeling.
  - **Solar Ephemeris** — NOAA astronomical algorithm computing exact civil dawn, sunrise, sunset, and civil dusk for the launch coordinates.
  - **Airspace** — FAA ArcGIS aeronautical boundary queries with controlled-airspace classification (Class B/C/D/E) and LAANC advisories.
  - **Terrain / GNSS Occlusion** — 17-point radial DEM viewshed sampling estimates horizon masking per compass sector, reducing usable satellite counts and inflating HDOP in canyons and valleys.
- **Verified Fleet Limits Database** — 28 preset airframes with manufacturer-sourced environmental limits: DJI Matrice 350/300/400/30/4E/4D, Mavic 3 Enterprise series, Mini series, Autel EVO Max / Alpha / Titan / Dragonfish, Skydio X10/X2, and Parrot ANAFI — plus custom aircraft profiles derived from any preset and persisted on device.
- **Offline Airport CTAF Engine** — Instant nearest-airport spatial lookup across 3,916 bundled US airports with CTAF / UNICOM / TOWER frequencies and distance readouts. No network required.
- **Tactical Airspace Map** — MapKit map with color-coded airspace sector overlays within a 30 NM radius, multi-layer tap-to-inspect intersection drawer, street / hybrid / satellite basemaps, and live GNSS + CTAF telemetry bar.
- **Flight Window Timeline** — 30-minute interval safety projections across the planned flight window with per-interval forecast rule attribution, plus a window editor (launch time + duration) that re-runs the full assessment.
- **Operational Checklists & Emergency SOP** — Aviation-standard preflight, launch, and postflight checklists with device-persisted custom department SOP items, and the complete 10-step emergency procedures protocol.
- **Freshness Enforcement** — Telemetry older than 10 minutes triggers advisories and automatic refresh; loss of connectivity forces a DATA UNAVAILABLE verdict rather than a stale GO.

---

## 🛡️ Flight Decision Matrix

| Safety Status | Condition | Operator Action |
| :--- | :--- | :--- |
| 🟢 **GO** | All environmental, regulatory, and aircraft limits are fully met. | Proceed with standard preflight checklist & launch. |
| 🟡 **CAUTION** | Marginal conditions (gusts/temp near limit, elevated Kp index, civil twilight, non-Class G airspace requiring LAANC). | Heightened vigilance, review advisory notes, verify abort criteria. |
| 🔴 **NO-GO** | Hard limitation breached (excessive winds, active TFR, precipitation, night flight without Part 107 license). | **Flight prohibited.** Abort mission or relocate launch zone. |
| ⚪ **DATA UNAVAILABLE** | Network lost or stale telemetry. | Acquire connectivity before flight certification. |

---

## 📱 Screens

| Tab | Purpose |
| :--- | :--- |
| **Readiness** | Verdict banner with deduplicated headline reasons, location/CTAF card, per-metric telemetry cards (each flags independently), and the transparent rule-category audit. |
| **Map** | Tactical aeronautical airspace map with sector overlays and tap-to-inspect. |
| **Timeline** | Planned flight window with 30-minute interval safety projections and window editing. |
| **Reference** | Preflight / launch / postflight checklists, custom SOP items, and the emergency procedures SOP. |
| **Settings** | Pilot operating authority and Light / Dark / System appearance. |

First launch walks through a two-step setup: primary airframe selection, then pilot operating authority.

---

## 🏗️ Architecture

```
UASready/
├── Domain/                    # Pure Swift core (no UI, no I/O)
│   ├── Models/                # Aircraft (+28 presets), Weather, SpaceWeather,
│   │                          # Airspace, SunData, Gnss, FlightWindow, Assessment, Checklist
│   └── Engine/                # AssessmentEngine + deterministic priority aggregation
│       └── Rules/             # 7 category evaluators: Weather, Aircraft, Airspace,
│                              # PilotAuthority, SpaceWeather, Daylight, DataFreshness
├── Data/                      # Async/await services
│   ├── WeatherService         # Open-Meteo current + hourly forecast
│   ├── SpaceWeatherService    # NOAA SWPC Kp index (primary + fallback endpoints)
│   ├── SolarService           # NOAA solar ephemeris (pure computation)
│   ├── AirspaceService        # FAA ArcGIS aeronautical boundaries
│   ├── TerrainService         # Open-Meteo DEM radial viewshed
│   ├── CtafLookup             # Offline 3,916-airport spatial index (Haversine)
│   └── LocationService        # CoreLocation one-shot fix + reverse geocoding
├── App/
│   └── AppModel               # @Observable state, telemetry orchestration,
│                              # persistence, 10-minute auto-refresh
├── Views/                     # SwiftUI presentation (adaptive iPhone/iPad)
└── Resources/
    └── airports_ctaf.json     # Bundled US airport CTAF/TWR database
```

- **UI**: SwiftUI, `@Observable` state, async/await throughout (no Combine)
- **Mapping**: MapKit for SwiftUI (`MapPolygon` overlays, `MapReader` tap inspection)
- **Persistence**: `UserDefaults` (selected aircraft, custom profiles, pilot authority, theme, custom checklist items)
- **Engine parity**: epoch-millisecond arithmetic retained from the Kotlin implementation so rule evaluations match the Android app exactly

### Known divergence from Android
Headline verdict reasons are **deduplicated** — the Weather and Aircraft categories intentionally evaluate some of the same limits and can emit identical explanations; iOS lists each reason once (the per-category rule audit remains complete).

---

## 🛠️ Building From Source

### Prerequisites
- Xcode 26+
- iOS 26 SDK

### Build & Run
1. Open `UASready.xcodeproj` in Xcode.
2. Select the **UASready** scheme and an iPhone or iPad destination.
3. **Run** (⌘R).

No API keys required — all telemetry sources (Open-Meteo, NOAA SWPC, FAA ArcGIS) are public endpoints. Location permission is requested on first assessment; without it, the app falls back to a default location.

---

## ⚠️ Disclaimer

UASReady is a decision-support aid. It does not replace the remote pilot in command's responsibility to comply with 14 CFR Part 107, verify NOTAMs/TFRs through official FAA channels, and exercise final go/no-go judgment.

---

## 📄 License

This project is licensed under the **MIT License** — see the [LICENSE](LICENSE) file for details.

Developed with precision for unmanned aviation safety by **Michael Leckliter**.
