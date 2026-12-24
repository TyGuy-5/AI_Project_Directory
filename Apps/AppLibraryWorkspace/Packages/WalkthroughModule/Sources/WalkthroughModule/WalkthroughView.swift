import SwiftUI
import SceneKit
import CoreMotion
import simd

struct WalkthroughView: View {
    let metadata: HouseMetadata
    let sceneURL: URL
    let texturesFolderURL: URL
    let usdzURL: URL?
    let onClose: () -> Void

    @StateObject private var controller: WalkthroughController
    @State private var showShareSheet = false
    @State private var showExpandedMap = false

    init(
        metadata: HouseMetadata,
        sceneURL: URL,
        texturesFolderURL: URL,
        usdzURL: URL?,
        onClose: @escaping () -> Void
    ) {
        self.metadata = metadata
        self.sceneURL = sceneURL
        self.texturesFolderURL = texturesFolderURL
        self.usdzURL = usdzURL
        self.onClose = onClose
        _controller = StateObject(
            wrappedValue: WalkthroughController(metadata: metadata)
        )
    }

    var body: some View {
        ZStack {
            if let scene = controller.scene {
                WalkSceneContainer(scene: scene, controller: controller)
                    .ignoresSafeArea()
            } else if controller.isLoading {
                Color.black.ignoresSafeArea()
                VStack(spacing: 12) {
                    ProgressView()
                        .tint(.white)
                        .scaleEffect(1.2)
                    Text("Loading \(metadata.name)…")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.white.opacity(0.85))
                }
            } else {
                Color.black.ignoresSafeArea()
                VStack(spacing: 12) {
                    Image(systemName: "exclamationmark.triangle")
                        .font(.largeTitle)
                        .foregroundStyle(.yellow)
                    Text("Could not load 3D walkthrough.")
                        .foregroundStyle(.white)
                    Button("Back", action: onClose)
                        .buttonStyle(.borderedProminent)
                }
            }

            // HUD Overlay
            VStack(spacing: 0) {
                topBar
                if !metadata.waypoints.isEmpty {
                    waypointStrip
                        .padding(.top, 8)
                }
                Spacer()
                bottomControls
            }
            .padding()
        }
        .task {
            await controller.loadScene(sceneURL: sceneURL, texturesFolderURL: texturesFolderURL)
        }
        .onDisappear {
            controller.stopLoop()
        }
        .sheet(isPresented: $showShareSheet) {
            if let usdzURL, FileManager.default.fileExists(atPath: usdzURL.path) {
                ShareSheet(items: [usdzURL])
            }
        }
        .sheet(isPresented: $showExpandedMap) {
            ExpandedFloorplanSheet(
                metadata: metadata,
                pose: controller.poseStore,
                onTeleport: { worldPos in
                    controller.teleport(to: worldPos)
                    showExpandedMap = false
                },
                onSelectWaypoint: { wp in
                    controller.jumpTo(waypoint: wp)
                    showExpandedMap = false
                }
            )
            .presentationDetents([.medium, .large])
        }
    }

    private var topBar: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    Button {
                        controller.stopLoop()
                        onClose()
                    } label: {
                        Label("Library", systemImage: "chevron.left")
                            .font(.subheadline.weight(.semibold))
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(.ultraThinMaterial, in: Capsule())
                    }

                    Button {
                        controller.toggleDollhouse()
                    } label: {
                        Label(
                            controller.isDollhouse ? "First-Person" : "Dollhouse",
                            systemImage: controller.isDollhouse ? "figure.walk" : "cube"
                        )
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(controller.isDollhouse ? Color.accentColor.opacity(0.85) : Color.black.opacity(0.45), in: Capsule())
                        .foregroundStyle(.white)
                    }

                    if let usdzURL, FileManager.default.fileExists(atPath: usdzURL.path) {
                        Button {
                            showShareSheet = true
                        } label: {
                            Image(systemName: "square.and.arrow.up")
                                .font(.subheadline.weight(.semibold))
                                .padding(9)
                                .background(.ultraThinMaterial, in: Circle())
                        }
                    }
                }

                // Layer, collision & gyro toggles
                HStack(spacing: 6) {
                    ToggleChip(title: "Furniture", systemImage: "sofa", isOn: $controller.showFurniture)
                    ToggleChip(title: "Ceiling", systemImage: "rectangle.topthird.inset.filled", isOn: $controller.showCeiling)
                    ToggleChip(title: "Ghost", systemImage: "figure.walk.motion", isOn: $controller.ghostMode)
                    if !controller.isDollhouse && controller.gyroAvailable {
                        ToggleChip(title: "Gyro", systemImage: "gyroscope", isOn: $controller.gyroEnabled)
                    }
                }

                if !controller.isDollhouse {
                    CurrentRoomBadge(metadata: metadata, pose: controller.poseStore)
                }
            }

            Spacer()

            // Live 2D Mini-Map (isolated observer so walking doesn't redraw the whole HUD)
            Button {
                showExpandedMap = true
            } label: {
                LiveMiniMapWidget(
                    metadata: metadata,
                    pose: controller.poseStore
                )
                .frame(width: 118, height: 118)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 14, style: .continuous)
                        .strokeBorder(.white.opacity(0.22), lineWidth: 1)
                )
                .overlay(alignment: .bottomTrailing) {
                    Image(systemName: "arrow.up.left.and.arrow.down.right")
                        .font(.system(size: 10, weight: .bold))
                        .foregroundStyle(.white.opacity(0.85))
                        .padding(5)
                }
            }
            .buttonStyle(.plain)
        }
    }

    private var waypointStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(metadata.waypoints) { wp in
                    Button {
                        controller.jumpTo(waypoint: wp)
                    } label: {
                        HStack(spacing: 4) {
                            Image(systemName: "mappin.circle.fill")
                                .font(.caption)
                                .foregroundStyle(.cyan)
                            Text(wp.name)
                                .font(.caption.weight(.medium))
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(.ultraThinMaterial, in: Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    private var bottomControls: some View {
        HStack(alignment: .bottom) {
            if !controller.isDollhouse {
                VirtualThumbstick { vec in
                    controller.stickInput = vec
                }
            }
            Spacer()
            Text(controller.isDollhouse
                 ? "Drag to orbit • Pinch to zoom"
                 : "Drag to look • Tap floor to walk • Tap map to jump")
                .font(.caption)
                .foregroundStyle(.white.opacity(0.85))
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(.black.opacity(0.45), in: Capsule())
        }
    }
}

// MARK: - Subviews

private struct CurrentRoomBadge: View {
    let metadata: HouseMetadata
    @ObservedObject var pose: PlayerPoseStore

    var body: some View {
        if let roomName = metadata.nearestRoomName(to: pose.position) {
            HStack(spacing: 5) {
                Image(systemName: "location.fill")
                    .font(.caption2)
                    .foregroundStyle(.cyan)
                Text(roomName)
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.white)
            }
            .padding(.horizontal, 9)
            .padding(.vertical, 4)
            .background(.black.opacity(0.45), in: Capsule())
        }
    }
}

private struct ToggleChip: View {
    let title: String
    let systemImage: String
    @Binding var isOn: Bool

    var body: some View {
        Button {
            isOn.toggle()
        } label: {
            Label(title, systemImage: systemImage)
                .font(.caption2.weight(.semibold))
                .padding(.horizontal, 8)
                .padding(.vertical, 5)
                .background(isOn ? Color.accentColor.opacity(0.85) : Color.black.opacity(0.45), in: Capsule())
                .foregroundStyle(.white)
        }
        .buttonStyle(.plain)
    }
}

private struct VirtualThumbstick: View {
    let onChange: (SIMD2<Float>) -> Void

    @State private var knobOffset: CGSize = .zero
    private let maxRadius: CGFloat = 38

    var body: some View {
        ZStack {
            Circle()
                .fill(.ultraThinMaterial)
                .frame(width: 96, height: 96)
                .overlay(Circle().strokeBorder(.white.opacity(0.25), lineWidth: 1))

            Circle()
                .fill(.white.opacity(0.85))
                .frame(width: 38, height: 38)
                .offset(knobOffset)
        }
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { value in
                    let dx = value.translation.width
                    let dy = value.translation.height
                    let dist = sqrt(dx * dx + dy * dy)
                    let clamped = min(dist, maxRadius)
                    let angle = atan2(dy, dx)
                    let ox = cos(angle) * clamped
                    let oy = sin(angle) * clamped
                    knobOffset = CGSize(width: ox, height: oy)
                    onChange(SIMD2<Float>(Float(ox / maxRadius), Float(-oy / maxRadius)))
                }
                .onEnded { _ in
                    withAnimation(.spring(response: 0.25, dampingFraction: 0.7)) {
                        knobOffset = .zero
                    }
                    onChange(.zero)
                }
        )
    }
}

/// Separate lightweight observable so high-frequency pose updates only redraw minimap & room badge.
@MainActor
final class PlayerPoseStore: ObservableObject {
    @Published var position: SIMD3<Float>
    @Published var yaw: Float

    init(position: SIMD3<Float>, yaw: Float) {
        self.position = position
        self.yaw = yaw
    }
}

private struct LiveMiniMapWidget: View {
    let metadata: HouseMetadata
    @ObservedObject var pose: PlayerPoseStore

    var body: some View {
        let story = metadata.storyForElevation(pose.position.y)
        FloorplanCanvas(
            wallSegments: metadata.wallSegments(forStory: story),
            waypoints: metadata.waypoints.filter { $0.story == story },
            playerPosition: pose.position,
            playerYaw: pose.yaw,
            showLabels: false
        )
    }
}

struct FloorplanCanvas: View {
    let wallSegments: [WallSegment2D]
    let waypoints: [RoomWaypoint]
    let playerPosition: SIMD3<Float>
    let playerYaw: Float
    var trail: [SIMD2<Float>] = []
    let showLabels: Bool

    var body: some View {
        Canvas { context, size in
            let layout = FloorplanLayout(
                wallSegments: wallSegments,
                playerPosition: playerPosition,
                trail: trail,
                size: size,
                pad: showLabels ? 26 : 10
            )

            // Live scan breadcrumb trail (cyan)
            if trail.count > 1 {
                var trailPath = Path()
                trailPath.move(to: layout.toPoint(trail[0].x, trail[0].y))
                for pt in trail.dropFirst() {
                    trailPath.addLine(to: layout.toPoint(pt.x, pt.y))
                }
                context.stroke(trailPath, with: .color(.cyan.opacity(0.65)), lineWidth: 2)
            }

            var wallPath = Path()
            for s in wallSegments {
                wallPath.move(to: layout.toPoint(s.ax, s.az))
                wallPath.addLine(to: layout.toPoint(s.bx, s.bz))
            }
            context.stroke(wallPath, with: .color(.white.opacity(0.88)), lineWidth: showLabels ? 3 : 2)

            for wp in waypoints {
                let p = layout.toPoint(wp.x, wp.z)
                let r: CGFloat = showLabels ? 5 : 2.5
                context.fill(Path(ellipseIn: CGRect(x: p.x - r, y: p.y - r, width: r * 2, height: r * 2)), with: .color(.cyan))
                if showLabels {
                    let label = Text(wp.name).font(.caption2.weight(.semibold)).foregroundStyle(.white)
                    context.draw(label, at: CGPoint(x: p.x, y: p.y - 12), anchor: .center)
                }
            }

            // Viewing cone + player dot
            let playerPt = layout.toPoint(playerPosition.x, playerPosition.z)
            let fwdX = -sin(playerYaw)
            let fwdZ = -cos(playerYaw)
            let baseAngle = atan2(CGFloat(fwdZ), CGFloat(fwdX))
            let coneRadius: CGFloat = showLabels ? 36 : 22
            let halfFOV: CGFloat = .pi / 5

            var cone = Path()
            cone.move(to: playerPt)
            cone.addArc(
                center: playerPt,
                radius: coneRadius,
                startAngle: Angle(radians: Double(baseAngle - halfFOV)),
                endAngle: Angle(radians: Double(baseAngle + halfFOV)),
                clockwise: false
            )
            cone.closeSubpath()
            context.fill(cone, with: .color(.orange.opacity(0.35)))

            let pr: CGFloat = showLabels ? 6 : 4
            context.fill(Path(ellipseIn: CGRect(x: playerPt.x - pr, y: playerPt.y - pr, width: pr * 2, height: pr * 2)), with: .color(.orange))
        }
    }
}

private struct FloorplanLayout {
    let minX: Float
    let maxX: Float
    let minZ: Float
    let maxZ: Float
    let scale: CGFloat
    let cx: Float
    let cz: Float
    let size: CGSize

    init(
        wallSegments: [WallSegment2D],
        playerPosition: SIMD3<Float>,
        trail: [SIMD2<Float>] = [],
        size: CGSize,
        pad: CGFloat
    ) {
        var x0 = playerPosition.x - 1
        var x1 = playerPosition.x + 1
        var z0 = playerPosition.z - 1
        var z1 = playerPosition.z + 1

        for s in wallSegments {
            x0 = min(x0, s.ax, s.bx)
            x1 = max(x1, s.ax, s.bx)
            z0 = min(z0, s.az, s.bz)
            z1 = max(z1, s.az, s.bz)
        }
        for pt in trail {
            x0 = min(x0, pt.x)
            x1 = max(x1, pt.x)
            z0 = min(z0, pt.y)
            z1 = max(z1, pt.y)
        }

        self.minX = x0
        self.maxX = x1
        self.minZ = z0
        self.maxZ = z1
        self.size = size
        self.cx = (x0 + x1) * 0.5
        self.cz = (z0 + z1) * 0.5

        let span = max(x1 - x0, z1 - z0, 2.0)
        let drawSize = max(20, min(size.width, size.height) - pad * 2)
        self.scale = drawSize / CGFloat(span)
    }

    func toPoint(_ x: Float, _ z: Float) -> CGPoint {
        CGPoint(
            x: size.width * 0.5 + CGFloat(x - cx) * scale,
            y: size.height * 0.5 + CGFloat(z - cz) * scale
        )
    }

    func toWorld(_ pt: CGPoint) -> SIMD2<Float> {
        let wx = cx + Float((pt.x - size.width * 0.5) / scale)
        let wz = cz + Float((pt.y - size.height * 0.5) / scale)
        return SIMD2<Float>(wx, wz)
    }
}

private struct ExpandedFloorplanSheet: View {
    let metadata: HouseMetadata
    @ObservedObject var pose: PlayerPoseStore
    let onTeleport: (SIMD3<Float>) -> Void
    let onSelectWaypoint: (RoomWaypoint) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var selectedStory: Int

    init(
        metadata: HouseMetadata,
        pose: PlayerPoseStore,
        onTeleport: @escaping (SIMD3<Float>) -> Void,
        onSelectWaypoint: @escaping (RoomWaypoint) -> Void
    ) {
        self.metadata = metadata
        self.pose = pose
        self.onTeleport = onTeleport
        self.onSelectWaypoint = onSelectWaypoint
        _selectedStory = State(initialValue: metadata.storyForElevation(pose.position.y))
    }

    var body: some View {
        let stories = metadata.availableStories
        let activeWalls = metadata.wallSegments(forStory: selectedStory)
        let activeWaypoints = metadata.waypoints.filter { $0.story == selectedStory }

        NavigationStack {
            VStack(spacing: 12) {
                if stories.count > 1 {
                    Picker("Floor", selection: $selectedStory) {
                        ForEach(stories, id: \.self) { s in
                            Text("Floor \(s + 1)").tag(s)
                        }
                    }
                    .pickerStyle(.segmented)
                    .padding(.horizontal)
                }

                GeometryReader { geo in
                    FloorplanCanvas(
                        wallSegments: activeWalls,
                        waypoints: activeWaypoints,
                        playerPosition: pose.position,
                        playerYaw: pose.yaw,
                        showLabels: true
                    )
                    .background(Color(red: 0.11, green: 0.12, blue: 0.15), in: RoundedRectangle(cornerRadius: 16))
                    .contentShape(Rectangle())
                    .onTapGesture { location in
                        let layout = FloorplanLayout(
                            wallSegments: activeWalls,
                            playerPosition: pose.position,
                            size: geo.size,
                            pad: 26
                        )
                        let worldXZ = layout.toWorld(location)
                        let eyeY = resolvedEyeY(x: worldXZ.x, z: worldXZ.y, story: selectedStory)
                        onTeleport(SIMD3<Float>(worldXZ.x, eyeY, worldXZ.y))
                    }
                }
                .padding(.horizontal)

                if !activeWaypoints.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(activeWaypoints) { wp in
                                Button {
                                    onSelectWaypoint(wp)
                                } label: {
                                    Label(wp.name, systemImage: "mappin.circle.fill")
                                        .font(.caption.weight(.semibold))
                                        .padding(.horizontal, 12)
                                        .padding(.vertical, 8)
                                        .background(Color.accentColor.opacity(0.15), in: Capsule())
                                }
                            }
                        }
                        .padding(.horizontal)
                    }
                }

                Text("Tap anywhere on the floorplan to jump there")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .padding(.bottom, 8)
            }
            .navigationTitle("Floorplan")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
        }
    }

    private func resolvedEyeY(x: Float, z: Float, story: Int) -> Float {
        if let zone = metadata.floorZones
            .filter({ $0.story == story && $0.contains(x: x, z: z, margin: 0.5) })
            .first {
            return zone.floorY + 1.55
        }
        if let zone = metadata.floorZones.first(where: { $0.story == story }) {
            return zone.floorY + 1.55
        }
        return pose.position.y
    }
}

