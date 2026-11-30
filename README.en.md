# Baro

[![CI](https://github.com/seaskyx2/Baro/actions/workflows/ci.yml/badge.svg)](https://github.com/seaskyx2/Baro/actions/workflows/ci.yml)
[![Release](https://github.com/seaskyx2/Baro/actions/workflows/release.yml/badge.svg)](https://github.com/seaskyx2/Baro/actions/workflows/release.yml)
[![License: MIT](https://img.shields.io/badge/License-MIT-blue.svg)](LICENSE)

[English](README.en.md) | [简体中文](README.md)

> **Read-only vitals for macOS, iOS & iPadOS. Zero intrusion.**
> A lightweight, pure read-only native system status monitor built for Apple Silicon macOS (Liquid Glass menu bar) and iOS / iPadOS.
> Repository: https://github.com/seaskyx2/Baro

## Core Philosophy

Baro (*Barometer* + *Menu Bar*) is strictly **Read-Only by Construction**:

- **Zero Control, Zero Cleanup, Zero Writes**: Never kills processes, never overrides fan curves, never deletes files, and never alters system settings.
- **Zero Background Residue**: Single-process native Swift app — no `PrivilegedHelper`, no `LaunchDaemon`, no `WidgetsExtension`. Dragging `Baro.app` to Trash removes it completely.
- **Zero Privacy Prompts**: Requests neither Location (SSID) nor Bluetooth permissions (Apple peripheral batteries are read silently via `IOKit HID`). No network access by default (only when you manually click "Check for Updates" in the About window), zero telemetry, zero donation popups.
- **Cold / Hot Tiered Sampling**: While collapsed, only visible menu bar metrics are lightly sampled and the hidden panel performs zero redraws; expanding the dashboard activates full hardware & per-app sampling; screen/system sleep pauses all timers automatically.
- **Native Liquid Glass Aesthetics**: Uses native `.glassEffect` on macOS 26/27 (with graceful `.ultraThinMaterial` fallback on macOS 15), Bento card layout, and `.monospacedDigit()` alignment across every readout.

## Features

- **Single-Slot Precision Menu Bar**: 5 optically balanced native styles (*Dual-Row Precision*, *Inline Pill*, *Pulse Graph*, *Micro Meters*, *Halo Dot*) with a dynamic load-deflecting barometer dial, live preview in Preferences, and instant right-click switching.
- **Per-Core CPU Monitoring**: Apple Silicon P-Core vs. E-Core cluster averages, expandable per-core real-time bar chart drawer, and Load Averages.
- **Unified Memory**: Activity Monitor-aligned accounting (App, Wired, Compressed), Swap usage, and memory pressure state.
- **Apple Silicon Power, GPU & Thermals (No `sudo`)**: Reads GPU usage and energy via `libIOReport`, combined with `PowerTelemetryData` and read-only `AppleSMC` for system wattage, filtered die/zone temperatures, and fan RPM.
- **Network & Disk Space**: 64-bit interface counters (immune to 4GB wrap-around), live rates, local IP, session totals; **always-visible menu bar disk space** (free GB/TB or used %, low-space color warnings), purgeable cache breakdown, external volume bars, block I/O throughput, plus **non-root NVMe S.M.A.R.T. health & TBW**.
- **Sleep Blocker Detection**: Uses `IOPMCopyAssertionsByProcess` (zero permissions) to surface user apps preventing display or system sleep.
- **Permission-Free Global Hotkey & Sanitized Snapshot**: Toggle dashboard anytime with `⌃⌥B` / `⌃⇧B` / `⌥⌘B` (no Accessibility prompt); 1-click copy sanitized text snapshot (no IPs or personal paths).
- **Adaptive Battery & Power Card**: Full battery ring gauge, charge/discharge watts, health %, cycle count, temperature, and adapter wattage on MacBooks; AC power telemetry and Apple HID peripheral batteries on desktop Macs (plus a desktop preview toggle in Preferences).
- **Parent-App Aggregated Top Processes**: Merges scattered Helper/Renderer subprocesses under their parent `.app` bundle to pinpoint CPU and memory hogs cleanly.
- **Plain-Language Health Summary**: Concise status pill summarizing system state at a glance.

## Design Positioning

Different macOS monitors serve different needs. Baro focuses strictly on **pure read-only, single-process, zero-permission-prompt** monitoring:

| Dimension | **Baro** | Stats | AirStats | iStat Menus |
| :--- | :---: | :---: | :---: | :---: |
| License | MIT | MIT | Open Source | Commercial |
| Design Scope | Pure read-only single process | Full modular suite (with optional controls & widgets) | Minimalist readout | Comprehensive pro suite |
| Zero Location / Bluetooth Prompts | ✅ | Depends on enabled modules | ✅ | Depends on enabled modules |
| Single-Slot 5 Precision Styles (Notch-Safe) | ✅ | Multi-item modules | Compact single item | ✅ |
| Non-root Power + NVMe TBW + Sleep Blocker Notice | ✅ | Power & SMART supported | Essential vitals | ✅ |
| Idle Panel Memory Release & Render Deduplication | ✅ | Persistent views | ✅ | ✅ |

## Download & Install

1. Download the latest `Baro-v*-macOS-arm64.zip` from [GitHub Releases](https://github.com/seaskyx2/Baro/releases) and unzip it.
2. Move `Baro.app` into `/Applications`.
3. Since releases are ad-hoc signed without paid Apple notarization, run this one-time command if Gatekeeper prompts on first launch:

```bash
xattr -cr /Applications/Baro.app
open /Applications/Baro.app
```

## Baro for iOS / iPadOS (BaroMobile)

A native universal iPhone & iPad companion app is available under [`BaroMobile/`](BaroMobile/README.en.md) with zero third-party dependencies and free Apple ID sideloading support:

- **3-Tab Bento Cockpit**: Floating Liquid Glass dock organizing **Vitals / Sensors / Device** (plus an **Overview** cockpit on iPad wide layouts) without long scrolling.
- **Dynamic Island & Lock Screen Live Activities (`ActivityKit`)**: 1-tap toggle for live network throughput (`↓ / ↑`) or `CPU / RAM`, with `context.isStale` background-pause awareness.
- **Interactive Home & Lock Screen Widgets (`WidgetKit`)**: Small / Medium / Large widgets with on-widget refresh intent, system-aligned memory pressure evaluation, and `.privacySensitive()` lock-screen masking.
- **30Hz Precision Bubble Level & Optional Barometer**: Zero unsolicited prompts on launch; 30Hz level & magnetometer run permission-free, while the hardware barometer requests Motion access only when manually enabled.
- **Privacy Manifest & Sanitized Snapshot Export**: Includes `PrivacyInfo.xcprivacy`; snapshot export masks public IPs and Bluetooth accessory names, with 5-minute clipboard expiration.

👉 Full feature list and 3-step install guide: [BaroMobile Documentation](BaroMobile/README.en.md)

## Documentation

- **User Guide**: [English](docs/USER_GUIDE.en.md) | [简体中文](docs/USER_GUIDE.md)
- **Mobile Edition**: [Baro for iOS / iPadOS (English)](BaroMobile/README.en.md) | [简体中文](BaroMobile/README.md)
- **Governance & Specs**: [Security Policy](SECURITY.md) · [Changelog](CHANGELOG.md) · [PRD](docs/PRD.md) · [Architecture](docs/ARCHITECTURE.md) · [UI / UX Design](docs/DESIGN.md)

## Build from Source

```bash
# Run unit tests
swift test

# Run read-only CLI hardware probe
swift run Baro --probe

# Build standalone Baro.app and distributable zip (outputs to dist/)
./scripts/build_app.sh
open dist/Baro.app
```
