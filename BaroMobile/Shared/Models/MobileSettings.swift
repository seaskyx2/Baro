import Combine
import Foundation

@MainActor
public final class MobileSettings: ObservableObject {
    private enum Keys {
        static let language = "baro.mobile.language"
        static let refreshInterval = "baro.mobile.refreshInterval"
        static let adaptToLowPower = "baro.mobile.adaptToLowPower"
        static let showCPUCard = "baro.mobile.showCPUCard"
        static let showMemoryCard = "baro.mobile.showMemoryCard"
        static let showThermalBatteryCard = "baro.mobile.showThermalBatteryCard"
        static let showNetworkCard = "baro.mobile.showNetworkCard"
        static let showStorageCard = "baro.mobile.showStorageCard"
        static let showDeviceInfoCard = "baro.mobile.showDeviceInfoCard"
        static let showMotionSensorCard = "baro.mobile.showMotionSensorCard"
        static let showMediaDisplayCard = "baro.mobile.showMediaDisplayCard"
        static let showBarometerCard = "baro.mobile.showBarometerCard"
        static let enableBarometerLiveSensor = "baro.mobile.enableBarometerLiveSensor"
        static let liveActivityMode = "baro.mobile.liveActivityMode"
    }

    private let defaults: UserDefaults

    @Published public var language: MobileAppLanguage {
        didSet { defaults.set(language.rawValue, forKey: Keys.language) }
    }

    @Published public var refreshInterval: TimeInterval {
        didSet {
            let safe = Self.sanitizedDouble(refreshInterval, default: 1.5, range: 0.8...15.0)
            if refreshInterval != safe {
                refreshInterval = safe
                return
            }
            defaults.set(safe, forKey: Keys.refreshInterval)
        }
    }

    @Published public var adaptToLowPower: Bool {
        didSet { defaults.set(adaptToLowPower, forKey: Keys.adaptToLowPower) }
    }

    @Published public var showCPUCard: Bool {
        didSet { defaults.set(showCPUCard, forKey: Keys.showCPUCard) }
    }

    @Published public var showMemoryCard: Bool {
        didSet { defaults.set(showMemoryCard, forKey: Keys.showMemoryCard) }
    }

    @Published public var showThermalBatteryCard: Bool {
        didSet { defaults.set(showThermalBatteryCard, forKey: Keys.showThermalBatteryCard) }
    }

    @Published public var showNetworkCard: Bool {
        didSet { defaults.set(showNetworkCard, forKey: Keys.showNetworkCard) }
    }

    @Published public var showStorageCard: Bool {
        didSet { defaults.set(showStorageCard, forKey: Keys.showStorageCard) }
    }

    @Published public var showDeviceInfoCard: Bool {
        didSet { defaults.set(showDeviceInfoCard, forKey: Keys.showDeviceInfoCard) }
    }

    @Published public var showMotionSensorCard: Bool {
        didSet { defaults.set(showMotionSensorCard, forKey: Keys.showMotionSensorCard) }
    }

    @Published public var showMediaDisplayCard: Bool {
        didSet { defaults.set(showMediaDisplayCard, forKey: Keys.showMediaDisplayCard) }
    }

    @Published public var showBarometerCard: Bool {
        didSet { defaults.set(showBarometerCard, forKey: Keys.showBarometerCard) }
    }

    @Published public var enableBarometerLiveSensor: Bool {
        didSet { defaults.set(enableBarometerLiveSensor, forKey: Keys.enableBarometerLiveSensor) }
    }

    @Published public var liveActivityMode: BaroLiveDisplayMode {
        didSet { defaults.set(liveActivityMode.rawValue, forKey: Keys.liveActivityMode) }
    }

    nonisolated public static func sanitizedDouble(
        _ raw: Double,
        default defaultValue: Double,
        range: ClosedRange<Double>
    ) -> Double {
        guard raw.isFinite, raw > 0 else { return defaultValue }
        return min(range.upperBound, max(range.lowerBound, raw))
    }

    public init(defaults: UserDefaults = .standard) {
        self.defaults = defaults

        if let rawLang = defaults.string(forKey: Keys.language),
           let parsedLang = MobileAppLanguage(rawValue: rawLang) {
            self.language = parsedLang
        } else {
            self.language = .system
        }

        let savedInterval = defaults.double(forKey: Keys.refreshInterval)
        self.refreshInterval = Self.sanitizedDouble(savedInterval, default: 1.5, range: 0.8...15.0)
        self.adaptToLowPower = defaults.object(forKey: Keys.adaptToLowPower) as? Bool ?? true
        self.showCPUCard = defaults.object(forKey: Keys.showCPUCard) as? Bool ?? true
        self.showMemoryCard = defaults.object(forKey: Keys.showMemoryCard) as? Bool ?? true
        self.showThermalBatteryCard = defaults.object(forKey: Keys.showThermalBatteryCard) as? Bool ?? true
        self.showNetworkCard = defaults.object(forKey: Keys.showNetworkCard) as? Bool ?? true
        self.showStorageCard = defaults.object(forKey: Keys.showStorageCard) as? Bool ?? true
        self.showDeviceInfoCard = defaults.object(forKey: Keys.showDeviceInfoCard) as? Bool ?? true
        self.showMotionSensorCard = defaults.object(forKey: Keys.showMotionSensorCard) as? Bool ?? true
        self.showMediaDisplayCard = defaults.object(forKey: Keys.showMediaDisplayCard) as? Bool ?? true
        self.showBarometerCard = defaults.object(forKey: Keys.showBarometerCard) as? Bool ?? true
        self.enableBarometerLiveSensor = defaults.object(forKey: Keys.enableBarometerLiveSensor) as? Bool ?? false
        if let rawLive = defaults.string(forKey: Keys.liveActivityMode),
           let parsedLive = BaroLiveDisplayMode(rawValue: rawLive) {
            self.liveActivityMode = parsedLive
        } else {
            self.liveActivityMode = .networkSpeed
        }
    }

    public var resolvedLanguage: MobileResolvedLanguage {
        MobileL10n.resolve(language)
    }
}
