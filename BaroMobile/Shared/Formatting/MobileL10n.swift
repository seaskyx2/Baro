import Foundation

public enum MobileAppLanguage: String, CaseIterable, Codable, Sendable, Identifiable {
    case system
    case zhHans = "zh-Hans"
    case en

    public var id: String { rawValue }
}

public enum MobileResolvedLanguage: String, Sendable, Equatable {
    case zhHans
    case en
}

public enum MobileL10n {
    public static func resolve(
        _ preference: MobileAppLanguage,
        preferredLanguages: [String] = Locale.preferredLanguages
    ) -> MobileResolvedLanguage {
        switch preference {
        case .zhHans:
            return .zhHans
        case .en:
            return .en
        case .system:
            if let first = preferredLanguages.first?.lowercased(), first.hasPrefix("zh") {
                return .zhHans
            }
            return .en
        }
    }

    public static func t(_ zh: String, _ en: String, lang: MobileResolvedLanguage) -> String {
        lang == .zhHans ? zh : en
    }

    public static func languageOptionTitle(_ option: MobileAppLanguage, lang: MobileResolvedLanguage) -> String {
        switch option {
        case .system: return t("跟随系统", "Follow System", lang: lang)
        case .zhHans: return "简体中文"
        case .en: return "English"
        }
    }

    public static func pressureDisplayName(_ level: MobileMemoryPressure, lang: MobileResolvedLanguage) -> String {
        switch level {
        case .normal: return t("正常", "Normal", lang: lang)
        case .warning: return t("偏高", "Elevated", lang: lang)
        case .critical: return t("紧张", "Critical", lang: lang)
        }
    }

    public static func thermalDisplayName(_ level: MobileThermalLevel, lang: MobileResolvedLanguage) -> String {
        switch level {
        case .nominal: return t("冷静正常", "Nominal", lang: lang)
        case .fair: return t("轻微温热", "Fair (Warm)", lang: lang)
        case .serious: return t("机身偏热", "Serious (Hot)", lang: lang)
        case .critical: return t("过热降频", "Critical (Throttling)", lang: lang)
        }
    }

    public static func thermalShortName(_ level: MobileThermalLevel, lang: MobileResolvedLanguage) -> String {
        switch level {
        case .nominal: return t("冷静", "Cool", lang: lang)
        case .fair: return t("温热", "Warm", lang: lang)
        case .serious: return t("偏热", "Hot", lang: lang)
        case .critical: return t("过热", "Critical", lang: lang)
        }
    }

    public static func batteryStateTitle(_ state: MobileBatteryState, lang: MobileResolvedLanguage) -> String {
        switch state {
        case .charging: return t("充电中", "Charging", lang: lang)
        case .full: return t("已充满", "Full", lang: lang)
        case .unplugged: return t("使用电池", "On Battery", lang: lang)
        case .simulator: return t("模拟供电", "Simulator", lang: lang)
        case .unknown: return t("未知状态", "Unknown", lang: lang)
        }
    }

    public static func networkTypeTitle(_ type: MobileNetworkType, lang: MobileResolvedLanguage) -> String {
        switch type {
        case .wifi: return "Wi-Fi"
        case .cellular: return t("蜂窝网络", "Cellular", lang: lang)
        case .wired: return t("有线以太网", "Wired", lang: lang)
        case .other: return t("其他网络", "Other", lang: lang)
        case .disconnected: return t("离线", "Offline", lang: lang)
        }
    }
}
