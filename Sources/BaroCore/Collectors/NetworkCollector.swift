import Darwin
import Foundation
import IOKit
import SystemConfiguration

public final class NetworkCollector: @unchecked Sendable {
    public struct InterfaceTotals: Sendable, Equatable {
        public let inBytes: UInt64
        public let outBytes: UInt64

        public init(inBytes: UInt64, outBytes: UInt64) {
            self.inBytes = inBytes
            self.outBytes = outBytes
        }
    }

    private struct MediaState {
        let isActive: Bool
        let fallbackKind: NetworkInterfaceKind
        let speedLabel: String?
        let isSlowEthernet: Bool
    }

    private struct HardwarePortMeta {
        let kind: NetworkInterfaceKind
        let displayName: String
    }

    /// `_IOWR('i', 56, struct ifmediareq)` 与扩展 `_IOWR('i', 72, struct ifmediareq)`（结构体同为 44 字节）
    private static let siocGifMedia: UInt = {
        let iocInOut: UInt = 0x8000_0000 | 0x4000_0000
        return iocInOut
            | ((UInt(MemoryLayout<ifmediareq>.size) & 0x1fff) << 16)
            | (UInt(UInt8(ascii: "i")) << 8)
            | 56
    }()

    private static let siocGifXMedia: UInt = {
        let iocInOut: UInt = 0x8000_0000 | 0x4000_0000
        return iocInOut
            | ((UInt(MemoryLayout<ifmediareq>.size) & 0x1fff) << 16)
            | (UInt(UInt8(ascii: "i")) << 8)
            | 72
    }()

    private let lock = NSLock()
    private var previousSample: (totals: [String: InterfaceTotals], uptime: TimeInterval, is64Bit: Bool)?
    private var sessionDownloadBytes: UInt64 = 0
    private var sessionUploadBytes: UInt64 = 0
    private var cachedHardwarePorts: [String: HardwarePortMeta] = [:]
    private var lastHardwarePortUptime: TimeInterval?

    private static let excludedPrefixes = [
        "lo", "utun", "awdl", "llw", "anpi", "ap", "bridge", "gif", "stf", "XHC", "vmenet"
    ]

    public init() {}

    public func resetBaseline() {
        lock.lock()
        previousSample = nil
        lastHardwarePortUptime = nil
        cachedHardwarePorts.removeAll(keepingCapacity: false)
        lock.unlock()
    }

    /// 严格同位宽计数器差分（含饱和加法与分口增量，用于多网卡实时速率拆分）
    public static func computePerInterfaceSafeTrafficDelta(
        currentTotals: [String: InterfaceTotals],
        currentIs64Bit: Bool,
        previousTotals: [String: InterfaceTotals],
        previousIs64Bit: Bool
    ) -> (totalIn: UInt64, totalOut: UInt64, perInterface: [String: (deltaIn: UInt64, deltaOut: UInt64)])? {
        guard currentIs64Bit == previousIs64Bit else { return nil }
        var totalDeltaIn: UInt64 = 0
        var totalDeltaOut: UInt64 = 0
        var perInterface: [String: (deltaIn: UInt64, deltaOut: UInt64)] = [:]

        for (iface, curr) in currentTotals {
            guard let old = previousTotals[iface] else { continue }
            let dIn = curr.inBytes >= old.inBytes ? (curr.inBytes - old.inBytes) : 0
            let dOut = curr.outBytes >= old.outBytes ? (curr.outBytes - old.outBytes) : 0
            totalDeltaIn = saturatingAdd(totalDeltaIn, dIn)
            totalDeltaOut = saturatingAdd(totalDeltaOut, dOut)
            perInterface[iface] = (dIn, dOut)
        }
        return (totalDeltaIn, totalDeltaOut, perInterface)
    }

    /// 严格同位宽计数器差分：拒绝在 64 位 `sysctl` 与 32 位 `getifaddrs` 之间跨位宽相减，杜绝 `N × 4 GiB/s` 假尖峰
    public static func computeSafeTrafficDelta(
        currentTotals: [String: InterfaceTotals],
        currentIs64Bit: Bool,
        previousTotals: [String: InterfaceTotals],
        previousIs64Bit: Bool
    ) -> (deltaIn: UInt64, deltaOut: UInt64)? {
        guard let result = computePerInterfaceSafeTrafficDelta(
            currentTotals: currentTotals,
            currentIs64Bit: currentIs64Bit,
            previousTotals: previousTotals,
            previousIs64Bit: previousIs64Bit
        ) else {
            return nil
        }
        return (result.totalIn, result.totalOut)
    }

