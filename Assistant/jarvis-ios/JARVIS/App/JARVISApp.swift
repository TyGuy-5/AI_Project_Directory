import SwiftUI

@main
struct JARVISApp: App {
    @State private var engine = JarvisEngine()

    var body: some Scene {
        WindowGroup {
            ContentView(engine: engine)
                .preferredColorScheme(.dark)
        }
    }
}
