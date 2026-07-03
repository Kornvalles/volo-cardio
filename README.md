# Volo Cardio — VO2 Max

A quietly premium cardio-fitness companion for iPhone and Apple Watch. Your
VO2 Max, pulled straight from Apple Health — nothing more than the number and
what it means. The UI implements the "VO2 Max" Claude Design canvas one-to-one:
pure black surfaces, a single Apple-green accent (#30D158), SF Pro type, and a
five-segment level ring.

## What it shows

**iPhone** — three swipeable screens:

1. **Today** — the five-segment level ring (Low → High) with a marker at your
   exact value, the big number, your level pill, and a six-month trend line.
2. **Category** — your fitness level headline and the five-row range scale for
   your age/sex, with your band highlighted ("You · 48.2").
3. **History** — your VO2 Max over time with a 6M / 1Y / All segmented control,
   the smoothed area chart, and Average / Peak stat cards.

**Apple Watch** — a single raise-to-read glance: the level ring runs along the
screen edge, one number, one pill. Plus four complications (circular, corner,
rectangular with sparkline, inline).

## Level thresholds

Levels are five bands — Low / Below Average / Average / Above Average / High.
Boundaries approximate the quintile (20th/40th/60th/80th percentile)
cardiorespiratory-fitness reference standards used by the American College of
Sports Medicine, which draw on the FRIEND Registry — Kaminsky et al.,
*"Reference Standards for Cardiorespiratory Fitness Measured With
Cardiopulmonary Exercise Testing,"* Mayo Clinic Proceedings, 2015
([PMC4919021](https://pmc.ncbi.nlm.nih.gov/articles/PMC4919021/)).
Tables cover ages 20–69; outside that range the nearest band is used.

## Requirements

- Xcode 15 or later.
- An Apple Watch paired to an iPhone signed into the same Apple ID you'll sign
  the app with (the watch app runs independently after install).
- Your Health app should have your **date of birth** and **biological sex**
  filled in (Health app → profile picture → Health Details) — the app reads
  these to pick the right threshold table. If they're missing, it falls back to
  a 35-year-old male baseline.
- At least one outdoor walk/run/hike recorded by the Watch, since that's how
  watchOS generates VO2 Max estimates in the first place.

## Building & running

1. Open `VO2Max.xcodeproj` in Xcode (regenerate anytime with `xcodegen` from
   `project.yml`).
2. Pick the **VO2 Max** scheme for the iPhone app or **VO2 Max Watch App** for
   the watch, set your Team under Signing & Capabilities, and Run.
3. On first launch, approve the Health access prompt.

Tip: in the simulator (no Health data), launch with the arguments
`-mockHealth 1` to render the design's sample state; add `-screen 1` or
`-screen 2` to open on Category/History. Debug builds only.

## Project structure

```
VO2 Max iOS App/
  VO2MaxPhoneApp.swift     — app entry point
  PhoneRootView.swift      — paged container for the three screens
  TodayView.swift          — ring screen
  LevelRing.swift          — the five-segment ring component
  CategoryView.swift       — level scale screen
  HistoryView.swift        — chart screen (6M/1Y/All)
  Assets.xcassets          — app icon + accent color
VO2 Max Watch App/
  VO2MaxApp.swift          — app entry point
  ContentView.swift        — the edge-ring glance
  HealthKitManager.swift   — HealthKit authorization + queries (shared)
  VO2MaxClassifier.swift   — five-level threshold tables (shared)
  Theme.swift              — design tokens: accent, label tones, chart paths (shared)
  Assets.xcassets          — app icon + accent color
VO2 Max Complication/
  VO2MaxComplication.swift — circular / corner / rectangular / inline
  WidgetHealth.swift       — HealthKit snapshot for the widget timeline
```