// MARK: - DisplayLink Weak Proxy (Prevents Retain Cycle)

private final class DisplayLinkProxy: NSObject {
    weak var target: WalkthroughController?
    init(_ target: WalkthroughController) {
        self.target = target
    }
    @objc func tick(_ link: CADisplayLink) {
        MainActor.assumeIsolated {
            target?.step(link)
        }
    }
}

// MARK: - SceneKit Controller & Collision Engine

@MainActor
final class WalkthroughController: NSObject, ObservableObject {
    @Published var scene: SCNScene?
    @Published var isLoading = true
    @Published var isDollhouse = false
    @Published var showFurniture = true { didSet { updateLayerVisibility() } }
    @Published var showCeiling = true { didSet { updateLayerVisibility() } }
    @Published var ghostMode = false
    @Published var gyroEnabled = false { didSet { updateGyroState() } }

    let metadata: HouseMetadata
    let poseStore: PlayerPoseStore
    let gyroAvailable: Bool

    private var fpvCamera: SCNNode
    private var orbitCamera: SCNNode

    var stickInput: SIMD2<Float> = .zero

    private var velocity: SIMD2<Float> = .zero
    private var yaw: Float
    private var pitch: Float = 0
    private var targetYaw: Float?
    private var glideTarget: SIMD3<Float>?
    private var teleportTarget: SIMD3<Float>?
    private var displayLink: CADisplayLink?
    private var targetRingNode: SCNNode?

