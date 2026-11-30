import Foundation
#if canImport(UIKit)
import UIKit
#endif

public final class MobileBatteryThermalCollector: Sendable {
    public init() {}

    @MainActor
    public func sample() -> MobileBatteryThermalSnapshot {
        let processInfo = ProcessInfo.processInfo
        let thermal = MobileThermalLevel(processThermalState: processInfo.thermalState)
        let isLowPower = processInfo.isLowPowerModeEnabled

        #if canImport(UIKit)
        #if targetEnvironment(simulator)
        return MobileBatteryThermalSnapshot(
            batteryPercent: 100.0,
            batteryState: .simulator,
            isLowPowerMode: isLowPower,
            thermalLevel: thermal
        )
        #else
        let device = UIDevice.current
        if !device.isBatteryMonitoringEnabled {
            device.isBatteryMonitoringEnabled = true
        }
        let rawLevel = device.batteryLevel
        let mappedState: MobileBatteryState
        let percent: Double

        if rawLevel < 0 {
            // 真机首次启用监控瞬间或状态未就绪时回落为 unknown，避免误报 SIM 100%
            mappedState = .unknown
            percent = 0.0
        } else {
            percent = min(100.0, max(0.0, Double(rawLevel) * 100.0))
            switch device.batteryState {
            case .charging: mappedState = .charging
            case .full: mappedState = .full
            case .unplugged: mappedState = .unplugged
            case .unknown: mappedState = .unknown
            @unknown default: mappedState = .unknown
            }
        }

        return MobileBatteryThermalSnapshot(
            batteryPercent: percent,
            batteryState: mappedState,
            isLowPowerMode: isLowPower,
            thermalLevel: thermal
        )
        #endif
        #else
        return MobileBatteryThermalSnapshot(
            batteryPercent: 100.0,
            batteryState: .simulator,
            isLowPowerMode: isLowPower,
            thermalLevel: thermal
        )
        #endif
    }
}
