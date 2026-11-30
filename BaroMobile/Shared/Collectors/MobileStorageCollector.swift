import Foundation

public final class MobileStorageCollector: @unchecked Sendable {
    public init() {}

    public func sample() -> MobileStorageSnapshot {
        let url = URL(fileURLWithPath: NSHomeDirectory(), isDirectory: true)
        let keys: Set<URLResourceKey> = [
            .volumeTotalCapacityKey,
            .volumeAvailableCapacityKey,
            .volumeAvailableCapacityForImportantUsageKey,
            .volumeAvailableCapacityForOpportunisticUsageKey
        ]

        guard let values = try? url.resourceValues(forKeys: keys) else {
            return .empty
        }

        let total = UInt64(max(0, values.volumeTotalCapacity ?? 0))
        let available = UInt64(max(0, values.volumeAvailableCapacity ?? 0))
        let important = UInt64(max(0, values.volumeAvailableCapacityForImportantUsage ?? Int64(available)))
        let opportunistic = UInt64(max(0, values.volumeAvailableCapacityForOpportunisticUsage ?? Int64(available)))
        let purgeable = important >= available ? (important - available) : 0

        return MobileStorageSnapshot(
            totalBytes: total,
            availableBytes: available,
            importantAvailableBytes: important,
            opportunisticAvailableBytes: opportunistic,
            purgeableBytes: purgeable
        )
    }
}
