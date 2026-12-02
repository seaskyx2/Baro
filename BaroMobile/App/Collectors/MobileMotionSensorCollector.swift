import CoreMotion
import Foundation

/// 零权限读取机身 IMU（支持 30Hz 高频气泡水平仪通道 + EMA 平滑滤波 + 地磁强度 µT + 净震动 g）
public final class MobileMotionSensorCollector: @unchecked Sendable {
    private let motionManager = CMMotionManager()
    private let lock = NSLock()
    private let controlQueue = DispatchQueue(label: "com.baro.mobile.motion.control")
    private let queue: OperationQueue = {
        let q = OperationQueue()
        q.name = "com.baro.mobile.motion"
        q.maxConcurrentOperationCount = 1
        q.qualityOfService = .userInteractive
        return q
    }()

    private var latestSnapshot: MobileMotionSensorSnapshot = .empty
    private var rawMagneticMicroTesla: Double = 0
    private var peakVibrationG: Double = 0
    private var peakResetGeneration: UInt64 = 0
    private var smoothedPitch: Double?
    private var smoothedRoll: Double?
    private var isRunning = false
    private var isHighFrequency = false
    private var liveUpdateHandler: (@Sendable (MobileMotionSensorSnapshot, UInt64) -> Void)?

    public init() {}

    deinit {
        let manager = motionManager
        let opQueue = queue
        controlQueue.async {
            if manager.isDeviceMotionActive {
                manager.stopDeviceMotionUpdates()
            }
            if manager.isMagnetometerActive {
                manager.stopMagnetometerUpdates()
            }
            opQueue.cancelAllOperations()
        }
    }

    public func resetPeakVibration() {
        lock.lock()
        peakVibrationG = 0
        peakResetGeneration &+= 1
        if latestSnapshot.isAvailable {
            latestSnapshot.peakVibrationG = 0
        }
        lock.unlock()
    }

    public var currentPeakResetGeneration: UInt64 {
        lock.lock()
        defer { lock.unlock() }
        return peakResetGeneration
    }

    public var isHardwareAvailable: Bool {
        motionManager.isDeviceMotionAvailable || motionManager.isMagnetometerAvailable
    }

    public var isCurrentlyRunning: Bool {
        lock.lock()
        defer { lock.unlock() }
        return isRunning
    }

    /// 周期角度（[-180, 180]）最短角差 EMA 平滑，防止跨 ±180° 时反向甩尾经过 0°
    public static func smoothAngleDegrees(previous: Double?, raw: Double, alpha: Double) -> Double {
        let normalizedRaw = normalizeSignedDegrees(raw)
        guard let previous else { return normalizedRaw }
        let normalizedPrev = normalizeSignedDegrees(previous)
        let diff = normalizeSignedDegrees(normalizedRaw - normalizedPrev)
        return normalizeSignedDegrees(normalizedPrev + alpha * diff)
    }

    private static func normalizeSignedDegrees(_ angle: Double) -> Double {
        var value = angle.truncatingRemainder(dividingBy: 360.0)
        if value > 180.0 {
            value -= 360.0
        } else if value < -180.0 {
            value += 360.0
        }
        return value
    }

    public func setLiveUpdateHandler(_ handler: (@Sendable (MobileMotionSensorSnapshot, UInt64) -> Void)?) {
        lock.lock()
        liveUpdateHandler = handler
        lock.unlock()
    }

    public func setHighFrequency(_ enabled: Bool) {
        controlQueue.async { [weak self] in
            guard let self else { return }
            self.lock.lock()
            let changed = self.isHighFrequency != enabled
            self.isHighFrequency = enabled
            let running = self.isRunning
            self.lock.unlock()

            if running && changed && self.motionManager.isDeviceMotionAvailable {
                self.motionManager.deviceMotionUpdateInterval = enabled ? (1.0 / 30.0) : 0.25
            }
        }
    }

    public func start(highFrequency: Bool? = nil) {
        controlQueue.async { [weak self] in
            self?.startSynchronized(highFrequency: highFrequency)
        }
    }

