import SwiftUI
import SceneKit
import UIKit
import RocketCore

enum TransformAxis: String, CaseIterable, Identifiable {
    case orbit = "Orbit"
    case x = "X"
    case y = "Y"
    case z = "Z"

    var id: String { rawValue }

    var color: Color {
        switch self {
        case .orbit: return BlueprintTheme.accentCyan
        case .x: return Color(red: 1.0, green: 0.34, blue: 0.34)
        case .y: return Color(red: 0.28, green: 0.90, blue: 0.52)
        case .z: return Color(red: 0.30, green: 0.62, blue: 1.0)
        }
    }

    var uiColor: UIColor {
        switch self {
        case .orbit: return UIColor(red: 0.22, green: 0.78, blue: 0.98, alpha: 1)
        case .x: return UIColor(red: 1.0, green: 0.34, blue: 0.34, alpha: 1)
        case .y: return UIColor(red: 0.28, green: 0.90, blue: 0.52, alpha: 1)
        case .z: return UIColor(red: 0.30, green: 0.62, blue: 1.0, alpha: 1)
        }
    }

    var unitVector: SIMD3<Float> {
        switch self {
        case .x: return SIMD3(1, 0, 0)
        case .y: return SIMD3(0, 1, 0)
        case .z: return SIMD3(0, 0, 1)
        case .orbit: return .zero
        }
    }
}

struct Rocket3DCanvas: View {
    @Environment(AppState.self) private var appState
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Binding var selectedPartId: UUID?

    @State private var activeAxis: TransformAxis = .orbit
    @State private var dragStartOffset: SIMD3<Double> = .zero
    @State private var isDropTargeted = false
    @State private var resetCameraToken = 0
    @State private var sliderUndoRecorded = false

    private var selectedIndex: Int? {
        guard let id = selectedPartId else { return nil }
        return appState.activeDesign.parts.firstIndex { $0.id == id }
    }

    private var selectedPart: PlacedPart? {
        guard let idx = selectedIndex else { return nil }
        return appState.activeDesign.parts[idx]
    }

