import SwiftUI

// MARK: - Compact 2x2 Bento Tiles + Full-Width Network Banner

public struct CompactCPUTile: View {
    public let cpu: MobileCPUSnapshot
    public let history: [Double]
    public let lang: MobileResolvedLanguage
    public let onTap: () -> Void

    public var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .firstTextBaseline) {
                Label("CPU", systemImage: "cpu")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.tertiary)
            }

            Text(String(format: "%.1f%%", cpu.totalUsagePercent))
                .font(.system(size: 24, weight: .bold, design: .rounded).monospacedDigit())
                .foregroundStyle(BaroMobilePalette.usageColor(percent: cpu.totalUsagePercent))

            TouchSparklineView(
                values: history,
                lineColor: BaroMobilePalette.pCore,
                fixedMax: 100,
                valueFormatter: { String(format: "%.0f%%", $0) }
            )
            .frame(height: 28)

            if cpu.pCoreCount > 0 && cpu.eCoreCount > 0 && !cpu.isTaskFallback {
                HStack(spacing: 6) {
                    Text("P \(Int(cpu.pCoreUsagePercent.rounded()))%")
                        .foregroundStyle(BaroMobilePalette.pCore)
                    Text("·")
                        .foregroundStyle(.tertiary)
                    Text("E \(Int(cpu.eCoreUsagePercent.rounded()))%")
                        .foregroundStyle(BaroMobilePalette.eCore)
                }
                .font(.system(size: 10.5, weight: .semibold).monospacedDigit())
            } else {
                Text(
                    cpu.isTaskFallback
                    ? MobileL10n.t("应用级负载", "App CPU", lang: lang)
                    : MobileL10n.t("\(cpu.totalCoreCount) 核心", "\(cpu.totalCoreCount) Cores", lang: lang)
                )
                .font(.system(size: 10.5, weight: .medium))
                .foregroundStyle(.secondary)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .mobileBentoCard()
        .contentShape(Rectangle())
        .onTapGesture(perform: onTap)
    }
}

public struct CompactMemoryTile: View {
    public let memory: MobileMemorySnapshot
    public let lang: MobileResolvedLanguage
    public let onTap: () -> Void

    public var body: some View {
        let total = max(1.0, Double(memory.totalBytes))
        let segments = [
            MobileMemorySegment(id: "app", ratio: Double(memory.appBytes) / total, color: BaroMobilePalette.memoryApp),
            MobileMemorySegment(id: "wired", ratio: Double(memory.wiredBytes) / total, color: BaroMobilePalette.memoryWired),
            MobileMemorySegment(id: "comp", ratio: Double(memory.compressedBytes) / total, color: BaroMobilePalette.memoryCompressed)
        ]

        return Button(action: onTap) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(alignment: .firstTextBaseline) {
                    Label(MobileL10n.t("内存", "RAM", lang: lang), systemImage: "memorychip")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.tertiary)
                }

                HStack(alignment: .firstTextBaseline, spacing: 4) {
                    Text(MobileByteFormatter.memorySize(memory.usedBytes))
                        .font(.system(size: 22, weight: .bold, design: .rounded).monospacedDigit())
                        .foregroundStyle(pressureColor)
                        .minimumScaleFactor(0.8)
                        .lineLimit(1)
                }

                MobileSegmentedBarView(segments: segments, height: 6)

                HStack {
                    Text(MobileL10n.pressureDisplayName(memory.pressure, lang: lang))
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(memory.pressure == .normal ? AnyShapeStyle(.secondary) : AnyShapeStyle(pressureColor))
                    Spacer()
                    Text("\(Int(memory.usedPercent.rounded()))% / \(MobileByteFormatter.memorySize(memory.totalBytes))")
                        .font(.system(size: 10.5, weight: .medium).monospacedDigit())
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .mobileBentoCard()
        }
        .buttonStyle(.plain)
    }

    private var pressureColor: Color {
        switch memory.pressure {
        case .normal: return .primary
        case .warning: return BaroMobilePalette.healthColor(for: .moderate)
        case .critical: return BaroMobilePalette.healthColor(for: .elevated)
        }
    }
}

public struct CompactNetworkBanner: View {
    public let network: MobileNetworkSnapshot
    public let downloadHistory: [Double]
    public let uploadHistory: [Double]
    public let lang: MobileResolvedLanguage

    public var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Label(MobileL10n.t("网络吞吐", "Network", lang: lang), systemImage: networkSymbolName)
                    .font(.system(size: 12.5, weight: .semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                if network.isVPNActive {
                    badge("VPN", color: BaroMobilePalette.batteryHealthy)
                }
                if network.hasIPv6 {
                    badge("IPv6", color: .secondary)
                }
                if network.isConstrained {
                    badge(MobileL10n.t("省流", "Low Data", lang: lang), color: BaroMobilePalette.healthColor(for: .moderate))
                }
                Text(networkBadgeTitle)
                    .font(.system(size: 11, weight: .semibold).monospacedDigit())
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Color.primary.opacity(0.07), in: Capsule())
            }

