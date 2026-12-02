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

    public init(
        barometer: MobileBarometerSnapshot,
        pressureHistory: [Double],
        isEnabledInSettings: Bool,
        lang: MobileResolvedLanguage,
        onEnable: @escaping () -> Void,
        onDisable: @escaping () -> Void,
        onResetAltitude: @escaping () -> Void
    ) {
        self.barometer = barometer
        self.pressureHistory = pressureHistory
        self.isEnabledInSettings = isEnabledInSettings
        self.lang = lang
        self.onEnable = onEnable
        self.onDisable = onDisable
        self.onResetAltitude = onResetAltitude
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 11) {
            BaroMobileCardHeader(icon: "barometer", title: MobileL10n.t("气压晴雨表", "Barometer", lang: lang)) {
                if let hpa = barometer.pressureHPa, barometer.isRunning {
                    BaroMobilePill(
                        weatherStatusText(hPa: hpa),
                        foreground: weatherStatusColor(hPa: hpa),
                        backgroundOpacity: 0.13
                    )
                } else {
                    BaroMobilePill(MobileL10n.t("可选传感", "Optional", lang: lang))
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
                VStack(alignment: .leading, spacing: 10) {
                    Text(
                        MobileL10n.t(
                            "调用内置物理气压计并联动运动协处理器，本机只读监测大气压 (hPa)、相对海拔与今日步数/爬升楼层。默认零弹窗，需手动点击启用。",
                            "Reads the built-in barometer & motion coprocessor locally for atmospheric pressure (hPa), relative altitude, today's steps and floors. Disabled by default.",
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
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .center) {
                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    if let hpa = barometer.pressureHPa {
                        Text(String(format: "%.1f", hpa))
                            .font(.system(size: 24, weight: .bold, design: .rounded).monospacedDigit())
                        Text("hPa")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(.secondary)
                    } else {
                        Text("--.- hPa")
                            .font(.system(size: 24, weight: .bold, design: .rounded).monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                }
                Spacer()
                Button(action: onDisable) {
                    Image(systemName: "pause.fill")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(.secondary)
                        .frame(width: 28, height: 28)
                        .background(Color.primary.opacity(0.07), in: Circle())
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

            HStack(alignment: .center) {
                Text(
                    String(
                        format: MobileL10n.t("相对海拔: %+.1f m", "Rel. Altitude: %+.1f m", lang: lang),
                        barometer.relativeAltitudeMeters
                    )
                )
                .font(.system(size: 11.5, weight: .medium).monospacedDigit())
                .foregroundStyle(.secondary)

                Spacer()

                Button(action: onResetAltitude) {
                    BaroMobilePill(MobileL10n.t("归零", "Zero", lang: lang), foreground: .primary, backgroundOpacity: 0.08)
                }
                .buttonStyle(.plain)
            }

            if barometer.todaySteps != nil || barometer.todayFloorsAscended != nil {
                Divider().opacity(0.25)
                HStack(spacing: 10) {
                    HStack(spacing: 5) {
                        Image(systemName: "figure.walk")
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(.secondary)
                            .frame(width: BaroMobileLayout.iconSlotWidth, alignment: .center)
                        Text(barometer.todaySteps.map { MobileL10n.t("今日 \($0) 步", "\($0) Steps", lang: lang) } ?? "--")
                            .font(.system(size: 11, weight: .semibold).monospacedDigit())
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)

                    Rectangle()
                        .fill(Color.primary.opacity(0.10))
                        .frame(width: 0.6, height: 14)

                    HStack(spacing: 5) {
                        Image(systemName: "stairs")
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(BaroMobilePalette.barometerSeaBlue)
                            .frame(width: BaroMobileLayout.iconSlotWidth, alignment: .center)
                        Text(barometer.todayFloorsAscended.map { MobileL10n.t("爬升 \($0) 层", "\($0) Floors", lang: lang) } ?? "--")
                            .font(.system(size: 11, weight: .semibold).monospacedDigit())
                            .foregroundStyle(BaroMobilePalette.barometerSeaBlue)
                            .lineLimit(1)
                    }
                    .frame(maxWidth: .infinity, alignment: .trailing)
                }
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
