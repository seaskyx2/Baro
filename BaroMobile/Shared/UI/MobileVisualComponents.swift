import SwiftUI

public struct MobileCircularGaugeView: View {
    public let progress: Double
    public let tint: Color
    public let lineWidth: CGFloat
    public let centerLabel: String
    public var centerFontSize: CGFloat = 12

    public init(
        progress: Double,
        tint: Color,
        lineWidth: CGFloat = 5,
        centerLabel: String,
        centerFontSize: CGFloat = 12
    ) {
        self.progress = min(1.0, max(0.0, progress))
        self.tint = tint
        self.lineWidth = lineWidth
        self.centerLabel = centerLabel
        self.centerFontSize = centerFontSize
    }

    public var body: some View {
        ZStack {
            Circle()
                .stroke(Color.primary.opacity(0.10), lineWidth: lineWidth)

            Circle()
                .trim(from: 0, to: progress)
                .stroke(
                    tint,
                    style: StrokeStyle(lineWidth: lineWidth, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
                .animation(.easeOut(duration: 0.25), value: progress)

            Text(centerLabel)
                .font(.system(size: centerFontSize, weight: .semibold, design: .rounded).monospacedDigit())
                .foregroundStyle(.primary)
                .minimumScaleFactor(0.75)
                .lineLimit(1)
        }
    }
}

public struct MobileThinProgressBar: View {
    public let ratio: Double
    public let tint: Color
    public let height: CGFloat

    public init(ratio: Double, tint: Color, height: CGFloat = 6) {
        self.ratio = min(1.0, max(0.0, ratio))
        self.tint = tint
        self.height = height
    }

    public var body: some View {
        GeometryReader { geo in
            let safeWidth = max(0, geo.size.width)
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color.primary.opacity(0.10))
                Capsule()
                    .fill(tint)
                    .frame(width: min(safeWidth, max(ratio > 0 ? min(height, safeWidth) : 0, safeWidth * ratio)))
                    .animation(.easeOut(duration: 0.25), value: ratio)
            }
        }
        .frame(height: height)
    }
}

public struct MobileMemorySegment: Identifiable {
    public let id: String
    public let ratio: Double
    public let color: Color

    public init(id: String, ratio: Double, color: Color) {
        self.id = id
        self.ratio = max(0, ratio)
        self.color = color
    }
}

public struct MobileSegmentedBarView: View {
    public let segments: [MobileMemorySegment]
    public let height: CGFloat

    public init(segments: [MobileMemorySegment], height: CGFloat = 6.5) {
        self.segments = segments
        self.height = height
    }

    public var body: some View {
        GeometryReader { geo in
            let sumRatio = segments.reduce(0.0) { $0 + $1.ratio }
            let scale = sumRatio > 1.0 ? (1.0 / sumRatio) : 1.0
            let visibleCount = segments.filter { ($0.ratio * scale) > 0.005 }.count
            let gapSum = CGFloat(max(0, visibleCount - 1)) * 1.0
            let usableWidth = max(0, geo.size.width - gapSum)
            ZStack(alignment: .leading) {
                Capsule()
                    .fill(Color.primary.opacity(0.10))
                HStack(spacing: 1) {
                    ForEach(segments) { seg in
                        let segWidth = max(0, usableWidth * min(1.0, seg.ratio * scale))
                        if segWidth > 0.5 {
                            Rectangle()
                                .fill(seg.color)
                                .frame(width: segWidth)
                        }
                    }
                }
                .clipShape(Capsule())
                .animation(.easeOut(duration: 0.25), value: segments.map(\.ratio))
            }
        }
        .frame(height: height)
    }
}

/// 支持手指滑动与 iPad 触控板悬停查值的平滑波形微图
public struct TouchSparklineView: View {
    public let values: [Double]
    public let lineColor: Color
    public let fixedMax: Double?
    public let autoScaleBaseline: Bool
    public let valueFormatter: ((Double) -> String)?

    @State private var inspectLocationX: CGFloat?

    public init(
        values: [Double],
        lineColor: Color,
        fixedMax: Double? = nil,
        autoScaleBaseline: Bool = false,
        valueFormatter: ((Double) -> String)? = nil
    ) {
        self.values = values
        self.lineColor = lineColor
        self.fixedMax = fixedMax
        self.autoScaleBaseline = autoScaleBaseline
        self.valueFormatter = valueFormatter
    }