    private let motionManager = CMMotionManager()
    private weak var scnView: SCNView?
    weak var panRecognizer: UIPanGestureRecognizer?
    weak var tapRecognizer: UITapGestureRecognizer?

    private let playerRadius: Float = 0.22
    private let moveSpeed: Float = 2.6
    private let eyeOffset: Float = 1.55

    init(metadata: HouseMetadata) {
        self.metadata = metadata
        self.yaw = metadata.startYaw
        self.poseStore = PlayerPoseStore(position: metadata.startPosition, yaw: metadata.startYaw)
        self.gyroAvailable = motionManager.isDeviceMotionAvailable

        let cam = SCNNode()
        cam.name = "camera"
        cam.camera = SCNCamera()
        cam.camera?.fieldOfView = 72
        cam.camera?.zNear = 0.05
        cam.camera?.zFar = 120
        cam.simdPosition = metadata.startPosition
        self.fpvCamera = cam

        let orbit = SCNNode()
        orbit.name = "orbitCamera"
        orbit.camera = SCNCamera()
        orbit.camera?.fieldOfView = 55
        orbit.camera?.zNear = 0.1
        orbit.camera?.zFar = 200
        let center = metadata.boundsCenter
        let radius = metadata.boundsRadius
        orbit.simdPosition = center + SIMD3<Float>(0, radius * 1.15, radius * 1.35)
        orbit.simdLook(at: center)
        self.orbitCamera = orbit

        super.init()
    }

