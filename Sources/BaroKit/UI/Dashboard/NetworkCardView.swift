import BaroCore
import SwiftUI

public struct NetworkCardView: View {
    public let network: NetworkSnapshot
    public let downloadHistory: [Double]
    public let uploadHistory: [Double]
    public let lang: ResolvedLanguage
    public let isExpanded: Bool
    public let onToggleExpand: () -> Void

    public init(
        network: NetworkSnapshot,
        downloadHistory: [Double],
        uploadHistory: [Double],
        lang: ResolvedLanguage,
        isExpanded: Bool = false,
        onToggleExpand: @escaping () -> Void = {}
    ) {
        self.network = network
        self.downloadHistory = downloadHistory
        self.uploadHistory = uploadHistory
        self.lang = lang
        self.isExpanded = isExpanded
        self.onToggleExpand = onToggleExpand
    }

    public var body: some View {
        let canExpand = !network.activeInterfaces.isEmpty

        VStack(alignment: .leading, spacing: 7) {
            BaroCardHeader(icon: "network", title: BaroL10n.t("网络吞吐", "Network", lang: lang)) {
                primaryInterfacePill(canExpand: canExpand)
            }

            VStack(spacing: 5) {
                speedLine(
                    arrow: "↓",
                    speed: ByteFormatter.detailedRate(network.downloadBytesPerSec),
                    color: BaroPalette.download,
                    history: downloadHistory
                )
                speedLine(
                    arrow: "↑",
                    speed: ByteFormatter.detailedRate(network.uploadBytesPerSec),
                    color: BaroPalette.upload,
                    history: uploadHistory
                )
            }

            Spacer(minLength: 0)

            HStack(spacing: 4) {
                Text(network.localIPAddress)
                    .font(.system(size: 9.5, weight: .medium).monospacedDigit())
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
                Spacer(minLength: 4)
                Text(BaroL10n.t("累计 ", "Total ", lang: lang) + ByteFormatter.diskSize(network.sessionDownloadBytes + network.sessionUploadBytes))
                    .font(.system(size: 9.5, weight: .medium).monospacedDigit())
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.78)
            }

            if isExpanded && canExpand {
                Divider().opacity(0.35)
                interfacesDrawer
                    .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
        .bentoCard(isExpanded: isExpanded)
        .contentShape(Rectangle())
        .onTapGesture {
            if canExpand || isExpanded {
                onToggleExpand()
            }
        }
    }

    private func primaryInterfacePill(canExpand: Bool) -> some View {
        let extraCount = max(0, network.activeInterfaces.count - 1)
        return HStack(spacing: 3) {
            Image(systemName: interfaceSymbol(for: network.primaryInterfaceKind))
                .font(.system(size: 8.5, weight: .semibold))
                .foregroundStyle(.secondary)
            Text(network.primaryInterface)
                .font(.system(size: 9.5, weight: .semibold).monospacedDigit())
                .foregroundStyle(.secondary)
                .lineLimit(1)
            if extraCount > 0 {
                Text("+\(extraCount)")
                    .font(.system(size: 8.5, weight: .bold).monospacedDigit())
                    .foregroundStyle(BaroPalette.batteryHealthy)
                    .lineLimit(1)
            }
            if canExpand {
                Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                    .font(.system(size: 7.5, weight: .semibold))
                    .foregroundStyle(.secondary.opacity(0.85))
            }
        }
        .padding(.horizontal, 6)
        .padding(.vertical, 2)
        .background(Color.primary.opacity(0.08), in: Capsule())
    }

    private var interfacesDrawer: some View {
        let visibleInterfaces = Array(network.activeInterfaces.prefix(4))
        let hiddenCount = max(0, network.activeInterfaces.count - visibleInterfaces.count)

        return VStack(alignment: .leading, spacing: 5.5) {
            ForEach(visibleInterfaces) { iface in
                VStack(alignment: .leading, spacing: 2) {
                    HStack(spacing: 4) {
                        Image(systemName: interfaceSymbol(for: iface.kind))
                            .font(.system(size: 9, weight: .semibold))
                            .foregroundStyle(iface.isPrimary ? BaroPalette.batteryHealthy : .secondary)
                            .frame(width: 11, alignment: .center)

                        Text("\(kindTitle(for: iface.kind)) · \(iface.name)")
                            .font(.system(size: 9.5, weight: .semibold).monospacedDigit())
                            .foregroundStyle(.primary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.75)

                        if iface.isPrimary {
                            Text(BaroL10n.t("主", "Pri", lang: lang))
                                .font(.system(size: 7.5, weight: .bold))
                                .foregroundStyle(BaroPalette.batteryHealthy)
                                .padding(.horizontal, 4)
                                .padding(.vertical, 0.5)
                                .background(BaroPalette.batteryHealthy.opacity(0.14), in: Capsule())
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                        }

                        Spacer(minLength: 3)

                        if let speed = iface.linkSpeedLabel {
                            Text(speed)
                                .font(.system(size: 8.5, weight: .semibold).monospacedDigit())
                                .foregroundStyle(iface.isSlowEthernet ? BaroPalette.healthColor(for: .moderate) : BaroPalette.batteryHealthy)
                                .lineLimit(1)
                                .fixedSize(horizontal: true, vertical: false)
                                .layoutPriority(1)
                        }
                    }

                    HStack(spacing: 4) {
                        Text(iface.ipv4Address ?? BaroL10n.t("无 IP", "No IP", lang: lang))
                            .font(.system(size: 8.5, weight: .medium).monospacedDigit())
                            .foregroundStyle(iface.ipv4Address != nil ? .secondary : .tertiary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.78)

                        Spacer(minLength: 4)

                        Text("↓\(ByteFormatter.compactRate(iface.downloadBytesPerSec)) ↑\(ByteFormatter.compactRate(iface.uploadBytesPerSec))")
                            .font(.system(size: 8.5, weight: .medium).monospacedDigit())
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                            .minimumScaleFactor(0.78)
                            .fixedSize(horizontal: true, vertical: false)
                    }
                }
            }

            if hiddenCount > 0 {
                Text(BaroL10n.t("另有 +\(hiddenCount) 个活跃接口", "+\(hiddenCount) more active", lang: lang))
                    .font(.system(size: 8.5, weight: .medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }

            if network.vpnTunnelCount > 0 {
                Divider().opacity(0.25)
                HStack {
                    Text(BaroL10n.t("VPN / 隧道接口 (utun)", "VPN / Tunnels (utun)", lang: lang))
                        .font(.system(size: 9))
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                    Spacer()
                    Text("×\(network.vpnTunnelCount)")
                        .font(.system(size: 9, weight: .semibold).monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(.top, 2)
    }

    private func interfaceSymbol(for kind: NetworkInterfaceKind) -> String {
        switch kind {
        case .wifi: return "wifi"
        case .ethernet: return "cable.connector"
        case .thunderbolt: return "bolt.horizontal.fill"
        case .other: return "network"
        }
    }

    private func kindTitle(for kind: NetworkInterfaceKind) -> String {
        switch kind {
        case .wifi: return "Wi-Fi"
        case .ethernet: return BaroL10n.t("有线", "Ethernet", lang: lang)
        case .thunderbolt: return BaroL10n.t("雷电桥", "Thunderbolt", lang: lang)
        case .other: return BaroL10n.t("网卡", "Interface", lang: lang)
        }
    }

    private func speedLine(arrow: String, speed: String, color: Color, history: [Double]) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            HStack {
                Text(arrow)
                    .font(.system(size: 11, weight: .bold))
                    .foregroundStyle(color)
                Text(speed)
                    .font(.system(size: 13.5, weight: .semibold, design: .rounded).monospacedDigit())
                    .foregroundStyle(.primary)
                Spacer()
            }
            SparklineView(
                values: history,
                lineColor: color,
                fixedMax: nil,
                valueFormatter: { ByteFormatter.compactRate($0) }
            )
            .frame(height: 16)
        }
    }
}
