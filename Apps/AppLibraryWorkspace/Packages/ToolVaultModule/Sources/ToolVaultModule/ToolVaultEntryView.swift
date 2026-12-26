import SwiftUI
import SwiftData

public struct ToolVaultEntryView: View {
    public init() {}

    public var body: some View {
        ContentView()
            .modelContainer(for: [
                ToolItem.self,
                ToolFolder.self,
                ToolTag.self,
                MaintenanceEntry.self
            ])
    }
}
