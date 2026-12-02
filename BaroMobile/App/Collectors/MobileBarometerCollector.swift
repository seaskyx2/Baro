import CoreMotion
import Foundation

/// 硬件气压计与同权计步采集器（默认不主动弹权限；仅当用户主动开启或已授权且开关打开时启动）
public final class MobileBarometerCollector: @unchecked Sendable {
    private let altimeter = CMAltimeter()
    private let pedometer = CMPedometer()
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
    private var lastPedometerQueryUptime: TimeInterval = -.infinity
    private var pedometerQueryInFlight = false
    private var cachedTodaySteps: Int?
    private var cachedTodayFloorsAscended: Int?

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
        cachedTodaySteps = nil
        cachedTodayFloorsAscended = nil
        lastPedometerQueryUptime = -.infinity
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
        if !available || auth == .denied || auth == .restricted {
            stop()
        } else {
            refreshTodayPedometerIfAuthorized(auth: auth)
        }

        lock.lock()
        defer { lock.unlock() }
        return MobileBarometerSnapshot(
            isAvailable: available,
            authState: auth,
            isRunning: isRunning && (auth == .authorized || auth == .notDetermined),
            pressureHPa: latestPressureHPa,
            relativeAltitudeMeters: rawRelativeAltitudeMeters - altitudeReferenceOffset,
            todaySteps: cachedTodaySteps,
            todayFloorsAscended: cachedTodayFloorsAscended
        )
    }

    private func refreshTodayPedometerIfAuthorized(auth: MobileBarometerAuthState) {
        guard auth == .authorized, CMPedometer.isStepCountingAvailable() else { return }

        let nowUptime = ProcessInfo.processInfo.systemUptime
        lock.lock()
        guard isRunning,
              !pedometerQueryInFlight,
              (nowUptime - lastPedometerQueryUptime) >= 15.0 else {
            lock.unlock()
            return
        }
        pedometerQueryInFlight = true
        lastPedometerQueryUptime = nowUptime
        lock.unlock()

        let startOfDay = Calendar.current.startOfDay(for: Date())
        let now = Date()
        pedometer.queryPedometerData(from: startOfDay, to: now) { [weak self] data, error in
            guard let self else { return }
            self.lock.lock()
            defer { self.lock.unlock() }
            self.pedometerQueryInFlight = false
            guard self.isRunning, error == nil, let data else { return }
            self.cachedTodaySteps = data.numberOfSteps.intValue
            if CMPedometer.isFloorCountingAvailable(), let floors = data.floorsAscended {
                self.cachedTodayFloorsAscended = floors.intValue
            }
        }
    }
}
