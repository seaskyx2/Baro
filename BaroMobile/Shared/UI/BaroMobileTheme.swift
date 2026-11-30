import SwiftUI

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
            ? Color.white.opacity(0.065)
            : Color.white.opacity(0.76)
        let borderOpacity = colorScheme == .dark
            ? (isExpanded ? 0.24 : 0.13)
            : (isExpanded ? 0.18 : 0.10)

        content
            .padding(14)
            .background(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .fill(baseFill)
            )
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .strokeBorder(Color.primary.opacity(borderOpacity), lineWidth: 0.6)
            )
            .shadow(
                color: colorScheme == .dark ? Color.black.opacity(0.18) : Color.black.opacity(0.05),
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
