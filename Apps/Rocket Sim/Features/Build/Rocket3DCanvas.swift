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
}

struct Rocket3DCanvas: View {
    @Environment(AppState.self) private var appState
    @Environment(\.horizontalSizeClass) private var sizeClass
    @Binding var selectedPartId: UUID?

    @State private var activeAxis: TransformAxis = .orbit
    @State private var dragStartOffset: SIMD3<Double> = .zero
    @State private var isDropTargeted = false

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
                onDragAxisBegan: { partId in
                    if let part = appState.activeDesign.parts.first(where: { $0.id == partId }) {
                        dragStartOffset = SIMD3(part.offsetX, part.offsetY, part.offsetZ)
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
                HStack(spacing: 10) {
                    HStack(spacing: 10) {
                        Label("CoM", systemImage: "circle.fill")
                            .foregroundStyle(BlueprintTheme.comYellow)
                        Label("CoP", systemImage: "target")
                            .foregroundStyle(BlueprintTheme.cpRed)
                        Text(String(format: "%+.2f cal", stats.stabilityMarginCalibers))
                            .foregroundStyle(marginColor(stats.stabilityMarginCalibers))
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
                            Label("Snap Stack", systemImage: "align.vertical.center")
                                .font(.caption2.bold())
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(BlueprintTheme.panel)
                        .foregroundStyle(BlueprintTheme.accentCyan)
                    }
                }

                HStack(spacing: 8) {
                    axisLegendPill("X", color: TransformAxis.x.color)
                    axisLegendPill("Y", color: TransformAxis.y.color)
                    axisLegendPill("Z", color: TransformAxis.z.color)
                    Text(activeAxis == .orbit ? "Drag to orbit • Tap part to move" : "Drag canvas to move along \(activeAxis.rawValue)")
                        .font(.caption2)
                        .foregroundStyle(BlueprintTheme.textSecondary)
                }
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(BlueprintTheme.panel.opacity(0.75))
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
                    xyzInspectorBar(part: part, index: idx, def: def)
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
    private func xyzInspectorBar(part: PlacedPart, index: Int, def: PartDefinition) -> some View {
        VStack(spacing: 8) {
            // Header row: Name + Symmetry + Reset + Delete
            HStack(spacing: 8) {
                VStack(alignment: .leading, spacing: 1) {
                    Text(def.name)
                        .font(.caption.bold())
                        .foregroundStyle(BlueprintTheme.comYellow)
                    Text(String(format: "Slot %d • X:%+.2f Y:%+.2f Z:%+.2fm", index + 1, part.offsetX, part.offsetY, part.offsetZ))
                        .font(.system(size: 10, weight: .medium, design: .monospaced))
                        .foregroundStyle(BlueprintTheme.textSecondary)
                }

                Spacer()

                if def.category == .fin {
                    Menu {
                        ForEach([2, 3, 4], id: \.self) { count in
                            Button("\(count)x Fins") {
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
                        step: 0.05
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
        .overlay(RoundedRectangle(cornerRadius: 14).stroke(BlueprintTheme.comYellow.opacity(0.65), lineWidth: 1))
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
    let onDragAxisBegan: (UUID) -> Void
    let onDragAxisChanged: (UUID, TransformAxis, Double) -> Void

    func makeCoordinator() -> Coordinator {
        Coordinator(parent: self)
    }

    func makeUIView(context: Context) -> SCNView {
        let scnView = SCNView()
        scnView.scene = context.coordinator.scene
        scnView.allowsCameraControl = true
        scnView.autoenablesDefaultLighting = false
        scnView.antialiasingMode = .multisampling4X
        scnView.backgroundColor = UIColor(red: 0.04, green: 0.08, blue: 0.14, alpha: 1)

        let tap = UITapGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleTap(_:)))
        scnView.addGestureRecognizer(tap)

        let pan = UIPanGestureRecognizer(target: context.coordinator, action: #selector(Coordinator.handleAxisPan(_:)))
        pan.maximumNumberOfTouches = 1
        scnView.addGestureRecognizer(pan)
        context.coordinator.axisPanGesture = pan

        context.coordinator.rebuildRocket(design: design, stats: stats, catalog: catalog, selectedId: selectedPartId, activeAxis: activeAxis)
        return scnView
    }

    func updateUIView(_ scnView: SCNView, context: Context) {
        context.coordinator.parent = self
        let isOrbiting = (activeAxis == .orbit || selectedPartId == nil)
        scnView.allowsCameraControl = isOrbiting
        context.coordinator.axisPanGesture?.isEnabled = !isOrbiting
        context.coordinator.rebuildRocket(design: design, stats: stats, catalog: catalog, selectedId: selectedPartId, activeAxis: activeAxis)
    }

    final class Coordinator: NSObject {
        var parent: Rocket3DSceneView
        let scene = SCNScene()
        private let rocketRoot = SCNNode()
        private let markerRoot = SCNNode()
        private let gizmoRoot = SCNNode()
        private let cameraNode = SCNNode()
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
            camera.zFar = 200
            camera.fieldOfView = 42
            cameraNode.camera = camera
            cameraNode.position = SCNVector3(4.2, 3.2, 6.2)
            cameraNode.look(at: SCNVector3(0, 1.8, 0))
            scene.rootNode.addChildNode(cameraNode)

            // Studio lighting
            let ambient = SCNNode()
            ambient.light = SCNLight()
            ambient.light?.type = .ambient
            ambient.light?.intensity = 450
            ambient.light?.color = UIColor(red: 0.65, green: 0.80, blue: 1.0, alpha: 1)
            scene.rootNode.addChildNode(ambient)

            let key = SCNNode()
            key.light = SCNLight()
            key.light?.type = .directional
            key.light?.intensity = 1000
            key.light?.color = UIColor.white
            key.eulerAngles = SCNVector3(-Float.pi / 4, Float.pi / 4, 0)
            scene.rootNode.addChildNode(key)

            let rim = SCNNode()
            rim.light = SCNLight()
            rim.light?.type = .directional
            rim.light?.intensity = 550
            rim.light?.color = UIColor(red: 0.22, green: 0.78, blue: 0.98, alpha: 1)
            rim.eulerAngles = SCNVector3(0, -Float.pi * 0.75, 0)
            scene.rootNode.addChildNode(rim)

            // Blueprint grid floor at Y = 0
            scene.rootNode.addChildNode(makeFloorGrid())
            // World origin XYZ triad
            scene.rootNode.addChildNode(makeAxisArrow(axis: .x, length: 1.4, radius: 0.018))
            scene.rootNode.addChildNode(makeAxisArrow(axis: .y, length: 1.4, radius: 0.018))
            scene.rootNode.addChildNode(makeAxisArrow(axis: .z, length: 1.4, radius: 0.018))

            scene.rootNode.addChildNode(rocketRoot)
            scene.rootNode.addChildNode(markerRoot)
            scene.rootNode.addChildNode(gizmoRoot)
        }

        private func makeFloorGrid() -> SCNNode {
            let container = SCNNode()
            let size = 10
            let lineMat = SCNMaterial()
            lineMat.diffuse.contents = UIColor(red: 0.14, green: 0.34, blue: 0.56, alpha: 0.55)
            lineMat.lightingModel = .constant

            for i in -size...size {
                let pos = Float(i) * 0.5
                let xLine = SCNBox(width: CGFloat(size), height: 0.004, length: 0.008, chamferRadius: 0)
                xLine.materials = [lineMat]
                let xNode = SCNNode(geometry: xLine)
                xNode.position = SCNVector3(0, 0, pos)
                container.addChildNode(xNode)

                let zLine = SCNBox(width: 0.008, height: 0.004, length: CGFloat(size), chamferRadius: 0)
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

        func rebuildRocket(
            design: RocketDesign,
            stats: RocketStats,
            catalog: PartCatalog,
            selectedId: UUID?,
            activeAxis: TransformAxis
        ) {
            rocketRoot.childNodes.forEach { $0.removeFromParentNode() }
            markerRoot.childNodes.forEach { $0.removeFromParentNode() }
            gizmoRoot.childNodes.forEach { $0.removeFromParentNode() }

            let totalHeight = max(stats.totalHeight, 1.0)
            var cursorTop = totalHeight
            var selectedWorldPos: SCNVector3?

            for placed in design.parts {
                guard let def = catalog.part(id: placed.partId) else { continue }
                let h = def.height
                let midY = cursorTop - h * 0.5
                cursorTop -= h

                let isSelected = (placed.id == selectedId)
                let node = makePartNode(placed: placed, def: def, isSelected: isSelected)
                node.name = placed.id.uuidString
                node.position = SCNVector3(
                    Float(placed.offsetX),
                    Float(midY + placed.offsetY),
                    Float(placed.offsetZ)
                )
                rocketRoot.addChildNode(node)

                if isSelected {
                    selectedWorldPos = node.position
                }
            }

            // 3D CoM Marker (Yellow Sphere)
            let comY = Float(max(0.0, totalHeight - stats.centerOfMassWet))
            let comSphere = SCNSphere(radius: 0.085)
            let comMat = SCNMaterial()
            comMat.diffuse.contents = UIColor(red: 0.98, green: 0.78, blue: 0.18, alpha: 1)
            comMat.emission.contents = UIColor(red: 0.98, green: 0.78, blue: 0.18, alpha: 0.45)
            comSphere.materials = [comMat]
            let comNode = SCNNode(geometry: comSphere)
            comNode.position = SCNVector3(Float(stats.referenceDiameter * 0.85), comY, 0)
            markerRoot.addChildNode(comNode)

            // 3D CoP Marker (Red Sphere)
            let cpY = Float(max(0.0, totalHeight - stats.centerOfPressure))
            let cpSphere = SCNSphere(radius: 0.085)
            let cpMat = SCNMaterial()
            cpMat.diffuse.contents = UIColor(red: 0.98, green: 0.34, blue: 0.34, alpha: 1)
            cpMat.emission.contents = UIColor(red: 0.98, green: 0.34, blue: 0.34, alpha: 0.45)
            cpSphere.materials = [cpMat]
            let cpNode = SCNNode(geometry: cpSphere)
            cpNode.position = SCNVector3(Float(-stats.referenceDiameter * 0.85), cpY, 0)
            markerRoot.addChildNode(cpNode)

            // Selected part XYZ gizmo
            if let pos = selectedWorldPos {
                let gizmo = SCNNode()
                gizmo.position = pos
                for axis in [TransformAxis.x, .y, .z] {
                    let isHighlighted = (axis == activeAxis)
                    let arrow = makeAxisArrow(
                        axis: axis,
                        length: isHighlighted ? 1.15 : 0.75,
                        radius: isHighlighted ? 0.028 : 0.018,
                        highlight: isHighlighted
                    )
                    gizmo.addChildNode(arrow)
                }
                gizmoRoot.addChildNode(gizmo)
            }
        }

        private func makePartNode(placed: PlacedPart, def: PartDefinition, isSelected: Bool) -> SCNNode {
            let group = SCNNode()
            let r = CGFloat(def.diameter * 0.5)
            let h = CGFloat(def.height)

            func styledMaterial(_ base: UIColor) -> SCNMaterial {
                let mat = SCNMaterial()
                mat.diffuse.contents = base
                mat.metalness.contents = 0.25
                mat.roughness.contents = 0.45
                if isSelected {
                    mat.emission.contents = UIColor(red: 0.98, green: 0.78, blue: 0.18, alpha: 0.5)
                }
                return mat
            }

            let partIdTag = placed.id.uuidString

            switch def.category {
            case .nose:
                let cone = SCNCone(topRadius: 0.004, bottomRadius: r, height: h)
                cone.materials = [styledMaterial(UIColor(red: 0.85, green: 0.93, blue: 1.0, alpha: 1))]
                let child = SCNNode(geometry: cone)
                child.name = partIdTag
                group.addChildNode(child)

            case .chute:
                let cyl = SCNCylinder(radius: r, height: h)
                cyl.materials = [styledMaterial(UIColor.systemOrange)]
                let child = SCNNode(geometry: cyl)
                child.name = partIdTag
                group.addChildNode(child)

            case .tank:
                let cyl = SCNCylinder(radius: r, height: h)
                cyl.materials = [styledMaterial(UIColor(red: 0.72, green: 0.82, blue: 0.93, alpha: 1))]
                let child = SCNNode(geometry: cyl)
                child.name = partIdTag
                group.addChildNode(child)

            case .decoupler:
                let cyl = SCNCylinder(radius: r * 1.05, height: h)
                cyl.materials = [styledMaterial(UIColor.systemYellow)]
                let child = SCNNode(geometry: cyl)
                child.name = partIdTag
                group.addChildNode(child)

            case .fin:
                let core = SCNCylinder(radius: r, height: h)
                core.materials = [styledMaterial(UIColor(red: 0.16, green: 0.24, blue: 0.36, alpha: 1))]
                let coreNode = SCNNode(geometry: core)
                coreNode.name = partIdTag
                group.addChildNode(coreNode)

                let finCount = max(2, min(4, placed.symmetry))
                let finSpan = r * 1.65
                let finMat = styledMaterial(UIColor(red: 0.22, green: 0.78, blue: 0.98, alpha: 1))

                let path = UIBezierPath()
                path.move(to: CGPoint(x: 0, y: h * 0.45))
                path.addLine(to: CGPoint(x: finSpan, y: -h * 0.25))
                path.addLine(to: CGPoint(x: finSpan, y: -h * 0.5))
                path.addLine(to: CGPoint(x: 0, y: -h * 0.5))
                path.close()

                let finGeo = SCNShape(path: path, extrusionDepth: 0.028)
                finGeo.materials = [finMat]

                for i in 0..<finCount {
                    let angle = Float(i) * (2.0 * Float.pi / Float(finCount))
                    let holder = SCNNode()
                    holder.eulerAngles = SCNVector3(0, angle, 0)
                    let finNode = SCNNode(geometry: finGeo)
                    finNode.name = partIdTag
                    finNode.position = SCNVector3(Float(r * 0.92), 0, -0.014)
                    holder.addChildNode(finNode)
                    group.addChildNode(holder)
                }

            case .engine:
                let bell = SCNCone(topRadius: r * 0.42, bottomRadius: r * 0.78, height: h)
                bell.materials = [styledMaterial(UIColor(white: 0.32, alpha: 1))]
                let child = SCNNode(geometry: bell)
                child.name = partIdTag
                group.addChildNode(child)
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
            let scale = 0.012

            switch gesture.state {
            case .began:
                parent.onDragAxisBegan(selectedId)
            case .changed:
                let delta: Double
                switch parent.activeAxis {
                case .x: delta = Double(translation.x) * scale
                case .y: delta = -Double(translation.y) * scale
                case .z: delta = Double(translation.y) * scale
                case .orbit: delta = 0
                }
                parent.onDragAxisChanged(selectedId, parent.activeAxis, delta)
            default:
                break
            }
        }
    }
}
