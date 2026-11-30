import Darwin
import Foundation
#if os(iOS) && canImport(os)
import os
#endif

public final class MobileMemoryCollector: @unchecked Sendable {
    private let totalMemoryBytes: UInt64
    private let pageSize: UInt64

    public init() {
        self.totalMemoryBytes = DeviceSpecReader.sysctlUInt64("hw.memsize") ?? ProcessInfo.processInfo.physicalMemory
        var pageSizeValue: vm_size_t = 0
        host_page_size(DeviceSpecReader.machHostPort, &pageSizeValue)
        self.pageSize = UInt64(pageSizeValue > 0 ? pageSizeValue : 16_384)
    }

    public func sample(memoryWarningActive: Bool = false, includeProcessBudget: Bool = true) -> MobileMemorySnapshot {
        var vmStats = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64_data_t>.stride / MemoryLayout<integer_t>.stride)

        let kr = withUnsafeMutablePointer(to: &vmStats) { pointer -> kern_return_t in
            pointer.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { intPtr in
                host_statistics64(DeviceSpecReader.machHostPort, HOST_VM_INFO64, intPtr, &count)
            }
        }

        guard kr == KERN_SUCCESS else {
            return .empty
        }

        let internalPages = UInt64(vmStats.internal_page_count)
        let purgeablePages = UInt64(vmStats.purgeable_count)
        let appPages = internalPages >= purgeablePages ? (internalPages - purgeablePages) : 0

        let appBytes = appPages * pageSize
        let wiredBytes = UInt64(vmStats.wire_count) * pageSize
        let compressedBytes = UInt64(vmStats.compressor_page_count) * pageSize
        let externalBytes = UInt64(vmStats.external_page_count) * pageSize
        let cachedFilesBytes = externalBytes + purgeablePages * pageSize

        let rawUsed = appBytes + wiredBytes + compressedBytes
        let usedBytes = min(totalMemoryBytes, rawUsed)
        let freeBytes = totalMemoryBytes >= usedBytes ? (totalMemoryBytes - usedBytes) : 0
        // WidgetKit 等扩展进程自身 Jetsam 限额约 30MB，不代表整机可用内存，需通过 includeProcessBudget: false 跳过
        let appAvailable = includeProcessBudget ? readAppAvailableMemory() : 0
        let pressure = Self.evaluatePressure(
            usedBytes: usedBytes,
            totalBytes: totalMemoryBytes,
            appAvailableBytes: appAvailable,
            memoryWarningActive: memoryWarningActive
        )

        return MobileMemorySnapshot(
            totalBytes: totalMemoryBytes,
            usedBytes: usedBytes,
            appBytes: appBytes,
            wiredBytes: wiredBytes,
            compressedBytes: compressedBytes,
            cachedFilesBytes: cachedFilesBytes,
            freeBytes: freeBytes,
            appAvailableBytes: appAvailable,
            pressure: pressure
        )
    }

    public static func evaluatePressure(
        usedBytes: UInt64,
        totalBytes: UInt64,
        appAvailableBytes: UInt64,
        memoryWarningActive: Bool
    ) -> MobileMemoryPressure {
        if memoryWarningActive {
            return .critical
        }
        let usedPercent = totalBytes > 0 ? (Double(usedBytes) / Double(totalBytes) * 100.0) : 0
        if usedPercent >= 90.0 || (appAvailableBytes > 0 && appAvailableBytes < 120 * 1_048_576) {
            return .critical
        }
        if usedPercent >= 78.0 || (appAvailableBytes > 0 && appAvailableBytes < 300 * 1_048_576) {
            return .warning
        }
        return .normal
    }

    private func readAppAvailableMemory() -> UInt64 {
        #if os(iOS) && !targetEnvironment(simulator) && canImport(os)
        return UInt64(os_proc_available_memory())
        #else
        return 0
        #endif
    }
}
