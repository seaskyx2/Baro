import Foundation

// MARK: - Device Spec

public enum MobileBiometryKind: String, Sendable, Equatable {
    case none
    case touchID
    case faceID
    case opticID
}

public struct MobileCodecSupport: Sendable, Equatable {
    public var av1: Bool
    public var hevc: Bool
    public var proRes: Bool

    public static let empty = MobileCodecSupport(av1: false, hevc: false, proRes: false)

    public init(av1: Bool, hevc: Bool, proRes: Bool) {
        self.av1 = av1
        self.hevc = hevc
        self.proRes = proRes
    }
}

public struct MobileGameControllerInfo: Sendable, Equatable, Identifiable {
    public let id: String
    public let name: String
    public let batteryPercent: Int?

    public init(id: String, name: String, batteryPercent: Int?) {
        self.id = id
        self.name = name
        self.batteryPercent = batteryPercent
    }
}

public struct MobileConnectedPeripheralsSnapshot: Sendable, Equatable {
    public var hasKeyboard: Bool
    public var hasMouse: Bool
    public var controllers: [MobileGameControllerInfo]

    public static let empty = MobileConnectedPeripheralsSnapshot(
        hasKeyboard: false,
        hasMouse: false,
        controllers: []
    )

    public init(hasKeyboard: Bool, hasMouse: Bool, controllers: [MobileGameControllerInfo]) {
        self.hasKeyboard = hasKeyboard
        self.hasMouse = hasMouse
        self.controllers = controllers
    }
}

public struct MobileDeviceSpec: Sendable, Equatable {
    public let machineIdentifier: String
    public let deviceModelName: String
    public let chipName: String
    public let gpuName: String
    public let gpuFamilyName: String
    public let gpuSupportsRaytracing: Bool
    public let gpuRecommendedMaxMemoryBytes: UInt64
    public let osVersionString: String
    public let totalMemoryBytes: UInt64
    public let pCoreCount: Int
    public let eCoreCount: Int
    public let totalCoreCount: Int
    public var maxRefreshRateHz: Int
    public var screenResolutionText: String
    public let isSimulator: Bool
    public var biometryKind: MobileBiometryKind

    public static let placeholder = MobileDeviceSpec(
        machineIdentifier: "iPhone",
        deviceModelName: "iPhone",
        chipName: "Apple Silicon",
        gpuName: "Apple GPU",
        gpuFamilyName: "Apple8",
        gpuSupportsRaytracing: false,
        gpuRecommendedMaxMemoryBytes: 4 * 1_073_741_824,
        osVersionString: "iOS 26.0",
        totalMemoryBytes: 8 * 1_073_741_824,
        pCoreCount: 2,
        eCoreCount: 4,
        totalCoreCount: 6,
        maxRefreshRateHz: 60,
        screenResolutionText: "--",
        isSimulator: false,
        biometryKind: .none
    )

    public init(
        machineIdentifier: String,
        deviceModelName: String,
        chipName: String,
        gpuName: String,
        gpuFamilyName: String = "--",
        gpuSupportsRaytracing: Bool = false,
        gpuRecommendedMaxMemoryBytes: UInt64 = 0,
        osVersionString: String,
        totalMemoryBytes: UInt64,
        pCoreCount: Int,
        eCoreCount: Int,
        totalCoreCount: Int,
        maxRefreshRateHz: Int = 60,
        screenResolutionText: String = "--",
        isSimulator: Bool = false,
        biometryKind: MobileBiometryKind = .none
    ) {
        self.machineIdentifier = machineIdentifier
        self.deviceModelName = deviceModelName
        self.chipName = chipName
        self.gpuName = gpuName
        self.gpuFamilyName = gpuFamilyName
        self.gpuSupportsRaytracing = gpuSupportsRaytracing
        self.gpuRecommendedMaxMemoryBytes = gpuRecommendedMaxMemoryBytes
        self.osVersionString = osVersionString
        self.totalMemoryBytes = totalMemoryBytes
        self.pCoreCount = pCoreCount
        self.eCoreCount = eCoreCount
        self.totalCoreCount = totalCoreCount
        self.maxRefreshRateHz = maxRefreshRateHz
        self.screenResolutionText = screenResolutionText
        self.isSimulator = isSimulator
        self.biometryKind = biometryKind
    }
}