    private static func saturatingAdd(_ lhs: UInt64, _ rhs: UInt64) -> UInt64 {
        let (sum, overflow) = lhs.addingReportingOverflow(rhs)
        return overflow ? UInt64.max : sum
    }

    /// 解析 Darwin `IFM_ETHER` 标准与扩展（`IFM_X_SUBTYPE`）协商媒体子类型
    public static func parseEthernetMediaSubtype(_ activeMedia: Int32) -> (label: String, isSlow: Bool)? {
        guard (activeMedia & IFM_NMASK) == IFM_ETHER else { return nil }
        // 同步解析低 5 位与 bits 16..19 扩展位：(x & 0x1F) | ((x & 0x000F_0000) >> 11)
        let compat = activeMedia & 0x0000_001F
        let extended = (activeMedia & 0x000F_0000) >> 11
        let subtypeIndex = compat | extended

        switch subtypeIndex {
        case Int32(IFM_10_T):
            return ("10 Mbps", true)
        case Int32(IFM_100_TX), Int32(IFM_100_T4), Int32(IFM_100_FX), 52, 62: // IFM_100_T=52, IFM_100_SGMII=62
            return ("100 Mbps", true)
        case Int32(IFM_1000_T), Int32(IFM_1000_SX), Int32(IFM_1000_LX), Int32(IFM_1000_CX), 41: // IFM_1000_SGMII=41
            return ("1 Gbps", false)
        case Int32(IFM_2500_T), 32, 36, 63: // IFM_2500_SX=32, IFM_2500_KX=36, IFM_2500_X=63
            return ("2.5 Gbps", false)
        case Int32(IFM_5000_T), 64, 69: // IFM_5000_KR=64, IFM_5000_KR_S=69
            return ("5 Gbps", false)
        case Int32(IFM_10G_T), Int32(IFM_10G_SR), Int32(IFM_10G_LR), 33, 34, 35, 42, 59:
            // IFM_10G_TWINAX=33, _LONG=34, _LRM=35, _SFI=42, _AOC=59
            return ("10 Gbps", false)
        case 40, 53, 54, 55, 58, 60, 61, 65, 66, 67, 68: // 25G 家族
            return ("25 Gbps", false)
        case 37, 38, 43, 44, 45: // 40G 家族
            return ("40 Gbps", false)
        case 39, 56, 57: // 50G 家族
            return ("50 Gbps", false)
        case 47, 48, 49, 50: // 100G 家族
            return ("100 Gbps", false)
        default:
            return nil
        }
    }

    /// 语言无关的网卡端口分类（优先 IOKit 驱动类，回退支持多语言本地化关键词）
    public static func classifyInterfaceKind(
        scType: String,
        localizedDisplayName: String,
        isThunderboltIP: Bool
    ) -> NetworkInterfaceKind {
        if scType == (kSCNetworkInterfaceTypeIEEE80211 as String) || scType == "IEEE80211" {
            return .wifi
        }
        if isThunderboltIP {
            return .thunderbolt
        }
        let hasEthernetKeyword = localizedDisplayName.localizedCaseInsensitiveContains("Ethernet")
            || localizedDisplayName.contains("以太网")
            || localizedDisplayName.contains("乙太網路")
        let hasThunderboltKeyword = localizedDisplayName.localizedCaseInsensitiveContains("Thunderbolt")
            || localizedDisplayName.contains("雷雳")
            || localizedDisplayName.contains("雷靂")
        if hasThunderboltKeyword && !hasEthernetKeyword {
            return .thunderbolt
        }
        if scType == (kSCNetworkInterfaceTypeEthernet as String) || scType == "Ethernet" || hasEthernetKeyword {
            return .ethernet
        }
        return .other
    }

