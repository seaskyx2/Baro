import AppKit
import BaroCore
import SwiftUI

public struct DashboardPopoverView: View {
    private enum CardSlot: Identifiable {
        case cpu
        case memory
        case powerGPU
        case network
        case disk
        case battery

        var id: String {
            switch self {
            case .cpu: return "cpu"
            case .memory: return "memory"
            case .powerGPU: return "powerGPU"
            case .network: return "network"
            case .disk: return "disk"
            case .battery: return "battery"
            }
        }
    }

    @ObservedObject public var coordinator: SamplingCoordinator
    @ObservedObject public var settings: BaroSettings
    @ObservedObject public var panelLayoutState: BaroPanelLayoutState
    public let onOpenSettings: () -> Void
    public let onLayoutChanged: () -> Void

    @State private var expandedCPU = false
    @State private var expandedMemory = false
    @State private var expandedPower = false
    @State private var expandedNetwork = false
    @State private var expandedDisk = false
    @State private var expandedBattery = false
    @State private var expandedHardwareStrip = false
    @State private var copiedSnapshot = false
    @State private var naturalContentHeight: CGFloat = 420

    public init(
        coordinator: SamplingCoordinator,
        settings: BaroSettings,
        panelLayoutState: BaroPanelLayoutState = BaroPanelLayoutState(),
        onOpenSettings: @escaping () -> Void,
        onLayoutChanged: @escaping () -> Void
    ) {
        self.coordinator = coordinator
        self.settings = settings
        self.panelLayoutState = panelLayoutState
        self.onOpenSettings = onOpenSettings
        self.onLayoutChanged = onLayoutChanged
    }

    public var body: some View {
        Group {
            if coordinator.isPanelOpen {
                dashboardBody(lang: settings.resolvedLanguage)
            } else {
                Color.clear
                    .frame(width: BaroLayout.panelWidth, height: 10)
            }
        }
    }

    private var useWideHardwareCards: Bool {
        coordinator.hostInfo.hasInternalBattery
            || coordinator.snapshot.batteryPower.hasInternalBattery
            || settings.previewLaptopBatteryOnDesktop
    }

    private var activeCards: [CardSlot] {
        var list: [CardSlot] = []
        if settings.showCPUCard { list.append(.cpu) }
        if settings.showMemoryCard { list.append(.memory) }
        if settings.showPowerGPUCard { list.append(.powerGPU) }
        if settings.showNetworkCard { list.append(.network) }
        if !useWideHardwareCards {
            if settings.showDiskCard { list.append(.disk) }
            if settings.showBatteryPowerCard { list.append(.battery) }
        }
        return list
    }

    private var maxPanelContentHeight: CGFloat {
        max(260, panelLayoutState.maxContentHeight)
    }

    private func dashboardBody(lang: ResolvedLanguage) -> some View {
        let cards = activeCards

        return ScrollView(.vertical, showsIndicators: false) {
            dashboardContentStack(cards: cards, lang: lang)
        }
        .scrollBounceBehavior(.basedOnSize)
        .frame(width: BaroLayout.panelWidth, height: min(naturalContentHeight, maxPanelContentHeight))
        .baroLiquidGlass(cornerRadius: 22)
        .onChange(of: expandedCPU) { _, _ in onLayoutChanged() }
        .onChange(of: expandedMemory) { _, _ in onLayoutChanged() }
        .onChange(of: expandedPower) { _, _ in onLayoutChanged() }
        .onChange(of: expandedNetwork) { _, _ in onLayoutChanged() }
        .onChange(of: expandedDisk) { _, _ in onLayoutChanged() }
        .onChange(of: expandedBattery) { _, _ in onLayoutChanged() }
        .onChange(of: expandedHardwareStrip) { _, _ in onLayoutChanged() }
        .onChange(of: cards.map(\.id)) { _, _ in onLayoutChanged() }
        .onChange(of: useWideHardwareCards) { _, _ in onLayoutChanged() }
        .onChange(of: coordinator.snapshot.network.activeInterfaces.isEmpty) { _, isEmpty in
            if isEmpty && expandedNetwork {
                expandedNetwork = false
            }
        }
        .onChange(of: coordinator.snapshot.hardwareMedia.usbDevices.isEmpty) { _, isEmpty in
            if isEmpty && !useWideHardwareCards && expandedBattery {
                expandedBattery = false
            }
        }
    }

