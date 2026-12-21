import SwiftUI
import SwiftData

struct RootView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext

    var body: some View {
        @Bindable var state = appState

        TabView(selection: $state.selectedTab) {
            BuildView()
                .tabItem { Label(AppTab.build.rawValue, systemImage: AppTab.build.systemImage) }
                .tag(AppTab.build)

            PadView()
                .tabItem { Label(AppTab.launch.rawValue, systemImage: AppTab.launch.systemImage) }
                .tag(AppTab.launch)

            ReportView()
                .tabItem { Label(AppTab.report.rawValue, systemImage: AppTab.report.systemImage) }
                .tag(AppTab.report)

            MissionListView()
                .tabItem { Label(AppTab.missions.rawValue, systemImage: AppTab.missions.systemImage) }
                .tag(AppTab.missions)
        }
        .tint(BlueprintTheme.accentCyan)
        .preferredColorScheme(.dark)
        .task {
            appState.seedInitialDesignsIfNeeded(context: modelContext)
        }
    }
}