// MARK: - CPU

public enum MobileCoreKind: String, Sendable, Equatable {
    case performance
    case efficiency
    case unknown
}

public struct MobileCoreLoad: Sendable, Equatable, Identifiable {
    public let id: Int
    public let kind: MobileCoreKind
    public let usagePercent: Double

    public init(id: Int, kind: MobileCoreKind, usagePercent: Double) {
        self.id = id
        self.kind = kind
        self.usagePercent = usagePercent
    }
}

public struct MobileCPUSnapshot: Sendable, Equatable {
    public var totalUsagePercent: Double
    public var userPercent: Double
    public var systemPercent: Double
    public var pCoreUsagePercent: Double
    public var eCoreUsagePercent: Double
    public var pCoreCount: Int
    public var eCoreCount: Int
    public var totalCoreCount: Int
    public var perCoreLoads: [MobileCoreLoad]
    public var isTaskFallback: Bool

    public static let empty = MobileCPUSnapshot(
        totalUsagePercent: 0,
        userPercent: 0,
        systemPercent: 0,
        pCoreUsagePercent: 0,
        eCoreUsagePercent: 0,
        pCoreCount: 0,
        eCoreCount: 0,
        totalCoreCount: 0,
        perCoreLoads: [],
        isTaskFallback: false
    )

    public init(
        totalUsagePercent: Double,
        userPercent: Double,
        systemPercent: Double,
        pCoreUsagePercent: Double,
        eCoreUsagePercent: Double,
        pCoreCount: Int,
        eCoreCount: Int,
        totalCoreCount: Int,
        perCoreLoads: [MobileCoreLoad],
        isTaskFallback: Bool = false
    ) {
        self.totalUsagePercent = totalUsagePercent
        self.userPercent = userPercent
        self.systemPercent = systemPercent
        self.pCoreUsagePercent = pCoreUsagePercent
        self.eCoreUsagePercent = eCoreUsagePercent
        self.pCoreCount = pCoreCount
        self.eCoreCount = eCoreCount
        self.totalCoreCount = totalCoreCount
        self.perCoreLoads = perCoreLoads
        self.isTaskFallback = isTaskFallback
    }
}

// MARK: - Memory

public enum MobileMemoryPressure: String, Sendable, Equatable {
    case normal
    case warning
    case critical
}

public struct MobileMemorySnapshot: Sendable, Equatable {
    public var totalBytes: UInt64
    public var usedBytes: UInt64
    public var appBytes: UInt64
    public var wiredBytes: UInt64
    public var compressedBytes: UInt64
    public var cachedFilesBytes: UInt64
    public var freeBytes: UInt64
    public var appAvailableBytes: UInt64
    public var pressure: MobileMemoryPressure

    public var usedPercent: Double {
        guard totalBytes > 0 else { return 0 }
        return min(100, Double(usedBytes) / Double(totalBytes) * 100.0)
    }

    public static let empty = MobileMemorySnapshot(
        totalBytes: 0,
        usedBytes: 0,
        appBytes: 0,
        wiredBytes: 0,
        compressedBytes: 0,
        cachedFilesBytes: 0,
        freeBytes: 0,
        appAvailableBytes: 0,
        pressure: .normal
    )

