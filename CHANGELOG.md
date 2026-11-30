# Changelog

All notable changes to **Baro** (macOS & iOS/iPadOS) are documented in this file.

## [1.5.0] - 2026-11-30

### Added
- **BaroMobile (iOS / iPadOS Universal App & WidgetKit Extension)**:
  - Floating Liquid Glass 3-tab Bento cockpit (`Vitals` / `Sensors` / `Device`, plus `Overview` on iPad wide layouts) with half-sheet core detail drawers.
  - **Dynamic Island & Lock Screen Live Activities (`ActivityKit`)**: Real-time download/upload throughput or `CPU / RAM` capsule with `context.isStale` background-pause awareness.
  - **Interactive Home & Lock Screen Widgets (`WidgetKit`)**: Small / Medium / Large Home Screen widgets (with on-widget refresh intent) and Circular / Rectangular / Inline Lock Screen widgets—intentionally free of App Groups so personal free Apple IDs can sideload seamlessly.
  - **30Hz Precision Bubble Level & IMU**: Dedicated high-frequency `CMMotionManager` stream with shortest-angle EMA smoothing across ±180° and level haptic feedback (zero permissions).
  - **Optional Hardware Barometer**: On-demand `CMAltimeter` pressure (hPa), auto-scaled sparkline, and zeroable relative altitude (off by default to keep launch prompt-free).
  - **Display, Audio & Metal GPU Card**: Screen brightness, max FPS, P3/EDR headroom, read-only audio route & volume, Metal GPU family, raytracing, and max working set.
  - **Privacy Manifest**: Added [`BaroMobile/Shared/PrivacyInfo.xcprivacy`](BaroMobile/Shared/PrivacyInfo.xcprivacy) covering Required Reason APIs (`CA92.1`, `35F9.1`, `E174.1`) for both App and Widget targets.
- **GitHub Automation & Governance**:
  - Added [`.github/workflows/ci.yml`](.github/workflows/ci.yml) covering macOS `swift test`, static read-only audit, `plutil -lint`, `BaroMobile` host logic tests, iOS Simulator `build-for-testing`, and `project.pbxproj` privacy leak gates.
  - Added [`SECURITY.md`](SECURITY.md), [`BaroMobile/README.en.md`](BaroMobile/README.en.md), and `CHANGELOG.md`; synchronized bilingual `README.md` / `README.en.md`.

### Fixed (Post-Audit Hardening for BaroMobile)
- **Widget Jetsam False Critical Alert**: Added `includeProcessBudget` parameter to `MobileMemoryCollector` and skipped `os_proc_available_memory()` & Metal GPU initialization in `BaroWidgetProvider` so WidgetKit's 30 MB extension budget no longer triggers false permanent red "Memory Critical" states on real devices.
- **Settings `willSet` Lag & Swift 6 Concurrency**: Fixed Combine `@Published` `willSet` old-value reads for refresh interval, low-power adaptation, motion card toggle, and language; added `.receive(on: DispatchQueue.main)` and pause guards to all `ProcessInfo` / memory notifications.
- **30Hz Render Isolation**: Decoupled 30Hz IMU updates into `MobileMotionStream` with coalesced main-actor delivery and removed synchronous `ISO8601DateFormatter` snapshot precomputation from `BaroMobileRootView.body`.
- **Live Activity Race & Stale Guard**: Serialized `stop()`/`start()` activity operations, throttled updates, observed `activityStateUpdates`, and rendered paused state when `context.isStale` is true.
- **Privacy & Edge Cases**: Redacted Bluetooth accessory names in exported snapshots, fully masked public IPv4 addresses, set 5-minute clipboard expiration, added `.privacySensitive()` to Lock Screen widgets, tightened 32-bit network reset spike rejection across `>= 2s` intervals using monotonic uptime, combined `MACH_TASK_BASIC_INFO` + `TASK_THREAD_TIMES_INFO` for CPU fallback, guarded non-finite formatter inputs, and hardened build scripts (`tempfile.TemporaryDirectory`, filename allowlist, plist escaping, zero `DEVELOPMENT_TEAM` persistence).

## [1.4.2] - 2026-11-28
- Hardened collectors, panel top anchor, alert sampling, URL/SemVer validation, and GitHub Actions release supply chain pinning.
- Synced Homebrew Cask (`packaging/homebrew/baro.rb`).

## [1.4.1] - 2026-11-28
- Fixed cold-mode alert sampling, dropped unsampled transient peaks, improved dynamic card flow, and added rounding guards.

## [1.4.0] - 2026-11-28
- Added always-visible menu bar disk space readout across all 5 styles, purgeable cache breakdown, and low-space color warnings.

## [1.3.1] - 2026-11-27
- Prevented `NSWindow` over-release crash when closing Preferences or About windows.

## [1.3.0] - 2026-11-27
- Modularized `BaroCore` / `BaroKit`, hardened hardware collectors, split menu bar renderer, and added bitmap QA tests.

## [1.2.x] - 2026-11-27
- Added 64-bit network counters, non-root NVMe S.M.A.R.T. & TBW, sleep-blocker detection (`IOPMCopyAssertionsByProcess`), global hotkey, render deduplication, manual update check, and redesigned 5 optically balanced menu bar styles.

## [1.1.x] - 2026-11-27
- Rewrote menu bar rendering with AppKit native template images, process metadata caching, bilingual ZH/EN UI, and About window.

## [1.0.0] - 2026-11-27
- Initial release of Baro — pure read-only, zero-intrusion macOS menu bar system monitor.
