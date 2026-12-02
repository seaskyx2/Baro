import SwiftUI

// MARK: - Compact 2x2 Bento Tiles (Four-Track Swiss Grid Aligned) + Full-Width Network Banner

public struct CompactCPUTile: View {
    public let cpu: MobileCPUSnapshot
    public let history: [Double]
    public let lang: MobileResolvedLanguage
    public let onTap: () -> Void

    public init(
        cpu: MobileCPUSnapshot,
        history: [Double],
        lang: MobileResolvedLanguage,
        onTap: @escaping () -> Void
    ) {
        self.cpu = cpu
        self.history = history
        self.lang = lang
        self.onTap = onTap
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            // Track 1: Header
            BaroMobileCardHeader(icon: "cpu", title: "CPU") {
                Image(systemName: "chevron.right")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.tertiary)
            }

            // Track 2: Hero Metric
            Text(String(format: "%.1f%%", cpu.totalUsagePercent))
                .font(.system(size: 24, weight: .bold, design: .rounded).monospacedDigit())
                .foregroundStyle(BaroMobilePalette.usageColor(percent: cpu.totalUsagePercent))
                .lineLimit(1)
                .minimumScaleFactor(0.8)
                .frame(height: BaroMobileLayout.compactHeroHeight, alignment: .leading)

            // Track 3: Visual Sparkline (支持手势滑动查值，与外层点击互不冲突)
            TouchSparklineView(
                values: history,
                lineColor: BaroMobilePalette.pCore,
                fixedMax: 100,
                valueFormatter: { String(format: "%.0f%%", $0) }
            )
            .frame(height: BaroMobileLayout.compactVisualHeight)

            Spacer(minLength: 0)

            // Track 4: Footer
            Group {
                if cpu.pCoreCount > 0 && cpu.eCoreCount > 0 && !cpu.isTaskFallback {
                    HStack(spacing: 5) {
                        Text("P \(Int(cpu.pCoreUsagePercent.rounded()))%")
                            .foregroundStyle(BaroMobilePalette.pCore)
                        Text("·")
                            .foregroundStyle(.tertiary)
                        Text("E \(Int(cpu.eCoreUsagePercent.rounded()))%")
                            .foregroundStyle(BaroMobilePalette.eCore)
                        Spacer(minLength: 2)
                        Text("\(cpu.totalCoreCount)C")
                            .foregroundStyle(.secondary)
                    }
                    .font(.system(size: 10.5, weight: .semibold).monospacedDigit())
                } else {
                    HStack {
                        Text(
                            cpu.isTaskFallback
                            ? MobileL10n.t("应用级负载", "App CPU", lang: lang)
                            : MobileL10n.t("\(cpu.totalCoreCount) 核心", "\(cpu.totalCoreCount) Cores", lang: lang)
                        )
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(.secondary)
                        Spacer()
                    }
                }
            }
            .lineLimit(1)
            .minimumScaleFactor(0.82)
            .frame(height: BaroMobileLayout.compactFooterHeight, alignment: .leading)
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

    public init(
        memory: MobileMemorySnapshot,
        lang: MobileResolvedLanguage,
        onTap: @escaping () -> Void
    ) {
        self.memory = memory
        self.lang = lang
        self.onTap = onTap
    }

