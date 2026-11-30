import XCTest
@testable import BaroMobile

final class BaroMobileTests: XCTestCase {
    func testCPUTickDeltaHandlesWrapAround() {
        let prev = MobileCPUCollector.CoreTicks(user: UInt32.max - 10, system: 100, idle: UInt32.max - 50, nice: 0)
        let curr = MobileCPUCollector.CoreTicks(user: 9, system: 120, idle: 49, nice: 5)
        let delta = MobileCPUCollector.computeCoreTickDelta(current: curr, previous: prev)
        XCTAssertEqual(delta.user, 20)
        XCTAssertEqual(delta.system, 20)
        XCTAssertEqual(delta.idle, 100)
        XCTAssertEqual(delta.nice, 5)
    }

    func testNetworkDeltaHandles32BitWrapAndRejectsSpike() {
        let prev = ["en0": MobileNetworkCollector.InterfaceTotals(inBytes: UInt32.max - 1_000, outBytes: 500)]
        let curr = ["en0": MobileNetworkCollector.InterfaceTotals(inBytes: 999, outBytes: 1_500)]
        let delta = MobileNetworkCollector.computeSafeTrafficDelta(
            currentTotals: curr,
            previousTotals: prev,
            elapsedSeconds: 1.0
        )
        XCTAssertEqual(delta.deltaIn, 2_000)
        XCTAssertEqual(delta.deltaOut, 1_000)

        // 模拟网卡计数器从 1 GB 归零重置，验证 1.0s 与低电量 3.0s / 5.0s 间隔下均拦截假尖峰
        let beforeReset = ["en0": MobileNetworkCollector.InterfaceTotals(inBytes: 1_000_000_000, outBytes: 500_000_000)]
        let afterReset = ["en0": MobileNetworkCollector.InterfaceTotals(inBytes: 5_000, outBytes: 2_000)]
        for dt in [1.0, 3.0, 5.0] {
            let spikeFiltered = MobileNetworkCollector.computeSafeTrafficDelta(
                currentTotals: afterReset,
                previousTotals: beforeReset,
                elapsedSeconds: dt
            )
            XCTAssertEqual(spikeFiltered.deltaIn, 0, "Expected spike rejected at dt=\(dt)")
            XCTAssertEqual(spikeFiltered.deltaOut, 0, "Expected spike rejected at dt=\(dt)")
        }
    }

    func testNetworkInterfaceFilter() {
        XCTAssertTrue(MobileNetworkCollector.isPhysicalInterface("en0"))
        XCTAssertTrue(MobileNetworkCollector.isPhysicalInterface("pdp_ip0"))
        XCTAssertFalse(MobileNetworkCollector.isPhysicalInterface("lo0"))
        XCTAssertFalse(MobileNetworkCollector.isPhysicalInterface("utun3"))
        XCTAssertFalse(MobileNetworkCollector.isPhysicalInterface("awdl0"))
        XCTAssertTrue(MobileNetworkCollector.isVPNInterface("utun3"))
        XCTAssertTrue(MobileNetworkCollector.isVPNInterface("ipsec0"))
        XCTAssertFalse(MobileNetworkCollector.isVPNInterface("en0"))
        XCTAssertEqual(MobileNetworkCollector.classifyRadioAccessTechnology("CTRadioAccessTechnologyNR"), "5G NR")
        XCTAssertEqual(MobileNetworkCollector.classifyRadioAccessTechnology("CTRadioAccessTechnologyNRNSA"), "5G NSA")
        XCTAssertEqual(MobileNetworkCollector.classifyRadioAccessTechnology("CTRadioAccessTechnologyLTE"), "4G LTE")
    }

    func testMemoryPressureThresholds() {
        let total: UInt64 = 8_000_000_000
        XCTAssertEqual(
            MobileMemoryCollector.evaluatePressure(usedBytes: 4_000_000_000, totalBytes: total, appAvailableBytes: 1_500_000_000, memoryWarningActive: false),
            .normal
        )
        XCTAssertEqual(
            MobileMemoryCollector.evaluatePressure(usedBytes: 6_500_000_000, totalBytes: total, appAvailableBytes: 800_000_000, memoryWarningActive: false),
            .warning
        )
        XCTAssertEqual(
            MobileMemoryCollector.evaluatePressure(usedBytes: 7_300_000_000, totalBytes: total, appAvailableBytes: 800_000_000, memoryWarningActive: false),
            .critical
        )
        XCTAssertEqual(
            MobileMemoryCollector.evaluatePressure(usedBytes: 2_000_000_000, totalBytes: total, appAvailableBytes: 2_000_000_000, memoryWarningActive: true),
            .critical
        )
        // Widget 扩展跳过进程 Jetsam 预算（appAvailableBytes == 0）时仅依据整机内存占比判断
        XCTAssertEqual(
            MobileMemoryCollector.evaluatePressure(usedBytes: 3_000_000_000, totalBytes: total, appAvailableBytes: 0, memoryWarningActive: false),
            .normal
        )
        XCTAssertEqual(MobileMemoryCollector().sample(includeProcessBudget: false).appAvailableBytes, 0)
    }

