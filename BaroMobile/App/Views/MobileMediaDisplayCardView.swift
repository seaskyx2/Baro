import SwiftUI

public struct MobileMediaDisplayCardView: View {
    public let mediaDisplay: MobileMediaDisplaySnapshot
    public let spec: MobileDeviceSpec
    public let lang: MobileResolvedLanguage
    public let isExpanded: Bool
    public let onToggleExpand: () -> Void

    @StateObject private var fpsProbe = MobileDisplayFPSProbe()
    @Environment(\.scenePhase) private var scenePhase

    public init(
        mediaDisplay: MobileMediaDisplaySnapshot,
        spec: MobileDeviceSpec,
        lang: MobileResolvedLanguage,
        isExpanded: Bool,
        onToggleExpand: @escaping () -> Void
    ) {
        self.mediaDisplay = mediaDisplay
        self.spec = spec
        self.lang = lang
        self.isExpanded = isExpanded
        self.onToggleExpand = onToggleExpand
    }

    public var body: some View {
        let brightness = max(0, mediaDisplay.brightnessPercent)
        let volume = max(0, mediaDisplay.outputVolumePercent)
        let badgeParts: [String] = {
            var arr = ["\(mediaDisplay.maxRefreshRateHz)Hz"]
            if mediaDisplay.isDisplayP3 { arr.append("P3") }
            if mediaDisplay.potentialEDRHeadroom > 1.05 { arr.append("HDR") }
            return arr
        }()

        VStack(alignment: .leading, spacing: 11) {
            BaroMobileCardHeader(icon: "display", title: MobileL10n.t("显示、音频与 GPU", "Display, Audio & GPU", lang: lang)) {
                BaroMobilePill(badgeParts.joined(separator: " · "), foreground: .primary, backgroundOpacity: 0.08)
            }

            VStack(spacing: 10) {
                meterRow(
                    icon: "sun.max.fill",
                    iconColor: .orange,
                    title: MobileL10n.t("屏幕亮度", "Brightness", lang: lang),
                    valueText: mediaDisplay.brightnessPercent >= 0 ? "\(Int(brightness.rounded()))%" : "--",
                    ratio: brightness / 100.0,
                    tint: .orange
                )

                meterRow(
                    icon: audioIconName,
                    iconColor: BaroMobilePalette.download,
                    title: mediaDisplay.audioOutputName,
                    valueText: "\(Int(volume.rounded()))%",
                    ratio: volume / 100.0,
                    tint: BaroMobilePalette.download
                )
            }

            HStack {
                Text(
                    String(
                        format: MobileL10n.t("音频 %.0f kHz · GPU %@", "Audio %.0f kHz · GPU %@", lang: lang),
                        mediaDisplay.audioSampleRateHz / 1000.0,
                        spec.gpuFamilyName
                    )
                )
                .font(.system(size: 10.5, weight: .medium).monospacedDigit())
                .foregroundStyle(.secondary)
                .lineLimit(1)
                Spacer()
                Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.secondary)
            }

            if isExpanded {
                Divider().opacity(0.30)
                VStack(spacing: 6) {
                    BaroMobileKeyValueRow(
                        MobileL10n.t("Metal GPU 家族", "Metal GPU Family", lang: lang),
                        "\(spec.gpuName) (\(spec.gpuFamilyName))"
                    )
                    BaroMobileKeyValueRow(
                        MobileL10n.t("硬件光线追踪", "Hardware Raytracing", lang: lang),
                        spec.gpuSupportsRaytracing ? MobileL10n.t("支持", "Supported", lang: lang) : MobileL10n.t("不支持", "No", lang: lang)
                    )
                    if spec.gpuRecommendedMaxMemoryBytes > 0 {
                        BaroMobileKeyValueRow(
                            MobileL10n.t("Metal 推荐显存上限", "Max Working Set", lang: lang),
                            MobileByteFormatter.memorySize(spec.gpuRecommendedMaxMemoryBytes)
                        )
                    }
                    BaroMobileKeyValueRow(
                        MobileL10n.t("EDR / HDR 亮度余量", "EDR Headroom", lang: lang),
                        String(format: "%.1fx (Max %.1fx)", mediaDisplay.currentEDRHeadroom, mediaDisplay.potentialEDRHeadroom)
                    )
                    BaroMobileKeyValueRow(
                        MobileL10n.t("当前窗口实测刷新率", "Live Window FPS", lang: lang),
                        fpsProbe.currentFPS > 0
                            ? String(format: "%.0f Hz", fpsProbe.currentFPS)
                            : MobileL10n.t("测算中…", "Measuring…", lang: lang)
                    )
                    BaroMobileKeyValueRow(
                        MobileL10n.t("音频链路", "Audio Chain", lang: lang),
                        String(
                            format: "%.1f kHz · %d ch · %.1fms",
                            mediaDisplay.audioSampleRateHz / 1000.0,
                            mediaDisplay.audioOutputChannels,
                            mediaDisplay.audioOutputLatencyMs + mediaDisplay.audioIOBufferDurationMs
                        )
                    )

                    HStack(spacing: 6) {
                        Text(MobileL10n.t("硬解支持", "HW Decode", lang: lang))
                            .font(.system(size: 11.5))
                            .foregroundStyle(.secondary)
                        Spacer()
                        codecPill("AV1", supported: mediaDisplay.codecSupport.av1)
                        codecPill("HEVC", supported: mediaDisplay.codecSupport.hevc)
                        codecPill("ProRes", supported: mediaDisplay.codecSupport.proRes)
                    }
                    .padding(.top, 2)
                }
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .mobileBentoCard(isExpanded: isExpanded)
        .contentShape(Rectangle())
        .onTapGesture(perform: onToggleExpand)
        .onAppear {
            syncFPSProbe()
        }
        .onChange(of: isExpanded) { _, _ in
            syncFPSProbe()
        }
        .onChange(of: scenePhase) { _, _ in
            syncFPSProbe()
        }
        .onDisappear {
            fpsProbe.stop()
        }
    }

    private func syncFPSProbe() {
        if isExpanded && scenePhase == .active {
            fpsProbe.start(maxFPS: mediaDisplay.maxRefreshRateHz)
        } else {
            fpsProbe.stop()
        }
    }

    private func meterRow(icon: String, iconColor: Color, title: String, valueText: String, ratio: Double, tint: Color) -> some View {
        VStack(alignment: .leading, spacing: 5) {
            HStack(alignment: .center, spacing: 6) {
                Image(systemName: icon)
                    .font(.system(size: 11, weight: .semibold))
                    .foregroundStyle(iconColor)
                    .frame(width: BaroMobileLayout.iconSlotWidth, alignment: .center)
                Text(title)
                    .font(.system(size: 11.5, weight: .medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                Spacer(minLength: 8)
                Text(valueText)
                    .font(.system(size: 11.5, weight: .semibold).monospacedDigit())
                    .foregroundStyle(.primary)
            }
            MobileThinProgressBar(ratio: ratio, tint: tint, height: 5.5)
        }
    }

    private func codecPill(_ name: String, supported: Bool) -> some View {
        BaroMobilePill(
            name,
            foreground: supported ? BaroMobilePalette.batteryHealthy : .secondary,
            backgroundOpacity: supported ? 0.13 : 0.06
        )
    }

    private var audioIconName: String {
        let pt = mediaDisplay.audioOutputPortType.lowercased()
        if pt.contains("bluetooth") { return "airpodspro" }
        if pt.contains("headphone") { return "headphones" }
        return "speaker.wave.2.fill"
    }
}
