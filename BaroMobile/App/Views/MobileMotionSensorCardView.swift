import SwiftUI
import UIKit

public struct MobileMotionSensorCardView: View {
    private enum SensorInstrumentMode: String, CaseIterable, Identifiable {
        case level
        case seismometer
        case compass

        var id: String { rawValue }

        func title(lang: MobileResolvedLanguage) -> String {
            switch self {
            case .level: return MobileL10n.t("水平仪", "Level", lang: lang)
            case .seismometer: return MobileL10n.t("地震仪", "Seismic", lang: lang)
            case .compass: return MobileL10n.t("罗盘", "Compass", lang: lang)
            }
        }
    }

    @ObservedObject public var motionStream: MobileMotionStream
    public let magneticHistory: [Double]
    public let lang: MobileResolvedLanguage
    public let onResetPeak: () -> Void

    @State private var mode: SensorInstrumentMode = .level
    @State private var wasLevelAligned = false

    public init(
        motionStream: MobileMotionStream,
        magneticHistory: [Double],
        lang: MobileResolvedLanguage,
        onResetPeak: @escaping () -> Void = {}
    ) {
        self.motionStream = motionStream
        self.magneticHistory = magneticHistory
        self.lang = lang
        self.onResetPeak = onResetPeak
    }

    public var body: some View {
        let motion = motionStream.snapshot
        let isStrongMagnetic = motion.magneticFieldMicroTesla >= 100.0
        let isLevel = motion.isAvailable && abs(motion.pitchDegrees) <= 0.8 && abs(motion.rollDegrees) <= 0.8

        VStack(alignment: .leading, spacing: 12) {
            BaroMobileCardHeader(icon: "gyroscope", title: MobileL10n.t("精密传感台", "Precision IMU", lang: lang)) {
                headerStatusBadge(motion: motion, isLevel: isLevel)
            }

            if motion.isAvailable {
                BaroMobileSegmentedControl(
                    items: SensorInstrumentMode.allCases,
                    selection: $mode,
                    titleProvider: { $0.title(lang: lang) }
                )

                Group {
                    switch mode {
                    case .level:
                        levelInstrumentBody(motion: motion, isLevel: isLevel)
                    case .seismometer:
                        seismometerInstrumentBody(motion: motion)
                    case .compass:
                        compassInstrumentBody(motion: motion)
                    }
                }
                .frame(height: 118, alignment: .center)

                Divider().opacity(0.28)

                // 地磁强度读数 + 历史波形
                VStack(alignment: .leading, spacing: 6) {
                    HStack(alignment: .firstTextBaseline, spacing: 6) {
                        Text(MobileL10n.t("周边磁场强度", "Magnetic Field", lang: lang))
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(.secondary)
                        Spacer()
                        if isStrongMagnetic {
                            BaroMobilePill(
                                MobileL10n.t("强磁源", "Strong", lang: lang),
                                foreground: BaroMobilePalette.healthColor(for: .moderate),
                                backgroundOpacity: 0.14
                            )
                        }
                        Text(String(format: "%.1f µT", motion.magneticFieldMicroTesla))
                            .font(.system(size: 16, weight: .bold, design: .rounded).monospacedDigit())
                            .foregroundStyle(isStrongMagnetic ? BaroMobilePalette.healthColor(for: .moderate) : .primary)
                    }

                    TouchSparklineView(
                        values: magneticHistory,
                        lineColor: BaroMobilePalette.upload,
                        fixedMax: nil,
                        valueFormatter: { String(format: "%.1f µT", $0) }
                    )
                    .frame(height: 30)
                }
            } else if motion.isHardwareAvailable {
                HStack(spacing: 8) {
                    ProgressView()
                        .controlSize(.small)
                    Text(MobileL10n.t("正在唤醒 30Hz IMU 传感器…", "Waking 30Hz IMU sensor…", lang: lang))
                        .font(.system(size: 12))
                        .foregroundStyle(.secondary)
                }
                .padding(.vertical, 8)
            } else {
                Text(MobileL10n.t("模拟器无实体 IMU 传感器，请在真机上查看 30Hz 水平仪与磁场实时读数。", "Physical IMU sensors are unavailable on simulator. Run on a real device for live 30Hz level and magnetometer readings.", lang: lang))
                    .font(.system(size: 12))
                    .foregroundStyle(.secondary)
                    .padding(.vertical, 8)
            }
        }
        .mobileBentoCard()
        .onChange(of: mode) { _, _ in
            wasLevelAligned = false
        }
        .onChange(of: isLevel) { _, nowLevel in
            if mode == .level && nowLevel && !wasLevelAligned {
                let generator = UIImpactFeedbackGenerator(style: .light)
                generator.impactOccurred()
            }
            wasLevelAligned = nowLevel
        }
    }

