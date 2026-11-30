import Combine
import Foundation
import SwiftUI
import UIKit
import WidgetKit

/// 独立高频 IMU 状态通道（避免 30Hz 回调触发整个根视图与其它卡片重绘）
@MainActor
public final class MobileMotionStream: ObservableObject {
    @Published public var snapshot: MobileMotionSensorSnapshot = .empty

    public init() {}
}

private final class CoalescedMotionBuffer: @unchecked Sendable {
    private let lock = NSLock()
    private var latest: MobileMotionSensorSnapshot?
    private var scheduled = false

    func enqueue(_ snap: MobileMotionSensorSnapshot) -> Bool {
        lock.lock()
        latest = snap
        let shouldDispatch = !scheduled
        if shouldDispatch { scheduled = true }
        lock.unlock()
        return shouldDispatch
    }

    func drain() -> MobileMotionSensorSnapshot? {
        lock.lock()
        let snap = latest
        latest = nil
        scheduled = false
        lock.unlock()
        return snap
    }
}

@MainActor
public final class MobileSamplingCoordinator: ObservableObject {
    @Published public private(set) var deviceSpec: MobileDeviceSpec
    @Published public private(set) var snapshot: MobileSystemSnapshot = .empty
    @Published public private(set) var healthSummary: MobileHealthSummary = .calm
    @Published public private(set) var cpuHistory: [Double] = []
    @Published public private(set) var memoryHistory: [Double] = []
    @Published public private(set) var downloadHistory: [Double] = []
    @Published public private(set) var uploadHistory: [Double] = []
    @Published public private(set) var magneticHistory: [Double] = []
    @Published public private(set) var pressureHistory: [Double] = []
    @Published public private(set) var isLiveActivityActive: Bool = false
    @Published public private(set) var isPaused: Bool = false
    @Published public private(set) var barometerLastError: String?

    public let settings: MobileSettings
    public let liveActivityManager = BaroLiveActivityManager()
    public let motionStream = MobileMotionStream()

    private let cpuCollector = MobileCPUCollector()
    private let memoryCollector = MobileMemoryCollector()
    private let networkCollector = MobileNetworkCollector(startPathMonitor: true)
    private let storageCollector = MobileStorageCollector()
    private let batteryThermalCollector = MobileBatteryThermalCollector()
    private let motionCollector = MobileMotionSensorCollector()
    private let barometerCollector = MobileBarometerCollector()
    private let mediaDisplayCollector = MobileMediaDisplayCollector()

    private var cpuBuffer = MobileRingBuffer<Double>(capacity: 45)
    private var memoryBuffer = MobileRingBuffer<Double>(capacity: 45)
    private var downloadBuffer = MobileRingBuffer<Double>(capacity: 45)
    private var uploadBuffer = MobileRingBuffer<Double>(capacity: 45)
    private var magneticBuffer = MobileRingBuffer<Double>(capacity: 45)
    private var pressureBuffer = MobileRingBuffer<Double>(capacity: 45)

    private var samplingTimer: Timer?
    private var cancellables: Set<AnyCancellable> = []
    private var memoryWarningExpiresUptime: TimeInterval = -.infinity
    private var lastStorageSampleUptime: TimeInterval = -.infinity
    private var lastWidgetReloadUptime: TimeInterval = -.infinity
    private var cachedStorage: MobileStorageSnapshot = .empty
    private var highFrequencyTokens: Set<UUID> = []
    private var hasStartedOnce: Bool = false
    private var wasInBackground: Bool = false
    private let coalescedMotion = CoalescedMotionBuffer()

    public init(settings: MobileSettings) {
        self.settings = settings
        self.deviceSpec = DeviceSpecReader.readStaticSpec()
        self.isLiveActivityActive = liveActivityManager.isActive
        let coalescer = self.coalescedMotion
        motionCollector.setLiveUpdateHandler { [weak self] snap in
            guard coalescer.enqueue(snap) else { return }
            Task { @MainActor [weak self] in
                guard let self,
                      let latest = coalescer.drain(),
                      self.motionCollector.isCurrentlyRunning else { return }
                self.motionStream.snapshot = latest
            }
        }
        updateDisplayMetrics()
        observeSystemNotifications()
    }

    public func start() {
        if hasStartedOnce && !isPaused && samplingTimer != nil {
            return
        }
        hasStartedOnce = true
        wasInBackground = false
        isPaused = false
        updateDisplayMetrics()
        liveActivityManager.syncExistingActivities()
        syncMotionSensorState()
        if settings.enableBarometerLiveSensor {
            barometerCollector.startIfAuthorizedOrRequested(forceRequest: false)
        }
        performSample(forceStorage: true)
        rescheduleTimer()
    }

    public func stop() {
        isPaused = true
        samplingTimer?.invalidate()
        samplingTimer = nil
        motionCollector.stop()
        barometerCollector.stop()
        motionStream.snapshot = motionCollector.sample()
    }

    public func setMotionHighFrequency(_ highFrequency: Bool, token: UUID) {
        if highFrequency {
            highFrequencyTokens.insert(token)
        } else {
            highFrequencyTokens.remove(token)
        }
        syncMotionSensorState()
    }