    var body: some View {
        let stats = appState.currentStats

        ZStack {
            Rocket3DSceneView(
                design: appState.activeDesign,
                stats: stats,
                catalog: appState.catalog,
                selectedPartId: $selectedPartId,
                activeAxis: activeAxis,
                resetCameraToken: resetCameraToken,
                onDragAxisBegan: { partId in
                    if let part = appState.activeDesign.parts.first(where: { $0.id == partId }) {
                        dragStartOffset = SIMD3(part.offsetX, part.offsetY, part.offsetZ)
                        // Push a single undo snapshot at the start of the drag
                        appState.setPartOffset(for: partId, x: part.offsetX, y: part.offsetY, z: part.offsetZ, recordUndo: true)
                    }
                },
                onDragAxisChanged: { partId, axis, deltaMeters in
                    var next = dragStartOffset
                    switch axis {
                    case .x: next.x += deltaMeters
                    case .y: next.y += deltaMeters
                    case .z: next.z += deltaMeters
                    case .orbit: return
                    }
                    appState.setPartOffset(for: partId, x: next.x, y: next.y, z: next.z, recordUndo: false)
                }
            )
            .ignoresSafeArea(edges: .bottom)

            // Top floating HUD legend
            VStack(alignment: .leading, spacing: 8) {
                HStack(spacing: 8) {
                    HStack(spacing: 10) {
                        Label("CoM", systemImage: "circle.fill")
                            .foregroundStyle(BlueprintTheme.comYellow)
                        Label("CoP", systemImage: "target")
                            .foregroundStyle(BlueprintTheme.cpRed)
                        Text(String(format: "%+.2f cal", stats.stabilityMarginCalibers))
                            .foregroundStyle(marginColor(stats.stabilityMarginCalibers))
                        Text(String(format: "• %.1fm", stats.totalHeight))
                            .foregroundStyle(BlueprintTheme.textSecondary)
                    }
                    .font(.caption.monospaced().bold())
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(BlueprintTheme.panel.opacity(0.92))
                    .clipShape(Capsule())

                    Spacer()

                    if appState.activeDesign.parts.contains(where: \.hasCustomOffset) {
                        Button {
                            appState.resetAllPartOffsets()
                        } label: {
                            Label("Snap", systemImage: "align.vertical.center")
                                .font(.caption2.bold())
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(BlueprintTheme.panel)
                        .foregroundStyle(BlueprintTheme.accentCyan)
                        .accessibilityLabel("Snap all parts back to inline stack")
                    }

                    Button {
                        resetCameraToken += 1
                        HapticsManager.partSnap()
                    } label: {
                        Image(systemName: "viewfinder")
                            .font(.caption.bold())
                            .padding(7)
                            .background(BlueprintTheme.panel.opacity(0.92))
                            .foregroundStyle(BlueprintTheme.accentCyan)
                            .clipShape(Circle())
                    }
                    .accessibilityLabel("Reset 3D camera view")
                }

                HStack(spacing: 8) {
                    axisLegendPill("X", color: TransformAxis.x.color)
                    axisLegendPill("Y", color: TransformAxis.y.color)
                    axisLegendPill("Z", color: TransformAxis.z.color)
                    Text(activeAxis == .orbit ? "Orbit • Pinch • Tap part" : "Drag to move along \(activeAxis.rawValue)")
                        .font(.caption2)
                        .foregroundStyle(BlueprintTheme.textSecondary)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(BlueprintTheme.panel.opacity(0.78))
                .clipShape(Capsule())

                OnboardingCoachBar()
                Spacer()
            }
            .padding(12)

            // Bottom floating XYZ transform inspector bar
            VStack {
                Spacer()
                if let part = selectedPart,
                   let idx = selectedIndex,
                   let def = appState.catalog.part(id: part.partId) {
                    xyzInspectorBar(part: part, index: idx, def: def, stats: stats)
                        .padding(.bottom, sizeClass == .compact ? 110 : 14)
                }
            }

            if isDropTargeted {
                RoundedRectangle(cornerRadius: 14)
                    .stroke(BlueprintTheme.accentCyan, style: StrokeStyle(lineWidth: 3, dash: [8, 6]))
                    .padding(6)
                    .allowsHitTesting(false)
            }
        }
        .background(BlueprintTheme.background)
        .dropDestination(for: String.self) { items, _ in
            guard let partId = items.first,
                  let def = appState.catalog.part(id: partId) else { return false }
            let beforeIds = Set(appState.activeDesign.parts.map(\.id))
            appState.addPart(def)
            if let added = appState.activeDesign.parts.first(where: { !beforeIds.contains($0.id) }) {
                selectedPartId = added.id
            }
            return true
        } isTargeted: { targeted in
            isDropTargeted = targeted
        }
        .onChange(of: selectedPartId) { _, newValue in
            if newValue == nil {
                activeAxis = .orbit
            }
        }
    }

    private func axisLegendPill(_ letter: String, color: Color) -> some View {
        HStack(spacing: 3) {
            Circle().fill(color).frame(width: 7, height: 7)
            Text(letter).font(.system(size: 10, weight: .bold, design: .monospaced)).foregroundStyle(color)
        }
    }

    @ViewBuilder
    private func xyzInspectorBar(part: PlacedPart, index: Int, def: PartDefinition, stats: RocketStats) -> some View {
        let isDetached = hypot(part.offsetX, part.offsetZ) > stats.referenceDiameter * 0.75 || abs(part.offsetY) > 0.45
        let isOffAxisEngine = def.category == .engine && hypot(part.offsetX, part.offsetZ) > 0.08

        VStack(spacing: 8) {
            // Header row: Name + warning badge + Symmetry + Reset + Delete
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 1) {
                    HStack(spacing: 6) {
                        Text(def.name)
                            .font(.caption.bold())
                            .foregroundStyle(isOffAxisEngine || isDetached ? BlueprintTheme.cpRed : BlueprintTheme.comYellow)
                        if isOffAxisEngine {
                            Text("TORQUE!")
                                .font(.system(size: 8, weight: .bold, design: .monospaced))
                                .padding(.horizontal, 4)
                                .padding(.vertical, 1)
                                .background(BlueprintTheme.cpRed.opacity(0.25))
                                .foregroundStyle(BlueprintTheme.cpRed)
                                .clipShape(Capsule())
                        } else if isDetached {
                            Text("DETACHED")
                                .font(.system(size: 8, weight: .bold, design: .monospaced))
                                .padding(.horizontal, 4)
                                .padding(.vertical, 1)
                                .background(BlueprintTheme.warnAmber.opacity(0.25))
                                .foregroundStyle(BlueprintTheme.warnAmber)
                                .clipShape(Capsule())
                        }
                    }
                    Text(String(format: "Slot %d • X:%+.2f Y:%+.2f Z:%+.2fm", index + 1, part.offsetX, part.offsetY, part.offsetZ))
                        .font(.system(size: 10, weight: .medium, design: .monospaced))
                        .foregroundStyle(BlueprintTheme.textSecondary)
                }

                Spacer()

                if def.category == .fin || def.id == "rcs_block" {
                    Menu {
                        ForEach([2, 3, 4], id: \.self) { count in
                            Button("\(count)x \(def.category == .fin ? "Fins" : "RCS")") {
                                appState.setSymmetry(for: part.id, symmetry: count)
                            }
                        }
                    } label: {
                        Text("\(part.symmetry)x")
                            .font(.caption.monospaced().bold())
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(BlueprintTheme.accentCyan.opacity(0.2))
                            .foregroundStyle(BlueprintTheme.accentCyan)
                            .clipShape(RoundedRectangle(cornerRadius: 6))
                    }
                }

                Button {
                    appState.resetPartOffset(for: part.id)
                } label: {
                    Image(systemName: "arrow.counterclockwise")
                }
                .disabled(!part.hasCustomOffset)
                .accessibilityLabel("Reset \(def.name) XYZ offset")

                Button(role: .destructive) {
                    let removeId = part.id
                    selectedPartId = nil
                    appState.removePart(id: removeId)
                } label: {
                    Image(systemName: "trash")
                }
                .accessibilityLabel("Remove \(def.name)")
            }
            .buttonStyle(.bordered)

            // Axis mode selector
            HStack(spacing: 6) {
                ForEach(TransformAxis.allCases) { axis in
                    Button {
                        activeAxis = axis
                        HapticsManager.partSnap()
                    } label: {
                        Text(axis == .orbit ? "Orbit" : "Move \(axis.rawValue)")
                            .font(.caption2.monospaced().bold())
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 6)
                            .background(activeAxis == axis ? axis.color : BlueprintTheme.background.opacity(0.8))
                            .foregroundStyle(activeAxis == axis ? .black : axis.color)
                            .clipShape(RoundedRectangle(cornerRadius: 7))
                    }
                    .buttonStyle(.plain)
                }
            }

            // Fine XYZ sliders & nudge controls
            HStack(spacing: 8) {
                if activeAxis == .orbit {
                    axisMiniStepper(label: "X", value: part.offsetX, color: TransformAxis.x.color) { delta in
                        appState.setPartOffset(for: part.id, x: part.offsetX + delta, y: part.offsetY, z: part.offsetZ)
                    }
                    axisMiniStepper(label: "Y", value: part.offsetY, color: TransformAxis.y.color) { delta in
                        appState.setPartOffset(for: part.id, x: part.offsetX, y: part.offsetY + delta, z: part.offsetZ)
                    }
                    axisMiniStepper(label: "Z", value: part.offsetZ, color: TransformAxis.z.color) { delta in
                        appState.setPartOffset(for: part.id, x: part.offsetX, y: part.offsetY, z: part.offsetZ + delta)
                    }
                } else {
                    let currentValue: Double = {
                        switch activeAxis {
                        case .x: return part.offsetX
                        case .y: return part.offsetY
                        case .z: return part.offsetZ
                        case .orbit: return 0
                        }
                    }()

                    Button {
                        applyAxisValue(part: part, axis: activeAxis, value: currentValue - 0.1)
                    } label: {
                        Text("-0.1").font(.caption2.monospaced().bold())
                    }
                    .buttonStyle(.bordered)

                    Slider(
                        value: Binding(
                            get: { currentValue },
                            set: { applyAxisValue(part: part, axis: activeAxis, value: $0, recordUndo: false) }
                        ),
                        in: -3.0...3.0,
                        step: 0.05,
                        onEditingChanged: { editing in
                            if editing && !sliderUndoRecorded {
                                sliderUndoRecorded = true
                                appState.setPartOffset(for: part.id, x: part.offsetX, y: part.offsetY, z: part.offsetZ, recordUndo: true)
                            } else if !editing {
                                sliderUndoRecorded = false
                            }
                        }
                    )
                    .tint(activeAxis.color)

                    Button {
                        applyAxisValue(part: part, axis: activeAxis, value: currentValue + 0.1)
                    } label: {
                        Text("+0.1").font(.caption2.monospaced().bold())
                    }
                    .buttonStyle(.bordered)
                }
            }
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 10)
        .background(BlueprintTheme.panel.opacity(0.96))
        .overlay(
            RoundedRectangle(cornerRadius: 14)
                .stroke((isOffAxisEngine || isDetached ? BlueprintTheme.cpRed : BlueprintTheme.comYellow).opacity(0.7), lineWidth: 1.2)
        )
        .clipShape(RoundedRectangle(cornerRadius: 14))
        .padding(.horizontal, 12)
        .transition(.move(edge: .bottom).combined(with: .opacity))
    }

    private func axisMiniStepper(label: String, value: Double, color: Color, onDelta: @escaping (Double) -> Void) -> some View {
        HStack(spacing: 4) {
            Text(label)
                .font(.caption2.monospaced().bold())
                .foregroundStyle(color)
            Button("-") { onDelta(-0.1) }
                .font(.caption2.bold())
                .buttonStyle(.bordered)
            Text(String(format: "%+.1f", value))
                .font(.system(size: 10, weight: .semibold, design: .monospaced))
                .frame(width: 34)
                .foregroundStyle(BlueprintTheme.textPrimary)
            Button("+") { onDelta(0.1) }
                .font(.caption2.bold())
                .buttonStyle(.bordered)
        }
        .frame(maxWidth: .infinity)
    }

    private func applyAxisValue(part: PlacedPart, axis: TransformAxis, value: Double, recordUndo: Bool = true) {
        var x = part.offsetX
        var y = part.offsetY
        var z = part.offsetZ
        switch axis {
        case .x: x = value
        case .y: y = value
        case .z: z = value
        case .orbit: return
        }
        appState.setPartOffset(for: part.id, x: x, y: y, z: z, recordUndo: recordUndo)
    }

    private func marginColor(_ margin: Double) -> Color {
        if margin < 0.0 { return BlueprintTheme.cpRed }
        if margin < 0.5 { return BlueprintTheme.warnAmber }
        return BlueprintTheme.okGreen
    }
}