    /// 优先采纳系统真实全局默认路由对应的物理接口，回退至首个有 IP 或活跃的物理接口
    public static func resolvePrimaryInterface(
        globalPrimary: String?,
        interfaceOrder: [String],
        ipv4Map: [String: String],
        ipv6Map: [String: String] = [:],
        activeLinkSet: Set<String>
    ) -> String {
        if let global = globalPrimary,
           isPhysicalInterface(global),
           (ipv4Map[global] != nil || ipv6Map[global] != nil || activeLinkSet.contains(global)) {
            return global
        }
        return interfaceOrder.first(where: { ipv4Map[$0] != nil })
            ?? interfaceOrder.first(where: { ipv6Map[$0] != nil })
            ?? interfaceOrder.first(where: { activeLinkSet.contains($0) })
            ?? interfaceOrder.first(where: { $0.hasPrefix("en") })
            ?? interfaceOrder.first
            ?? "--"
    }

    public func sample(includeInterfaceDetails: Bool = true) -> NetworkSnapshot {
        // 所有内核与 configd IPC 均在无锁区间执行，防止睡眠/唤醒时阻塞 @MainActor resetBaseline()
        let (fallbackTotals, ipv4Map, ipv6Map, interfaceOrder, vpnTunnelCount) = readInterfaceAddressesAndTotals(
            collectVPNCount: includeInterfaceDetails
        )
        let sysctlTotals = read64BitInterfaceTotals()
        let has64Bit = !sysctlTotals.isEmpty
        let currentTotals = has64Bit ? sysctlTotals.filter { Self.isPhysicalInterface($0.key) } : fallbackTotals
        let nowUptime = ProcessInfo.processInfo.systemUptime

        var candidateNames = interfaceOrder
        for name in Set(currentTotals.keys).union(ipv4Map.keys).union(ipv6Map.keys)
        where Self.isPhysicalInterface(name) && !candidateNames.contains(name) {
            candidateNames.append(name)
        }

        let hardwarePorts = includeInterfaceDetails
            ? cachedOrFreshHardwarePorts(candidateNames: candidateNames, nowUptime: nowUptime)
            : [:]
        let mediaStates = includeInterfaceDetails ? queryMediaStates(for: candidateNames) : [:]
        let globalPrimary = includeInterfaceDetails ? readGlobalPrimaryInterface() : nil

        // 仅在短临界区内读写内存级基线与累计流量
        lock.lock()
        var downloadSpeed = 0.0
        var uploadSpeed = 0.0
        var perInterfaceSpeeds: [String: (down: Double, up: Double)] = [:]

        if let prev = previousSample {
            let dt = nowUptime - prev.uptime
            if dt > 0.05 && dt < 30.0,
               let delta = Self.computePerInterfaceSafeTrafficDelta(
                   currentTotals: currentTotals,
                   currentIs64Bit: has64Bit,
                   previousTotals: prev.totals,
                   previousIs64Bit: prev.is64Bit
               ) {
                sessionDownloadBytes = Self.saturatingAdd(sessionDownloadBytes, delta.totalIn)
                sessionUploadBytes = Self.saturatingAdd(sessionUploadBytes, delta.totalOut)
                downloadSpeed = Double(delta.totalIn) / dt
                uploadSpeed = Double(delta.totalOut) / dt
                if includeInterfaceDetails {
                    for (iface, ifaceDelta) in delta.perInterface {
                        perInterfaceSpeeds[iface] = (
                            down: Double(ifaceDelta.deltaIn) / dt,
                            up: Double(ifaceDelta.deltaOut) / dt
                        )
                    }
                }
            }
        }
        previousSample = (currentTotals, nowUptime, has64Bit)
        let totalSessionDown = sessionDownloadBytes
        let totalSessionUp = sessionUploadBytes
        lock.unlock()

        let activeLinkSet = Set(mediaStates.compactMap { $0.value.isActive ? $0.key : nil })
        let primaryInterface = Self.resolvePrimaryInterface(
            globalPrimary: globalPrimary,
            interfaceOrder: candidateNames,
            ipv4Map: ipv4Map,
            ipv6Map: ipv6Map,
            activeLinkSet: activeLinkSet
        )

        var activeInterfaces: [NetworkInterfaceInfo] = []
        if includeInterfaceDetails {
            for name in candidateNames {
                let media = mediaStates[name]
                let ip4 = ipv4Map[name]
                let ip6 = ipv6Map[name]
                let isLinkActive = media?.isActive ?? (ip4 != nil || ip6 != nil)
                guard isLinkActive || ip4 != nil || ip6 != nil else { continue }

                let portMeta = hardwarePorts[name]
                let kind: NetworkInterfaceKind = {
                    if let portKind = portMeta?.kind, portKind != .other {
                        return portKind
                    }
                    return media?.fallbackKind ?? .other
                }()
                let displayName = Self.genericDisplayName(for: kind, name: name)
                let speeds = perInterfaceSpeeds[name] ?? (down: 0, up: 0)

                activeInterfaces.append(
                    NetworkInterfaceInfo(
                        name: name,
                        displayName: displayName,
                        kind: kind,
                        ipv4Address: ip4 ?? ip6,
                        isPrimary: name == primaryInterface,
                        isLinkActive: isLinkActive,
                        linkSpeedLabel: media?.speedLabel,
                        isSlowEthernet: media?.isSlowEthernet ?? false,
                        downloadBytesPerSec: speeds.down,
                        uploadBytesPerSec: speeds.up
                    )
                )
            }

            activeInterfaces.sort { lhs, rhs in
                if lhs.isPrimary != rhs.isPrimary { return lhs.isPrimary }
                let lhsHasIP = lhs.ipv4Address != nil
                let rhsHasIP = rhs.ipv4Address != nil
                if lhsHasIP != rhsHasIP { return lhsHasIP }
                let lhsRank = Self.kindSortRank(lhs.kind)
                let rhsRank = Self.kindSortRank(rhs.kind)
                if lhsRank != rhsRank { return lhsRank < rhsRank }
                return lhs.name.localizedStandardCompare(rhs.name) == .orderedAscending
            }
        }

        let primaryKind = activeInterfaces.first(where: \.isPrimary)?.kind
            ?? hardwarePorts[primaryInterface]?.kind
            ?? mediaStates[primaryInterface]?.fallbackKind
            ?? .other
        // 严格绑定主接口自身 IP（IPv4 优先，其次非链路本地 IPv6），绝不挪用其他接口 IP
        let localIP = ipv4Map[primaryInterface] ?? ipv6Map[primaryInterface] ?? "--"
        let isConnected = !ipv4Map.isEmpty || !ipv6Map.isEmpty

        return NetworkSnapshot(
            downloadBytesPerSec: downloadSpeed,
            uploadBytesPerSec: uploadSpeed,
            sessionDownloadBytes: totalSessionDown,
            sessionUploadBytes: totalSessionUp,
            primaryInterface: primaryInterface,
            primaryInterfaceKind: primaryKind,
            localIPAddress: localIP,
            isConnected: isConnected,
            activeInterfaces: activeInterfaces,
            vpnTunnelCount: vpnTunnelCount
        )
    }

