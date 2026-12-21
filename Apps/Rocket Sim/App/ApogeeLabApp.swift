import SwiftUI
import SwiftData

@main
struct ApogeeLabApp: App {
    @State private var appState = AppState()

    var body: some Scene {
        WindowGroup {
            RootView()
                .environment(appState)
        }
        .modelContainer(for: [
            SavedDesignRecord.self,
            FlightHistoryRecord.self,
            MissionProgressRecord.self
        ])
    }
}