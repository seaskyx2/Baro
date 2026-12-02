import CoreAudio
import CoreGraphics
import CoreMediaIO
import Foundation
import IOKit

/// 纯只读硬件连接与音视频状态采集器（零权限弹窗：IOKit USB/雷雳 + CoreGraphics 显示 + CoreAudio 采样率/麦克风占用 + CoreMediaIO 摄像头占用）
public final class HardwareMediaCollector: @unchecked Sendable {
    public init() {}

    public func sample() -> HardwareMediaStatusSnapshot {
        let usb = readUSBDevices() + readThunderboltLinks()
        let displays = readDisplays()
        let audio = readAudioOutputAndMicUsage()
        let cameraInUse = readCameraInUse()

        return HardwareMediaStatusSnapshot(
            displays: displays,
            usbDevices: usb,
            audioOutputName: audio.outputName,
            audioSampleRateHz: audio.sampleRateHz,
            isMicrophoneInUse: audio.isMicInUse,
            isCameraInUse: cameraInUse
        )
    }

    // MARK: - USB & Thunderbolt Negotiation Speeds (IOKit)

    /// 解析现代 IOUSBHost `USBSpeed` 枚举 (`kIOUSBHostConnectionSpeed*`)：
    /// 0=None, 1=Full(12M), 2=Low(1.5M), 3=High(480M), 4=Super(5G), 5=SuperPlus(10G), 6=SuperPlusBy2(20G)
    public static func parseUSBHostSpeedTier(_ rawSpeed: Int) -> (mbps: Int, label: String, isSlowUSB2: Bool) {
        switch rawSpeed {
        case 1: return (12, "12 Mb/s (USB 1.1)", false)
        case 2: return (1, "1.5 Mb/s (USB 1.0)", false)
        case 3: return (480, "480 Mb/s (USB 2.0)", true)
        case 4: return (5_000, "5 Gb/s (USB 3.0)", false)
        case 5: return (10_000, "10 Gb/s (USB 3.2)", false)
        case 6: return (20_000, "20 Gb/s (USB 3.2×2)", false)
        default: return (0, "USB", false)
        }
    }

    /// 解析传统 IOKit `Device Speed` 枚举 (`kUSBDeviceSpeed*`)：
    /// 0=Low(1.5M), 1=Full(12M), 2=High(480M), 3=Super(5G), 4=SuperPlus(10G), 5=SuperPlusBy2(20G)
    public static func parseUSBSpeedTier(_ rawSpeed: Int) -> (mbps: Int, label: String, isSlowUSB2: Bool) {
        switch rawSpeed {
        case 0: return (1, "1.5 Mb/s (USB 1.0)", false)
        case 1: return (12, "12 Mb/s (USB 1.1)", false)
        case 2: return (480, "480 Mb/s (USB 2.0)", true)
        case 3: return (5_000, "5 Gb/s (USB 3.0)", false)
        case 4: return (10_000, "10 Gb/s (USB 3.2)", false)
        case 5: return (20_000, "20 Gb/s (USB 3.2×2)", false)
        case 6: return (40_000, "40 Gb/s (USB4)", false)
        default: return (0, "USB", false)
        }
    }