    private func syncMotionSensorState(showMotionCard: Bool? = nil) {
        let shouldShowCard = showMotionCard ?? settings.showMotionSensorCard
        guard !isPaused, shouldShowCard else {
            motionCollector.stop()
            motionStream.snapshot = motionCollector.sample()
            return
        }
        if !highFrequencyTokens.isEmpty {
            motionCollector.start(highFrequency: true)
            if !motionStream.snapshot.isAvailable {
                motionStream.snapshot = motionCollector.sample()
            }
        } else {
            // 非传感舱位时暂停高耗电 IMU，切回即刻 30Hz 响应
            motionCollector.stop()
            motionStream.snapshot = motionCollector.sample()
        }
    }

    public func toggleLiveActivity() {
        setLiveActivityEnabled(!liveActivityManager.isActive)
    }

    public func setLiveActivityEnabled(_ enabled: Bool) {
        if enabled {
            liveActivityManager.start(
                deviceModelName: deviceSpec.deviceModelName,
                snapshot: snapshot,
                health: healthSummary,
                mode: settings.liveActivityMode
            )
        } else {
            liveActivityManager.stop()
        }
    }

    public func enableBarometer() {
        if settings.enableBarometerLiveSensor {
            if !isPaused {
                barometerCollector.startIfAuthorizedOrRequested(forceRequest: true)
            }
            performSample(forceStorage: false)
        } else {
            settings.enableBarometerLiveSensor = true
        }
    }

    public func disableBarometer() {
        if !settings.enableBarometerLiveSensor {
            barometerCollector.stop()
            performSample(forceStorage: false)
        } else {
            settings.enableBarometerLiveSensor = false
        }
    }

    public func resetBarometerAltitude() {
        barometerCollector.resetAltitudeReference()
        performSample(forceStorage: false)
    }

    public func handleScenePhase(_ phase: ScenePhase) {
        switch phase {
        case .active:
            if !hasStartedOnce || wasInBackground || isPaused {
                resetBaselines()
                start()
            } else {
                updateDisplayMetrics()
            }
            reloadWidgetsIfNeeded(force: false)
        case .inactive:
            break
        case .background:
            wasInBackground = true
            stop()
            resetBaselines()
        @unknown default:
            break
        }
    }

    public func refreshNow() {
        updateDisplayMetrics()
        performSample(forceStorage: true)
        reloadWidgetsIfNeeded(force: true)
    }

    private func reloadWidgetsIfNeeded(force: Bool) {
        let nowUptime = ProcessInfo.processInfo.systemUptime
        if force || (nowUptime - lastWidgetReloadUptime) >= 60.0 {
            lastWidgetReloadUptime = nowUptime
            WidgetCenter.shared.reloadAllTimelines()
        }
    }

    public func resetBaselines() {
        cpuCollector.resetBaseline()
        networkCollector.resetBaseline()
    }

