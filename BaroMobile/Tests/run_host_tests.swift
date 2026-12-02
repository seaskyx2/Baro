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

        // 2. Network 32-bit wrap & spike filter
        let prevNet = ["en0": MobileNetworkCollector.InterfaceTotals(inBytes: UInt32.max - 1_000, outBytes: 500)]
        let currNet = ["en0": MobileNetworkCollector.InterfaceTotals(inBytes: 999, outBytes: 1_500)]
        let netDelta = MobileNetworkCollector.computeSafeTrafficDelta(currentTotals: currNet, previousTotals: prevNet, elapsedSeconds: 1.0)
        check(netDelta.deltaIn == 2_000 && netDelta.deltaOut == 1_000, "Network 32-bit wrap-around")

        let beforeReset = ["en0": MobileNetworkCollector.InterfaceTotals(inBytes: 1_000_000_000, outBytes: 500_000_000)]
        let afterReset = ["en0": MobileNetworkCollector.InterfaceTotals(inBytes: 5_000, outBytes: 2_000)]
        for dt in [1.0, 3.0, 5.0] {
            let spike = MobileNetworkCollector.computeSafeTrafficDelta(currentTotals: afterReset, previousTotals: beforeReset, elapsedSeconds: dt)
            check(spike.deltaIn == 0 && spike.deltaOut == 0, "Network reset spike rejected at dt=\(dt)")
        }

        check(MobileNetworkCollector.isPhysicalInterface("en0"), "en0 physical")
        check(MobileNetworkCollector.isPhysicalInterface("pdp_ip0"), "pdp_ip0 physical")
        check(!MobileNetworkCollector.isPhysicalInterface("utun2"), "utun2 excluded")
        check(MobileNetworkCollector.isVPNInterface("utun3") && MobileNetworkCollector.isVPNInterface("ipsec0") && !MobileNetworkCollector.isVPNInterface("en0"), "VPN filter")
        check(MobileNetworkCollector.classifyRadioAccessTechnology("CTRadioAccessTechnologyNR") == "5G NR", "5G NR mapping")
        check(MobileNetworkCollector.classifyRadioAccessTechnology("CTRadioAccessTechnologyNRNSA") == "5G NSA", "5G NSA mapping")
        check(MobileNetworkCollector.classifyRadioAccessTechnology("CTRadioAccessTechnologyLTE") == "4G LTE", "4G LTE mapping")

        // 3. Memory pressure (including Widget Extension process-budget skip)
        check(MobileMemoryCollector.evaluatePressure(usedBytes: 4_000_000_000, totalBytes: 8_000_000_000, appAvailableBytes: 1_500_000_000, memoryWarningActive: false) == .normal, "Memory normal")
        check(MobileMemoryCollector.evaluatePressure(usedBytes: 6_500_000_000, totalBytes: 8_000_000_000, appAvailableBytes: 800_000_000, memoryWarningActive: false) == .warning, "Memory warning")
        check(MobileMemoryCollector.evaluatePressure(usedBytes: 7_300_000_000, totalBytes: 8_000_000_000, appAvailableBytes: 800_000_000, memoryWarningActive: false) == .critical, "Memory critical")
        check(MobileMemoryCollector.evaluatePressure(usedBytes: 1_000_000_000, totalBytes: 8_000_000_000, appAvailableBytes: 2_000_000_000, memoryWarningActive: true) == .critical, "Memory warning signal")
        check(MobileMemoryCollector.evaluatePressure(usedBytes: 3_000_000_000, totalBytes: 8_000_000_000, appAvailableBytes: 0, memoryWarningActive: false) == .normal, "Widget skips Jetsam process budget")
        check(MobileMemoryCollector().sample(includeProcessBudget: false).appAvailableBytes == 0, "includeProcessBudget false skips appAvailable")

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
        check(MobileByteFormatter.compactRate(.nan) == "--", "compactRate NaN")
        check(MobileByteFormatter.compactRate(.infinity) == "--", "compactRate Inf")
        check(MobileByteFormatter.compactRate(-5) == "0B", "compactRate negative")
        check(!MobileByteFormatter.compactRate(1e18).isEmpty, "compactRate huge")
        check(MobileByteFormatter.detailedRate(.nan) == "--", "detailedRate NaN")
        check(MobileByteFormatter.uptime(.nan) == "0m", "uptime NaN")
        check(MobileByteFormatter.uptime(.infinity) == "0m", "uptime Inf")
        check(!MobileByteFormatter.uptime(1e18).isEmpty, "uptime huge")
        check(MobileByteFormatter.memorySize(8 * 1_073_741_824) == "8.0 GB", "memorySize 8GB")
        check(MobileByteFormatter.storageSize(256_000_000_000) == "256 GB", "storageSize 256GB")
        check(MobileSnapshotExporter.sanitizeIP("192.168.1.42") == "192.168.*.*", "sanitizeIP private 192.168")
        check(MobileSnapshotExporter.sanitizeIP("10.1.2.3") == "10.*.*.*", "sanitizeIP private 10")
        check(MobileSnapshotExporter.sanitizeIP("172.16.0.1") == "172.16.*.*", "sanitizeIP private 172")
        check(MobileSnapshotExporter.sanitizeIP("100.64.1.2") == "CGNAT (masked)", "sanitizeIP CGNAT")
        check(MobileSnapshotExporter.sanitizeIP("203.0.113.45") == "Public IPv4 (masked)", "sanitizeIP public")
        check(MobileSnapshotExporter.sanitizeIP("999.0.0.1") == "--", "sanitizeIP invalid")
        check(DeviceSpecReader.mapModel("iPhone17,1").model == "iPhone 16 Pro", "iPhone17,1 mapping")
        check(DeviceSpecReader.mapModel("iPhone12,8").model == "iPhone SE (2nd gen)", "iPhone12,8 model mapping")
        check(DeviceSpecReader.mapModel("iPhone12,8").chip == "Apple A13 Bionic", "iPhone12,8 chip mapping")
        check(DeviceSpecReader.mapModel("iPad16,3").chip == "Apple M4", "iPad16,3 mapping")
        check(DeviceSpecReader.readStaticSpec(includeGPU: false).gpuFamilyName == "--", "readStaticSpec skip GPU")

        // 6b. Sensor snapshot & sanitized export
        var sensorSnap = MobileSystemSnapshot.empty
        sensorSnap.network.isVPNActive = true
        sensorSnap.network.activeVPNTunnelCount = 2
        sensorSnap.network.primaryInterfaceMTU = 1500
        sensorSnap.network.cellularRadioTech = "5G NR"
        sensorSnap.network.localIPAddress = "203.0.113.45"
        sensorSnap.network.interfaceDetails = [
            MobileNetworkInterfaceDetail(name: "en0", ipv4: "192.168.1.5", hasIPv6: true, mtu: 1500, inBytes: 4096, outBytes: 1024)
        ]
        sensorSnap.barometer = MobileBarometerSnapshot(
            isAvailable: true,
            authState: .authorized,
            isRunning: true,
            pressureHPa: 1013.4,
            relativeAltitudeMeters: 2.5,
            todaySteps: 4200,
            todayFloorsAscended: 5
        )
        sensorSnap.mediaDisplay.brightnessPercent = 50
        sensorSnap.mediaDisplay.audioOutputName = "Personal Name AirPods\nINJECTED"
        sensorSnap.mediaDisplay.audioOutputPortType = "BluetoothA2DPOutput"
        sensorSnap.mediaDisplay.codecSupport = MobileCodecSupport(av1: true, hevc: true, proRes: true)
        sensorSnap.peripherals = MobileConnectedPeripheralsSnapshot(
            hasKeyboard: true,
            hasMouse: true,
            controllers: [MobileGameControllerInfo(id: "c1", name: "DualSense", batteryPercent: 85)]
        )
        let exported = MobileSnapshotExporter.formatPlainText(spec: .placeholder, snapshot: sensorSnap, health: .calm, lang: .zhHans)
        check(exported.contains("VPN×2") && exported.contains("MTU 1500") && exported.contains("1013.4 hPa"), "Exporter includes VPN count, MTU & Barometer")
        check(exported.contains("蓝牙音频") && exported.contains("Public IPv4 (masked)"), "Exporter masks audio route and public IP")
        check(!exported.contains("Personal Name") && !exported.contains("INJECTED") && !exported.contains("203.0.113"), "Exporter strips PII")
        check(sensorSnap.barometer.todaySteps == 4200 && sensorSnap.peripherals.controllers.first?.batteryPercent == 85, "Extended snapshot fields intact")

        // 7. Settings sanitizer & Live Activity mode & Safety guards
        check(MobileSettings.sanitizedDouble(.nan, default: 1.5, range: 0.8...15.0) == 1.5, "NaN sanitized")
        check(MobileSettings.sanitizedDouble(99.0, default: 1.5, range: 0.8...15.0) == 15.0, "Clamped sanitized")
        check(BaroLiveDisplayMode.allCases == [.networkSpeed, .systemVitals], "BaroLiveDisplayMode cases")

        let infDelta = MobileNetworkCollector.computeSafeTrafficDelta(
            currentTotals: ["en0": .init(inBytes: 2_500, outBytes: 1_200)],
            previousTotals: ["en0": .init(inBytes: 500, outBytes: 200)],
            elapsedSeconds: .infinity
        )
        check(infDelta.deltaIn == 2_000 && infDelta.deltaOut == 1_000, "Infinity elapsedSeconds safe guard")
        let wrapPerIface = MobileNetworkCollector.computePerInterfaceSafeDeltas(
            currentTotals: ["en0": .init(inBytes: 999, outBytes: 100)],
            previousTotals: ["en0": .init(inBytes: UInt32.max - 1_000, outBytes: 50)],
            elapsedSeconds: 1.0
        )
        check(wrapPerIface["en0"]?.deltaIn == 2_000 && wrapPerIface["en0"]?.deltaOut == 50, "Per-interface 32-bit wrap delta")
        check(DeviceSpecReader.inferBiometryKind(for: "iPhone12,8", modelName: "iPhone SE (2nd gen)") == .touchID, "SE2 Touch ID")
        check(DeviceSpecReader.inferBiometryKind(for: "iPhone17,1", modelName: "iPhone 16 Pro") == .faceID, "16 Pro Face ID")
        check(DeviceSpecReader.inferBiometryKind(for: "iPad15,3", modelName: "iPad Air 11\" (M3)") == .touchID, "iPad Air Touch ID")

        print("ALL 7 BARO MOBILE HOST TEST SUITES PASSED!")
    }
}