    public static func parseUSBDeviceProperties(
        _ props: [String: Any],
        entryIndex: Int
    ) -> USBDeviceSpeedInfo? {
        if (props["Built-In"] as? Bool) == true {
            return nil
        }
        if let nonRemovable = props["non-removable"] as? String, nonRemovable.lowercased() == "yes" {
            return nil
        }

        let rawName = (props["USB Product Name"] as? String)
            ?? (props["kUSBProductString"] as? String)
            ?? (props["Product"] as? String)
            ?? ""
        let trimmedName = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmedName.isEmpty else { return nil }
        if trimmedName.contains("Root Hub") || trimmedName.contains("Apple Internal") {
            return nil
        }

        let tier: (mbps: Int, label: String, isSlowUSB2: Bool)
        if let hostSpeed = (props["USBSpeed"] as? NSNumber)?.intValue {
            tier = parseUSBHostSpeedTier(hostSpeed)
        } else if let legacySpeed = (props["Device Speed"] as? NSNumber)?.intValue {
            tier = parseUSBSpeedTier(legacySpeed)
        } else {
            return nil
        }
        guard tier.mbps > 0 else { return nil }

        let vendor = ((props["USB Vendor Name"] as? String)
            ?? (props["kUSBVendorString"] as? String)
            ?? "").trimmingCharacters(in: .whitespacesAndNewlines)

        let locID = (props["locationID"] as? NSNumber)?.uint64Value ?? UInt64(entryIndex)
        return USBDeviceSpeedInfo(
            id: "usb-\(locID)-\(trimmedName)",
            name: trimmedName,
            vendor: vendor,
            speedMbps: tier.mbps,
            speedLabel: tier.label,
            busKind: "USB",
            isSlowUSB2: tier.isSlowUSB2
        )
    }

    public static func parseThunderboltSwitchProperties(
        _ props: [String: Any],
        entryIndex: Int
    ) -> USBDeviceSpeedInfo? {
        // Route String == 0 为 Mac 本机根控制器，跳过，仅保留外接真实 Thunderbolt / USB4 设备
        let route = (props["Route String"] as? NSNumber)?.uint64Value ?? 0
        guard route != 0 else { return nil }

        let deviceName = ((props["Device Model Name"] as? String)
            ?? (props["Device Name"] as? String)
            ?? "Thunderbolt Device").trimmingCharacters(in: .whitespacesAndNewlines)
        guard !deviceName.isEmpty else { return nil }

        let vendor = ((props["Device Vendor Name"] as? String)
            ?? (props["Vendor Name"] as? String)
            ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let uid = (props["UID"] as? NSNumber)?.uint64Value ?? UInt64(entryIndex)

        let rawLinkGbps = (props["Current Link Speed"] as? NSNumber)?.intValue
            ?? (props["Target Link Speed"] as? NSNumber)?.intValue
        let speedMbps: Int
        let speedLabel: String
        if let gbps = rawLinkGbps, gbps > 0 {
            speedMbps = gbps * 1_000
            speedLabel = "\(gbps) Gb/s (TB)"
        } else {
            speedMbps = 0
            speedLabel = "Thunderbolt"
        }

        return USBDeviceSpeedInfo(
            id: "tb-\(uid)",
            name: deviceName,
            vendor: vendor,
            speedMbps: speedMbps,
            speedLabel: speedLabel,
            busKind: "Thunderbolt",
            isSlowUSB2: false
        )
    }

    private func readUSBDevices() -> [USBDeviceSpeedInfo] {
        guard let matching = IOServiceMatching("IOUSBHostDevice") else { return [] }
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, matching, &iterator) == KERN_SUCCESS else {
            return []
        }
        defer { IOObjectRelease(iterator) }

        var list: [USBDeviceSpeedInfo] = []
        var seen = Set<String>()
        var idx = 0
        var service = IOIteratorNext(iterator)
        while service != 0 {
            defer {
                IOObjectRelease(service)
                service = IOIteratorNext(iterator)
                idx += 1
            }
            var propsUnmanaged: Unmanaged<CFMutableDictionary>?
            guard IORegistryEntryCreateCFProperties(service, &propsUnmanaged, kCFAllocatorDefault, 0) == KERN_SUCCESS,
                  let props = propsUnmanaged?.takeRetainedValue() as? [String: Any],
                  let item = Self.parseUSBDeviceProperties(props, entryIndex: idx) else {
                continue
            }
            if !seen.contains(item.id) {
                seen.insert(item.id)
                list.append(item)
            }
        }
        return list
    }

