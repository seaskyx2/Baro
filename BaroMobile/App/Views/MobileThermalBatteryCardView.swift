import SwiftUI

public struct MobileThermalBatteryCardView: View {
    public let batteryThermal: MobileBatteryThermalSnapshot
    public let lang: MobileResolvedLanguage

    public var body: some View {
        let isSim = batteryThermal.batteryState == .simulator
        let ringTint: Color = {
            if batteryThermal.isLowPowerMode {
                return BaroMobilePalette.healthColor(for: .moderate)
            }
            if !isSim && batteryThermal.batteryPercent <= 15 && !batteryThermal.isPluggedIn {
                return BaroMobilePalette.healthColor(for: .elevated)
            }
            return BaroMobilePalette.batteryHealthy
        }()

        VStack(alignment: .leading, spacing: 11) {
            HStack(alignment: .firstTextBaseline) {
                Label(MobileL10n.t("电池与热态", "Battery & Thermal", lang: lang), systemImage: "thermometer.medium")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Text(MobileL10n.batteryStateTitle(batteryThermal.batteryState, lang: lang))
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(batteryThermal.batteryState == .charging ? BaroMobilePalette.batteryHealthy : .secondary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Color.primary.opacity(0.07), in: Capsule())
            }

            HStack(spacing: 14) {
                MobileCircularGaugeView(
                    progress: batteryThermal.batteryPercent / 100.0,
                    tint: ringTint,
                    lineWidth: 5.5,
                    centerLabel: isSim ? "SIM" : "\(Int(batteryThermal.batteryPercent.rounded()))%",
                    centerFontSize: 13
                )
                .frame(width: 54, height: 54)

                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 6) {
                        Circle()
                            .fill(BaroMobilePalette.thermalColor(for: batteryThermal.thermalLevel))
                            .frame(width: 8, height: 8)
                        Text(MobileL10n.thermalDisplayName(batteryThermal.thermalLevel, lang: lang))
                            .font(.system(size: 15, weight: .semibold))
                            .foregroundStyle(.primary)
                    }

                    thermalScaleMeter(level: batteryThermal.thermalLevel)

                    HStack(spacing: 6) {
                        Text(MobileL10n.t("iOS 4 级热状态信号", "iOS 4-Tier Thermal Signal", lang: lang))
                            .font(.system(size: 10.5))
                            .foregroundStyle(.secondary)
                        if batteryThermal.isLowPowerMode {
                            Text(MobileL10n.t("低电量模式", "Low Power", lang: lang))
                                .font(.system(size: 10, weight: .semibold))
                                .foregroundStyle(BaroMobilePalette.healthColor(for: .moderate))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 1.5)
                                .background(BaroMobilePalette.healthColor(for: .moderate).opacity(0.14), in: Capsule())
                        }
                    }
                }
            }
        }
        .mobileBentoCard()
    }

    private func thermalScaleMeter(level: MobileThermalLevel) -> some View {
        let tiers: [(MobileThermalLevel, Color)] = [
            (.nominal, BaroMobilePalette.thermalColor(for: .nominal)),
            (.fair, BaroMobilePalette.thermalColor(for: .fair)),
            (.serious, BaroMobilePalette.thermalColor(for: .serious)),
            (.critical, BaroMobilePalette.thermalColor(for: .critical))
        ]
        return HStack(spacing: 4) {
            ForEach(tiers, id: \.0.rawValue) { tier, color in
                RoundedRectangle(cornerRadius: 2.5, style: .continuous)
                    .fill(tier <= level ? color : Color.primary.opacity(0.10))
                    .frame(height: 6)
            }
        }
    }
}
