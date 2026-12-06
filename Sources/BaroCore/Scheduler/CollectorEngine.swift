import Foundation

public struct MenuBarRenderData: Sendable, Equatable {
    public var cpuPercent: Double
    public var memoryPercent: Double
    public var memoryPressure: MemoryPressureLevel
    public var diskFreeBytes: UInt64?
    public var diskUsedPercent: Double?
    public var uploadBytesPerSec: Double
    public var downloadBytesPerSec: Double
    public var temperatureCelsius: Double?
    public var packageWatts: Double
    public var isPowerAvailable: Bool
    public var healthLevel: HealthLevel
    public var topCPUAppPath: String?
    public var cpuSparklinePoints: [Double]

    public init(
        cpuPercent: Double,
        memoryPercent: Double,
        memoryPressure: MemoryPressureLevel,
        diskFreeBytes: UInt64? = nil,
        diskUsedPercent: Double? = nil,
        uploadBytesPerSec: Double,
        downloadBytesPerSec: Double,
        temperatureCelsius: Double?,
        packageWatts: Double,
        isPowerAvailable: Bool,
        healthLevel: HealthLevel,
        topCPUAppPath: String?,
        cpuSparklinePoints: [Double]
    ) {
        self.cpuPercent = cpuPercent
        self.memoryPercent = memoryPercent
        self.memoryPressure = memoryPressure
        self.diskFreeBytes = diskFreeBytes
        self.diskUsedPercent = diskUsedPercent
        self.uploadBytesPerSec = uploadBytesPerSec
        self.downloadBytesPerSec = downloadBytesPerSec
        self.temperatureCelsius = temperatureCelsius
        self.packageWatts = packageWatts
        self.isPowerAvailable = isPowerAvailable
        self.healthLevel = healthLevel
        self.topCPUAppPath = topCPUAppPath
        self.cpuSparklinePoints = cpuSparklinePoints
    }

    public static let empty = MenuBarRenderData(
        cpuPercent: 0,
        memoryPercent: 0,
        memoryPressure: .normal,
        diskFreeBytes: nil,
        diskUsedPercent: nil,
        uploadBytesPerSec: 0,
        downloadBytesPerSec: 0,
        temperatureCelsius: nil,
        packageWatts: 0,
        isPowerAvailable: false,
        healthLevel: .calm,
        topCPUAppPath: nil,
        cpuSparklinePoints: []
    )
}

/// 纯 Foundation 硬件采集引擎（零 AppKit / 零通知框架依赖，可在 CLI、测试或扩展中无头运行）
public final class CollectorEngine: @unchecked Sendable {
    public let cpu = CPUCollector()
    public let memory = MemoryCollector()
    public let network = NetworkCollector()
    public let disk = DiskCollector()
    public let batteryPower = BatteryPowerCollector()
    public let siliconPower = AppleSiliconPowerCollector()
    public let thermalFan = ThermalFanCollector()
    public let sleepAssertion = SleepAssertionCollector()
    public let processAggregator = ProcessAggregatorCollector()
    public let hardwareMedia = HardwareMediaCollector()

    private let throttleLock = NSLock()
    private var lastDiskSampleAt: Date?
    private var cachedDiskSnapshot: DiskSnapshot = .empty
    private var lastColdVolumeSampleAt: Date?
    private var cachedColdVolumeSnapshot: DiskSnapshot = .empty
    private var lastBatterySampleAt: Date?
    private var cachedBatterySnapshot: BatteryPowerSnapshot = .empty
    private var batteryCacheGeneration: UInt64 = 0
    private var lastSleepSampleAt: Date?
    private var cachedSleepBlockers: [SleepBlocker] = []
    private var lastHardwareMediaSampleAt: Date?
    private var cachedHardwareMedia: HardwareMediaStatusSnapshot = .empty
    private var lastProcessSampleAt: Date?
    private var cachedTopCPU: [AggregatedAppUsage] = []
    private var cachedTopMemory: [AggregatedAppUsage] = []
    private var processSampleCountInHot = 0

    public init() {}

    public func resetAllBaselines() {
        cpu.resetBaseline()
        network.resetBaseline()
        disk.resetBaseline()
        siliconPower.resetBaseline()
        processAggregator.resetBaseline()

        throttleLock.lock()
        lastDiskSampleAt = nil
        lastColdVolumeSampleAt = nil
        lastBatterySampleAt = nil
        batteryCacheGeneration &+= 1
        lastSleepSampleAt = nil
        lastHardwareMediaSampleAt = nil
        lastProcessSampleAt = nil
        processSampleCountInHot = 0
        throttleLock.unlock()
    }

    public func resetHotProcessThrottle() {
        processAggregator.resetBaseline()
        throttleLock.lock()
        lastProcessSampleAt = nil
        processSampleCountInHot = 0
        throttleLock.unlock()
    }