    private func dashboardContentStack(cards: [CardSlot], lang: ResolvedLanguage) -> some View {
        let rowCount = (cards.count + 1) / 2

        return VStack(alignment: .leading, spacing: BaroLayout.gridGap) {
            headerSection(lang: lang)

            ForEach(0..<rowCount, id: \.self) { rowIndex in
                let firstIdx = rowIndex * 2
                let secondIdx = firstIdx + 1
                if secondIdx < cards.count {
                    let rowExpanded = isSlotExpanded(cards[firstIdx]) || isSlotExpanded(cards[secondIdx])
                    BaroEqualHeightTwoColumnRow(
                        spacing: BaroLayout.gridGap,
                        equalizeHeights: !rowExpanded
                    ) {
                        cardView(for: cards[firstIdx], lang: lang)
                        cardView(for: cards[secondIdx], lang: lang)
                    }
                } else {
                    // 奇数落单卡片自动铺满整行，并锁定自然垂直高度防止异常拉伸或面板无法收缩
                    cardView(for: cards[firstIdx], lang: lang)
                        .frame(maxWidth: .infinity, alignment: .topLeading)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            if useWideHardwareCards {
                if settings.showBatteryPowerCard {
                    cardView(for: .battery, lang: lang, isWide: true)
                        .frame(maxWidth: .infinity, alignment: .topLeading)
                        .fixedSize(horizontal: false, vertical: true)
                }
                if settings.showDiskCard {
                    cardView(for: .disk, lang: lang, isWide: true)
                        .frame(maxWidth: .infinity, alignment: .topLeading)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }

            if settings.showHardwareStatusStrip {
                HardwareStatusStripView(
                    hardwareMedia: coordinator.snapshot.hardwareMedia,
                    lang: lang,
                    isExpanded: expandedHardwareStrip,
                    onToggleExpand: {
                        withAnimation(.snappy(duration: 0.22)) {
                            expandedHardwareStrip.toggle()
                        }
                        onLayoutChanged()
                    }
                )
            }

            if settings.showTopAppsSection {
                TopAppsSectionView(
                    topCPUApps: coordinator.snapshot.topCPUApps,
                    topMemoryApps: coordinator.snapshot.topMemoryApps,
                    lang: lang,
                    preferredModeRaw: $settings.preferredTopAppsMode
                )
            }

            footerSection(lang: lang)
        }
        .padding(BaroLayout.outerPadding)
        .frame(width: BaroLayout.panelWidth)
        .onGeometryChange(for: CGFloat.self) { proxy in
            ceil(proxy.size.height)
        } action: { newHeight in
            guard newHeight > 40 else { return }
            if abs(naturalContentHeight - newHeight) >= 0.5 {
                naturalContentHeight = newHeight
                onLayoutChanged()
            }
        }
    }

    private func isSlotExpanded(_ slot: CardSlot) -> Bool {
        switch slot {
        case .cpu: return expandedCPU
        case .memory: return expandedMemory
        case .powerGPU: return expandedPower
        case .network: return expandedNetwork
        case .disk: return expandedDisk
        case .battery: return expandedBattery
        }
    }

    @ViewBuilder
    private func cardView(for slot: CardSlot, lang: ResolvedLanguage, isWide: Bool = false) -> some View {
        switch slot {
        case .cpu:
            CPUCardView(
                cpu: coordinator.snapshot.cpu,
                history: coordinator.cpuHistory,
                temperature: coordinator.snapshot.thermalFan.cpuTemperature ?? coordinator.snapshot.thermalFan.socTemperature,
                lang: lang,
                isExpanded: expandedCPU,
                onToggleExpand: {
                    withAnimation(.snappy(duration: 0.22)) {
                        expandedCPU.toggle()
                    }
                    onLayoutChanged()
                }
            )
        case .memory:
            MemoryCardView(
                memory: coordinator.snapshot.memory,
                history: coordinator.memoryHistory,
                lang: lang,
                isExpanded: expandedMemory,
                onToggleExpand: {
                    withAnimation(.snappy(duration: 0.22)) {
                        expandedMemory.toggle()
                    }
                    onLayoutChanged()
                }
            )
        case .powerGPU:
            PowerGPUCardView(
                power: coordinator.snapshot.siliconPower,
                thermal: coordinator.snapshot.thermalFan,
                powerHistory: coordinator.powerHistory,
                lang: lang,
                isExpanded: expandedPower,
                onToggleExpand: {
                    withAnimation(.snappy(duration: 0.22)) {
                        expandedPower.toggle()
                    }
                    onLayoutChanged()
                }
            )
        case .network:
            NetworkCardView(
                network: coordinator.snapshot.network,
                downloadHistory: coordinator.downloadHistory,
                uploadHistory: coordinator.uploadHistory,
                lang: lang,
                isExpanded: expandedNetwork,
                onToggleExpand: {
                    withAnimation(.snappy(duration: 0.22)) {
                        expandedNetwork.toggle()
                    }
                    onLayoutChanged()
                }
            )
        case .disk:
            DiskCardView(
                disk: coordinator.snapshot.disk,
                isWideLayout: isWide,
                lang: lang,
                isExpanded: expandedDisk,
                onToggleExpand: {
                    withAnimation(.snappy(duration: 0.22)) {
                        expandedDisk.toggle()
                    }
                    onLayoutChanged()
                }
            )
        case .battery:
            BatteryPowerCardView(
                batteryPower: coordinator.snapshot.batteryPower,
                sleepBlockers: coordinator.snapshot.sleepBlockers,
                usbDevices: coordinator.snapshot.hardwareMedia.usbDevices,
                previewLaptopMode: settings.previewLaptopBatteryOnDesktop,
                isWideLayout: isWide,
                lang: lang,
                isExpanded: expandedBattery,
                onToggleExpand: {
                    withAnimation(.snappy(duration: 0.22)) {
                        expandedBattery.toggle()
                    }
                    onLayoutChanged()
                }
            )
        }
    }

    private func headerSection(lang: ResolvedLanguage) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 5) {
                Image(systemName: "barometer")
                    .font(.system(size: 11.5, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: BaroLayout.iconSlotWidth, alignment: .center)

                Text("\(coordinator.hostInfo.chipName) (\(ByteFormatter.memorySize(coordinator.hostInfo.totalMemoryBytes)))")
                    .font(.system(size: 11.5, weight: .semibold))
                    .lineLimit(1)

                Spacer(minLength: 4)

                Text("Up \(ByteFormatter.uptime(coordinator.snapshot.uptimeSeconds))")
                    .font(.system(size: 10, weight: .medium).monospacedDigit())
                    .foregroundStyle(.secondary)

                Button {
                    let text = SnapshotExporter.formatPlainText(
                        hostInfo: coordinator.hostInfo,
                        snapshot: coordinator.snapshot,
                        health: coordinator.healthSummary,
                        lang: lang
                    )
                    NSPasteboard.general.clearContents()
                    NSPasteboard.general.setString(text, forType: .string)
                    copiedSnapshot = true
                    DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                        copiedSnapshot = false
                    }
                } label: {
                    Image(systemName: copiedSnapshot ? "checkmark.circle.fill" : "doc.on.doc")
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(copiedSnapshot ? BaroPalette.batteryHealthy : .secondary)
                        .frame(width: 22, height: 22)
                        .background(Color.primary.opacity(0.055), in: Circle())
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .help(BaroL10n.t("复制脱敏系统快照", "Copy Sanitized Snapshot", lang: lang))

                Button(action: onOpenSettings) {
                    Image(systemName: "gearshape")
                        .font(.system(size: 11, weight: .medium))
                        .foregroundStyle(.secondary)
                        .frame(width: 22, height: 22)
                        .background(Color.primary.opacity(0.055), in: Circle())
                        .contentShape(Circle())
                }
                .buttonStyle(.plain)
                .help(BaroL10n.t("偏好设置", "Preferences", lang: lang))
            }

            HStack(spacing: 6) {
                Circle()
                    .fill(BaroPalette.healthColor(for: coordinator.healthSummary.level))
                    .frame(width: 6, height: 6)
                Text(coordinator.healthSummary.message)
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(.primary.opacity(0.88))
                    .lineLimit(1)
                Spacer()
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(Color.primary.opacity(0.048), in: RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
    }

    private func footerSection(lang: ResolvedLanguage) -> some View {
        HStack {
            Text(BaroL10n.t("Baro 晴雨表 · 纯只读零入侵", "Baro · Read-Only, Zero Intrusion", lang: lang))
                .font(.system(size: 9.5, weight: .medium))
                .foregroundStyle(.secondary)
            Spacer()
            Text(coordinator.hostInfo.modelIdentifier)
                .font(.system(size: 9.5, weight: .medium).monospacedDigit())
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 4)
    }
}