    func testHealthAnalyzerPrioritiesAndBilingual() {
        var snap = MobileSystemSnapshot.empty
        snap.storage = MobileStorageSnapshot(totalBytes: 256_000_000_000, availableBytes: 100_000_000_000, importantAvailableBytes: 100_000_000_000, opportunisticAvailableBytes: 100_000_000_000, purgeableBytes: 0)
        snap.batteryThermal.thermalLevel = .critical
        let criticalZh = MobileHealthAnalyzer.analyze(snapshot: snap, language: .zhHans)
        let criticalEn = MobileHealthAnalyzer.analyze(snapshot: snap, language: .en)
        XCTAssertEqual(criticalZh.level, .elevated)
        XCTAssertTrue(criticalZh.message.contains("过热"))
        XCTAssertTrue(criticalEn.message.contains("Critical"))

        snap.batteryThermal.thermalLevel = .nominal
        snap.cpu.totalUsagePercent = 12
        let calm = MobileHealthAnalyzer.analyze(snapshot: snap, language: .zhHans)
        XCTAssertEqual(calm.level, .calm)
    }

    func testRingBufferCapacityAndOrder() {
        var buf = MobileRingBuffer<Int>(capacity: 3)
        buf.append(10)
        buf.append(20)
        buf.append(30)
        buf.append(40)
        XCTAssertEqual(buf.values, [20, 30, 40])
        XCTAssertEqual(buf.latest, 40)
        buf.clear()
        XCTAssertTrue(buf.isEmpty)
    }

    func testByteFormatterAndSanitizedExporter() {
        XCTAssertEqual(MobileByteFormatter.compactRate(1024), "1K")
        XCTAssertEqual(MobileByteFormatter.compactRate(.nan), "--")
        XCTAssertEqual(MobileByteFormatter.compactRate(.infinity), "--")
        XCTAssertEqual(MobileByteFormatter.compactRate(-5), "0B")
        XCTAssertFalse(MobileByteFormatter.compactRate(1e18).isEmpty)
        XCTAssertEqual(MobileByteFormatter.detailedRate(.nan), "--")
        XCTAssertEqual(MobileByteFormatter.detailedRate(-1), "0 B/s")
        XCTAssertEqual(MobileByteFormatter.uptime(.nan), "0m")
        XCTAssertEqual(MobileByteFormatter.uptime(.infinity), "0m")
        XCTAssertEqual(MobileByteFormatter.uptime(-5), "0m")
        XCTAssertFalse(MobileByteFormatter.uptime(1e18).isEmpty)

        XCTAssertEqual(MobileByteFormatter.memorySize(8 * 1_073_741_824), "8.0 GB")
        XCTAssertEqual(MobileByteFormatter.storageSize(256_000_000_000), "256 GB")
        XCTAssertEqual(MobileSnapshotExporter.sanitizeIP("192.168.1.42"), "192.168.*.*")
        XCTAssertEqual(MobileSnapshotExporter.sanitizeIP("10.0.12.88"), "10.*.*.*")
        XCTAssertEqual(MobileSnapshotExporter.sanitizeIP("172.16.8.9"), "172.16.*.*")
        XCTAssertEqual(MobileSnapshotExporter.sanitizeIP("100.64.5.6"), "CGNAT (masked)")
        XCTAssertEqual(MobileSnapshotExporter.sanitizeIP("203.0.113.45"), "Public IPv4 (masked)")
        XCTAssertEqual(MobileSnapshotExporter.sanitizeIP("999.1.2.3"), "--")
        XCTAssertEqual(DeviceSpecReader.mapModel("iPhone17,1").model, "iPhone 16 Pro")
        XCTAssertEqual(DeviceSpecReader.mapModel("iPhone12,8").model, "iPhone SE (2nd gen)")
        XCTAssertEqual(DeviceSpecReader.mapModel("iPad16,3").chip, "Apple M4")

        var snap = MobileSystemSnapshot.empty
        snap.network.isVPNActive = true
        snap.network.cellularRadioTech = "5G NR"
        snap.network.localIPAddress = "203.0.113.45"
        snap.barometer = MobileBarometerSnapshot(isAvailable: true, authState: .authorized, isRunning: true, pressureHPa: 1013.4, relativeAltitudeMeters: 2.5)
        snap.mediaDisplay.brightnessPercent = 50
        snap.mediaDisplay.audioOutputName = "Personal Name AirPods\nINJECTED"
        snap.mediaDisplay.audioOutputPortType = "BluetoothA2DPOutput"
        let exported = MobileSnapshotExporter.formatPlainText(spec: .placeholder, snapshot: snap, health: .calm, lang: .zhHans)
        XCTAssertTrue(exported.contains("VPN"))
        XCTAssertTrue(exported.contains("1013.4 hPa"))
        XCTAssertTrue(exported.contains("蓝牙音频"))
        XCTAssertTrue(exported.contains("Public IPv4 (masked)"))
        XCTAssertFalse(exported.contains("Personal Name"))
        XCTAssertFalse(exported.contains("INJECTED"))
        XCTAssertFalse(exported.contains("203.0.113"))
    }

    func testMotionAngleSmoothingHandles180WrapAround() {
        let smoothed = MobileMotionSensorCollector.smoothAngleDegrees(previous: 179.0, raw: -179.0, alpha: 0.35)
        XCTAssertTrue(abs(smoothed) > 175.0, "Smoothed roll should cross ±180° directly instead of sweeping through 0°, got \(smoothed)")
    }

    func testSettingsSanitizesInvalidDoubles() {
        XCTAssertEqual(MobileSettings.sanitizedDouble(.nan, default: 1.5, range: 0.8...15.0), 1.5)
        XCTAssertEqual(MobileSettings.sanitizedDouble(.infinity, default: 1.5, range: 0.8...15.0), 1.5)
        XCTAssertEqual(MobileSettings.sanitizedDouble(99.0, default: 1.5, range: 0.8...15.0), 15.0)
        XCTAssertEqual(BaroLiveDisplayMode.allCases.count, 2)
    }
}
