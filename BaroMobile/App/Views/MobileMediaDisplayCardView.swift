import SwiftUI

public struct MobileMediaDisplayCardView: View {
    public let mediaDisplay: MobileMediaDisplaySnapshot
    public let spec: MobileDeviceSpec
    public let lang: MobileResolvedLanguage
    public let isExpanded: Bool
    public let onToggleExpand: () -> Void

    public var body: some View {
        let brightness = max(0, mediaDisplay.brightnessPercent)
        let volume = max(0, mediaDisplay.outputVolumePercent)

        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Label(MobileL10n.t("显示、音频与 GPU", "Display, Audio & GPU", lang: lang), systemImage: "display")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                HStack(spacing: 4) {
                    Text("\(mediaDisplay.maxRefreshRateHz)Hz")
                    if mediaDisplay.isDisplayP3 {
                        Text("· P3")
                    }
                    if mediaDisplay.potentialEDRHeadroom > 1.05 {
                        Text("· HDR")
                    }
                }
                .font(.system(size: 10.5, weight: .semibold).monospacedDigit())
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(Color.primary.opacity(0.07), in: Capsule())
            }

            VStack(spacing: 6) {
                HStack(spacing: 8) {
                    Image(systemName: "sun.max.fill")
                        .font(.system(size: 11))
                        .foregroundStyle(.orange)
                        .frame(width: 16)
                    Text(MobileL10n.t("屏幕亮度", "Brightness", lang: lang))
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                        .frame(width: 56, alignment: .leading)
                    MobileThinProgressBar(ratio: brightness / 100.0, tint: .orange, height: 5.5)
                    Text(mediaDisplay.brightnessPercent >= 0 ? "\(Int(brightness.rounded()))%" : "--")
                        .font(.system(size: 11.5, weight: .semibold).monospacedDigit())
                        .frame(width: 36, alignment: .trailing)
                }

                HStack(spacing: 8) {
                    Image(systemName: audioIconName)
                        .font(.system(size: 11))
                        .foregroundStyle(BaroMobilePalette.download)
                        .frame(width: 16)
                    Text(mediaDisplay.audioOutputName)
                        .font(.system(size: 11.5))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                        .frame(width: 56, alignment: .leading)
                    MobileThinProgressBar(ratio: volume / 100.0, tint: BaroMobilePalette.download, height: 5.5)
                    Text("\(Int(volume.rounded()))%")
                        .font(.system(size: 11.5, weight: .semibold).monospacedDigit())
                        .frame(width: 36, alignment: .trailing)
                }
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
                Divider().opacity(0.35)
                VStack(spacing: 5) {
                    detailRow(
                        MobileL10n.t("Metal GPU 家族", "Metal GPU Family", lang: lang),
                        "\(spec.gpuName) (\(spec.gpuFamilyName))"
                    )
                    detailRow(
                        MobileL10n.t("硬件光线追踪", "Hardware Raytracing", lang: lang),
                        spec.gpuSupportsRaytracing ? MobileL10n.t("支持", "Supported", lang: lang) : MobileL10n.t("不支持", "No", lang: lang)
                    )
                    if spec.gpuRecommendedMaxMemoryBytes > 0 {
                        detailRow(
                            MobileL10n.t("Metal 推荐显存上限", "Max Working Set", lang: lang),
                            MobileByteFormatter.memorySize(spec.gpuRecommendedMaxMemoryBytes)
                        )
                    }
                    detailRow(
                        MobileL10n.t("EDR / HDR 亮度余量", "EDR Headroom", lang: lang),
                        String(format: "%.1fx (Max %.1fx)", mediaDisplay.currentEDRHeadroom, mediaDisplay.potentialEDRHeadroom)
                    )
                }
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .mobileBentoCard(isExpanded: isExpanded)
        .contentShape(Rectangle())
        .onTapGesture(perform: onToggleExpand)
    }

    private var audioIconName: String {
        let pt = mediaDisplay.audioOutputPortType.lowercased()
        if pt.contains("bluetooth") { return "airpodspro" }
        if pt.contains("headphone") { return "headphones" }
        return "speaker.wave.2.fill"
    }

    private func detailRow(_ title: String, _ value: String) -> some View {
        HStack {
            Text(title)
                .font(.system(size: 11.5))
                .foregroundStyle(.secondary)
            Spacer()
            Text(value)
                .font(.system(size: 11.5, weight: .semibold).monospacedDigit())
                .foregroundStyle(.primary)
                .lineLimit(1)
        }
    }
}
