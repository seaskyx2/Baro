import Combine
import Foundation
import SwiftUI
import UIKit
import WidgetKit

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
    @Published public private(set) var liveMotion: MobileMotionSensorSnapshot = .empty
    @Published public private(set) var isLiveActivityActive: Bool = false
    @Published public private(set) var isPaused: Bool = false

    public let settings: MobileSettings
    public let liveActivityManager = BaroLiveActivityManager()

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
    private var memoryWarningExpiresAt: Date = .distantPast
    private var lastStorageSampleAt: Date = .distantPast
    private var cachedStorage: MobileStorageSnapshot = .empty
    private var motionHighFrequencyRequested: Bool = false

    public init(settings: MobileSettings) {
        self.settings = settings
        self.deviceSpec = DeviceSpecReader.readStaticSpec()
        self.isLiveActivityActive = liveActivityManager.isActive
        motionCollector.setLiveUpdateHandler { [weak self] snap in
            Task { @MainActor [weak self] in
                self?.liveMotion = snap
            }
        }
        updateDisplayMetrics()
        observeSystemNotifications()
    }

    public func start() {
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
    }

    public func setMotionHighFrequency(_ highFrequency: Bool) {
        motionHighFrequencyRequested = highFrequency
        syncMotionSensorState()
    }

    private func syncMotionSensorState() {
        guard !isPaused, settings.showMotionSensorCard else {
            motionCollector.stop()
            return
        }
        if motionHighFrequencyRequested {
            motionCollector.start(highFrequency: true)
        } else {
            // 非传感舱位时暂停高耗电 IMU，切回即刻 30Hz 响应
            motionCollector.stop()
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
        settings.enableBarometerLiveSensor = true
        barometerCollector.startIfAuthorizedOrRequested(forceRequest: true)
        performSample(forceStorage: false)
    }

    public func disableBarometer() {
        settings.enableBarometerLiveSensor = false
        barometerCollector.stop()
        performSample(forceStorage: false)
    }

    public func resetBarometerAltitude() {
        barometerCollector.resetAltitudeReference()
        performSample(forceStorage: false)
    }

    public func handleScenePhase(_ phase: ScenePhase) {
        switch phase {
        case .active:
            resetBaselines()
            start()
            WidgetCenter.shared.reloadAllTimelines()
        case .inactive:
            break
        case .background:
            stop()
            resetBaselines()
        @unknown default:
            break
        }
    }

    public func refreshNow() {
        updateDisplayMetrics()
        performSample(forceStorage: true)
        WidgetCenter.shared.reloadAllTimelines()
    }

    public func resetBaselines() {
        cpuCollector.resetBaseline()
        networkCollector.resetBaseline()
    }

    private func rescheduleTimer() {
        samplingTimer?.invalidate()
        guard !isPaused else { return }

        let baseInterval = settings.refreshInterval
        let effectiveInterval: TimeInterval
        if settings.adaptToLowPower && ProcessInfo.processInfo.isLowPowerModeEnabled {
            effectiveInterval = min(30.0, baseInterval * 2.0)
        } else {
            effectiveInterval = baseInterval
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
        let cpuSnap = cpuCollector.sample()
        let memoryWarning = now < memoryWarningExpiresAt
        let memSnap = memoryCollector.sample(memoryWarningActive: memoryWarning)
        let radioTech = mediaDisplayCollector.currentCellularRadioTech()
        let netSnap = networkCollector.sample(cellularRadioTech: radioTech)
        let batSnap = batteryThermalCollector.sample()
        let motionSnap = motionCollector.sample()
        let mediaSnap = mediaDisplayCollector.sample()
        let baroSnap = barometerCollector.sample()

        if forceStorage || now.timeIntervalSince(lastStorageSampleAt) >= 5.0 {
            cachedStorage = storageCollector.sample()
            lastStorageSampleAt = now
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
        if motionSnap.isAvailable {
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
        liveMotion = motionSnap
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
        let activeScene = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first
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
        settings.$refreshInterval
            .dropFirst()
            .sink { [weak self] _ in
                self?.rescheduleTimer()
            }
            .store(in: &cancellables)

        settings.$adaptToLowPower
            .dropFirst()
            .sink { [weak self] _ in
                self?.rescheduleTimer()
            }
            .store(in: &cancellables)

        settings.$showMotionSensorCard
            .dropFirst()
            .sink { [weak self] _ in
                self?.syncMotionSensorState()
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
                    mode: newMode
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
            .sink { [weak self] _ in
                guard let self else { return }
                self.healthSummary = MobileHealthAnalyzer.analyze(
                    snapshot: self.snapshot,
                    language: self.settings.resolvedLanguage
                )
            }
            .store(in: &cancellables)

        NotificationCenter.default.publisher(for: UIApplication.didReceiveMemoryWarningNotification)
            .sink { [weak self] _ in
                self?.memoryWarningExpiresAt = Date().addingTimeInterval(15)
                self?.performSample(forceStorage: false)
            }
            .store(in: &cancellables)

        NotificationCenter.default.publisher(for: ProcessInfo.thermalStateDidChangeNotification)
            .sink { [weak self] _ in
                self?.performSample(forceStorage: false)
            }
            .store(in: &cancellables)

        NotificationCenter.default.publisher(for: .NSProcessInfoPowerStateDidChange)
            .sink { [weak self] _ in
                self?.rescheduleTimer()
                self?.performSample(forceStorage: false)
            }
            .store(in: &cancellables)
    }
}
