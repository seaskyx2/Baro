import Foundation
import WidgetKit

struct BaroWidgetEntry: TimelineEntry, Sendable {
    let date: Date
    let spec: MobileDeviceSpec
    let snapshot: MobileSystemSnapshot
    let health: MobileHealthSummary
    let language: MobileResolvedLanguage

    static func placeholder(for language: MobileResolvedLanguage) -> BaroWidgetEntry {
        BaroWidgetEntry(
            date: Date(),
            spec: .placeholder,
            snapshot: MobileSystemSnapshot(
                timestamp: Date(),
                uptimeSeconds: 14_400,
                cpu: .empty,
                memory: MobileMemorySnapshot(
                    totalBytes: 8 * 1_073_741_824,
                    usedBytes: 4_800_000_000,
                    appBytes: 2_600_000_000,
                    wiredBytes: 1_200_000_000,
                    compressedBytes: 1_000_000_000,
                    cachedFilesBytes: 1_400_000_000,
                    freeBytes: 3_200_000_000,
                    appAvailableBytes: 2_200_000_000,
                    pressure: .normal
                ),
                network: .empty,
                storage: MobileStorageSnapshot(
                    totalBytes: 256_000_000_000,
                    availableBytes: 112_000_000_000,
                    importantAvailableBytes: 118_000_000_000,
                    opportunisticAvailableBytes: 115_000_000_000,
                    purgeableBytes: 6_000_000_000
                ),
                batteryThermal: MobileBatteryThermalSnapshot(
                    batteryPercent: 84,
                    batteryState: .unplugged,
                    isLowPowerMode: false,
                    thermalLevel: .nominal
                )
            ),
            health: MobileHealthSummary(
                level: .calm,
                message: MobileL10n.t("设备平静 · 运行流畅", "Calm · Running Smoothly", lang: language),
                needleStress: 0.22
            ),
            language: language
        )
    }
}

struct BaroWidgetProvider: TimelineProvider {
    private static let cachedWidgetSpec = DeviceSpecReader.readStaticSpec(includeGPU: false)

    func placeholder(in context: Context) -> BaroWidgetEntry {
        BaroWidgetEntry.placeholder(for: MobileL10n.resolve(.system))
    }

    func getSnapshot(in context: Context, completion: @escaping @Sendable (BaroWidgetEntry) -> Void) {
        if context.isPreview {
            completion(BaroWidgetEntry.placeholder(for: MobileL10n.resolve(.system)))
            return
        }
        Task { @MainActor in
            let entry = collectLiveEntry()
            completion(entry)
        }
    }

    func getTimeline(in context: Context, completion: @escaping @Sendable (Timeline<BaroWidgetEntry>) -> Void) {
        Task { @MainActor in
            let entry = collectLiveEntry()
            let nextRefresh = Calendar.current.date(byAdding: .minute, value: 15, to: entry.date) ?? entry.date.addingTimeInterval(900)
            let timeline = Timeline(entries: [entry], policy: .after(nextRefresh))
            completion(timeline)
        }
    }

    @MainActor
    private func collectLiveEntry() -> BaroWidgetEntry {
        let lang = MobileL10n.resolve(.system)
        let spec = Self.cachedWidgetSpec
        // WidgetKit 扩展受 30MB Jetsam 限额约束，禁止用进程可用预算误判整机内存压力
        let mem = MobileMemoryCollector().sample(includeProcessBudget: false)
        let storage = MobileStorageCollector().sample()
        let net = MobileNetworkCollector(startPathMonitor: false).sample()
        let batThermal = MobileBatteryThermalCollector().sample()

        let snapshot = MobileSystemSnapshot(
            timestamp: Date(),
            uptimeSeconds: DeviceSpecReader.uptimeSeconds(),
            cpu: .empty,
            memory: mem,
            network: net,
            storage: storage,
            batteryThermal: batThermal
        )
        let health = MobileHealthAnalyzer.analyze(snapshot: snapshot, language: lang)

        return BaroWidgetEntry(
            date: Date(),
            spec: spec,
            snapshot: snapshot,
            health: health,
            language: lang
        )
    }
}
