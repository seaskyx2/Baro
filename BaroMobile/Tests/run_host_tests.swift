import Foundation

@main
struct HostTestRunner {
    static func check(_ condition: Bool, _ msg: String) {
        if !condition {
            fputs("FAIL: \(msg)\n", stderr)
            exit(1)
        }
    }

    static func main() {
        // 1. CPU 32-bit wrap-around
        let prevCPU = MobileCPUCollector.CoreTicks(user: UInt32.max - 10, system: 100, idle: UInt32.max - 50, nice: 0)
        let currCPU = MobileCPUCollector.CoreTicks(user: 9, system: 120, idle: 49, nice: 5)
        let cpuDelta = MobileCPUCollector.computeCoreTickDelta(current: currCPU, previous: prevCPU)
        check(cpuDelta.user == 20 && cpuDelta.system == 20 && cpuDelta.idle == 100 && cpuDelta.nice == 5, "CPU wrap-around")

        // 2. Network 32-bit wrap & filter
        let prevNet = ["en0": MobileNetworkCollector.InterfaceTotals(inBytes: UInt32.max - 1_000, outBytes: 500)]
        let currNet = ["en0": MobileNetworkCollector.InterfaceTotals(inBytes: 999, outBytes: 1_500)]
        let netDelta = MobileNetworkCollector.computeSafeTrafficDelta(currentTotals: currNet, previousTotals: prevNet, elapsedSeconds: 1.0)
        check(netDelta.deltaIn == 2_000 && netDelta.deltaOut == 1_000, "Network 32-bit wrap-around")
        check(MobileNetworkCollector.isPhysicalInterface("en0"), "en0 physical")
        check(MobileNetworkCollector.isPhysicalInterface("pdp_ip0"), "pdp_ip0 physical")
        check(!MobileNetworkCollector.isPhysicalInterface("utun2"), "utun2 excluded")
        check(MobileNetworkCollector.isVPNInterface("utun3") && MobileNetworkCollector.isVPNInterface("ipsec0") && !MobileNetworkCollector.isVPNInterface("en0"), "VPN filter")
        check(MobileNetworkCollector.classifyRadioAccessTechnology("CTRadioAccessTechnologyNR") == "5G NR", "5G NR mapping")
        check(MobileNetworkCollector.classifyRadioAccessTechnology("CTRadioAccessTechnologyNRNSA") == "5G NSA", "5G NSA mapping")
        check(MobileNetworkCollector.classifyRadioAccessTechnology("CTRadioAccessTechnologyLTE") == "4G LTE", "4G LTE mapping")

        // 3. Memory pressure
        check(MobileMemoryCollector.evaluatePressure(usedBytes: 4_000_000_000, totalBytes: 8_000_000_000, appAvailableBytes: 1_500_000_000, memoryWarningActive: false) == .normal, "Memory normal")
        check(MobileMemoryCollector.evaluatePressure(usedBytes: 6_500_000_000, totalBytes: 8_000_000_000, appAvailableBytes: 800_000_000, memoryWarningActive: false) == .warning, "Memory warning")
        check(MobileMemoryCollector.evaluatePressure(usedBytes: 7_300_000_000, totalBytes: 8_000_000_000, appAvailableBytes: 800_000_000, memoryWarningActive: false) == .critical, "Memory critical")
        check(MobileMemoryCollector.evaluatePressure(usedBytes: 1_000_000_000, totalBytes: 8_000_000_000, appAvailableBytes: 2_000_000_000, memoryWarningActive: true) == .critical, "Memory warning signal")

        // 4. HealthAnalyzer
        var snap = MobileSystemSnapshot.empty
        snap.storage = MobileStorageSnapshot(totalBytes: 256_000_000_000, availableBytes: 100_000_000_000, importantAvailableBytes: 100_000_000_000, opportunisticAvailableBytes: 100_000_000_000, purgeableBytes: 0)
        snap.batteryThermal.thermalLevel = .critical
        let h1 = MobileHealthAnalyzer.analyze(snapshot: snap, language: .zhHans)
        check(h1.level == .elevated && h1.message.contains("过热"), "Thermal critical zh")
        snap.batteryThermal.thermalLevel = .nominal
        snap.cpu.totalUsagePercent = 12
        let h2 = MobileHealthAnalyzer.analyze(snapshot: snap, language: .en)
        check(h2.level == .calm && h2.message.contains("Calm"), "Calm en")

        // 5. RingBuffer
        var rb = MobileRingBuffer<Int>(capacity: 3)
        rb.append(1); rb.append(2); rb.append(3); rb.append(4)
        check(rb.values == [2, 3, 4] && rb.latest == 4, "RingBuffer ordering")

        // 6. Formatter, Sanitizer, DeviceSpec
        check(MobileByteFormatter.compactRate(1024) == "1K", "compactRate 1K")
        check(MobileByteFormatter.memorySize(8 * 1_073_741_824) == "8.0 GB", "memorySize 8GB")
        check(MobileByteFormatter.storageSize(256_000_000_000) == "256 GB", "storageSize 256GB")
        check(MobileSnapshotExporter.sanitizeIP("192.168.1.42") == "192.168.1.*", "sanitizeIP")
        check(DeviceSpecReader.mapModel("iPhone17,1").model == "iPhone 16 Pro", "iPhone17,1 mapping")
        check(DeviceSpecReader.mapModel("iPhone12,8").model == "iPhone SE (2nd gen)", "iPhone12,8 model mapping")
        check(DeviceSpecReader.mapModel("iPhone12,8").chip == "Apple A13 Bionic", "iPhone12,8 chip mapping")
        check(DeviceSpecReader.mapModel("iPad16,3").chip == "Apple M4", "iPad16,3 mapping")

        // 6b. Sensor snapshot & export
        var sensorSnap = MobileSystemSnapshot.empty
        sensorSnap.network.isVPNActive = true
        sensorSnap.network.cellularRadioTech = "5G NR"
        sensorSnap.barometer = MobileBarometerSnapshot(isAvailable: true, authState: .authorized, isRunning: true, pressureHPa: 1013.4, relativeAltitudeMeters: 2.5)
        let exported = MobileSnapshotExporter.formatPlainText(spec: .placeholder, snapshot: sensorSnap, health: .calm, lang: .zhHans)
        check(exported.contains("VPN") && exported.contains("1013.4 hPa"), "Exporter includes VPN & Barometer")

        // 7. Settings sanitizer & Live Activity mode
        check(MobileSettings.sanitizedDouble(.nan, default: 1.5, range: 0.8...15.0) == 1.5, "NaN sanitized")
        check(MobileSettings.sanitizedDouble(99.0, default: 1.5, range: 0.8...15.0) == 15.0, "Clamped sanitized")
        check(BaroLiveDisplayMode.allCases == [.networkSpeed, .systemVitals], "BaroLiveDisplayMode cases")

        print("ALL 7 BARO MOBILE HOST TEST SUITES PASSED!")
    }
}