    @ViewBuilder
    private func headerStatusBadge(motion: MobileMotionSensorSnapshot, isLevel: Bool) -> some View {
        if !motion.isAvailable {
            BaroMobilePill(MobileL10n.t("硬件休眠", "Idle", lang: lang))
        } else {
            switch mode {
            case .level:
                BaroMobilePill(
                    isLevel ? MobileL10n.t("已水平", "Aligned", lang: lang) : "30Hz",
                    foreground: isLevel ? BaroMobilePalette.batteryHealthy : .secondary,
                    backgroundOpacity: isLevel ? 0.14 : 0.08,
                    dotColor: isLevel ? BaroMobilePalette.batteryHealthy : nil
                )
            case .seismometer:
                let alert = motion.peakVibrationG >= 0.25
                BaroMobilePill(
                    String(format: "Peak %.3fg", motion.peakVibrationG),
                    foreground: alert ? BaroMobilePalette.healthColor(for: .moderate) : .secondary,
                    backgroundOpacity: alert ? 0.14 : 0.08
                )
            case .compass:
                let accColor = magneticAccuracyColor(motion.magneticAccuracy)
                BaroMobilePill(
                    magneticAccuracyShortLabel(motion.magneticAccuracy),
                    foreground: accColor,
                    backgroundOpacity: 0.13,
                    dotColor: accColor
                )
            }
        }
    }

    @ViewBuilder
    private func levelInstrumentBody(motion: MobileMotionSensorSnapshot, isLevel: Bool) -> some View {
        HStack(spacing: 16) {
            precisionBubbleDial(pitch: motion.pitchDegrees, roll: motion.rollDegrees, isLevel: isLevel)
                .frame(width: 104, height: 104)

            VStack(alignment: .leading, spacing: 10) {
                angleRow(
                    title: MobileL10n.t("俯仰 Pitch", "Pitch", lang: lang),
                    value: String(format: "%+.1f°", motion.pitchDegrees),
                    highlight: abs(motion.pitchDegrees) <= 0.8
                )
                Divider().opacity(0.18)
                angleRow(
                    title: MobileL10n.t("横滚 Roll", "Roll", lang: lang),
                    value: String(format: "%+.1f°", motion.rollDegrees),
                    highlight: abs(motion.rollDegrees) <= 0.8
                )
                Divider().opacity(0.18)
                angleRow(
                    title: MobileL10n.t("净震动", "Vibration", lang: lang),
                    value: String(format: "%.3f g", motion.vibrationG),
                    highlight: false
                )
            }
            .frame(maxWidth: .infinity)
        }
    }

