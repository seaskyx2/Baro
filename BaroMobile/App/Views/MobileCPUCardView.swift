import SwiftUI

public struct MobileCPUCardView: View {
    public let cpu: MobileCPUSnapshot
    public let history: [Double]
    public let lang: MobileResolvedLanguage
    public let isExpanded: Bool
    public let showsExpandToggle: Bool
    public let onToggleExpand: () -> Void

    public init(
        cpu: MobileCPUSnapshot,
        history: [Double],
        lang: MobileResolvedLanguage,
        isExpanded: Bool,
        showsExpandToggle: Bool = true,
        onToggleExpand: @escaping () -> Void
    ) {
        self.cpu = cpu
        self.history = history
        self.lang = lang
        self.isExpanded = isExpanded
        self.showsExpandToggle = showsExpandToggle
        self.onToggleExpand = onToggleExpand
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Label("CPU", systemImage: "cpu")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Text(String(format: "%.1f%%", cpu.totalUsagePercent))
                    .font(.system(size: 23, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(BaroMobilePalette.usageColor(percent: cpu.totalUsagePercent))
            }

            TouchSparklineView(
                values: history,
                lineColor: BaroMobilePalette.pCore,
                fixedMax: 100,
                valueFormatter: { String(format: "%.0f%%", $0) }
            )
            .frame(height: 40)

            VStack(spacing: 6) {
                if cpu.pCoreCount > 0 && cpu.eCoreCount > 0 && !cpu.isTaskFallback {
                    clusterBarRow(
                        label: MobileL10n.t("P 核 ×\(cpu.pCoreCount)", "P ×\(cpu.pCoreCount)", lang: lang),
                        percent: cpu.pCoreUsagePercent,
                        tint: BaroMobilePalette.pCore
                    )
                    clusterBarRow(
                        label: MobileL10n.t("E 核 ×\(cpu.eCoreCount)", "E ×\(cpu.eCoreCount)", lang: lang),
                        percent: cpu.eCoreUsagePercent,
                        tint: BaroMobilePalette.eCore
                    )
                } else {
                    clusterBarRow(
                        label: MobileL10n.t("用户态", "User", lang: lang),
                        percent: cpu.userPercent,
                        tint: BaroMobilePalette.pCore
                    )
                    clusterBarRow(
                        label: MobileL10n.t("内核态", "System", lang: lang),
                        percent: cpu.systemPercent,
                        tint: BaroMobilePalette.eCore
                    )
                }
            }

            if cpu.isTaskFallback {
                Text(MobileL10n.t("沙盒策略下显示当前应用 CPU 占比", "Showing app-level CPU under iOS sandbox", lang: lang))
                    .font(.system(size: 10.5))
                    .foregroundStyle(.secondary)
            } else if showsExpandToggle && !cpu.perCoreLoads.isEmpty {
                HStack {
                    Text(MobileL10n.t("点击查看全部 \(cpu.totalCoreCount) 核负载", "Tap for all \(cpu.totalCoreCount) cores", lang: lang))
                        .font(.system(size: 10.5, weight: .medium))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(.secondary)
                }
            }

            if isExpanded && !cpu.perCoreLoads.isEmpty {
                Divider().opacity(0.35)
                perCoreDrawer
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

    private func clusterBarRow(label: String, percent: Double, tint: Color) -> some View {
        HStack(spacing: 8) {
            Text(label)
                .font(.system(size: 11.5, weight: .medium).monospacedDigit())
                .foregroundStyle(.secondary)
                .frame(width: 60, alignment: .leading)

            MobileThinProgressBar(ratio: percent / 100.0, tint: tint, height: 5.5)

            Text("\(Int(percent.rounded()))%")
                .font(.system(size: 11.5, weight: .semibold).monospacedDigit())
                .foregroundStyle(.primary)
                .frame(width: 36, alignment: .trailing)
        }
    }

    private var perCoreDrawer: some View {
        let coreCount = cpu.perCoreLoads.count
        let barSpacing: CGFloat = coreCount > 12 ? 3 : 5

        return VStack(alignment: .leading, spacing: 8) {
            Text(MobileL10n.t("全核心实时负载（\(cpu.totalCoreCount) 核）", "Per-Core Load (\(cpu.totalCoreCount) cores)", lang: lang))
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.secondary)

            HStack(alignment: .bottom, spacing: barSpacing) {
                ForEach(cpu.perCoreLoads) { core in
                    let barColor = core.kind == .performance ? BaroMobilePalette.pCore : BaroMobilePalette.eCore
                    VStack(spacing: 3) {
                        ZStack(alignment: .bottom) {
                            RoundedRectangle(cornerRadius: 3, style: .continuous)
                                .fill(Color.primary.opacity(0.09))
                                .frame(height: 36)
                            RoundedRectangle(cornerRadius: 3, style: .continuous)
                                .fill(barColor)
                                .frame(height: max(3, 36 * min(1.0, core.usagePercent / 100.0)))
                                .animation(.easeOut(duration: 0.25), value: core.usagePercent)
                        }
                        Text(core.kind == .performance ? "P" : (core.kind == .efficiency ? "E" : "\(core.id)"))
                            .font(.system(size: 9.5, weight: .medium))
                            .foregroundStyle(.secondary)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
        }
        .padding(.top, 2)
    }
}
