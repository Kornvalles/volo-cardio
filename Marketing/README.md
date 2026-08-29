# Marketing assets

App Store marketing screenshots for Volo Cardio, generated from simulator
captures. Not part of any build target.

## Screenshots (`Screenshots/`)

Framed marketing images composed by `Tools/GenerateScreenshots.swift`:

| File | Surface | Canvas |
|------|---------|--------|
| `01_today.png`  | iPhone — Today / band-colored ring | 1320×2868 (App Store 6.9") |
| `02_levels.png` | iPhone — five-level scale          | 1320×2868 |
| `03_trends.png` | iPhone — Trends chart + insight     | 1320×2868 |
| `04_watch.png`  | Apple Watch — ring glance           | 1200×1500 (marketing canvas) |

The three iPhone images upload directly to the App Store 6.9" slot. The watch
image is a marketing composition — for the App Store **watch** slot, use the raw
`watch_glance.png` capture at its native watch resolution instead.

## Regenerating

1. Boot the App Store 6.9" device and the watch, then capture raw screens with
   mock data. The gated screens need `-mockPremium 1`; use a clean status bar:

   ```sh
   SIM=<iPhone-17-Pro-Max-UDID>
   xcrun simctl status_bar $SIM override --time "9:41" --batteryState charged \
     --batteryLevel 100 --cellularBars 4 --wifiBars 3 --dataNetwork wifi

   xcrun simctl launch $SIM com.kornval.volo -mockHealth 1                      # Today
   xcrun simctl launch $SIM com.kornval.volo -mockHealth 1 -mockPremium 1 -screen 1  # Levels
   xcrun simctl launch $SIM com.kornval.volo -mockHealth 1 -mockPremium 1 -screen 2  # Trends
   # watch: xcrun simctl launch <WATCH_UDID> com.kornval.volo.watchkitapp -mockHealth 1
   ```

   Save the raw captures as `iphone_today.png`, `iphone_levels.png`,
   `iphone_history.png`, `watch_glance.png` in a directory.

2. Compose the framed images:

   ```sh
   swift Tools/GenerateScreenshots.swift <rawShotsDir> Marketing/Screenshots
   ```

Edit the captions or layout in `Tools/GenerateScreenshots.swift`.