    private func rescheduleTimer(baseInterval: TimeInterval? = nil, adaptToLowPower: Bool? = nil) {
        samplingTimer?.invalidate()
        samplingTimer = nil
        guard !isPaused else { return }

        let resolvedBase = baseInterval ?? settings.refreshInterval
        let shouldAdapt = adaptToLowPower ?? settings.adaptToLowPower
        let effectiveInterval: TimeInterval
        if shouldAdapt && ProcessInfo.processInfo.isLowPowerModeEnabled {
            effectiveInterval = min(30.0, resolvedBase * 2.0)
        } else {
            effectiveInterval = resolvedBase
        }

        let timer = Timer.scheduledTimer(withTimeInterval: effectiveInterval, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.performSample(forceStorage: false)
            }
        }
        timer.tolerance = effectiveInterval * 0.2
        samplingTimer = timer
    }

    private func performSample(forceStorage: Bool) {
        let now = Date()
        let nowUptime = ProcessInfo.processInfo.systemUptime
        let cpuSnap = cpuCollector.sample()
        let memoryWarning = nowUptime < memoryWarningExpiresUptime
        let memSnap = memoryCollector.sample(memoryWarningActive: memoryWarning, includeProcessBudget: true)
        let radioTech = mediaDisplayCollector.currentCellularRadioTech()
        let netSnap = networkCollector.sample(cellularRadioTech: radioTech)
        let batSnap = batteryThermalCollector.sample()
        let motionSnap = motionCollector.sample()
        let mediaSnap = mediaDisplayCollector.sample()
        let baroSnap = barometerCollector.sample()
        barometerLastError = barometerCollector.currentLastError

        if forceStorage || (nowUptime - lastStorageSampleUptime) >= 5.0 {
            cachedStorage = storageCollector.sample()
            lastStorageSampleUptime = nowUptime
        }

        let newSnap = MobileSystemSnapshot(
            timestamp: now,
            uptimeSeconds: DeviceSpecReader.uptimeSeconds(),
            cpu: cpuSnap,
            memory: memSnap,
            network: netSnap,
            storage: cachedStorage,
            batteryThermal: batSnap,
            motion: motionSnap,
            mediaDisplay: mediaSnap,
            barometer: baroSnap
        )

        cpuBuffer.append(cpuSnap.totalUsagePercent)
        memoryBuffer.append(memSnap.usedPercent)
        downloadBuffer.append(netSnap.downloadBytesPerSec)
        uploadBuffer.append(netSnap.uploadBytesPerSec)
        if motionCollector.isCurrentlyRunning && motionSnap.isAvailable {
            magneticBuffer.append(motionSnap.magneticFieldMicroTesla)
        }
        if let hpa = baroSnap.pressureHPa, baroSnap.isRunning {
            pressureBuffer.append(hpa)
        }

        snapshot = newSnap
        cpuHistory = cpuBuffer.values
        memoryHistory = memoryBuffer.values
        downloadHistory = downloadBuffer.values
        uploadHistory = uploadBuffer.values
        magneticHistory = magneticBuffer.values
        pressureHistory = pressureBuffer.values
        if !motionCollector.isCurrentlyRunning || !motionStream.snapshot.isAvailable {
            motionStream.snapshot = motionSnap
        }
        healthSummary = MobileHealthAnalyzer.analyze(
            snapshot: newSnap,
            language: settings.resolvedLanguage
        )

        if liveActivityManager.isActive {
            liveActivityManager.update(
                snapshot: newSnap,
                health: healthSummary,
                mode: settings.liveActivityMode
            )
        }
    }

    private func updateDisplayMetrics() {
        let windowScenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        let activeScene = windowScenes.first(where: { $0.activationState == .foregroundActive })
            ?? windowScenes.first(where: { $0.activationState == .foregroundInactive })
            ?? windowScenes.first
        guard let screen = activeScene?.screen else { return }

        let fps = screen.maximumFramesPerSecond
        let nativeSize = screen.nativeBounds.size
        let resText = "\(Int(nativeSize.width))×\(Int(nativeSize.height))"

        if deviceSpec.maxRefreshRateHz != fps || deviceSpec.screenResolutionText != resText {
            deviceSpec.maxRefreshRateHz = fps
            deviceSpec.screenResolutionText = resText
        }
    }

    private func observeSystemNotifications() {
        // Combine @Published 在 willSet 发送新值，闭包必须直接使用传入的新值而非回读 self.settings.*
        settings.$refreshInterval
            .dropFirst()
            .sink { [weak self] newInterval in
                self?.rescheduleTimer(baseInterval: newInterval)
            }
            .store(in: &cancellables)

        settings.$adaptToLowPower
            .dropFirst()
            .sink { [weak self] newAdapt in
                self?.rescheduleTimer(adaptToLowPower: newAdapt)
            }
            .store(in: &cancellables)

        settings.$showMotionSensorCard
            .dropFirst()
            .sink { [weak self] showMotion in
                self?.syncMotionSensorState(showMotionCard: showMotion)
            }
            .store(in: &cancellables)

        liveActivityManager.$isActive
            .sink { [weak self] active in
                self?.isLiveActivityActive = active
            }
            .store(in: &cancellables)

        settings.$liveActivityMode
            .dropFirst()
            .sink { [weak self] newMode in
                guard let self, self.liveActivityManager.isActive else { return }
                self.liveActivityManager.update(
                    snapshot: self.snapshot,
                    health: self.healthSummary,
                    mode: newMode,
                    force: true
                )
            }
            .store(in: &cancellables)

        settings.$enableBarometerLiveSensor
            .dropFirst()
            .sink { [weak self] enabled in
                guard let self else { return }
                if enabled {
                    if !self.isPaused {
                        self.barometerCollector.startIfAuthorizedOrRequested(forceRequest: true)
                    }
                } else {
                    self.barometerCollector.stop()
                }
                self.performSample(forceStorage: false)
            }
            .store(in: &cancellables)

        settings.$language
            .dropFirst()
            .sink { [weak self] newLanguage in
                guard let self else { return }
                self.healthSummary = MobileHealthAnalyzer.analyze(
                    snapshot: self.snapshot,
                    language: MobileL10n.resolve(newLanguage)
                )
            }
            .store(in: &cancellables)

        NotificationCenter.default.publisher(for: UIApplication.didReceiveMemoryWarningNotification)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                guard let self else { return }
                self.memoryWarningExpiresUptime = ProcessInfo.processInfo.systemUptime + 15.0
                guard !self.isPaused else { return }
                self.performSample(forceStorage: false)
            }
            .store(in: &cancellables)

        NotificationCenter.default.publisher(for: ProcessInfo.thermalStateDidChangeNotification)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                guard let self, !self.isPaused else { return }
                self.performSample(forceStorage: false)
            }
            .store(in: &cancellables)

        NotificationCenter.default.publisher(for: .NSProcessInfoPowerStateDidChange)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                guard let self, !self.isPaused else { return }
                self.rescheduleTimer()
                self.performSample(forceStorage: false)
            }
            .store(in: &cancellables)
    }
}