    private static func kindSortRank(_ kind: NetworkInterfaceKind) -> Int {
        switch kind {
        case .ethernet: return 0
        case .wifi: return 1
        case .thunderbolt: return 2
        case .other: return 3
        }
    }

    private static func genericDisplayName(for kind: NetworkInterfaceKind, name: String) -> String {
        switch kind {
        case .wifi: return "Wi-Fi"
        case .ethernet: return "Ethernet"
        case .thunderbolt: return "Thunderbolt"
        case .other: return name
        }
    }

    /// 优先查询 Global IPv4/IPv6；若处于 VPN TUN 接管状态，再按 ServiceOrder 回溯真正承载路由的物理出口
    private func readGlobalPrimaryInterface() -> String? {
        guard let store = SCDynamicStoreCreate(nil, "com.baro.monitor.network" as CFString, nil, nil) else {
            return nil
        }

        for key in ["State:/Network/Global/IPv4", "State:/Network/Global/IPv6"] {
            if let dict = SCDynamicStoreCopyValue(store, key as CFString) as? [String: Any],
               let iface = dict["PrimaryInterface"] as? String,
               Self.isPhysicalInterface(iface) {
                return iface
            }
        }

        for (setupKey, stateProto) in [
            ("Setup:/Network/Global/IPv4", "IPv4"),
            ("Setup:/Network/Global/IPv6", "IPv6")
        ] {
            guard let setupDict = SCDynamicStoreCopyValue(store, setupKey as CFString) as? [String: Any],
                  let serviceOrder = setupDict["ServiceOrder"] as? [String] else {
                continue
            }
            for serviceID in serviceOrder {
                let stateKey = "State:/Network/Service/\(serviceID)/\(stateProto)"
                guard let svc = SCDynamicStoreCopyValue(store, stateKey as CFString) as? [String: Any],
                      let iface = svc["InterfaceName"] as? String,
                      Self.isPhysicalInterface(iface) else {
                    continue
                }
                let hasRouter = (svc["Router"] as? String).map { !$0.isEmpty } ?? false
                let hasAddresses = (svc["Addresses"] as? [String]).map { !$0.isEmpty } ?? false
                if hasRouter || hasAddresses {
                    return iface
                }
            }
        }
        return nil
    }

