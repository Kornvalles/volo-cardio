# VO2 Max

A standalone watchOS app (no iPhone app required to run it) that reads your VO2 Max
("Cardio Fitness") from the Health app and shows where it sits relative to
research-based fitness levels.

## What it shows

Three pages (swipe to move between them):

1. **Overview** — your latest VO2 Max reading, its fitness level, a colored gauge
   showing where you fall across the four levels, and the research-based average
   for your age/sex group.
2. **Levels** — the Low / Below Average / Above Average / High ranges for your
   specific age and sex, with your current level highlighted.
3. **Trend** — a 12-month line chart of your VO2 Max history.

## Data sources for the level thresholds

- **Level boundaries** (Low / Below Average / Above Average / High): age- and
  sex-stratified thresholds matching Apple's own Cardio Fitness classification —
  [Track your cardio fitness levels](https://support.apple.com/en-us/108790) and
  Apple's whitepaper [*Using Apple Watch to Estimate Cardio Fitness with VO2max*](https://www.apple.com/healthcare/docs/site/Using_Apple_Watch_to_Estimate_Cardio_Fitness_with_VO2_max.pdf) (2021).
- **Population median comparison**: 50th-percentile VO2max by age decade and sex
  from the FRIEND Registry — Kaminsky et al., *"Reference Standards for
  Cardiorespiratory Fitness Measured With Cardiopulmonary Exercise Testing,"*
  Mayo Clinic Proceedings, 2015 ([PMC4919021](https://pmc.ncbi.nlm.nih.gov/articles/PMC4919021/)).

These tables cover ages 20–69; outside that range the nearest published band is
used as an approximation.

## Requirements

- Xcode 15 or later (not installed in the sandbox this project was generated in —
  **you'll need to open and build it yourself**).
- An Apple Watch Ultra 2 paired to an iPhone signed into the same Apple ID you'll
  sign the app with (the phone is only needed to install the app; the watch app
  itself runs independently afterward).
- Your Health app should have your **date of birth** and **biological sex** filled
  in (Health app → profile picture → Health Details) — the app reads these to pick
  the right threshold table. If they're missing, it falls back to a 35-year-old
  male baseline.
- At least one outdoor walk/run/hike recorded by the Watch, since that's how
  watchOS generates VO2 Max estimates in the first place.

## Building & running on your Watch

1. Open `VO2Max.xcodeproj` in Xcode.
2. Select the **VO2 Max Watch App** scheme.
3. Select your project in the navigator → target **VO2 Max Watch App** →
   **Signing & Capabilities** → set your Team (needed once per Apple ID; free
   personal team works for local installs).
4. Plug in or connect your iPhone (with the Watch paired to it), choose your
   **Apple Watch Ultra 2** as the run destination, and press Run.
5. On first launch, approve the Health access prompt on the Watch.

If Xcode doesn't recognize the target as an independent watch app (this can
happen depending on your Xcode version's project-template assumptions), the
fallback is: File → New → Target → watchOS → **Watch App**, name it "VO2 Max",
then replace its generated files with the `.swift` files in
`VO2 Max Watch App/`, and re-add the `NSHealthShareUsageDescription` key and
HealthKit capability as described above.

## Project structure

```
VO2 Max Watch App/
  VO2MaxApp.swift          — app entry point
  ContentView.swift        — paged TabView container
  OverviewView.swift       — main VO2 Max readout + gauge
  LevelsView.swift         — level breakdown for your age/sex
  TrendView.swift          — 12-month history chart (Swift Charts)
  GaugeStrip.swift         — the colored band gauge component
  HealthKitManager.swift   — HealthKit authorization + queries
  VO2MaxClassifier.swift   — threshold tables + classification logic
```

## Note on this build

This project was generated and code-reviewed in a sandboxed environment without
Xcode installed (only Command Line Tools), so it could not be compiled or run in
a simulator here. The `.xcodeproj` was generated with `xcodegen` from
`project.yml` and the code was manually reviewed for correctness, but you should
treat the first build in real Xcode as the actual verification step.
