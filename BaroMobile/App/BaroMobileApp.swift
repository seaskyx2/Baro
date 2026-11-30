import SwiftUI

@main
struct BaroMobileApp: App {
    @Environment(\.scenePhase) private var scenePhase
    @StateObject private var settings: MobileSettings
    @StateObject private var coordinator: MobileSamplingCoordinator

    init() {
        let sharedSettings = MobileSettings()
        _settings = StateObject(wrappedValue: sharedSettings)
        _coordinator = StateObject(wrappedValue: MobileSamplingCoordinator(settings: sharedSettings))
    }

    var body: some Scene {
        WindowGroup {
            BaroMobileRootView(coordinator: coordinator, settings: settings)
                .onAppear {
                    coordinator.start()
                }
                .onChange(of: scenePhase) { _, newPhase in
                    coordinator.handleScenePhase(newPhase)
                }
        }
    }
}
