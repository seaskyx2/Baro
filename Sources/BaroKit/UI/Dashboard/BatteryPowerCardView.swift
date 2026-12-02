import BaroCore
import SwiftUI

public struct BatteryPowerCardView: View {
    public let batteryPower: BatteryPowerSnapshot
    public let sleepBlockers: [SleepBlocker]
    public let usbDevices: [USBDeviceSpeedInfo]
    public let previewLaptopMode: Bool
    public let lang: ResolvedLanguage
    public let isExpanded: Bool
    public let onToggleExpand: () -> Void

    public init(
        batteryPower: BatteryPowerSnapshot,
        sleepBlockers: [SleepBlocker] = [],
        usbDevices: [USBDeviceSpeedInfo] = [],
        previewLaptopMode: Bool,
        lang: ResolvedLanguage,
        isExpanded: Bool = false,
        onToggleExpand: @escaping () -> Void = {}
    ) {
        self.batteryPower = batteryPower
        self.sleepBlockers = sleepBlockers
        self.usbDevices = usbDevices
        self.previewLaptopMode = previewLaptopMode
        self.lang = lang
        self.isExpanded = isExpanded
        self.onToggleExpand = onToggleExpand
    }

    public var body: some View {
        let displaySnapshot: BatteryPowerSnapshot = {
            if !batteryPower.hasInternalBattery && previewLaptopMode {
                return BatteryPowerSnapshot.previewLaptopSample(peripherals: batteryPower.peripherals)
            }
            return batteryPower
        }()

        let statusBadge: String = {
            if displaySnapshot.hasInternalBattery {
                if displaySnapshot.isCharging {
                    return BaroL10n.t("充电中", "Charging", lang: lang)
                }
                return displaySnapshot.isPluggedIn
                    ? BaroL10n.t("电源适配器", "Adapter", lang: lang)
                    : BaroL10n.t("内置电池", "Battery", lang: lang)
            }
            return BaroL10n.t("交流供电", "AC Power", lang: lang)
        }()

        VStack(alignment: .leading, spacing: 7) {
            BaroCardHeader(
                icon: displaySnapshot.hasInternalBattery ? "battery.75percent" : "powerplug.fill",
                title: BaroL10n.t("电源与电池", "Power & Battery", lang: lang)
            ) {
                if !displaySnapshot.hasInternalBattery && displaySnapshot.powerWatts > 0 {
                    Text(String(format: "%.1f W", displaySnapshot.powerWatts))
                        .font(.system(size: 13, weight: .semibold, design: .rounded).monospacedDigit())
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                } else {
                    Text(statusBadge)
                        .font(.system(size: 9.5, weight: .medium))
                        .foregroundStyle(displaySnapshot.isCharging ? BaroPalette.batteryHealthy : .secondary)
                        .lineLimit(1)
                }
            }

            if displaySnapshot.hasInternalBattery {
                laptopBatteryView(displaySnapshot)
            } else {
                desktopPowerView(displaySnapshot)
            }

            Spacer(minLength: 0)

            if sleepBlockers.first != nil || !usbDevices.isEmpty {
                HStack(spacing: 6) {
                    if let firstBlocker = sleepBlockers.first {
                        HStack(spacing: 3) {
                            Image(systemName: "moon.zzz")
                                .font(.system(size: 8.5, weight: .semibold))
                                .foregroundStyle(BaroPalette.healthColor(for: .moderate))
                            Text(firstBlocker.processName)
                                .font(.system(size: 9, weight: .medium))
                                .foregroundStyle(.secondary)
                                .lineLimit(1)
                        }
                    }

                    Spacer(minLength: 4)

                    if !usbDevices.isEmpty {
                        HStack(spacing: 3) {
                            Image(systemName: "cable.connector")
                                .font(.system(size: 8.5, weight: .semibold))
                                .foregroundStyle(usbDevices.contains(where: \.isSlowUSB2) ? BaroPalette.healthColor(for: .moderate) : .secondary)
                            Text("USB/TB ×\(usbDevices.count)")
                                .font(.system(size: 9, weight: .medium).monospacedDigit())
                                .foregroundStyle(.secondary)
                            Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                                .font(.system(size: 8.5, weight: .semibold))
                                .foregroundStyle(.secondary)
                        }
                    }
                }
            }

            if isExpanded && !usbDevices.isEmpty {
                Divider().opacity(0.3)
                VStack(alignment: .leading, spacing: 3.5) {
                    ForEach(usbDevices.prefix(4)) { dev in
                        HStack(spacing: 6) {
                            Text(dev.name)
                                .font(.system(size: 9.5, weight: .medium))
                                .lineLimit(1)
                            Spacer()
                            Text(dev.speedLabel)
                                .font(.system(size: 9, weight: .semibold).monospacedDigit())
                                .foregroundStyle(dev.isSlowUSB2 ? BaroPalette.healthColor(for: .moderate) : BaroPalette.batteryHealthy)
                                .lineLimit(1)
                        }
                    }
                }
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .bentoCard(isExpanded: isExpanded)
        .contentShape(Rectangle())
        .onTapGesture {
            if !usbDevices.isEmpty || isExpanded {
                onToggleExpand()
            }
        }
    }

    private func laptopBatteryView(_ snap: BatteryPowerSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 9) {
                CircularGaugeView(
                    progress: snap.chargePercent / 100.0,
                    tint: snap.chargePercent <= 15 && !snap.isPluggedIn ? BaroPalette.healthColor(for: .elevated) : BaroPalette.batteryHealthy,
                    lineWidth: 4,
                    centerLabel: "\(Int(snap.chargePercent.rounded()))%"
                )
                .frame(width: 38, height: 38)

                VStack(alignment: .leading, spacing: 2) {
                    let sign = snap.powerWatts >= 0 ? "+" : ""
                    Text(String(format: "%@%.1f W", sign, snap.powerWatts))
                        .font(.system(size: 13.5, weight: .semibold, design: .rounded).monospacedDigit())

                    if let mins = snap.timeRemainingMinutes {
                        let rem = ByteFormatter.remainingTime(minutes: mins)
                        Text(snap.isCharging
                             ? BaroL10n.t("充满约 \(rem)", "Full in \(rem)", lang: lang)
                             : BaroL10n.t("续航约 \(rem)", "\(rem) left", lang: lang))
                            .font(.system(size: 9.5, weight: .medium).monospacedDigit())
                            .foregroundStyle(.secondary)
                    } else if let watts = snap.adapterWatts {
                        let pdDetail: String = {
                            if let v = snap.adapterVoltageVolts, let a = snap.adapterCurrentAmps {
                                return String(format: " (%.0fV·%.1fA)", v, a)
                            }
                            return ""
                        }()
                        Text(BaroL10n.t("适配器 \(watts)W\(pdDetail)", "\(watts)W\(pdDetail)", lang: lang))
                            .font(.system(size: 9.5, weight: .medium).monospacedDigit())
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
            }

            HStack {
                Text(BaroL10n.t(
                    "健康 \(Int(snap.healthPercent.rounded()))% · 循环 \(snap.cycleCount)",
                    "Health \(Int(snap.healthPercent.rounded()))% · \(snap.cycleCount) cycles",
                    lang: lang
                ))
                    .font(.system(size: 9.5, weight: .medium).monospacedDigit())
                    .foregroundStyle(.secondary)
                Spacer()
                if let temp = snap.temperatureCelsius {
                    Text(String(format: "%.0f°C", temp))
                        .font(.system(size: 9.5, weight: .medium).monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }

            if !snap.peripherals.isEmpty {
                peripheralsInlineRow(snap.peripherals)
            }
        }
    }

    private func desktopPowerView(_ snap: BatteryPowerSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 5) {
                Circle()
                    .fill(BaroPalette.batteryHealthy)
                    .frame(width: 5.5, height: 5.5)
                Text(BaroL10n.t("交流电源稳定供电", "Stable AC Power", lang: lang))
                    .font(.system(size: 10.5, weight: .semibold))
                    .lineLimit(1)
                Spacer()
            }

            if snap.peripherals.isEmpty {
                Text(BaroL10n.t("未连接无线外设", "No HID Peripherals", lang: lang))
                    .font(.system(size: 9.5))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            } else {
                ForEach(snap.peripherals.prefix(2)) { item in
                    HStack(spacing: 5) {
                        Text(item.name)
                            .font(.system(size: 9.5, weight: .medium))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                        Spacer()
                        ThinProgressBar(
                            ratio: Double(item.percent) / 100.0,
                            tint: item.percent <= 15 ? BaroPalette.healthColor(for: .elevated) : BaroPalette.batteryHealthy,
                            height: 4
                        )
                        .frame(width: 36)
                        Text("\(item.percent)%")
                            .font(.system(size: 9.5, weight: .semibold).monospacedDigit())
                            .frame(width: 30, alignment: .trailing)
                    }
                }
            }
        }
    }

    private func peripheralsInlineRow(_ items: [HIDPeripheralBattery]) -> some View {
        HStack(spacing: 6) {
            ForEach(items.prefix(2)) { item in
                Text("\(shortPeripheralName(item.name)) \(item.percent)%")
                    .font(.system(size: 8.5, weight: .medium).monospacedDigit())
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
    }

    private func shortPeripheralName(_ name: String) -> String {
        name.replacingOccurrences(of: "Magic ", with: "")
    }
}
