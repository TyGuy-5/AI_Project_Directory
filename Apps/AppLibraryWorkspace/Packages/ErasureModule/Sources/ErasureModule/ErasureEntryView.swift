import SwiftUI

public struct ErasureEntryView: View {
    @StateObject private var store = Store()

    public init() {}

    public var body: some View {
        TabView {
            Dashboard().tabItem { Label("Dashboard", systemImage: "square.grid.3x3.fill") }
            RequestList().tabItem { Label("Requests", systemImage: "tray.full") }
            Settings().tabItem { Label("You", systemImage: "person") }
        }
        .environmentObject(store)
        .tint(.indigo)
    }
}