    deinit {
        displayLink?.invalidate()
        motionManager.stopDeviceMotionUpdates()
    }

    func loadScene(sceneURL: URL, texturesFolderURL: URL) async {
        guard scene == nil else { return }
        isLoading = true
        let hasExternal = metadata.hasExternalTextures

        let loadedScene: SCNScene? = await Task.detached(priority: .userInitiated) {
            guard let scn = try? SCNScene(url: sceneURL, options: nil) else { return nil }
            if hasExternal {
                TextureBaker.hydrateExternalTextures(in: scn, texturesFolder: texturesFolderURL)
            }
            return scn
        }.value

        if let loadedScene {
            if let existingCam = loadedScene.rootNode.childNode(withName: "camera", recursively: false) {
                self.fpvCamera = existingCam
            } else {
                loadedScene.rootNode.addChildNode(fpvCamera)
            }
            loadedScene.rootNode.addChildNode(orbitCamera)
            self.scene = loadedScene
            setupTargetRing()
            applyCameraOrientation()
            updateLayerVisibility()
            startLoop()
        }
        isLoading = false
    }

    func attach(view: SCNView, pan: UIPanGestureRecognizer, tap: UITapGestureRecognizer) {
        self.scnView = view
        self.panRecognizer = pan
        self.tapRecognizer = tap
        updateCameraMode()
        updateLayerVisibility()
    }