    public func invalidateBatteryCache() {
        throttleLock.lock()
        lastBatterySampleAt = nil
        batteryCacheGeneration &+= 1
        throttleLock.unlock()
    }

    public func sampleCold(
        previous: SystemSnapshot = .empty,
        needCPU: Bool,
        needMemory: Bool,
        needDisk: Bool = false,
        needNetwork: Bool,
        needThermal: Bool,
        needPower: Bool,
        needBattery: Bool = false,
        includeProcesses: Bool = false
    ) -> SystemSnapshot {
        // 每次冷态构建干净快照：未开启采样的模块置为 .empty，绝不残留收起面板前的旧瞬时峰值
        var next = SystemSnapshot.empty
        next.timestamp = Date()
        next.uptimeSeconds = HostInfoReader.uptimeSeconds()

        if includeProcesses {
            let procs = cachedOrFreshProcesses(minInterval: 3.0)
            next.topCPUApps = procs.topCPU
            next.topMemoryApps = procs.topMemory
        }

        if needCPU {
            next.cpu = cpu.sample()
        }
        if needMemory {
            next.memory = memory.sample()
        }
        if needDisk {
            next.disk = cachedOrFreshColdVolumes(minInterval: 20.0)
        }
        if needNetwork {
            next.network = network.sample(includeInterfaceDetails: false)
        }
        if needThermal {
            next.thermalFan = thermalFan.sample()
        }
        if needBattery {
            next.batteryPower = cachedOrFreshBattery(minInterval: 15.0)
        }
        if needPower {
            next.siliconPower = resolveSiliconPower(
                hasSampledBattery: needBattery,
                sampledBattery: next.batteryPower,
                allowSyncedBatteryLoad: false,
                bypassThrottle: false
            )
        }
        return next
    }

    public func sampleHot(
        includeCPU: Bool = true,
        includeMemory: Bool = true,
        includeNetwork: Bool = true,
        includeDisk: Bool = true,
        includeBattery: Bool = true,
        includeSiliconPower: Bool = true,
        includeThermal: Bool = true,
        includeProcesses: Bool = true,
        includeHardwareMedia: Bool = true,
        bypassThrottle: Bool = false
    ) -> SystemSnapshot {
        let cpuSnap = includeCPU ? cpu.sample() : .empty
        let memSnap = includeMemory ? memory.sample() : .empty
        let netSnap = includeNetwork ? network.sample(includeInterfaceDetails: true) : .empty
        let diskSnap = includeDisk ? (bypassThrottle ? disk.sample() : cachedOrFreshDisk(minInterval: 4.0)) : .empty
        let batSnap = includeBattery
            ? (bypassThrottle ? batteryPower.sample(smcPowerFlow: thermalFan.readPowerFlow()) : cachedOrFreshBattery(minInterval: 0.5))
            : .empty
        let powerSnap = includeSiliconPower
            ? resolveSiliconPower(
                hasSampledBattery: includeBattery,
                sampledBattery: batSnap,
                allowSyncedBatteryLoad: true,
                bypassThrottle: bypassThrottle
            )
            : .empty
        let thermalSnap = includeThermal ? thermalFan.sample() : .empty
        let sleepBlockers = bypassThrottle ? sleepAssertion.sample() : cachedOrFreshSleepBlockers(minInterval: 6.0)
        let hwMediaSnap = includeHardwareMedia
            ? (bypassThrottle ? hardwareMedia.sample() : cachedOrFreshHardwareMedia(minInterval: 4.0))
            : .empty
        let procs = includeProcesses
            ? (bypassThrottle ? processAggregator.sample(limit: 5) : cachedOrFreshProcesses(minInterval: 3.0))
            : (topCPU: [], topMemory: [])

        return SystemSnapshot(
            timestamp: Date(),
            uptimeSeconds: HostInfoReader.uptimeSeconds(),
            cpu: cpuSnap,
            memory: memSnap,
            network: netSnap,
            disk: diskSnap,
            batteryPower: batSnap,
            siliconPower: powerSnap,
            thermalFan: thermalSnap,
            sleepBlockers: sleepBlockers,
            topCPUApps: procs.topCPU,
            topMemoryApps: procs.topMemory,
            hardwareMedia: hwMediaSnap
        )
    }