    public var body: some View {
        GeometryReader { geo in
            let size = geo.size
            let samples = normalizedSamples
            let inspectIndex = computeInspectIndex(width: size.width, count: samples.count)

            ZStack(alignment: .topLeading) {
                Canvas { context, canvasSize in
                    guard samples.count >= 2 else { return }

                    let sampleMin = samples.min() ?? 0.0
                    let sampleMax = samples.max() ?? 1.0
                    let minVal: Double
                    let maxVal: Double
                    if let fixedMax {
                        minVal = 0.0
                        maxVal = max(fixedMax, 0.0001)
                    } else if autoScaleBaseline {
                        let rawSpan = max(0.0, sampleMax - sampleMin)
                        let effectiveSpan = max(rawSpan, 0.5)
                        let pad = effectiveSpan * 0.15
                        let center = (sampleMin + sampleMax) * 0.5
                        minVal = center - effectiveSpan * 0.5 - pad
                        maxVal = center + effectiveSpan * 0.5 + pad
                    } else {
                        minVal = min(0.0, sampleMin)
                        maxVal = max(sampleMax, 0.0001)
                    }
                    let range = max(maxVal - minVal, 0.0001)

                    var points: [CGPoint] = []
                    points.reserveCapacity(samples.count)
                    let stepX = canvasSize.width / CGFloat(samples.count - 1)

                    for (index, val) in samples.enumerated() {
                        let x = CGFloat(index) * stepX
                        let ratio = min(1.0, max(0.0, (val - minVal) / range))
                        let y = canvasSize.height - (CGFloat(ratio) * (canvasSize.height - 4)) - 2
                        points.append(CGPoint(x: x, y: y))
                    }

                    var linePath = Path()
                    linePath.move(to: points[0])
                    for i in 1..<points.count {
                        let prev = points[i - 1]
                        let curr = points[i]
                        let midX = (prev.x + curr.x) * 0.5
                        linePath.addCurve(
                            to: curr,
                            control1: CGPoint(x: midX, y: prev.y),
                            control2: CGPoint(x: midX, y: curr.y)
                        )
                    }

                    var areaPath = linePath
                    areaPath.addLine(to: CGPoint(x: points.last!.x, y: canvasSize.height))
                    areaPath.addLine(to: CGPoint(x: points.first!.x, y: canvasSize.height))
                    areaPath.closeSubpath()

                    let gradient = Gradient(colors: [
                        lineColor.opacity(0.28),
                        lineColor.opacity(0.02)
                    ])
                    context.fill(
                        areaPath,
                        with: .linearGradient(
                            gradient,
                            startPoint: CGPoint(x: 0, y: 0),
                            endPoint: CGPoint(x: 0, y: canvasSize.height)
                        )
                    )

                    context.stroke(
                        linePath,
                        with: .color(lineColor),
                        style: StrokeStyle(lineWidth: 1.7, lineCap: .round, lineJoin: .round)
                    )

                    if let idx = inspectIndex, idx < points.count {
                        let pt = points[idx]
                        var cursor = Path()
                        cursor.move(to: CGPoint(x: pt.x, y: 0))
                        cursor.addLine(to: CGPoint(x: pt.x, y: canvasSize.height))
                        context.stroke(
                            cursor,
                            with: .color(Color.primary.opacity(0.35)),
                            style: StrokeStyle(lineWidth: 0.8, dash: [2, 2])
                        )

                        let dotRect = CGRect(x: pt.x - 3.2, y: pt.y - 3.2, width: 6.4, height: 6.4)
                        context.fill(Path(ellipseIn: dotRect), with: .color(lineColor))
                        context.stroke(Path(ellipseIn: dotRect), with: .color(.white.opacity(0.95)), lineWidth: 1.1)
                    }
                }

                if let idx = inspectIndex, idx < samples.count, let formatter = valueFormatter {
                    Text(formatter(samples[idx]))
                        .font(.system(size: 10, weight: .semibold).monospacedDigit())
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(.ultraThinMaterial, in: Capsule())
                        .overlay(Capsule().strokeBorder(Color.primary.opacity(0.14), lineWidth: 0.5))
                        .offset(x: tooltipOffsetX(idx: idx, count: samples.count, totalWidth: size.width), y: 0)
                }
            }
            .contentShape(Rectangle())
            .onContinuousHover { phase in
                switch phase {
                case .active(let location):
                    inspectLocationX = location.x
                case .ended:
                    inspectLocationX = nil
                }
            }
            .gesture(
                DragGesture(minimumDistance: 6)
                    .onChanged { value in
                        inspectLocationX = value.location.x
                    }
                    .onEnded { _ in
                        inspectLocationX = nil
                    }
            )
        }
    }

    private var normalizedSamples: [Double] {
        if values.count >= 2 { return values }
        if let first = values.first { return [first, first] }
        return [0, 0]
    }

    private func computeInspectIndex(width: CGFloat, count: Int) -> Int? {
        guard let x = inspectLocationX, width > 0, count >= 2 else { return nil }
        let ratio = min(1.0, max(0.0, x / width))
        return Int((ratio * CGFloat(count - 1)).rounded())
    }

    private func tooltipOffsetX(idx: Int, count: Int, totalWidth: CGFloat) -> CGFloat {
        guard count > 1 else { return 0 }
        let ratio = CGFloat(idx) / CGFloat(count - 1)
        let rawX = ratio * totalWidth - 24
        return min(max(0, rawX), max(0, totalWidth - 56))
    }
}