    func stopLoop() {
        displayLink?.invalidate()
        displayLink = nil
        motionManager.stopDeviceMotionUpdates()
    }

    func toggleDollhouse() {
        isDollhouse.toggle()
        glideTarget = nil
        teleportTarget = nil
        targetYaw = nil
        hideTargetRing()
        if isDollhouse && gyroEnabled {
            gyroEnabled = false
        }
        updateCameraMode()
        updateLayerVisibility()
    }

    func jumpTo(waypoint: RoomWaypoint) {
        if isDollhouse {
            isDollhouse = false
            updateCameraMode()
            updateLayerVisibility()
        }
        glideTarget = nil
        hideTargetRing()
        teleportTarget = waypoint.position
        targetYaw = waypoint.yaw
    }

    func teleport(to worldPosition: SIMD3<Float>) {
        if isDollhouse {
            isDollhouse = false
            updateCameraMode()
            updateLayerVisibility()
        }
        glideTarget = nil
        targetYaw = nil
        hideTargetRing()
        teleportTarget = worldPosition
    }

    func lookDelta(dx: Float, dy: Float) {
        guard !isDollhouse else { return }
        targetYaw = nil
        yaw -= dx * 0.0045
        pitch = min(1.35, max(-1.35, pitch - dy * 0.0045))
        applyCameraOrientation()
    }

