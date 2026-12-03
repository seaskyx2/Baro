import BaroCore
import SwiftUI

public struct BatteryPowerCardView: View {
    public let batteryPower: BatteryPowerSnapshot
    public let sleepBlockers: [SleepBlocker]
    public let usbDevices: [USBDeviceSpeedInfo]
    public let previewLaptopMode: Bool
    public let isWideLayout: Bool
    public let lang: ResolvedLanguage
    public let isExpanded: Bool
    public let onToggleExpand: () -> Void

    public init(
        batteryPower: BatteryPowerSnapshot,
        sleepBlockers: [SleepBlocker] = [],
        usbDevices: [USBDeviceSpeedInfo] = [],
        previewLaptopMode: Bool,
        isWideLayout: Bool = false,
        lang: ResolvedLanguage,
        isExpanded: Bool = false,
        onToggleExpand: @escaping () -> Void = {}
    ) {
        self.batteryPower = batteryPower
        self.sleepBlockers = sleepBlockers
        self.usbDevices = usbDevices
        self.previewLaptopMode = previewLaptopMode
        self.isWideLayout = isWideLayout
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

        let flowMode = displaySnapshot.powerFlowMode
        let canExpand = displaySnapshot.hasInternalBattery || !usbDevices.isEmpty

        VStack(alignment: .leading, spacing: 7) {
            BaroCardHeader(
                icon: displaySnapshot.hasInternalBattery ? headerBatteryIcon(for: displaySnapshot) : "powerplug.fill",
                title: BaroL10n.t("电源与电池", "Power & Battery", lang: lang)
            ) {
                if !displaySnapshot.hasInternalBattery && displaySnapshot.powerWatts > 0 {
                    Text(String(format: "%.1f W", displaySnapshot.powerWatts))
                        .font(.system(size: 13, weight: .semibold, design: .rounded).monospacedDigit())
                        .foregroundStyle(.primary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.8)
                } else {
                    Text(statusBadgeTitle(for: flowMode, lang: lang))
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(statusBadgeColor(for: flowMode))
                        .lineLimit(1)
                }
            }

            if displaySnapshot.hasInternalBattery {
                if isWideLayout {
                    wideLaptopBatteryView(displaySnapshot, mode: flowMode)
                } else {
                    laptopBatteryView(displaySnapshot, mode: flowMode)
                }
            } else {
                desktopPowerView(displaySnapshot)
            }

            Spacer(minLength: 0)

            bottomMetaRow(displaySnapshot, canExpand: canExpand)

            if isExpanded && canExpand {
                Divider().opacity(0.3)
                expandedDrawer(displaySnapshot, mode: flowMode)
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .bentoCard(isExpanded: isExpanded)
        .contentShape(Rectangle())
        .onTapGesture {
            if canExpand || isExpanded {
                onToggleExpand()
            }
        }
    }

    private func wideLaptopBatteryView(_ snap: BatteryPowerSnapshot, mode: PowerFlowMode) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(alignment: .center, spacing: 10) {
                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 8) {
                        CircularGaugeView(
                            progress: snap.chargePercent / 100.0,
                            tint: snap.chargePercent <= 15 && !snap.isPluggedIn
                                ? BaroPalette.healthColor(for: .elevated)
                                : BaroPalette.batteryHealthy,
                            lineWidth: 4,
                            centerLabel: "\(Int(snap.chargePercent.rounded()))%"
                        )
                        .frame(width: 40, height: 40)

                        VStack(alignment: .leading, spacing: 2) {
                            Text(formattedSignedWatts(snap.powerWatts))
                                .font(.system(size: 14.5, weight: .semibold, design: .rounded).monospacedDigit())
                                .foregroundStyle(batteryHeadlineColor(for: mode))
                                .lineLimit(1)

                            if let mins = snap.timeRemainingMinutes {
                                let rem = ByteFormatter.remainingTime(minutes: mins)
                                Text(snap.isCharging
                                     ? BaroL10n.t("充满约 \(rem)", "Full in \(rem)", lang: lang)
                                     : BaroL10n.t("续航约 \(rem)", "\(rem) left", lang: lang))
                                    .font(.system(size: 9.5, weight: .medium).monospacedDigit())
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            } else if let watts = snap.adapterWatts {
                                let pdDetail: String = {
                                    if let v = snap.adapterVoltageVolts, let a = snap.adapterCurrentAmps {
                                        return String(format: "·%.0fV·%.1fA", v, a)
                                    }
                                    return ""
                                }()
                                Text(BaroL10n.t("\(watts)W PD\(pdDetail)", "\(watts)W PD\(pdDetail)", lang: lang))
                                    .font(.system(size: 9.5, weight: .medium).monospacedDigit())
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                                    .minimumScaleFactor(0.8)
                            } else {
                                Text(modeShortSubtitle(for: mode, lang: lang))
                                    .font(.system(size: 9.5, weight: .medium))
                                    .foregroundStyle(.secondary)
                                    .lineLimit(1)
                            }
                        }
                    }

                    HStack(spacing: 4) {
                        Text(BaroL10n.t(
                            "健康 \(Int(snap.healthPercent.rounded()))% · \(snap.cycleCount)次",
                            "Health \(Int(snap.healthPercent.rounded()))% · \(snap.cycleCount)c",
                            lang: lang
                        ))
                        if let temp = snap.temperatureCelsius {
                            Text(String(format: "· %.0f°C", temp))
                        }
                    }
                    .font(.system(size: 9.0, weight: .medium).monospacedDigit())
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.82)
                }
                .frame(width: 132, alignment: .leading)

