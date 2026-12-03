# Security Policy

## Security & Privacy Guarantees

Baro (both macOS and `BaroMobile` for iOS/iPadOS) is designed as a **pure read-only, zero-intrusion** system monitor:

- **Zero Control / Zero Modification**: Does not kill processes, alter fan curves, clean files, install privileged helpers, or write system settings.
- **Offline by Default**:
  - **macOS (`Baro`)**: Only performs a read-only HTTPS request to the GitHub Releases API when the user explicitly clicks "Check for Updates" in the About window.
  - **iOS / iPadOS (`BaroMobile`)**: Contains zero networking code (`URLSession`, `WKWebView`, telemetry, or analytics) and declares `NSPrivacyTracking = false` in [`BaroMobile/Shared/PrivacyInfo.xcprivacy`](BaroMobile/Shared/PrivacyInfo.xcprivacy).
- **Minimal Permissions**:
  - **macOS**: Does not request Location (Wi-Fi SSID), Accessibility, or Bluetooth privacy permissions.
  - **iOS / iPadOS**: Launches with zero permission prompts. Motion & Fitness permission (`NSMotionUsageDescription`) is requested on demand only if the user manually enables the optional hardware barometer card (used locally to read atmospheric pressure, relative altitude, and today's steps/floors climbed without recording tracks).
- **Sanitized Snapshot Exports**: Plain-text snapshot exports mask public IPv4 addresses, generalize private IPv4 prefixes, redact personal Bluetooth accessory names to generic route types, and expire clipboard copies after 5 minutes on iOS.

## Supported Versions

| Edition / Version | Supported |
| :--- | :---: |
| macOS (`1.6.x`) | ✅ |
| macOS (`< 1.6.0`) | ⚠️ Upgrade to latest release |
| iOS / iPadOS (`BaroMobile` `1.0.x`) | ✅ |

## Reporting a Vulnerability

If you discover a security vulnerability, privacy leak, memory safety issue (Mach / IOKit / POSIX interop), or privilege/sandbox boundary bug:

1. **Please do not** open a public GitHub Issue with exploit details before triage.
2. Prefer reporting privately via **GitHub Security Advisories** (`Security → Advisories → Report a vulnerability` on https://github.com/seaskyx2/Baro), or contact the repository maintainer directly.
3. Include affected platform/commit, reproduction steps, and potential impact. Valid reports are acknowledged promptly and patched with regression tests.
