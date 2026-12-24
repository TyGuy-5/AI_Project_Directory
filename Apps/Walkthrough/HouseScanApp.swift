import SwiftUI
import RoomPlan

@main
struct HouseScanApp: App {
    var body: some Scene {
        WindowGroup {
            RootView()
        }
    }
}

private enum AppRoute: Equatable {
    case library
    case scanning
    case walkthrough(HouseMetadata)

    static func == (lhs: AppRoute, rhs: AppRoute) -> Bool {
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

struct RootView: View {
    @StateObject private var store = HouseStore()
    @StateObject private var scanner = HouseScanner()
    @State private var route: AppRoute = .library

    var body: some View {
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

// MARK: - Saved Houses Library

struct HouseLibraryView: View {
    @ObservedObject var store: HouseStore
    let onStartNewScan: () -> Void
    let onOpenHouse: (HouseMetadata) -> Void

    @State private var renamingHouse: HouseMetadata?
    @State private var renameText = ""
    @State private var sharingURL: URL?

    var body: some View {
        NavigationStack {
            Group {
                if store.houses.isEmpty {
                    ContentUnavailableView {
                        Label("No House Scans Yet", systemImage: "house.and.flag")
                    } description: {
                        Text(RoomCaptureSession.isSupported
                             ? "Scan rooms one by one and walk through the merged 3D house."
                             : "A LiDAR-equipped iPhone or iPad is required to scan rooms.")
                    } actions: {
                        if RoomCaptureSession.isSupported {
                            Button("Start New Scan", action: onStartNewScan)
                                .buttonStyle(.borderedProminent)
                        }
                    }
                } else {
                    List {
                        ForEach(store.houses) { house in
                            Button {
                                onOpenHouse(house)
                            } label: {
                                HStack {
                                    VStack(alignment: .leading, spacing: 4) {
                                        Text(house.name)
                                            .font(.headline)
                                            .foregroundStyle(.primary)
                                        Text("\(house.roomCount) \(house.roomCount == 1 ? "room" : "rooms") • \(house.createdAt.formatted(date: .abbreviated, time: .shortened))")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    Image(systemName: "chevron.right")
                                        .font(.caption.weight(.semibold))
                                        .foregroundStyle(.tertiary)
                                }
                                .padding(.vertical, 4)
                            }
                            .swipeActions(edge: .trailing, allowsFullSwipe: false) {
                                Button(role: .destructive) {
                                    store.delete(house)
                                } label: {
                                    Label("Delete", systemImage: "trash")
                                }

                                Button {
                                    renamingHouse = house
                                    renameText = house.name
                                } label: {
                                    Label("Rename", systemImage: "pencil")
                                }
                                .tint(.orange)
                            }
                            .contextMenu {
                                Button {
                                    onOpenHouse(house)
                                } label: {
                                    Label("Open Walkthrough", systemImage: "figure.walk")
                                }

                                let usdz = store.usdzURL(for: house.id)
                                if FileManager.default.fileExists(atPath: usdz.path) {
                                    Button {
                                        sharingURL = usdz
                                    } label: {
                                        Label("Share USDZ", systemImage: "square.and.arrow.up")
                                    }
                                }

                                Button {
                                    renamingHouse = house
                                    renameText = house.name
                                } label: {
                                    Label("Rename", systemImage: "pencil")
                                }

                                Button(role: .destructive) {
                                    store.delete(house)
                                } label: {
                                    Label("Delete", systemImage: "trash")
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle("House Walkthroughs")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button(action: onStartNewScan) {
                        Label("New Scan", systemImage: "plus")
                    }
                    .disabled(!RoomCaptureSession.isSupported)
                }
            }
            .alert("Rename House", isPresented: Binding(
                get: { renamingHouse != nil },
                set: { if !$0 { renamingHouse = nil } }
            )) {
                TextField("House name", text: $renameText)
                Button("Save") {
                    if let target = renamingHouse {
                        store.rename(id: target.id, to: renameText)
                    }
                    renamingHouse = nil
                }
                Button("Cancel", role: .cancel) {
                    renamingHouse = nil
                }
            }
            .sheet(isPresented: Binding(
                get: { sharingURL != nil },
                set: { if !$0 { sharingURL = nil } }
            )) {
                if let url = sharingURL {
                    ShareSheet(items: [url])
                }
            }
        }
    }
}

// MARK: - Scanning HUD

struct ScanFlowView: View {
    @ObservedObject var scanner: HouseScanner
    @ObservedObject var store: HouseStore
    let onCancel: () -> Void
    let onFinishedBuild: (HouseMetadata) -> Void

    @State private var showNamePrompt = false
    @State private var houseNameInput = ""

    var body: some View {
        ZStack {
            CaptureContainer(view: scanner.captureView)
                .ignoresSafeArea()

            VStack(spacing: 12) {
                topHUD
                if let warning = scanner.warning {
                    Text(warning)
                        .font(.caption.weight(.medium))
                        .foregroundStyle(.white)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(.red.opacity(0.85), in: RoundedRectangle(cornerRadius: 10))
                }
                Spacer()
                bottomHUD
            }
            .padding()

            if scanner.isBuildingHouse {
                buildingOverlay
            }
        }
        .onAppear {
            scanner.prepareCamera(resetTracking: false)
        }
        .alert("Name This House", isPresented: $showNamePrompt) {
            TextField("e.g. Main Floor", text: $houseNameInput)
            Button("Build Walkthrough") {
                let name = houseNameInput
                Task {
                    if let meta = await scanner.buildHouse(name: name, store: store) {
                        onFinishedBuild(meta)
                    }
                }
            }
            Button("Cancel", role: .cancel) {}
        } message: {
            Text("Combines \(scanner.scannedRooms.count) scanned \(scanner.scannedRooms.count == 1 ? "room" : "rooms") into a textured 3D walkthrough.")
        }
    }

    private var topHUD: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Button("Cancel", action: onCancel)
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(.ultraThinMaterial, in: Capsule())
                    .disabled(scanner.isBuildingHouse)

                Spacer()

                TrackingBadge(health: scanner.trackingHealth)

                Spacer()

                if !scanner.scannedRooms.isEmpty && !scanner.isScanning {
                    Button("Reset") {
                        scanner.resetSession()
                    }
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(.ultraThinMaterial, in: Capsule())
                    .foregroundStyle(.red)
                }
            }

            if !scanner.scannedRooms.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(Array(scanner.scannedRooms.enumerated()), id: \.element.id) { idx, entry in
                            Label("\(idx + 1). \(entry.displayName)", systemImage: "checkmark.circle.fill")
                                .font(.caption.weight(.medium))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(.ultraThinMaterial, in: Capsule())
                        }
                    }
                }
            }
        }
    }

    private var bottomHUD: some View {
        VStack(spacing: 10) {
            HStack(spacing: 8) {
                Text(scanner.status)
                    .font(.subheadline.weight(.medium))
                    .multilineTextAlignment(.center)
                if scanner.isScanning {
                    Text("• \(scanner.liveFrameCount) frames")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 9)
            .background(.ultraThinMaterial, in: Capsule())

            HStack(spacing: 12) {
                if scanner.isScanning {
                    Button {
                        scanner.finishRoom()
                    } label: {
                        Label("Finish Room", systemImage: "checkmark")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.green)
                    .controlSize(.large)
                } else if scanner.isFinalizingRoom {
                    ProgressView("Processing room…")
                        .padding(.horizontal, 16)
                        .padding(.vertical, 10)
                        .background(.ultraThinMaterial, in: Capsule())
                } else {
                    if !scanner.scannedRooms.isEmpty {
                        Button {
                            scanner.undoLastRoom()
                        } label: {
                            Image(systemName: "arrow.uturn.backward")
                                .font(.headline)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.large)
                    }

                    Button {
                        scanner.startRoom()
                    } label: {
                        Label(
                            scanner.scannedRooms.isEmpty ? "Start Room" : "Scan Next Room",
                            systemImage: "camera.viewfinder"
                        )
                        .font(.headline)
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)

                    if !scanner.scannedRooms.isEmpty {
                        Button {
                            houseNameInput = ""
                            showNamePrompt = true
                        } label: {
                            Label("Build (\(scanner.scannedRooms.count))", systemImage: "cube.transparent")
                                .font(.headline)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(.indigo)
                        .controlSize(.large)
                    }
                }
            }
        }
    }

    private var buildingOverlay: some View {
        ZStack {
            Color.black.opacity(0.65).ignoresSafeArea()
            VStack(spacing: 14) {
                ProgressView(value: scanner.buildProgress)
                    .progressViewStyle(.linear)
                    .frame(width: 240)
                Text(scanner.buildStage)
                    .font(.headline)
                    .foregroundStyle(.white)
                Text("\(Int((scanner.buildProgress * 100).rounded()))%")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.white.opacity(0.8))
            }
            .padding(24)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
    }
}

private struct TrackingBadge: View {
    let health: TrackingHealth

    private var color: Color {
        switch health {
        case .good: return .green
        case .limited: return .yellow
        case .lost: return .red
        }
    }

    var body: some View {
        HStack(spacing: 6) {
            Circle()
                .fill(color)
                .frame(width: 8, height: 8)
            Text(health.label)
                .font(.caption.weight(.semibold))
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(.ultraThinMaterial, in: Capsule())
    }
}

struct CaptureContainer: UIViewRepresentable {
    let view: RoomCaptureView
    func makeUIView(context: Context) -> RoomCaptureView { view }
    func updateUIView(_ uiView: RoomCaptureView, context: Context) {}
}