// MARK: - SceneKit UIViewRepresentable

private struct Rocket3DSceneView: UIViewRepresentable {
    let design: RocketDesign
    let stats: RocketStats
    let catalog: PartCatalog
    @Binding var selectedPartId: UUID?
    let activeAxis: TransformAxis
    let resetCameraToken: Int
    let onDragAxisBegan: (UUID) -> Void
    let onDragAxisChanged: (UUID, TransformAxis, Double) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    func makeUIView(context: Context) -> SCNView {
        let scnView = SCNView()
        scnView.scene = context.coordinator.scene
        scnView.allowsCameraControl = true
        scnView.defaultCameraController.inertiaEnabled = true
        scnView.autoenablesDefaultLighting = false
        scnView.antialiasingMode = .multisampling4X
        scnView.backgroundColor = UIColor(red: 0.04, green: 0.08, blue: 0.14, alpha: 1)

        let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleTap(_:)))
        scnView.addGestureRecognizer(tap)

        let pan = UIPanGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleAxisPan(_:)))
        pan.maximumNumberOfTouches = 1
        scnView.addGestureRecognizer(pan)
        context.coordinator.axisPanGesture = pan

        context.coordinator.syncScene(
            design: design,
            stats: stats,
            catalog: catalog,
            selectedId: selectedPartId,
            activeAxis: activeAxis
        )
        return scnView
    }

    func updateUIView(_ scnView: SCNView, context: Context) {
        context.coordinator.parent = self
        let isOrbiting = (activeAxis == .orbit || selectedPartId == nil)
        scnView.allowsCameraControl = isOrbiting
        context.coordinator.axisPanGesture?.isEnabled = !isOrbiting

        if context.coordinator.lastResetCameraToken != resetCameraToken {
            context.coordinator.lastResetCameraToken = resetCameraToken
            context.coordinator.resetCamera(in: scnView, rocketHeight: stats.totalHeight)
        }

        context.coordinator.syncScene(
            design: design,
            stats: stats,
            catalog: catalog,
            selectedId: selectedPartId,
            activeAxis: activeAxis
        )
    }

    final class Coordinator: NSObject {
        var parent: Rocket3DSceneView
        let scene = SCNScene()
        var lastResetCameraToken = 0

        private let rocketRoot = SCNNode()
        private let markerRoot = SCNNode()
        private let gizmoRoot = SCNNode()
        private let tetherRoot = SCNNode()
        private let cameraNode = SCNNode()
        private let comNode = SCNNode()
        private let cpNode = SCNNode()
        private let comLeaderRoot = SCNNode()
        private let cpLeaderRoot = SCNNode()

        // Cached geometry nodes keyed by PlacedPart.id so 60fps dragging only updates transforms!
        private var partNodesById: [UUID: SCNNode] = [:]
        private var lastGeometrySignature: String = ""
        weak var axisPanGesture: UIPanGestureRecognizer?

        init(parent: Rocket3DSceneView) {
            self.parent = parent
            super.init()
            setupEnvironment()
        }

        private func setupEnvironment() {
            // Camera positioned at 3/4 view
            let camera = SCNCamera()
            camera.zNear = 0.1
            camera.zFar = 220
            camera.fieldOfView = 42
            cameraNode.camera = camera
            cameraNode.position = SCNVector3(4.8, 3.8, 7.2)
            cameraNode.look(at: SCNVector3(0, 2.2, 0))
            scene.rootNode.addChildNode(cameraNode)

            // Studio lighting
            let ambient = SCNNode()
            ambient.light = SCNLight()
            ambient.light?.type = .ambient
            ambient.light?.intensity = 420
            ambient.light?.color = UIColor(red: 0.65, green: 0.80, blue: 1.0, alpha: 1)
            scene.rootNode.addChildNode(ambient)

            let key = SCNNode()
            key.light = SCNLight()
            key.light?.type = .directional
            key.light?.intensity = 1050
            key.light?.color = UIColor.white
            key.eulerAngles = SCNVector3(-Float.pi / 4, Float.pi / 4, 0)
            scene.rootNode.addChildNode(key)

            let rim = SCNNode()
            rim.light = SCNLight()
            rim.light?.type = .directional
            rim.light?.intensity = 580
            rim.light?.color = UIColor(red: 0.22, green: 0.78, blue: 0.98, alpha: 1)
            rim.eulerAngles = SCNVector3(0, -Float.pi * 0.75, 0)
            scene.rootNode.addChildNode(rim)

            // Blueprint hangar floor & grid at Y = 0
            scene.rootNode.addChildNode(makeFloorGrid())

            // World origin XYZ triad
            scene.rootNode.addChildNode(makeAxisArrow(axis: .x, length: 1.5, radius: 0.016))
            scene.rootNode.addChildNode(makeAxisArrow(axis: .y, length: 1.5, radius: 0.016))
            scene.rootNode.addChildNode(makeAxisArrow(axis: .z, length: 1.5, radius: 0.016))

            // Persistent CoM & CoP marker spheres (rendered on centerline, visible through fuselage)
            let comSphere = SCNSphere(radius: 0.11)
            let comMat = SCNMaterial()
            comMat.diffuse.contents = UIColor(red: 0.98, green: 0.78, blue: 0.18, alpha: 1)
            comMat.emission.contents = UIColor(red: 0.98, green: 0.78, blue: 0.18, alpha: 0.75)
            comMat.lightingModel = .constant
            comMat.readsFromDepthBuffer = false
            comSphere.materials = [comMat]
            comNode.geometry = comSphere
            comNode.renderingOrder = 200
            markerRoot.addChildNode(comNode)
            markerRoot.addChildNode(comLeaderRoot)

            let cpSphere = SCNSphere(radius: 0.11)
            let cpMat = SCNMaterial()
            cpMat.diffuse.contents = UIColor(red: 0.98, green: 0.34, blue: 0.34, alpha: 1)
            cpMat.emission.contents = UIColor(red: 0.98, green: 0.34, blue: 0.34, alpha: 0.75)
            cpMat.lightingModel = .constant
            cpMat.readsFromDepthBuffer = false
            cpSphere.materials = [cpMat]
            cpNode.geometry = cpSphere
            cpNode.renderingOrder = 200
            markerRoot.addChildNode(cpNode)
            markerRoot.addChildNode(cpLeaderRoot)

            scene.rootNode.addChildNode(rocketRoot)
            scene.rootNode.addChildNode(tetherRoot)
            scene.rootNode.addChildNode(markerRoot)
            scene.rootNode.addChildNode(gizmoRoot)
        }

        func resetCamera(in scnView: SCNView, rocketHeight: Double) {
            let h = Float(max(3.0, rocketHeight))
            let targetY = h * 0.48
            SCNTransaction.begin()
            SCNTransaction.animationDuration = 0.4
            let pov = scnView.pointOfView ?? cameraNode
            pov.position = SCNVector3(h * 0.65, h * 0.58, h * 1.05)
            pov.look(at: SCNVector3(0, targetY, 0))
            SCNTransaction.commit()
        }

        private func makeFloorGrid() -> SCNNode {
            let container = SCNNode()
            // Subtle dark hangar pad disc
            let disc = SCNCylinder(radius: 2.2, height: 0.02)
            let discMat = SCNMaterial()
            discMat.diffuse.contents = UIColor(red: 0.07, green: 0.13, blue: 0.22, alpha: 0.85)
            disc.materials = [discMat]
            let discNode = SCNNode(geometry: disc)
            discNode.position = SCNVector3(0, -0.015, 0)
            container.addChildNode(discNode)

            let size = 12
            let lineMat = SCNMaterial()
            lineMat.diffuse.contents = UIColor(red: 0.14, green: 0.34, blue: 0.56, alpha: 0.45)
            lineMat.lightingModel = .constant

            for i in -size...size {
                let pos = Float(i) * 0.5
                let xLine = SCNBox(width: CGFloat(size), height: 0.004, length: 0.007, chamferRadius: 0)
                xLine.materials = [lineMat]
                let xNode = SCNNode(geometry: xLine)
                xNode.position = SCNVector3(0, 0, pos)
                container.addChildNode(xNode)

                let zLine = SCNBox(width: 0.007, height: 0.004, length: CGFloat(size), chamferRadius: 0)
                zLine.materials = [lineMat]
                let zNode = SCNNode(geometry: zLine)
                zNode.position = SCNVector3(pos, 0, 0)
                container.addChildNode(zNode)
            }
            return container
        }

        private func makeAxisArrow(axis: TransformAxis, length: CGFloat, radius: CGFloat, highlight: Bool = false) -> SCNNode {
            let group = SCNNode()
            let mat = SCNMaterial()
            mat.diffuse.contents = axis.uiColor.withAlphaComponent(highlight ? 1.0 : 0.78)
            mat.emission.contents = highlight ? axis.uiColor : UIColor.clear
            mat.lightingModel = .constant

            let shaft = SCNCylinder(radius: radius, height: length)
            shaft.materials = [mat]
            let shaftNode = SCNNode(geometry: shaft)
            shaftNode.position = SCNVector3(0, Float(length / 2), 0)
            group.addChildNode(shaftNode)

            let head = SCNCone(topRadius: 0, bottomRadius: radius * 3.0, height: radius * 8.0)
            head.materials = [mat]
            let headNode = SCNNode(geometry: head)
            headNode.position = SCNVector3(0, Float(length + radius * 3.5), 0)
            group.addChildNode(headNode)

            switch axis {
            case .x:
                group.eulerAngles = SCNVector3(0, 0, -Float.pi / 2)
            case .y:
                break
            case .z:
                group.eulerAngles = SCNVector3(Float.pi / 2, 0, 0)
            case .orbit:
                break
            }
            return group
        }

        private func makeConnectorLine(from a: SCNVector3, to b: SCNVector3, color: UIColor) -> SCNNode {
            let vector = SCNVector3(b.x - a.x, b.y - a.y, b.z - a.z)
            let dist = sqrt(vector.x * vector.x + vector.y * vector.y + vector.z * vector.z)
            guard dist > 0.02 else { return SCNNode() }
            let cyl = SCNCylinder(radius: 0.012, height: CGFloat(dist))
            let mat = SCNMaterial()
            mat.diffuse.contents = color
            mat.emission.contents = color
            mat.lightingModel = .constant
            cyl.materials = [mat]
            let node = SCNNode(geometry: cyl)
            node.position = SCNVector3((a.x + b.x) * 0.5, (a.y + b.y) * 0.5, (a.z + b.z) * 0.5)
            node.look(at: b, up: SCNVector3(0, 1, 0), localFront: SCNVector3(0, 1, 0))
            return node
        }

        private func rebuildLeader(in container: SCNNode, fromX: Float, toX: Float, y: Float, label: String, color: UIColor) {
            container.childNodes.forEach { $0.removeFromParentNode() }
            let span = toX - fromX
            let dir: Float = span >= 0 ? 1 : -1
            let totalLen = abs(span)
            let dashLen: Float = 0.09
            let gapLen: Float = 0.06
            var cursor: Float = 0
            while cursor < totalLen {
                let end = min(totalLen, cursor + dashLen)
                let segNode = makeConnectorLine(
                    from: SCNVector3(fromX + cursor * dir, y, 0),
                    to: SCNVector3(fromX + end * dir, y, 0),
                    color: color.withAlphaComponent(0.9)
                )
                segNode.geometry?.firstMaterial?.readsFromDepthBuffer = false
                segNode.renderingOrder = 190
                container.addChildNode(segNode)
                cursor += dashLen + gapLen
            }

            let textGeo = SCNText(string: label, extrusionDepth: 0.005)
            textGeo.font = UIFont.monospacedSystemFont(ofSize: 0.24, weight: .bold)
            textGeo.flatness = 0.2
            let textMat = SCNMaterial()
            textMat.diffuse.contents = color
            textMat.emission.contents = color
            textMat.lightingModel = .constant
            textMat.readsFromDepthBuffer = false
            textGeo.materials = [textMat]
            let textNode = SCNNode(geometry: textGeo)
            let (minB, maxB) = textGeo.boundingBox
            let textWidth = maxB.x - minB.x
            let textHeight = maxB.y - minB.y
            textNode.pivot = SCNMatrix4MakeTranslation(
                dir > 0 ? minB.x : maxB.x,
                minB.y + textHeight * 0.5,
                0
            )
            textNode.position = SCNVector3(toX + dir * 0.08, y, 0)
            textNode.constraints = [SCNBillboardConstraint()]
            textNode.renderingOrder = 210
            if textWidth.isFinite {
                container.addChildNode(textNode)
            }
        }

        private func geometrySignature(design: RocketDesign, selectedId: UUID?, activeAxis: TransformAxis) -> String {
            let partsSig = design.parts.map { "\($0.id.uuidString):\($0.partId):\($0.symmetry)" }.joined(separator: "|")
            return "\(partsSig)#\(selectedId?.uuidString ?? "none")#\(activeAxis.rawValue)"
        }

        func syncScene(
            design: RocketDesign,
            stats: RocketStats,
            catalog: PartCatalog,
            selectedId: UUID?,
            activeAxis: TransformAxis
        ) {
            let sig = geometrySignature(design: design, selectedId: selectedId, activeAxis: activeAxis)
            let needsRebuild = (sig != lastGeometrySignature)

            if needsRebuild {
                lastGeometrySignature = sig
                rocketRoot.childNodes.forEach { $0.removeFromParentNode() }
                partNodesById.removeAll()

                for placed in design.parts {
                    guard let def = catalog.part(id: placed.partId) else { continue }
                    let isSelected = (placed.id == selectedId)
                    let node = makePartNode(placed: placed, def: def, isSelected: isSelected)
                    node.name = placed.id.uuidString
                    rocketRoot.addChildNode(node)
                    partNodesById[placed.id] = node
                }
            }

            // Always update lightweight transforms, tethers, CoM/CoP markers, and gizmo!
            let totalHeight = max(stats.totalHeight, 1.0)
            var cursorTop = totalHeight
            var selectedWorldPos: SCNVector3?
            tetherRoot.childNodes.forEach { $0.removeFromParentNode() }

            for placed in design.parts {
                guard let def = catalog.part(id: placed.partId),
                      let node = partNodesById[placed.id] else { continue }
                let h = def.height
                let gridShiftX = Float(placed.gridX) * 0.5
                let isSide = placed.gridX != 0
                let midY: Double = isSide ? max(0, totalHeight - Double(placed.gridY) * 0.5 - h * 0.5) : (cursorTop - h * 0.5)
                if !isSide { cursorTop -= h }

                let targetPos = SCNVector3(
                    Float(placed.offsetX) + gridShiftX,
                    Float(midY + placed.offsetY),
                    Float(placed.offsetZ)
                )
                node.position = targetPos

                if placed.id == selectedId {
                    selectedWorldPos = targetPos
                }

                // Draw warning tether line if detached or off-axis engine
                let isOffAxisEngine = def.category == .engine && placed.gridX == 0 && hypot(placed.offsetX, placed.offsetZ) > 0.08
                let isDetached = hypot(placed.offsetX, placed.offsetZ) > stats.referenceDiameter * 0.75 || abs(placed.offsetY) > 0.45
                if isOffAxisEngine || isDetached {
                    let stackAnchor = SCNVector3(0, Float(midY), 0)
                    let tetherColor = isOffAxisEngine
                        ? UIColor(red: 1.0, green: 0.25, blue: 0.25, alpha: 0.9)
                        : UIColor(red: 0.98, green: 0.64, blue: 0.18, alpha: 0.85)
                    tetherRoot.addChildNode(makeConnectorLine(from: stackAnchor, to: targetPos, color: tetherColor))
                }
            }

            // Update 3D CoM & CoP dots directly on the rocket centerline + dashed leader lines to side labels
            let comY = Float(max(0.0, totalHeight - stats.centerOfMassWet))
            comNode.position = SCNVector3(0, comY, 0)
            let comLabelX = Float(stats.referenceDiameter * 0.92 + 0.15)
            rebuildLeader(
                in: comLeaderRoot,
                fromX: 0.12,
                toX: comLabelX,
                y: comY,
                label: "CoM",
                color: UIColor(red: 0.98, green: 0.78, blue: 0.18, alpha: 1)
            )

            let cpY = Float(max(0.0, totalHeight - stats.centerOfPressure))
            cpNode.position = SCNVector3(0, cpY, 0)
            let cpLabelX = -Float(stats.referenceDiameter * 0.92 + 0.15)
            rebuildLeader(
                in: cpLeaderRoot,
                fromX: -0.12,
                toX: cpLabelX,
                y: cpY,
                label: "CoP",
                color: UIColor(red: 0.98, green: 0.34, blue: 0.34, alpha: 1)
            )

            // Update XYZ gizmo (rebuilt only on geometry/selection change, otherwise repositioned!)
            if needsRebuild {
                gizmoRoot.childNodes.forEach { $0.removeFromParentNode() }
                if selectedWorldPos != nil {
                    let gizmo = SCNNode()
                    gizmo.name = "activeGizmo"
                    for axis in [TransformAxis.x, .y, .z] {
                        let isHighlighted = (axis == activeAxis)
                        let arrow = makeAxisArrow(
                            axis: axis,
                            length: isHighlighted ? 1.25 : 0.78,
                            radius: isHighlighted ? 0.028 : 0.017,
                            highlight: isHighlighted
                        )
                        gizmo.addChildNode(arrow)
                    }
                    gizmoRoot.addChildNode(gizmo)
                }
            }
            if let pos = selectedWorldPos, let gizmo = gizmoRoot.childNode(withName: "activeGizmo", recursively: false) {
                gizmo.position = pos
            }
        }

        private func makePartNode(placed: PlacedPart, def: PartDefinition, isSelected: Bool) -> SCNNode {
            let group = SCNNode()
            let r = CGFloat(def.diameter * 0.5)
            let h = CGFloat(def.height)

            func styledMaterial(_ base: UIColor, metalness: Double = 0.3, roughness: Double = 0.4) -> SCNMaterial {
                let mat = SCNMaterial()
                mat.diffuse.contents = base
                mat.metalness.contents = metalness
                mat.roughness.contents = roughness
                if isSelected {
                    mat.emission.contents = UIColor(red: 0.98, green: 0.78, blue: 0.18, alpha: 0.48)
                }
                return mat
            }

            let partIdTag = placed.id.uuidString

            switch def.category {
            case .nose:
                let cone = SCNCone(topRadius: 0.008, bottomRadius: r, height: h)
                cone.materials = [styledMaterial(UIColor(red: 0.88, green: 0.95, blue: 1.0, alpha: 1), metalness: 0.35, roughness: 0.25)]
                let child = SCNNode(geometry: cone)
                child.name = partIdTag
                group.addChildNode(child)

                let baseRing = SCNTorus(ringRadius: r * 0.98, pipeRadius: 0.022)
                baseRing.materials = [styledMaterial(UIColor(red: 0.22, green: 0.78, blue: 0.98, alpha: 1), metalness: 0.5)]
                let ringNode = SCNNode(geometry: baseRing)
                ringNode.position = SCNVector3(0, Float(-h * 0.49), 0)
                ringNode.name = partIdTag
                group.addChildNode(ringNode)

            case .command:
                if def.id == "pod_capsule" {
                    let cone = SCNCone(topRadius: r * 0.42, bottomRadius: r, height: h)
                    cone.materials = [styledMaterial(UIColor(red: 0.88, green: 0.92, blue: 0.96, alpha: 1), metalness: 0.35, roughness: 0.35)]
                    let child = SCNNode(geometry: cone)
                    child.name = partIdTag
                    group.addChildNode(child)
                    let window = SCNSphere(radius: r * 0.16)
                    window.materials = [styledMaterial(UIColor(red: 0.12, green: 0.72, blue: 0.98, alpha: 1), metalness: 0.8, roughness: 0.1)]
                    let winNode = SCNNode(geometry: window)
                    winNode.position = SCNVector3(0, Float(h * 0.05), Float(r * 0.62))
                    winNode.name = partIdTag
                    group.addChildNode(winNode)
                } else if def.id == "rcs_block" {
                    let core = SCNCylinder(radius: r, height: h)
                    core.materials = [styledMaterial(UIColor(red: 0.22, green: 0.28, blue: 0.36, alpha: 1), metalness: 0.55)]
                    let coreNode = SCNNode(geometry: core)
                    coreNode.name = partIdTag
                    group.addChildNode(coreNode)
                    let n = max(2, min(4, placed.symmetry))
                    for i in 0..<n {
                        let a = Float(i) * (2.0 * Float.pi / Float(n))
                        let pod = SCNBox(width: 0.18, height: h * 0.55, length: 0.14, chamferRadius: 0.03)
                        pod.materials = [styledMaterial(UIColor.white, metalness: 0.35, roughness: 0.3)]
                        let podNode = SCNNode(geometry: pod)
                        podNode.position = SCNVector3(cos(a) * Float(r * 1.02), 0, sin(a) * Float(r * 1.02))
                        podNode.eulerAngles = SCNVector3(0, -a, 0)
                        podNode.name = partIdTag
                        group.addChildNode(podNode)
                    }
                } else {
                    let ring = SCNCylinder(radius: r, height: h)
                    ring.materials = [styledMaterial(UIColor(red: 0.18, green: 0.45, blue: 0.62, alpha: 1), metalness: 0.65, roughness: 0.25)]
                    let ringNode = SCNNode(geometry: ring)
                    ringNode.name = partIdTag
                    group.addChildNode(ringNode)
                }

            case .landing:
                let core = SCNCylinder(radius: r, height: h)
                core.materials = [styledMaterial(UIColor(red: 0.22, green: 0.28, blue: 0.36, alpha: 1), metalness: 0.55)]
                let coreNode = SCNNode(geometry: core)
                coreNode.name = partIdTag
                group.addChildNode(coreNode)
                for i in 0..<4 {
                    let a = Float(i) * (.pi * 0.5) + (.pi * 0.25)
                    let leg = SCNBox(width: 0.09, height: h * 1.35, length: 0.09, chamferRadius: 0.02)
                    leg.materials = [styledMaterial(UIColor.systemOrange, metalness: 0.45, roughness: 0.35)]
                    let holder = SCNNode()
                    holder.eulerAngles = SCNVector3(0, a, 0)
                    let legNode = SCNNode(geometry: leg)
                    legNode.position = SCNVector3(Float(r * 1.05), Float(-h * 0.2), 0)
                    legNode.eulerAngles = SCNVector3(0, 0, -0.32)
                    legNode.name = partIdTag
                    holder.addChildNode(legNode)
                    group.addChildNode(holder)
                }

            case .utility:
                if def.id == "heat_shield" {
                    let shield = SCNCylinder(radius: r * 1.05, height: h)
                    shield.materials = [styledMaterial(UIColor(red: 0.62, green: 0.24, blue: 0.14, alpha: 1), metalness: 0.25, roughness: 0.72)]
                    let sNode = SCNNode(geometry: shield)
                    sNode.name = partIdTag
                    group.addChildNode(sNode)
                } else {
                    let core = SCNCylinder(radius: r, height: h)
                    core.materials = [styledMaterial(UIColor(white: 0.28, alpha: 1), metalness: 0.55)]
                    let coreNode = SCNNode(geometry: core)
                    coreNode.name = partIdTag
                    group.addChildNode(coreNode)
                    for side: Float in [-1, 1] {
                        let wing = SCNBox(width: r * 1.6, height: 0.04, length: h * 0.85, chamferRadius: 0.01)
                        wing.materials = [styledMaterial(UIColor(red: 0.08, green: 0.32, blue: 0.72, alpha: 1), metalness: 0.6, roughness: 0.2)]
                        let wNode = SCNNode(geometry: wing)
                        wNode.position = SCNVector3(side * Float(r * 1.75), 0, 0)
                        wNode.name = partIdTag
                        group.addChildNode(wNode)
                    }
                }

            case .chute:
                let cyl = SCNCylinder(radius: r, height: h)
                cyl.materials = [styledMaterial(UIColor.systemOrange, metalness: 0.15, roughness: 0.55)]
                let child = SCNNode(geometry: cyl)
                child.name = partIdTag
                group.addChildNode(child)

                let stripe = SCNCylinder(radius: r * 1.015, height: h * 0.24)
                stripe.materials = [styledMaterial(UIColor.white, metalness: 0.1, roughness: 0.4)]
                let stripeNode = SCNNode(geometry: stripe)
                stripeNode.name = partIdTag
                group.addChildNode(stripeNode)

            case .tank:
                let cyl = SCNCylinder(radius: r, height: h)
                let tankUIColor: UIColor = {
                    switch placed.skin {
                    case .standard: return UIColor(white: 0.88, alpha: 1)
                    case .metallic: return UIColor(red: 0.72, green: 0.78, blue: 0.84, alpha: 1)
                    case .orange:   return UIColor(red: 0.88, green: 0.45, blue: 0.16, alpha: 1)
                    case .black:    return UIColor(white: 0.22, alpha: 1)
                    case .striped:  return UIColor(red: 0.76, green: 0.85, blue: 0.94, alpha: 1)
                    }
                }()
                cyl.materials = [styledMaterial(tankUIColor, metalness: 0.45, roughness: 0.32)]
                let child = SCNNode(geometry: cyl)
                child.name = partIdTag
                group.addChildNode(child)

                // Dark metallic endcap rings
                let bandMat = styledMaterial(UIColor(red: 0.18, green: 0.28, blue: 0.40, alpha: 1), metalness: 0.65, roughness: 0.3)
                for yFrac: Float in [-0.46, 0.46] {
                    let ring = SCNCylinder(radius: r * 1.012, height: 0.08)
                    ring.materials = [bandMat]
                    let ringNode = SCNNode(geometry: ring)
                    ringNode.position = SCNVector3(0, Float(h) * yFrac, 0)
                    ringNode.name = partIdTag
                    group.addChildNode(ringNode)
                }

            case .decoupler:
                let cyl = SCNCylinder(radius: r * 1.05, height: h)
                cyl.materials = [styledMaterial(UIColor(red: 0.98, green: 0.78, blue: 0.18, alpha: 1), metalness: 0.5, roughness: 0.35)]
                let child = SCNNode(geometry: cyl)
                child.name = partIdTag
                group.addChildNode(child)

                let seam = SCNCylinder(radius: r * 1.07, height: h * 0.18)
                seam.materials = [styledMaterial(UIColor(white: 0.12, alpha: 1), metalness: 0.6)]
                let seamNode = SCNNode(geometry: seam)
                seamNode.name = partIdTag
                group.addChildNode(seamNode)

            case .staging:
                let ring = SCNCylinder(radius: r * 0.95, height: h)
                ring.materials = [styledMaterial(UIColor(red: 0.98, green: 0.80, blue: 0.25, alpha: 1), metalness: 0.7, roughness: 0.25)]
                let child = SCNNode(geometry: ring)
                child.name = partIdTag
                group.addChildNode(child)

            case .fin:
                let core = SCNCylinder(radius: r, height: h)
                core.materials = [styledMaterial(UIColor(red: 0.16, green: 0.24, blue: 0.36, alpha: 1), metalness: 0.45)]
                let coreNode = SCNNode(geometry: core)
                coreNode.name = partIdTag
                group.addChildNode(coreNode)

                let finCount = max(2, min(4, placed.symmetry))
                let finSpan = CGFloat(max(0.35, def.finSpan))
                let rootH = CGFloat(max(0.3, min(def.height, def.finRootChord)))
                let tipH = CGFloat(max(0.15, min(rootH, def.finTipChord)))
                let finMat = styledMaterial(UIColor(red: 0.22, green: 0.78, blue: 0.98, alpha: 1), metalness: 0.35, roughness: 0.3)

                let path = UIBezierPath()
                let yBottom = -h * 0.5
                path.move(to: CGPoint(x: 0, y: yBottom + rootH))
                path.addLine(to: CGPoint(x: finSpan, y: yBottom + tipH))
                path.addLine(to: CGPoint(x: finSpan, y: yBottom))
                path.addLine(to: CGPoint(x: 0, y: yBottom))
                path.close()

                let finGeo = SCNShape(path: path, extrusionDepth: 0.032)
                finGeo.chamferRadius = 0.008
                finGeo.materials = [finMat]

                for i in 0..<finCount {
                    let angle = Float(i) * (2.0 * Float.pi / Float(finCount))
                    let holder = SCNNode()
                    holder.eulerAngles = SCNVector3(0, angle, 0)
                    let finNode = SCNNode(geometry: finGeo)
                    finNode.name = partIdTag
                    finNode.position = SCNVector3(Float(r * 0.92), 0, -0.016)
                    holder.addChildNode(finNode)
                    group.addChildNode(holder)
                }

            case .engine:
                let gimbal = SCNCylinder(radius: r * 0.45, height: h * 0.26)
                gimbal.materials = [styledMaterial(UIColor(white: 0.18, alpha: 1), metalness: 0.7, roughness: 0.3)]
                let gimbalNode = SCNNode(geometry: gimbal)
                gimbalNode.position = SCNVector3(0, Float(h * 0.37), 0)
                gimbalNode.name = partIdTag
                group.addChildNode(gimbalNode)

                let bell = SCNCone(topRadius: r * 0.38, bottomRadius: r * 0.80, height: h * 0.82)
                bell.materials = [styledMaterial(UIColor(white: 0.34, alpha: 1), metalness: 0.82, roughness: 0.28)]
                let child = SCNNode(geometry: bell)
                child.position = SCNVector3(0, Float(-h * 0.09), 0)
                child.name = partIdTag
                group.addChildNode(child)

                let glowRing = SCNTorus(ringRadius: r * 0.72, pipeRadius: 0.024)
                let glowMat = SCNMaterial()
                glowMat.diffuse.contents = UIColor.systemOrange
                glowMat.emission.contents = UIColor.systemOrange.withAlphaComponent(0.65)
                glowRing.materials = [glowMat]
                let glowNode = SCNNode(geometry: glowRing)
                glowNode.position = SCNVector3(0, Float(-h * 0.48), 0)
                glowNode.name = partIdTag
                group.addChildNode(glowNode)
            }

            return group
        }

        @objc func handleTap(_ gesture: UITapGestureRecognizer) {
            guard let scnView = gesture.view as? SCNView else { return }
            let location = gesture.location(in: scnView)
            let hits = scnView.hitTest(location, options: [.searchMode: SCNHitTestSearchMode.closest.rawValue])

            if let hitNode = hits.first?.node,
               let idString = hitNode.name ?? hitNode.parent?.name,
               let uuid = UUID(uuidString: idString) {
                DispatchQueue.main.async {
                    self.parent.selectedPartId = (self.parent.selectedPartId == uuid) ? nil : uuid
                    HapticsManager.partSnap()
                }
            } else {
                DispatchQueue.main.async {
                    self.parent.selectedPartId = nil
                }
            }
        }

        @objc func handleAxisPan(_ gesture: UIPanGestureRecognizer) {
            guard let scnView = gesture.view as? SCNView,
                  let selectedId = parent.selectedPartId,
                  parent.activeAxis != .orbit else { return }

            let translation = gesture.translation(in: scnView)
            // Project camera-space right & up vectors onto the active world axis for camera-relative dragging!
            let povTransform = (scnView.pointOfView ?? cameraNode).presentation.simdWorldTransform
            let camRight = simd_normalize(SIMD3<Float>(povTransform.columns.0.x, povTransform.columns.0.y, povTransform.columns.0.z))
            let camUp = simd_normalize(SIMD3<Float>(povTransform.columns.1.x, povTransform.columns.1.y, povTransform.columns.1.z))
            let axisDir = parent.activeAxis.unitVector

            let scale: Float = 0.014
            let dx = Float(translation.x) * scale
            let dy = -Float(translation.y) * scale
            let projectedDelta = Double(simd_dot(camRight * dx + camUp * dy, axisDir))

            switch gesture.state {
            case .began:
                parent.onDragAxisBegan(selectedId)
            case .changed:
                parent.onDragAxisChanged(selectedId, parent.activeAxis, projectedDelta)
            default:
                break
            }
        }
    }
}
