# Baro for iOS / iPadOS

[English](README.en.md) | [简体中文](README.md) · [← Back to Baro](../README.en.md)

> **Read-only vitals for iPhone & iPad. Zero intrusion.**
> A pure read-only native iOS / iPadOS system monitor with Liquid Glass UI, Dynamic Island Live Activities, and interactive Home/Lock Screen widgets.

## Features

- **Default Zero Permissions & Pure Read-Only**: No location, Bluetooth, or local-network prompts at launch; zero telemetry and zero third-party dependencies (Motion access is only requested on demand when you manually enable the hardware barometer).
- **3-Tab Bento Cockpit**: Floating Liquid Glass dock organizes **Vitals / Sensors / Device** (plus an **Overview** cockpit on iPad wide layouts) with a 2×2 matrix and full-width network banner—no endless vertical scrolling.
- **Dynamic Island & Lock Screen Live Activities (`ActivityKit`)**: 1-tap toggle for **Network Speed (`↓ / ↑`)** or **System Vitals (`CPU / RAM`)**, supporting both Dynamic Island phones and Lock Screen / Notification Center banners on iPhone SE & iPad, with `context.isStale` pause indication when backgrounded.
- **Interactive Home & Lock Screen Widgets (`WidgetKit`)**: Small / Medium / Large Home Screen widgets (with on-widget refresh intent) plus Circular / Rectangular / Inline Lock Screen accessories with `.privacySensitive()` masking.
- **Live System Metrics**:
  - **CPU**: System/app utilization, interactive sparkline (touch scrub & iPad pointer hover), P/E cluster bars, and expandable per-core chart.
  - **Unified Memory**: Active / Wired / Compressed segmented bar, `os_proc_available_memory` budget, and pressure evaluation (Widget extension skips its 30 MB Jetsam cap to reflect true system pressure).
  - **Battery & Thermal**: Circular gauge, 4-tier `ProcessInfo.thermalState` indicator, and Low Power Mode state.
  - **Network**: `NWPathMonitor` link detection (Wi-Fi / Cellular / Wired), 5G/4G radio tech, VPN & IPv6 detection (IPv6-only cellular safe), 32-bit counter wrap-around & driver-reset spike filtering, local IP, and session totals.
  - **Storage**: Important-usage free space aligned with iOS Settings, low-space alert tints, and purgeable cache estimate.
  - **30Hz Precision Bubble Level & IMU (Zero Prompts)**: Dedicated 30Hz channel with shortest-angle EMA smoothing (wrap-safe across ±180°), level-aligned haptic feedback, magnetometer (µT) sparkline, pitch/roll, and vibration (g).
  - **Display, Audio & Metal GPU (Zero Prompts)**: Brightness, max refresh rate, P3/EDR headroom, read-only audio output route & volume, Metal GPU family, raytracing, and recommended max working set.
  - **Hardware Barometer (Optional, Off by Default)**: Real-time `CMAltimeter` pressure (hPa), auto-scaled sparkline, and zeroable relative altitude.
  - **Privacy Manifest & Sanitized Snapshot Export**: Ships with [`PrivacyInfo.xcprivacy`](Shared/PrivacyInfo.xcprivacy); snapshot export masks public IPv4 addresses, generalizes Bluetooth accessory names to route categories, and sets a 5-minute clipboard expiration.

## iOS Sandbox Scope

Due to public iOS/iPadOS sandbox boundaries, third-party apps cannot access:
- Raw Celsius temperature sensors (mapped instead via Apple's 4-tier `thermalState`);
- Real-time system wattage (W) or battery cycle count / health percentage;
- Process lists or per-app CPU/memory usage of other apps.

## Sideload onto a Real Device with a Free Apple ID (3 Steps)

> App Groups are intentionally **not configured**, so personal free Apple IDs can sign both targets without a paid Developer account.

1. Open the project in Xcode (or regenerate via `python3 BaroMobile/scripts/generate_xcodeproj.py`):
   ```bash
   open BaroMobile/BaroMobile.xcodeproj
   ```
2. Select your signing Team for **both** targets (`BaroMobile` and `BaroMobileWidget`):
   - Click **BaroMobile** at the top of the Project Navigator;
   - Open **Signing & Capabilities** for both **BaroMobile** and **BaroMobileWidget**;
   - Choose your personal Apple ID under **Team** (if Bundle ID conflicts, rename `com.baro.mobile` with a unique prefix and update the widget to `<main-id>.widget`).
3. Connect your iPhone or iPad, pick your device as the run destination, and press **Run (⌘R)** (trust your developer certificate under *Settings → General → VPN & Device Management* on first launch).

## Verification & Tests

```bash
# Lint Info.plist and PrivacyInfo.xcprivacy
plutil -lint BaroMobile/App/Info.plist BaroMobile/Widget/Info.plist BaroMobile/Shared/PrivacyInfo.xcprivacy

# Run host-side Swift logic test suites
swiftc -swift-version 6 \
  BaroMobile/Shared/Models/*.swift \
  BaroMobile/Shared/Storage/*.swift \
  BaroMobile/Shared/Formatting/*.swift \
  BaroMobile/Shared/Collectors/*.swift \
  BaroMobile/Shared/Diagnostics/*.swift \
  BaroMobile/Tests/run_host_tests.swift \
  -o /tmp/baro_host_tests && /tmp/baro_host_tests

# Build App, Widget & XCTest targets for iOS Simulator
xcodebuild -project BaroMobile/BaroMobile.xcodeproj \
  -scheme BaroMobile \
  -sdk iphonesimulator \
  -destination 'generic/platform=iOS Simulator' \
  CODE_SIGNING_ALLOWED=NO \
  build-for-testing
```
