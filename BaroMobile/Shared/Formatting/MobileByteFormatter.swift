import Foundation

public enum MobileByteFormatter {
    /// 紧凑速率格式（如 `0B`, `128K`, `4.2M`, `1.2G`）
    public static func compactRate(_ bytesPerSec: Double) -> String {
        guard bytesPerSec.isFinite else { return "--" }
        let value = max(0, bytesPerSec)
        if value < 999.5 {
            return "\(Int(value.rounded()))B"
        }
        let kb = value / 1_024
        if kb < 999.5 {
            return "\(max(1, Int(kb.rounded())))K"
        }
        let mb = kb / 1_024
        if mb < 99.95 {
            return String(format: "%.1fM", mb)
        }
        if mb < 999.5 {
            return "\(Int(mb.rounded()))M"
        }
        let gb = min(999_999.0, mb / 1_024)
        return gb >= 99.95 ? "\(Int(gb.rounded()))G" : String(format: "%.1fG", gb)
    }

    /// 详细网速格式（如 `4.28 MB/s`）
    public static func detailedRate(_ bytesPerSec: Double) -> String {
        guard bytesPerSec.isFinite else { return "--" }
        let value = max(0, bytesPerSec)
        if value < 999.5 {
            return "\(Int(value.rounded())) B/s"
        }
        let kb = value / 1_024
        if kb < 99.95 {
            return String(format: "%.1f KB/s", kb)
        }
        if kb < 999.5 {
            return "\(Int(kb.rounded())) KB/s"
        }
        let mb = kb / 1_024
        if mb < 99.995 {
            return String(format: "%.2f MB/s", mb)
        }
        if mb < 999.5 {
            return String(format: "%.1f MB/s", mb)
        }
        let gb = min(999_999.0, mb / 1_024)
        return String(format: "%.2f GB/s", gb)
    }

    /// 内存容量格式（1024 进制）
    public static func memorySize(_ bytes: UInt64) -> String {
        if bytes < 1_024 { return "\(bytes) B" }
        let kb = Double(bytes) / 1_024.0
        if kb < 999.5 {
            return "\(Int(kb.rounded())) KB"
        }
        let mb = kb / 1_024.0
        if mb < 99.95 {
            return String(format: "%.1f MB", mb)
        }
        if mb < 999.5 {
            return "\(Int(mb.rounded())) MB"
        }
        let gb = mb / 1_024.0
        return gb >= 99.95 ? "\(Int(gb.rounded())) GB" : String(format: "%.1f GB", gb)
    }

    /// 存储与网络流量格式（1000 进制，对齐 iOS“设置 - 通用 - iPhone 储存空间”口径）
    public static func storageSize(_ bytes: UInt64) -> String {
        if bytes < 1_000 { return "\(bytes) B" }
        let kb = Double(bytes) / 1_000.0
        if kb < 999.5 {
            return "\(Int(kb.rounded())) KB"
        }
        let mb = kb / 1_000.0
        if mb < 999.5 {
            return "\(Int(mb.rounded())) MB"
        }
        let gb = mb / 1_000.0
        if gb < 99.95 {
            return String(format: "%.1f GB", gb)
        }
        if gb < 999.5 {
            return "\(Int(gb.rounded())) GB"
        }
        let tb = gb / 1_000.0
        return String(format: "%.2f TB", tb)
    }

    /// 开机时长格式（如 `3d 5h` / `4h 12m` / `18m`）
    public static func uptime(_ seconds: TimeInterval) -> String {
        guard seconds.isFinite, seconds >= 0 else { return "0m" }
        let clamped = min(seconds, Double(Int.max / 2))
        let totalMinutes = max(0, Int(clamped) / 60)
        let days = totalMinutes / (24 * 60)
        let hours = (totalMinutes % (24 * 60)) / 60
        let minutes = totalMinutes % 60
        if days > 0 {
            return "\(days)d \(hours)h"
        }
        if hours > 0 {
            return "\(hours)h \(minutes)m"
        }
        return "\(minutes)m"
    }
}
