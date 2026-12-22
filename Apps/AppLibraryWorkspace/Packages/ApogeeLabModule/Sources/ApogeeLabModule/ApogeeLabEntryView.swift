import SwiftUI
import SwiftData

public struct ApogeeLabEntryView: View {
    @State private var appState = AppState()

    public init() {}

    public var body: some View {
        RootView()
            .environment(appState)
            .modelContainer(for: [
                SavedDesignRecord.self,
                FlightHistoryRecord.self,
                MissionProgressRecord.self
            ])
    }
}
