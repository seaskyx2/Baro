import SwiftUI

public struct MobileDeviceInfoCardView: View {
    public let spec: MobileDeviceSpec
    public let uptimeSeconds: TimeInterval
    public let peripherals: MobileConnectedPeripheralsSnapshot
    public let lang: MobileResolvedLanguage
    public let isExpanded: Bool
    public let onToggleExpand: () -> Void

    public init(
        spec: MobileDeviceSpec,
        uptimeSeconds: TimeInterval,
        peripherals: MobileConnectedPeripheralsSnapshot = .empty,
        lang: MobileResolvedLanguage,
        isExpanded: Bool,
        onToggleExpand: @escaping () -> Void
    ) {
        self.spec = spec
        self.uptimeSeconds = uptimeSeconds
        self.peripherals = peripherals
        self.lang = lang
        self.isExpanded = isExpanded
        self.onToggleExpand = onToggleExpand
    }

    public var body: some View {
        let deviceIcon = spec.machineIdentifier.hasPrefix("iPad") ? "ipad" : "iphone"

        VStack(alignment: .leading, spacing: 11) {
            BaroMobileCardHeader(icon: deviceIcon, title: MobileL10n.t("设备与能力边界", "Device & Read-Only Scope", lang: lang)) {
                BaroMobilePill(spec.osVersionString, foreground: .primary, backgroundOpacity: 0.08)
            }

            VStack(spacing: 6) {
                BaroMobileKeyValueRow(
                    MobileL10n.t("机型型号", "Model", lang: lang),
                    "\(spec.deviceModelName) (\(spec.machineIdentifier))"
                )
                BaroMobileKeyValueRow(
                    MobileL10n.t("处理器 / GPU", "SoC / GPU", lang: lang),
                    "\(spec.chipName) · \(spec.gpuName)"
                )
                BaroMobileKeyValueRow(
                    MobileL10n.t("屏幕峰值刷新", "Display", lang: lang),
                    spec.screenResolutionText == "--"
                        ? "\(spec.maxRefreshRateHz) Hz"
                        : "\(spec.screenResolutionText) · \(spec.maxRefreshRateHz) Hz"
                )
                BaroMobileKeyValueRow(
                    MobileL10n.t("持续运行", "Uptime", lang: lang),
                    MobileByteFormatter.uptime(uptimeSeconds)
                )
            }

            HStack {
                Text(MobileL10n.t("点击查看 iOS 沙盒纯只读说明与外设", "Tap for iOS sandbox scope & peripherals", lang: lang))
                    .font(.system(size: 10.5, weight: .medium))
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
                Spacer()
                Image(systemName: isExpanded ? "chevron.up" : "chevron.down")
                    .font(.system(size: 10, weight: .semibold))
                    .foregroundStyle(.secondary)
            }

            if isExpanded {
                Divider().opacity(0.30)
                capabilityChipsRow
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

    @ViewBuilder
    private var capabilityChipsRow: some View {
        let bioLabel: String = {
            switch spec.biometryKind {
            case .faceID: return "Face ID"
            case .touchID: return "Touch ID"
            case .opticID: return "Optic ID"
            case .none: return MobileL10n.t("无生物识别", "No Biometry", lang: lang)
            }
        }()

        let bioIcon: String? = {
            switch spec.biometryKind {
            case .faceID: return "faceid"
            case .touchID: return "touchid"
            case .opticID: return "opticid"
            case .none: return nil
            }
        }()

        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                BaroMobilePill(
                    bioLabel,
                    foreground: spec.biometryKind != .none ? BaroMobilePalette.batteryHealthy : .secondary,
                    backgroundOpacity: spec.biometryKind != .none ? 0.13 : 0.06,
                    icon: bioIcon
                )
                if peripherals.hasKeyboard {
                    BaroMobilePill(
                        MobileL10n.t("外接键盘", "Keyboard", lang: lang),
                        foreground: BaroMobilePalette.batteryHealthy,
                        backgroundOpacity: 0.13,
                        icon: "keyboard"
                    )
                }
                if peripherals.hasMouse {
                    BaroMobilePill(
                        MobileL10n.t("外接鼠标", "Mouse", lang: lang),
                        foreground: BaroMobilePalette.batteryHealthy,
                        backgroundOpacity: 0.13,
                        icon: "computermouse"
                    )
                }
                ForEach(peripherals.controllers) { ctrl in
                    let batSuffix = ctrl.batteryPercent.map { " \($0)%" } ?? ""
                    BaroMobilePill(
                        "\(ctrl.name)\(batSuffix)",
                        foreground: BaroMobilePalette.batteryHealthy,
                        backgroundOpacity: 0.13,
                        icon: "gamecontroller"
                    )
                }
            }
        }
    }
}
