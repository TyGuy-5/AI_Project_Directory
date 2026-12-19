import SwiftUI

@main
struct iPhoneSensorHubApp: App {
    @StateObject private var environment = AppEnvironment()

    var body: some Scene {
        WindowGroup {
            DashboardView(environment: environment)
                .preferredColorScheme(.light)
        }
    }
}
