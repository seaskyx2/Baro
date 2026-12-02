import Darwin
import Foundation
import Network

public final class MobileNetworkCollector: @unchecked Sendable {
    public struct InterfaceTotals: Sendable, Equatable {
        public let inBytes: UInt32
        public let outBytes: UInt32

        public init(inBytes: UInt32, outBytes: UInt32) {
            self.inBytes = inBytes
            self.outBytes = outBytes
        }
    }

    private struct PathSnapshotState: Sendable {
        var type: MobileNetworkType = .disconnected
        var isConstrained: Bool = false
        var isExpensive: Bool = false
        var hasUpdated: Bool = false
    }

    private let lock = NSLock()
    private var previousSample: (totals: [String: InterfaceTotals], uptime: TimeInterval)?
    private var sessionDownloadBytes: UInt64 = 0
    private var sessionUploadBytes: UInt64 = 0
    private var interfaceSessionTotals: [String: (inBytes: UInt64, outBytes: UInt64)] = [:]
    private var pathState = PathSnapshotState()
    private let pathMonitor: NWPathMonitor?

    private static let excludedPrefixes = [
        "lo", "utun", "awdl", "llw", "anpi", "ap", "bridge", "gif", "stf", "ipsec", "XHC", "vmenet"
    ]

    public init(startPathMonitor: Bool = true) {
        if startPathMonitor {
            let monitor = NWPathMonitor()
            self.pathMonitor = monitor
            let queue = DispatchQueue(label: "com.baro.mobile.nwpath", qos: .utility)
            monitor.pathUpdateHandler = { [weak self] path in
                guard let self else { return }
                let resolvedType: MobileNetworkType
                if path.status != .satisfied {
                    resolvedType = .disconnected
                } else if path.usesInterfaceType(.wifi) {
                    resolvedType = .wifi
                } else if path.usesInterfaceType(.cellular) {
                    resolvedType = .cellular
                } else if path.usesInterfaceType(.wiredEthernet) {
                    resolvedType = .wired
                } else {
                    resolvedType = .other
                }
                self.lock.lock()
                self.pathState = PathSnapshotState(
                    type: resolvedType,
                    isConstrained: path.isConstrained,
                    isExpensive: path.isExpensive,
                    hasUpdated: true
                )
                self.lock.unlock()
            }
            monitor.start(queue: queue)
        } else {
            self.pathMonitor = nil
        }
    }

    deinit {
        pathMonitor?.cancel()
    }

    public func resetBaseline() {
        lock.lock()
        previousSample = nil
        lock.unlock()
    }

    /// 32 位网卡计数器安全差分（支持自然 4GiB 回绕与单次异常跳变保护）
    public static func computeSafeTrafficDelta(
        currentTotals: [String: InterfaceTotals],
        previousTotals: [String: InterfaceTotals],
        elapsedSeconds: TimeInterval
    ) -> (deltaIn: UInt64, deltaOut: UInt64) {
        let perInterface = computePerInterfaceSafeDeltas(
            currentTotals: currentTotals,
            previousTotals: previousTotals,
            elapsedSeconds: elapsedSeconds
        )
        var totalIn: UInt64 = 0
        var totalOut: UInt64 = 0
        for (_, d) in perInterface {
            totalIn += d.deltaIn
            totalOut += d.deltaOut
        }
        return (totalIn, totalOut)
    }

    public static func computePerInterfaceSafeDeltas(
        currentTotals: [String: InterfaceTotals],
        previousTotals: [String: InterfaceTotals],
        elapsedSeconds: TimeInterval
    ) -> [String: (deltaIn: UInt64, deltaOut: UInt64)] {
        var result: [String: (deltaIn: UInt64, deltaOut: UInt64)] = [:]
        // 先在 Double 域有限值校验并限幅，避免 elapsedSeconds 为 .infinity 或极大值时 UInt64(...) trap
        let clampedElapsed = elapsedSeconds.isFinite ? min(3.0, max(0.5, elapsedSeconds)) : 3.0
        let maxReasonableDelta = min(UInt64(clampedElapsed * 500_000_000.0), 1_500_000_000)

        for (iface, curr) in currentTotals {
            guard let old = previousTotals[iface] else { continue }
            let dIn = UInt64(curr.inBytes &- old.inBytes)
            let dOut = UInt64(curr.outBytes &- old.outBytes)
            let safeIn = dIn <= maxReasonableDelta ? dIn : 0
            let safeOut = dOut <= maxReasonableDelta ? dOut : 0
            if safeIn > 0 || safeOut > 0 {
                result[iface] = (safeIn, safeOut)
            }
        }
        return result
    }

