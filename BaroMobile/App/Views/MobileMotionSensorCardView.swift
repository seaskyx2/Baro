import SwiftUI
import UIKit

public struct MobileMotionSensorCardView: View {
    @ObservedObject public var motionStream: MobileMotionStream
    public let magneticHistory: [Double]
    public let lang: MobileResolvedLanguage

    @State private var wasLevelAligned = false

    public init(
        motionStream: MobileMotionStream,
        magneticHistory: [Double],
        lang: MobileResolvedLanguage
    ) {
        self.motionStream = motionStream
        self.magneticHistory = magneticHistory
        self.lang = lang
    }

    public var body: some View {
        let motion = motionStream.snapshot
        let isStrongMagnetic = motion.magneticFieldMicroTesla >= 100.0
        let isLevel = motion.isAvailable && abs(motion.pitchDegrees) <= 0.8 && abs(motion.rollDegrees) <= 0.8

        VStack(alignment: .leading, spacing: 14) {
            HStack(alignment: .firstTextBaseline) {
                Label(MobileL10n.t("精密水平仪 & 物理传感", "Precision Level & IMU", lang: lang), systemImage: "gyroscope")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                if motion.isAvailable {
                    Text(
                        isLevel
                        ? MobileL10n.t("已水平对齐", "Level Aligned", lang: lang)
                        : MobileL10n.t("30Hz 实时响应", "30Hz Live", lang: lang)
                    )
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(isLevel ? BaroMobilePalette.batteryHealthy : .secondary)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background((isLevel ? BaroMobilePalette.batteryHealthy : Color.primary).opacity(0.10), in: Capsule())
                }
            }

            if motion.isAvailable {
                // 30Hz 精密双环气泡水平仪 + 实时姿态数值
                HStack(spacing: 16) {
                    precisionBubbleDial(pitch: motion.pitchDegrees, roll: motion.rollDegrees, isLevel: isLevel)
                        .frame(width: 112, height: 112)

                    VStack(alignment: .leading, spacing: 9) {
                        angleRow(
                            title: MobileL10n.t("俯仰 Pitch", "Pitch", lang: lang),
                            value: String(format: "%+.1f°", motion.pitchDegrees),
                            highlight: abs(motion.pitchDegrees) <= 0.8
                        )
                        angleRow(
                            title: MobileL10n.t("横滚 Roll", "Roll", lang: lang),
                            value: String(format: "%+.1f°", motion.rollDegrees),
                            highlight: abs(motion.rollDegrees) <= 0.8
                        )
                        angleRow(
                            title: MobileL10n.t("净震动", "Vibration", lang: lang),
                            value: String(format: "%.3f g", motion.vibrationG),
                            highlight: false
                        )
                    }
                    .frame(maxWidth: .infinity)
                }

                Divider().opacity(0.3)

                // 地磁强度读数 + 历史波形
                VStack(alignment: .leading, spacing: 6) {
                    HStack(alignment: .firstTextBaseline) {
                        Text(MobileL10n.t("周边磁场强度", "Magnetic Field", lang: lang))
                            .font(.system(size: 11.5, weight: .semibold))
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text(String(format: "%.1f µT", motion.magneticFieldMicroTesla))
                            .font(.system(size: 17, weight: .bold, design: .rounded).monospacedDigit())
                            .foregroundStyle(isStrongMagnetic ? BaroMobilePalette.healthColor(for: .moderate) : .primary)
                        if isStrongMagnetic {
                            Text(MobileL10n.t("强磁源", "Strong", lang: lang))
                                .font(.system(size: 10, weight: .bold))
                                .foregroundStyle(BaroMobilePalette.healthColor(for: .moderate))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(BaroMobilePalette.healthColor(for: .moderate).opacity(0.14), in: Capsule())
                        }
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
        .onChange(of: isLevel) { _, nowLevel in
            if nowLevel && !wasLevelAligned {
                let generator = UIImpactFeedbackGenerator(style: .light)
                generator.impactOccurred()
            }
            wasLevelAligned = nowLevel
        }
    }

    private func angleRow(title: String, value: String, highlight: Bool) -> some View {
        HStack {
            Text(title)
                .font(.system(size: 12, weight: .medium))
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

            // 外表盘背景
            context.fill(
                Path(ellipseIn: rect.insetBy(dx: 2, dy: 2)),
                with: .color(Color.primary.opacity(0.04))
            )
            context.stroke(
                Path(ellipseIn: rect.insetBy(dx: 2, dy: 2)),
                with: .color(ringColor),
                lineWidth: isLevel ? 2.0 : 1.2
            )

            // 中环与中心准星圆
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

            // 十字刻度线
            var cross = Path()
            cross.move(to: CGPoint(x: center.x - outerR * 0.88, y: center.y))
            cross.addLine(to: CGPoint(x: center.x + outerR * 0.88, y: center.y))
            cross.move(to: CGPoint(x: center.x, y: center.y - outerR * 0.88))
            cross.addLine(to: CGPoint(x: center.x, y: center.y + outerR * 0.88))
            context.stroke(cross, with: .color(Color.primary.opacity(0.12)), lineWidth: 0.8)

            // 气泡位移（45° 满偏，受半径约束不越界）
            let normX = min(1.0, max(-1.0, roll / 45.0))
            let normY = min(1.0, max(-1.0, pitch / 45.0))
            let dist = hypot(normX, normY)
            let clampedScale = dist > 1.0 ? (1.0 / dist) : 1.0
            let bx = center.x + CGFloat(normX * clampedScale) * (outerR * 0.72)
            let by = center.y + CGFloat(normY * clampedScale) * (outerR * 0.72)
            let bubbleR: CGFloat = 10.5
            let bubbleRect = CGRect(x: bx - bubbleR, y: by - bubbleR, width: bubbleR * 2, height: bubbleR * 2)
            let bubbleColor = isLevel ? BaroMobilePalette.batteryHealthy : BaroMobilePalette.download

            context.fill(Path(ellipseIn: bubbleRect.insetBy(dx: -3, dy: -3)), with: .color(bubbleColor.opacity(0.20)))
            context.fill(Path(ellipseIn: bubbleRect), with: .color(bubbleColor))
            context.stroke(Path(ellipseIn: bubbleRect), with: .color(.white.opacity(0.85)), lineWidth: 1.2)
        }
    }
}
