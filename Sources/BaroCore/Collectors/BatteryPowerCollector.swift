import Foundation
import IOKit
import IOKit.ps

/// 监听 macOS 电源插拔变化（AC ↔ Battery 切换瞬间毫秒级唤醒），纯只读事件通知
public final class PowerSourceChangeMonitor: @unchecked Sendable {
    private final class CallbackContext {
        let handler: @Sendable () -> Void
        init(handler: @escaping @Sendable () -> Void) {
            self.handler = handler
        }
    }

    private struct CleanupPayload: @unchecked Sendable {
        let source: CFRunLoopSource?
        let rawPtr: UnsafeMutableRawPointer?

        func performOnMainRunLoop() {
            if let source {
                CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
                CFRunLoopSourceInvalidate(source)
            }
            if let rawPtr {
                Unmanaged<CallbackContext>.fromOpaque(rawPtr).release()
            }
        }
    }

    private let stateLock = NSLock()
    private var runLoopSource: CFRunLoopSource?
    private var contextPointer: UnsafeMutableRawPointer?

    public init(onChange: @escaping @Sendable () -> Void) {
        let ctx = CallbackContext(handler: onChange)
        let rawPtr = Unmanaged.passRetained(ctx).toOpaque()
        let callback: IOPowerSourceCallbackType = { raw in
            guard let raw else { return }
            let box = Unmanaged<CallbackContext>.fromOpaque(raw).takeUnretainedValue()
            box.handler()
        }
        if let source = IOPSNotificationCreateRunLoopSource(callback, rawPtr)?.takeRetainedValue() {
            stateLock.lock()
            self.contextPointer = rawPtr
            self.runLoopSource = source
            stateLock.unlock()
            CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        } else {
            Unmanaged<CallbackContext>.fromOpaque(rawPtr).release()
        }
    }

    /// 幂等停用并保证 RunLoop 源移除及非托管指针释放在主线程串行完成，防止跨线程析构 UAF
    public func invalidate() {
        stateLock.lock()
        let source = runLoopSource
        let rawPtr = contextPointer
        runLoopSource = nil
        contextPointer = nil
        stateLock.unlock()

        guard source != nil || rawPtr != nil else { return }
        let payload = CleanupPayload(source: source, rawPtr: rawPtr)
        if Thread.isMainThread {
            payload.performOnMainRunLoop()
        } else {
            DispatchQueue.main.async {
                payload.performOnMainRunLoop()
            }
        }
    }

    deinit {
        invalidate()
    }
}

public final class BatteryPowerCollector: @unchecked Sendable {
    /// 启动时只读探测设备是否实际装配了内置电池（供布局初始化固定形态）
    public static func detectInternalBatteryInstalled() -> Bool {
        guard let matching = IOServiceMatching("AppleSmartBattery") else { return false }
        let service = IOServiceGetMatchingService(kIOMainPortDefault, matching)
        guard service != 0 else { return false }
        defer { IOObjectRelease(service) }

        var propsUnmanaged: Unmanaged<CFMutableDictionary>?
        guard IORegistryEntryCreateCFProperties(service, &propsUnmanaged, kCFAllocatorDefault, 0) == KERN_SUCCESS,
              let props = propsUnmanaged?.takeRetainedValue() as? [String: Any] else {
            return false
        }
        let installed = (props["BatteryInstalled"] as? Bool) ?? true
        let maxCap = (props["MaxCapacity"] as? NSNumber)?.doubleValue ?? 0
        let rawMax = (props["AppleRawMaxCapacity"] as? NSNumber)?.doubleValue ?? 0
        return installed && (maxCap > 0 || rawMax > 0)
    }

    private let hidLock = NSLock()
    private var lastHIDSampleAt: Date?
    private var cachedPeripherals: [HIDPeripheralBattery] = []

    public init() {}

