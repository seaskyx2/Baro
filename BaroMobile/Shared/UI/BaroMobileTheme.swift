import SwiftUI

/// 瑞士国际主义 4pt 空间网格与光学字号阶梯常量
public enum BaroMobileLayout {
    public static let pagePaddingCompact: CGFloat = 16
    public static let pagePaddingRegular: CGFloat = 24
    public static let gridGap: CGFloat = 12
    public static let cardPadding: CGFloat = 14
    public static let cardRadius: CGFloat = 18
    public static let iconSlotWidth: CGFloat = 14
    public static let headerHeight: CGFloat = 18
    public static let compactHeroHeight: CGFloat = 30
    public static let compactVisualHeight: CGFloat = 28
    public static let compactFooterHeight: CGFloat = 16
}

public enum BaroMobilePalette {
    public static let pCore = Color.indigo
    public static let eCore = Color.teal
    public static let download = Color(red: 0.20, green: 0.72, blue: 0.96)
    public static let upload = Color(red: 0.62, green: 0.45, blue: 0.98)
    public static let memoryApp = Color(red: 0.24, green: 0.60, blue: 0.98)
    public static let memoryWired = Color(red: 0.96, green: 0.62, blue: 0.18)
    public static let memoryCompressed = Color(red: 0.64, green: 0.48, blue: 0.96)
    public static let storage = Color(red: 0.35, green: 0.76, blue: 0.68)
    public static let batteryHealthy = Color(red: 0.20, green: 0.78, blue: 0.48)
    public static let barometerSeaBlue = Color(red: 0.12, green: 0.48, blue: 0.84)

    public static func healthColor(for level: MobileHealthLevel) -> Color {
        switch level {
        case .calm:
            return Color(red: 0.20, green: 0.78, blue: 0.46)
        case .moderate:
            return Color(red: 1.00, green: 0.62, blue: 0.04)
        case .elevated:
            return Color(red: 1.00, green: 0.27, blue: 0.23)
        }
    }

