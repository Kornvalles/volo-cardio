# Changelog

All notable, user-facing changes to **Volo Cardio**. Versions track
`CFBundleShortVersionString` (the App Store marketing version). Format loosely
follows [Keep a Changelog](https://keepachangelog.com/).

## 1.0.5 — Unreleased

- **Redeem an offer code** — Have a promo code for Volo Premium? Tap “Redeem
  code” on the subscribe screen to enter it without leaving the app. Codes you
  redeem in the App Store now unlock Premium as soon as you come back to Volo.
- **How to raise it** — The Levels screen now ends with a short tip on improving
  your cardio fitness: mostly easy Zone 2 cardio, plus occasional intervals.

## 1.0.2 — 2026-07-11

This update brings a fresh look and smarter insight into your cardio fitness.

- **A more expressive fitness ring** — Your cardio fitness ring is now
  color-coded, shifting from red through orange and yellow to green, so a single
  glance shows where you stand across the five fitness levels. On Apple Watch,
  the ring fills the entire display, edge to edge, with bigger, clearer numbers.
- **Redesigned for iOS 26** — On iOS 26, Volo adopts Apple's new Liquid Glass
  design, with a floating glass tab bar and refined navigation throughout. On
  earlier versions, the familiar look is unchanged.
- **Smarter Trends** — A new insight summarizes how your VO₂ Max is trending,
  right on the History screen. It's generated entirely on your device — your
  health data never leaves your iPhone.
- **More accurate history** — Improved normalization gives you a cleaner, more
  reliable 6-month, 1-year, and all-time view of your fitness.
- **Accessibility & polish** — Readings now refresh live as they arrive, plus
  full Dynamic Type support, higher contrast, and improved VoiceOver.

Thanks for using Volo!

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