    func handleTap(at point: CGPoint, in view: SCNView) {
        guard !isDollhouse else { return }
        let hits = view.hitTest(point, options: [.searchMode: SCNHitTestSearchMode.all.rawValue])
        guard let floorHit = hits.first(where: { result in
            var node: SCNNode? = result.node
            while let current = node {
                if current.name == "floors" || current.name == "floor_poly" {
                    return true
                }
                node = current.parent
            }
            return false
        }) else { return }

        let wc = floorHit.simdWorldCoordinates
        teleportTarget = nil
        targetYaw = nil
        glideTarget = SIMD3<Float>(wc.x, wc.y + eyeOffset, wc.z)
        showTargetRing(at: SIMD3<Float>(wc.x, wc.y + 0.015, wc.z))
    }

    private func setupTargetRing() {
        let torus = SCNTorus(ringRadius: 0.16, pipeRadius: 0.014)
        let mat = SCNMaterial()
        mat.lightingModel = .constant
        mat.diffuse.contents = UIColor.systemCyan.withAlphaComponent(0.9)
        torus.firstMaterial = mat

        let node = SCNNode(geometry: torus)
        node.isHidden = true
        let pulse = SCNAction.repeatForever(SCNAction.sequence([
            SCNAction.scale(to: 1.15, duration: 0.45),
            SCNAction.scale(to: 0.92, duration: 0.45)
        ]))
        node.runAction(pulse)
        scene?.rootNode.addChildNode(node)
        self.targetRingNode = node
    }

    private func showTargetRing(at pos: SIMD3<Float>) {
        targetRingNode?.simdPosition = pos
        targetRingNode?.isHidden = false
    }

    private func hideTargetRing() {
        targetRingNode?.isHidden = true
    }

    private func updateCameraMode() {
        guard let scnView else { return }
        panRecognizer?.isEnabled = !isDollhouse
        tapRecognizer?.isEnabled = !isDollhouse

        if isDollhouse {
            scnView.pointOfView = orbitCamera
            scnView.allowsCameraControl = true
            scnView.defaultCameraController.interactionMode = .orbitTurntable
            scnView.defaultCameraController.target = SCNVector3(
                metadata.boundsCenter.x,
                metadata.boundsCenter.y,
                metadata.boundsCenter.z
            )
        } else {
            scnView.allowsCameraControl = false
            scnView.pointOfView = fpvCamera
            applyCameraOrientation()
        }
    }

    private func updateLayerVisibility() {
        guard let root = scene?.rootNode else { return }
        root.childNode(withName: "furniture", recursively: false)?.isHidden = !showFurniture
        let hideCeiling = isDollhouse || !showCeiling
        root.childNode(withName: "ceilings", recursively: false)?.isHidden = hideCeiling
    }

