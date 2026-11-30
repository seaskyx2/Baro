import CoreMotion
import Foundation

/// 硬件气压计采集器（默认不主动弹权限；仅当用户主动开启或已授权且开关打开时启动）
public final class MobileBarometerCollector: @unchecked Sendable {
    private let altimeter = CMAltimeter()
    private let lock = NSLock()
    private let queue: OperationQueue = {
        let q = OperationQueue()
        q.name = "com.baro.mobile.barometer"
        q.maxConcurrentOperationCount = 1
        q.qualityOfService = .utility
        return q
    }()

    private var isRunning = false
    private var latestPressureHPa: Double?
    private var rawRelativeAltitudeMeters: Double = 0
    private var altitudeReferenceOffset: Double = 0
    private var lastErrorMessage: String?

    public init() {}

    deinit {
        stop()
    }

    public var currentLastError: String? {
        lock.lock()
        defer { lock.unlock() }
        return lastErrorMessage
    }

    public static func currentAuthState() -> MobileBarometerAuthState {
        guard CMAltimeter.isRelativeAltitudeAvailable() else {
            return .unavailable
        }
        switch CMAltimeter.authorizationStatus() {
        case .notDetermined: return .notDetermined
        case .authorized: return .authorized
        case .denied: return .denied
        case .restricted: return .restricted
        @unknown default: return .unavailable
        }
    }

    public func startIfAuthorizedOrRequested(forceRequest: Bool) {
        guard CMAltimeter.isRelativeAltitudeAvailable() else { return }
        let auth = Self.currentAuthState()
        guard auth == .authorized || (forceRequest && auth == .notDetermined) else { return }

        lock.lock()
        guard !isRunning else {
            lock.unlock()
            return
        }
        isRunning = true
        lastErrorMessage = nil
        rawRelativeAltitudeMeters = 0
        altitudeReferenceOffset = 0
        lock.unlock()

        altimeter.startRelativeAltitudeUpdates(to: queue) { [weak self] data, error in
            guard let self else { return }
            if let error {
                self.lock.lock()
                self.isRunning = false
                self.lastErrorMessage = error.localizedDescription
                self.lock.unlock()
                self.altimeter.stopRelativeAltitudeUpdates()
                return
            }
            guard let data else { return }
            self.lock.lock()
            defer { self.lock.unlock() }
            guard self.isRunning else { return }
            // CMAltitudeData.pressure 单位为 kPa，乘 10 转换为气象标准 hPa
            self.latestPressureHPa = data.pressure.doubleValue * 10.0
            self.rawRelativeAltitudeMeters = data.relativeAltitude.doubleValue
        }
    }

    public func stop() {
        lock.lock()
        let wasRunning = isRunning
        isRunning = false
        rawRelativeAltitudeMeters = 0
        altitudeReferenceOffset = 0
        lock.unlock()
        if wasRunning {
            altimeter.stopRelativeAltitudeUpdates()
            queue.cancelAllOperations()
        }
    }

    public func resetAltitudeReference() {
        lock.lock()
        altitudeReferenceOffset = rawRelativeAltitudeMeters
        lock.unlock()
    }

    public func sample() -> MobileBarometerSnapshot {
        let available = CMAltimeter.isRelativeAltitudeAvailable()
        let auth = Self.currentAuthState()
        lock.lock()
        defer { lock.unlock() }
        return MobileBarometerSnapshot(
            isAvailable: available,
            authState: auth,
            isRunning: isRunning && (auth == .authorized || auth == .notDetermined),
            pressureHPa: latestPressureHPa,
            relativeAltitudeMeters: rawRelativeAltitudeMeters - altitudeReferenceOffset
        )
    }
}
