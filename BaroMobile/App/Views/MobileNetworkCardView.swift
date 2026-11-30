import SwiftUI

public struct MobileNetworkCardView: View {
    public let network: MobileNetworkSnapshot
    public let downloadHistory: [Double]
    public let uploadHistory: [Double]
    public let lang: MobileResolvedLanguage

    public var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Label(MobileL10n.t("网络吞吐", "Network", lang: lang), systemImage: networkSymbolName)
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                HStack(spacing: 4) {
                    Text(networkBadgeTitle)
                    if network.primaryInterface != "--" {
                        Text("· \(network.primaryInterface)")
                            .foregroundStyle(.secondary)
                    }
                }
                .font(.system(size: 11, weight: .medium).monospacedDigit())
                .padding(.horizontal, 8)
                .padding(.vertical, 3)
                .background(Color.primary.opacity(0.07), in: Capsule())
            }

            VStack(spacing: 8) {
                speedRow(
                    arrow: "↓",
                    speed: MobileByteFormatter.detailedRate(network.downloadBytesPerSec),
                    color: BaroMobilePalette.download,
                    history: downloadHistory
                )
                speedRow(
                    arrow: "↑",
                    speed: MobileByteFormatter.detailedRate(network.uploadBytesPerSec),
                    color: BaroMobilePalette.upload,
                    history: uploadHistory
                )
            }

            HStack(spacing: 5) {
                Text(network.localIPAddress)
                    .font(.system(size: 11, weight: .medium).monospacedDigit())
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                if network.isVPNActive {
                    Text("VPN")
                        .font(.system(size: 9.5, weight: .bold))
                        .foregroundStyle(BaroMobilePalette.batteryHealthy)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1.5)
                        .background(BaroMobilePalette.batteryHealthy.opacity(0.14), in: Capsule())
                }
                if network.hasIPv6 {
                    Text("IPv6")
                        .font(.system(size: 9.5, weight: .semibold))
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 5)
                        .padding(.vertical, 1.5)
                        .background(Color.primary.opacity(0.07), in: Capsule())
                }
                Spacer()
                if network.isConstrained {
                    Text(MobileL10n.t("省流模式", "Low Data", lang: lang))
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundStyle(BaroMobilePalette.healthColor(for: .moderate))
                        .padding(.horizontal, 6)
                        .padding(.vertical, 1.5)
                        .background(BaroMobilePalette.healthColor(for: .moderate).opacity(0.14), in: Capsule())
                }
                Text(MobileL10n.t("会话 ", "Session ", lang: lang) + MobileByteFormatter.storageSize(network.sessionDownloadBytes + network.sessionUploadBytes))
                    .font(.system(size: 11, weight: .medium).monospacedDigit())
                    .foregroundStyle(.secondary)
            }
        }
        .mobileBentoCard()
    }

    private var networkBadgeTitle: String {
        if network.connectionType == .cellular, let tech = network.cellularRadioTech {
            return tech
        }
        return MobileL10n.networkTypeTitle(network.connectionType, lang: lang)
    }

    private var networkSymbolName: String {
        switch network.connectionType {
        case .wifi: return "wifi"
        case .cellular: return "antenna.radiowaves.left.and.right"
        case .wired: return "cable.connector"
        case .other: return "network"
        case .disconnected: return "wifi.slash"
        }
    }

    private func speedRow(arrow: String, speed: String, color: Color, history: [Double]) -> some View {
        VStack(alignment: .leading, spacing: 3) {
            HStack(spacing: 5) {
                Text(arrow)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(color)
                Text(speed)
                    .font(.system(size: 15.5, weight: .bold, design: .rounded).monospacedDigit())
                    .foregroundStyle(.primary)
                Spacer()
            }
            TouchSparklineView(
                values: history,
                lineColor: color,
                fixedMax: nil,
                valueFormatter: { MobileByteFormatter.compactRate($0) }
            )
            .frame(height: 22)
        }
    }
}
