import Darwin
import Foundation

public final class MobileCPUCollector: @unchecked Sendable {
    public struct CoreTicks: Sendable, Equatable {
        public let user: UInt32
        public let system: UInt32
        public let idle: UInt32
        public let nice: UInt32

        public init(user: UInt32, system: UInt32, idle: UInt32, nice: UInt32) {
            self.user = user
            self.system = system
            self.idle = idle
            self.nice = nice
        }
    }

    private let lock = NSLock()
    private var previousTicks: [CoreTicks] = []
    private var previousTaskSample: (userSeconds: Double, systemSeconds: Double, uptime: TimeInterval)?
    private let pCoreCount: Int
    private let eCoreCount: Int

    public init() {
        self.pCoreCount = Int(DeviceSpecReader.sysctlInt32("hw.perflevel0.logicalcpu") ?? 0)
        self.eCoreCount = Int(DeviceSpecReader.sysctlInt32("hw.perflevel1.logicalcpu") ?? 0)
    }

    public func resetBaseline() {
        lock.lock()
        previousTicks.removeAll()
        previousTaskSample = nil
        lock.unlock()
    }

    /// 32 位无符号 CPU tick 差分（兼容跨 2^31 符号位翻转与 2^32 自然回绕）
    public static func computeCoreTickDelta(
        current: CoreTicks,
        previous: CoreTicks
    ) -> (user: UInt64, system: UInt64, idle: UInt64, nice: UInt64) {
        (
            user: UInt64(current.user &- previous.user),
            system: UInt64(current.system &- previous.system),
            idle: UInt64(current.idle &- previous.idle),
            nice: UInt64(current.nice &- previous.nice)
        )
    }

    public func sample() -> MobileCPUSnapshot {
        lock.lock()
        defer { lock.unlock() }

        var numCPUs: natural_t = 0
        var cpuInfo: processor_info_array_t?
        var numCPUInfo: mach_msg_type_number_t = 0

        let result = host_processor_info(
            DeviceSpecReader.machHostPort,
            PROCESSOR_CPU_LOAD_INFO,
            &numCPUs,
            &cpuInfo,
            &numCPUInfo
        )

        guard result == KERN_SUCCESS, let info = cpuInfo else {
            return sampleTaskFallback()
        }

        defer {
            let byteCount = vm_size_t(numCPUInfo) * vm_size_t(MemoryLayout<integer_t>.stride)
            vm_deallocate(mach_task_self_, vm_address_t(bitPattern: info), byteCount)
        }

        let coreCount = Int(numCPUs)
        let stridePerCore = Int(CPU_STATE_MAX)
        guard coreCount > 0, Int(numCPUInfo) >= coreCount * stridePerCore else {
            return sampleTaskFallback()
        }

        var currentTicks: [CoreTicks] = []
        currentTicks.reserveCapacity(coreCount)

        for i in 0..<coreCount {
            let base = i * stridePerCore
            let user = UInt32(bitPattern: info[base + Int(CPU_STATE_USER)])
            let system = UInt32(bitPattern: info[base + Int(CPU_STATE_SYSTEM)])
            let idle = UInt32(bitPattern: info[base + Int(CPU_STATE_IDLE)])
            let nice = UInt32(bitPattern: info[base + Int(CPU_STATE_NICE)])
            currentTicks.append(CoreTicks(user: user, system: system, idle: idle, nice: nice))
        }

        guard previousTicks.count == currentTicks.count else {
            previousTicks = currentTicks
            let cores = (0..<coreCount).map { idx in
                MobileCoreLoad(id: idx, kind: coreKind(for: idx, totalCores: coreCount), usagePercent: 0)
            }
            return MobileCPUSnapshot(
                totalUsagePercent: 0,
                userPercent: 0,
                systemPercent: 0,
                pCoreUsagePercent: 0,
                eCoreUsagePercent: 0,
                pCoreCount: pCoreCount,
                eCoreCount: eCoreCount,
                totalCoreCount: coreCount,
                perCoreLoads: cores,
                isTaskFallback: false
            )
        }

        var sumUser: UInt64 = 0
        var sumSystem: UInt64 = 0
        var sumTotal: UInt64 = 0

        var pActive: UInt64 = 0
        var pTotal: UInt64 = 0
        var eActive: UInt64 = 0
        var eTotal: UInt64 = 0

        var perCoreLoads: [MobileCoreLoad] = []
        perCoreLoads.reserveCapacity(coreCount)

        for i in 0..<coreCount {
            let delta = Self.computeCoreTickDelta(current: currentTicks[i], previous: previousTicks[i])
            let active = delta.user + delta.system + delta.nice
            let total = active + delta.idle
            let pct = total > 0 ? min(100.0, Double(active) / Double(total) * 100.0) : 0.0

            sumUser += delta.user + delta.nice
            sumSystem += delta.system
            sumTotal += total

            let kind = coreKind(for: i, totalCores: coreCount)
            switch kind {
            case .performance:
                pActive += active
                pTotal += total
            case .efficiency:
                eActive += active
                eTotal += total
            case .unknown:
                break
            }

            perCoreLoads.append(MobileCoreLoad(id: i, kind: kind, usagePercent: pct))
        }

        previousTicks = currentTicks

        let totalUsage = sumTotal > 0 ? min(100.0, Double(sumUser + sumSystem) / Double(sumTotal) * 100.0) : 0.0
        let userPct = sumTotal > 0 ? min(100.0, Double(sumUser) / Double(sumTotal) * 100.0) : 0.0
        let systemPct = sumTotal > 0 ? min(100.0, Double(sumSystem) / Double(sumTotal) * 100.0) : 0.0
        let pUsage = pTotal > 0 ? min(100.0, Double(pActive) / Double(pTotal) * 100.0) : 0.0
        let eUsage = eTotal > 0 ? min(100.0, Double(eActive) / Double(eTotal) * 100.0) : 0.0

        return MobileCPUSnapshot(
            totalUsagePercent: totalUsage,
            userPercent: userPct,
            systemPercent: systemPct,
            pCoreUsagePercent: pUsage,
            eCoreUsagePercent: eUsage,
            pCoreCount: pCoreCount,
            eCoreCount: eCoreCount,
            totalCoreCount: coreCount,
            perCoreLoads: perCoreLoads,
            isTaskFallback: false
        )
    }

