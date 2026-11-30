import Foundation

public enum MobileHealthAnalyzer {
    public static func analyze(
        snapshot: MobileSystemSnapshot,
        language: MobileResolvedLanguage = .zhHans
    ) -> MobileHealthSummary {
        let thermal = snapshot.batteryThermal.thermalLevel
        let cpu = snapshot.cpu.totalUsagePercent
        let pressure = snapshot.memory.pressure
        let storage = snapshot.storage
        let isLowPower = snapshot.batteryThermal.isLowPowerMode
        let batteryPct = snapshot.batteryThermal.batteryPercent
        let isUnplugged = snapshot.batteryThermal.batteryState == .unplugged

        if thermal == .critical {
            return MobileHealthSummary(
                level: .elevated,
                message: MobileL10n.t("机身过热降频 · 建议静置散热", "Thermal Critical · Performance throttled", lang: language),
                needleStress: 0.96
            )
        }

        if storage.totalBytes > 0 && (storage.importantAvailableBytes < 8_000_000_000 || storage.usedPercent >= 95.0) {
            let freeStr = MobileByteFormatter.storageSize(storage.importantAvailableBytes)
            return MobileHealthSummary(
                level: .elevated,
                message: MobileL10n.t("存储空间告急 · 仅余 \(freeStr)", "Storage Critical · Only \(freeStr) free", lang: language),
                needleStress: 0.88
            )
        }

        if pressure == .critical {
            let pct = Int(snapshot.memory.usedPercent.rounded())
            return MobileHealthSummary(
                level: .elevated,
                message: MobileL10n.t("内存压力紧张 · 已用 \(pct)%", "Memory Critical · \(pct)% used", lang: language),
                needleStress: 0.85
            )
        }

        if thermal == .serious {
            return MobileHealthSummary(
                level: .elevated,
                message: MobileL10n.t("机身偏热 · 高负载运行中", "Thermal Serious · Device running hot", lang: language),
                needleStress: 0.78
            )
        }

        if cpu >= 80.0 {
            let pct = Int(cpu.rounded())
            return MobileHealthSummary(
                level: .elevated,
                message: MobileL10n.t("CPU 高负载 · 占用 \(pct)%", "High CPU Load · \(pct)%", lang: language),
                needleStress: 0.76
            )
        }

        if pressure == .warning {
            let pct = Int(snapshot.memory.usedPercent.rounded())
            return MobileHealthSummary(
                level: .moderate,
                message: MobileL10n.t("内存占用偏高 · 已用 \(pct)%", "Memory Elevated · \(pct)% used", lang: language),
                needleStress: 0.58
            )
        }

        if storage.totalBytes > 0 && (storage.importantAvailableBytes < 15_000_000_000 || storage.usedPercent >= 90.0) {
            let freeStr = MobileByteFormatter.storageSize(storage.importantAvailableBytes)
            return MobileHealthSummary(
                level: .moderate,
                message: MobileL10n.t("存储空间偏紧 · 剩余 \(freeStr)", "Storage Tight · \(freeStr) free", lang: language),
                needleStress: 0.54
            )
        }

        if thermal == .fair {
            return MobileHealthSummary(
                level: .moderate,
                message: MobileL10n.t("机身微温 · 运行平稳", "Slightly Warm · Running steady", lang: language),
                needleStress: 0.48
            )
        }

        if cpu >= 50.0 {
            let pct = Int(cpu.rounded())
            return MobileHealthSummary(
                level: .moderate,
                message: MobileL10n.t("负载中等 · CPU \(pct)%", "Moderate Load · CPU \(pct)%", lang: language),
                needleStress: 0.45
            )
        }

        if isUnplugged && batteryPct <= 15.0 {
            let pct = Int(batteryPct.rounded())
            return MobileHealthSummary(
                level: .moderate,
                message: MobileL10n.t("电量偏低 · 剩余 \(pct)%", "Low Battery · \(pct)% left", lang: language),
                needleStress: 0.50
            )
        }

        if isLowPower {
            return MobileHealthSummary(
                level: .calm,
                message: MobileL10n.t("低电量模式 · 节能运行中", "Low Power Mode · Conserving energy", lang: language),
                needleStress: 0.25
            )
        }

        let stressBase = max(0.08, min(0.32, cpu / 100.0 * 0.4 + snapshot.memory.usedPercent / 100.0 * 0.2))
        return MobileHealthSummary(
            level: .calm,
            message: MobileL10n.t("设备平静 · 运行流畅", "Calm · Running smoothly", lang: language),
            needleStress: stressBase
        )
    }
}
