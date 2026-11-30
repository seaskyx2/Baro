import Foundation

public enum MobileSnapshotExporter {
    public static func formatPlainText(
        spec: MobileDeviceSpec,
        snapshot: MobileSystemSnapshot,
        health: MobileHealthSummary,
        lang: MobileResolvedLanguage
    ) -> String {
        let formatter = ISO8601DateFormatter()
        let timeStr = formatter.string(from: snapshot.timestamp)
        let maskedIP = sanitizeIP(snapshot.network.localIPAddress)

        var lines: [String] = []
        lines.append("Baro Mobile Snapshot (\(timeStr))")
        lines.append(
            "\(spec.deviceModelName) (\(spec.machineIdentifier)) · \(spec.chipName) · \(MobileByteFormatter.memorySize(spec.totalMemoryBytes)) · \(spec.osVersionString)"
        )
        lines.append(MobileL10n.t("健康摘要: ", "Health: ", lang: lang) + health.message)
        lines.append(
            String(
                format: "CPU: %.1f%% (P %.0f%% / E %.0f%%)",
                snapshot.cpu.totalUsagePercent,
                snapshot.cpu.pCoreUsagePercent,
                snapshot.cpu.eCoreUsagePercent
            )
        )
        lines.append(
            MobileL10n.t("内存: ", "Memory: ", lang: lang)
                + "\(MobileByteFormatter.memorySize(snapshot.memory.usedBytes)) / \(MobileByteFormatter.memorySize(snapshot.memory.totalBytes))"
                + " ("
                + MobileL10n.t("活跃 ", "App ", lang: lang)
                + MobileByteFormatter.memorySize(snapshot.memory.appBytes)
                + ", "
                + MobileL10n.t("联动 ", "Wired ", lang: lang)
                + MobileByteFormatter.memorySize(snapshot.memory.wiredBytes)
                + ", "
                + MobileL10n.t("压缩 ", "Comp ", lang: lang)
                + MobileByteFormatter.memorySize(snapshot.memory.compressedBytes)
                + ", "
                + MobileL10n.pressureDisplayName(snapshot.memory.pressure, lang: lang)
                + ")"
        )
        let netExtras = [
            snapshot.network.cellularRadioTech,
            snapshot.network.isVPNActive ? "VPN" : nil,
            snapshot.network.hasIPv6 ? "IPv6" : nil
        ].compactMap { $0 }.joined(separator: " ")
        let netExtraSuffix = netExtras.isEmpty ? "" : " (\(netExtras))"
        lines.append(
            MobileL10n.t("网络: ", "Network: ", lang: lang)
                + "\(MobileL10n.networkTypeTitle(snapshot.network.connectionType, lang: lang)) [\(snapshot.network.primaryInterface) \(maskedIP)]\(netExtraSuffix) "
                + "↓ \(MobileByteFormatter.detailedRate(snapshot.network.downloadBytesPerSec)) / ↑ \(MobileByteFormatter.detailedRate(snapshot.network.uploadBytesPerSec))"
        )
        lines.append(
            MobileL10n.t("存储: ", "Storage: ", lang: lang)
                + MobileL10n.t("剩余 ", "Free ", lang: lang)
                + MobileByteFormatter.storageSize(snapshot.storage.importantAvailableBytes)
                + " / "
                + MobileByteFormatter.storageSize(snapshot.storage.totalBytes)
                + " (\(Int(snapshot.storage.usedPercent.rounded()))%)"
        )
        let batText = snapshot.batteryThermal.batteryState == .simulator
            ? MobileL10n.t("模拟供电", "Simulator", lang: lang)
            : "\(Int(snapshot.batteryThermal.batteryPercent.rounded()))% (\(MobileL10n.batteryStateTitle(snapshot.batteryThermal.batteryState, lang: lang)))"
        lines.append(
            MobileL10n.t("电池与热态: ", "Battery & Thermal: ", lang: lang)
                + "\(batText) · \(MobileL10n.thermalDisplayName(snapshot.batteryThermal.thermalLevel, lang: lang))"
                + (snapshot.batteryThermal.isLowPowerMode ? MobileL10n.t(" · 低电量模式", " · Low Power", lang: lang) : "")
        )
        if snapshot.motion.isAvailable {
            lines.append(
                String(
                    format: MobileL10n.t("物理传感: 磁场 %.1f µT · 姿态 Pitch %.1f° / Roll %.1f°", "Sensors: Mag %.1f µT · Pitch %.1f° / Roll %.1f°", lang: lang),
                    snapshot.motion.magneticFieldMicroTesla,
                    snapshot.motion.pitchDegrees,
                    snapshot.motion.rollDegrees
                )
            )
        }
        if let hpa = snapshot.barometer.pressureHPa, snapshot.barometer.isRunning {
            lines.append(
                String(
                    format: MobileL10n.t("大气压: %.1f hPa (相对海拔 %+.1f m)", "Barometer: %.1f hPa (Rel Alt %+.1f m)", lang: lang),
                    hpa,
                    snapshot.barometer.relativeAltitudeMeters
                )
            )
        }
        if snapshot.mediaDisplay.brightnessPercent >= 0 {
            lines.append(
                MobileL10n.t("显示与音频: ", "Display & Audio: ", lang: lang)
                    + String(format: "%.0f%% · %dHz · %@ (%.0f%%)", snapshot.mediaDisplay.brightnessPercent, snapshot.mediaDisplay.maxRefreshRateHz, snapshot.mediaDisplay.audioOutputName, snapshot.mediaDisplay.outputVolumePercent)
            )
        }
        lines.append("Uptime: \(MobileByteFormatter.uptime(snapshot.uptimeSeconds))")
        return lines.joined(separator: "\n")
    }

    /// 脱敏处理 IPv4 末段与 IPv6 后半段，避免直接泄露局域网主机标识
    public static func sanitizeIP(_ ip: String) -> String {
        guard ip != "--", !ip.isEmpty else { return "--" }
        let parts = ip.split(separator: ".")
        if parts.count == 4 {
            return "\(parts[0]).\(parts[1]).\(parts[2]).*"
        }
        return "--"
    }
}
