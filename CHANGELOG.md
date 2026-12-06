# Changelog

All notable changes to **Baro** (macOS & iOS/iPadOS) are documented in this file.

## [1.6.4] - 2026-12-06

### Added
- **Multi-Interface Network Telemetry & Expandable Drawer**:
  - Added read-only default-route primary interface detection via `SystemConfiguration` (`State:/Network/Global/IPv4` / `IPv6` + `Setup:/.../ServiceOrder` fallback under full-tunnel `utun` VPNs), language-independent IOKit Thunderbolt Bridge classification, and Ethernet link negotiation speed detection via `SIOCGIFXMEDIA` / `SIOCGIFMEDIA` (flagging slow `10/100 Mbps` links and recognizing `1G`/`2.5G`/`5G`/`10G`/`25G+` extended subtypes).
  - Added per-interface real-time download/upload speed tracking, non-link-local IPv6 support, active `utun` tunnel count, and an expandable `NetworkCardView` drawer displaying active physical links cleanly within `156pt` without requesting Location Services or Wi-Fi SSID permissions.
  - Updated `Baro --probe` (`Net Links`) and sanitized `SnapshotExporter` (strictly omitting all IPv4/IPv6 addresses and personalized port names).

### Fixed (Pre-Release Full-Code-Audit Hardening)
- Moved all `SystemConfiguration`, `IOKit`, `sysctl`, `getifaddrs`, and `ioctl` calls outside `NetworkCollector.lock` to prevent wake-time `@MainActor` lock blocking on `resetBaseline()`; switched traffic & port cache timers to monotonic `systemUptime`, bypassed heavy interface probes in cold menu-bar mode, invalidated cache on hot-plugged interfaces, bound `localIPAddress` strictly to the primary interface, and added `sockaddr` size guards + saturating `UInt64` addition.

## [1.6.3] - 2026-12-03

### Fixed (Full-Code-Audit Hardening for v1.6.1–v1.6.2)
- **Thread-Safe Power Source Monitor Lifecycle (`[P1]`)**: Added lock-guarded idempotent `invalidate()` and main-runloop cleanup (`CleanupPayload`) in `PowerSourceChangeMonitor` to eliminate cross-thread `Unmanaged` Use-After-Free risk; disconnected monitoring cleanly on `SamplingCoordinator.stop()` and switched `captureFreshSnapshot` to `[weak self]`.
- **Zero-Flash MacBook Popover Open (`[P1]`)**: Probed built-in battery presence once into `HostStaticInfo.hasInternalBattery` so `DashboardPopoverView` renders Option B's wide layout immediately on open without flashing through the 3×2 desktop grid.
- **Cache Invalidation Race & Hot Sampling Cadence (`[P2]`)**: Added `batteryCacheGeneration` in `CollectorEngine` so concurrent hot ticks cannot overwrite `invalidateBatteryCache()` after AC plug/unplug; lowered hot battery throttle from `1.5s` to `0.5s` to eliminate `Power & GPU` sparkline stair-stepping; prevented cold-mode `sampleCold` from reusing 15s-stale battery system load for menu bar power.
- **Power Flow Fallback & UI Polish (`[P2]` / `[P3]`)**: Clamped positive `(PDTR - PSTR)` losses to `0.0W` when `!isCharging` (fixing high-load AC Bypass misreporting), aligned `flt ` current unit scaling with voltage unit (`V` vs `mV`) to eliminate 1000× trickle current spikes, bounded SMC `dataSize <= 32`, corrected `.assisting`/`.bypass` remaining-time subtitles, and added `.minimumScaleFactor(0.8)` guards to narrow wide-banner text slots.

## [1.6.2] - 2026-12-03

### Changed
- **Laptop-Adaptive Option B Layout**: On MacBooks (or when "Preview Laptop Battery Card" is enabled on desktops), `DashboardPopoverView` renders an upper 2×2 Compute/Network grid (`CPU`, `Memory`, `Power & GPU`, `Network`) paired with lower full-width `BatteryPowerCardView` (featuring an always-visible 3-node Power Flow schematic alongside the battery ring) and `DiskCardView` (featuring inline NVMe S.M.A.R.T. health, TBW, and power-on/temp telemetry). Desktops default back to the classic 3×2 grid.
- **Explicit SoC vs. System Total Power Labels**: Clarified `PowerGPUCardView` sublabels (`SoC · CPU ...` vs. `System · GPU ...`) so users can distinguish pure chip power from whole-machine load.