    public static func thermalColor(for level: MobileThermalLevel) -> Color {
        switch level {
        case .nominal:
            return Color(red: 0.20, green: 0.78, blue: 0.48)
        case .fair:
            return Color(red: 1.00, green: 0.70, blue: 0.15)
        case .serious:
            return Color(red: 1.00, green: 0.48, blue: 0.12)
        case .critical:
            return Color(red: 1.00, green: 0.24, blue: 0.22)
        }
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
        #if compiler(>=6.2)
        if #available(iOS 26.0, macOS 26.0, *) {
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

public struct MobileBentoCardSurface: ViewModifier {
    @Environment(\.colorScheme) private var colorScheme
    var isExpanded: Bool = false

    public func body(content: Content) -> some View {
        let baseFill = colorScheme == .dark
            ? Color.white.opacity(0.068)
            : Color.white.opacity(0.78)
        let topRim = colorScheme == .dark
            ? Color.white.opacity(isExpanded ? 0.28 : 0.18)
            : Color.white.opacity(isExpanded ? 0.95 : 0.85)
        let bottomRim = colorScheme == .dark
            ? Color.white.opacity(isExpanded ? 0.09 : 0.05)
            : Color.black.opacity(isExpanded ? 0.12 : 0.08)

        content
            .padding(BaroMobileLayout.cardPadding)
            .background(
                RoundedRectangle(cornerRadius: BaroMobileLayout.cardRadius, style: .continuous)
                    .fill(baseFill)
            )
            .overlay(
                RoundedRectangle(cornerRadius: BaroMobileLayout.cardRadius, style: .continuous)
                    .strokeBorder(
                        LinearGradient(
                            colors: [topRim, bottomRim],
                            startPoint: .top,
                            endPoint: .bottom
                        ),
                        lineWidth: 0.65
                    )
            )
            .shadow(
                color: colorScheme == .dark ? Color.black.opacity(0.20) : Color.black.opacity(0.05),
                radius: 8,
                x: 0,
                y: 3
            )
    }
}

public extension View {
    func baroMobileLiquidGlass(cornerRadius: CGFloat = 22) -> some View {
        modifier(BaroLiquidGlassContainer(cornerRadius: cornerRadius))
    }

    func mobileBentoCard(isExpanded: Bool = false) -> some View {
        modifier(MobileBentoCardSurface(isExpanded: isExpanded))
    }
}

/// 统一卡片顶栏（固定左侧图标槽宽度，彻底对齐所有卡片标题 X 坐标与垂向中线）
public struct BaroMobileCardHeader<Trailing: View>: View {
    public let icon: String
    public let title: String
    public let iconColor: Color?
    @ViewBuilder public let trailing: () -> Trailing

    public init(
        icon: String,
        title: String,
        iconColor: Color? = nil,
        @ViewBuilder trailing: @escaping () -> Trailing
    ) {
        self.icon = icon
        self.title = title
        self.iconColor = iconColor
        self.trailing = trailing
    }

    public var body: some View {
        HStack(alignment: .center, spacing: 6) {
            Image(systemName: icon)
                .font(.system(size: 11.5, weight: .semibold))
                .foregroundStyle(iconColor.map { AnyShapeStyle($0) } ?? AnyShapeStyle(.secondary))
                .frame(width: BaroMobileLayout.iconSlotWidth, height: 14, alignment: .center)

            Text(title)
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(.secondary)
                .lineLimit(1)
                .minimumScaleFactor(0.9)

            Spacer(minLength: 6)

            trailing()
        }
        .frame(minHeight: BaroMobileLayout.headerHeight)
    }
}

public extension BaroMobileCardHeader where Trailing == EmptyView {
    init(icon: String, title: String, iconColor: Color? = nil) {
        self.init(icon: icon, title: title, iconColor: iconColor) {
            EmptyView()
        }
    }
}

/// 统一状态与能力微胶囊
public struct BaroMobilePill: View {
    public let text: String
    public let foreground: Color
    public let backgroundOpacity: Double
    public let dotColor: Color?
    public let icon: String?

    public init(
        _ text: String,
        foreground: Color = .secondary,
        backgroundOpacity: Double = 0.10,
        dotColor: Color? = nil,
        icon: String? = nil
    ) {
        self.text = text
        self.foreground = foreground
        self.backgroundOpacity = backgroundOpacity
        self.dotColor = dotColor
        self.icon = icon
    }

    public var body: some View {
        HStack(spacing: 4) {
            if let dotColor {
                Circle()
                    .fill(dotColor)
                    .frame(width: 5.5, height: 5.5)
            }
            if let icon {
                Image(systemName: icon)
                    .font(.system(size: 9, weight: .bold))
            }
            Text(text)
                .font(.system(size: 10, weight: .bold).monospacedDigit())
                .lineLimit(1)
        }
        .foregroundStyle(foreground)
        .padding(.horizontal, 7)
        .padding(.vertical, 2.5)
        .background(
            (foreground == .secondary ? Color.primary : foreground).opacity(backgroundOpacity),
            in: Capsule()
        )
    }
}

/// 统一左右键值规格对齐行
public struct BaroMobileKeyValueRow: View {
    public let title: String
    public let value: String
    public let valueColor: Color
    public let dot: Color?

    public init(
        _ title: String,
        _ value: String,
        valueColor: Color = .primary,
        dot: Color? = nil
    ) {
        self.title = title
        self.value = value
        self.valueColor = valueColor
        self.dot = dot
    }

    public var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 8) {
            if let dot {
                Circle()
                    .fill(dot)
                    .frame(width: 6, height: 6)
                    .alignmentGuide(.firstTextBaseline) { d in d[VerticalAlignment.center] + 3.5 }
            }
            Text(title)
                .font(.system(size: 11.5))
                .foregroundStyle(.secondary)
                .lineLimit(1)
            Spacer(minLength: 10)
            Text(value)
                .font(.system(size: 11.5, weight: .semibold).monospacedDigit())
                .foregroundStyle(valueColor)
                .multilineTextAlignment(.trailing)
                .lineLimit(1)
                .minimumScaleFactor(0.85)
        }
    }
}

/// 自研精密玻璃全宽分段控制器，取代原生 UISegmentedControl 的窄屏拥挤排版
public struct BaroMobileSegmentedControl<Item: Hashable & Identifiable>: View {
    public let items: [Item]
    @Binding public var selection: Item
    public let titleProvider: (Item) -> String

