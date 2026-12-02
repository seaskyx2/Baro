import BaroCore
import SwiftUI

/// 紧凑单行只读显示与音视频硬件状态条（收起态零臃肿，点开展开各屏幕分辨率/刷新率/EDR 与音频详情）
public struct HardwareStatusStripView: View {
    public let hardwareMedia: HardwareMediaStatusSnapshot
    public let lang: ResolvedLanguage
    public let isExpanded: Bool
    public let onToggleExpand: () -> Void

    public init(
        hardwareMedia: HardwareMediaStatusSnapshot,
        lang: ResolvedLanguage,
        isExpanded: Bool,
        onToggleExpand: @escaping () -> Void
    ) {
        self.hardwareMedia = hardwareMedia
        self.lang = lang
        self.isExpanded = isExpanded
        self.onToggleExpand = onToggleExpand
    }

    public var body: some View {
        let maxFPS = hardwareMedia.displays.map(\.refreshRateHz).max() ?? 0
        let hasEDR = hardwareMedia.displays.contains { $0.potentialEDRHeadroom > 1.05 }

        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 6) {
                Image(systemName: hardwareMedia.displays.count > 1 ? "display.2" : "display")
                    .font(.system(size: 10.5, weight: .semibold))
                    .foregroundStyle(.secondary)
                    .frame(width: BaroLayout.iconSlotWidth, alignment: .center)

                HStack(spacing: 4) {
                    if !hardwareMedia.displays.isEmpty {
                        let fpsText = maxFPS > 0
                            ? "\(Int(maxFPS.rounded()))Hz"
                            : BaroL10n.t("显示器", "Display", lang: lang)
                        let displayText = hardwareMedia.displays.count > 1
                            ? BaroL10n.t("\(hardwareMedia.displays.count)屏 · \(fpsText)", "\(hardwareMedia.displays.count) Displays · \(fpsText)", lang: lang)
                            : fpsText
                        Text(displayText)
                            .font(.system(size: 10.5, weight: .semibold).monospacedDigit())
                    } else {
                        Text(BaroL10n.t("无显示器", "No Display", lang: lang))
                            .font(.system(size: 10.5, weight: .medium))
                            .foregroundStyle(.secondary)
                    }
                    if hasEDR {
                        BaroMicroPill("HDR", foreground: BaroPalette.batteryHealthy, backgroundOpacity: 0.14)
                    }
                }

                Rectangle()
                    .fill(Color.primary.opacity(0.14))
                    .frame(width: 0.6, height: 11)

                HStack(spacing: 4) {
                    Image(systemName: "waveform")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(BaroPalette.download)
                    Text(hardwareMedia.audioSampleRateHz > 0 ? String(format: "%.1f kHz", hardwareMedia.audioSampleRateHz / 1000.0) : "--")
                        .font(.system(size: 10.5, weight: .medium).monospacedDigit())
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }

                Spacer(minLength: 4)

                // 麦克风 & 摄像头静默占用状态灯
                HStack(spacing: 5) {
                    occupancyPill(
                        icon: "mic.fill",
                        active: hardwareMedia.isMicrophoneInUse,
                        activeColor: BaroPalette.healthColor(for: .moderate),
                        helpText: BaroL10n.t("麦克风占用", "Microphone In Use", lang: lang)
                    )
                    occupancyPill(
                        icon: "video.fill",
                        active: hardwareMedia.isCameraInUse,
                        activeColor: BaroPalette.batteryHealthy,
                        helpText: BaroL10n.t("摄像头占用", "Camera In Use", lang: lang)
                    )
                }

                Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                    .font(.system(size: 9, weight: .semibold))
                    .foregroundStyle(.secondary)
            }

            if isExpanded {
                Divider().opacity(0.3)
                VStack(alignment: .leading, spacing: 4.5) {
                    ForEach(hardwareMedia.displays) { d in
                        HStack(spacing: 6) {
                            Text(d.name)
                                .font(.system(size: 10, weight: .semibold))
                                .lineLimit(1)
                            if d.isHiDPI {
                                Text("HiDPI")
                                    .font(.system(size: 8.5, weight: .bold))
                                    .foregroundStyle(.secondary)
                                    .padding(.horizontal, 4)
                                    .padding(.vertical, 1)
                                    .background(Color.primary.opacity(0.07), in: Capsule())
                            }
                            Spacer()
                            Text("\(d.pixelWidth)×\(d.pixelHeight) · \(d.refreshRateHz > 0 ? "\(Int(d.refreshRateHz.rounded()))Hz" : "--")")
                                .font(.system(size: 9.5, weight: .medium).monospacedDigit())
                                .foregroundStyle(.secondary)
                            if d.potentialEDRHeadroom > 1.05 {
                                Text(String(format: "EDR %.1fx", d.currentEDRHeadroom))
                                    .font(.system(size: 9, weight: .semibold).monospacedDigit())
                                    .foregroundStyle(BaroPalette.batteryHealthy)
                            }
                        }
                    }

                    HStack {
                        Text(BaroL10n.t("音频输出", "Audio Output", lang: lang))
                            .font(.system(size: 10))
                            .foregroundStyle(.secondary)
                        Spacer()
                        Text(
                            hardwareMedia.audioSampleRateHz > 0
                                ? "\(hardwareMedia.audioOutputName) · \(String(format: "%.1f kHz", hardwareMedia.audioSampleRateHz / 1000.0))"
                                : hardwareMedia.audioOutputName
                        )
                        .font(.system(size: 10, weight: .semibold).monospacedDigit())
                        .lineLimit(1)
                    }
                }
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .bentoCard(isExpanded: isExpanded)
        .contentShape(Rectangle())
        .onTapGesture(perform: onToggleExpand)
    }

    private func occupancyPill(icon: String, active: Bool, activeColor: Color, helpText: String) -> some View {
        HStack(spacing: 3) {
            Circle()
                .fill(active ? activeColor : Color.primary.opacity(0.18))
                .frame(width: 5.5, height: 5.5)
            Image(systemName: icon)
                .font(.system(size: 9.5, weight: .semibold))
                .foregroundStyle(active ? activeColor : .secondary.opacity(0.65))
        }
        .padding(.horizontal, 5)
        .padding(.vertical, 2)
        .background(active ? activeColor.opacity(0.12) : Color.primary.opacity(0.05), in: Capsule())
        .help(helpText)
    }
}
