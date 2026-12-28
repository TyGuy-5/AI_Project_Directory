import SwiftUI
import RoomPlan
import UIKit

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
                scanner: scanner,
                onStartNewScan: {
                    scanner.resetSession(clearSavedDraft: true, restartCamera: false)
                    route = .scanning
                },
                onResumeDraft: {
                    if scanner.resumeSavedDraft() {
                        route = .scanning
                    }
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
                texturesFolderURL: store.texturesFolderURL(for: meta.id),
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
    @ObservedObject var scanner: HouseScanner
    let onStartNewScan: () -> Void
    let onResumeDraft: () -> Void
    let onOpenHouse: (HouseMetadata) -> Void

    @State private var renamingHouse: HouseMetadata?
    @State private var renameText = ""
    @State private var sharingURL: URL?

    var body: some View {
        NavigationStack {
            List {
                if scanner.hasSavedDraft && RoomCaptureSession.isSupported {
                    Section {
                        HStack(spacing: 12) {
                            Image(systemName: "arrow.clockwise.circle.fill")
                                .font(.title2)
                                .foregroundStyle(.orange)
                            VStack(alignment: .leading, spacing: 2) {
                                Text("Unfinished Scan Draft")
                                    .font(.headline)
                                Text("\(scanner.savedDraftRoomCount) \(scanner.savedDraftRoomCount == 1 ? "room" : "rooms") saved on disk")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Button("Resume", action: onResumeDraft)
                                .buttonStyle(.borderedProminent)
                                .tint(.orange)
                        }
                        .padding(.vertical, 4)
                        .swipeActions(edge: .trailing) {
                            Button(role: .destructive) {
                                scanner.discardSavedDraft()
                            } label: {
                                Label("Discard", systemImage: "trash")
                            }
                        }
                    }
                }

                if store.houses.isEmpty {
                    Section {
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
                    }
                } else {
                    Section("Saved Walkthroughs") {
                        ForEach(store.houses) { house in
                            Button {
                                onOpenHouse(house)
                            } label: {
                                HStack(spacing: 12) {
                                    FloorplanThumbView(url: store.thumbnailURL(for: house.id))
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
            .onAppear {
                scanner.refreshDraftStatus()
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

private struct FloorplanThumbView: View {
    let url: URL
    @State private var image: UIImage?

    var body: some View {
        Group {
            if let image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
            } else {
                ZStack {
                    Color.secondary.opacity(0.15)
                    Image(systemName: "house")
                        .foregroundStyle(.secondary)
                }
            }
        }
        .frame(width: 56, height: 56)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .task(id: url) {
            let loaded = await Task.detached(priority: .utility) {
                UIImage(contentsOfFile: url.path)
            }.value
            self.image = loaded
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
    @State private var confirmCancel = false
    @State private var confirmReset = false
    @State private var renamingRoom: ScannedRoomEntry?
    @State private var roomRenameInput = ""

    var body: some View {
        ZStack {
            if !scanner.cameraAuthorized {
                VStack(spacing: 16) {
                    Image(systemName: "camera.fill")
                        .font(.largeTitle)
                        .foregroundStyle(.secondary)
                    Text("Camera Access Required")
                        .font(.headline)
                    Text("Enable Camera access in Settings to scan rooms with LiDAR.")
                        .font(.subheadline)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                    HStack(spacing: 12) {
                        Button("Back", action: onCancel)
                            .buttonStyle(.bordered)
                        Button("Open Settings") {
                            if let url = URL(string: UIApplication.openSettingsURLString) {
                                UIApplication.shared.open(url)
                            }
                        }
                        .buttonStyle(.borderedProminent)
                    }
                }
                .padding()
            } else {
                CaptureContainer(view: scanner.captureView)
                    .ignoresSafeArea()

                VStack(spacing: 12) {
                    topHUD

                    if let warning = scanner.warning {
                        HStack(spacing: 10) {
                            Text(warning)
                                .font(.caption.weight(.medium))
                                .foregroundStyle(.white)
                            if scanner.canRelocalize && !scanner.isScanning {
                                Button("Relocalize") {
                                    scanner.relocalizeFromCheckpoint()
                                }
                                .font(.caption.weight(.bold))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 4)
                                .background(.white.opacity(0.22), in: Capsule())
                                .foregroundStyle(.white)
                            }
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(.red.opacity(0.85), in: RoundedRectangle(cornerRadius: 10))
                    } else if let hint = scanner.coachingHint {
                        Label(hint, systemImage: "lightbulb.fill")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(.white)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 7)
                            .background(.orange.opacity(0.85), in: Capsule())
                    }

                    Spacer()
                    bottomHUD
                }
                .padding()

                if let pendingAction = scanner.pendingQualityCheckAction {
                    ScanQualityCheckOverlay(
                        quality: scanner.roomQuality,
                        actionTitle: pendingAction == .startNextRoom ? "Save & Next Room Anyway" : "Finish Room Anyway",
                        onKeepScanning: {
                            scanner.dismissQualityCheck()
                        },
                        onSaveAnyway: {
                            scanner.requestFinishRoom(then: pendingAction, force: true)
                        }
                    )
                }

                if scanner.isBuildingHouse {
                    buildingOverlay
                }
            }
        }
        .task {
            await scanner.checkCameraPermission()
            scanner.onReadyToPromptBuild = {
                houseNameInput = ""
                showNamePrompt = true
            }
            if scanner.cameraAuthorized {
                scanner.prepareCamera(resetTracking: scanner.scannedRooms.isEmpty)
            }
        }
        .onAppear {
            UIApplication.shared.isIdleTimerDisabled = true
        }
        .onDisappear {
            UIApplication.shared.isIdleTimerDisabled = false
            scanner.onReadyToPromptBuild = nil
        }
        .confirmationDialog(
            "Leave Scanning?",
            isPresented: $confirmCancel,
            titleVisibility: .visible
        ) {
            Button("Save Draft & Exit") {
                onCancel()
            }
            Button("Discard Scan", role: .destructive) {
                scanner.resetSession(clearSavedDraft: true, restartCamera: false)
                onCancel()
            }
            Button("Keep Scanning", role: .cancel) {}
        } message: {
            Text("You have \(scanner.scannedRooms.count) scanned \(scanner.scannedRooms.count == 1 ? "room" : "rooms"). Your draft is saved on disk if you want to resume later.")
        }
        .confirmationDialog(
            "Reset Current Scan?",
            isPresented: $confirmReset,
            titleVisibility: .visible
        ) {
            Button("Reset All Rooms", role: .destructive) {
                scanner.resetSession(clearSavedDraft: true, restartCamera: true)
            }
            Button("Cancel", role: .cancel) {}
        }
        .alert("Rename Room", isPresented: Binding(
            get: { renamingRoom != nil },
            set: { if !$0 { renamingRoom = nil } }
        )) {
            TextField("Room name", text: $roomRenameInput)
            Button("Save") {
                if let room = renamingRoom {
                    scanner.renameRoom(id: room.id, to: roomRenameInput)
                }
                renamingRoom = nil
            }
            Button("Cancel", role: .cancel) {
                renamingRoom = nil
            }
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
            HStack(alignment: .top) {
                HStack(spacing: 8) {
                    Button("Cancel") {
                        if scanner.scannedRooms.isEmpty && !scanner.isScanning {
                            onCancel()
                        } else {
                            confirmCancel = true
                        }
                    }
                    .font(.subheadline.weight(.semibold))
                    .padding(.horizontal, 12)
                    .padding(.vertical, 7)
                    .background(.ultraThinMaterial, in: Capsule())
                    .disabled(scanner.isBuildingHouse)

                    TrackingBadge(health: scanner.trackingHealth)

                    if !scanner.scannedRooms.isEmpty && !scanner.isScanning {
                        Button("Reset") {
                            confirmReset = true
                        }
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 7)
                        .background(.ultraThinMaterial, in: Capsule())
                        .foregroundStyle(.red)
                    }
                }

                Spacer()

                HStack(spacing: 8) {
                    if scanner.isScanning {
                        ScanCoverageRing(quality: scanner.roomQuality)
                            .frame(width: 78, height: 78)
                            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .strokeBorder(scanner.roomQuality.isReady ? .green.opacity(0.85) : .white.opacity(0.22), lineWidth: 1.5)
                            )
                    }

                    if !scanner.allPreviewWallSegments.isEmpty || scanner.liveTrail.count > 1 {
                        FloorplanCanvas(
                            wallSegments: scanner.allPreviewWallSegments,
                            waypoints: [],
                            playerPosition: scanner.liveCameraPosition,
                            playerYaw: scanner.liveCameraYaw,
                            trail: scanner.liveTrail,
                            showLabels: false
                        )
                        .frame(width: 78, height: 78)
                        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: 14, style: .continuous)
                                .strokeBorder(.white.opacity(0.22), lineWidth: 1)
                        )
                    }
                }
            }

            if !scanner.scannedRooms.isEmpty || scanner.processingRoomCount > 0 {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(Array(scanner.scannedRooms.enumerated()), id: \.element.id) { idx, entry in
                            HStack(spacing: 5) {
                                Button {
                                    renamingRoom = entry
                                    roomRenameInput = entry.displayName
                                } label: {
                                    Label("\(idx + 1). \(entry.displayName)", systemImage: "checkmark.circle.fill")
                                        .font(.caption.weight(.medium))
                                }
                                .buttonStyle(.plain)

                                if !scanner.isScanning && !scanner.isBusyFinalizing {
                                    Button {
                                        scanner.deleteRoom(id: entry.id)
                                    } label: {
                                        Image(systemName: "xmark.circle.fill")
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(.ultraThinMaterial, in: Capsule())
                        }

                        if scanner.processingRoomCount > 0 {
                            HStack(spacing: 6) {
                                ProgressView()
                                    .scaleEffect(0.75)
                                Text("Saving room…")
                                    .font(.caption.weight(.medium))
                            }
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
            if scanner.isScanning {
                let q = scanner.roomQuality
                VStack(spacing: 5) {
                    HStack(spacing: 10) {
                        Label(
                            q.isReady ? "Room Ready" : (q.needsHoldPrompt ? "Hold Still" : "\(Int((q.score * 100).rounded()))% Scanned"),
                            systemImage: q.isReady ? "checkmark.seal.fill" : (q.isHoldingStill ? "hand.raised.slash.fill" : "figure.walk")
                        )
                        .font(.caption.weight(.bold))
                        .foregroundStyle(q.isReady ? .green : (q.needsHoldPrompt ? .orange : .primary))

                        Text("•")
                            .foregroundStyle(.secondary)

                        Text("\(q.sharpFrames)/\(RoomScanQuality.requiredSharpFrames) sharp")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(q.sharpFrames >= RoomScanQuality.requiredSharpFrames ? .green : .primary)

                        Text("•")
                            .foregroundStyle(.secondary)

                        Text(String(format: "%.0fs/%.0fs still", q.steadyDwellSeconds, RoomScanQuality.requiredSteadySeconds))
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(q.steadyDwellSeconds >= RoomScanQuality.requiredSteadySeconds ? .green : .primary)
                    }

                    HStack(spacing: 10) {
                        MiniCheckLabel(title: "Walls \(q.greenSectorCount)/\(RoomScanQuality.sectorCount)", met: q.greenSectorCount >= RoomScanQuality.requiredGreenSectors)
                        MiniCheckLabel(title: "Floor", met: q.hasFloorView)
                        MiniCheckLabel(title: "Upper", met: q.hasCeilingOrUpperView)
                        if !scanner.liveSharpnessOK {
                            Label("Blurry", systemImage: "camera.metering.unknown")
                                .font(.caption2.weight(.semibold))
                                .foregroundStyle(.orange)
                        }
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 16, style: .continuous))
            } else {
                HStack(spacing: 8) {
                    Text(scanner.status)
                        .font(.subheadline.weight(.medium))
                        .multilineTextAlignment(.center)
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .background(.ultraThinMaterial, in: Capsule())
            }

            HStack(spacing: 10) {
                if scanner.isScanning {
                    Button {
                        scanner.requestFinishRoom(then: .idle)
                    } label: {
                        Image(systemName: "pause.fill")
                            .font(.subheadline.weight(.semibold))
                    }
                    .buttonStyle(.bordered)
                    .controlSize(.large)
                    .accessibilityLabel("Pause after room")

                    Button {
                        scanner.requestFinishRoom(then: .startNextRoom)
                    } label: {
                        Label(
                            scanner.roomQuality.isReady ? "Next Room →" : "Next Room",
                            systemImage: scanner.roomQuality.isReady ? "checkmark.circle.fill" : "arrow.right.circle.fill"
                        )
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(scanner.roomQuality.isReady ? .green : .orange)
                    .controlSize(.large)

                    Button {
                        scanner.requestFinishRoom(then: .promptBuild)
                    } label: {
                        Label("Finish", systemImage: "cube.transparent")
                            .font(.subheadline.weight(.semibold))
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.indigo)
                    .controlSize(.large)
                } else if scanner.isAwaitingCaptureStop || (scanner.processingRoomCount > 0 && scanner.scannedRooms.isEmpty) {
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
                        .disabled(scanner.isBusyFinalizing)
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

private struct MiniCheckLabel: View {
    let title: String
    let met: Bool

    var body: some View {
        HStack(spacing: 3) {
            Image(systemName: met ? "checkmark.circle.fill" : "circle")
                .font(.system(size: 10))
                .foregroundStyle(met ? .green : .secondary)
            Text(title)
                .font(.caption2.weight(.medium))
                .foregroundStyle(met ? .primary : .secondary)
        }
    }
}

/// 8-sector 360° live coverage radar showing which directions still need slower/steadier scanning.
private struct ScanCoverageRing: View {
    let quality: RoomScanQuality

    var body: some View {
        ZStack {
            Canvas { context, size in
                let center = CGPoint(x: size.width * 0.5, y: size.height * 0.5)
                let radius = min(size.width, size.height) * 0.37
                let count = quality.sectors.count
                let sliceDeg = 360.0 / Double(count)
                let gapDeg = 8.0

                for i in 0..<count {
                    let sector = quality.sectors[i]
                    let startDeg = -90.0 + Double(i) * sliceDeg - sliceDeg * 0.5 + gapDeg * 0.5
                    let endDeg = startDeg + sliceDeg - gapDeg

                    var arc = Path()
                    arc.addArc(
                        center: center,
                        radius: radius,
                        startAngle: .degrees(startDeg),
                        endAngle: .degrees(endDeg),
                        clockwise: false
                    )

                    let color: Color
                    switch sector.level {
                    case 2: color = .green
                    case 1: color = .yellow
                    default: color = .red.opacity(0.45)
                    }
                    let isActive = (quality.activeSectorIndex == i)
                    context.stroke(
                        arc,
                        with: .color(color),
                        style: StrokeStyle(lineWidth: isActive ? 7.5 : 5.5, lineCap: .round)
                    )

                    if isActive {
                        let midRad = (startDeg + endDeg) * 0.5 * .pi / 180.0
                        let dot = CGPoint(
                            x: center.x + CGFloat(cos(midRad)) * (radius + 6.5),
                            y: center.y + CGFloat(sin(midRad)) * (radius + 6.5)
                        )
                        context.fill(
                            Path(ellipseIn: CGRect(x: dot.x - 2.2, y: dot.y - 2.2, width: 4.4, height: 4.4)),
                            with: .color(.white)
                        )
                    }
                }
            }

            VStack(spacing: 0) {
                Text(quality.isReady ? "OK" : "\(Int((quality.score * 100).rounded()))%")
                    .font(.system(size: 13, weight: .bold, design: .rounded))
                    .foregroundStyle(quality.isReady ? .green : .white)
                Text(quality.isReady ? "ready" : "scan")
                    .font(.system(size: 9, weight: .medium))
                    .foregroundStyle(.secondary)
            }
        }
    }
}

/// Pre-save quality gate shown when the user tries to leave a room with gaps, low dwell, or blur.
private struct ScanQualityCheckOverlay: View {
    let quality: RoomScanQuality
    let actionTitle: String
    let onKeepScanning: () -> Void
    let onSaveAnyway: () -> Void

    var body: some View {
        ZStack {
            Color.black.opacity(0.55).ignoresSafeArea()
            VStack(alignment: .leading, spacing: 14) {
                HStack(spacing: 10) {
                    Image(systemName: "exclamationmark.triangle.fill")
                        .font(.title2)
                        .foregroundStyle(.orange)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Scan Quality Check")
                            .font(.headline)
                        Text("Score: \(Int((quality.score * 100).rounded()))% — more coverage prevents smeared walls")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                VStack(alignment: .leading, spacing: 7) {
                    ForEach(quality.issues, id: \.self) { issue in
                        HStack(alignment: .top, spacing: 8) {
                            Image(systemName: "circle.fill")
                                .font(.system(size: 6))
                                .foregroundStyle(.orange)
                                .padding(.top, 5)
                            Text(issue)
                                .font(.subheadline)
                        }
                    }
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(Color.secondary.opacity(0.14), in: RoundedRectangle(cornerRadius: 12))

                HStack(spacing: 10) {
                    Button(action: onSaveAnyway) {
                        Text(actionTitle)
                            .font(.subheadline.weight(.medium))
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)

                    Button(action: onKeepScanning) {
                        Text("Keep Scanning")
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(.green)
                }
            }
            .padding(20)
            .frame(maxWidth: 380)
            .background(.regularMaterial, in: RoundedRectangle(cornerRadius: 20, style: .continuous))
            .shadow(radius: 20)
            .padding()
        }
    }
}
