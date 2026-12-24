import SwiftUI
import SceneKit
import simd

struct WalkthroughView: View {
    let metadata: HouseMetadata
    let sceneURL: URL
    let usdzURL: URL?
    let onClose: () -> Void

    @StateObject private var controller: WalkthroughController
    @State private var showShareSheet = false

    init(
        metadata: HouseMetadata,
        sceneURL: URL,
        usdzURL: URL?,
        onClose: @escaping () -> Void
    ) {
        self.metadata = metadata
        self.sceneURL = sceneURL
        self.usdzURL = usdzURL
        self.onClose = onClose
        _controller = StateObject(wrappedValue: WalkthroughController(metadata: metadata, sceneURL: sceneURL))
    }

    var body: some View {
        ZStack {
            if let scene = controller.scene {
                WalkSceneContainer(scene: scene, controller: controller)
                    .ignoresSafeArea()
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
        .sheet(isPresented: $showShareSheet) {
            if let usdzURL, FileManager.default.fileExists(atPath: usdzURL.path) {
                ShareSheet(items: [usdzURL])
            }
        }
    }

    private var topBar: some View {
        HStack(alignment: .top) {
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    Button {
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

                // Layer & collision toggles
                HStack(spacing: 6) {
                    ToggleChip(
                        title: "Furniture",
                        systemImage: "sofa",
                        isOn: $controller.showFurniture
                    )
                    ToggleChip(
                        title: "Ceiling",
                        systemImage: "rectangle.topthird.inset.filled",
                        isOn: $controller.showCeiling
                    )
                    ToggleChip(
                        title: "Ghost",
                        systemImage: "figure.walk.motion",
                        isOn: $controller.ghostMode
                    )
                }
            }

            Spacer()

            // Live 2D Mini-Map
            MiniMapView(
                wallSegments: metadata.wallSegments,
                waypoints: metadata.waypoints,
                playerPosition: controller.playerPosition,
                playerYaw: controller.playerYaw
            )
            .frame(width: 118, height: 118)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .strokeBorder(.white.opacity(0.2), lineWidth: 1)
            )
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
                 : "Drag to look • Tap floor to walk")
                .font(.caption)
                .foregroundStyle(.white.opacity(0.85))
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(.black.opacity(0.45), in: Capsule())
        }
    }
}

// MARK: - Subviews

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

private struct MiniMapView: View {
    let wallSegments: [WallSegment2D]
    let waypoints: [RoomWaypoint]
    let playerPosition: SIMD3<Float>
    let playerYaw: Float

    var body: some View {
        Canvas { context, size in
            var minX: Float = playerPosition.x - 1
            var maxX: Float = playerPosition.x + 1
            var minZ: Float = playerPosition.z - 1
            var maxZ: Float = playerPosition.z + 1

            for s in wallSegments {
                minX = min(minX, s.ax, s.bx)
                maxX = max(maxX, s.ax, s.bx)
                minZ = min(minZ, s.az, s.bz)
                maxZ = max(maxZ, s.az, s.bz)
            }

            let span = max(maxX - minX, maxZ - minZ, 2.0)
            let pad: CGFloat = 10
            let drawSize = min(size.width, size.height) - pad * 2
            let scale = drawSize / CGFloat(span)
            let cx = (minX + maxX) * 0.5
            let cz = (minZ + maxZ) * 0.5

            func toPoint(_ x: Float, _ z: Float) -> CGPoint {
                CGPoint(
                    x: size.width * 0.5 + CGFloat(x - cx) * scale,
                    y: size.height * 0.5 + CGFloat(z - cz) * scale
                )
            }

            // Draw walls
            var wallPath = Path()
            for s in wallSegments {
                wallPath.move(to: toPoint(s.ax, s.az))
                wallPath.addLine(to: toPoint(s.bx, s.bz))
            }
            context.stroke(wallPath, with: .color(.white.opacity(0.85)), lineWidth: 2)

            // Draw waypoints
            for wp in waypoints {
                let p = toPoint(wp.x, wp.z)
                let rect = CGRect(x: p.x - 2.5, y: p.y - 2.5, width: 5, height: 5)
                context.fill(Path(ellipseIn: rect), with: .color(.cyan.opacity(0.75)))
            }

            // Draw player viewing cone + dot
            let playerPt = toPoint(playerPosition.x, playerPosition.z)
            let fwdX = -sin(playerYaw)
            let fwdZ = -cos(playerYaw)
            let baseAngle = atan2(CGFloat(fwdZ), CGFloat(fwdX))
            let coneRadius: CGFloat = 22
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

            let dotRect = CGRect(x: playerPt.x - 4, y: playerPt.y - 4, width: 8, height: 8)
            context.fill(Path(ellipseIn: dotRect), with: .color(.orange))
        }
    }
}

// MARK: - SceneKit Controller & Collision Engine

@MainActor
final class WalkthroughController: NSObject, ObservableObject {
    @Published var isDollhouse = false
    @Published var showFurniture = true { didSet { updateLayerVisibility() } }
    @Published var showCeiling = true { didSet { updateLayerVisibility() } }
    @Published var ghostMode = false
    @Published var playerPosition: SIMD3<Float>
    @Published var playerYaw: Float = 0