    public init(
        totalBytes: UInt64,
        usedBytes: UInt64,
        appBytes: UInt64,
        wiredBytes: UInt64,
        compressedBytes: UInt64,
        cachedFilesBytes: UInt64,
        freeBytes: UInt64,
        appAvailableBytes: UInt64,
        pressure: MobileMemoryPressure
    ) {
        self.totalBytes = totalBytes
        self.usedBytes = usedBytes
        self.appBytes = appBytes
        self.wiredBytes = wiredBytes
        self.compressedBytes = compressedBytes
        self.cachedFilesBytes = cachedFilesBytes
        self.freeBytes = freeBytes
        self.appAvailableBytes = appAvailableBytes
        self.pressure = pressure
    }
}

// MARK: - Network

public enum MobileNetworkType: String, Sendable, Equatable {
    case wifi
    case cellular
    case wired
    case other
    case disconnected
}

public struct MobileNetworkInterfaceDetail: Sendable, Equatable, Identifiable {
    public var id: String { name }
    public let name: String
    public let ipv4: String?
    public let hasIPv6: Bool
    public let mtu: Int
    public let inBytes: UInt64
    public let outBytes: UInt64

    public init(
        name: String,
        ipv4: String?,
        hasIPv6: Bool,
        mtu: Int,
        inBytes: UInt64,
        outBytes: UInt64
    ) {
        self.name = name
        self.ipv4 = ipv4
        self.hasIPv6 = hasIPv6
        self.mtu = mtu
        self.inBytes = inBytes
        self.outBytes = outBytes
    }
}

public struct MobileNetworkSnapshot: Sendable, Equatable {
    public var downloadBytesPerSec: Double
    public var uploadBytesPerSec: Double
    public var sessionDownloadBytes: UInt64
    public var sessionUploadBytes: UInt64
    public var connectionType: MobileNetworkType
    public var primaryInterface: String
    public var localIPAddress: String
    public var isConstrained: Bool
    public var isExpensive: Bool
    public var cellularRadioTech: String?
    public var isVPNActive: Bool
    public var hasIPv6: Bool
    public var activeVPNTunnelCount: Int
    public var primaryInterfaceMTU: Int
    public var interfaceDetails: [MobileNetworkInterfaceDetail]

    public var isConnected: Bool {
        connectionType != .disconnected
    }

    public static let empty = MobileNetworkSnapshot(
        downloadBytesPerSec: 0,
        uploadBytesPerSec: 0,
        sessionDownloadBytes: 0,
        sessionUploadBytes: 0,
        connectionType: .disconnected,
        primaryInterface: "--",
        localIPAddress: "--",
        isConstrained: false,
        isExpensive: false,
        cellularRadioTech: nil,
        isVPNActive: false,
        hasIPv6: false,
        activeVPNTunnelCount: 0,
        primaryInterfaceMTU: 0,
        interfaceDetails: []
    )

    public init(
        downloadBytesPerSec: Double,
        uploadBytesPerSec: Double,
        sessionDownloadBytes: UInt64,
        sessionUploadBytes: UInt64,
        connectionType: MobileNetworkType,
        primaryInterface: String,
        localIPAddress: String,
        isConstrained: Bool = false,
        isExpensive: Bool = false,
        cellularRadioTech: String? = nil,
        isVPNActive: Bool = false,
        hasIPv6: Bool = false,
        activeVPNTunnelCount: Int = 0,
        primaryInterfaceMTU: Int = 0,
        interfaceDetails: [MobileNetworkInterfaceDetail] = []
    ) {
        self.downloadBytesPerSec = downloadBytesPerSec
        self.uploadBytesPerSec = uploadBytesPerSec
        self.sessionDownloadBytes = sessionDownloadBytes
        self.sessionUploadBytes = sessionUploadBytes
        self.connectionType = connectionType
        self.primaryInterface = primaryInterface
        self.localIPAddress = localIPAddress
        self.isConstrained = isConstrained
        self.isExpensive = isExpensive
        self.cellularRadioTech = cellularRadioTech
        self.isVPNActive = isVPNActive
        self.hasIPv6 = hasIPv6
        self.activeVPNTunnelCount = activeVPNTunnelCount
        self.primaryInterfaceMTU = primaryInterfaceMTU
        self.interfaceDetails = interfaceDetails
    }
}

