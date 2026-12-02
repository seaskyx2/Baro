import BaroCore
import SwiftUI

/// macOS 面板 4pt 空间网格与卡片对齐常量
public enum BaroLayout {
    public static let panelWidth: CGFloat = 388
    public static let outerPadding: CGFloat = 12
    public static let gridGap: CGFloat = 8
    public static let cardPadding: CGFloat = 11
    public static let cardRadius: CGFloat = 14
    public static let iconSlotWidth: CGFloat = 13
}

public enum BaroPalette {
    public static let pCore = Color.indigo
    public static let eCore = Color.teal
    public static let download = Color(red: 0.20, green: 0.72, blue: 0.96)
    public static let upload = Color(red: 0.62, green: 0.45, blue: 0.98)
    public static let power = Color.orange
    public static let memoryApp = Color(red: 0.24, green: 0.60, blue: 0.98)
    public static let memoryWired = Color(red: 0.96, green: 0.62, blue: 0.18)
    public static let memoryCompressed = Color(red: 0.64, green: 0.48, blue: 0.96)
    public static let disk = Color(red: 0.35, green: 0.76, blue: 0.68)
    public static let batteryHealthy = Color(red: 0.20, green: 0.78, blue: 0.48)

    public static func healthColor(for level: HealthLevel) -> Color {
        switch level {
        case .calm:
            return Color(red: 0.20, green: 0.78, blue: 0.46)
        case .moderate:
            return Color(red: 1.00, green: 0.62, blue: 0.04)
        case .elevated:
            return Color(red: 1.00, green: 0.27, blue: 0.23)
        }
    }

    public static func thermalColor(celsius: Double) -> Color {
        if celsius >= 88 { return Color(red: 1.00, green: 0.27, blue: 0.23) }
        if celsius >= 72 { return Color(red: 1.00, green: 0.62, blue: 0.04) }
        return .primary
    }

    public static func usageColor(percent: Double) -> Color {
        if percent >= 85 { return Color(red: 1.00, green: 0.27, blue: 0.23) }
        if percent >= 60 { return Color(red: 1.00, green: 0.62, blue: 0.04) }
        return .primary
    }
}

public struct BaroLiquidGlassContainer: ViewModifier {
    let cornerRadius: CGFloat

    public init(cornerRadius: CGFloat = 22) {
        self.cornerRadius = cornerRadius
    }

    public func body(content: Content) -> some View {
        #if compiler(>=6.2) && canImport(FoundationModels)
        if #available(macOS 26.0, *) {
            content
                .glassEffect(.regular, in: .rect(cornerRadius: cornerRadius))
        } else {
            fallbackGlass(content)
        }
        #else
        fallbackGlass(content)
        #endif
    }

    private func fallbackGlass(_ content: Content) -> some View {
        content
            .background(
                .ultraThinMaterial,
                in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            )
            .overlay(
                RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                    .strokeBorder(Color.white.opacity(0.18), lineWidth: 0.6)
            )
    }
}

public struct BentoCardSurface: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme
    var isExpanded: Bool = false

    public func body(content: Content) -> some View {
        let baseOpacity = colorScheme == .dark ? 0.068 : 0.048
        let topRim = colorScheme == .dark
            ? Color.white.opacity(isExpanded ? 0.26 : 0.16)
            : Color.white.opacity(isExpanded ? 0.85 : 0.65)
        let bottomRim = colorScheme == .dark
            ? Color.white.opacity(isExpanded ? 0.10 : 0.05)
            : Color.black.opacity(isExpanded ? 0.12 : 0.07)

        content
            .padding(BaroLayout.cardPadding)
            .background(
                RoundedRectangle(cornerRadius: BaroLayout.cardRadius, style: .continuous)
                    .fill(Color.primary.opacity(baseOpacity))
            )
            .overlay(
                RoundedRectangle(cornerRadius: BaroLayout.cardRadius, style: .continuous)
                    .strokeBorder(
                        LinearGradient(
                            colors: [topRim, bottomRim],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 0.6
                    )
            )
    }
}

public extension View {
    func baroLiquidGlass(cornerRadius: CGFloat = 22) -> some View {
        modifier(BaroLiquidGlassContainer(cornerRadius: cornerRadius))
    }

    func bentoCard(isExpanded: Bool = false) -> some View {
        modifier(BentoCardSurface(isExpanded: isExpanded))
    }
}

/// macOS 卡片统一顶栏（固定 13pt 左侧图标槽，确保上下左右卡片标题对齐）
public struct BaroCardHeader<Trailing: View>: View {
    public let icon: String
    public let title: String
    @ViewBuilder public let trailing: () -> Trailing

    public init(
        icon: String,
        title: String,
        @ViewBuilder trailing: @escaping () -> Trailing
    ) {
        self.icon = icon
        self.title = title
        self.trailing = trailing
    }

    public var body: some View {
        HStack(alignment: .center, spacing: 5) {
            Image(systemName: icon)
                .font(.system(size: 10.5, weight: .semibold))
                .foregroundStyle(.secondary)
                .frame(width: BaroLayout.iconSlotWidth, height: 13, alignment: .center)

            Text(title)
                .font(.system(size: 11, weight: .semibold))
                .foregroundStyle(.secondary)
                .lineLimit(1)

            Spacer(minLength: 4)

            trailing()
                .layoutPriority(1)
        }
        .frame(minHeight: 18)
    }
}