    public var body: some View {
        let total = max(1.0, Double(memory.totalBytes))
        let segments = [
            MobileMemorySegment(id: "app", ratio: Double(memory.appBytes) / total, color: BaroMobilePalette.memoryApp),
            MobileMemorySegment(id: "wired", ratio: Double(memory.wiredBytes) / total, color: BaroMobilePalette.memoryWired),
            MobileMemorySegment(id: "comp", ratio: Double(memory.compressedBytes) / total, color: BaroMobilePalette.memoryCompressed)
        ]

        return Button(action: onTap) {
            VStack(alignment: .leading, spacing: 8) {
                // Track 1: Header
                BaroMobileCardHeader(icon: "memorychip", title: MobileL10n.t("内存", "RAM", lang: lang)) {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.tertiary)
                }

                // Track 2: Hero Metric (24pt baseline-matched with CPU)
                Text(MobileByteFormatter.memorySize(memory.usedBytes))
                    .font(.system(size: 24, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(pressureColor)
                    .lineLimit(1)
                    .minimumScaleFactor(0.78)
                    .frame(height: BaroMobileLayout.compactHeroHeight, alignment: .leading)

                // Track 3: Visual Bar + Micro Legend (28pt track)
                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 4) {
                        microLegendDot(BaroMobilePalette.memoryApp, MobileL10n.t("活跃", "App", lang: lang))
                        microLegendDot(BaroMobilePalette.memoryWired, MobileL10n.t("联动", "Wire", lang: lang))
                        microLegendDot(BaroMobilePalette.memoryCompressed, MobileL10n.t("压缩", "Comp", lang: lang))
                        Spacer(minLength: 2)
                        Text("\(Int(memory.usedPercent.rounded()))%")
                            .font(.system(size: 10, weight: .semibold).monospacedDigit())
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                    }
                    MobileSegmentedBarView(segments: segments, height: 6.5)
                }
                .frame(height: BaroMobileLayout.compactVisualHeight, alignment: .center)

                Spacer(minLength: 0)

                // Track 4: Footer
                HStack(spacing: 4) {
                    Text(MobileL10n.pressureDisplayName(memory.pressure, lang: lang))
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(memory.pressure == .normal ? AnyShapeStyle(.secondary) : AnyShapeStyle(pressureColor))
                    Spacer(minLength: 4)
                    Text(MobileL10n.t("共 ", "of ", lang: lang) + MobileByteFormatter.memorySize(memory.totalBytes))
                        .font(.system(size: 10.5, weight: .medium).monospacedDigit())
                        .foregroundStyle(.secondary)
                }
                .lineLimit(1)
                .minimumScaleFactor(0.82)
                .frame(height: BaroMobileLayout.compactFooterHeight, alignment: .leading)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .mobileBentoCard()
        }
        .buttonStyle(BaroTileButtonStyle())
    }

