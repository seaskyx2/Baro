import SwiftUI
import UIKit

public struct MobileSettingsSheetView: View {
    @ObservedObject public var settings: MobileSettings
    @ObservedObject public var coordinator: MobileSamplingCoordinator
    public let spec: MobileDeviceSpec
    @Environment(\.dismiss) private var dismiss
    @Environment(\.openURL) private var openURL

    public var body: some View {
        let lang = settings.resolvedLanguage
        let baro = coordinator.snapshot.barometer
        let baroAuthDenied = baro.authState == .denied || baro.authState == .restricted
        let canToggleBarometer = baro.isAvailable && !baroAuthDenied

        NavigationStack {
            Form {
                Section(MobileL10n.t("通用与外观", "General", lang: lang)) {
                    Picker(MobileL10n.t("界面语言", "Language", lang: lang), selection: $settings.language) {
                        ForEach(MobileAppLanguage.allCases) { option in
                            Text(MobileL10n.languageOptionTitle(option, lang: lang))
                                .tag(option)
                        }
                    }

                    VStack(alignment: .leading, spacing: 6) {
                        HStack {
                            Text(MobileL10n.t("系统刷新间隔", "Sampling Interval", lang: lang))
                            Spacer()
                            Text(String(format: "%.1fs", settings.refreshInterval))
                                .font(.body.monospacedDigit())
                                .foregroundStyle(.secondary)
                        }
                        Slider(value: $settings.refreshInterval, in: 0.8...10.0, step: 0.2)
                    }

                    Toggle(
                        MobileL10n.t("低电量模式下自动降频翻倍", "Double Interval in Low Power Mode", lang: lang),
                        isOn: $settings.adaptToLowPower
                    )
                }

                Section {
                    Toggle(
                        MobileL10n.t("开启灵动岛 / 锁屏实时胶囊", "Enable Live Activity", lang: lang),
                        isOn: Binding(
                            get: { coordinator.isLiveActivityActive },
                            set: { coordinator.setLiveActivityEnabled($0) }
                        )
                    )

                    if let errorMsg = coordinator.liveActivityManager.lastErrorMessage {
                        HStack(spacing: 8) {
                            Text(
                                coordinator.liveActivityManager.areActivitiesEnabled
                                ? errorMsg
                                : MobileL10n.t("系统已关闭 Baro 的「实时活动」权限。", "Live Activities are disabled in iOS Settings.", lang: lang)
                            )
                            .font(.caption)
                            .foregroundStyle(BaroMobilePalette.healthColor(for: .moderate))
                            Spacer()
                            if !coordinator.liveActivityManager.areActivitiesEnabled,
                               let url = URL(string: UIApplication.openSettingsURLString) {
                                Button(MobileL10n.t("系统设置", "Settings", lang: lang)) {
                                    openURL(url)
                                }
                                .font(.caption.weight(.semibold))
                            }
                        }
                    }

                    Picker(MobileL10n.t("实时显示模式", "Display Mode", lang: lang), selection: $settings.liveActivityMode) {
                        Text(MobileL10n.t("实时网速 (↓ / ↑)", "Network Speed (↓ / ↑)", lang: lang))
                            .tag(BaroLiveDisplayMode.networkSpeed)
                        Text(MobileL10n.t("核心晴雨 (CPU / RAM)", "System Vitals (CPU / RAM)", lang: lang))
                            .tag(BaroLiveDisplayMode.systemVitals)
                    }
                } header: {
                    Text(MobileL10n.t("灵动岛与锁屏实时活动", "Dynamic Island & Live Activity", lang: lang))
                } footer: {
                    Text(
                        MobileL10n.t(
                            "在带灵动岛的 iPhone 上常驻顶部显示；在 iPhone SE 与 iPad 上显示于锁屏及通知中心顶部。因纯离线无后台驻留，切入后台一段时间后受 iOS 调度会暂停刷新。",
                            "Shows on Dynamic Island on supported iPhones, or on Lock Screen / Notification Center on iPhone SE and iPad. Pure offline design pauses updates shortly after entering background.",
                            lang: lang
                        )
                    )
                }

                Section(MobileL10n.t("仪表盘卡片显示", "Dashboard Cards", lang: lang)) {
                    Toggle(MobileL10n.t("CPU 负载卡片", "CPU Card", lang: lang), isOn: $settings.showCPUCard)
                    Toggle(MobileL10n.t("统一内存卡片", "Memory Card", lang: lang), isOn: $settings.showMemoryCard)
                    Toggle(MobileL10n.t("电池与热状态卡片", "Battery & Thermal Card", lang: lang), isOn: $settings.showThermalBatteryCard)
                    Toggle(MobileL10n.t("网络吞吐卡片", "Network Card", lang: lang), isOn: $settings.showNetworkCard)
                    Toggle(MobileL10n.t("本机存储卡片", "Storage Card", lang: lang), isOn: $settings.showStorageCard)
                    Toggle(MobileL10n.t("气压晴雨表卡片", "Barometer Card", lang: lang), isOn: $settings.showBarometerCard)
                    Toggle(MobileL10n.t("精密水平仪 & 传感卡片", "Level & IMU Card", lang: lang), isOn: $settings.showMotionSensorCard)
                    Toggle(MobileL10n.t("显示、音频与 GPU 卡片", "Display, Audio & GPU Card", lang: lang), isOn: $settings.showMediaDisplayCard)
                    Toggle(MobileL10n.t("设备与能力边界卡片", "Device & Scope Card", lang: lang), isOn: $settings.showDeviceInfoCard)
                }

                Section {
                    Toggle(
                        MobileL10n.t("实时物理气压计（需「运动与健身」权限）", "Live Hardware Barometer (Motion Permission)", lang: lang),
                        isOn: $settings.enableBarometerLiveSensor
                    )
                    .disabled(!canToggleBarometer)

                    if !baro.isAvailable {
                        Text(MobileL10n.t("当前设备或模拟器无物理气压传感器。", "Hardware barometer unavailable on this device/simulator.", lang: lang))
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    } else if baroAuthDenied {
                        HStack {
                            Text(MobileL10n.t("未授予「运动与健身」权限，气压计已停用。", "Motion & Fitness permission denied.", lang: lang))
                                .font(.caption)
                                .foregroundStyle(BaroMobilePalette.healthColor(for: .moderate))
                            Spacer()
                            if let url = URL(string: UIApplication.openSettingsURLString) {
                                Button(MobileL10n.t("系统设置", "Settings", lang: lang)) {
                                    openURL(url)
                                }
                                .font(.caption.weight(.semibold))
                            }
                        }
                    } else if let err = coordinator.barometerLastError {
                        Text(err)
                            .font(.caption)
                            .foregroundStyle(BaroMobilePalette.healthColor(for: .moderate))
                    }
                } header: {
                    Text(MobileL10n.t("扩展硬件传感器", "Optional Hardware Sensor", lang: lang))
                } footer: {
                    Text(MobileL10n.t("默认关闭以保持启动零弹窗；水平仪始终保持独立 30Hz 丝滑响应且零权限弹窗。", "Off by default for zero launch prompts. The 30Hz bubble level works independently with zero permissions.", lang: lang))
                }

                Section(MobileL10n.t("关于 Baro Mobile", "About Baro Mobile", lang: lang)) {
                    LabeledContent(MobileL10n.t("当前设备", "Device", lang: lang), value: spec.deviceModelName)
                    LabeledContent(MobileL10n.t("芯片架构", "Chip", lang: lang), value: spec.chipName)
                    LabeledContent(MobileL10n.t("系统版本", "OS Version", lang: lang), value: spec.osVersionString)
                    LabeledContent(
                        MobileL10n.t("隐私与权限", "Privacy", lang: lang),
                        value: MobileL10n.t("默认零权限（气压计按需授权）· 纯只读 · 不联网", "Default Zero Permissions (Barometer Optional) · Offline", lang: lang)
                    )
                }
            }
            .navigationTitle(MobileL10n.t("偏好设置", "Preferences", lang: lang))
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(MobileL10n.t("完成", "Done", lang: lang)) {
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
        }
    }
}