    private func readThunderboltLinks() -> [USBDeviceSpeedInfo] {
        guard let matching = IOServiceMatching("IOThunderboltSwitch") else { return [] }
        var iterator: io_iterator_t = 0
        guard IOServiceGetMatchingServices(kIOMainPortDefault, matching, &iterator) == KERN_SUCCESS else {
            return []
        }
        defer { IOObjectRelease(iterator) }

        var list: [USBDeviceSpeedInfo] = []
        var seen = Set<String>()
        var idx = 0
        var service = IOIteratorNext(iterator)
        while service != 0 {
            defer {
                IOObjectRelease(service)
                service = IOIteratorNext(iterator)
                idx += 1
            }
            var propsUnmanaged: Unmanaged<CFMutableDictionary>?
            guard IORegistryEntryCreateCFProperties(service, &propsUnmanaged, kCFAllocatorDefault, 0) == KERN_SUCCESS,
                  let props = propsUnmanaged?.takeRetainedValue() as? [String: Any],
                  let item = Self.parseThunderboltSwitchProperties(props, entryIndex: idx) else {
                continue
            }
            if !seen.contains(item.id) {
                seen.insert(item.id)
                list.append(item)
            }
        }
        return list
    }

    // MARK: - Displays (CoreGraphics)

    private func readDisplays() -> [DisplayHardwareInfo] {
        var displayCount: UInt32 = 0
        guard CGGetOnlineDisplayList(0, nil, &displayCount) == .success, displayCount > 0 else {
            return []
        }
        var displayIDs = [CGDirectDisplayID](repeating: 0, count: Int(displayCount))
        var actualCount: UInt32 = 0
        guard CGGetOnlineDisplayList(displayCount, &displayIDs, &actualCount) == .success else {
            return []
        }

        var result: [DisplayHardwareInfo] = []
        for id in displayIDs.prefix(Int(actualCount)) {
            let mode = CGDisplayCopyDisplayMode(id)
            let pxW = mode?.pixelWidth ?? Int(CGDisplayPixelsWide(id))
            let pxH = mode?.pixelHeight ?? Int(CGDisplayPixelsHigh(id))
            let ptW = max(1, Int(CGDisplayBounds(id).width))
            let ptH = max(1, Int(CGDisplayBounds(id).height))
            let refresh = mode?.refreshRate ?? 0
            let isBuiltIn = CGDisplayIsBuiltin(id) != 0
            let isHiDPI = pxW > ptW || pxH > ptH
            let fallbackName = isBuiltIn ? "Built-in Display" : "External #\(result.count + 1)"

            result.append(
                DisplayHardwareInfo(
                    id: UInt32(id),
                    name: fallbackName,
                    pixelWidth: pxW,
                    pixelHeight: pxH,
                    isBuiltIn: isBuiltIn,
                    isHiDPI: isHiDPI,
                    refreshRateHz: refresh
                )
            )
        }
        return result
    }

    // MARK: - Audio Sample Rate & Microphone In-Use (CoreAudio, Zero Prompts)

    private func readAudioOutputAndMicUsage() -> (outputName: String, sampleRateHz: Double, isMicInUse: Bool) {
        var outputName = "--"
        var sampleRateHz = 0.0

        var defaultOutID = AudioObjectID(0)
        var size = UInt32(MemoryLayout<AudioObjectID>.stride)
        var outAddr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDefaultOutputDevice,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        if AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &outAddr, 0, nil, &size, &defaultOutID) == noErr,
           defaultOutID != 0 {
            var rate = Float64(0)
            var rateSize = UInt32(MemoryLayout<Float64>.stride)
            var rateAddr = AudioObjectPropertyAddress(
                mSelector: kAudioDevicePropertyNominalSampleRate,
                mScope: kAudioObjectPropertyScopeGlobal,
                mElement: kAudioObjectPropertyElementMain
            )
            if AudioObjectGetPropertyData(defaultOutID, &rateAddr, 0, nil, &rateSize, &rate) == noErr, rate > 0 {
                sampleRateHz = Double(rate)
            }

            if let cfName = readAudioDeviceName(deviceID: defaultOutID) {
                outputName = cfName
            }
        }

