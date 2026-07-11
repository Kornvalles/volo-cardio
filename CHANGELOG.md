# Changelog

All notable, user-facing changes to **Volo Cardio**. Versions track
`CFBundleShortVersionString` (the App Store marketing version). Format loosely
follows [Keep a Changelog](https://keepachangelog.com/).

## 1.0.2 — 2026-07-11

### Added
- **Color-coded fitness ring.** The ring now runs a red → orange → yellow →
  green gradient across the five fitness levels, so a glance tells you where you
  land. The glow and the level pill pick up the matching color on both iPhone
  and Apple Watch, and the app icon has been refreshed to match.
- **Full-screen ring on Apple Watch.** The glance now fills the whole display,
  edge to edge, with clearer, easier-to-read numbers — scroll down for the
  five-level scale.
- **Liquid Glass design (iOS 26).** Translucent tab bar, large navigation
  titles, glass buttons, and a refreshed purchase sheet.
- **On-device trend insight.** A private, on-device summary of your six-month
  trend, with caching and an on-demand Regenerate (behind a Profile
  “Experimental” toggle).
- **Finger-scrubbing on the Trends chart** to read any point in your history.

### Changed
- Reworked the level ring into a native Activity-ring style — a single thick,
  round-capped 270° arc — shared consistently across iPhone, watch, and the
  complication, replacing the earlier five-segment arc.
- Steadier trend calculations via a deterministic history normalizer.

### Fixed
- Live refresh when returning to the app, plus Dynamic Type, contrast, and
  VoiceOver improvements across the app.

## 1.0.1 — First TestFlight

### Added
- **Volo Premium** paywall (StoreKit 2) with a 1-month free trial, and Terms of
  Use / Privacy Policy links on the purchase sheet.
- VoiceOver and Reduce Motion support (accessibility Tier 1).

### Fixed
- App Store validation fixes: encryption-exempt declarations for the watch app
  and complication, a Health update purpose string, and a reachable empty state
  that guides you to grant Health access when there’s no VO₂ Max reading yet.

## 1.0.0 — Initial release

- Native SwiftUI app for iPhone and Apple Watch that reads your VO₂ Max
  (“Cardio Fitness”) from HealthKit and shows where it sits across five fitness
  levels.
- Three experiences: the iPhone app (Today / Category / History), an
  independently-runnable Apple Watch app, and a watchOS complication (circular,
  corner, rectangular, and inline families).
- Hosted privacy policy for App Store submission.
