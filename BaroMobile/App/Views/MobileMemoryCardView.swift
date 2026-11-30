import SwiftUI

public struct MobileMemoryCardView: View {
    public let memory: MobileMemorySnapshot
    public let history: [Double]
    public let lang: MobileResolvedLanguage
    public let isExpanded: Bool
    public let showsExpandToggle: Bool
    public let onToggleExpand: () -> Void

    public init(
        memory: MobileMemorySnapshot,
        history: [Double],
        lang: MobileResolvedLanguage,
        isExpanded: Bool,
        showsExpandToggle: Bool = true,
        onToggleExpand: @escaping () -> Void
    ) {
        self.memory = memory
        self.history = history
        self.lang = lang
        self.isExpanded = isExpanded
        self.showsExpandToggle = showsExpandToggle
        self.onToggleExpand = onToggleExpand
    }

    public var body: some View {
        let total = max(1.0, Double(memory.totalBytes))
        let segments = [
            MobileMemorySegment(id: "app", ratio: Double(memory.appBytes) / total, color: BaroMobilePalette.memoryApp),
            MobileMemorySegment(id: "wired", ratio: Double(memory.wiredBytes) / total, color: BaroMobilePalette.memoryWired),
            MobileMemorySegment(id: "compressed", ratio: Double(memory.compressedBytes) / total, color: BaroMobilePalette.memoryCompressed)
        ]

        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Label(MobileL10n.t("统一内存", "Memory", lang: lang), systemImage: "memorychip")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Text(MobileByteFormatter.memorySize(memory.usedBytes))
                    .font(.system(size: 23, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(pressureColor)
            }

            TouchSparklineView(
                values: history,
                lineColor: BaroMobilePalette.memoryApp,
                fixedMax: 100,
                valueFormatter: { String(format: "%.0f%%", $0) }
            )
            .frame(height: 40)

            MobileSegmentedBarView(segments: segments, height: 6.5)

            HStack {
                Text(MobileL10n.t(
                    "活跃 \(MobileByteFormatter.memorySize(memory.appBytes)) · 压缩 \(MobileByteFormatter.memorySize(memory.compressedBytes))",
                    "App \(MobileByteFormatter.memorySize(memory.appBytes)) · Comp \(MobileByteFormatter.memorySize(memory.compressedBytes))",
                    lang: lang
                ))
                .font(.system(size: 11, weight: .medium).monospacedDigit())
                .foregroundStyle(.secondary)
                .lineLimit(1)
                Spacer()
            }

            HStack {
                Text(MobileL10n.t("压力: ", "Pressure: ", lang: lang) + MobileL10n.pressureDisplayName(memory.pressure, lang: lang))
                    .font(.system(size: 11, weight: .medium))
                    .foregroundStyle(memory.pressure == .normal ? AnyShapeStyle(.secondary) : AnyShapeStyle(pressureColor))
                Spacer()
                Text(MobileL10n.t("共 ", "of ", lang: lang) + MobileByteFormatter.memorySize(memory.totalBytes))
                    .font(.system(size: 11, weight: .medium).monospacedDigit())
                    .foregroundStyle(.secondary)
                if showsExpandToggle {
                    Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.secondary)
                }
            }

            if isExpanded {
                Divider().opacity(0.35)
                memoryDetailsDrawer
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .mobileBentoCard(isExpanded: isExpanded)
        .contentShape(Rectangle())
        .onTapGesture {
            if showsExpandToggle {
                onToggleExpand()
            }
        }
    }

    private var pressureColor: Color {
        switch memory.pressure {
        case .normal: return .primary
        case .warning: return BaroMobilePalette.healthColor(for: .moderate)
        case .critical: return BaroMobilePalette.healthColor(for: .elevated)
        }
    }

    private var memoryDetailsDrawer: some View {
        VStack(spacing: 5) {
            detailRow(dot: BaroMobilePalette.memoryApp, title: MobileL10n.t("App 内存", "App Memory", lang: lang), value: MobileByteFormatter.memorySize(memory.appBytes))
            detailRow(dot: BaroMobilePalette.memoryWired, title: MobileL10n.t("联动内存", "Wired", lang: lang), value: MobileByteFormatter.memorySize(memory.wiredBytes))
            detailRow(dot: BaroMobilePalette.memoryCompressed, title: MobileL10n.t("已压缩", "Compressed", lang: lang), value: MobileByteFormatter.memorySize(memory.compressedBytes))
            detailRow(dot: Color.secondary.opacity(0.5), title: MobileL10n.t("已缓存文件", "Cached Files", lang: lang), value: MobileByteFormatter.memorySize(memory.cachedFilesBytes))
            detailRow(dot: Color.primary.opacity(0.2), title: MobileL10n.t("系统空闲", "Free", lang: lang), value: MobileByteFormatter.memorySize(memory.freeBytes))
            if memory.appAvailableBytes > 0 {
                detailRow(
                    dot: BaroMobilePalette.batteryHealthy,
                    title: MobileL10n.t("当前应用可用预算", "App Available Budget", lang: lang),
                    value: MobileByteFormatter.memorySize(memory.appAvailableBytes)
                )
            }
        }
        .padding(.top, 2)
    }

    private func detailRow(dot: Color, title: String, value: String) -> some View {
        HStack(spacing: 7) {
            Circle()
                .fill(dot)
                .frame(width: 6.5, height: 6.5)
            Text(title)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(.secondary)
            Spacer()
            Text(value)
                .font(.system(size: 11.5, weight: .semibold).monospacedDigit())
                .foregroundStyle(.primary)
        }
    }
}