// MARK: - Storage

public struct MobileStorageSnapshot: Sendable, Equatable {
    public var totalBytes: UInt64
    public var availableBytes: UInt64
    public var importantAvailableBytes: UInt64
    public var opportunisticAvailableBytes: UInt64
    public var purgeableBytes: UInt64

    public var usedBytes: UInt64 {
        totalBytes >= importantAvailableBytes ? totalBytes - importantAvailableBytes : 0
    }

    public var usedPercent: Double {
        guard totalBytes > 0 else { return 0 }
        return min(100, Double(usedBytes) / Double(totalBytes) * 100.0)
    }

    public static let empty = MobileStorageSnapshot(
        totalBytes: 0,
        availableBytes: 0,
        importantAvailableBytes: 0,
        opportunisticAvailableBytes: 0,
        purgeableBytes: 0
    )

    public init(
        totalBytes: UInt64,
        availableBytes: UInt64,
        importantAvailableBytes: UInt64,
        opportunisticAvailableBytes: UInt64,
        purgeableBytes: UInt64
    ) {
        self.totalBytes = totalBytes
        self.availableBytes = availableBytes
        self.importantAvailableBytes = importantAvailableBytes
        self.opportunisticAvailableBytes = opportunisticAvailableBytes
        self.purgeableBytes = purgeableBytes
    }
}

// MARK: - Battery & Thermal

public enum MobileThermalLevel: Int, Sendable, Equatable, Comparable {
    case nominal = 0
    case fair = 1
    case serious = 2
    case critical = 3

    public static func < (lhs: MobileThermalLevel, rhs: MobileThermalLevel) -> Bool {
        lhs.rawValue < rhs.rawValue
    }

    public init(processThermalState: ProcessInfo.ThermalState) {
        switch processThermalState {
        case .nominal: self = .nominal
        case .fair: self = .fair
        case .serious: self = .serious
        case .critical: self = .critical
        @unknown default: self = .nominal
        }
    }
}

public enum MobileBatteryState: String, Sendable, Equatable {
    case unknown
    case unplugged
    case charging
    case full
    case simulator
}

public struct MobileBatteryThermalSnapshot: Sendable, Equatable {
    public var batteryPercent: Double
    public var batteryState: MobileBatteryState
    public var isLowPowerMode: Bool
    public var thermalLevel: MobileThermalLevel

    public var isPluggedIn: Bool {
        batteryState == .charging || batteryState == .full
    }

    public static let empty = MobileBatteryThermalSnapshot(
        batteryPercent: 100,
        batteryState: .unknown,
        isLowPowerMode: false,
        thermalLevel: .nominal
    )

    public init(
        batteryPercent: Double,
        batteryState: MobileBatteryState,
        isLowPowerMode: Bool,
        thermalLevel: MobileThermalLevel
    ) {
        self.batteryPercent = batteryPercent
        self.batteryState = batteryState
        self.isLowPowerMode = isLowPowerMode
        self.thermalLevel = thermalLevel
    }
}

// MARK: - Motion, Barometer, Media & Display

public enum MobileMagneticAccuracy: Int, Sendable, Equatable {
    case uncalibrated = -1
    case low = 0
    case medium = 1
    case high = 2
}

public struct MobileMotionSensorSnapshot: Sendable, Equatable {
    public var isAvailable: Bool
    public var isHardwareAvailable: Bool
    public var magneticFieldMicroTesla: Double
    public var pitchDegrees: Double
    public var rollDegrees: Double
    public var vibrationG: Double
    public var accelerationX: Double
    public var accelerationY: Double
    public var accelerationZ: Double
    public var peakVibrationG: Double
    public var magneticHeadingDegrees: Double?
    public var magneticAccuracy: MobileMagneticAccuracy

