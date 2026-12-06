import Foundation

/// 生成纯文本、严格脱敏（不含任何 IP、用户名、主机名或磁盘个人路径）的只读系统快照
public enum SnapshotExporter {
    public static func formatPlainText(
        hostInfo: HostStaticInfo,
        snapshot: SystemSnapshot,
        health: HealthSummary,
        lang: ResolvedLanguage
    ) -> String {
        var lines: [String] = []
        lines.append(BaroL10n.t("## Baro 系统状态快照（只读脱敏）", "## Baro System Snapshot (Sanitized)", lang: lang))
        lines.append("- Host: \(hostInfo.chipName) | \(hostInfo.osVersionString) | RAM \(ByteFormatter.memorySize(hostInfo.totalMemoryBytes))")
        lines.append("- Uptime: \(ByteFormatter.uptime(snapshot.uptimeSeconds))")
        lines.append("- Health: \(health.message)")

        let cpuLine = String(
            format: "- CPU: %.1f%% (P: %.1f%% / E: %.1f%%) | Load: %.2f %.2f %.2f",
            snapshot.cpu.totalUsagePercent,
            snapshot.cpu.pCoreUsagePercent,
            snapshot.cpu.eCoreUsagePercent,
            snapshot.cpu.loadAverage1m,
            snapshot.cpu.loadAverage5m,
            snapshot.cpu.loadAverage15m
        )
        lines.append(cpuLine)

        lines.append(
            "- Memory: \(ByteFormatter.memorySize(snapshot.memory.usedBytes)) / \(ByteFormatter.memorySize(snapshot.memory.totalBytes)) (\(Int(snapshot.memory.usedPercent.rounded()))%) | Swap: \(ByteFormatter.memorySize(snapshot.memory.swapUsedBytes)) | Pressure: \(BaroL10n.pressureDisplayName(snapshot.memory.pressure, lang: lang))"
        )

        if snapshot.siliconPower.isAvailable {
            lines.append(
                String(
                    format: "- Power & GPU: %.1f W | GPU %d%%",
                    snapshot.siliconPower.packageWatts,
                    Int(snapshot.siliconPower.gpuUsagePercent.rounded())
                )
            )
        }

        if let temp = snapshot.thermalFan.primaryTemperature {
            let fanText = snapshot.thermalFan.fans.first.map { " | Fan \($0.currentRPM) RPM" } ?? ""
            lines.append(String(format: "- Thermal: %.1f°C%@", temp, fanText))
        }

        let hw = snapshot.hardwareMedia
        if !hw.displays.isEmpty || hw.audioSampleRateHz > 0 {
            let dispSummary = hw.displays.map { item -> String in
                item.refreshRateHz > 0
                    ? "\(item.pixelWidth)x\(item.pixelHeight)@\(Int(item.refreshRateHz.rounded()))Hz"
                    : "\(item.pixelWidth)x\(item.pixelHeight)"
            }.joined(separator: ", ")
            let audioText = hw.audioSampleRateHz > 0
                ? String(format: "%.1f kHz", hw.audioSampleRateHz / 1000.0)
                : "--"
            lines.append(
                "- Display & Audio: \(dispSummary.isEmpty ? "--" : dispSummary) | Audio \(audioText) | Mic \(hw.isMicrophoneInUse ? "In-Use" : "Idle") | Cam \(hw.isCameraInUse ? "In-Use" : "Idle")"
            )
        }
        if let watts = snapshot.batteryPower.adapterWatts {
            let pdSuffix: String
            if let v = snapshot.batteryPower.adapterVoltageVolts, let a = snapshot.batteryPower.adapterCurrentAmps {
                pdSuffix = String(format: " (%.0fV · %.1fA)", v, a)
            } else {
                pdSuffix = ""
            }
            lines.append("- Adapter PD: \(watts)W\(pdSuffix)")
        }
        if snapshot.batteryPower.hasInternalBattery || snapshot.batteryPower.adapterInputWatts != nil || snapshot.batteryPower.systemLoadWatts != nil {
            let bp = snapshot.batteryPower
            let inText = bp.adapterInputWatts.map { String(format: "%.1fW", $0) } ?? "--"
            let sysText = bp.systemLoadWatts.map { String(format: "%.1fW", $0) } ?? "--"
            let batSuffix = bp.hasInternalBattery
                ? String(format: " | Battery %@%.1fW", bp.powerWatts >= 0 ? "+" : "", bp.powerWatts)
                : ""
            lines.append("- Power Flow: Adapter \(inText) -> System \(sysText)\(batSuffix) [\(bp.powerFlowMode.rawValue)] (\(bp.isRealTimePowerFlow ? "SMC" : "Gauge"))")
        }

        let ifaceSummary: String = {
            var parts: [String] = []
            if !snapshot.network.activeInterfaces.isEmpty {
                let items = snapshot.network.activeInterfaces.prefix(4).map { iface -> String in
                    var seg = "\(iface.kind.rawValue):\(iface.name)"
                    if iface.isPrimary { seg += "(Primary)" }
                    if let speed = iface.linkSpeedLabel { seg += "[\(speed)]" }
                    return seg
                }.joined(separator: ", ")
                parts.append("Links \(items)")
            }
            if snapshot.network.vpnTunnelCount > 0 {
                parts.append("utun ×\(snapshot.network.vpnTunnelCount)")
            }
            return parts.isEmpty ? "" : " | " + parts.joined(separator: " | ")
        }()
        lines.append(
            "- Network: ↓ \(ByteFormatter.detailedRate(snapshot.network.downloadBytesPerSec)) | ↑ \(ByteFormatter.detailedRate(snapshot.network.uploadBytesPerSec)) | Session \(ByteFormatter.diskSize(snapshot.network.sessionDownloadBytes + snapshot.network.sessionUploadBytes))\(ifaceSummary)"
        )

        if let vol = snapshot.disk.primaryVolume {
            var diskLine = "- Storage: \(ByteFormatter.diskSize(vol.availableBytes)) free / \(ByteFormatter.diskSize(vol.totalBytes)) (\(Int(vol.usedPercent.rounded()))% used)"
            if let smart = snapshot.disk.smart, smart.isAvailable {
                diskLine += " | SSD Health \(smart.healthPercent)% | TBW \(ByteFormatter.diskSize(smart.totalBytesWritten))"
            }
            lines.append(diskLine)
        }

        if !snapshot.sleepBlockers.isEmpty {
            let names = snapshot.sleepBlockers.map(\.processName).joined(separator: ", ")
            lines.append("- Sleep Assertions: \(names)")
        }

        if !snapshot.topCPUApps.isEmpty {
            let topCPU = snapshot.topCPUApps.prefix(5).map {
                "\($0.name) (\(String(format: "%.1f%%", $0.cpuPercent)), \(ByteFormatter.memorySize($0.memoryBytes)))"
            }.joined(separator: "; ")
            lines.append("- Top CPU Apps: \(topCPU)")
        }

        if !snapshot.topMemoryApps.isEmpty {
            let topMem = snapshot.topMemoryApps.prefix(5).map {
                "\($0.name) (\(ByteFormatter.memorySize($0.memoryBytes)))"
            }.joined(separator: "; ")
            lines.append("- Top Memory Apps: \(topMem)")
        }

        return lines.joined(separator: "\n")
    }
}