public extension BaroCardHeader where Trailing == EmptyView {
    init(icon: String, title: String) {
        self.init(icon: icon, title: title) {
            EmptyView()
        }
    }
}

/// macOS 统一微胶囊徽标
public struct BaroMicroPill: View {
    public let text: String
    public let foreground: Color
    public let backgroundOpacity: Double

    public init(
        _ text: String,
        foreground: Color = .secondary,
        backgroundOpacity: Double = 0.08
    ) {
        self.text = text
        self.foreground = foreground
        self.backgroundOpacity = backgroundOpacity
    }

    public var body: some View {
        Text(text)
            .font(.system(size: 9.5, weight: .semibold).monospacedDigit())
            .foregroundStyle(foreground)
            .lineLimit(1)
            .padding(.horizontal, 6)
            .padding(.vertical, 2)
            .background(
                (foreground == .secondary ? Color.primary : foreground).opacity(backgroundOpacity),
                in: Capsule()
            )
    }
}

/// 驱动 macOS 弹出面板同步当前所在屏幕的最大可用高度
@MainActor
public final class BaroPanelLayoutState: ObservableObject {
    @Published public var maxContentHeight: CGFloat

    public init(maxContentHeight: CGFloat = 780) {
        self.maxContentHeight = maxContentHeight
    }
}

/// 强制同行双列卡片等宽且 0pt 误差像素级等高对齐的自定义 SwiftUI Layout
public struct BaroEqualHeightTwoColumnRow: Layout {
    public var spacing: CGFloat
    public var equalizeHeights: Bool

    public init(spacing: CGFloat = BaroLayout.gridGap, equalizeHeights: Bool = true) {
        self.spacing = spacing
        self.equalizeHeights = equalizeHeights
    }

    public func sizeThatFits(
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache: inout ()
    ) -> CGSize {
        guard !subviews.isEmpty else { return .zero }
        let fallbackWidth = BaroLayout.panelWidth - BaroLayout.outerPadding * 2
        let proposedW = proposal.width
        let totalWidth = (proposedW != nil && proposedW!.isFinite && proposedW! > 0) ? proposedW! : fallbackWidth
        let colWidth = max(0, (totalWidth - spacing) / 2.0)

        var totalHeight: CGFloat = 0
        var rowIndex = 0
        var i = 0
        while i < subviews.count {
            if rowIndex > 0 {
                totalHeight += spacing
            }
            if i + 1 < subviews.count {
                let h1 = subviews[i].sizeThatFits(ProposedViewSize(width: colWidth, height: nil)).height
                let h2 = subviews[i + 1].sizeThatFits(ProposedViewSize(width: colWidth, height: nil)).height
                totalHeight += max(h1.isFinite ? h1 : 0, h2.isFinite ? h2 : 0)
                i += 2
            } else {
                let singleWidth = subviews.count == 1 ? totalWidth : colWidth
                let h = subviews[i].sizeThatFits(ProposedViewSize(width: singleWidth, height: nil)).height
                totalHeight += h.isFinite ? h : 0
                i += 1
            }
            rowIndex += 1
        }
        return CGSize(width: totalWidth, height: totalHeight)
    }

    public func placeSubviews(
        in bounds: CGRect,
        proposal: ProposedViewSize,
        subviews: Subviews,
        cache: inout ()
    ) {
        guard !subviews.isEmpty else { return }
        let colWidth = max(0, (bounds.width - spacing) / 2.0)
        var currentY = bounds.minY
        var i = 0

        while i < subviews.count {
            if i + 1 < subviews.count {
                let h1 = subviews[i].sizeThatFits(ProposedViewSize(width: colWidth, height: nil)).height
                let h2 = subviews[i + 1].sizeThatFits(ProposedViewSize(width: colWidth, height: nil)).height
                let rowHeight = max(h1.isFinite ? h1 : 0, h2.isFinite ? h2 : 0)
                let boundedHeight: CGFloat? = (equalizeHeights && rowHeight.isFinite && rowHeight > 0) ? rowHeight : nil
                let childProposal = ProposedViewSize(width: colWidth, height: boundedHeight)

                subviews[i].place(
                    at: CGPoint(x: bounds.minX, y: currentY),
                    anchor: .topLeading,
                    proposal: childProposal
                )
                subviews[i + 1].place(
                    at: CGPoint(x: bounds.minX + colWidth + spacing, y: currentY),
                    anchor: .topLeading,
                    proposal: childProposal
                )
                currentY += rowHeight + spacing
                i += 2
            } else {
                let singleWidth = subviews.count == 1 ? bounds.width : colWidth
                let h = subviews[i].sizeThatFits(ProposedViewSize(width: singleWidth, height: nil)).height
                let safeH = h.isFinite ? h : 0
                let childProposal = ProposedViewSize(width: singleWidth, height: safeH > 0 ? safeH : nil)
                subviews[i].place(
                    at: CGPoint(x: bounds.minX, y: currentY),
                    anchor: .topLeading,
                    proposal: childProposal
                )
                currentY += safeH + spacing
                i += 1
            }
        }
    }
}