### Fixed
- **Same-Tick `PSTR` Synchronization**: Unified hot-mode fallback `packageWatts` with `sampledBattery.systemLoadWatts` inside `CollectorEngine.resolveSiliconPower` (while keeping cold-mode menu bar telemetry on fresh `PSTR` independent of the 15s cold battery throttle), eliminating cross-card sampling drift.
- **S.M.A.R.T. Wide Row Guard**: Hid `0h` power-on hours in `DiskCardView`'s wide layout when the SSD does not report power-on hours.

## [1.6.1] - 2026-12-03

### Added
- **Real-Time AppleSMC Power Flow Telemetry**: Added read-only 1 Hz SMC power flow queries (`PDTR` adapter input, `PSTR`/`PHPC` system load, and auto-endian `B0AV` × `B0AC` net battery flow) plus `PowerFlowMode` state tracking (`charging` / `bypass` / `assisting` / `discharging`) across `BaroCore`, `SnapshotExporter`, and `Baro --probe`.
- **AlDente-Inspired Power Flow UI**: Upgraded `BatteryPowerCardView` with 4-state status badges, a compact inline Power Flow pill strip (`Adapter → System · Battery`), and an expandable 3-node schematic drawer (`Adapter` → `System` ↔ `Battery`) available on all laptops regardless of attached USB peripherals.

### Fixed
- **Instant AC Plug/Unplug Refresh & Consistency**: Registered `IOPSNotificationCreateRunLoopSource` (`PowerSourceChangeMonitor`) to immediately invalidate battery cache and trigger sampling on power-source transitions and panel open, tightened hot battery polling throttle from `8s` to `1.5s`, added signed 64-bit decoding for `PowerTelemetryData.BatteryPower`, and enforced physical consistency guards when `ExternalConnected == false` to eliminate stale `+18.0 W` / adapter readouts after unplugging.

## [1.6.0] - 2026-12-03

### Added
- **macOS Hardware & Power Readouts**:
  - Added read-only USB / Thunderbolt link negotiation speed detection (`IOUSBHostDevice` / `IOThunderboltSwitch` with slow USB 2.0 cable highlighting), online display summary (resolution, HiDPI, ProMotion FPS, EDR), audio output sample rate, and silent Mic/Cam in-use indicators (`HardwareMediaCollector` & `HardwareStatusStripView`).
  - Added USB-C PD adapter voltage & current decoding (`AdapterVoltage` / `Current`) to `BatteryPowerCardView` and snapshot exports.
- **iOS / iPadOS Hardware & Sensor Enhancements**:
  - Upgraded Sensor Cockpit into a fixed-height 3-mode precision instrument (`Level` / `3-Axis Seismometer` with Peak G reset / zero-location `Magnetic Compass` with calibration pill).
  - Added same-permission daily steps & floors climbed readouts (`CMPedometer`, only queried when barometer is authorized & running) plus a half-sheet Network & Physical Interface detail drawer (`utun` count, MTU, per-interface 64-bit accumulated session bytes).
  - Added on-demand window FPS probe (`MobileDisplayFPSProbe`), audio channels/I/O latency, hardware decode pills (`AV1` / `HEVC` / `ProRes`), static biometry capability inference, and connected HID/game-controller battery indicators.
- **Swiss Grid & Equal-Height UI Redesign**:
  - Introduced `BaroEqualHeightTwoColumnRow`, `BaroLayout`, `BaroMobileLayout`, unified 13pt/14pt icon slots, four-track equalized 2×2 bento cards, custom liquid-glass segmented controls, and widened macOS dashboard (`388pt`) with multi-screen scroll sync.

### Fixed (Multi-Perspective Code & Security Audit Hardening)
- Separated modern `IOUSBHost` `USBSpeed` (`kIOUSBHostConnectionSpeed*`) and legacy `Device Speed` (`kUSBDeviceSpeed*`) enum mappings to eliminate false USB 2.0 / 3.2 speed reporting.
- Fixed full-duplex CoreAudio devices false-triggering mic occupancy during playback-only sessions via `kAudioObjectPropertyScopeInput` + `kAudioStreamPropertyIsActive`, bounded CoreAudio/CMIO buffer lengths cleanly, and removed fabricated `48.0 kHz` / `@0Hz` defaults.
- Replaced `LocalAuthentication` runtime checks with static `DeviceSpecReader.inferBiometryKind` (zero `ITMS-90683` App Store risk), synchronized `NSMotionUsageDescription` disclosure, guarded `CADisplayLink` lifecycle with `scenePhase` & `deinit`, and fixed macOS `NSHostingController.sizingOptions` (`.intrinsicContentSize`) plus IMU peak-reset generation races.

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