    private func updateGyroState() {
        if gyroEnabled && !isDollhouse && gyroAvailable {
            motionManager.deviceMotionUpdateInterval = 1.0 / 60.0
            motionManager.startDeviceMotionUpdates()
        } else {
            motionManager.stopDeviceMotionUpdates()
        }
    }

    private func applyCameraOrientation() {
        let qYaw = simd_quatf(angle: yaw, axis: SIMD3<Float>(0, 1, 0))
        let qPitch = simd_quatf(angle: pitch, axis: SIMD3<Float>(1, 0, 0))
        fpvCamera.simdOrientation = qYaw * qPitch
        poseStore.yaw = yaw
    }

    private func startLoop() {
        guard displayLink == nil else { return }
        let proxy = DisplayLinkProxy(self)
        let link = CADisplayLink(target: proxy, selector: #selector(DisplayLinkProxy.tick(_:)))
        link.add(to: .main, forMode: .common)
        self.displayLink = link
    }

    fileprivate func step(_ link: CADisplayLink) {
        guard !isDollhouse else { return }
        let dt = Float(min(0.05, max(0.001, link.targetTimestamp - link.timestamp)))

        // Orientation-aware, gimbal-lock-free gyroscope look-around
        if gyroEnabled, let rate = motionManager.deviceMotion?.rotationRate {
            let orientation = scnView?.window?.windowScene?.interfaceOrientation ?? .portrait
            let dYaw: Float
            let dPitch: Float
            switch orientation {
            case .landscapeLeft:
                dYaw = Float(-rate.x) * dt
                dPitch = Float(rate.y) * dt
            case .landscapeRight:
                dYaw = Float(rate.x) * dt
                dPitch = Float(-rate.y) * dt
            default:
                dYaw = Float(rate.y) * dt
                dPitch = Float(rate.x) * dt
            }
            if abs(dYaw) > 0.0002 || abs(dPitch) > 0.0002 {
                targetYaw = nil
                yaw += dYaw
                pitch = min(1.35, max(-1.35, pitch + dPitch))
                applyCameraOrientation()
            }
        }

        // Smooth yaw alignment during waypoint jump
        if let desiredYaw = targetYaw {
            var diff = desiredYaw - yaw
            while diff > .pi { diff -= 2 * .pi }
            while diff < -.pi { diff += 2 * .pi }
            if abs(diff) < 0.02 {
                yaw = desiredYaw
                targetYaw = nil
            } else {
                yaw += diff * min(1.0, dt * 7.0)
            }
            applyCameraOrientation()
        }

        var pos = fpvCamera.simdPosition
        var moved = false

        // 1. Thumbstick movement with smooth inertia
        let hasStick = simd_length_squared(stickInput) > 0.002
        if hasStick {
            glideTarget = nil
            teleportTarget = nil
            targetYaw = nil
            hideTargetRing()
        }

        let targetVel = stickInput * moveSpeed
        let accelFactor = min(1.0, dt * 12.0)
        velocity = simd_mix(velocity, targetVel, SIMD2<Float>(repeating: accelFactor))

        if simd_length_squared(velocity) > 0.0005 {
            let forward = SIMD3<Float>(-sin(yaw), 0, -cos(yaw))
            let right = SIMD3<Float>(cos(yaw), 0, -sin(yaw))
            let delta = (forward * velocity.y + right * velocity.x) * dt
            let proposed = adaptEyeHeight(for: pos + delta)
            pos = ghostMode ? proposed : resolveWallCollision(from: pos, to: proposed)
            moved = true
        } else if let target = teleportTarget {
            // 2. Wall-bypassing waypoint / floorplan teleport fly-to
            let diff = target - pos
            let dist = simd_length(diff)
            if dist < 0.06 {
                pos = target
                teleportTarget = nil
            } else {
                let stepDist = min(dist, max(4.5, dist * 6.0) * dt)
                pos += (diff / dist) * stepDist
            }
            moved = true
        } else if let target = glideTarget {
            // 3. Tap-on-floor walk with wall collision
            let toTarget = SIMD3<Float>(target.x - pos.x, 0, target.z - pos.z)
            let dist = simd_length(toTarget)
            if dist < 0.08 {
                glideTarget = nil
                hideTargetRing()
            } else {
                let stepDist = min(dist, 3.8 * dt)
                let nextXZ = pos + (toTarget / dist) * stepDist
                let proposed = SIMD3<Float>(nextXZ.x, simd_mix(pos.y, target.y, min(1, dt * 6)), nextXZ.z)
                let resolved = ghostMode ? proposed : resolveWallCollision(from: pos, to: proposed)
                if simd_distance(pos, resolved) < 0.002 {
                    glideTarget = nil
                    hideTargetRing()
                }
                pos = resolved
                moved = true
            }
        }

        if moved {
            fpvCamera.simdPosition = pos
            poseStore.position = pos
        }
    }

    private func adaptEyeHeight(for candidate: SIMD3<Float>) -> SIMD3<Float> {
        guard !metadata.floorZones.isEmpty else { return candidate }
        if let zone = metadata.floorZones
            .filter({ $0.contains(x: candidate.x, z: candidate.z, margin: 0.3) })
            .min(by: { abs(($0.floorY + eyeOffset) - candidate.y) < abs(($1.floorY + eyeOffset) - candidate.y) }) {
            let targetY = zone.floorY + eyeOffset
            if abs(targetY - candidate.y) < 0.9 {
                return SIMD3<Float>(candidate.x, simd_mix(candidate.y, targetY, 0.15), candidate.z)
            }
        }
        return candidate
    }

    private func resolveWallCollision(from oldPos: SIMD3<Float>, to newPos: SIMD3<Float>) -> SIMD3<Float> {
        var p = SIMD2<Float>(newPos.x, newPos.z)
        let y = oldPos.y

        for _ in 0..<2 {
            for seg in metadata.wallSegments {
                guard y >= seg.minY - 0.5, y <= seg.maxY + 0.5 else { continue }
                let a = SIMD2<Float>(seg.ax, seg.az)
                let b = SIMD2<Float>(seg.bx, seg.bz)
                let ab = b - a
                let lenSq = simd_length_squared(ab)
                guard lenSq > 1e-5 else { continue }
                let t = min(1, max(0, simd_dot(p - a, ab) / lenSq))
                let closest = a + ab * t
                let diff = p - closest
                let distSq = simd_length_squared(diff)
                if distSq < playerRadius * playerRadius {
                    let dist = sqrt(distSq)
                    if dist > 1e-5 {
                        p += (diff / dist) * (playerRadius - dist)
                    } else {
                        let normal = SIMD2<Float>(-ab.y, ab.x) / sqrt(lenSq)
                        p += normal * playerRadius
                    }
                }
            }
        }
        return SIMD3<Float>(p.x, newPos.y, p.y)
    }
}

// MARK: - SceneKit UIViewRepresentable

private struct WalkSceneContainer: UIViewRepresentable {
    let scene: SCNScene
    let controller: WalkthroughController