    public func sample(smcPowerFlow: SMCPowerFlowReading? = nil) -> BatteryPowerSnapshot {
        let peripherals = cachedOrFreshHIDPeripherals(minInterval: 8.0)
        if let battery = readInternalSmartBattery(peripherals: peripherals, smcPowerFlow: smcPowerFlow) {
            return battery
        }
        let sysWatts = smcPowerFlow?.systemLoadWatts ?? 0
        return BatteryPowerSnapshot(
            hasInternalBattery: false,
            chargePercent: 0,
            isCharging: false,
            isPluggedIn: true,
            powerWatts: sysWatts,
            healthPercent: 100,
            cycleCount: 0,
            temperatureCelsius: nil,
            timeRemainingMinutes: nil,
            adapterWatts: nil,
            adapterInputWatts: smcPowerFlow?.adapterInputWatts,
            systemLoadWatts: smcPowerFlow?.systemLoadWatts,
            isRealTimePowerFlow: smcPowerFlow?.systemLoadWatts != nil,
            powerSource: .acPower,
            peripherals: peripherals
        )
    }

    /// 解析 AppleSmartBattery 属性字典（结合实时 SMC Power Flow，抽离为纯函数便于单元测试）
    public static func parseSmartBatteryProperties(
        _ props: [String: Any],
        peripherals: [HIDPeripheralBattery] = [],
        smcPowerFlow: SMCPowerFlowReading? = nil
    ) -> BatteryPowerSnapshot {
        let batteryInstalled = (props["BatteryInstalled"] as? Bool) ?? true
        let currentCap = (props["CurrentCapacity"] as? NSNumber)?.doubleValue ?? 0
        let maxCap = (props["MaxCapacity"] as? NSNumber)?.doubleValue ?? 0
        let appleRawCurrent = (props["AppleRawCurrentCapacity"] as? NSNumber)?.doubleValue
        let appleRawMax = (props["AppleRawMaxCapacity"] as? NSNumber)?.doubleValue
        let designCap = (props["DesignCapacity"] as? NSNumber)?.doubleValue ?? 0

        let telemetry = props["PowerTelemetryData"] as? [String: Any]
        let telemetrySystemPowerInW: Double? = {
            guard let raw = (telemetry?["SystemPowerIn"] as? NSNumber)?.doubleValue, raw >= 0 else { return nil }
            let watts = raw / 1_000.0
            return watts.isFinite ? watts : nil
        }()
        let telemetrySystemLoadW: Double? = {
            guard let raw = (telemetry?["SystemLoad"] as? NSNumber)?.doubleValue, raw > 0 else { return nil }
            let watts = raw / 1_000.0
            return watts.isFinite ? watts : nil
        }()
        let telemetryBatteryW: Double? = {
            guard let rawInt64 = (telemetry?["BatteryPower"] as? NSNumber)?.int64Value else { return nil }
            let watts = Double(rawInt64) / 1_000.0
            return (watts.isFinite && abs(watts) <= 250.0) ? watts : nil
        }()

        // 台式机（如 Mac mini）也可能注册 AppleSmartBattery 节点，但 BatteryInstalled = false 且容量为 0
        if !batteryInstalled || (maxCap <= 0 && (appleRawMax ?? 0) <= 0) {
            let liveLoad = smcPowerFlow?.systemLoadWatts ?? telemetrySystemLoadW ?? telemetrySystemPowerInW
            return BatteryPowerSnapshot(
                hasInternalBattery: false,
                chargePercent: 0,
                isCharging: false,
                isPluggedIn: true,
                powerWatts: liveLoad ?? 0,
                healthPercent: 100,
                cycleCount: 0,
                temperatureCelsius: nil,
                timeRemainingMinutes: nil,
                adapterWatts: nil,
                adapterInputWatts: smcPowerFlow?.adapterInputWatts ?? telemetrySystemPowerInW,
                systemLoadWatts: liveLoad,
                isRealTimePowerFlow: smcPowerFlow?.systemLoadWatts != nil,
                powerSource: .acPower,
                peripherals: peripherals
            )
        }

        let chargePercent: Double
        if let rawCur = appleRawCurrent, let rawMax = appleRawMax, rawMax > 0 {
            chargePercent = min(100, max(0, rawCur / rawMax * 100.0))
        } else if maxCap > 0 {
            chargePercent = min(100, max(0, currentCap / maxCap * 100.0))
        } else {
            chargePercent = min(100, max(0, currentCap))
        }

        let healthPercent: Double
        if let rawMax = appleRawMax, designCap > 0 {
            healthPercent = min(100, max(0, rawMax / designCap * 100.0))
        } else if designCap > 0, maxCap > 100 {
            healthPercent = min(100, max(0, maxCap / designCap * 100.0))
        } else {
            healthPercent = 100
        }

        let externalConnected = (props["ExternalConnected"] as? Bool) ?? false
        let rawIsCharging = (props["IsCharging"] as? Bool) ?? false
        let isCharging = externalConnected && rawIsCharging
        let cycleCount = (props["CycleCount"] as? NSNumber)?.intValue ?? 0

        let voltageMV = (props["Voltage"] as? NSNumber)?.doubleValue ?? 0
        let rawAmperage = (props["InstantAmperage"] as? NSNumber)?.int64Value ?? 0
        let gaugeWatts = (voltageMV * Double(rawAmperage)) / 1_000_000.0

        let tempRaw = (props["Temperature"] as? NSNumber)?.doubleValue
        let tempC = tempRaw.map { $0 / 100.0 }

        var timeRemaining: Int?
        if let mins = (props["TimeRemaining"] as? NSNumber)?.intValue, mins > 0, mins < 6000 {
            timeRemaining = mins
        }

        var adapterWatts: Int?
        var adapterVoltageVolts: Double?
        var adapterCurrentAmps: Double?
        if externalConnected, let adapter = props["AdapterDetails"] as? [String: Any] {
            if let watts = (adapter["Watts"] as? NSNumber)?.intValue, watts > 0 {
                adapterWatts = watts
            }
            if let rawV = (adapter["AdapterVoltage"] as? NSNumber)?.doubleValue, rawV > 0 {
                adapterVoltageVolts = rawV >= 60.0 ? rawV / 1_000.0 : rawV
            }
            if let rawA = (adapter["Current"] as? NSNumber)?.doubleValue, rawA > 0 {
                adapterCurrentAmps = rawA > 15.0 ? rawA / 1_000.0 : rawA
            }
        }

        let resolvedAdapterInputWatts: Double?
        let resolvedSystemLoadWatts = smcPowerFlow?.systemLoadWatts ?? telemetrySystemLoadW
        let resolvedBatteryWatts: Double
        let hasRealtimeSMC: Bool

        if externalConnected {
            resolvedAdapterInputWatts = smcPowerFlow?.adapterInputWatts ?? telemetrySystemPowerInW
            hasRealtimeSMC = (smcPowerFlow?.batteryNetWatts != nil)
                || (smcPowerFlow?.adapterInputWatts != nil)
                || (smcPowerFlow?.systemLoadWatts != nil)

            if let smcBat = smcPowerFlow?.batteryNetWatts {
                if isCharging, smcBat < -1.0,
                   let pdtr = smcPowerFlow?.adapterInputWatts,
                   let pstr = smcPowerFlow?.systemLoadWatts,
                   pdtr > pstr + 1.0 {
                    resolvedBatteryWatts = pdtr - pstr
                } else {
                    resolvedBatteryWatts = smcBat
                }
            } else if let pdtr = smcPowerFlow?.adapterInputWatts, let pstr = smcPowerFlow?.systemLoadWatts {
                if !isCharging {
                    // 未在充电时转换损耗会导致 pdtr - pstr 为正，严格归零防旁路高负载误报「充电中」
                    resolvedBatteryWatts = (pdtr - pstr) <= -1.5 ? (pdtr - pstr) : 0.0
                } else {
                    resolvedBatteryWatts = pdtr - pstr
                }
            } else if let tb = telemetryBatteryW, (isCharging || tb <= 1.0) {
                resolvedBatteryWatts = tb
            } else if !isCharging && gaugeWatts > 1.0 {
                // IORegistry InstantAmperage 滞后时屏蔽“未在充电却报正功率”的虚值
                resolvedBatteryWatts = 0.0
            } else {
                resolvedBatteryWatts = gaugeWatts
            }
        } else {
            // 拔掉电源后严格过滤物理上不可能的适配器功耗与正充电功率
            resolvedAdapterInputWatts = nil
            hasRealtimeSMC = (smcPowerFlow?.batteryNetWatts != nil) || (smcPowerFlow?.systemLoadWatts != nil)

            if let smcBat = smcPowerFlow?.batteryNetWatts, smcBat <= 0.1 {
                resolvedBatteryWatts = min(0.0, smcBat)
            } else if let sysLoad = smcPowerFlow?.systemLoadWatts, sysLoad > 0 {
                resolvedBatteryWatts = -sysLoad
            } else if let tb = telemetryBatteryW, tb <= 0 {
                resolvedBatteryWatts = tb
            } else if gaugeWatts <= 0 {
                resolvedBatteryWatts = gaugeWatts
            } else if let sysLoad = telemetrySystemLoadW, sysLoad > 0 {
                resolvedBatteryWatts = -sysLoad
            } else {
                resolvedBatteryWatts = 0.0
            }
        }

        let sourceKind: PowerSourceKind = externalConnected ? .powerAdapter : .internalBattery

        return BatteryPowerSnapshot(
            hasInternalBattery: true,
            chargePercent: chargePercent,
            isCharging: isCharging,
            isPluggedIn: externalConnected,
            powerWatts: resolvedBatteryWatts,
            healthPercent: healthPercent,
            cycleCount: cycleCount,
            temperatureCelsius: tempC,
            timeRemainingMinutes: timeRemaining,
            adapterWatts: adapterWatts,
            adapterVoltageVolts: adapterVoltageVolts,
            adapterCurrentAmps: adapterCurrentAmps,
            adapterInputWatts: resolvedAdapterInputWatts,
            systemLoadWatts: resolvedSystemLoadWatts,
            isRealTimePowerFlow: hasRealtimeSMC,
            powerSource: sourceKind,
            peripherals: peripherals
        )
    }

