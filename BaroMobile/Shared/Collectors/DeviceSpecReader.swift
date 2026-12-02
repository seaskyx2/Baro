import Darwin
import Foundation
import Metal

public enum DeviceSpecReader {
    public static let machHostPort: mach_port_t = mach_host_self()

    public static func readStaticSpec(
        maxRefreshRateHz: Int = 60,
        screenResolutionText: String = "--",
        includeGPU: Bool = true
    ) -> MobileDeviceSpec {
        let rawMachine = sysctlString("hw.machine") ?? "Unknown"
        let simModel = ProcessInfo.processInfo.environment["SIMULATOR_MODEL_IDENTIFIER"]
        let isSim = (rawMachine == "x86_64" || rawMachine == "arm64") && simModel != nil
        let effectiveMachine = simModel ?? rawMachine

        let mapped = mapModel(effectiveMachine)
        let totalMemory = sysctlUInt64("hw.memsize") ?? ProcessInfo.processInfo.physicalMemory
        let pCores = Int(sysctlInt32("hw.perflevel0.logicalcpu") ?? 0)
        let eCores = Int(sysctlInt32("hw.perflevel1.logicalcpu") ?? 0)
        let totalCores = Int(sysctlInt32("hw.ncpu") ?? Int32(ProcessInfo.processInfo.processorCount))

        let ver = ProcessInfo.processInfo.operatingSystemVersion
        let osPrefix = effectiveMachine.hasPrefix("iPad") ? "iPadOS" : "iOS"
        let osVersion = "\(osPrefix) \(ver.majorVersion).\(ver.minorVersion)\(ver.patchVersion > 0 ? ".\(ver.patchVersion)" : "")"

        let gpuDevice = includeGPU ? MTLCreateSystemDefaultDevice() : nil
        let gpuName = gpuDevice?.name ?? "\(mapped.chip) GPU"
        let gpuFamily = detectGPUFamily(gpuDevice)
        let supportsRaytracing = gpuDevice?.supportsRaytracing ?? false
        let maxWorkingSet = gpuDevice?.recommendedMaxWorkingSetSize ?? 0

        return MobileDeviceSpec(
            machineIdentifier: effectiveMachine,
            deviceModelName: mapped.model,
            chipName: mapped.chip,
            gpuName: gpuName,
            gpuFamilyName: gpuFamily,
            gpuSupportsRaytracing: supportsRaytracing,
            gpuRecommendedMaxMemoryBytes: maxWorkingSet,
            osVersionString: osVersion,
            totalMemoryBytes: totalMemory,
            pCoreCount: pCores,
            eCoreCount: eCores,
            totalCoreCount: totalCores,
            maxRefreshRateHz: maxRefreshRateHz,
            screenResolutionText: screenResolutionText,
            isSimulator: isSim,
            biometryKind: inferBiometryKind(for: effectiveMachine, modelName: mapped.model)
        )
    }

    /// 纯静态机型表推导生物识别硬件能力（无需引入 LocalAuthentication 框架，零 ITMS-90683 风险）
    public static func inferBiometryKind(for identifier: String, modelName: String) -> MobileBiometryKind {
        let lowerID = identifier.lowercased()
        let lowerModel = modelName.lowercased()

        if lowerID.hasPrefix("realitydevice") || lowerModel.contains("vision") {
            return .opticID
        }
        if lowerID.hasPrefix("iphone") {
            // iPhone SE (第 1/2/3 代) 及 iPhone 8/7/6 等带 Home 键机型使用 Touch ID
            if lowerModel.contains("iphone se")
                || ["iphone14,6", "iphone12,8", "iphone8,4"].contains(lowerID) {
                return .touchID
            }
            if let majorStr = lowerID.dropFirst("iphone".count).split(separator: ",").first,
               let major = Int(majorStr) {
                if major <= 10 && !["iphone10,3", "iphone10,6"].contains(lowerID) {
                    return .touchID
                }
                return .faceID
            }
            return .faceID
        }
        if lowerID.hasPrefix("ipad") {
            // iPad Air / iPad mini / 标准 iPad 使用 Touch ID；iPad Pro (2018+) 使用 Face ID
            if lowerModel.contains("ipad pro")
                || ["ipad17,1", "ipad17,2", "ipad17,3", "ipad17,4",
                    "ipad16,3", "ipad16,4", "ipad16,5", "ipad16,6",
                    "ipad14,3", "ipad14,4", "ipad14,5", "ipad14,6",
                    "ipad13,4", "ipad13,5", "ipad13,6", "ipad13,7", "ipad13,8", "ipad13,9", "ipad13,10", "ipad13,11",
                    "ipad8,1", "ipad8,2", "ipad8,3", "ipad8,4", "ipad8,5", "ipad8,6", "ipad8,7", "ipad8,8",
                    "ipad8,9", "ipad8,10", "ipad8,11", "ipad8,12"].contains(lowerID) {
                return .faceID
            }
            return .touchID
        }
        return .none
    }