    func makeCoordinator() -> Coordinator {
        Coordinator(controller: controller)
    }

    func makeUIView(context: Context) -> SCNView {
        let view = SCNView()
        view.scene = scene
        view.backgroundColor = .black
        view.antialiasingMode = .multisampling2X
        view.autoenablesDefaultLighting = false

        let pan = UIPanGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handlePan(_:)))
        pan.maximumNumberOfTouches = 1
        view.addGestureRecognizer(pan)

        let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleTap(_:)))
        view.addGestureRecognizer(tap)

        context.coordinator.scnView = view
        controller.attach(view: view, pan: pan, tap: tap)
        return view
    }

    func updateUIView(_ uiView: SCNView, context: Context) {}

    final class Coordinator: NSObject {
        let controller: WalkthroughController
        weak var scnView: SCNView?

        init(controller: WalkthroughController) {
            self.controller = controller
        }

        @objc func handlePan(_ g: UIPanGestureRecognizer) {
            let d = g.translation(in: g.view)
            g.setTranslation(.zero, in: g.view)
            MainActor.assumeIsolated {
                controller.lookDelta(dx: Float(d.x), dy: Float(d.y))
            }
        }

        @objc func handleTap(_ g: UITapGestureRecognizer) {
            guard let view = scnView else { return }
            let pt = g.location(in: view)
            MainActor.assumeIsolated {
                controller.handleTap(at: pt, in: view)
            }
        }
    }
}

// MARK: - Share Sheet

struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    func makeUIViewController(context: Context) -> UIActivityViewController {
        UIActivityViewController(activityItems: items, applicationActivities: nil)
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}