    @Environment(\.colorScheme) private var colorScheme
    @Namespace private var pillNamespace

    public init(
        items: [Item],
        selection: Binding<Item>,
        titleProvider: @escaping (Item) -> String
    ) {
        self.items = items
        self._selection = selection
        self.titleProvider = titleProvider
    }

    public var body: some View {
        HStack(spacing: 3) {
            ForEach(items) { item in
                let isSelected = item == selection
                Button {
                    withAnimation(.snappy(duration: 0.22)) {
                        selection = item
                    }
                } label: {
                    Text(titleProvider(item))
                        .font(.system(size: 11.5, weight: isSelected ? .semibold : .medium))
                        .foregroundStyle(isSelected ? .primary : .secondary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .background {
                            if isSelected {
                                RoundedRectangle(cornerRadius: 8, style: .continuous)
                                    .fill(colorScheme == .dark ? Color.white.opacity(0.16) : Color.white.opacity(0.92))
                                    .shadow(color: Color.black.opacity(colorScheme == .dark ? 0.22 : 0.06), radius: 3, x: 0, y: 1)
                                    .matchedGeometryEffect(id: "segActivePill", in: pillNamespace)
                            }
                        }
                        .contentShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(3)
        .frame(height: 32)
        .background(
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(Color.primary.opacity(colorScheme == .dark ? 0.08 : 0.055))
        )
    }
}

/// 统一核心方卡轻触微反馈样式
public struct BaroTileButtonStyle: ButtonStyle {
    public init() {}

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.985 : 1.0)
            .opacity(configuration.isPressed ? 0.94 : 1.0)
            .animation(.easeOut(duration: 0.14), value: configuration.isPressed)
    }
}

/// 动态负载偏转晴雨表矢量表盘，延续 Baro Mac 标志性表盘语言
public struct BarometerDialGlyph: View {
    public let stress: Double
    public let level: MobileHealthLevel

    public init(stress: Double, level: MobileHealthLevel) {
        self.stress = min(1.0, max(0.0, stress))
        self.level = level
    }

    public var body: some View {
        Canvas { context, size in
            let w = size.width
            let h = size.height
            let center = CGPoint(x: w * 0.5, y: h * 0.56)
            let radius = min(w, h) * 0.39

            // 外弧刻度（215° 到 -35° 对应左下到右下顺时针 250°）
            let startAngle = Angle.degrees(145)
            let endAngle = Angle.degrees(395)

            var arcPath = Path()
            arcPath.addArc(
                center: center,
                radius: radius,
                startAngle: startAngle,
                endAngle: endAngle,
                clockwise: false
            )

            let gradient = Gradient(colors: [
                Color(red: 0.24, green: 0.84, blue: 0.96),
                Color(red: 0.22, green: 0.82, blue: 0.50),
                Color(red: 1.00, green: 0.66, blue: 0.20),
                Color(red: 1.00, green: 0.28, blue: 0.24)
            ])
            context.stroke(
                arcPath,
                with: .linearGradient(
                    gradient,
                    startPoint: CGPoint(x: center.x - radius, y: center.y),
                    endPoint: CGPoint(x: center.x + radius, y: center.y)
                ),
                style: StrokeStyle(lineWidth: max(2.5, w * 0.085), lineCap: .round)
            )

            // 动态偏转指针
            let needleDeg = 145.0 + stress * 250.0
            let rad = needleDeg * .pi / 180.0
            let tip = CGPoint(
                x: center.x + cos(rad) * radius * 0.84,
                y: center.y + sin(rad) * radius * 0.84
            )
            let tail = CGPoint(
                x: center.x - cos(rad) * radius * 0.20,
                y: center.y - sin(rad) * radius * 0.20
            )
            var needle = Path()
            needle.move(to: tail)
            needle.addLine(to: tip)
            context.stroke(
                needle,
                with: .color(BaroMobilePalette.healthColor(for: level)),
                style: StrokeStyle(lineWidth: max(1.8, w * 0.065), lineCap: .round)
            )

            let hubR = max(2.2, w * 0.08)
            let hubRect = CGRect(x: center.x - hubR, y: center.y - hubR, width: hubR * 2, height: hubR * 2)
            context.fill(Path(ellipseIn: hubRect), with: .color(.primary))
        }
    }
}
