import SwiftUI

public struct MobileStorageCardView: View {
    public let storage: MobileStorageSnapshot
    public let lang: MobileResolvedLanguage
    public let isExpanded: Bool
    public let showsExpandToggle: Bool
    public let onToggleExpand: () -> Void

    public init(
        storage: MobileStorageSnapshot,
        lang: MobileResolvedLanguage,
        isExpanded: Bool,
        showsExpandToggle: Bool = true,
        onToggleExpand: @escaping () -> Void
    ) {
        self.storage = storage
        self.lang = lang
        self.isExpanded = isExpanded
        self.showsExpandToggle = showsExpandToggle
        self.onToggleExpand = onToggleExpand
    }

    public var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Label(MobileL10n.t("本机存储", "Storage", lang: lang), systemImage: "internaldrive")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                if storage.totalBytes > 0 {
                    Text(MobileL10n.t(
                        "余 \(MobileByteFormatter.storageSize(storage.importantAvailableBytes))",
                        "\(MobileByteFormatter.storageSize(storage.importantAvailableBytes)) Free",
                        lang: lang
                    ))
                    .font(.system(size: 16, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(accentColor)
                } else {
                    Text("--")
                        .font(.system(size: 16, weight: .bold, design: .rounded))
                        .foregroundStyle(.secondary)
                }
            }

            if storage.totalBytes > 0 {
                MobileThinProgressBar(
                    ratio: storage.usedPercent / 100.0,
                    tint: barTint,
                    height: 7
                )

                HStack {
                    Text(MobileL10n.t("已用 ", "Used ", lang: lang) + MobileByteFormatter.storageSize(storage.usedBytes))
                    Spacer()
                    Text("\(MobileByteFormatter.storageSize(storage.totalBytes)) (\(Int(storage.usedPercent.rounded()))%)")
                    if showsExpandToggle {
                        Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                            .font(.system(size: 10, weight: .semibold))
                    }
                }
                .font(.system(size: 11, weight: .medium).monospacedDigit())
                .foregroundStyle(.secondary)
            } else {
                Text(MobileL10n.t("正在读取存储信息…", "Reading storage metrics…", lang: lang))
                    .font(.system(size: 11.5))
                    .foregroundStyle(.secondary)
            }

            if isExpanded && storage.totalBytes > 0 {
                Divider().opacity(0.35)
                VStack(spacing: 5) {
                    row(
                        title: MobileL10n.t("重要用途可用（对齐系统设置）", "Important Available", lang: lang),
                        value: MobileByteFormatter.storageSize(storage.importantAvailableBytes),
                        color: accentColor
                    )
                    row(
                        title: MobileL10n.t("立即可用空间", "Immediate Available", lang: lang),
                        value: MobileByteFormatter.storageSize(storage.availableBytes)
                    )
                    if storage.purgeableBytes >= 50_000_000 {
                        row(
                            title: MobileL10n.t("系统可清理缓存估算", "Purgeable Cache", lang: lang),
                            value: MobileByteFormatter.storageSize(storage.purgeableBytes),
                            color: .secondary
                        )
                    }
                    row(
                        title: MobileL10n.t("总容量", "Total Capacity", lang: lang),
                        value: MobileByteFormatter.storageSize(storage.totalBytes)
                    )
                }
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

    private func row(title: String, value: String, color: Color = .primary) -> some View {
        HStack {
            Text(title)
                .font(.system(size: 11.5))
                .foregroundStyle(.secondary)
            Spacer()
            Text(value)
                .font(.system(size: 11.5, weight: .semibold).monospacedDigit())
                .foregroundStyle(color)
        }
    }
}
