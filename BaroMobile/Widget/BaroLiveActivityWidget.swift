import ActivityKit
import SwiftUI
import WidgetKit

struct BaroLiveActivityWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: BaroLiveAttributes.self) { context in
            // 锁屏 / 通知中心实时横幅（支持全系 iPhone、iPhone SE 及 iPad）
            lockScreenBanner(context: context)
                .activityBackgroundTint(Color(red: 0.06, green: 0.14, blue: 0.24).opacity(0.85))
                .activitySystemActionForegroundColor(.white)
        } dynamicIsland: { context in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    HStack(spacing: 6) {
                        BarometerDialGlyph(
                            stress: stressValue(for: context.state.healthLevelRaw),
                            level: healthLevel(for: context.state.healthLevelRaw)
                        )
                        .frame(width: 24, height: 24)
                        Text("Baro")
                            .font(.system(size: 13, weight: .bold))
                    }
                }
                DynamicIslandExpandedRegion(.trailing) {
                    HStack(spacing: 4) {
                        Circle()
                            .fill(BaroMobilePalette.thermalColor(for: thermalLevel(for: context.state.thermalLevelRaw)))
                            .frame(width: 7, height: 7)
                        Text(batteryLabel(context.state))
                            .font(.system(size: 12, weight: .semibold).monospacedDigit())
                    }
                }
                DynamicIslandExpandedRegion(.bottom) {
                    if context.isStale {
                        HStack(spacing: 6) {
                            Image(systemName: "pause.circle.fill")
                                .foregroundStyle(.secondary)
                            Text("Paused ·")
                            Text(context.state.updatedAt, style: .relative)
                        }
                        .font(.system(size: 12, weight: .medium))
                        .foregroundStyle(.white.opacity(0.75))
                        .padding(.top, 6)
                    } else {
                        HStack(spacing: 10) {
                            islandMetricBox(
                                label: "↓",
                                value: context.state.downloadRateText,
                                tint: BaroMobilePalette.download
                            )
                            islandMetricBox(
                                label: "↑",
                                value: context.state.uploadRateText,
                                tint: BaroMobilePalette.upload
                            )
                            islandMetricBox(
                                label: "CPU",
                                value: "\(context.state.cpuPercent)%",
                                tint: BaroMobilePalette.pCore
                            )
                            islandMetricBox(
                                label: "RAM",
                                value: "\(context.state.memoryPercent)%",
                                tint: BaroMobilePalette.memoryApp
                            )
                        }
                        .padding(.top, 4)
                    }
                }
            } compactLeading: {
                if context.isStale {
                    Text("Baro")
                        .font(.system(size: 11.5, weight: .bold, design: .rounded))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                } else if context.state.displayMode == .networkSpeed {
                    HStack(spacing: 2) {
                        Text("↓")
                            .foregroundStyle(BaroMobilePalette.download)
                        Text(context.state.downloadRateText)
                            .monospacedDigit()
                    }
                    .font(.system(size: 12, weight: .bold, design: .rounded))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                } else {
                    Text("CPU \(context.state.cpuPercent)%")
                        .font(.system(size: 11.5, weight: .bold, design: .rounded).monospacedDigit())
                        .foregroundStyle(BaroMobilePalette.download)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }
            } compactTrailing: {
                if context.isStale {
                    Image(systemName: "pause.fill")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.secondary)
                } else if context.state.displayMode == .networkSpeed {
                    HStack(spacing: 2) {
                        Text("↑")
                            .foregroundStyle(BaroMobilePalette.upload)
                        Text(context.state.uploadRateText)
                            .monospacedDigit()
                    }
                    .font(.system(size: 12, weight: .bold, design: .rounded))
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                } else {
                    Text("RAM \(context.state.memoryPercent)%")
                        .font(.system(size: 11.5, weight: .bold, design: .rounded).monospacedDigit())
                        .foregroundStyle(BaroMobilePalette.upload)
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                }
            } minimal: {
                BarometerDialGlyph(
                    stress: stressValue(for: context.state.healthLevelRaw),
                    level: healthLevel(for: context.state.healthLevelRaw)
                )
                .frame(width: 18, height: 18)
            }
        }
    }

    private func lockScreenBanner(context: ActivityViewContext<BaroLiveAttributes>) -> some View {
        let thermal = thermalLevel(for: context.state.thermalLevelRaw)
        let health = healthLevel(for: context.state.healthLevelRaw)

        return HStack(spacing: 12) {
            BarometerDialGlyph(
                stress: stressValue(for: context.state.healthLevelRaw),
                level: health
            )
            .frame(width: 30, height: 30)

            if context.isStale {
                VStack(alignment: .leading, spacing: 3) {
                    HStack(spacing: 6) {
                        Image(systemName: "pause.circle.fill")
                            .font(.system(size: 13))
                            .foregroundStyle(.white.opacity(0.75))
                        Text("Baro · \(context.attributes.deviceModelName)")
                            .font(.system(size: 14, weight: .bold))
                            .foregroundStyle(.white)
                            .lineLimit(1)
                    }
                    HStack(spacing: 4) {
                        Text("后台已暂停 · 更新于")
                        Text(context.state.updatedAt, style: .relative)
                    }
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(.white.opacity(0.72))
                    .lineLimit(1)
                }
            } else if context.state.displayMode == .networkSpeed {
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 10) {
                        HStack(spacing: 3) {
                            Text("↓")
                                .foregroundStyle(BaroMobilePalette.download)
                            Text("\(context.state.downloadRateText)/s")
                                .monospacedDigit()
                        }
                        HStack(spacing: 3) {
                            Text("↑")
                                .foregroundStyle(BaroMobilePalette.upload)
                            Text("\(context.state.uploadRateText)/s")
                                .monospacedDigit()
                        }
                    }
                    .font(.system(size: 15, weight: .bold, design: .rounded))
                    .foregroundStyle(.white)

                    Text("CPU \(context.state.cpuPercent)% · RAM \(context.state.memoryPercent)% · \(context.attributes.deviceModelName)")
                        .font(.system(size: 11, weight: .medium).monospacedDigit())
                        .foregroundStyle(.white.opacity(0.75))
                        .lineLimit(1)
                }
                .privacySensitive()
            } else {
                VStack(alignment: .leading, spacing: 2) {
                    Text("CPU \(context.state.cpuPercent)% · RAM \(context.state.memoryPercent)%")
                        .font(.system(size: 15, weight: .bold, design: .rounded).monospacedDigit())
                        .foregroundStyle(.white)
                    Text("↓ \(context.state.downloadRateText)/s · ↑ \(context.state.uploadRateText)/s · \(context.attributes.deviceModelName)")
                        .font(.system(size: 11, weight: .medium).monospacedDigit())
                        .foregroundStyle(.white.opacity(0.75))
                        .lineLimit(1)
                }
                .privacySensitive()
            }

            Spacer(minLength: 4)

            VStack(alignment: .trailing, spacing: 3) {
                HStack(spacing: 4) {
                    Circle()
                        .fill(BaroMobilePalette.thermalColor(for: thermal))
                        .frame(width: 7, height: 7)
                    Text(batteryLabel(context.state))
                        .font(.system(size: 12, weight: .bold).monospacedDigit())
                        .foregroundStyle(.white)
                }
                Text("Baro")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.white.opacity(0.6))
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
    }

    private func batteryLabel(_ state: BaroLiveAttributes.ContentState) -> String {
        if state.isSimulatorBattery { return "SIM" }
        if state.batteryPercent < 0 { return "--" }
        return "\(state.batteryPercent)%"
    }

    private func islandMetricBox(label: String, value: String, tint: Color) -> some View {
        VStack(spacing: 2) {
            Text(label)
                .font(.system(size: 10, weight: .bold))
                .foregroundStyle(tint)
            Text(value)
                .font(.system(size: 12.5, weight: .bold, design: .rounded).monospacedDigit())
                .foregroundStyle(.white)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 5)
        .background(Color.white.opacity(0.08), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private func thermalLevel(for raw: Int) -> MobileThermalLevel {
        MobileThermalLevel(rawValue: raw) ?? .nominal
    }

    private func healthLevel(for raw: String) -> MobileHealthLevel {
        MobileHealthLevel(rawValue: raw) ?? .calm
    }

    private func stressValue(for raw: String) -> Double {
        switch MobileHealthLevel(rawValue: raw) ?? .calm {
        case .calm: return 0.22
        case .moderate: return 0.56
        case .elevated: return 0.88
        }
    }
}