        // 检查带有输入声道的音频设备是否正在进行输入采集（优先使用 ScopeInput，杜绝全双工设备仅播音频时误报）
        var isMicInUse = false
        var devPropSize: UInt32 = 0
        var devAddr = AudioObjectPropertyAddress(
            mSelector: kAudioHardwarePropertyDevices,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        if AudioObjectGetPropertyDataSize(AudioObjectID(kAudioObjectSystemObject), &devAddr, 0, nil, &devPropSize) == noErr,
           devPropSize > 0 {
            let count = Int(devPropSize) / MemoryLayout<AudioObjectID>.stride
            if count > 0 {
                var devices = [AudioObjectID](repeating: 0, count: count)
                var bufSize = UInt32(count * MemoryLayout<AudioObjectID>.stride)
                if AudioObjectGetPropertyData(AudioObjectID(kAudioObjectSystemObject), &devAddr, 0, nil, &bufSize, &devices) == noErr {
                    let actualCount = min(count, Int(bufSize) / MemoryLayout<AudioObjectID>.stride)
                    for dev in devices.prefix(actualCount) where dev != 0 {
                        guard isAudioDeviceInputRunning(dev) else { continue }
                        isMicInUse = true
                        break
                    }
                }
            }
        }

        return (outputName, sampleRateHz, isMicInUse)
    }

    private func isAudioDeviceInputRunning(_ deviceID: AudioObjectID) -> Bool {
        var inStreamSize: UInt32 = 0
        var inStreamAddr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyStreams,
            mScope: kAudioObjectPropertyScopeInput,
            mElement: kAudioObjectPropertyElementMain
        )
        guard AudioObjectGetPropertyDataSize(deviceID, &inStreamAddr, 0, nil, &inStreamSize) == noErr,
              inStreamSize > 0 else {
            return false
        }

        // 读取输入流 ID 并校验至少一条输入流处于 active 状态
        let streamCount = Int(inStreamSize) / MemoryLayout<AudioStreamID>.stride
        guard streamCount > 0 else { return false }
        var streamIDs = [AudioStreamID](repeating: 0, count: streamCount)
        var streamBufSize = UInt32(streamCount * MemoryLayout<AudioStreamID>.stride)
        guard AudioObjectGetPropertyData(deviceID, &inStreamAddr, 0, nil, &streamBufSize, &streamIDs) == noErr else {
            return false
        }
        let actualStreams = min(streamCount, Int(streamBufSize) / MemoryLayout<AudioStreamID>.stride)
        var hasActiveInputStream = false
        for sid in streamIDs.prefix(actualStreams) where sid != 0 {
            var active: UInt32 = 1
            var activeSize = UInt32(MemoryLayout<UInt32>.stride)
            var activeAddr = AudioObjectPropertyAddress(
                mSelector: kAudioStreamPropertyIsActive,
                mScope: kAudioObjectPropertyScopeGlobal,
                mElement: kAudioObjectPropertyElementMain
            )
            if AudioObjectHasProperty(sid, &activeAddr),
               AudioObjectGetPropertyData(sid, &activeAddr, 0, nil, &activeSize, &active) == noErr {
                if active != 0 {
                    hasActiveInputStream = true
                    break
                }
            } else {
                hasActiveInputStream = true
                break
            }
        }
        guard hasActiveInputStream else { return false }