    let metadata: HouseMetadata
    let scene: SCNScene?
    let fpvCamera: SCNNode
    let orbitCamera: SCNNode

    var stickInput: SIMD2<Float> = .zero
    private var yaw: Float = 0
    private var pitch: Float = 0
    private var glideTarget: SIMD3<Float>?
    private var displayLink: CADisplayLink?
    private weak var scnView: SCNView?

    private let playerRadius: Float = 0.26
    private let moveSpeed: Float = 2.6

    init(metadata: HouseMetadata, sceneURL: URL) {
        self.metadata = metadata
        self.playerPosition = metadata.startPosition

        let loadedScene = try? SCNScene(url: sceneURL, options: nil)
        self.scene = loadedScene

        if let existingCam = loadedScene?.rootNode.childNode(withName: "camera", recursively: false) {
            self.fpvCamera = existingCam
        } else {
            let fallbackCam = SCNNode()
            fallbackCam.name = "camera"
            fallbackCam.camera = SCNCamera()
            fallbackCam.camera?.fieldOfView = 72
            fallbackCam.camera?.zNear = 0.05
            fallbackCam.camera?.zFar = 120
            fallbackCam.simdPosition = metadata.startPosition
            loadedScene?.rootNode.addChildNode(fallbackCam)
            self.fpvCamera = fallbackCam
        }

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
        loadedScene?.rootNode.addChildNode(orbit)
        self.orbitCamera = orbit

        super.init()
        startLoop()
    }

    deinit {
        displayLink?.invalidate()
    }

    func attach(view: SCNView) {
        self.scnView = view
        updateCameraMode()
        updateLayerVisibility()
    }

    func toggleDollhouse() {
        isDollhouse.toggle()
        glideTarget = nil
        updateCameraMode()
        updateLayerVisibility()
    }

    func jumpTo(waypoint: RoomWaypoint) {
        if isDollhouse {
            isDollhouse = false
            updateCameraMode()
            updateLayerVisibility()
        }
        glideTarget = SIMD3<Float>(waypoint.x, fpvCamera.simdPosition.y, waypoint.z)
    }

    func lookDelta(dx: Float, dy: Float) {
        guard !isDollhouse else { return }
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
        glideTarget = SIMD3<Float>(wc.x, fpvCamera.simdPosition.y, wc.z)
    }

    private func updateCameraMode() {
        guard let scnView else { return }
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
        // Hide ceiling automatically in Dollhouse view so rooms are visible from above
        let hideCeiling = isDollhouse || !showCeiling
        root.childNode(withName: "ceilings", recursively: false)?.isHidden = hideCeiling
    }

    private func applyCameraOrientation() {
        let qYaw = simd_quatf(angle: yaw, axis: SIMD3<Float>(0, 1, 0))
        let qPitch = simd_quatf(angle: pitch, axis: SIMD3<Float>(1, 0, 0))
        fpvCamera.simdOrientation = qYaw * qPitch
        playerYaw = yaw
    }

    private func startLoop() {
        let link = CADisplayLink(target: self, selector: #selector(step(_:)))
        link.add(to: .main, forMode: .common)
        self.displayLink = link
    }

    @objc private func step(_ link: CADisplayLink) {
        guard !isDollhouse else { return }
        let dt = Float(min(0.05, max(0.001, link.targetTimestamp - link.timestamp)))
        var pos = fpvCamera.simdPosition

        if simd_length_squared(stickInput) > 0.002 {
            glideTarget = nil
            let forward = SIMD3<Float>(-sin(yaw), 0, -cos(yaw))
            let right = SIMD3<Float>(cos(yaw), 0, -sin(yaw))
            let delta = (forward * stickInput.y + right * stickInput.x) * (moveSpeed * dt)
            let proposed = pos + delta
            pos = ghostMode ? proposed : resolveWallCollision(from: pos, to: proposed)
        } else if let target = glideTarget {
            let toTarget = SIMD3<Float>(target.x - pos.x, 0, target.z - pos.z)
            let dist = simd_length(toTarget)
            if dist < 0.08 {
                glideTarget = nil
            } else {
                let stepDist = min(dist, 3.8 * dt)
                let proposed = pos + (toTarget / dist) * stepDist
                let resolved = ghostMode ? proposed : resolveWallCollision(from: pos, to: proposed)
                if simd_distance(pos, resolved) < 0.002 {
                    glideTarget = nil
                }
                pos = resolved
            }
        } else {
            return
        }

        fpvCamera.simdPosition = pos
        playerPosition = pos
    }

    /// 2D circle-vs-wall-segment collision sliding so the camera glides along walls and passes through doorways.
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
        Task { @MainActor in
            controller.attach(view: view)
        }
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
            Task { @MainActor in
                controller.lookDelta(dx: Float(d.x), dy: Float(d.y))
            }
        }

        @objc func handleTap(_ g: UITapGestureRecognizer) {
            guard let view = scnView else { return }
            let pt = g.location(in: view)
            Task { @MainActor in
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