    private func readInternalSmartBattery(
        peripherals: [HIDPeripheralBattery],
        smcPowerFlow: SMCPowerFlowReading?
    ) -> BatteryPowerSnapshot? {
        guard let matching = IOServiceMatching("AppleSmartBattery") else { return nil }
        let service = IOServiceGetMatchingService(kIOMainPortDefault, matching)
        guard service != 0 else { return nil }
        defer { IOObjectRelease(service) }

        var propsUnmanaged: Unmanaged<CFMutableDictionary>?
        guard IORegistryEntryCreateCFProperties(service, &propsUnmanaged, kCFAllocatorDefault, 0) == KERN_SUCCESS,
              let props = propsUnmanaged?.takeRetainedValue() as? [String: Any] else {
            return nil
        }

        return Self.parseSmartBatteryProperties(props, peripherals: peripherals, smcPowerFlow: smcPowerFlow)
    }

    private func cachedOrFreshHIDPeripherals(minInterval: TimeInterval) -> [HIDPeripheralBattery] {
        let now = Date()
        hidLock.lock()
        let last = lastHIDSampleAt
        let cached = cachedPeripherals
        hidLock.unlock()

        if let last, now.timeIntervalSince(last) < minInterval {
            return cached
        }
        let fresh = readHIDPeripherals()
        hidLock.lock()
        lastHIDSampleAt = now
        cachedPeripherals = fresh
        hidLock.unlock()
        return fresh
    }

    /// 免蓝牙弹窗读取苹果蓝牙外设电量
    private func readHIDPeripherals() -> [HIDPeripheralBattery] {
        guard let matching = IOServiceMatching("AppleDeviceManagementHIDEventService") else {
            return []
        }
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, matching, &iterator) == KERN_SUCCESS else {
            return []
        }
        defer { IOObjectRelease(iterator) }

        var list: [HIDPeripheralBattery] = []
        var seen = Set<String>()

        var service = IOIteratorNext(iterator)
        while service != 0 {
            defer {
                IOObjectRelease(service)
                service = IOIteratorNext(iterator)
            }
            guard let batteryObj = IORegistryEntryCreateCFProperty(service, "BatteryPercent" as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue(),
                  let percent = (batteryObj as? NSNumber)?.intValue else {
                continue
            }
            let product = (IORegistryEntryCreateCFProperty(service, "Product" as CFString, kCFAllocatorDefault, 0)?.takeRetainedValue() as? String) ?? "Apple HID"
            let key = "\(product)-\(percent)"
            if !seen.contains(key) {
                seen.insert(key)
                list.append(HIDPeripheralBattery(name: product, percent: max(0, min(100, percent))))
            }
        }
        return list
    }
}