    private func startSynchronized(highFrequency: Bool?) {
        lock.lock()
        if let highFrequency {
            isHighFrequency = highFrequency
        }
        guard !isRunning else {
            let interval = isHighFrequency ? (1.0 / 30.0) : 0.25
            lock.unlock()
            if motionManager.isDeviceMotionAvailable {
                motionManager.deviceMotionUpdateInterval = interval
            }
            return
        }
        let hasDeviceMotion = motionManager.isDeviceMotionAvailable
        let hasMagnetometer = motionManager.isMagnetometerAvailable
        guard hasDeviceMotion || hasMagnetometer else {
            latestSnapshot = .empty
            lock.unlock()
            return
        }
        isRunning = true
        smoothedPitch = nil
        smoothedRoll = nil
        let interval = isHighFrequency ? (1.0 / 30.0) : 0.25
        lock.unlock()

        if hasDeviceMotion {
            motionManager.deviceMotionUpdateInterval = interval
            let preferredFrame: CMAttitudeReferenceFrame =
                CMMotionManager.availableAttitudeReferenceFrames().contains(.xMagneticNorthZVertical)
                ? .xMagneticNorthZVertical
                : .xArbitraryZVertical

            motionManager.startDeviceMotionUpdates(using: preferredFrame, to: queue) { [weak self] motion, _ in
                guard let self, let motion else { return }
                let mag = motion.magneticField.field
                let calibratedMag = hypot(hypot(mag.x, mag.y), mag.z)
                let accuracy = Self.mapMagneticAccuracy(motion.magneticField.accuracy)
                let ua = motion.userAcceleration
                let vibration = hypot(hypot(ua.x, ua.y), ua.z)
                let rawPitch = motion.attitude.pitch * 180.0 / .pi
                let rawRoll = motion.attitude.roll * 180.0 / .pi
                let heading: Double? = motion.heading >= 0 ? motion.heading : nil

                self.lock.lock()
                guard self.isRunning else {
                    self.lock.unlock()
                    return
                }
                let alpha = 0.35
                let pitchDeg = self.smoothedPitch.map { $0 + alpha * (rawPitch - $0) } ?? rawPitch
                let rollDeg = Self.smoothAngleDegrees(previous: self.smoothedRoll, raw: rawRoll, alpha: alpha)
                self.smoothedPitch = pitchDeg
                self.smoothedRoll = rollDeg
                if vibration > self.peakVibrationG {
                    self.peakVibrationG = vibration
                }

                let effectiveMag = calibratedMag > 0.1 ? calibratedMag : self.rawMagneticMicroTesla
                let snap = MobileMotionSensorSnapshot(
                    isAvailable: true,
                    isHardwareAvailable: true,
                    magneticFieldMicroTesla: effectiveMag,
                    pitchDegrees: pitchDeg,
                    rollDegrees: rollDeg,
                    vibrationG: vibration,
                    accelerationX: ua.x,
                    accelerationY: ua.y,
                    accelerationZ: ua.z,
                    peakVibrationG: self.peakVibrationG,
                    magneticHeadingDegrees: heading,
                    magneticAccuracy: accuracy
                )
                self.latestSnapshot = snap
                let callback = self.liveUpdateHandler
                let emitLive = self.isHighFrequency
                let generation = self.peakResetGeneration
                self.lock.unlock()

                if emitLive, let callback {
                    callback(snap, generation)
                }
            }

            if preferredFrame != .xMagneticNorthZVertical && hasMagnetometer {
                motionManager.magnetometerUpdateInterval = 0.25
                motionManager.startMagnetometerUpdates(to: queue) { [weak self] data, _ in
                    guard let self, let data else { return }
                    let field = data.magneticField
                    let uT = hypot(hypot(field.x, field.y), field.z)
                    self.lock.lock()
                    guard self.isRunning else {
                        self.lock.unlock()
                        return
                    }
                    self.rawMagneticMicroTesla = uT
                    self.lock.unlock()
                }
            }
        } else if hasMagnetometer {
            motionManager.magnetometerUpdateInterval = 0.25
            motionManager.startMagnetometerUpdates(to: queue) { [weak self] data, _ in
                guard let self, let data else { return }
                let field = data.magneticField
                let uT = hypot(hypot(field.x, field.y), field.z)
                self.lock.lock()
                guard self.isRunning else {
                    self.lock.unlock()
                    return
                }
                let snap = MobileMotionSensorSnapshot(
                    isAvailable: true,
                    isHardwareAvailable: true,
                    magneticFieldMicroTesla: uT,
                    pitchDegrees: 0,
                    rollDegrees: 0,
                    vibrationG: 0
                )
                self.latestSnapshot = snap
                self.lock.unlock()
            }
        }
    }

    public func stop() {
        controlQueue.async { [weak self] in
            self?.stopSynchronized()
        }
    }

    private func stopSynchronized() {
        let hasHardware = isHardwareAvailable
        lock.lock()
        let wasRunning = isRunning
        isRunning = false
        smoothedPitch = nil
        smoothedRoll = nil
        rawMagneticMicroTesla = 0
        latestSnapshot = MobileMotionSensorSnapshot(
            isAvailable: false,
            isHardwareAvailable: hasHardware,
            magneticFieldMicroTesla: 0,
            pitchDegrees: 0,
            rollDegrees: 0,
            vibrationG: 0
        )
        lock.unlock()
        guard wasRunning else { return }
        if motionManager.isDeviceMotionActive {
            motionManager.stopDeviceMotionUpdates()
        }
        if motionManager.isMagnetometerActive {
            motionManager.stopMagnetometerUpdates()
        }
        queue.cancelAllOperations()
    }

    public func sample() -> MobileMotionSensorSnapshot {
        let hasHardware = isHardwareAvailable
        lock.lock()
        defer { lock.unlock() }
        if isRunning {
            var current = latestSnapshot
            current.isHardwareAvailable = hasHardware
            return current
        }
        return MobileMotionSensorSnapshot(
            isAvailable: false,
            isHardwareAvailable: hasHardware,
            magneticFieldMicroTesla: 0,
            pitchDegrees: 0,
            rollDegrees: 0,
            vibrationG: 0,
            peakVibrationG: peakVibrationG
        )
    }

    private static func mapMagneticAccuracy(_ accuracy: CMMagneticFieldCalibrationAccuracy) -> MobileMagneticAccuracy {
        switch accuracy {
        case .uncalibrated: return .uncalibrated
        case .low: return .low
        case .medium: return .medium
        case .high: return .high
        @unknown default: return .uncalibrated
        }
    }
}