    private func resolveSiliconPower(
        hasSampledBattery: Bool,
        sampledBattery: BatteryPowerSnapshot,
        allowSyncedBatteryLoad: Bool,
        bypassThrottle: Bool
    ) -> AppleSiliconPowerSnapshot {
        var powerSnap = siliconPower.sample()
        // 首帧建立 IOReport 基准期间不回退整机墙插功率，防止折线首点产生 20–45W 假尖峰
        if powerSnap.isWarmingUp {
            return powerSnap
        }
        if powerSnap.cpuWatts == 0 && powerSnap.aneWatts == 0 && powerSnap.dramWatts == 0 {
            if allowSyncedBatteryLoad, hasSampledBattery, let syncedLoad = sampledBattery.systemLoadWatts, syncedLoad > 0.1 {
                powerSnap.packageWatts = syncedLoad
            } else if let smcWatts = thermalFan.readSystemPowerWatts() {
                powerSnap.packageWatts = smcWatts
            } else {
                let batSnap = hasSampledBattery
                    ? sampledBattery
                    : (bypassThrottle ? batteryPower.sample(smcPowerFlow: thermalFan.readPowerFlow()) : cachedOrFreshBattery(minInterval: 10.0))
                if !batSnap.hasInternalBattery && batSnap.powerWatts > 0 {
                    powerSnap.packageWatts = batSnap.powerWatts
                }
            }
            powerSnap.isAvailable = powerSnap.isAvailable || powerSnap.packageWatts > 0
        }
        return powerSnap
    }

    private func cachedOrFreshDisk(minInterval: TimeInterval) -> DiskSnapshot {
        let now = Date()
        throttleLock.lock()
        let last = lastDiskSampleAt
        let cached = cachedDiskSnapshot
        throttleLock.unlock()

        if let last, now.timeIntervalSince(last) < minInterval {
            return cached
        }
        let fresh = disk.sample()
        throttleLock.lock()
        lastDiskSampleAt = now
        cachedDiskSnapshot = fresh
        cachedColdVolumeSnapshot = fresh
        lastColdVolumeSampleAt = now
        throttleLock.unlock()
        return fresh
    }

    private func cachedOrFreshColdVolumes(minInterval: TimeInterval) -> DiskSnapshot {
        let now = Date()
        throttleLock.lock()
        let last = lastColdVolumeSampleAt
        let cached = cachedColdVolumeSnapshot
        throttleLock.unlock()

        if let last, now.timeIntervalSince(last) < minInterval, !cached.volumes.isEmpty {
            return cached
        }
        let fresh = disk.sampleVolumesOnly()
        throttleLock.lock()
        lastColdVolumeSampleAt = now
        cachedColdVolumeSnapshot = fresh
        throttleLock.unlock()
        return fresh
    }

    private func cachedOrFreshBattery(minInterval: TimeInterval) -> BatteryPowerSnapshot {
        let now = Date()
        throttleLock.lock()
        let last = lastBatterySampleAt
        let cached = cachedBatterySnapshot
        let capturedGen = batteryCacheGeneration
        throttleLock.unlock()

        if let last, now.timeIntervalSince(last) < minInterval {
            return cached
        }
        let fresh = batteryPower.sample(smcPowerFlow: thermalFan.readPowerFlow())
        throttleLock.lock()
        // 仅当采样期间未发生电源插拔失效标记，才写回缓存，防止旧采样覆盖失效通知
        if capturedGen == batteryCacheGeneration {
            lastBatterySampleAt = Date()
            cachedBatterySnapshot = fresh
        }
        throttleLock.unlock()
        return fresh
    }

    private func cachedOrFreshSleepBlockers(minInterval: TimeInterval) -> [SleepBlocker] {
        let now = Date()
        throttleLock.lock()
        let last = lastSleepSampleAt
        let cached = cachedSleepBlockers
        throttleLock.unlock()

        if let last, now.timeIntervalSince(last) < minInterval {
            return cached
        }
        let fresh = sleepAssertion.sample()
        throttleLock.lock()
        lastSleepSampleAt = now
        cachedSleepBlockers = fresh
        throttleLock.unlock()
        return fresh
    }

    private func cachedOrFreshHardwareMedia(minInterval: TimeInterval) -> HardwareMediaStatusSnapshot {
        let now = Date()
        throttleLock.lock()
        let last = lastHardwareMediaSampleAt
        let cached = cachedHardwareMedia
        throttleLock.unlock()

        if let last, now.timeIntervalSince(last) < minInterval {
            return cached
        }
        let fresh = hardwareMedia.sample()
        throttleLock.lock()
        lastHardwareMediaSampleAt = now
        cachedHardwareMedia = fresh
        throttleLock.unlock()
        return fresh
    }

    private func cachedOrFreshProcesses(minInterval: TimeInterval) -> (topCPU: [AggregatedAppUsage], topMemory: [AggregatedAppUsage]) {
        let now = Date()
        throttleLock.lock()
        let last = lastProcessSampleAt
        let countInHot = processSampleCountInHot
        let cached = (cachedTopCPU, cachedTopMemory)
        throttleLock.unlock()

        // 前两轮（建立基准 + 首次出 CPU 差分）立即采样，后续按 minInterval 节流降低扫描开销
        if countInHot >= 2, let last, now.timeIntervalSince(last) < minInterval {
            return cached
        }

        let fresh = processAggregator.sample(limit: 5)
        throttleLock.lock()
        lastProcessSampleAt = now
        cachedTopCPU = fresh.topCPU
        cachedTopMemory = fresh.topMemory
        processSampleCountInHot = countInHot + 1
        throttleLock.unlock()
        return fresh
    }
}