    private func coreKind(for index: Int, totalCores: Int) -> MobileCoreKind {
        guard pCoreCount > 0, eCoreCount > 0, (pCoreCount + eCoreCount) == totalCores else {
            return .unknown
        }
        // Apple Silicon iPhone/iPad SoC 在 Mach processor_info 中通常 E 核在前、P 核在后
        return index < eCoreCount ? .efficiency : .performance
    }

    private func sampleTaskFallback() -> MobileCPUSnapshot {
        let totalCores = max(1, Int(DeviceSpecReader.sysctlInt32("hw.ncpu") ?? Int32(ProcessInfo.processInfo.processorCount)))

        // 同时读取 MACH_TASK_BASIC_INFO（已退出线程累计）与 TASK_THREAD_TIMES_INFO（存活线程累计），防止线程池回收导致累计时间回退
        var basicInfo = mach_task_basic_info_data_t()
        var basicCount = mach_msg_type_number_t(MemoryLayout<mach_task_basic_info_data_t>.stride / MemoryLayout<integer_t>.stride)
        let basicKR = withUnsafeMutablePointer(to: &basicInfo) { ptr in
            ptr.withMemoryRebound(to: integer_t.self, capacity: Int(basicCount)) { intPtr in
                task_info(mach_task_self_, task_flavor_t(MACH_TASK_BASIC_INFO), intPtr, &basicCount)
            }
        }

        var threadTimes = task_thread_times_info_data_t()
        var threadCount = mach_msg_type_number_t(MemoryLayout<task_thread_times_info_data_t>.stride / MemoryLayout<integer_t>.stride)
        let threadKR = withUnsafeMutablePointer(to: &threadTimes) { ptr in
            ptr.withMemoryRebound(to: integer_t.self, capacity: Int(threadCount)) { intPtr in
                task_info(mach_task_self_, task_flavor_t(TASK_THREAD_TIMES_INFO), intPtr, &threadCount)
            }
        }

        guard basicKR == KERN_SUCCESS || threadKR == KERN_SUCCESS else {
            return MobileCPUSnapshot(
                totalUsagePercent: 0,
                userPercent: 0,
                systemPercent: 0,
                pCoreUsagePercent: 0,
                eCoreUsagePercent: 0,
                pCoreCount: pCoreCount,
                eCoreCount: eCoreCount,
                totalCoreCount: totalCores,
                perCoreLoads: [],
                isTaskFallback: true
            )
        }

        let termUser = basicKR == KERN_SUCCESS
            ? (Double(basicInfo.user_time.seconds) + Double(basicInfo.user_time.microseconds) / 1_000_000.0)
            : 0.0
        let termSys = basicKR == KERN_SUCCESS
            ? (Double(basicInfo.system_time.seconds) + Double(basicInfo.system_time.microseconds) / 1_000_000.0)
            : 0.0
        let liveUser = threadKR == KERN_SUCCESS
            ? (Double(threadTimes.user_time.seconds) + Double(threadTimes.user_time.microseconds) / 1_000_000.0)
            : 0.0
        let liveSys = threadKR == KERN_SUCCESS
            ? (Double(threadTimes.system_time.seconds) + Double(threadTimes.system_time.microseconds) / 1_000_000.0)
            : 0.0

        let userSec = termUser + liveUser
        let sysSec = termSys + liveSys
        let nowUptime = ProcessInfo.processInfo.systemUptime

        var userPct = 0.0
        var sysPct = 0.0
        if let prev = previousTaskSample {
            let dt = nowUptime - prev.uptime
            if dt > 0.05 && dt < 30.0 {
                let dUser = userSec >= prev.userSeconds ? (userSec - prev.userSeconds) : 0
                let dSys = sysSec >= prev.systemSeconds ? (sysSec - prev.systemSeconds) : 0
                let denom = dt * Double(totalCores)
                userPct = min(100.0, max(0.0, (dUser / denom) * 100.0))
                sysPct = min(100.0, max(0.0, (dSys / denom) * 100.0))
            }
        }
        previousTaskSample = (userSec, sysSec, nowUptime)
        let totalPct = min(100.0, userPct + sysPct)

        return MobileCPUSnapshot(
            totalUsagePercent: totalPct,
            userPercent: userPct,
            systemPercent: sysPct,
            pCoreUsagePercent: 0,
            eCoreUsagePercent: 0,
            pCoreCount: pCoreCount,
            eCoreCount: eCoreCount,
            totalCoreCount: totalCores,
            perCoreLoads: [],
            isTaskFallback: true
        )
    }
}