                Rectangle()
                    .fill(Color.primary.opacity(0.10))
                    .frame(width: 0.6, height: 54)

                powerFlowSchematic(snap, mode: mode)
                    .frame(maxWidth: .infinity)
            }

            if !snap.peripherals.isEmpty {
                peripheralsInlineRow(snap.peripherals)
            }
        }
    }

    private func laptopBatteryView(_ snap: BatteryPowerSnapshot, mode: PowerFlowMode) -> some View {
        VStack(alignment: .leading, spacing: 5.5) {
            HStack(spacing: 9) {
                CircularGaugeView(
                    progress: snap.chargePercent / 100.0,
                    tint: snap.chargePercent <= 15 && !snap.isPluggedIn
                        ? BaroPalette.healthColor(for: .elevated)
                        : BaroPalette.batteryHealthy,
                    lineWidth: 4,
                    centerLabel: "\(Int(snap.chargePercent.rounded()))%"
                )
                .frame(width: 38, height: 38)

                VStack(alignment: .leading, spacing: 2) {
                    Text(formattedSignedWatts(snap.powerWatts))
                        .font(.system(size: 13.5, weight: .semibold, design: .rounded).monospacedDigit())
                        .foregroundStyle(batteryHeadlineColor(for: mode))
                        .lineLimit(1)

                    if let mins = snap.timeRemainingMinutes {
                        let rem = ByteFormatter.remainingTime(minutes: mins)
                        Text(snap.isCharging
                             ? BaroL10n.t("充满约 \(rem)", "Full in \(rem)", lang: lang)
                             : BaroL10n.t("续航约 \(rem)", "\(rem) left", lang: lang))
                            .font(.system(size: 9.5, weight: .medium).monospacedDigit())
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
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
                            .minimumScaleFactor(0.8)
                    } else {
                        Text(modeShortSubtitle(for: mode, lang: lang))
                            .font(.system(size: 9.5, weight: .medium))
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                }
            }

            if hasAnyFlowMetric(snap) {
                compactPowerFlowPill(snap, mode: mode)
            }

            HStack {
                Text(BaroL10n.t(
                    "健康 \(Int(snap.healthPercent.rounded()))% · 循环 \(snap.cycleCount)",
                    "Health \(Int(snap.healthPercent.rounded()))% · \(snap.cycleCount) cycles",
                    lang: lang
                ))
                    .font(.system(size: 9.5, weight: .medium).monospacedDigit())
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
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

    @ViewBuilder
    private func compactPowerFlowPill(_ snap: BatteryPowerSnapshot, mode: PowerFlowMode) -> some View {
        HStack(spacing: 4) {
            if snap.isPluggedIn {
                Image(systemName: "powerplug.fill")
                    .font(.system(size: 8.5, weight: .semibold))
                    .foregroundStyle(BaroPalette.batteryHealthy)
                Text(snap.adapterInputWatts.map { String(format: "%.1fW", $0) } ?? "--")
                    .font(.system(size: 9, weight: .semibold).monospacedDigit())
                    .foregroundStyle(.primary)

                Image(systemName: "arrow.right")
                    .font(.system(size: 7.5, weight: .bold))
                    .foregroundStyle(.secondary)

                Image(systemName: "laptopcomputer")
                    .font(.system(size: 8.5, weight: .semibold))
                    .foregroundStyle(BaroPalette.power)
                Text(snap.systemLoadWatts.map { String(format: "%.1fW", $0) } ?? "--")
                    .font(.system(size: 9, weight: .semibold).monospacedDigit())
                    .foregroundStyle(.primary)

                Spacer(minLength: 2)

                Text(formattedCompactBatteryFlow(snap.powerWatts, mode: mode))
                    .font(.system(size: 8.5, weight: .semibold).monospacedDigit())
                    .foregroundStyle(batteryHeadlineColor(for: mode))
            } else {
                Image(systemName: "battery.75percent")
                    .font(.system(size: 8.5, weight: .semibold))
                    .foregroundStyle(.secondary)
                Text(BaroL10n.t("电池供电", "On Battery", lang: lang))
                    .font(.system(size: 9, weight: .medium))
                    .foregroundStyle(.secondary)

                Image(systemName: "arrow.right")
                    .font(.system(size: 7.5, weight: .bold))
                    .foregroundStyle(.secondary)

                Spacer(minLength: 2)

                let loadWatts = snap.systemLoadWatts ?? abs(snap.powerWatts)
                Image(systemName: "laptopcomputer")
                    .font(.system(size: 8.5, weight: .semibold))
                    .foregroundStyle(BaroPalette.power)
                Text(String(format: "%.1fW", loadWatts))
                    .font(.system(size: 9, weight: .semibold).monospacedDigit())
                    .foregroundStyle(.primary)
            }
        }
        .lineLimit(1)
        .minimumScaleFactor(0.75)
        .padding(.horizontal, 7)
        .padding(.vertical, 3.5)
        .background(Color.primary.opacity(0.055), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
    }

    @ViewBuilder
    private func bottomMetaRow(_ snap: BatteryPowerSnapshot, canExpand: Bool) -> some View {
        if sleepBlockers.first != nil || !usbDevices.isEmpty || canExpand {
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
                } else if snap.hasInternalBattery {
                    Text(BaroL10n.t("Power Flow 能量流", "Power Flow", lang: lang))
                        .font(.system(size: 9, weight: .medium))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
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
                } else if canExpand {
                    HStack(spacing: 3) {
                        Text(BaroL10n.t(isExpanded ? "收起" : "详情", isExpanded ? "Less" : "Flow", lang: lang))
                            .font(.system(size: 9, weight: .medium))
                            .foregroundStyle(.secondary)
                        Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                            .font(.system(size: 8.5, weight: .semibold))
                            .foregroundStyle(.secondary)
                    }
                }
            }
        }
    }

    private func expandedDrawer(_ snap: BatteryPowerSnapshot, mode: PowerFlowMode) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            if snap.hasInternalBattery {
                if !isWideLayout {
                    powerFlowSchematic(snap, mode: mode)
                }

                VStack(alignment: .leading, spacing: 3.5) {
                    if snap.isPluggedIn {
                        let adapterText: String = {
                            let inputText = snap.adapterInputWatts.map { String(format: "%.1f W", $0) } ?? "--"
                            if let watts = snap.adapterWatts {
                                return "\(inputText) (\(watts)W PD)"
                            }
                            return inputText
                        }()
                        drawerRow(
                            title: BaroL10n.t("充电器输入", "Adapter Input", lang: lang),
                            value: adapterText,
                            valueColor: BaroPalette.batteryHealthy
                        )
                    } else {
                        drawerRow(
                            title: BaroL10n.t("充电器输入", "Adapter Input", lang: lang),
                            value: BaroL10n.t("未连接", "Unplugged", lang: lang),
                            valueColor: .secondary
                        )
                    }

                    drawerRow(
                        title: BaroL10n.t("整机实时功耗", "System Load", lang: lang),
                        value: (snap.systemLoadWatts ?? (!snap.isPluggedIn ? abs(snap.powerWatts) : nil))
                            .map { String(format: "%.1f W", $0) } ?? "--",
                        valueColor: BaroPalette.power
                    )

                    drawerRow(
                        title: batteryNetRowLabel(for: mode, lang: lang),
                        value: formattedSignedWatts(snap.powerWatts),
                        valueColor: batteryHeadlineColor(for: mode)
                    )

                    if snap.isPluggedIn,
                       let inputW = snap.adapterInputWatts,
                       let sysW = snap.systemLoadWatts {
                        let loss = inputW - sysW - snap.powerWatts
                        if loss >= 0.4 && loss <= 25.0 {
                            drawerRow(
                                title: BaroL10n.t("充电转换损耗估算", "Est. Conversion Loss", lang: lang),
                                value: String(format: "~%.1f W", loss),
                                valueColor: .secondary
                            )
                        }
                    }

                    drawerRow(
                        title: BaroL10n.t("采集通道", "Telemetry Source", lang: lang),
                        value: snap.isRealTimePowerFlow
                            ? BaroL10n.t("AppleSMC 秒级直读", "AppleSMC Live", lang: lang)
                            : BaroL10n.t("电量计基准", "Fuel Gauge", lang: lang),
                        valueColor: .secondary
                    )
                }
            }

            if !usbDevices.isEmpty {
                if snap.hasInternalBattery {
                    Divider().opacity(0.25)
                }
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
            }
        }
        .padding(.top, 2)
    }

    private func powerFlowSchematic(_ snap: BatteryPowerSnapshot, mode: PowerFlowMode) -> some View {
        let adapterLabel = snap.isPluggedIn
            ? (snap.adapterInputWatts.map { String(format: "%.1fW", $0) } ?? (snap.adapterWatts.map { "\($0)W" } ?? "AC"))
            : BaroL10n.t("未接", "Off", lang: lang)
        let systemValue = snap.systemLoadWatts ?? (!snap.isPluggedIn ? abs(snap.powerWatts) : nil)
        let systemLabel = systemValue.map { String(format: "%.1fW", $0) } ?? "--"
        let batteryLabel = formattedSignedWatts(snap.powerWatts).replacingOccurrences(of: " W", with: "W")

        return VStack(alignment: .leading, spacing: 5) {
            HStack(spacing: 4) {
                flowNode(
                    icon: "powerplug.fill",
                    title: BaroL10n.t("充电器", "Adapter", lang: lang),
                    value: adapterLabel,
                    tint: snap.isPluggedIn ? BaroPalette.batteryHealthy : .secondary,
                    active: snap.isPluggedIn
                )

                Image(systemName: snap.isPluggedIn ? "chevron.right.2" : "xmark")
                    .font(.system(size: 8.5, weight: .bold))
                    .foregroundStyle(snap.isPluggedIn ? BaroPalette.batteryHealthy : .secondary.opacity(0.55))

                flowNode(
                    icon: "laptopcomputer",
                    title: BaroL10n.t("整机消耗", "System", lang: lang),
                    value: systemLabel,
                    tint: BaroPalette.power,
                    active: true
                )

                batteryFlowArrow(mode: mode)

                flowNode(
                    icon: headerBatteryIcon(for: snap),
                    title: BaroL10n.t("电池", "Battery", lang: lang),
                    value: batteryLabel,
                    tint: batteryHeadlineColor(for: mode),
                    active: true
                )
            }

            Text(flowExplanation(snap, mode: mode, lang: lang))
                .font(.system(size: 8.5, weight: .medium))
                .foregroundStyle(.secondary)
                .lineLimit(2)
        }
        .padding(7)
        .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 9, style: .continuous))
    }

    private func flowNode(icon: String, title: String, value: String, tint: Color, active: Bool) -> some View {
        VStack(spacing: 2) {
            Image(systemName: icon)
                .font(.system(size: 10, weight: .semibold))
                .foregroundStyle(active ? tint : .secondary.opacity(0.6))
            Text(value)
                .font(.system(size: 9.5, weight: .bold, design: .rounded).monospacedDigit())
                .foregroundStyle(active ? .primary : .secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
            Text(title)
                .font(.system(size: 8, weight: .medium))
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 4)
        .padding(.horizontal, 3)
        .background(Color.primary.opacity(active ? 0.045 : 0.02), in: RoundedRectangle(cornerRadius: 7, style: .continuous))
    }

    private func batteryFlowArrow(mode: PowerFlowMode) -> some View {
        let (symbol, color): (String, Color) = switch mode {
        case .charging: ("arrow.right", BaroPalette.batteryHealthy)
        case .bypass, .desktopAC: ("pause.fill", BaroPalette.disk)
        case .assisting: ("arrow.left", BaroPalette.healthColor(for: .moderate))
        case .discharging: ("arrow.left", .secondary)
        }
        return Image(systemName: symbol)
            .font(.system(size: (mode == .bypass || mode == .desktopAC) ? 8 : 9, weight: .bold))
            .foregroundStyle(color)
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

    private func drawerRow(title: String, value: String, valueColor: Color = .primary) -> some View {
        HStack {
            Text(title)
                .font(.system(size: 9.5))
                .foregroundStyle(.secondary)
                .lineLimit(1)
            Spacer()
            Text(value)
                .font(.system(size: 9.5, weight: .semibold).monospacedDigit())
                .foregroundStyle(valueColor)
                .lineLimit(1)
        }
    }

    private func shortPeripheralName(_ name: String) -> String {
        name.replacingOccurrences(of: "Magic ", with: "")
    }

    private func hasAnyFlowMetric(_ snap: BatteryPowerSnapshot) -> Bool {
        snap.adapterInputWatts != nil || snap.systemLoadWatts != nil || snap.isPluggedIn
    }

    private func headerBatteryIcon(for snap: BatteryPowerSnapshot) -> String {
        switch snap.powerFlowMode {
        case .charging: return "battery.100percent.bolt"
        case .bypass: return "powerplug.fill"
        case .assisting, .discharging: return "battery.75percent"
        case .desktopAC: return "powerplug.fill"
        }
    }

    private func statusBadgeTitle(for mode: PowerFlowMode, lang: ResolvedLanguage) -> String {
        switch mode {
        case .charging: return BaroL10n.t("充电中", "Charging", lang: lang)
        case .bypass: return BaroL10n.t("电源直供", "AC Bypass", lang: lang)
        case .assisting: return BaroL10n.t("联合供电", "Assisting", lang: lang)
        case .discharging: return BaroL10n.t("内置电池", "Battery", lang: lang)
        case .desktopAC: return BaroL10n.t("交流供电", "AC Power", lang: lang)
        }
    }

    private func statusBadgeColor(for mode: PowerFlowMode) -> Color {
        switch mode {
        case .charging: return BaroPalette.batteryHealthy
        case .bypass: return BaroPalette.disk
        case .assisting: return BaroPalette.healthColor(for: .moderate)
        case .discharging: return .secondary
        case .desktopAC: return .secondary
        }
    }

    private func batteryHeadlineColor(for mode: PowerFlowMode) -> Color {
        switch mode {
        case .charging: return BaroPalette.batteryHealthy
        case .bypass: return BaroPalette.disk
        case .assisting: return BaroPalette.healthColor(for: .moderate)
        case .discharging, .desktopAC: return .primary
        }
    }

    private func modeShortSubtitle(for mode: PowerFlowMode, lang: ResolvedLanguage) -> String {
        switch mode {
        case .charging: return BaroL10n.t("适配器供电并充电", "Charging from adapter", lang: lang)
        case .bypass: return BaroL10n.t("适配器直供 · 电池旁路", "Direct AC · Battery idle", lang: lang)
        case .assisting: return BaroL10n.t("高负载 · 电池补充供电", "Heavy load · Battery assist", lang: lang)
        case .discharging: return BaroL10n.t("正在使用电池供电", "Discharging on battery", lang: lang)
        case .desktopAC: return BaroL10n.t("交流电源供电", "AC power", lang: lang)
        }
    }

    private func batteryNetRowLabel(for mode: PowerFlowMode, lang: ResolvedLanguage) -> String {
        switch mode {
        case .charging: return BaroL10n.t("充入电芯净功率", "Battery Charge In", lang: lang)
        case .bypass: return BaroL10n.t("电池净流向", "Battery Net Flow", lang: lang)
        case .assisting, .discharging: return BaroL10n.t("电池放电功率", "Battery Draw", lang: lang)
        case .desktopAC: return BaroL10n.t("电池净流向", "Battery Net Flow", lang: lang)
        }
    }

    private func formattedSignedWatts(_ watts: Double) -> String {
        let normalized = abs(watts) < 0.05 ? 0.0 : watts
        if normalized > 0 {
            return String(format: "+%.1f W", normalized)
        }
        return String(format: "%.1f W", normalized)
    }

    private func formattedCompactBatteryFlow(_ watts: Double, mode: PowerFlowMode) -> String {
        switch mode {
        case .bypass:
            return BaroL10n.t("直供", "Bypass", lang: lang)
        case .charging:
            return String(format: "⚡+%.1fW", max(0, watts))
        case .assisting:
            return String(format: "🔋%.1fW", watts)
        case .discharging, .desktopAC:
            return String(format: "%.1fW", watts)
        }
    }

    private func flowExplanation(_ snap: BatteryPowerSnapshot, mode: PowerFlowMode, lang: ResolvedLanguage) -> String {
        switch mode {
        case .charging:
            if let input = snap.adapterInputWatts, let sys = snap.systemLoadWatts {
                return BaroL10n.t(
                    String(format: "适配器提供 %.1fW，整机消耗 %.1fW，剩余 %.1fW 充入电池", input, sys, max(0, snap.powerWatts)),
                    String(format: "Adapter supplies %.1fW: %.1fW to system, %.1fW into battery", input, sys, max(0, snap.powerWatts)),
                    lang: lang
                )
            }
            return BaroL10n.t("适配器正为整机供电并同步向电池充电", "Powering system and charging battery", lang: lang)
        case .bypass:
            return BaroL10n.t("已触发电源直供，适配器仅维持整机运行，电池零充放循环", "Adapter powers system directly with minimal battery cycling", lang: lang)
        case .assisting:
            return BaroL10n.t("瞬时功耗超出适配器余量，电池正在同步协同补电", "System demand exceeds adapter headroom; battery assisting", lang: lang)
        case .discharging:
            let load = snap.systemLoadWatts ?? abs(snap.powerWatts)
            return BaroL10n.t(
                String(format: "已断开外接电源，当前由电池以 %.1fW 独立支撑整机", load),
                String(format: "Running on battery at %.1fW total system draw", load),
                lang: lang
            )
        case .desktopAC:
            return BaroL10n.t("交流电源直供整机", "Powered directly by AC", lang: lang)
        }
    }
}