    private static func detectGPUFamily(_ device: MTLDevice?) -> String {
        guard let device else { return "--" }
        let candidates: [(Int, String)] = [
            (1011, "Apple11"),
            (1010, "Apple10"),
            (1009, "Apple9"),
            (1008, "Apple8"),
            (1007, "Apple7"),
            (1006, "Apple6"),
            (1005, "Apple5"),
            (1004, "Apple4")
        ]
        for (raw, label) in candidates {
            if let fam = MTLGPUFamily(rawValue: raw), device.supportsFamily(fam) {
                return label
            }
        }
        return "Apple GPU"
    }

    public static func uptimeSeconds() -> TimeInterval {
        var boottime = timeval()
        var size = MemoryLayout<timeval>.stride
        var mib: [Int32] = [CTL_KERN, KERN_BOOTTIME]
        guard sysctl(&mib, 2, &boottime, &size, nil, 0) == 0 else {
            return ProcessInfo.processInfo.systemUptime
        }
        var now = timeval()
        gettimeofday(&now, nil)
        let elapsed = Double(now.tv_sec - boottime.tv_sec) + Double(now.tv_usec - boottime.tv_usec) / 1_000_000.0
        return max(0, elapsed)
    }

    public static func mapModel(_ identifier: String) -> (model: String, chip: String) {
        if let hit = knownModels[identifier] {
            return hit
        }
        if identifier.hasPrefix("iPad") {
            return (identifier, "Apple Silicon")
        }
        if identifier.hasPrefix("iPhone") {
            return (identifier, "Apple A-Series")
        }
        if let brand = sysctlString("machdep.cpu.brand_string"), !brand.isEmpty {
            return (identifier, brand)
        }
        return (identifier, "Apple Silicon")
    }