    public func sample(cellularRadioTech: String? = nil) -> MobileNetworkSnapshot {
        let info = readInterfaceTotalsAndIPv4()
        let nowUptime = ProcessInfo.processInfo.systemUptime

        lock.lock()
        defer { lock.unlock() }

        var downloadSpeed = 0.0
        var uploadSpeed = 0.0

        if let prev = previousSample {
            let dt = nowUptime - prev.uptime
            if dt > 0.05 && dt < 30.0 {
                let perIface = Self.computePerInterfaceSafeDeltas(
                    currentTotals: info.totals,
                    previousTotals: prev.totals,
                    elapsedSeconds: dt
                )
                var sumIn: UInt64 = 0
                var sumOut: UInt64 = 0
                for (iface, d) in perIface {
                    sumIn += d.deltaIn
                    sumOut += d.deltaOut
                    var existing = interfaceSessionTotals[iface] ?? (0, 0)
                    existing.inBytes += d.deltaIn
                    existing.outBytes += d.deltaOut
                    interfaceSessionTotals[iface] = existing
                }
                sessionDownloadBytes += sumIn
                sessionUploadBytes += sumOut
                downloadSpeed = Double(sumIn) / dt
                uploadSpeed = Double(sumOut) / dt
            }
        }

        previousSample = (info.totals, nowUptime)

        let hasAddress: (String) -> Bool = { iface in
            info.ipv4Map[iface] != nil || info.ipv6Interfaces.contains(iface)
        }
        let preferredPrefix: String? = {
            guard pathState.hasUpdated else { return nil }
            switch pathState.type {
            case .cellular: return "pdp_ip"
            case .wifi, .wired: return "en"
            case .other, .disconnected: return nil
            }
        }()

        let primaryInterface = (preferredPrefix.flatMap { prefix in
            info.order.first(where: { $0.hasPrefix(prefix) && hasAddress($0) })
                ?? info.order.first(where: { $0.hasPrefix(prefix) })
        })
            ?? info.order.first(where: { info.ipv4Map[$0] != nil })
            ?? info.order.first(where: { info.ipv6Interfaces.contains($0) })
            ?? info.order.first(where: { $0.hasPrefix("en") })
            ?? info.order.first
            ?? "--"
        let localIP = info.ipv4Map[primaryInterface] ?? info.ipv4Map.values.first ?? "--"

        let resolvedType: MobileNetworkType
        if pathState.hasUpdated {
            resolvedType = pathState.type
        } else if !info.ipv4Map.isEmpty || !info.ipv6Interfaces.isEmpty {
            resolvedType = primaryInterface.hasPrefix("pdp_ip") ? .cellular : .wifi
        } else {
            resolvedType = .disconnected
        }

        let details: [MobileNetworkInterfaceDetail] = info.order.map { iface in
            let acc = interfaceSessionTotals[iface] ?? (0, 0)
            return MobileNetworkInterfaceDetail(
                name: iface,
                ipv4: info.ipv4Map[iface],
                hasIPv6: info.ipv6Interfaces.contains(iface),
                mtu: info.mtuMap[iface] ?? 0,
                inBytes: acc.inBytes,
                outBytes: acc.outBytes
            )
        }

        return MobileNetworkSnapshot(
            downloadBytesPerSec: downloadSpeed,
            uploadBytesPerSec: uploadSpeed,
            sessionDownloadBytes: sessionDownloadBytes,
            sessionUploadBytes: sessionUploadBytes,
            connectionType: resolvedType,
            primaryInterface: primaryInterface,
            localIPAddress: localIP,
            isConstrained: pathState.isConstrained,
            isExpensive: pathState.isExpensive,
            cellularRadioTech: cellularRadioTech,
            isVPNActive: info.isVPNActive,
            hasIPv6: info.hasIPv6,
            activeVPNTunnelCount: info.vpnInterfaces.count,
            primaryInterfaceMTU: info.mtuMap[primaryInterface] ?? 0,
            interfaceDetails: details
        )
    }

    private func readInterfaceTotalsAndIPv4() -> (
        totals: [String: InterfaceTotals],
        mtuMap: [String: Int],
        ipv4Map: [String: String],
        ipv6Interfaces: Set<String>,
        vpnInterfaces: Set<String>,
        order: [String],
        isVPNActive: Bool,
        hasIPv6: Bool
    ) {
        var ifap: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifap) == 0, let firstAddr = ifap else {
            return ([:], [:], [:], [], [], [], false, false)
        }
        defer { freeifaddrs(firstAddr) }