    @ViewBuilder
    private func seismometerInstrumentBody(motion: MobileMotionSensorSnapshot) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .center) {
                Text(String(format: "%.3f g", motion.vibrationG))
                    .font(.system(size: 20, weight: .bold, design: .rounded).monospacedDigit())
                    .lineLimit(1)
                Spacer()
                Button(action: onResetPeak) {
                    BaroMobilePill(
                        MobileL10n.t("清零峰值", "Reset Peak", lang: lang),
                        foreground: .primary,
                        backgroundOpacity: 0.08
                    )
                }
                .buttonStyle(.plain)
            }

            seismicTriAxisCanvas(
                xs: motionStream.seismicX,
                ys: motionStream.seismicY,
                zs: motionStream.seismicZ
            )
            .frame(height: 58)

            HStack(spacing: 8) {
                axisReadout(label: "X", value: motion.accelerationX, tint: BaroMobilePalette.download)
                axisReadout(label: "Y", value: motion.accelerationY, tint: BaroMobilePalette.batteryHealthy)
                axisReadout(label: "Z", value: motion.accelerationZ, tint: BaroMobilePalette.pCore)
            }
        }
    }

    @ViewBuilder
    private func compassInstrumentBody(motion: MobileMotionSensorSnapshot) -> some View {
        let accuracyBadge = magneticAccuracyLabel(motion.magneticAccuracy)
        let accuracyColor = magneticAccuracyColor(motion.magneticAccuracy)

        HStack(spacing: 16) {
            precisionCompassDial(heading: motion.magneticHeadingDegrees, accuracyColor: accuracyColor)
                .frame(width: 104, height: 104)

            VStack(alignment: .leading, spacing: 8) {
                if let deg = motion.magneticHeadingDegrees, deg.isFinite {
                    let normalized = ((deg.truncatingRemainder(dividingBy: 360.0)) + 360.0).truncatingRemainder(dividingBy: 360.0)
                    let roundedDeg = Int(normalized.rounded()) % 360
                    Text("\(roundedDeg)° \(cardinalDirection(normalized, lang: lang))")
                        .font(.system(size: 22, weight: .bold, design: .rounded).monospacedDigit())
                        .lineLimit(1)
                } else {
                    Text("--°")
                        .font(.system(size: 22, weight: .bold, design: .rounded))
                        .foregroundStyle(.secondary)
                }

                BaroMobilePill(accuracyBadge, foreground: accuracyColor, backgroundOpacity: 0.13, dotColor: accuracyColor)

                Text(
                    MobileL10n.t(
                        "仅由磁力计解算磁北（零定位权限）；金属或磁吸配件会导致偏航。",
                        "Magnetic North via magnetometer (no location permission); metal/magnets affect heading.",
                        lang: lang
                    )
                )
                .font(.system(size: 10))
                .foregroundStyle(.secondary)
                .lineLimit(3)
                .fixedSize(horizontal: false, vertical: true)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }
    }

    private func axisReadout(label: String, value: Double, tint: Color) -> some View {
        HStack(spacing: 4) {
            Circle().fill(tint).frame(width: 6, height: 6)
            Text(String(format: "%@ %+.2fg", label, value))
                .font(.system(size: 10.5, weight: .semibold).monospacedDigit())
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func seismicTriAxisCanvas(xs: [Double], ys: [Double], zs: [Double]) -> some View {
        Canvas { context, size in
            let midY = size.height * 0.5
            var zeroLine = Path()
            zeroLine.move(to: CGPoint(x: 0, y: midY))
            zeroLine.addLine(to: CGPoint(x: size.width, y: midY))
            context.stroke(zeroLine, with: .color(Color.primary.opacity(0.12)), style: StrokeStyle(lineWidth: 0.7, dash: [3, 3]))

            let finiteVals = (xs + ys + zs).filter(\.isFinite)
            let peakMagnitude = max(0.08, finiteVals.map { abs($0) }.max() ?? 0.08)
            let series: [([Double], Color)] = [
                (xs, BaroMobilePalette.download),
                (ys, BaroMobilePalette.batteryHealthy),
                (zs, BaroMobilePalette.pCore)
            ]

            for (vals, color) in series where vals.count >= 2 {
                let stepX = size.width / CGFloat(vals.count - 1)
                var path = Path()
                var started = false
                for (idx, val) in vals.enumerated() {
                    guard val.isFinite else {
                        started = false
                        continue
                    }
                    let norm = min(1.0, max(-1.0, val / peakMagnitude))
                    let x = CGFloat(idx) * stepX
                    let y = midY - CGFloat(norm) * (size.height * 0.44)
                    if !started {
                        path.move(to: CGPoint(x: x, y: y))
                        started = true
                    } else {
                        path.addLine(to: CGPoint(x: x, y: y))
                    }
                }
                context.stroke(path, with: .color(color.opacity(0.92)), style: StrokeStyle(lineWidth: 1.5, lineCap: .round, lineJoin: .round))
            }
        }
        .padding(.vertical, 2)
        .background(Color.primary.opacity(0.045), in: RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    private func precisionCompassDial(heading: Double?, accuracyColor: Color) -> some View {
        Canvas { context, size in
            let rect = CGRect(origin: .zero, size: size)
            let center = CGPoint(x: size.width * 0.5, y: size.height * 0.5)
            let outerR = min(size.width, size.height) * 0.46

            context.fill(Path(ellipseIn: rect.insetBy(dx: 2, dy: 2)), with: .color(Color.primary.opacity(0.04)))
            context.stroke(Path(ellipseIn: rect.insetBy(dx: 2, dy: 2)), with: .color(accuracyColor.opacity(0.55)), lineWidth: 1.4)

            // 刻度线（每 30° 一格）
            for idx in 0..<12 {
                let angle = Double(idx) * (.pi / 6.0) - (.pi / 2.0)
                let inner = idx % 3 == 0 ? outerR * 0.77 : outerR * 0.87
                var tick = Path()
                tick.move(to: CGPoint(x: center.x + CGFloat(cos(angle)) * inner, y: center.y + CGFloat(sin(angle)) * inner))
                tick.addLine(to: CGPoint(x: center.x + CGFloat(cos(angle)) * outerR * 0.96, y: center.y + CGFloat(sin(angle)) * outerR * 0.96))
                context.stroke(tick, with: .color(idx == 0 ? Color.red.opacity(0.85) : Color.primary.opacity(0.28)), lineWidth: idx % 3 == 0 ? 1.6 : 0.9)
            }

            if let heading, heading.isFinite {
                // 磁北指针（朝向设备正上方顺时针偏转 -heading）
                let rad = -(heading * .pi / 180.0) - (.pi / 2.0)
                let tip = CGPoint(x: center.x + CGFloat(cos(rad)) * (outerR * 0.66), y: center.y + CGFloat(sin(rad)) * (outerR * 0.66))
                let tail = CGPoint(x: center.x - CGFloat(cos(rad)) * (outerR * 0.36), y: center.y - CGFloat(sin(rad)) * (outerR * 0.36))

                var northHalf = Path()
                northHalf.move(to: center)
                northHalf.addLine(to: tip)
                context.stroke(northHalf, with: .color(.red), style: StrokeStyle(lineWidth: 3.0, lineCap: .round))

                var southHalf = Path()
                southHalf.move(to: center)
                southHalf.addLine(to: tail)
                context.stroke(southHalf, with: .color(Color.primary.opacity(0.35)), style: StrokeStyle(lineWidth: 2.5, lineCap: .round))
            }

            context.fill(Path(ellipseIn: CGRect(x: center.x - 4, y: center.y - 4, width: 8, height: 8)), with: .color(.primary))
        }
    }

    private func magneticAccuracyLabel(_ accuracy: MobileMagneticAccuracy) -> String {
        switch accuracy {
        case .high: return MobileL10n.t("高校准度", "High Accuracy", lang: lang)
        case .medium: return MobileL10n.t("中等校准", "Medium Accuracy", lang: lang)
        case .low: return MobileL10n.t("受干扰 · 画8字校准", "Interference · Calibrate", lang: lang)
        case .uncalibrated: return MobileL10n.t("未校准", "Uncalibrated", lang: lang)
        }
    }

    private func magneticAccuracyShortLabel(_ accuracy: MobileMagneticAccuracy) -> String {
        switch accuracy {
        case .high: return MobileL10n.t("高校准", "High Cal", lang: lang)
        case .medium: return MobileL10n.t("中校准", "Med Cal", lang: lang)
        case .low: return MobileL10n.t("受干扰", "Low Cal", lang: lang)
        case .uncalibrated: return MobileL10n.t("未校准", "Uncal", lang: lang)
        }
    }

    private func magneticAccuracyColor(_ accuracy: MobileMagneticAccuracy) -> Color {
        switch accuracy {
        case .high: return BaroMobilePalette.batteryHealthy
        case .medium: return BaroMobilePalette.download
        case .low, .uncalibrated: return BaroMobilePalette.healthColor(for: .moderate)
        }
    }

    private func cardinalDirection(_ deg: Double, lang: MobileResolvedLanguage) -> String {
        guard deg.isFinite else { return "--" }
        let normalized = ((deg.truncatingRemainder(dividingBy: 360.0)) + 360.0).truncatingRemainder(dividingBy: 360.0)
        let dirsZh = ["北", "东北", "东", "东南", "南", "西南", "西", "西北"]
        let dirsEn = ["N", "NE", "E", "SE", "S", "SW", "W", "NW"]
        let index = Int(((normalized + 22.5).truncatingRemainder(dividingBy: 360.0)) / 45.0) & 7
        return lang == .zhHans ? dirsZh[index] : dirsEn[index]
    }

    private func angleRow(title: String, value: String, highlight: Bool) -> some View {
        HStack {
            Text(title)
                .font(.system(size: 11.5, weight: .medium))
                .foregroundStyle(.secondary)
            Spacer()
            Text(value)
                .font(.system(size: 15, weight: .bold, design: .rounded).monospacedDigit())
                .foregroundStyle(highlight ? BaroMobilePalette.batteryHealthy : .primary)
        }
    }

    private func precisionBubbleDial(pitch: Double, roll: Double, isLevel: Bool) -> some View {
        Canvas { context, size in
            let rect = CGRect(origin: .zero, size: size)
            let center = CGPoint(x: size.width * 0.5, y: size.height * 0.5)
            let outerR = min(size.width, size.height) * 0.46
            let ringColor = isLevel ? BaroMobilePalette.batteryHealthy : Color.primary.opacity(0.20)

            context.fill(
                Path(ellipseIn: rect.insetBy(dx: 2, dy: 2)),
                with: .color(Color.primary.opacity(0.04))
            )
            context.stroke(
                Path(ellipseIn: rect.insetBy(dx: 2, dy: 2)),
                with: .color(ringColor),
                lineWidth: isLevel ? 2.0 : 1.2
            )

            let midR = outerR * 0.55
            context.stroke(
                Path(ellipseIn: CGRect(x: center.x - midR, y: center.y - midR, width: midR * 2, height: midR * 2)),
                with: .color(Color.primary.opacity(0.10)),
                style: StrokeStyle(lineWidth: 0.8, dash: [3, 3])
            )
            let targetR: CGFloat = 11
            context.stroke(
                Path(ellipseIn: CGRect(x: center.x - targetR, y: center.y - targetR, width: targetR * 2, height: targetR * 2)),
                with: .color(isLevel ? BaroMobilePalette.batteryHealthy.opacity(0.75) : Color.primary.opacity(0.24)),
                lineWidth: 1.1
            )

            var cross = Path()
            cross.move(to: CGPoint(x: center.x - outerR * 0.88, y: center.y))
            cross.addLine(to: CGPoint(x: center.x + outerR * 0.88, y: center.y))
            cross.move(to: CGPoint(x: center.x, y: center.y - outerR * 0.88))
            cross.addLine(to: CGPoint(x: center.x, y: center.y + outerR * 0.88))
            context.stroke(cross, with: .color(Color.primary.opacity(0.12)), lineWidth: 0.8)

            let normX = min(1.0, max(-1.0, roll / 45.0))
            let normY = min(1.0, max(-1.0, pitch / 45.0))
            let dist = hypot(normX, normY)
            let clampedScale = dist > 1.0 ? (1.0 / dist) : 1.0
            let bx = center.x + CGFloat(normX * clampedScale) * (outerR * 0.72)
            let by = center.y + CGFloat(normY * clampedScale) * (outerR * 0.72)
            let bubbleR: CGFloat = 10.0
            let bubbleRect = CGRect(x: bx - bubbleR, y: by - bubbleR, width: bubbleR * 2, height: bubbleR * 2)
            let bubbleColor = isLevel ? BaroMobilePalette.batteryHealthy : BaroMobilePalette.download

            context.fill(Path(ellipseIn: bubbleRect.insetBy(dx: -3, dy: -3)), with: .color(bubbleColor.opacity(0.20)))
            context.fill(Path(ellipseIn: bubbleRect), with: .color(bubbleColor))
            context.stroke(Path(ellipseIn: bubbleRect), with: .color(.white.opacity(0.85)), lineWidth: 1.2)
        }
    }
}