    private func microLegendDot(_ color: Color, _ label: String) -> some View {
        HStack(spacing: 2.5) {
            Circle().fill(color).frame(width: 4.5, height: 4.5)
            Text(label)
                .font(.system(size: 9, weight: .medium))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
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
    public let onTap: (() -> Void)?

    public init(
        network: MobileNetworkSnapshot,
        downloadHistory: [Double],
        uploadHistory: [Double],
        lang: MobileResolvedLanguage,
        onTap: (() -> Void)? = nil
    ) {
        self.network = network
        self.downloadHistory = downloadHistory
        self.uploadHistory = uploadHistory
        self.lang = lang
        self.onTap = onTap
    }

    public var body: some View {
        let secondaryBadges = buildSecondaryBadges()

        VStack(alignment: .leading, spacing: 10) {
            BaroMobileCardHeader(icon: networkSymbolName, title: MobileL10n.t("网络吞吐", "Network", lang: lang)) {
                HStack(spacing: 6) {
                    BaroMobilePill(networkBadgeTitle, foreground: .primary, backgroundOpacity: 0.08)
                    if onTap != nil {
                        Image(systemName: "chevron.right")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundStyle(.tertiary)
                    }
                }
            }

            HStack(spacing: 12) {
                speedColumn(
                    arrow: "↓",
                    speed: MobileByteFormatter.detailedRate(network.downloadBytesPerSec),
                    color: BaroMobilePalette.download,
                    history: downloadHistory
                )
                Rectangle()
                    .fill(Color.primary.opacity(0.10))
                    .frame(width: 0.6, height: 44)
                speedColumn(
                    arrow: "↑",
                    speed: MobileByteFormatter.detailedRate(network.uploadBytesPerSec),
                    color: BaroMobilePalette.upload,
                    history: uploadHistory
                )
            }

            VStack(alignment: .leading, spacing: 6) {
                HStack(spacing: 6) {
                    Text("\(network.primaryInterface) · \(network.localIPAddress)")
                        .font(.system(size: 10.5, weight: .medium).monospacedDigit())
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                    Spacer(minLength: 6)
                    Text(MobileL10n.t("会话 ", "Session ", lang: lang) + MobileByteFormatter.storageSize(network.sessionDownloadBytes + network.sessionUploadBytes))
                        .font(.system(size: 10.5, weight: .medium).monospacedDigit())
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                if !secondaryBadges.isEmpty {
                    HStack(spacing: 6) {
                        ForEach(secondaryBadges, id: \.label) { badge in
                            BaroMobilePill(badge.label, foreground: badge.color, backgroundOpacity: 0.13)
                        }
                        Spacer()
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .mobileBentoCard()
        .contentShape(Rectangle())
        .onTapGesture {
            onTap?()
        }
    }

    private struct BadgeSpec {
        let label: String
        let color: Color
    }

    private func buildSecondaryBadges() -> [BadgeSpec] {
        var list: [BadgeSpec] = []
        if network.isVPNActive {
            let label = network.activeVPNTunnelCount > 1 ? "VPN×\(network.activeVPNTunnelCount)" : "VPN"
            list.append(BadgeSpec(label: label, color: BaroMobilePalette.batteryHealthy))
        }
        if network.hasIPv6 {
            list.append(BadgeSpec(label: "IPv6", color: .secondary))
        }
        if network.isConstrained {
            list.append(BadgeSpec(label: MobileL10n.t("省流模式", "Low Data", lang: lang), color: BaroMobilePalette.healthColor(for: .moderate)))
        }
        return list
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

    private func speedColumn(arrow: String, speed: String, color: Color, history: [Double]) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(alignment: .firstTextBaseline, spacing: 4) {
                Text(arrow)
                    .font(.system(size: 13.5, weight: .bold))
                    .foregroundStyle(color)
                Text(speed)
                    .font(.system(size: 16, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(.primary)
                    .minimumScaleFactor(0.78)
                    .lineLimit(1)
            }
            TouchSparklineView(
                values: history,
                lineColor: color,
                fixedMax: nil,
                valueFormatter: { MobileByteFormatter.compactRate($0) }
            )
            .frame(height: 24)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

public struct CompactBatteryThermalTile: View {
    public let batteryThermal: MobileBatteryThermalSnapshot
    public let lang: MobileResolvedLanguage

    public init(batteryThermal: MobileBatteryThermalSnapshot, lang: MobileResolvedLanguage) {
        self.batteryThermal = batteryThermal
        self.lang = lang
    }

    public var body: some View {
        let isSim = batteryThermal.batteryState == .simulator
        let isUnknown = batteryThermal.batteryState == .unknown
        let accentTint: Color = {
            if batteryThermal.isLowPowerMode { return BaroMobilePalette.healthColor(for: .moderate) }
            if !isSim && !isUnknown && batteryThermal.batteryPercent <= 15 && !batteryThermal.isPluggedIn {
                return BaroMobilePalette.healthColor(for: .elevated)
            }
            return BaroMobilePalette.batteryHealthy
        }()
        let heroText = isSim ? "SIM" : (isUnknown ? "--%" : "\(Int(batteryThermal.batteryPercent.rounded()))%")
        let thermalColor = BaroMobilePalette.thermalColor(for: batteryThermal.thermalLevel)

        VStack(alignment: .leading, spacing: 8) {
            // Track 1: Header
            BaroMobileCardHeader(icon: "thermometer.medium", title: MobileL10n.t("电池热态", "Power", lang: lang)) {
                BaroMobilePill(
                    MobileL10n.thermalShortName(batteryThermal.thermalLevel, lang: lang),
                    foreground: thermalColor,
                    backgroundOpacity: 0.13
                )
            }

            // Track 2: Hero Metric (24pt baseline-matched with Storage)
            HStack(alignment: .center, spacing: 6) {
                Text(heroText)
                    .font(.system(size: 24, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(isUnknown ? .secondary : .primary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.8)

                Spacer(minLength: 2)

                if batteryThermal.isPluggedIn {
                    Image(systemName: "bolt.fill")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(BaroMobilePalette.batteryHealthy)
                } else if batteryThermal.isLowPowerMode {
                    Image(systemName: "leaf.fill")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundStyle(BaroMobilePalette.healthColor(for: .moderate))
                }
            }
            .frame(height: BaroMobileLayout.compactHeroHeight, alignment: .leading)

            // Track 3: Visual Dual Bars (Battery ratio + 4-tier thermal scale, 28pt track)
            VStack(alignment: .leading, spacing: 6) {
                MobileThinProgressBar(
                    ratio: isUnknown ? 0 : batteryThermal.batteryPercent / 100.0,
                    tint: isUnknown ? Color.secondary.opacity(0.4) : accentTint,
                    height: 5.5
                )
                thermalMeter(level: batteryThermal.thermalLevel)
            }
            .frame(height: BaroMobileLayout.compactVisualHeight, alignment: .center)

            Spacer(minLength: 0)

            // Track 4: Footer
            HStack(spacing: 4) {
                Text(MobileL10n.batteryStateTitle(batteryThermal.batteryState, lang: lang))
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(.secondary)
                Spacer(minLength: 4)
                if batteryThermal.isLowPowerMode {
                    Text(MobileL10n.t("节能模式", "Low Power", lang: lang))
                        .font(.system(size: 10.5, weight: .semibold))
                        .foregroundStyle(BaroMobilePalette.healthColor(for: .moderate))
                } else {
                    Text(MobileL10n.thermalDisplayName(batteryThermal.thermalLevel, lang: lang))
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(batteryThermal.thermalLevel == .nominal ? AnyShapeStyle(.secondary) : AnyShapeStyle(thermalColor))
                }
            }
            .lineLimit(1)
            .minimumScaleFactor(0.82)
            .frame(height: BaroMobileLayout.compactFooterHeight, alignment: .leading)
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
                RoundedRectangle(cornerRadius: 2.5, style: .continuous)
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

    public init(
        storage: MobileStorageSnapshot,
        lang: MobileResolvedLanguage,
        onTap: @escaping () -> Void
    ) {
        self.storage = storage
        self.lang = lang
        self.onTap = onTap
    }

    public var body: some View {
        Button(action: onTap) {
            VStack(alignment: .leading, spacing: 8) {
                // Track 1: Header
                BaroMobileCardHeader(icon: "internaldrive", title: MobileL10n.t("存储", "Storage", lang: lang)) {
                    Image(systemName: "chevron.right")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.tertiary)
                }

                // Track 2: Hero Metric (Pure numeric baseline matched with Battery)
                Text(storage.totalBytes > 0 ? MobileByteFormatter.storageSize(storage.importantAvailableBytes) : "--")
                    .font(.system(size: 24, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(storage.totalBytes > 0 ? accentColor : .secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.78)
                    .frame(height: BaroMobileLayout.compactHeroHeight, alignment: .leading)

                // Track 3: Visual Bar + Available subtitle (28pt track)
                VStack(alignment: .leading, spacing: 5) {
                    HStack {
                        Text(MobileL10n.t("可用空间", "Available", lang: lang))
                            .font(.system(size: 9.5, weight: .medium))
                            .foregroundStyle(.secondary)
                        Spacer()
                        if storage.totalBytes > 0 {
                            Text("\(Int(storage.usedPercent.rounded()))%")
                                .font(.system(size: 10, weight: .semibold).monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                    }
                    MobileThinProgressBar(
                        ratio: storage.totalBytes > 0 ? storage.usedPercent / 100.0 : 0,
                        tint: barTint,
                        height: 6.5
                    )
                }
                .frame(height: BaroMobileLayout.compactVisualHeight, alignment: .center)

                Spacer(minLength: 0)

                // Track 4: Footer
                HStack(spacing: 4) {
                    if storage.totalBytes > 0 {
                        Text(MobileL10n.t("已用 ", "Used ", lang: lang) + MobileByteFormatter.storageSize(storage.usedBytes))
                            .font(.system(size: 10.5, weight: .medium).monospacedDigit())
                            .foregroundStyle(.secondary)
                        Spacer(minLength: 4)
                        Text(MobileL10n.t("共 ", "of ", lang: lang) + MobileByteFormatter.storageSize(storage.totalBytes))
                            .font(.system(size: 10.5, weight: .medium).monospacedDigit())
                            .foregroundStyle(.secondary)
                    } else {
                        Text(MobileL10n.t("读取中…", "Loading…", lang: lang))
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(.secondary)
                        Spacer()
                    }
                }
                .lineLimit(1)
                .minimumScaleFactor(0.82)
                .frame(height: BaroMobileLayout.compactFooterHeight, alignment: .leading)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            .mobileBentoCard()
        }
        .buttonStyle(BaroTileButtonStyle())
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
    case network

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
                    case .network:
                        MobileNetworkDetailView(
                            network: coordinator.snapshot.network,
                            lang: lang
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
        case .network: return MobileL10n.t("网络接口与链路详情", "Network & Interfaces", lang: lang)
        }
    }
}

private struct MobileNetworkDetailView: View {
    let network: MobileNetworkSnapshot
    let lang: MobileResolvedLanguage

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            VStack(spacing: 8) {
                BaroMobileCardHeader(icon: "network", title: MobileL10n.t("链路摘要", "Link Summary", lang: lang))
                Divider().opacity(0.25)
                BaroMobileKeyValueRow(
                    MobileL10n.t("主接口与内网 IP", "Primary Interface", lang: lang),
                    "\(network.primaryInterface) · \(network.localIPAddress)"
                )
                BaroMobileKeyValueRow(
                    MobileL10n.t("链路 MTU", "Interface MTU", lang: lang),
                    network.primaryInterfaceMTU > 0 ? "\(network.primaryInterfaceMTU) B" : "--"
                )
                BaroMobileKeyValueRow(
                    MobileL10n.t("活跃 VPN / 隧道", "Active VPN Tunnels", lang: lang),
                    network.isVPNActive
                        ? MobileL10n.t("\(max(1, network.activeVPNTunnelCount)) 条通道", "\(max(1, network.activeVPNTunnelCount)) tunnel(s)", lang: lang)
                        : MobileL10n.t("未开启", "Inactive", lang: lang),
                    valueColor: network.isVPNActive ? BaroMobilePalette.batteryHealthy : .primary
                )
                BaroMobileKeyValueRow(
                    MobileL10n.t("计费 / 热点网络", "Expensive / Hotspot", lang: lang),
                    network.isExpensive ? MobileL10n.t("是", "Yes", lang: lang) : MobileL10n.t("否", "No", lang: lang)
                )
                BaroMobileKeyValueRow(
                    MobileL10n.t("低数据省流模式", "Low Data Mode", lang: lang),
                    network.isConstrained ? MobileL10n.t("已开启", "On", lang: lang) : MobileL10n.t("关闭", "Off", lang: lang),
                    valueColor: network.isConstrained ? BaroMobilePalette.healthColor(for: .moderate) : .primary
                )
            }
            .mobileBentoCard(isExpanded: true)

            if !network.interfaceDetails.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    BaroMobileCardHeader(icon: "cable.connector", title: MobileL10n.t("活跃物理网卡（会话累计）", "Physical Interfaces (Session)", lang: lang))
                    ForEach(network.interfaceDetails) { item in
                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 6) {
                                Text(item.name)
                                    .font(.system(size: 13, weight: .bold).monospacedDigit())
                                if item.hasIPv6 {
                                    BaroMobilePill("IPv6", foreground: .secondary, backgroundOpacity: 0.08)
                                }
                                Spacer()
                                Text(item.mtu > 0 ? "MTU \(item.mtu)" : "")
                                    .font(.system(size: 10.5, weight: .medium).monospacedDigit())
                                    .foregroundStyle(.secondary)
                            }
                            HStack {
                                Text(item.ipv4 ?? "--")
                                    .font(.system(size: 11, weight: .medium).monospacedDigit())
                                    .foregroundStyle(.secondary)
                                Spacer()
                                Text("↓ \(MobileByteFormatter.storageSize(item.inBytes)) · ↑ \(MobileByteFormatter.storageSize(item.outBytes))")
                                    .font(.system(size: 11, weight: .medium).monospacedDigit())
                                    .foregroundStyle(.secondary)
                            }
                        }
                        .padding(.vertical, 4)
                        if item.id != network.interfaceDetails.last?.id {
                            Divider().opacity(0.25)
                        }
                    }
                }
                .mobileBentoCard(isExpanded: true)
            }
        }
    }
}
