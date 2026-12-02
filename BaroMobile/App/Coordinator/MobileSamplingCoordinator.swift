import Combine
import Foundation
import SwiftUI
import UIKit
import WidgetKit

/// 独立高频 IMU 状态通道（单次 objectWillChange 广播更新 4 项数据，减少 30Hz 冗余派发）
@MainActor
public final class MobileMotionStream: ObservableObject {
    public private(set) var snapshot: MobileMotionSensorSnapshot = .empty
    public private(set) var seismicX: [Double] = []
    public private(set) var seismicY: [Double] = []
    public private(set) var seismicZ: [Double] = []

    private var bufX = MobileRingBuffer<Double>(capacity: 36)
    private var bufY = MobileRingBuffer<Double>(capacity: 36)
    private var bufZ = MobileRingBuffer<Double>(capacity: 36)

    public init() {}

    public func push(_ snap: MobileMotionSensorSnapshot) {
        objectWillChange.send()
        snapshot = snap
        if snap.isAvailable {
            bufX.append(snap.accelerationX)
            bufY.append(snap.accelerationY)
            bufZ.append(snap.accelerationZ)
            seismicX = bufX.values
            seismicY = bufY.values
            seismicZ = bufZ.values
        }
    }

    public func updateSnapshot(_ snap: MobileMotionSensorSnapshot) {
        objectWillChange.send()
        snapshot = snap
    }

    public func clearSeismic() {
        objectWillChange.send()
        bufX.clear()
        bufY.clear()
        bufZ.clear()
        seismicX = []
        seismicY = []
        seismicZ = []
        if snapshot.isAvailable {
            snapshot.peakVibrationG = 0
        }
    }
}

private final class CoalescedMotionBuffer: @unchecked Sendable {
    private let lock = NSLock()
    private var latest: (snap: MobileMotionSensorSnapshot, gen: UInt64)?
    private var scheduled = false

    func enqueue(_ snap: MobileMotionSensorSnapshot, generation: UInt64) -> Bool {
        lock.lock()
        latest = (snap, generation)
        let shouldDispatch = !scheduled
        if shouldDispatch { scheduled = true }
        lock.unlock()
        return shouldDispatch
    }

    func drain() -> (snap: MobileMotionSensorSnapshot, gen: UInt64)? {
        lock.lock()
        let item = latest
        latest = nil
        scheduled = false
        lock.unlock()
        return item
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
        let collector = self.motionCollector
        collector.setLiveUpdateHandler { [weak self] snap, gen in
            guard coalescer.enqueue(snap, generation: gen) else { return }
            Task { @MainActor [weak self] in
                guard let self,
                      let item = coalescer.drain(),
                      self.motionCollector.isCurrentlyRunning,
                      item.gen == self.motionCollector.currentPeakResetGeneration else { return }
                self.motionStream.push(item.snap)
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
        motionStream.updateSnapshot(inactiveMotionSnapshot())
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
            motionStream.updateSnapshot(inactiveMotionSnapshot())
            return
        }
        if !highFrequencyTokens.isEmpty {
            motionCollector.start(highFrequency: true)
            if !motionStream.snapshot.isAvailable {
                motionStream.updateSnapshot(motionCollector.sample())
            }
        } else {
            // 非传感舱位时暂停高耗电 IMU，切回即刻 30Hz 响应
            motionCollector.stop()
            motionStream.updateSnapshot(inactiveMotionSnapshot())
        }
    }

    private func inactiveMotionSnapshot() -> MobileMotionSensorSnapshot {
        MobileMotionSensorSnapshot(
            isAvailable: false,
            isHardwareAvailable: motionCollector.isHardwareAvailable,
            magneticFieldMicroTesla: 0,
            pitchDegrees: 0,
            rollDegrees: 0,
            vibrationG: 0
        )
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

    public func resetMotionPeakVibration() {
        motionCollector.resetPeakVibration()
        motionStream.clearSeismic()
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
        let peripheralsSnap = mediaDisplayCollector.sampleConnectedPeripherals()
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
            barometer: baroSnap,
            peripherals: peripheralsSnap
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
            motionStream.updateSnapshot(motionSnap)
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