    private func cachedOrFreshHardwarePorts(candidateNames: [String], nowUptime: TimeInterval) -> [String: HardwarePortMeta] {
        lock.lock()
        let cached = cachedHardwarePorts
        let lastUptime = lastHardwarePortUptime
        lock.unlock()

        let hasUnknownInterface = candidateNames.contains { cached[$0] == nil }
        if !hasUnknownInterface,
           let lastUptime,
           nowUptime >= lastUptime,
           (nowUptime - lastUptime) < 10.0,
           !cached.isEmpty {
            return cached
        }

        var map: [String: HardwarePortMeta] = [:]
        if let interfaces = SCNetworkInterfaceCopyAll() as? [SCNetworkInterface] {
            for iface in interfaces {
                guard let bsd = SCNetworkInterfaceGetBSDName(iface) as String?, !bsd.isEmpty else { continue }
                let typeStr = (SCNetworkInterfaceGetInterfaceType(iface) as String?) ?? ""
                let localizedName = (SCNetworkInterfaceGetLocalizedDisplayName(iface) as String?) ?? bsd
                let isTB = (typeStr == (kSCNetworkInterfaceTypeEthernet as String) || typeStr == "Ethernet")
                    ? Self.isThunderboltIPInterface(bsdName: bsd)
                    : false
                let kind = Self.classifyInterfaceKind(
                    scType: typeStr,
                    localizedDisplayName: localizedName,
                    isThunderboltIP: isTB
                )
                map[bsd] = HardwarePortMeta(
                    kind: kind,
                    displayName: Self.genericDisplayName(for: kind, name: bsd)
                )
            }
        }

        lock.lock()
        cachedHardwarePorts = map
        lastHardwarePortUptime = nowUptime
        lock.unlock()
        return map
    }

    /// 通过 IOKit 节点驱动树判定是否为系统内建雷雳桥接 IP 端口（完全独立于系统语言）
    private static func isThunderboltIPInterface(bsdName: String) -> Bool {
        guard let matching = IOBSDNameMatching(kIOMainPortDefault, 0, bsdName) else {
            return false
        }
        var current: io_object_t = IOServiceGetMatchingService(kIOMainPortDefault, matching)
        guard current != 0 else { return false }

        for _ in 0..<6 {
            if IOObjectConformsTo(current, "IOThunderboltIPPort") != 0
                || IOObjectConformsTo(current, "IOThunderboltIPService") != 0
                || IOObjectConformsTo(current, "AppleThunderboltIPPort") != 0
                || IOObjectConformsTo(current, "AppleThunderboltIPService") != 0 {
                IOObjectRelease(current)
                return true
            }
            var parent: io_registry_entry_t = 0
            let kr = IORegistryEntryGetParentEntry(current, kIOServicePlane, &parent)
            IOObjectRelease(current)
            guard kr == KERN_SUCCESS, parent != 0 else {
                return false
            }
            current = parent
        }
        if current != 0 {
            IOObjectRelease(current)
        }
        return false
    }

