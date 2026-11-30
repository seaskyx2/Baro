import SwiftUI
import UIKit

public struct MobileBarometerCardView: View {
    public let barometer: MobileBarometerSnapshot
    public let pressureHistory: [Double]
    public let isEnabledInSettings: Bool
    public let lang: MobileResolvedLanguage
    public let onEnable: () -> Void
    public let onDisable: () -> Void
    public let onResetAltitude: () -> Void

    @Environment(\.openURL) private var openURL

    public var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Label(MobileL10n.t("气压晴雨表", "Barometer", lang: lang), systemImage: "barometer")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.secondary)
                Spacer()

                if let hpa = barometer.pressureHPa, barometer.isRunning {
                    Text(weatherStatusText(hPa: hpa))
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(weatherStatusColor(hPa: hpa))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(weatherStatusColor(hPa: hpa).opacity(0.13), in: Capsule())
                } else {
                    Text(MobileL10n.t("可选传感", "Optional", lang: lang))
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(Color.primary.opacity(0.07), in: Capsule())
                }
            }

            if !barometer.isAvailable {
                Text(MobileL10n.t("当前设备或模拟器不包含硬件气压传感器。", "Hardware barometer is unavailable on this device or simulator.", lang: lang))
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 6)
            } else if barometer.authState == .denied || barometer.authState == .restricted {
                VStack(alignment: .leading, spacing: 8) {
                    Text(MobileL10n.t("未获得「运动与健身」权限，无法读取物理气压计。", "Motion & Fitness permission is disabled for barometer readings.", lang: lang))
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                    Button {
                        if let url = URL(string: UIApplication.openSettingsURLString) {
                            openURL(url)
                        }
                    } label: {
                        Label(MobileL10n.t("前往系统设置开启", "Open System Settings", lang: lang), systemImage: "gear")
                            .font(.system(size: 12, weight: .semibold))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.small)
                }
            } else if !isEnabledInSettings || !barometer.isRunning {
                VStack(alignment: .leading, spacing: 8) {
                    Text(
                        MobileL10n.t(
                            "调用 iPhone/iPad 内置物理气压计，实时监测大气压 (hPa) 与相对海拔爬升。为保持默认零弹窗，需手动点击启用。",
                            "Reads the built-in barometer for real-time atmospheric pressure (hPa) and relative altitude. Disabled by default to avoid unsolicited prompts.",
                            lang: lang
                        )
                    )
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
                    .fixedSize(horizontal: false, vertical: true)

                    Button(action: onEnable) {
                        Label(MobileL10n.t("开启物理气压计", "Enable Barometer", lang: lang), systemImage: "waveform.path.ecg")
                            .font(.system(size: 12.5, weight: .semibold))
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(BaroMobilePalette.barometerSeaBlue)
                    .controlSize(.small)
                }
            } else {
                runningContent
            }
        }
        .mobileBentoCard()
    }

    private var runningContent: some View {
        VStack(alignment: .leading, spacing: 9) {
            HStack(alignment: .firstTextBaseline) {
                if let hpa = barometer.pressureHPa {
                    Text(String(format: "%.1f", hpa))
                        .font(.system(size: 26, weight: .bold, design: .rounded).monospacedDigit())
                    Text("hPa")
                        .font(.system(size: 12.5, weight: .semibold))
                        .foregroundStyle(.secondary)
                } else {
                    Text("--.- hPa")
                        .font(.system(size: 24, weight: .bold, design: .rounded).monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Button(action: onDisable) {
                    Image(systemName: "pause.circle")
                        .font(.system(size: 15))
                        .foregroundStyle(.secondary)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(MobileL10n.t("暂停气压计", "Pause Barometer", lang: lang))
            }

            TouchSparklineView(
                values: pressureHistory,
                lineColor: BaroMobilePalette.barometerSeaBlue,
                fixedMax: nil,
                autoScaleBaseline: true,
                valueFormatter: { String(format: "%.1f hPa", $0) }
            )
            .frame(height: 36)

            HStack {
                Text(
                    String(
                        format: MobileL10n.t("相对海拔: %+.1f m", "Rel. Altitude: %+.1f m", lang: lang),
                        barometer.relativeAltitudeMeters
                    )
                )
                .font(.system(size: 11.5, weight: .medium).monospacedDigit())
                .foregroundStyle(.secondary)

                Spacer()

                Button(MobileL10n.t("归零", "Zero", lang: lang), action: onResetAltitude)
                    .font(.system(size: 11, weight: .semibold))
                    .buttonStyle(.bordered)
                    .controlSize(.mini)
            }
        }
    }

    private func weatherStatusText(hPa: Double) -> String {
        if hPa >= 1020.0 {
            return MobileL10n.t("高气压 · 晴朗", "High · Fair", lang: lang)
        }
        if hPa <= 1005.0 {
            return MobileL10n.t("低气压 · 阴雨倾向", "Low · Unsettled", lang: lang)
        }
        return MobileL10n.t("气压平稳", "Steady", lang: lang)
    }

    private func weatherStatusColor(hPa: Double) -> Color {
        if hPa >= 1020.0 { return BaroMobilePalette.batteryHealthy }
        if hPa <= 1005.0 { return BaroMobilePalette.healthColor(for: .moderate) }
        return BaroMobilePalette.barometerSeaBlue
    }
}
