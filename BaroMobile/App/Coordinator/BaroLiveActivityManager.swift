import ActivityKit
import Foundation

@MainActor
public final class BaroLiveActivityManager: ObservableObject {
    @Published public private(set) var isActive: Bool = false
    @Published public private(set) var lastErrorMessage: String?

    private var activeID: String?
    private var operationTask: Task<Void, Never>?
    private var updateTask: Task<Void, Never>?
    private var stateObserverTask: Task<Void, Never>?
    private var lastUpdateUptime: TimeInterval = 0

    public init() {
        syncExistingActivities()
    }

    public var areActivitiesEnabled: Bool {
        ActivityAuthorizationInfo().areActivitiesEnabled
    }

    public func syncExistingActivities() {
        let activeList = Activity<BaroLiveAttributes>.activities.filter { $0.activityState == .active }
        if let active = activeList.first {
            let keepID = active.id
            let staleIDs = Set(Activity<BaroLiveAttributes>.activities.map(\.id).filter { $0 != keepID })
            activeID = keepID
            isActive = true
            observeActivityState(id: keepID)
            if !staleIDs.isEmpty {
                enqueueOperation {
                    await Self.endActivities(matchingIDs: staleIDs)
                }
            }
        } else {
            activeID = nil
            isActive = false
            stateObserverTask?.cancel()
            stateObserverTask = nil
        }
    }

    public func start(
        deviceModelName: String,
        snapshot: MobileSystemSnapshot,
        health: MobileHealthSummary,
        mode: BaroLiveDisplayMode
    ) {
        lastErrorMessage = nil
        guard areActivitiesEnabled else {
            lastErrorMessage = "Live Activities disabled in system settings"
            isActive = false
            return
        }

        let state = makeContentState(snapshot: snapshot, health: health, mode: mode)
        let content = ActivityContent(state: state, staleDate: Date().addingTimeInterval(60))

        if let id = activeID,
           Activity<BaroLiveAttributes>.activities.contains(where: { $0.id == id && $0.activityState == .active }) {
            isActive = true
            lastUpdateUptime = ProcessInfo.processInfo.systemUptime
            updateTask?.cancel()
            updateTask = Task {
                await Self.updateActivity(id: id, content: content)
            }
            return
        }

        do {
            let attributes = BaroLiveAttributes(deviceModelName: deviceModelName)
            let activity = try Activity<BaroLiveAttributes>.request(
                attributes: attributes,
                content: content,
                pushType: nil
            )
            let newID = activity.id
            activeID = newID
            isActive = true
            lastUpdateUptime = ProcessInfo.processInfo.systemUptime
            observeActivityState(id: newID)
            enqueueOperation {
                await Self.endOtherActivities(keepingID: newID)
            }
        } catch {
            activeID = nil
            isActive = false
            lastErrorMessage = error.localizedDescription
        }
    }

    public func update(
        snapshot: MobileSystemSnapshot,
        health: MobileHealthSummary,
        mode: BaroLiveDisplayMode,
        force: Bool = false
    ) {
        guard let id = activeID else {
            if isActive { isActive = false }
            return
        }
        guard let activity = Activity<BaroLiveAttributes>.activities.first(where: { $0.id == id }) else {
            activeID = nil
            isActive = false
            stateObserverTask?.cancel()
            stateObserverTask = nil
            return
        }
        if activity.activityState == .dismissed || activity.activityState == .ended {
            activeID = nil
            isActive = false
            stateObserverTask?.cancel()
            stateObserverTask = nil
            return
        }

        let nowUptime = ProcessInfo.processInfo.systemUptime
        if !force && (nowUptime - lastUpdateUptime) < 1.5 {
            return
        }
        lastUpdateUptime = nowUptime

        let state = makeContentState(snapshot: snapshot, health: health, mode: mode)
        let content = ActivityContent(state: state, staleDate: Date().addingTimeInterval(60))
        updateTask?.cancel()
        updateTask = Task {
            await Self.updateActivity(id: id, content: content)
        }
    }

    public func stop() {
        let targetIDs = Set(Activity<BaroLiveAttributes>.activities.map(\.id))
        activeID = nil
        isActive = false
        lastErrorMessage = nil
        updateTask?.cancel()
        updateTask = nil
        stateObserverTask?.cancel()
        stateObserverTask = nil
        guard !targetIDs.isEmpty else { return }
        enqueueOperation {
            await Self.endActivities(matchingIDs: targetIDs)
        }
    }

    private func enqueueOperation(_ work: @escaping @Sendable () async -> Void) {
        let prior = operationTask
        operationTask = Task {
            await prior?.value
            await work()
        }
    }

    private func observeActivityState(id: String) {
        stateObserverTask?.cancel()
        stateObserverTask = Task { [weak self] in
            let didEnd = await Self.watchActivityEnded(id: id)
            guard didEnd, !Task.isCancelled, let self, self.activeID == id else { return }
            self.activeID = nil
            self.isActive = false
            self.stateObserverTask = nil
        }
    }

    nonisolated private static func watchActivityEnded(id: String) async -> Bool {
        guard let activity = Activity<BaroLiveAttributes>.activities.first(where: { $0.id == id }) else {
            return false
        }
        for await state in activity.activityStateUpdates {
            if Task.isCancelled { return false }
            if state == .dismissed || state == .ended {
                return true
            }
        }
        return false
    }

    nonisolated private static func updateActivity(
        id: String,
        content: ActivityContent<BaroLiveAttributes.ContentState>
    ) async {
        guard !Task.isCancelled else { return }
        for activity in Activity<BaroLiveAttributes>.activities where activity.id == id {
            guard !Task.isCancelled else { return }
            await activity.update(content)
        }
    }

    nonisolated private static func endOtherActivities(keepingID: String) async {
        for activity in Activity<BaroLiveAttributes>.activities where activity.id != keepingID {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
    }

    nonisolated private static func endActivities(matchingIDs ids: Set<String>) async {
        for activity in Activity<BaroLiveAttributes>.activities where ids.contains(activity.id) {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
    }

    private func makeContentState(
        snapshot: MobileSystemSnapshot,
        health: MobileHealthSummary,
        mode: BaroLiveDisplayMode
    ) -> BaroLiveAttributes.ContentState {
        let batteryPct = snapshot.batteryThermal.batteryState == .unknown
            ? -1
            : Int(snapshot.batteryThermal.batteryPercent.rounded())
        return BaroLiveAttributes.ContentState(
            downloadRateText: MobileByteFormatter.compactRate(snapshot.network.downloadBytesPerSec),
            uploadRateText: MobileByteFormatter.compactRate(snapshot.network.uploadBytesPerSec),
            cpuPercent: Int(snapshot.cpu.totalUsagePercent.rounded()),
            memoryPercent: Int(snapshot.memory.usedPercent.rounded()),
            thermalLevelRaw: snapshot.batteryThermal.thermalLevel.rawValue,
            batteryPercent: batteryPct,
            isSimulatorBattery: snapshot.batteryThermal.batteryState == .simulator,
            healthLevelRaw: health.level.rawValue,
            displayMode: mode,
            updatedAt: snapshot.timestamp == .distantPast ? Date() : snapshot.timestamp
        )
    }
}