            HStack(spacing: 12) {
                speedColumn(
                    arrow: "↓",
                    speed: MobileByteFormatter.detailedRate(network.downloadBytesPerSec),
                    color: BaroMobilePalette.download,
                    history: downloadHistory
                )
                Divider().frame(height: 38).opacity(0.3)
                speedColumn(
                    arrow: "↑",
                    speed: MobileByteFormatter.detailedRate(network.uploadBytesPerSec),
                    color: BaroMobilePalette.upload,
                    history: uploadHistory
                )
            }

            HStack {
                Text("\(network.primaryInterface) · \(network.localIPAddress)")
                    .font(.system(size: 10.5, weight: .medium).monospacedDigit())
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Spacer()
                Text(MobileL10n.t("会话 ", "Session ", lang: lang) + MobileByteFormatter.storageSize(network.sessionDownloadBytes + network.sessionUploadBytes))
                    .font(.system(size: 10.5, weight: .medium).monospacedDigit())
                    .foregroundStyle(.secondary)
            }
        }
        .mobileBentoCard()
    }

    private var networkBadgeTitle: String {
        if network.connectionType == .cellular, let tech = network.cellularRadioTech {
            return tech
        }
        return MobileL10n.networkTypeTitle(network.connectionType, lang: lang)
    }

    private var networkSymbolName: String {
        switch network.connectionType {
        case .wifi: return "wifi"
        case .cellular: return "antenna.radiowaves.left.and.right"
        case .wired: return "cable.connector"
        case .other: return "network"
        case .disconnected: return "wifi.slash"
        }
    }

    private func badge(_ text: String, color: Color) -> some View {
        Text(text)
            .font(.system(size: 9.5, weight: .bold))
            .foregroundStyle(color)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(color.opacity(0.14), in: Capsule())
    }

    private func speedColumn(arrow: String, speed: String, color: Color, history: [Double]) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 4) {
                Text(arrow)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(color)
                Text(speed)
                    .font(.system(size: 15, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(.primary)
                    .minimumScaleFactor(0.8)
                    .lineLimit(1)
            }
            TouchSparklineView(
                values: history,
                lineColor: color,
                fixedMax: nil,
                valueFormatter: { MobileByteFormatter.compactRate($0) }
            )
            .frame(height: 22)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

public struct CompactBatteryThermalTile: View {
    public let batteryThermal: MobileBatteryThermalSnapshot
    public let lang: MobileResolvedLanguage

    public var body: some View {
        let isSim = batteryThermal.batteryState == .simulator
        let isUnknown = batteryThermal.batteryState == .unknown
        let ringTint: Color = {
            if batteryThermal.isLowPowerMode { return BaroMobilePalette.healthColor(for: .moderate) }
            if !isSim && !isUnknown && batteryThermal.batteryPercent <= 15 && !batteryThermal.isPluggedIn {
                return BaroMobilePalette.healthColor(for: .elevated)
            }
            return BaroMobilePalette.batteryHealthy
        }()

        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Label(MobileL10n.t("电池热态", "Power", lang: lang), systemImage: "thermometer.medium")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Text(MobileL10n.thermalShortName(batteryThermal.thermalLevel, lang: lang))
                    .font(.system(size: 10.5, weight: .bold))
                    .foregroundStyle(BaroMobilePalette.thermalColor(for: batteryThermal.thermalLevel))
            }

            HStack(spacing: 10) {
                MobileCircularGaugeView(
                    progress: isUnknown ? 0 : batteryThermal.batteryPercent / 100.0,
                    tint: isUnknown ? .secondary : ringTint,
                    lineWidth: 4.5,
                    centerLabel: isSim ? "SIM" : (isUnknown ? "--" : "\(Int(batteryThermal.batteryPercent.rounded()))%"),
                    centerFontSize: 11.5
                )
                .frame(width: 42, height: 42)

                VStack(alignment: .leading, spacing: 4) {
                    Text(MobileL10n.batteryStateTitle(batteryThermal.batteryState, lang: lang))
                        .font(.system(size: 12.5, weight: .semibold))
                        .lineLimit(1)
                    thermalMeter(level: batteryThermal.thermalLevel)
                }
            }

            if batteryThermal.isLowPowerMode {
                Text(MobileL10n.t("低电量节能中", "Low Power Active", lang: lang))
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(BaroMobilePalette.healthColor(for: .moderate))
            } else {
                Text(MobileL10n.thermalDisplayName(batteryThermal.thermalLevel, lang: lang))
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .mobileBentoCard()
    }

    private func thermalMeter(level: MobileThermalLevel) -> some View {
        let tiers: [(MobileThermalLevel, Color)] = [
            (.nominal, BaroMobilePalette.thermalColor(for: .nominal)),
            (.fair, BaroMobilePalette.thermalColor(for: .fair)),
            (.serious, BaroMobilePalette.thermalColor(for: .serious)),
            (.critical, BaroMobilePalette.thermalColor(for: .critical))
        ]
        return HStack(spacing: 3) {
            ForEach(tiers, id: \.0.rawValue) { tier, color in
                RoundedRectangle(cornerRadius: 2, style: .continuous)
                    .fill(tier <= level ? color : Color.primary.opacity(0.10))
                    .frame(height: 5)
            }
        }
    }
}

public struct CompactStorageTile: View {
    public let storage: MobileStorageSnapshot
    public let lang: MobileResolvedLanguage
    public let onTap: () -> Void

    public var body: some View {
        Button(action: onTap) {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Label(MobileL10n.t("存储", "Storage", lang: lang), systemImage: "internaldrive")
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.tertiary)
                }

                if storage.totalBytes > 0 {
                    Text(MobileL10n.t(
                        "余 \(MobileByteFormatter.storageSize(storage.importantAvailableBytes))",
                        "\(MobileByteFormatter.storageSize(storage.importantAvailableBytes))",
                        lang: lang
                    ))
                    .font(.system(size: 21, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(accentColor)
                    .minimumScaleFactor(0.8)
                    .lineLimit(1)

                    MobileThinProgressBar(ratio: storage.usedPercent / 100.0, tint: barTint, height: 6)

                    Text("\(Int(storage.usedPercent.rounded()))% · \(MobileByteFormatter.storageSize(storage.totalBytes))")
                        .font(.system(size: 10.5, weight: .medium).monospacedDigit())
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                } else {
                    Text("--")
                        .font(.system(size: 21, weight: .bold))
                        .foregroundStyle(.secondary)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .mobileBentoCard()
        }
        .buttonStyle(.plain)
    }

    private var barTint: Color {
        if storage.importantAvailableBytes < 8_000_000_000 || storage.usedPercent >= 95.0 {
            return BaroMobilePalette.healthColor(for: .elevated)
        }
        if storage.importantAvailableBytes < 15_000_000_000 || storage.usedPercent >= 90.0 {
            return BaroMobilePalette.healthColor(for: .moderate)
        }
        return BaroMobilePalette.storage
    }

    private var accentColor: Color {
        if storage.importantAvailableBytes < 8_000_000_000 || storage.usedPercent >= 95.0 {
            return BaroMobilePalette.healthColor(for: .elevated)
        }
        if storage.importantAvailableBytes < 15_000_000_000 || storage.usedPercent >= 90.0 {
            return BaroMobilePalette.healthColor(for: .moderate)
        }
        return .primary
    }
}

// MARK: - Detail Sheets (Medium / Large)

public enum BaroDetailSheetKind: String, Identifiable {
    case cpu
    case memory
    case storage

    public var id: String { rawValue }
}

public struct BaroVitalsDetailSheetView: View {
    public let kind: BaroDetailSheetKind
    @ObservedObject public var coordinator: MobileSamplingCoordinator
    public let lang: MobileResolvedLanguage
    @Environment(\.dismiss) private var dismiss

    public var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 14) {
                    switch kind {
                    case .cpu:
                        MobileCPUCardView(
                            cpu: coordinator.snapshot.cpu,
                            history: coordinator.cpuHistory,
                            lang: lang,
                            isExpanded: true,
                            showsExpandToggle: false,
                            onToggleExpand: {}
                        )
                    case .memory:
                        MobileMemoryCardView(
                            memory: coordinator.snapshot.memory,
                            history: coordinator.memoryHistory,
                            lang: lang,
                            isExpanded: true,
                            showsExpandToggle: false,
                            onToggleExpand: {}
                        )
                    case .storage:
                        MobileStorageCardView(
                            storage: coordinator.snapshot.storage,
                            lang: lang,
                            isExpanded: true,
                            showsExpandToggle: false,
                            onToggleExpand: {}
                        )
                    }
                }
                .padding(16)
            }
            .navigationTitle(sheetTitle)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(MobileL10n.t("关闭", "Close", lang: lang)) {
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
        }
    }

    private var sheetTitle: String {
        switch kind {
        case .cpu: return MobileL10n.t("CPU 核负载详情", "CPU Core Details", lang: lang)
        case .memory: return MobileL10n.t("统一内存拆解", "Memory Breakdown", lang: lang)
        case .storage: return MobileL10n.t("本机存储详情", "Storage Details", lang: lang)
        }
    }
}