    private func queryMediaStates(for names: [String]) -> [String: MediaState] {
        guard !names.isEmpty else { return [:] }
        let sock = Darwin.socket(AF_INET, SOCK_DGRAM, 0)
        guard sock >= 0 else { return [:] }
        defer { Darwin.close(sock) }

        var states: [String: MediaState] = [:]
        for name in names {
            let utf8Count = name.utf8.count
            guard utf8Count > 0, utf8Count < Int(IFNAMSIZ) else { continue }
            var ifmr = ifmediareq()
            name.withCString { cstr in
                withUnsafeMutableBytes(of: &ifmr.ifm_name) { buf in
                    guard let base = buf.baseAddress?.assumingMemoryBound(to: CChar.self) else { return }
                    memset(base, 0, buf.count)
                    strncpy(base, cstr, buf.count - 1)
                }
            }
            ifmr.ifm_count = 0
            ifmr.ifm_ulist = nil

            let ok = Darwin.ioctl(sock, Self.siocGifXMedia, &ifmr) == 0
                || Darwin.ioctl(sock, Self.siocGifMedia, &ifmr) == 0
            guard ok else { continue }

            let isActive = (ifmr.ifm_status & (IFM_AVALID | IFM_ACTIVE)) == (IFM_AVALID | IFM_ACTIVE)
            let mediaType = ifmr.ifm_active & IFM_NMASK
            let fallbackKind: NetworkInterfaceKind = {
                if mediaType == IFM_IEEE80211 { return .wifi }
                if mediaType == IFM_ETHER { return .ethernet }
                return .other
            }()
            let speed = isActive ? Self.parseEthernetMediaSubtype(ifmr.ifm_active) : nil
            states[name] = MediaState(
                isActive: isActive,
                fallbackKind: fallbackKind,
                speedLabel: speed?.label,
                isSlowEthernet: speed?.isSlow ?? false
            )
        }
        return states
    }

    /// 使用 sysctl NET_RT_IFLIST2 读取真 64 位 if_data64 字节计数器（带缓冲余量与 ENOMEM 重试）
    private func read64BitInterfaceTotals() -> [String: InterfaceTotals] {
        var mib: [Int32] = [CTL_NET, PF_ROUTE, 0, 0, NET_RT_IFLIST2, 0]
        var estimatedLen = 0
        guard sysctl(&mib, 6, nil, &estimatedLen, nil, 0) == 0, estimatedLen > 0 else {
            return [:]
        }

        var allocLen = estimatedLen + max(4_096, estimatedLen / 4)
        for _ in 0..<3 {
            var buffer = [UInt8](repeating: 0, count: allocLen)
            var actualLen = allocLen
            if sysctl(&mib, 6, &buffer, &actualLen, nil, 0) == 0, actualLen > 0 {
                return buffer.withUnsafeBytes { rawBuf in
                    Self.parseInterfaceList2Buffer(rawBuf, validLen: min(actualLen, buffer.count))
                }
            }
            guard errno == ENOMEM else {
                return [:]
            }
            allocLen *= 2
        }
        return [:]
    }

    /// 安全解析 NET_RT_IFLIST2 路由消息流：先按 4 字节通用头检查 msglen 与 msgtype，杜绝短消息跨界读取与未对齐访问
    public static func parseInterfaceList2Buffer(_ rawBuf: UnsafeRawBufferPointer, validLen: Int) -> [String: InterfaceTotals] {
        var result: [String: InterfaceTotals] = [:]
        let safeLen = min(validLen, rawBuf.count)
        let ifMsgSize = MemoryLayout<if_msghdr2>.size
        let sdlDataOffset = MemoryLayout<sockaddr_dl>.offset(of: \sockaddr_dl.sdl_data) ?? 8

        var offset = 0
        while offset + 4 <= safeLen {
            let rawMsgLen = rawBuf.loadUnaligned(fromByteOffset: offset, as: UInt16.self)
            let msgLen = Int(rawMsgLen)
            guard msgLen >= 4, offset + msgLen <= safeLen else { break }

            let msgType = Int32(rawBuf[offset + 3])
            if msgType == RTM_IFINFO2 && msgLen >= ifMsgSize {
                let msg = rawBuf.loadUnaligned(fromByteOffset: offset, as: if_msghdr2.self)
                let flags = msg.ifm_flags
                let isUp = (flags & IFF_UP) != 0
                let isRunning = (flags & IFF_RUNNING) != 0
                let isLoopback = (flags & IFF_LOOPBACK) != 0

                if isUp, isRunning, !isLoopback, (msg.ifm_addrs & RTA_IFP) != 0 {
                    let sdlOffset = offset + ifMsgSize
                    if sdlOffset + sdlDataOffset <= offset + msgLen {
                        let sdlFamily = Int32(rawBuf[sdlOffset + 1])
                        let nameLen = Int(rawBuf[sdlOffset + 5])
                        let nameStart = sdlOffset + sdlDataOffset
                        if sdlFamily == AF_LINK, nameLen > 0, nameStart + nameLen <= offset + msgLen {
                            let nameBytes = rawBuf[nameStart..<(nameStart + nameLen)]
                            let name = String(decoding: nameBytes, as: UTF8.self)
                            if isPhysicalInterface(name) {
                                result[name] = InterfaceTotals(
                                    inBytes: msg.ifm_data.ifi_ibytes,
                                    outBytes: msg.ifm_data.ifi_obytes
                                )
                            }
                        }
                    }
                }
            }

            offset += msgLen
        }
        return result
    }

