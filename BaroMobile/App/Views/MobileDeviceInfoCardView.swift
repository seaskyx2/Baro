import SwiftUI

public struct MobileDeviceInfoCardView: View {
    public let spec: MobileDeviceSpec
    public let uptimeSeconds: TimeInterval
    public let lang: MobileResolvedLanguage
    public let isExpanded: Bool
    public let onToggleExpand: () -> Void

    public var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Label(MobileL10n.t("设备与能力边界", "Device & Read-Only Scope", lang: lang), systemImage: spec.machineIdentifier.hasPrefix("iPad") ? "ipad" : "iphone")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(.secondary)
                Spacer()
                Text(spec.osVersionString)
                    .font(.system(size: 11, weight: .semibold).monospacedDigit())
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(Color.primary.opacity(0.07), in: Capsule())
            }

            VStack(spacing: 5) {
                specRow(MobileL10n.t("机型型号", "Model", lang: lang), "\(spec.deviceModelName) (\(spec.machineIdentifier))")
                specRow(MobileL10n.t("处理器 / GPU", "SoC / GPU", lang: lang), "\(spec.chipName) · \(spec.gpuName)")
                specRow(
                    MobileL10n.t("屏幕峰值刷新", "Display", lang: lang),
                    spec.screenResolutionText == "--"
                        ? "\(spec.maxRefreshRateHz) Hz"
                        : "\(spec.screenResolutionText) · \(spec.maxRefreshRateHz) Hz"
                )
                specRow(MobileL10n.t("持续运行", "Uptime", lang: lang), MobileByteFormatter.uptime(uptimeSeconds))
            }

            HStack {
                Text(MobileL10n.t("点击查看 iOS 沙盒纯只读说明", "Tap for iOS sandbox read-only scope", lang: lang))
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(.secondary)
                Spacer()
                Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.secondary)
            }

            if isExpanded {
                Divider().opacity(0.35)
                Text(
                    MobileL10n.t(
                        "Baro 严格遵守 iOS/iPadOS 沙盒安全规范，默认零权限弹窗、不联网且不内置私有 API（仅在手动开启物理气压计时按需申请「运动与健身」）。受系统公开接口边界限制，苹果未对 App 开放摄氏温度传感器、实时瓦数、电池循环次数及其他 App 进程列表；热状态由系统 4 级 ThermalState 提供。",
                        "Baro strictly follows iOS/iPadOS sandbox rules with zero unsolicited prompts, zero network requests, and zero private APIs (Motion permission is only requested if you manually enable the barometer). Public iOS APIs do not expose raw Celsius sensors, real-time wattage, battery cycle counts, or other apps' process lists; thermal pressure uses Apple's 4-tier ThermalState.",
                        lang: lang
                    )
                )
                .font(.system(size: 11))
                .foregroundStyle(.secondary)
                .fixedSize(horizontal: false, vertical: true)
                .transition(.opacity.combined(with: .move(edge: .top)))
            }
        }
        .mobileBentoCard(isExpanded: isExpanded)
        .contentShape(Rectangle())
        .onTapGesture(perform: onToggleExpand)
    }

    private func specRow(_ label: String, _ value: String) -> some View {
        HStack(alignment: .firstTextBaseline) {
            Text(label)
                .font(.system(size: 11.5))
                .foregroundStyle(.secondary)
            Spacer(minLength: 10)
            Text(value)
                .font(.system(size: 11.5, weight: .semibold).monospacedDigit())
                .foregroundStyle(.primary)
                .multilineTextAlignment(.trailing)
                .lineLimit(1)
        }
    }
}