        var totals: [String: InterfaceTotals] = [:]
        var mtuMap: [String: Int] = [:]
        var ipv4Map: [String: String] = [:]
        var ipv6Interfaces: Set<String> = []
        var vpnInterfaces: Set<String> = []
        var interfaceOrder: [String] = []
        var isVPNActive = false
        var hasIPv6 = false

        var ptr: UnsafeMutablePointer<ifaddrs>? = firstAddr
        while let current = ptr {
            let flags = Int32(current.pointee.ifa_flags)
            let isUp = (flags & IFF_UP) != 0
            let isRunning = (flags & IFF_RUNNING) != 0
            let isLoopback = (flags & IFF_LOOPBACK) != 0

            if isUp, isRunning, !isLoopback, let namePtr = current.pointee.ifa_name, let addr = current.pointee.ifa_addr {
                let name = String(cString: namePtr)
                let family = Int32(addr.pointee.sa_family)

                if Self.isPhysicalInterface(name) {
                    if family == AF_LINK, let dataPtr = current.pointee.ifa_data {
                        let ifData = UnsafeRawPointer(dataPtr).loadUnaligned(as: if_data.self)
                        totals[name] = InterfaceTotals(
                            inBytes: UInt32(truncatingIfNeeded: ifData.ifi_ibytes),
                            outBytes: UInt32(truncatingIfNeeded: ifData.ifi_obytes)
                        )
                        mtuMap[name] = Int(ifData.ifi_mtu)
                        if !interfaceOrder.contains(name) {
                            interfaceOrder.append(name)
                        }
                    } else if family == AF_INET, let ip = numericAddress(addr), !ip.hasPrefix("169.254.") {
                        ipv4Map[name] = ip
                    } else if family == AF_INET6, let ip6 = numericAddress(addr), !ip6.hasPrefix("fe80:") {
                        hasIPv6 = true
                        ipv6Interfaces.insert(name)
                    }
                } else if Self.isVPNInterface(name) {
                    if family == AF_INET, let ip = numericAddress(addr), !ip.hasPrefix("169.254.") {
                        isVPNActive = true
                        vpnInterfaces.insert(name)
                    } else if family == AF_INET6, let ip6 = numericAddress(addr), !ip6.hasPrefix("fe80:") {
                        isVPNActive = true
                        vpnInterfaces.insert(name)
                    }
                }
            }
            ptr = current.pointee.ifa_next
        }

        return (totals, mtuMap, ipv4Map, ipv6Interfaces, vpnInterfaces, interfaceOrder, isVPNActive, hasIPv6)
    }

    private func numericAddress(_ addr: UnsafeMutablePointer<sockaddr>) -> String? {
        var ipBuffer = [CChar](repeating: 0, count: Int(NI_MAXHOST))
        let len = socklen_t(addr.pointee.sa_len)
        guard getnameinfo(addr, len, &ipBuffer, socklen_t(ipBuffer.count), nil, 0, NI_NUMERICHOST) == 0 else {
            return nil
        }
        let bytes = ipBuffer.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }
        return String(decoding: bytes, as: UTF8.self)
    }

    public static func isPhysicalInterface(_ name: String) -> Bool {
        for prefix in excludedPrefixes where name.hasPrefix(prefix) {
            return false
        }
        return name.hasPrefix("en") || name.hasPrefix("pdp_ip")
    }

    public static func isVPNInterface(_ name: String) -> Bool {
        name.hasPrefix("utun") || name.hasPrefix("ipsec") || name.hasPrefix("ppp")
    }

    public static func classifyRadioAccessTechnology(_ raw: String?) -> String? {
        guard let raw, !raw.isEmpty else { return nil }
        if raw.hasSuffix("NR") && !raw.hasSuffix("NRNSA") { return "5G NR" }
        if raw.hasSuffix("NRNSA") { return "5G NSA" }
        if raw.hasSuffix("LTE") { return "4G LTE" }
        if raw.hasSuffix("HSDPA") || raw.hasSuffix("HSUPA") || raw.hasSuffix("WCDMA") || raw.hasSuffix("eHRPD") || raw.contains("EVDO") {
            return "3G"
        }
        if raw.hasSuffix("Edge") || raw.hasSuffix("GPRS") || raw.hasSuffix("CDMA1x") {
            return "2G"
        }
        return nil
    }
}
