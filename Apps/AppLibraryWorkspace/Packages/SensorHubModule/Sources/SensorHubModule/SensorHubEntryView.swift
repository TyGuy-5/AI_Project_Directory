import SwiftUI

public struct SensorHubEntryView: View {
    @StateObject private var environment = AppEnvironment()

    public init() {}

    public var body: some View {
        DashboardView(environment: environment)
            .preferredColorScheme(.light)
            .onDisappear {
                // Pause all active hardware leases so returning to the App Library
                // frees camera, audio, location, and motion hubs for other apps.
                if !environment.lifecycle.isAllPaused {
                    environment.lifecycle.toggleMasterPause()
                }
            }
    }
}
