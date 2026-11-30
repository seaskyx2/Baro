import Foundation

public enum BaroLiveDisplayMode: String, CaseIterable, Codable, Sendable, Identifiable {
    case networkSpeed
    case systemVitals

    public var id: String { rawValue }
}

#if os(iOS) && canImport(ActivityKit)
import ActivityKit

public struct BaroLiveAttributes: ActivityAttributes, Sendable {
    public struct ContentState: Codable, Hashable, Sendable {
        public var downloadRateText: String
        public var uploadRateText: String
        public var cpuPercent: Int
        public var memoryPercent: Int
        public var thermalLevelRaw: Int
        public var batteryPercent: Int
        public var isSimulatorBattery: Bool
        public var healthLevelRaw: String
        public var displayMode: BaroLiveDisplayMode
        public var updatedAt: Date

        public init(
            downloadRateText: String,
            uploadRateText: String,
            cpuPercent: Int,
            memoryPercent: Int,
            thermalLevelRaw: Int,
            batteryPercent: Int,
            isSimulatorBattery: Bool,
            healthLevelRaw: String,
            displayMode: BaroLiveDisplayMode,
            updatedAt: Date
        ) {
            self.downloadRateText = downloadRateText
            self.uploadRateText = uploadRateText
            self.cpuPercent = cpuPercent
            self.memoryPercent = memoryPercent
            self.thermalLevelRaw = thermalLevelRaw
            self.batteryPercent = batteryPercent
            self.isSimulatorBattery = isSimulatorBattery
            self.healthLevelRaw = healthLevelRaw
            self.displayMode = displayMode
            self.updatedAt = updatedAt
        }
    }

    public var deviceModelName: String

    public init(deviceModelName: String) {
        self.deviceModelName = deviceModelName
    }
}
#endif
