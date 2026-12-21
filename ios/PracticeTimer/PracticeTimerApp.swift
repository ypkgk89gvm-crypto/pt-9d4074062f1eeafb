import SwiftUI

@main
struct PracticeTimerApp: App {
    @StateObject private var model = AppModel()
    @Environment(\.scenePhase) private var scenePhase

    var body: some Scene {
        WindowGroup {
            RootView()
                .environmentObject(model)
                .preferredColorScheme(.light)
        }
        .onChange(of: scenePhase) { _, phase in
            if phase == .active {
                model.session?.handleForeground()
                model.audio.handleForeground()
                model.logger.flushQueue()
            }
        }
    }
}
