import SwiftUI
import RoomPlan

public struct WalkthroughEntryView: View {
    @StateObject private var store = HouseStore()
    @StateObject private var scanner = HouseScanner()
    @State private var route: WalkAppRoute = .library

    public init() {}

    public var body: some View {
        switch route {
        case .library:
            HouseLibraryView(
                store: store,
                onStartNewScan: {
                    scanner.resetSession()
                    route = .scanning
                },
                onOpenHouse: { meta in
                    route = .walkthrough(meta)
                }
            )

        case .scanning:
            ScanFlowView(
                scanner: scanner,
                store: store,
                onCancel: {
                    scanner.pauseCamera()
                    route = .library
                },
                onFinishedBuild: { meta in
                    route = .walkthrough(meta)
                }
            )

        case .walkthrough(let meta):
            WalkthroughView(
                metadata: meta,
                sceneURL: store.sceneURL(for: meta.id),
                usdzURL: store.usdzURL(for: meta.id),
                onClose: {
                    route = .library
                }
            )
        }
    }
}

private enum WalkAppRoute: Equatable {
    case library
    case scanning
    case walkthrough(HouseMetadata)

    static func == (lhs: WalkAppRoute, rhs: WalkAppRoute) -> Bool {
        switch (lhs, rhs) {
        case (.library, .library), (.scanning, .scanning):
            return true
        case (.walkthrough(let a), .walkthrough(let b)):
            return a.id == b.id
        default:
            return false
        }
    }
}
