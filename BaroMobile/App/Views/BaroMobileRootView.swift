import SwiftUI
import UIKit

public struct BaroMobileRootView: View {
    private enum CockpitTab: String, CaseIterable, Identifiable {
        case overview
        case vitals
        case sensors
        case device

        var id: String { rawValue }

        func title(lang: MobileResolvedLanguage) -> String {
            switch self {
            case .overview: return MobileL10n.t("总览", "Overview", lang: lang)
            case .vitals: return MobileL10n.t("核心", "Vitals", lang: lang)
            case .sensors: return MobileL10n.t("传感", "Sensors", lang: lang)
            case .device: return MobileL10n.t("设备", "Device", lang: lang)
            }
        }

        var iconName: String {
            switch self {
            case .overview: return "rectangle.grid.2x2"
            case .vitals: return "gauge.with.dots.needle.33percent"
            case .sensors: return "gyroscope"
            case .device: return "cpu"
            }
        }
    }

    @ObservedObject public var coordinator: MobileSamplingCoordinator
    @ObservedObject public var settings: MobileSettings
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.colorScheme) private var colorScheme
    @Namespace private var dockNamespace

    @State private var selectedTab: CockpitTab = .vitals
    @State private var detailSheetKind: BaroDetailSheetKind?
    @State private var expandedMediaDisplay = false
    @State private var expandedDevice = false
    @State private var copiedSnapshot = false
    @State private var showSettings = false
    @State private var shareItem: ShareSnapshotItem?
    @State private var windowMotionToken = UUID()
    @State private var toastMessage: String?
    @State private var toastTint: Color = BaroMobilePalette.batteryHealthy
    @State private var toastTask: Task<Void, Never>?

    public init(coordinator: MobileSamplingCoordinator, settings: MobileSettings) {
        self.coordinator = coordinator
        self.settings = settings
    }

    public var body: some View {
        let lang = settings.resolvedLanguage

        GeometryReader { geo in
            let isWideLayout = geo.size.width >= 820
            let availableTabs: [CockpitTab] = isWideLayout
                ? [.overview, .vitals, .sensors, .device]
                : [.vitals, .sensors, .device]
            let activeTab: CockpitTab = availableTabs.contains(selectedTab) ? selectedTab : .vitals

            ZStack {
                ambientAuroraBackdrop

                VStack(spacing: 0) {
                    compactCockpitHeader(lang: lang)
                        .padding(.horizontal, horizontalSizeClass == .regular ? BaroMobileLayout.pagePaddingRegular : BaroMobileLayout.pagePaddingCompact)
                        .padding(.top, 8)
                        .padding(.bottom, 10)

                    ScrollView(.vertical, showsIndicators: false) {
                        VStack(alignment: .leading, spacing: BaroMobileLayout.gridGap) {
                            switch activeTab {
                            case .overview:
                                overviewCockpitContent(width: geo.size.width, lang: lang)
                            case .vitals:
                                vitalsCockpitContent(lang: lang)
                            case .sensors:
                                sensorsCockpitContent(width: geo.size.width, lang: lang)
                            case .device:
                                deviceCockpitContent(width: geo.size.width, lang: lang)
                            }
                        }
                        .padding(.horizontal, horizontalSizeClass == .regular ? BaroMobileLayout.pagePaddingRegular : BaroMobileLayout.pagePaddingCompact)
                        .padding(.top, 2)
                        .padding(.bottom, 16)
                        .frame(maxWidth: 1180)
                        .frame(maxWidth: .infinity)
                    }
                    .refreshable {
                        coordinator.refreshNow()
                    }
                }
            }
            .safeAreaInset(edge: .bottom) {
                VStack(spacing: 8) {
                    if let message = toastMessage {
                        toastBanner(message: message, tint: toastTint)
                            .transition(.move(edge: .bottom).combined(with: .opacity))
                    }
                    floatingCockpitDock(tabs: availableTabs, activeTab: activeTab, lang: lang)
                }
                .padding(.bottom, 6)
            }
            .onAppear {
                coordinator.setMotionHighFrequency(activeTab == .sensors || activeTab == .overview, token: windowMotionToken)
            }
            .onChange(of: activeTab) { _, newTab in
                coordinator.setMotionHighFrequency(newTab == .sensors || newTab == .overview, token: windowMotionToken)
            }
            .onDisappear {
                coordinator.setMotionHighFrequency(false, token: windowMotionToken)
            }
            .sheet(item: $detailSheetKind) { kind in
                BaroVitalsDetailSheetView(kind: kind, coordinator: coordinator, lang: lang)
                    .presentationDetents([.medium, .large])
                    .presentationDragIndicator(.visible)
            }
            .sheet(isPresented: $showSettings) {
                MobileSettingsSheetView(
                    settings: settings,
                    coordinator: coordinator,
                    spec: coordinator.deviceSpec
                )
            }
            .sheet(item: $shareItem) { item in
                BaroActivityShareSheet(text: item.text)
                    .presentationDetents([.medium, .large])
            }
        }
    }

    // MARK: - Ambient Backdrop

    private var ambientAuroraBackdrop: some View {
        let level = coordinator.healthSummary.level
        let accentTop: Color = {
            switch level {
            case .calm:
                return colorScheme == .dark
                    ? Color(red: 0.05, green: 0.14, blue: 0.24)
                    : Color(red: 0.87, green: 0.94, blue: 0.99)
            case .moderate:
                return colorScheme == .dark
                    ? Color(red: 0.19, green: 0.13, blue: 0.05)
                    : Color(red: 0.99, green: 0.94, blue: 0.87)
            case .elevated:
                return colorScheme == .dark
                    ? Color(red: 0.22, green: 0.07, blue: 0.08)
                    : Color(red: 0.99, green: 0.90, blue: 0.90)
            }
        }()
        let bottomTone = colorScheme == .dark
            ? Color(red: 0.04, green: 0.05, blue: 0.09)
            : Color(red: 0.95, green: 0.96, blue: 0.98)

        return LinearGradient(
            colors: [accentTop, bottomTone],
            startPoint: .topLeading,
            endPoint: .bottomTrailing
        )
        .animation(.easeInOut(duration: 0.6), value: level)
        .ignoresSafeArea()
    }

    // MARK: - Top Compact Cockpit Header (~66pt)

    private func compactCockpitHeader(lang: MobileResolvedLanguage) -> some View {
        HStack(spacing: 10) {
            BarometerDialGlyph(
                stress: coordinator.healthSummary.needleStress,
                level: coordinator.healthSummary.level
            )
            .frame(width: 34, height: 34)

            VStack(alignment: .leading, spacing: 2.5) {
                HStack(spacing: 6) {
                    Circle()
                        .fill(BaroMobilePalette.healthColor(for: coordinator.healthSummary.level))
                        .frame(width: 6.5, height: 6.5)
                    Text(coordinator.healthSummary.message)
                        .font(.system(size: 14, weight: .bold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.9)
                }

                Text(
                    "\(coordinator.deviceSpec.deviceModelName) · \(coordinator.deviceSpec.chipName) · Up \(MobileByteFormatter.uptime(coordinator.snapshot.uptimeSeconds))"
                )
                .font(.system(size: 10.5, weight: .medium).monospacedDigit())
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
            }

            Spacer(minLength: 4)

            HStack(spacing: 6) {
                // 灵动岛 / 锁屏常驻实时活动开关
                Button {
                    let willEnable = !coordinator.isLiveActivityActive
                    coordinator.toggleLiveActivity()
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                    if willEnable {
                        if coordinator.isLiveActivityActive {
                            showToast(
                                MobileL10n.t("已开启实时胶囊（灵动岛 / 锁屏可见）", "Live Activity On (Island / Lock Screen)", lang: lang),
                                tint: BaroMobilePalette.batteryHealthy
                            )
                        } else if !coordinator.liveActivityManager.areActivitiesEnabled {
                            showToast(
                                MobileL10n.t("请在系统设置中允许 Baro 的「实时活动」", "Enable Live Activities in iOS Settings", lang: lang),
                                tint: BaroMobilePalette.healthColor(for: .moderate)
                            )
                        } else {
                            showToast(
                                coordinator.liveActivityManager.lastErrorMessage ?? MobileL10n.t("暂无法开启实时胶囊", "Unable to start Live Activity", lang: lang),
                                tint: BaroMobilePalette.healthColor(for: .moderate)
                            )
                        }
                    } else {
                        showToast(
                            MobileL10n.t("已关闭实时胶囊", "Live Activity Off", lang: lang),
                            tint: .secondary
                        )
                    }
                } label: {
                    Image(systemName: "platter.filled.top.iphone")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(coordinator.isLiveActivityActive ? BaroMobilePalette.batteryHealthy : .primary)
                        .frame(width: 30, height: 30)
                        .background(
                            (coordinator.isLiveActivityActive ? BaroMobilePalette.batteryHealthy.opacity(0.16) : Color.primary.opacity(0.07)),
                            in: Circle()
                        )
                }
                .buttonStyle(.plain)
                .accessibilityLabel(MobileL10n.t("灵动岛 / 锁屏实时胶囊", "Live Activity Toggle", lang: lang))

                // 脱敏快照（按需生成，复制设 5 分钟剪贴板过期时间或触发系统分享）
                Menu {
                    Button {
                        let snapshotText = makeExportSnapshotText(lang: lang)
                        UIPasteboard.general.setItems(
                            [["public.utf8-plain-text": snapshotText]],
                            options: [.expirationDate: Date().addingTimeInterval(300)]
                        )
                        copiedSnapshot = true
                        showToast(
                            MobileL10n.t("已复制脱敏系统快照（5 分钟自动过期）", "Sanitized Snapshot Copied (Expires in 5m)", lang: lang),
                            tint: BaroMobilePalette.batteryHealthy
                        )
                        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                            copiedSnapshot = false
                        }
                    } label: {
                        Label(MobileL10n.t("复制脱敏快照", "Copy Sanitized Snapshot", lang: lang), systemImage: "doc.on.doc")
                    }

                    Button {
                        shareItem = ShareSnapshotItem(text: makeExportSnapshotText(lang: lang))
                    } label: {
                        Label(MobileL10n.t("分享系统快照", "Share Snapshot", lang: lang), systemImage: "square.and.arrow.up")
                    }
                } label: {
                    Image(systemName: copiedSnapshot ? "checkmark.circle.fill" : "square.and.arrow.up")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(copiedSnapshot ? BaroMobilePalette.batteryHealthy : .primary)
                        .frame(width: 30, height: 30)
                        .background(Color.primary.opacity(0.07), in: Circle())
                }
                .accessibilityLabel(MobileL10n.t("导出快照", "Export Snapshot", lang: lang))

                // 偏好设置
                Button {
                    showSettings = true
                } label: {
                    Image(systemName: "gearshape")
                        .font(.system(size: 13, weight: .semibold))
                        .foregroundStyle(.primary)
                        .frame(width: 30, height: 30)
                        .background(Color.primary.opacity(0.07), in: Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(MobileL10n.t("偏好设置", "Preferences", lang: lang))
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .baroMobileLiquidGlass(cornerRadius: 20)
    }

    // MARK: - 3+1 Cockpit Tabs Content

    @ViewBuilder
    private func vitalsCockpitContent(lang: MobileResolvedLanguage) -> some View {
        // 第一排：CPU + 内存 2列严格等高对齐
        if settings.showCPUCard && settings.showMemoryCard {
            HStack(alignment: .top, spacing: BaroMobileLayout.gridGap) {
                CompactCPUTile(
                    cpu: coordinator.snapshot.cpu,
                    history: coordinator.cpuHistory,
                    lang: lang,
                    onTap: { detailSheetKind = .cpu }
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)

                CompactMemoryTile(
                    memory: coordinator.snapshot.memory,
                    lang: lang,
                    onTap: { detailSheetKind = .memory }
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
            .fixedSize(horizontal: false, vertical: true)
        } else if settings.showCPUCard {
            CompactCPUTile(
                cpu: coordinator.snapshot.cpu,
                history: coordinator.cpuHistory,
                lang: lang,
                onTap: { detailSheetKind = .cpu }
            )
        } else if settings.showMemoryCard {
            CompactMemoryTile(
                memory: coordinator.snapshot.memory,
                lang: lang,
                onTap: { detailSheetKind = .memory }
            )
        }

        // 第二排：全宽网速焦点条
        if settings.showNetworkCard {
            CompactNetworkBanner(
                network: coordinator.snapshot.network,
                downloadHistory: coordinator.downloadHistory,
                uploadHistory: coordinator.uploadHistory,
                lang: lang,
                onTap: { detailSheetKind = .network }
            )
        }

        // 第三排：电池热态 + 存储 2列严格等高对齐
        if settings.showThermalBatteryCard && settings.showStorageCard {
            HStack(alignment: .top, spacing: BaroMobileLayout.gridGap) {
                CompactBatteryThermalTile(
                    batteryThermal: coordinator.snapshot.batteryThermal,
                    lang: lang
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)

                CompactStorageTile(
                    storage: coordinator.snapshot.storage,
                    lang: lang,
                    onTap: { detailSheetKind = .storage }
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
            }
            .fixedSize(horizontal: false, vertical: true)
        } else if settings.showThermalBatteryCard {
            CompactBatteryThermalTile(
                batteryThermal: coordinator.snapshot.batteryThermal,
                lang: lang
            )
        } else if settings.showStorageCard {
            CompactStorageTile(
                storage: coordinator.snapshot.storage,
                lang: lang,
                onTap: { detailSheetKind = .storage }
            )
        }
    }

    @ViewBuilder
    private func sensorsCockpitContent(width: CGFloat, lang: MobileResolvedLanguage) -> some View {
        let columns = Array(
            repeating: GridItem(.flexible(), spacing: 12, alignment: .top),
            count: width >= 660 ? 2 : 1
        )
        LazyVGrid(columns: columns, spacing: 12) {
            if settings.showMotionSensorCard {
                MobileMotionSensorCardView(
                    motionStream: coordinator.motionStream,
                    magneticHistory: coordinator.magneticHistory,
                    lang: lang,
                    onResetPeak: { coordinator.resetMotionPeakVibration() }
                )
            }
            if settings.showBarometerCard {
                MobileBarometerCardView(
                    barometer: coordinator.snapshot.barometer,
                    pressureHistory: coordinator.pressureHistory,
                    isEnabledInSettings: settings.enableBarometerLiveSensor,
                    lang: lang,
                    onEnable: { coordinator.enableBarometer() },
                    onDisable: { coordinator.disableBarometer() },
                    onResetAltitude: { coordinator.resetBarometerAltitude() }
                )
            }
        }
    }

    @ViewBuilder
    private func deviceCockpitContent(width: CGFloat, lang: MobileResolvedLanguage) -> some View {
        let columns = Array(
            repeating: GridItem(.flexible(), spacing: 12, alignment: .top),
            count: width >= 660 ? 2 : 1
        )
        LazyVGrid(columns: columns, spacing: 12) {
            if settings.showMediaDisplayCard {
                MobileMediaDisplayCardView(
                    mediaDisplay: coordinator.snapshot.mediaDisplay,
                    spec: coordinator.deviceSpec,
                    lang: lang,
                    isExpanded: expandedMediaDisplay,
                    onToggleExpand: {
                        withAnimation(.snappy(duration: 0.22)) {
                            expandedMediaDisplay.toggle()
                        }
                    }
                )
            }
            if settings.showDeviceInfoCard {
                MobileDeviceInfoCardView(
                    spec: coordinator.deviceSpec,
                    uptimeSeconds: coordinator.snapshot.uptimeSeconds,
                    peripherals: coordinator.snapshot.peripherals,
                    lang: lang,
                    isExpanded: expandedDevice,
                    onToggleExpand: {
                        withAnimation(.snappy(duration: 0.22)) {
                            expandedDevice.toggle()
                        }
                    }
                )
            }
        }
    }

    @ViewBuilder
    private func overviewCockpitContent(width: CGFloat, lang: MobileResolvedLanguage) -> some View {
        let colCount = width >= 1060 ? 3 : 2
        let columns = Array(repeating: GridItem(.flexible(), spacing: 12, alignment: .top), count: colCount)

        LazyVGrid(columns: columns, spacing: 12) {
            if settings.showCPUCard {
                CompactCPUTile(cpu: coordinator.snapshot.cpu, history: coordinator.cpuHistory, lang: lang) {
                    detailSheetKind = .cpu
                }
            }
            if settings.showMemoryCard {
                CompactMemoryTile(memory: coordinator.snapshot.memory, lang: lang) {
                    detailSheetKind = .memory
                }
            }
            if settings.showThermalBatteryCard {
                CompactBatteryThermalTile(batteryThermal: coordinator.snapshot.batteryThermal, lang: lang)
            }
            if settings.showStorageCard {
                CompactStorageTile(storage: coordinator.snapshot.storage, lang: lang) {
                    detailSheetKind = .storage
                }
            }
            if settings.showNetworkCard {
                CompactNetworkBanner(
                    network: coordinator.snapshot.network,
                    downloadHistory: coordinator.downloadHistory,
                    uploadHistory: coordinator.uploadHistory,
                    lang: lang,
                    onTap: { detailSheetKind = .network }
                )
            }
            if settings.showMotionSensorCard {
                MobileMotionSensorCardView(
                    motionStream: coordinator.motionStream,
                    magneticHistory: coordinator.magneticHistory,
                    lang: lang,
                    onResetPeak: { coordinator.resetMotionPeakVibration() }
                )
            }
            if settings.showBarometerCard {
                MobileBarometerCardView(
                    barometer: coordinator.snapshot.barometer,
                    pressureHistory: coordinator.pressureHistory,
                    isEnabledInSettings: settings.enableBarometerLiveSensor,
                    lang: lang,
                    onEnable: { coordinator.enableBarometer() },
                    onDisable: { coordinator.disableBarometer() },
                    onResetAltitude: { coordinator.resetBarometerAltitude() }
                )
            }
            if settings.showMediaDisplayCard {
                MobileMediaDisplayCardView(
                    mediaDisplay: coordinator.snapshot.mediaDisplay,
                    spec: coordinator.deviceSpec,
                    lang: lang,
                    isExpanded: expandedMediaDisplay,
                    onToggleExpand: {
                        withAnimation(.snappy(duration: 0.22)) {
                            expandedMediaDisplay.toggle()
                        }
                    }
                )
            }
            if settings.showDeviceInfoCard {
                MobileDeviceInfoCardView(
                    spec: coordinator.deviceSpec,
                    uptimeSeconds: coordinator.snapshot.uptimeSeconds,
                    peripherals: coordinator.snapshot.peripherals,
                    lang: lang,
                    isExpanded: expandedDevice,
                    onToggleExpand: {
                        withAnimation(.snappy(duration: 0.22)) {
                            expandedDevice.toggle()
                        }
                    }
                )
            }
        }
    }

    // MARK: - Floating Liquid Glass Dock

    private func floatingCockpitDock(tabs: [CockpitTab], activeTab: CockpitTab, lang: MobileResolvedLanguage) -> some View {
        let minItemWidth: CGFloat = tabs.count >= 4 ? 74 : 84

        return HStack(spacing: 4) {
            ForEach(tabs) { tab in
                let isSelected = tab == activeTab
                Button {
                    withAnimation(.spring(response: 0.28, dampingFraction: 0.82)) {
                        selectedTab = tab
                    }
                } label: {
                    HStack(spacing: 5) {
                        Image(systemName: tab.iconName)
                            .font(.system(size: 13, weight: .semibold))
                        Text(tab.title(lang: lang))
                            .font(.system(size: 12.5, weight: .semibold))
                            .lineLimit(1)
                    }
                    .foregroundStyle(isSelected ? .primary : .secondary)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 9)
                    .frame(minWidth: minItemWidth)
                    .background {
                        if isSelected {
                            Capsule()
                                .fill(Color.primary.opacity(colorScheme == .dark ? 0.16 : 0.10))
                                .matchedGeometryEffect(id: "dockPill", in: dockNamespace)
                        }
                    }
                    .contentShape(Capsule())
                }
                .buttonStyle(.plain)
            }
        }
        .padding(5)
        .baroMobileLiquidGlass(cornerRadius: 26)
        .shadow(color: Color.black.opacity(colorScheme == .dark ? 0.30 : 0.10), radius: 14, x: 0, y: 6)
    }

    private func toastBanner(message: String, tint: Color) -> some View {
        HStack(spacing: 7) {
            Circle()
                .fill(tint)
                .frame(width: 7, height: 7)
            Text(message)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.primary)
                .lineLimit(1)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .baroMobileLiquidGlass(cornerRadius: 18)
        .shadow(color: Color.black.opacity(colorScheme == .dark ? 0.25 : 0.08), radius: 10, x: 0, y: 4)
    }

    private func showToast(_ message: String, tint: Color) {
        toastTask?.cancel()
        withAnimation(.snappy(duration: 0.22)) {
            toastTint = tint
            toastMessage = message
        }
        toastTask = Task {
            try? await Task.sleep(for: .seconds(2.2))
            guard !Task.isCancelled else { return }
            withAnimation(.easeOut(duration: 0.22)) {
                toastMessage = nil
            }
        }
    }

    private func makeExportSnapshotText(lang: MobileResolvedLanguage) -> String {
        MobileSnapshotExporter.formatPlainText(
            spec: coordinator.deviceSpec,
            snapshot: coordinator.snapshot,
            health: coordinator.healthSummary,
            lang: lang
        )
    }
}

private struct ShareSnapshotItem: Identifiable {
    let id = UUID()
    let text: String
}

private struct BaroActivityShareSheet: UIViewControllerRepresentable {
    let text: String

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: [text], applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