    public static let empty = MobileMotionSensorSnapshot(
        isAvailable: false,
        isHardwareAvailable: false,
        magneticFieldMicroTesla: 0,
        pitchDegrees: 0,
        rollDegrees: 0,
        vibrationG: 0
    )

    public init(
        isAvailable: Bool,
        isHardwareAvailable: Bool? = nil,
        magneticFieldMicroTesla: Double,
        pitchDegrees: Double,
        rollDegrees: Double,
        vibrationG: Double,
        accelerationX: Double = 0,
        accelerationY: Double = 0,
        accelerationZ: Double = 0,
        peakVibrationG: Double = 0,
        magneticHeadingDegrees: Double? = nil,
        magneticAccuracy: MobileMagneticAccuracy = .uncalibrated
    ) {
        self.isAvailable = isAvailable
        self.isHardwareAvailable = isHardwareAvailable ?? isAvailable
        self.magneticFieldMicroTesla = magneticFieldMicroTesla
        self.pitchDegrees = pitchDegrees
        self.rollDegrees = rollDegrees
        self.vibrationG = vibrationG
        self.accelerationX = accelerationX
        self.accelerationY = accelerationY
        self.accelerationZ = accelerationZ
        self.peakVibrationG = peakVibrationG
        self.magneticHeadingDegrees = magneticHeadingDegrees
        self.magneticAccuracy = magneticAccuracy
    }
}

public enum MobileBarometerAuthState: String, Sendable, Equatable {
    case notDetermined
    case authorized
    case denied
    case restricted
    case unavailable
}

public struct MobileBarometerSnapshot: Sendable, Equatable {
    public var isAvailable: Bool
    public var authState: MobileBarometerAuthState
    public var isRunning: Bool
    public var pressureHPa: Double?
    public var relativeAltitudeMeters: Double
    public var todaySteps: Int?
    public var todayFloorsAscended: Int?

    public static let empty = MobileBarometerSnapshot(
        isAvailable: false,
        authState: .unavailable,
        isRunning: false,
        pressureHPa: nil,
        relativeAltitudeMeters: 0,
        todaySteps: nil,
        todayFloorsAscended: nil
    )

    public init(
        isAvailable: Bool,
        authState: MobileBarometerAuthState,
        isRunning: Bool,
        pressureHPa: Double?,
        relativeAltitudeMeters: Double,
        todaySteps: Int? = nil,
        todayFloorsAscended: Int? = nil
    ) {
        self.isAvailable = isAvailable
        self.authState = authState
        self.isRunning = isRunning
        self.pressureHPa = pressureHPa
        self.relativeAltitudeMeters = relativeAltitudeMeters
        self.todaySteps = todaySteps
        self.todayFloorsAscended = todayFloorsAscended
    }
}

public struct MobileMediaDisplaySnapshot: Sendable, Equatable {
    public var brightnessPercent: Double
    public var maxRefreshRateHz: Int
    public var isDisplayP3: Bool
    public var currentEDRHeadroom: Double
    public var potentialEDRHeadroom: Double
    public var audioOutputName: String
    public var audioOutputPortType: String
    public var outputVolumePercent: Double
    public var audioSampleRateHz: Double
    public var audioOutputChannels: Int
    public var audioIOBufferDurationMs: Double
    public var audioOutputLatencyMs: Double
    public var codecSupport: MobileCodecSupport

    public static let empty = MobileMediaDisplaySnapshot(
        brightnessPercent: -1,
        maxRefreshRateHz: 60,
        isDisplayP3: false,
        currentEDRHeadroom: 1.0,
        potentialEDRHeadroom: 1.0,
        audioOutputName: "--",
        audioOutputPortType: "",
        outputVolumePercent: 0,
        audioSampleRateHz: 48_000,
        audioOutputChannels: 2,
        audioIOBufferDurationMs: 0,
        audioOutputLatencyMs: 0,
        codecSupport: .empty
    )

