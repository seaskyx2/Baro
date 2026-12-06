import AppKit
import BaroCore
import BaroKit
import Foundation

@main
@MainActor
struct BaroMain {
    static func main() {
        if CommandLine.arguments.contains("--probe") {
            runHardwareProbe()
            return
        }

        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.run()
    }

    private static func runHardwareProbe() {
        let host = HostInfoReader.readStaticInfo()
        let engine = CollectorEngine()

        // 首次基准采样 + 间隔 1 秒热态采样，确保所有差分指标生效
        _ = engine.sampleHot()
        Thread.sleep(forTimeInterval: 1.0)
        let snap = engine.sampleHot()
        let health = HealthAnalyzer.analyze(
            snapshot: snap,
            topCPUApp: snap.topCPUApps.first,
            topMemoryApp: snap.topMemoryApps.first
        )

        print("==================================================")
        print("Baro Read-Only Hardware Probe")
        print("==================================================")
        print("Host       : \(host.chipName) (\(host.modelIdentifier)) | \(host.osVersionString)")
        print("Cores      : \(host.totalCoreCount) total (\(host.pCoreCount)P + \(host.eCoreCount)E)")
        print("Memory Cap : \(ByteFormatter.memorySize(host.totalMemoryBytes))")
        print("Uptime     : \(ByteFormatter.uptime(snap.uptimeSeconds))")
        print("Health     : [\(health.level.rawValue.uppercased())] \(health.message)")
        print("--------------------------------------------------")
        print(String(
            format: "CPU        : %.1f%% (User %.1f%% / Sys %.1f%%) | P: %.1f%% | E: %.1f%% | Load: %.2f %.2f %.2f",
            snap.cpu.totalUsagePercent,
            snap.cpu.userPercent,
            snap.cpu.systemPercent,
            snap.cpu.pCoreUsagePercent,
            snap.cpu.eCoreUsagePercent,
            snap.cpu.loadAverage1m,
            snap.cpu.loadAverage5m,
            snap.cpu.loadAverage15m
        ))
        print("Memory     : Used \(ByteFormatter.memorySize(snap.memory.usedBytes)) (\(String(format: "%.1f%%", snap.memory.usedPercent))) | App \(ByteFormatter.memorySize(snap.memory.appBytes)) | Wired \(ByteFormatter.memorySize(snap.memory.wiredBytes)) | Compressed \(ByteFormatter.memorySize(snap.memory.compressedBytes)) | Swap \(ByteFormatter.memorySize(snap.memory.swapUsedBytes)) | Pressure: \(BaroL10n.pressureDisplayName(snap.memory.pressure, lang: .en))")
        print("Network    : \(snap.network.primaryInterface) [\(snap.network.primaryInterfaceKind.rawValue)] (\(snap.network.localIPAddress)) | Down \(ByteFormatter.detailedRate(snap.network.downloadBytesPerSec)) | Up \(ByteFormatter.detailedRate(snap.network.uploadBytesPerSec))")
        if !snap.network.activeInterfaces.isEmpty || snap.network.vpnTunnelCount > 0 {
            let nicText = snap.network.activeInterfaces.map { iface in
                var tags: [String] = [iface.kind.rawValue]
                if iface.isPrimary { tags.append("Primary") }
                if let speed = iface.linkSpeedLabel { tags.append(speed) }
                tags.append(iface.ipv4Address ?? "No IPv4")
                return "\(iface.name) [\(tags.joined(separator: ", "))]"
            }.joined(separator: ", ")
            let vpnSuffix = snap.network.vpnTunnelCount > 0 ? " | VPN utun=\(snap.network.vpnTunnelCount)" : ""
            print("Net Links  : \(nicText.isEmpty ? "None" : nicText)\(vpnSuffix)")
        }
        if let vol = snap.disk.primaryVolume {
            var diskExtra = ""
            if let smart = snap.disk.smart, smart.isAvailable {
                diskExtra = " | SMART Health \(smart.healthPercent)% | TBW \(ByteFormatter.diskSize(smart.totalBytesWritten)) | \(smart.powerOnHours)h"
            }
            print("Disk       : \(vol.name) Free \(ByteFormatter.diskSize(vol.availableBytes)) / \(ByteFormatter.diskSize(vol.totalBytes)) (\(String(format: "%.1f%%", vol.usedPercent)) used) | Read \(ByteFormatter.detailedRate(snap.disk.readBytesPerSec)) | Write \(ByteFormatter.detailedRate(snap.disk.writeBytesPerSec))\(diskExtra)")
        }
        print("SleepLock  : \(snap.sleepBlockers.isEmpty ? "None" : snap.sleepBlockers.map { "\($0.processName) (\($0.assertionType))" }.joined(separator: ", "))")
        let sourceLabel = BaroL10n.powerSourceTitle(snap.batteryPower.powerSource, lang: .en)
        let bp = snap.batteryPower
        let inFlow = bp.adapterInputWatts.map { String(format: "%.1fW", $0) } ?? "--"
        let sysFlow = bp.systemLoadWatts.map { String(format: "%.1fW", $0) } ?? "--"
        let flowSummary: String
        if bp.hasInternalBattery {
            let batFlow = String(format: "%@%.1fW", bp.powerWatts >= 0 ? "+" : "", bp.powerWatts)
            flowSummary = "In \(inFlow) -> Sys \(sysFlow) | Bat \(batFlow)"
        } else {
            flowSummary = "In \(inFlow) -> Sys \(sysFlow)"
        }
        print("Power/Batt : InternalBattery=\(bp.hasInternalBattery) | Source=\(sourceLabel) | Flow=(\(flowSummary), \(bp.isRealTimePowerFlow ? "SMC" : "Gauge")) | HID Peripherals=\(bp.peripherals.count)")
        if snap.siliconPower.isAvailable {
            print(String(
                format: "IOReport   : Package %.2fW (CPU %.2fW / GPU %.2fW / ANE %.2fW / DRAM %.2fW) | GPU %.1f%%",
                snap.siliconPower.packageWatts,
                snap.siliconPower.cpuWatts,
                snap.siliconPower.gpuWatts,
                snap.siliconPower.aneWatts,
                snap.siliconPower.dramWatts,
                snap.siliconPower.gpuUsagePercent
            ))
        } else {
            print("IOReport   : Unavailable")
        }
        let tempSummary = snap.thermalFan.primaryTemperature.map { String(format: "%.1f°C", $0) } ?? "N/A"
        let fanSummary = snap.thermalFan.fans.map { "Fan#\($0.id): \($0.currentRPM) RPM (\($0.minRPM)-\($0.maxRPM))" }.joined(separator: ", ")
        print("Thermal    : Primary \(tempSummary) | Sensors=\(snap.thermalFan.sensors.count) | Fans: \(fanSummary.isEmpty ? "None" : fanSummary)")
        let hw = snap.hardwareMedia
        let dispText = hw.displays.map { "\($0.name) \($0.pixelWidth)x\($0.pixelHeight)@\($0.refreshRateHz > 0 ? String(format: "%.0fHz", $0.refreshRateHz) : "ProMotion")\($0.isHiDPI ? " HiDPI" : "")" }.joined(separator: ", ")
        print("Display    : \(dispText.isEmpty ? "None" : dispText)")
        print("Audio/Cam  : \(hw.audioOutputName) @ \(String(format: "%.1f kHz", hw.audioSampleRateHz / 1000.0)) | MicActive=\(hw.isMicrophoneInUse) | CamActive=\(hw.isCameraInUse)")
        let usbText = hw.usbDevices.map { "\($0.name) [\($0.speedLabel)]" }.joined(separator: ", ")
        print("USB/TB     : \(usbText.isEmpty ? "None" : usbText)")
        if let watts = snap.batteryPower.adapterWatts {
            let vText = snap.batteryPower.adapterVoltageVolts.map { String(format: "%.0fV", $0) } ?? "--"
            let aText = snap.batteryPower.adapterCurrentAmps.map { String(format: "%.1fA", $0) } ?? "--"
            print("Adapter PD : \(watts)W (\(vText) · \(aText))")
        }
        print("--------------------------------------------------")
        print("Top CPU Apps:")
        for app in snap.topCPUApps {
            print(String(format: "  - %-24@ %6.1f%%  (%d procs, %@)", app.name as NSString, app.cpuPercent, app.pidsCount, ByteFormatter.memorySize(app.memoryBytes)))
        }
        print("Top Memory Apps:")
        for app in snap.topMemoryApps {
            print(String(format: "  - %-24@ %8@  (%d procs, %.1f%% CPU)", app.name as NSString, ByteFormatter.memorySize(app.memoryBytes) as NSString, app.pidsCount, app.cpuPercent))
        }
        print("==================================================")
    }
}