        // 检查是否存在输出流（判断是否为全双工设备）
        var outStreamSize: UInt32 = 0
        var outStreamAddr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyStreams,
            mScope: kAudioObjectPropertyScopeOutput,
            mElement: kAudioObjectPropertyElementMain
        )
        let hasOutputStreams = AudioObjectGetPropertyDataSize(deviceID, &outStreamAddr, 0, nil, &outStreamSize) == noErr && outStreamSize > 0

        // 优先在 ScopeInput 下查询运行状态
        var runInAddr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyDeviceIsRunningSomewhere,
            mScope: kAudioObjectPropertyScopeInput,
            mElement: kAudioObjectPropertyElementMain
        )
        if AudioObjectHasProperty(deviceID, &runInAddr) {
            var running: UInt32 = 0
            var runSize = UInt32(MemoryLayout<UInt32>.stride)
            if AudioObjectGetPropertyData(deviceID, &runInAddr, 0, nil, &runSize, &running) == noErr {
                return running != 0
            }
        }

        // 对于不支持 ScopeInput 单独查询的设备，仅当非全双工纯输入设备时才回退 ScopeGlobal，防止全双工播音误报
        guard !hasOutputStreams else { return false }

        var runGlobalAddr = AudioObjectPropertyAddress(
            mSelector: kAudioDevicePropertyDeviceIsRunningSomewhere,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        var running: UInt32 = 0
        var runSize = UInt32(MemoryLayout<UInt32>.stride)
        return AudioObjectGetPropertyData(deviceID, &runGlobalAddr, 0, nil, &runSize, &running) == noErr && running != 0
    }

    private func readAudioDeviceName(deviceID: AudioObjectID) -> String? {
        var nameRef: Unmanaged<CFString>?
        var nameSize = UInt32(MemoryLayout<Unmanaged<CFString>?>.stride)
        var nameAddr = AudioObjectPropertyAddress(
            mSelector: kAudioObjectPropertyName,
            mScope: kAudioObjectPropertyScopeGlobal,
            mElement: kAudioObjectPropertyElementMain
        )
        let status = withUnsafeMutablePointer(to: &nameRef) { ptr in
            AudioObjectGetPropertyData(deviceID, &nameAddr, 0, nil, &nameSize, ptr)
        }
        guard status == noErr, let cfStr = nameRef?.takeRetainedValue() else {
            return nil
        }
        return cfStr as String
    }

    // MARK: - Camera In-Use (CoreMediaIO, Zero Prompts)

    private func readCameraInUse() -> Bool {
        var devAddr = CMIOObjectPropertyAddress(
            mSelector: CMIOObjectPropertySelector(kCMIOHardwarePropertyDevices),
            mScope: CMIOObjectPropertyScope(kCMIOObjectPropertyScopeGlobal),
            mElement: CMIOObjectPropertyElement(kCMIOObjectPropertyElementMain)
        )
        var dataSize: UInt32 = 0
        guard CMIOObjectGetPropertyDataSize(CMIOObjectID(kCMIOObjectSystemObject), &devAddr, 0, nil, &dataSize) == noErr,
              dataSize > 0 else {
            return false
        }

        let count = Int(dataSize) / MemoryLayout<CMIOObjectID>.stride
        guard count > 0 else { return false }
        var devices = [CMIOObjectID](repeating: 0, count: count)
        let bufSize = UInt32(count * MemoryLayout<CMIOObjectID>.stride)
        var used: UInt32 = 0
        guard CMIOObjectGetPropertyData(CMIOObjectID(kCMIOObjectSystemObject), &devAddr, 0, nil, bufSize, &used, &devices) == noErr else {
            return false
        }

        let actualCount = min(count, Int(used) / MemoryLayout<CMIOObjectID>.stride)
        for dev in devices.prefix(actualCount) where dev != 0 {
            var running: UInt32 = 0
            var runUsed: UInt32 = 0
            var runAddr = CMIOObjectPropertyAddress(
                mSelector: CMIOObjectPropertySelector(kCMIODevicePropertyDeviceIsRunningSomewhere),
                mScope: CMIOObjectPropertyScope(kCMIOObjectPropertyScopeGlobal),
                mElement: CMIOObjectPropertyElement(kCMIOObjectPropertyElementMain)
            )
            if CMIOObjectGetPropertyData(dev, &runAddr, 0, nil, UInt32(MemoryLayout<UInt32>.stride), &runUsed, &running) == noErr,
               running != 0 {
                return true
            }
        }
        return false
    }
}
