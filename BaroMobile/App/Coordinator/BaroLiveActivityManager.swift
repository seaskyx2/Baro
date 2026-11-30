import ActivityKit
import Foundation

@MainActor
public final class BaroLiveActivityManager: ObservableObject {
    @Published public private(set) var isActive: Bool = false
    @Published public private(set) var lastErrorMessage: String?

    private var activeID: String?

    public init() {
        syncExistingActivities()
    }

    public var areActivitiesEnabled: Bool {
        ActivityAuthorizationInfo().areActivitiesEnabled
    }

    public func syncExistingActivities() {
        if let active = Activity<BaroLiveAttributes>.activities.first(where: { $0.activityState == .active }) {
            activeID = active.id
            isActive = true
        } else {
            activeID = nil
            isActive = false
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
           let existing = Activity<BaroLiveAttributes>.activities.first(where: { $0.id == id && $0.activityState == .active }) {
            _ = existing
            isActive = true
            Task {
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
            Task {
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
        mode: BaroLiveDisplayMode
    ) {
        guard let id = activeID else {
            if isActive { isActive = false }
            return
        }
        guard let activity = Activity<BaroLiveAttributes>.activities.first(where: { $0.id == id }) else {
            activeID = nil
            isActive = false
            return
        }
        if activity.activityState == .dismissed || activity.activityState == .ended {
            activeID = nil
            isActive = false
            return
        }

        let state = makeContentState(snapshot: snapshot, health: health, mode: mode)
        let content = ActivityContent(state: state, staleDate: Date().addingTimeInterval(60))
        Task {
            await Self.updateActivity(id: id, content: content)
        }
    }

    public func stop() {
        activeID = nil
        isActive = false
        lastErrorMessage = nil
        Task {
            await Self.endAllActivities()
        }
    }

    nonisolated private static func updateActivity(
        id: String,
        content: ActivityContent<BaroLiveAttributes.ContentState>
    ) async {
        for activity in Activity<BaroLiveAttributes>.activities where activity.id == id {
            await activity.update(content)
        }
    }

    nonisolated private static func endOtherActivities(keepingID: String) async {
        for activity in Activity<BaroLiveAttributes>.activities where activity.id != keepingID {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
    }

    nonisolated private static func endAllActivities() async {
        for activity in Activity<BaroLiveAttributes>.activities {
            await activity.end(nil, dismissalPolicy: .immediate)
        }
    }

    private func makeContentState(
        snapshot: MobileSystemSnapshot,
        health: MobileHealthSummary,
        mode: BaroLiveDisplayMode
    ) -> BaroLiveAttributes.ContentState {
        BaroLiveAttributes.ContentState(
            downloadRateText: MobileByteFormatter.compactRate(snapshot.network.downloadBytesPerSec),
            uploadRateText: MobileByteFormatter.compactRate(snapshot.network.uploadBytesPerSec),
            cpuPercent: Int(snapshot.cpu.totalUsagePercent.rounded()),
            memoryPercent: Int(snapshot.memory.usedPercent.rounded()),
            thermalLevelRaw: snapshot.batteryThermal.thermalLevel.rawValue,
            batteryPercent: Int(snapshot.batteryThermal.batteryPercent.rounded()),
            isSimulatorBattery: snapshot.batteryThermal.batteryState == .simulator,
            healthLevelRaw: health.level.rawValue,
            displayMode: mode,
            updatedAt: snapshot.timestamp == .distantPast ? Date() : snapshot.timestamp
        )
    }
}