    public init(
        brightnessPercent: Double,
        maxRefreshRateHz: Int,
        isDisplayP3: Bool,
        currentEDRHeadroom: Double,
        potentialEDRHeadroom: Double,
        audioOutputName: String,
        audioOutputPortType: String,
        outputVolumePercent: Double,
        audioSampleRateHz: Double,
        audioOutputChannels: Int = 2,
        audioIOBufferDurationMs: Double = 0,
        audioOutputLatencyMs: Double = 0,
        codecSupport: MobileCodecSupport = .empty
    ) {
        self.brightnessPercent = brightnessPercent
        self.maxRefreshRateHz = maxRefreshRateHz
        self.isDisplayP3 = isDisplayP3
        self.currentEDRHeadroom = currentEDRHeadroom
        self.potentialEDRHeadroom = potentialEDRHeadroom
        self.audioOutputName = audioOutputName
        self.audioOutputPortType = audioOutputPortType
        self.outputVolumePercent = outputVolumePercent
        self.audioSampleRateHz = audioSampleRateHz
        self.audioOutputChannels = audioOutputChannels
        self.audioIOBufferDurationMs = audioIOBufferDurationMs
        self.audioOutputLatencyMs = audioOutputLatencyMs
        self.codecSupport = codecSupport
    }
}

// MARK: - Health & Root Snapshot

public enum MobileHealthLevel: String, Sendable, Equatable {
    case calm
    case moderate
    case elevated
}

public struct MobileHealthSummary: Sendable, Equatable {
    public let level: MobileHealthLevel
    public let message: String
    /// 0.0 (calm) ~ 1.0 (critical), used by the Barometer dial needle
    public let needleStress: Double

    public static let calm = MobileHealthSummary(
        level: .calm,
        message: "系统平静 · 运行流畅",
        needleStress: 0.15
    )

    public init(level: MobileHealthLevel, message: String, needleStress: Double) {
        self.level = level
        self.message = message
        self.needleStress = min(1.0, max(0.0, needleStress))
    }
}

public struct MobileSystemSnapshot: Sendable, Equatable {
    public var timestamp: Date
    public var uptimeSeconds: TimeInterval
    public var cpu: MobileCPUSnapshot
    public var memory: MobileMemorySnapshot
    public var network: MobileNetworkSnapshot
    public var storage: MobileStorageSnapshot
    public var batteryThermal: MobileBatteryThermalSnapshot
    public var motion: MobileMotionSensorSnapshot
    public var mediaDisplay: MobileMediaDisplaySnapshot
    public var barometer: MobileBarometerSnapshot
    public var peripherals: MobileConnectedPeripheralsSnapshot

    public static let empty = MobileSystemSnapshot(
        timestamp: .distantPast,
        uptimeSeconds: 0,
        cpu: .empty,
        memory: .empty,
        network: .empty,
        storage: .empty,
        batteryThermal: .empty,
        motion: .empty,
        mediaDisplay: .empty,
        barometer: .empty,
        peripherals: .empty
    )

    public init(
        timestamp: Date,
        uptimeSeconds: TimeInterval,
        cpu: MobileCPUSnapshot,
        memory: MobileMemorySnapshot,
        network: MobileNetworkSnapshot,
        storage: MobileStorageSnapshot,
        batteryThermal: MobileBatteryThermalSnapshot,
        motion: MobileMotionSensorSnapshot = .empty,
        mediaDisplay: MobileMediaDisplaySnapshot = .empty,
        barometer: MobileBarometerSnapshot = .empty,
        peripherals: MobileConnectedPeripheralsSnapshot = .empty
    ) {
        self.timestamp = timestamp
        self.uptimeSeconds = uptimeSeconds
        self.cpu = cpu
        self.memory = memory
        self.network = network
        self.storage = storage
        self.batteryThermal = batteryThermal
        self.motion = motion
        self.mediaDisplay = mediaDisplay
        self.barometer = barometer
        self.peripherals = peripherals
    }
}
