import Foundation

public enum MobileSnapshotExporter {
    public static func formatPlainText(
        spec: MobileDeviceSpec,
        snapshot: MobileSystemSnapshot,
        health: MobileHealthSummary,
        lang: MobileResolvedLanguage
    ) -> String {
        let timeStr = snapshot.timestamp.formatted(.iso8601)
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
        let vpnBadge: String? = snapshot.network.isVPNActive
            ? (snapshot.network.activeVPNTunnelCount > 1 ? "VPN×\(snapshot.network.activeVPNTunnelCount)" : "VPN")
            : nil
        let netExtras = [
            snapshot.network.cellularRadioTech,
            vpnBadge,
            snapshot.network.hasIPv6 ? "IPv6" : nil,
            snapshot.network.primaryInterfaceMTU > 0 ? "MTU \(snapshot.network.primaryInterfaceMTU)" : nil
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
        let batText: String
        switch snapshot.batteryThermal.batteryState {
        case .simulator:
            batText = MobileL10n.t("模拟供电", "Simulator", lang: lang)
        case .unknown:
            batText = "-- (\(MobileL10n.batteryStateTitle(.unknown, lang: lang)))"
        default:
            batText = "\(Int(snapshot.batteryThermal.batteryPercent.rounded()))% (\(MobileL10n.batteryStateTitle(snapshot.batteryThermal.batteryState, lang: lang)))"
        }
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
            let safeAudio = sanitizeAudioRoute(portType: snapshot.mediaDisplay.audioOutputPortType, lang: lang)
            lines.append(
                MobileL10n.t("显示与音频: ", "Display & Audio: ", lang: lang)
                    + String(format: "%.0f%% · %dHz · %@ (%.0f%%)", snapshot.mediaDisplay.brightnessPercent, snapshot.mediaDisplay.maxRefreshRateHz, safeAudio, snapshot.mediaDisplay.outputVolumePercent)
            )
        }
        lines.append("Uptime: \(MobileByteFormatter.uptime(snapshot.uptimeSeconds))")
        return lines.joined(separator: "\n")
    }

    /// 将音频外设路由脱敏为通用连接类别，避免暴露用户姓名或个人蓝牙设备名称
    public static func sanitizeAudioRoute(portType: String, lang: MobileResolvedLanguage) -> String {
        let normalized = portType.lowercased()
        if normalized.contains("bluetooth") { return MobileL10n.t("蓝牙音频", "Bluetooth Audio", lang: lang) }
        if normalized.contains("airplay") { return "AirPlay" }
        if normalized.contains("car") { return "CarPlay" }
        if normalized.contains("headphone") || normalized.contains("headset") { return MobileL10n.t("有线耳机", "Headphones", lang: lang) }
        if normalized.contains("speaker") || normalized.contains("receiver") { return MobileL10n.t("内置扬声器", "Built-in Speaker", lang: lang) }
        if normalized.contains("usb") || normalized.contains("hdmi") { return MobileL10n.t("外接音频", "External Audio", lang: lang) }
        return MobileL10n.t("音频输出", "Audio Output", lang: lang)
    }

    /// 脱敏处理 IPv4：私网保留大类、公网彻底隐藏前缀，避免暴露运营商 /24 网段与设备主机标识
    public static func sanitizeIP(_ ip: String) -> String {
        guard ip != "--", !ip.isEmpty else { return "--" }
        let parts = ip.split(separator: ".", omittingEmptySubsequences: false)
        guard parts.count == 4,
              let o0 = UInt8(parts[0]),
              let o1 = UInt8(parts[1]),
              UInt8(parts[2]) != nil,
              UInt8(parts[3]) != nil else {
            return "--"
        }
        if o0 == 10 { return "10.*.*.*" }
        if o0 == 172 && (16...31).contains(o1) { return "172.\(o1).*.*" }
        if o0 == 192 && o1 == 168 { return "192.168.*.*" }
        if o0 == 100 && (64...127).contains(o1) { return "CGNAT (masked)" }
        return "Public IPv4 (masked)"
    }
}