    private static let knownModels: [String: (model: String, chip: String)] = [
        // iPhone 17 / Air / 17 Pro 系列 (2025)
        "iPhone18,1": ("iPhone 17 Pro", "Apple A19 Pro"),
        "iPhone18,2": ("iPhone 17 Pro Max", "Apple A19 Pro"),
        "iPhone18,3": ("iPhone 17", "Apple A19"),
        "iPhone18,4": ("iPhone Air", "Apple A19 Pro"),
        // iPhone 16 系列 (2024-2025)
        "iPhone17,1": ("iPhone 16 Pro", "Apple A18 Pro"),
        "iPhone17,2": ("iPhone 16 Pro Max", "Apple A18 Pro"),
        "iPhone17,3": ("iPhone 16", "Apple A18"),
        "iPhone17,4": ("iPhone 16 Plus", "Apple A18"),
        "iPhone17,5": ("iPhone 16e", "Apple A18"),
        // iPhone 15 系列
        "iPhone16,1": ("iPhone 15 Pro", "Apple A17 Pro"),
        "iPhone16,2": ("iPhone 15 Pro Max", "Apple A17 Pro"),
        "iPhone15,4": ("iPhone 15", "Apple A16 Bionic"),
        "iPhone15,5": ("iPhone 15 Plus", "Apple A16 Bionic"),
        // iPhone 14 系列
        "iPhone15,2": ("iPhone 14 Pro", "Apple A16 Bionic"),
        "iPhone15,3": ("iPhone 14 Pro Max", "Apple A16 Bionic"),
        "iPhone14,7": ("iPhone 14", "Apple A15 Bionic"),
        "iPhone14,8": ("iPhone 14 Plus", "Apple A15 Bionic"),
        // iPhone 13 & SE 3
        "iPhone14,2": ("iPhone 13 Pro", "Apple A15 Bionic"),
        "iPhone14,3": ("iPhone 13 Pro Max", "Apple A15 Bionic"),
        "iPhone14,4": ("iPhone 13 mini", "Apple A15 Bionic"),
        "iPhone14,5": ("iPhone 13", "Apple A15 Bionic"),
        "iPhone14,6": ("iPhone SE (3rd gen)", "Apple A15 Bionic"),
        // iPhone 12 系列
        "iPhone13,1": ("iPhone 12 mini", "Apple A14 Bionic"),
        "iPhone13,2": ("iPhone 12", "Apple A14 Bionic"),
        "iPhone13,3": ("iPhone 12 Pro", "Apple A14 Bionic"),
        "iPhone13,4": ("iPhone 12 Pro Max", "Apple A14 Bionic"),
        // iPhone 11 & SE 2
        "iPhone12,1": ("iPhone 11", "Apple A13 Bionic"),
        "iPhone12,3": ("iPhone 11 Pro", "Apple A13 Bionic"),
        "iPhone12,5": ("iPhone 11 Pro Max", "Apple A13 Bionic"),
        "iPhone12,8": ("iPhone SE (2nd gen)", "Apple A13 Bionic"),
        // iPad Pro (M4 / M5)
        "iPad17,1": ("iPad Pro 11\" (M5)", "Apple M5"),
        "iPad17,2": ("iPad Pro 11\" (M5)", "Apple M5"),
        "iPad17,3": ("iPad Pro 13\" (M5)", "Apple M5"),
        "iPad17,4": ("iPad Pro 13\" (M5)", "Apple M5"),
        "iPad16,3": ("iPad Pro 11\" (M4)", "Apple M4"),
        "iPad16,4": ("iPad Pro 11\" (M4)", "Apple M4"),
        "iPad16,5": ("iPad Pro 13\" (M4)", "Apple M4"),
        "iPad16,6": ("iPad Pro 13\" (M4)", "Apple M4"),
        // iPad Pro (M2 / M1)
        "iPad14,3": ("iPad Pro 11\" (4th gen)", "Apple M2"),
        "iPad14,4": ("iPad Pro 11\" (4th gen)", "Apple M2"),
        "iPad14,5": ("iPad Pro 12.9\" (6th gen)", "Apple M2"),
        "iPad14,6": ("iPad Pro 12.9\" (6th gen)", "Apple M2"),
        "iPad13,4": ("iPad Pro 11\" (3rd gen)", "Apple M1"),
        "iPad13,5": ("iPad Pro 11\" (3rd gen)", "Apple M1"),
        "iPad13,6": ("iPad Pro 11\" (3rd gen)", "Apple M1"),
        "iPad13,7": ("iPad Pro 11\" (3rd gen)", "Apple M1"),
        "iPad13,8": ("iPad Pro 12.9\" (5th gen)", "Apple M1"),
        "iPad13,9": ("iPad Pro 12.9\" (5th gen)", "Apple M1"),
        "iPad13,10": ("iPad Pro 12.9\" (5th gen)", "Apple M1"),
        "iPad13,11": ("iPad Pro 12.9\" (5th gen)", "Apple M1"),
        // iPad Air (M3 / M2 / M1)
        "iPad15,3": ("iPad Air 11\" (M3)", "Apple M3"),
        "iPad15,4": ("iPad Air 11\" (M3)", "Apple M3"),
        "iPad15,5": ("iPad Air 13\" (M3)", "Apple M3"),
        "iPad15,6": ("iPad Air 13\" (M3)", "Apple M3"),
        "iPad14,8": ("iPad Air 11\" (M2)", "Apple M2"),
        "iPad14,9": ("iPad Air 11\" (M2)", "Apple M2"),
        "iPad14,10": ("iPad Air 13\" (M2)", "Apple M2"),
        "iPad14,11": ("iPad Air 13\" (M2)", "Apple M2"),
        "iPad13,16": ("iPad Air (5th gen)", "Apple M1"),
        "iPad13,17": ("iPad Air (5th gen)", "Apple M1"),
        // iPad mini & iPad
        "iPad16,1": ("iPad mini (A17 Pro)", "Apple A17 Pro"),
        "iPad16,2": ("iPad mini (A17 Pro)", "Apple A17 Pro"),
        "iPad14,1": ("iPad mini (6th gen)", "Apple A15 Bionic"),
        "iPad14,2": ("iPad mini (6th gen)", "Apple A15 Bionic"),
        "iPad15,7": ("iPad (A16)", "Apple A16"),
        "iPad15,8": ("iPad (A16)", "Apple A16"),
        "iPad13,18": ("iPad (10th gen)", "Apple A14 Bionic"),
        "iPad13,19": ("iPad (10th gen)", "Apple A14 Bionic")
    ]

    public static func sysctlString(_ name: String) -> String? {
        var size = 0
        guard sysctlbyname(name, nil, &size, nil, 0) == 0, size > 0 else { return nil }
        var buffer = [CChar](repeating: 0, count: size)
        guard sysctlbyname(name, &buffer, &size, nil, 0) == 0 else { return nil }
        let bytes = buffer.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }
        return String(decoding: bytes, as: UTF8.self)
    }

    public static func sysctlInt32(_ name: String) -> Int32? {
        var value: Int32 = 0
        var size = MemoryLayout<Int32>.stride
        guard sysctlbyname(name, &value, &size, nil, 0) == 0 else { return nil }
        return value
    }

    public static func sysctlUInt64(_ name: String) -> UInt64? {
        var value: UInt64 = 0
        var size = MemoryLayout<UInt64>.stride
        guard sysctlbyname(name, &value, &size, nil, 0) == 0 else { return nil }
        return value
    }
}