    private func readInterfaceAddressesAndTotals(collectVPNCount: Bool) -> (
        totals: [String: InterfaceTotals],
        ipv4Map: [String: String],
        ipv6Map: [String: String],
        order: [String],
        vpnTunnelCount: Int
    ) {
        var ifap: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifap) == 0, let firstAddr = ifap else {
            return ([:], [:], [:], [], 0)
        }
        defer { freeifaddrs(firstAddr) }

        var fallbackTotals: [String: InterfaceTotals] = [:]
        var ipv4Map: [String: String] = [:]
        var ipv6Map: [String: String] = [:]
        var interfaceOrder: [String] = []
        var activeUtuns = Set<String>()

        var ptr: UnsafeMutablePointer<ifaddrs>? = firstAddr
        while let current = ptr {
            let flags = Int32(current.pointee.ifa_flags)
            let isUp = (flags & IFF_UP) != 0
            let isRunning = (flags & IFF_RUNNING) != 0
            let isLoopback = (flags & IFF_LOOPBACK) != 0

            if isUp, isRunning, !isLoopback,
               let namePtr = current.pointee.ifa_name,
               let addr = current.pointee.ifa_addr {
                let name = String(cString: namePtr)
                let family = Int32(addr.pointee.sa_family)

                if Self.isPhysicalInterface(name) {
                    if family == AF_LINK, let dataPtr = current.pointee.ifa_data {
                        let ifData = dataPtr.assumingMemoryBound(to: if_data.self).pointee
                        fallbackTotals[name] = InterfaceTotals(
                            inBytes: UInt64(ifData.ifi_ibytes),
                            outBytes: UInt64(ifData.ifi_obytes)
                        )
                        if !interfaceOrder.contains(name) {
                            interfaceOrder.append(name)
                        }
                    } else if family == AF_INET,
                              let ip = Self.numericHostString(from: addr),
                              !ip.hasPrefix("169.254.") {
                        if ipv4Map[name] == nil {
                            ipv4Map[name] = ip
                        }
                    } else if family == AF_INET6,
                              let ip = Self.numericHostString(from: addr),
                              !ip.lowercased().hasPrefix("fe80:") {
                        if ipv6Map[name] == nil {
                            ipv6Map[name] = ip
                        }
                    }
                } else if collectVPNCount,
                          name.hasPrefix("utun"),
                          (family == AF_INET || family == AF_INET6),
                          let ip = Self.numericHostString(from: addr),
                          !ip.hasPrefix("169.254."),
                          !ip.lowercased().hasPrefix("fe80:") {
                    activeUtuns.insert(name)
                }
            }
            ptr = current.pointee.ifa_next
        }

        return (fallbackTotals, ipv4Map, ipv6Map, interfaceOrder, activeUtuns.count)
    }

    private static func numericHostString(from addr: UnsafeMutablePointer<sockaddr>) -> String? {
        let family = Int32(addr.pointee.sa_family)
        let len = socklen_t(addr.pointee.sa_len)
        switch family {
        case AF_INET:
            guard len >= socklen_t(MemoryLayout<sockaddr_in>.size) else { return nil }
        case AF_INET6:
            guard len >= socklen_t(MemoryLayout<sockaddr_in6>.size) else { return nil }
        default:
            return nil
        }

        var ipBuffer = [CChar](repeating: 0, count: Int(NI_MAXHOST))
        guard getnameinfo(addr, len, &ipBuffer, socklen_t(ipBuffer.count), nil, 0, NI_NUMERICHOST) == 0 else {
            return nil
        }
        let bytes = ipBuffer.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }
        return String(decoding: bytes, as: UTF8.self)
    }

    public static func isPhysicalInterface(_ name: String) -> Bool {
        for prefix in Self.excludedPrefixes where name.hasPrefix(prefix) {
            return false
        }
        return name.hasPrefix("en") || name.hasPrefix("pdp_ip")
    }
}
