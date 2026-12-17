import SwiftUI
import Combine
import Foundation
import ARKit
import SceneKit
import AVFoundation
import ModelIO
import simd
import UIKit

// MARK: - Unified LiDAR 3D Mesh Scanner & AR Precision Caliper Plugin

enum LiDARARTab: String, CaseIterable, Identifiable {
    case mesh = "3D Mesh Scan"
    case caliper = "AR Caliper"
    var id: String { rawValue }
}

enum MeshExportFormat: String, CaseIterable, Identifiable {
    case obj = "OBJ"
    case stl = "STL"
    case usdz = "USDZ"
    var id: String { rawValue }
    nonisolated var ext: String { rawValue.lowercased() }
}

@MainActor
final class LiDARARMeasurePlugin: NSObject, ObservableObject, InstrumentPlugin, ARSessionDelegate {
    let id = "plugin.lidarARMeasure"
    let title = "LiDAR Mesh & AR Caliper"
    let subtitle = "3D Room Mesh (.obj/.stl/.usdz) & 3D Measure"
    let icon = "cube.transparent"
    let accent = LabTheme.teal
    let category: InstrumentCategory = .opticsVision
    let infoOverview = "Combines ARKit LiDAR wireframe room-mesh reconstruction (with live SceneKit wireframe overlay and background OBJ/STL/USDZ export) and precision AR point-to-point caliper, perimeter, Newell polygon area, and extruded volume measurement with visible 3D pins."
    let hardwareSource = "ARKit ARMeshAnchor + Raycast | SceneKit Wireframe & Markers | ModelIO"
    let usageTips = "Requires an iPhone Pro with LiDAR for Mesh Scan; AR Caliper uses LiDAR depth or raycast plane fallback. Both modes share a single ARSession."
    var shouldResumeAfterMasterPause: Bool { false }
    var isRunning: Bool { isSessionActive }

    @Published var activeTab: LiDARARTab = .mesh {
        didSet {
            if isSessionActive && oldValue != activeTab {
                startSession(for: activeTab)
            }
        }
    }
    @Published var isSessionActive: Bool = false
    @Published var statusText: String = "LiDAR & AR Measure Standby"

    // Mesh state
    @Published var anchorCount: Int = 0
    @Published var vertexCount: Int = 0
    @Published var faceCount: Int = 0
    @Published var isExporting: Bool = false
    @Published var exportedURL: URL? = nil

    // Caliper state
    @Published var liveAimDistanceM: Float? = nil
    @Published var points: [SIMD3<Float>] = []
    @Published var segmentLengthM: Float = 0
    @Published var totalPerimeterM: Float = 0
    @Published var areaM2: Float = 0
    @Published var extrudeHeightM: Double = 1.0

    let arView = ARSCNView(frame: .zero)
    private var meshAnchors: [UUID: ARMeshAnchor] = [:]
    private var meshNodes: [UUID: SCNNode] = [:]
    private var caliperPinNodes: [SCNNode] = []
    private var caliperLineNodes: [SCNNode] = []
    private nonisolated let frameTickLock = NSLock()
    private nonisolated(unsafe) var lastFrameTick: CFTimeInterval = 0
    private var sessionGeneration: Int = 0
    private weak var boundContext: SharedSensorContext?

    override init() {
        super.init()
        arView.autoenablesDefaultLighting = true
        arView.session.delegate = self
    }

    func toggleSession() {
        if isSessionActive { pause() } else { startSession(for: activeTab) }
    }

    func startSession(for tab: LiDARARTab) {
        guard ARWorldTrackingConfiguration.isSupported else {
            statusText = "ARKit World Tracking unavailable"
            return
        }
        sessionGeneration &+= 1
        let gen = sessionGeneration

        boundContext?.acquireResources([.camera], ownerID: id, label: tab == .mesh ? "LiDAR Mesh" : "AR Caliper") { [weak self] in
            self?.pause()
        }

        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            launchAR(tab: tab, generation: gen)
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { granted in
                Task { @MainActor [weak self] in
                    guard let self, self.sessionGeneration == gen else { return }
                    if granted { self.launchAR(tab: tab, generation: gen) }
                    else {
                        self.statusText = "Camera permission denied"
                        self.boundContext?.releaseResources(ownerID: self.id)
                    }
                }
            }
        default:
            statusText = "Enable Camera access in Settings"
            boundContext?.releaseResources(ownerID: id)
        }
    }

    private func launchAR(tab: LiDARARTab, generation gen: Int) {
        SharedCameraQueue.queue.async { [weak self] in
            Task { @MainActor [weak self] in
                guard let self, self.sessionGeneration == gen else { return }
                let cfg = ARWorldTrackingConfiguration()
                if tab == .mesh {
                    guard ARWorldTrackingConfiguration.supportsSceneReconstruction(.mesh) else {
                        self.statusText = "LiDAR Scene Reconstruction requires iPhone Pro"
                        self.isSessionActive = false
                        self.boundContext?.releaseResources(ownerID: self.id)
                        return
                    }
                    cfg.sceneReconstruction = .meshWithClassification
                } else {
                    cfg.planeDetection = [.horizontal, .vertical]
                    if ARWorldTrackingConfiguration.supportsFrameSemantics(.sceneDepth) {
                        cfg.frameSemantics = .sceneDepth
                    }
                }
                self.arView.session.run(cfg, options: [.resetTracking, .removeExistingAnchors])
                self.clearMeshNodes()
                self.clearCaliperNodes()
                self.isSessionActive = true
                self.boundContext?.setPluginActive(self.id, isActive: true)
                self.statusText = tab == .mesh ? "Scanning 3D mesh — pan slowly around room" : "Aim crosshair and tap Drop Point"
            }
        }
    }

    func pause() {
        sessionGeneration &+= 1
        arView.session.pause()
        isSessionActive = false
        liveAimDistanceM = nil
        statusText = "LiDAR & AR Measure Standby"
        boundContext?.setPluginActive(id, isActive: false)
        boundContext?.releaseResources(ownerID: id)
    }

    func resume() {}

    // MARK: Mesh Actions

    func clearMesh() {
        meshAnchors.removeAll()
        clearMeshNodes()
        anchorCount = 0; vertexCount = 0; faceCount = 0
        exportedURL = nil
        statusText = isSessionActive ? "Mesh cleared — continue scanning" : "Mesh cleared"
    }

    private func clearMeshNodes() {
        for n in meshNodes.values { n.removeFromParentNode() }
        meshNodes.removeAll()
    }

    func exportMesh(format: MeshExportFormat) {
        guard !isExporting, !meshAnchors.isEmpty else {
            statusText = "Scan mesh geometry before exporting"
            return
        }
        isExporting = true
        statusText = "Exporting .\(format.ext)..."
        let snapshots = Array(meshAnchors.values)

        // Extract vertex/triangle arrays synchronously on background-safe copy
        var vertices: [SIMD3<Float>] = []
        var triangles: [(Int, Int, Int)] = []
        var offset = 0
        for anchor in snapshots {
            let geom = anchor.geometry
            let tf = anchor.transform
            let vCount = geom.vertices.count
            for i in 0..<vCount {
                let raw = geom.vertices.buffer.contents()
                    .advanced(by: geom.vertices.offset + i * geom.vertices.stride)
                    .loadUnaligned(as: SIMD3<Float>.self)
                let wp = tf * SIMD4<Float>(raw.x, raw.y, raw.z, 1.0)
                vertices.append(SIMD3<Float>(wp.x, wp.y, wp.z))
            }
            let fCount = geom.faces.count
            let idxPtr = geom.faces.buffer.contents()
            let bytesPerIdx = geom.faces.bytesPerIndex
            for f in 0..<fCount {
                let base = f * 3 * bytesPerIdx
                func readIdx(_ k: Int) -> Int {
                    let p = idxPtr.advanced(by: base + k * bytesPerIdx)
                    return bytesPerIdx == 4 ? Int(p.loadUnaligned(as: UInt32.self)) : Int(p.loadUnaligned(as: UInt16.self))
                }
                let a = readIdx(0) + offset
                let b = readIdx(1) + offset
                let c = readIdx(2) + offset
                if a < vertices.count && b < vertices.count && c < vertices.count {
                    triangles.append((a, b, c))
                }
            }
            offset += vCount
        }

        let vertsCopy = vertices
        let trisCopy = triangles
        let stamp = Int(Date().timeIntervalSince1970 * 1000)

        Task.detached(priority: .userInitiated) { [weak self] in
            let dir = LocalLogLibraryManager.logsDirectoryURL()
            let outURL = dir.appendingPathComponent("lidar_mesh_\(stamp).\(format.ext)")
            var ok = false
            var errNote = "Export failed"

            switch format {
            case .obj:
                ok = Self.writeOBJ(vertices: vertsCopy, triangles: trisCopy, to: outURL)
            case .stl:
                ok = Self.writeBinarySTL(vertices: vertsCopy, triangles: trisCopy, to: outURL)
            case .usdz:
                let tmpObj = dir.appendingPathComponent("tmp_\(stamp).obj")
                defer { try? FileManager.default.removeItem(at: tmpObj) }
                if Self.writeOBJ(vertices: vertsCopy, triangles: trisCopy, to: tmpObj) {
                    let asset = MDLAsset(url: tmpObj)
                    if MDLAsset.canExportFileExtension("usdz") {
                        do {
                            try asset.export(to: outURL)
                            ok = true
                        } catch {
                            errNote = "USDZ export error: \(error.localizedDescription)"
                        }
                    } else {
                        errNote = "USDZ export unsupported by ModelIO here — try OBJ/STL"
                    }
                }
            }

            let didSucceed = ok
            let finalErr = errNote
            await MainActor.run { [weak self] in
                guard let self else { return }
                self.isExporting = false
                if didSucceed {
                    self.exportedURL = outURL
                    self.statusText = "Exported \(outURL.lastPathComponent) (\(trisCopy.count) faces)"
                } else {
                    self.statusText = finalErr
                }
            }
        }
    }

    nonisolated private static func writeOBJ(vertices: [SIMD3<Float>], triangles: [(Int, Int, Int)], to url: URL) -> Bool {
        var out = "# iPhone Sensor Hub LiDAR Mesh\n"
        out.reserveCapacity(vertices.count * 26 + triangles.count * 22)
        for v in vertices {
            out += "v \(v.x) \(v.y) \(v.z)\n"
        }
        for (a, b, c) in triangles {
            out += "f \(a + 1) \(b + 1) \(c + 1)\n"
        }
        return (try? out.write(to: url, atomically: true, encoding: .utf8)) != nil
    }

    nonisolated private static func writeBinarySTL(vertices: [SIMD3<Float>], triangles: [(Int, Int, Int)], to url: URL) -> Bool {
        var data = Data(count: 84)
        var count = UInt32(triangles.count).littleEndian
        data.replaceSubrange(80..<84, with: Data(bytes: &count, count: 4))
        data.reserveCapacity(84 + triangles.count * 50)
        for (a, b, c) in triangles {
            guard a < vertices.count, b < vertices.count, c < vertices.count else { continue }
            let va = vertices[a], vb = vertices[b], vc = vertices[c]
            let nRaw = simd_cross(vb - va, vc - va)
            let len = simd_length(nRaw)
            let n = (len.isFinite && len > 1e-8) ? (nRaw / len) : SIMD3<Float>(0, 0, 1)
            for vec in [n, va, vb, vc] {
                var fx = vec.x, fy = vec.y, fz = vec.z
                data.append(contentsOf: withUnsafeBytes(of: &fx) { Array($0) })
                data.append(contentsOf: withUnsafeBytes(of: &fy) { Array($0) })
                data.append(contentsOf: withUnsafeBytes(of: &fz) { Array($0) })
            }
            data.append(contentsOf: [0, 0])
        }
        return (try? data.write(to: url)) != nil
    }

    // MARK: Caliper Actions

    func dropPoint() {
        guard isSessionActive else {
            statusText = "Start AR session first"
            return
        }
        let center = CGPoint(x: arView.bounds.midX, y: arView.bounds.midY)
        var worldPt: SIMD3<Float>? = nil
        if let query = arView.raycastQuery(from: center, allowing: .estimatedPlane, alignment: .any),
           let hit = arView.session.raycast(query).first {
            let c = hit.worldTransform.columns.3
            worldPt = SIMD3<Float>(c.x, c.y, c.z)
        } else if let d = liveAimDistanceM, let frame = arView.session.currentFrame {
            let camTf = frame.camera.transform
            let fwd = -SIMD3<Float>(camTf.columns.2.x, camTf.columns.2.y, camTf.columns.2.z)
            let pos = SIMD3<Float>(camTf.columns.3.x, camTf.columns.3.y, camTf.columns.3.z)
            worldPt = pos + fwd * d
        }
        guard let pt = worldPt else {
            statusText = "No surface detected — point closer to textured plane"
            return
        }
        points.append(pt)
        addCaliperMarker(at: pt, previous: points.count >= 2 ? points[points.count - 2] : nil)
        recomputeGeometry()
    }

    func undoLastPoint() {
        guard !points.isEmpty else { return }
        points.removeLast()
        caliperPinNodes.popLast()?.removeFromParentNode()
        caliperLineNodes.popLast()?.removeFromParentNode()
        recomputeGeometry()
    }

    func clearPoints() {
        points.removeAll()
        clearCaliperNodes()
        segmentLengthM = 0; totalPerimeterM = 0; areaM2 = 0
        statusText = isSessionActive ? "Points cleared — aim & drop" : "Points cleared"
    }

    private func clearCaliperNodes() {
        caliperPinNodes.forEach { $0.removeFromParentNode() }
        caliperLineNodes.forEach { $0.removeFromParentNode() }
        caliperPinNodes.removeAll()
        caliperLineNodes.removeAll()
    }

    private func addCaliperMarker(at pt: SIMD3<Float>, previous: SIMD3<Float>?) {
        let sphere = SCNSphere(radius: 0.012)
        sphere.firstMaterial?.diffuse.contents = UIColor.systemTeal
        let node = SCNNode(geometry: sphere)
        node.position = SCNVector3(pt.x, pt.y, pt.z)
        arView.scene.rootNode.addChildNode(node)
        caliperPinNodes.append(node)

        if let prev = previous {
            let dist = simd_distance(prev, pt)
            let cyl = SCNCylinder(radius: 0.003, height: CGFloat(dist))
            cyl.firstMaterial?.diffuse.contents = UIColor.white
            let lineNode = SCNNode(geometry: cyl)
            let mid = (prev + pt) * 0.5
            lineNode.position = SCNVector3(mid.x, mid.y, mid.z)
            lineNode.look(at: SCNVector3(pt.x, pt.y, pt.z), up: SCNVector3(0, 1, 0), localFront: SCNVector3(0, 1, 0))
            arView.scene.rootNode.addChildNode(lineNode)
            caliperLineNodes.append(lineNode)
        }
    }

    private func recomputeGeometry() {
        guard points.count >= 2 else {
            segmentLengthM = 0; totalPerimeterM = 0; areaM2 = 0
            return
        }
        segmentLengthM = simd_distance(points[points.count - 2], points[points.count - 1])
        var perim: Float = 0
        for i in 1..<points.count { perim += simd_distance(points[i - 1], points[i]) }
        if points.count >= 3 {
            perim += simd_distance(points.last!, points.first!)
            // Centroid-shifted Newell polygon area
            let centroid = points.reduce(SIMD3<Float>.zero, +) / Float(points.count)
            var sum = SIMD3<Float>.zero
            for i in 0..<points.count {
                let a = points[i] - centroid
                let b = points[(i + 1) % points.count] - centroid
                sum += simd_cross(a, b)
            }
            areaM2 = 0.5 * simd_length(sum)
        } else {
            areaM2 = 0
        }
        totalPerimeterM = perim
    }

    // MARK: ARSessionDelegate

    nonisolated func session(_ session: ARSession, didFailWithError error: Error) {
        let msg = error.localizedDescription
        Task { @MainActor [weak self] in
            self?.statusText = "AR Error: \(msg)"
            self?.pause()
        }
    }

    nonisolated func session(_ session: ARSession, didAdd anchors: [ARAnchor]) {
        handleMeshAnchors(anchors)
    }

    nonisolated func session(_ session: ARSession, didUpdate anchors: [ARAnchor]) {
        handleMeshAnchors(anchors)
    }

    nonisolated func session(_ session: ARSession, didRemove anchors: [ARAnchor]) {
        let ids = anchors.compactMap { ($0 as? ARMeshAnchor)?.identifier }
        guard !ids.isEmpty else { return }
        Task { @MainActor [weak self] in
            guard let self else { return }
            for aid in ids {
                self.meshAnchors.removeValue(forKey: aid)
                self.meshNodes.removeValue(forKey: aid)?.removeFromParentNode()
            }
            self.recountMesh()
        }
    }

    nonisolated private func handleMeshAnchors(_ anchors: [ARAnchor]) {
        let meshList = anchors.compactMap { $0 as? ARMeshAnchor }
        guard !meshList.isEmpty else { return }
        Task { @MainActor [weak self] in
            guard let self, self.isSessionActive, self.activeTab == .mesh else { return }
            for m in meshList {
                self.meshAnchors[m.identifier] = m
                self.updateWireframeNode(for: m)
            }
            self.recountMesh()
        }
    }

    private func updateWireframeNode(for anchor: ARMeshAnchor) {
        let g = anchor.geometry
        let vSrc = SCNGeometrySource(
            buffer: g.vertices.buffer,
            vertexFormat: g.vertices.format,
            semantic: .vertex,
            vertexCount: g.vertices.count,
            dataOffset: g.vertices.offset,
            dataStride: g.vertices.stride
        )
        let fData = Data(bytes: g.faces.buffer.contents(), count: g.faces.buffer.length)
        let elem = SCNGeometryElement(
            data: fData,
            primitiveType: .triangles,
            primitiveCount: g.faces.count,
            bytesPerIndex: g.faces.bytesPerIndex
        )
        let scnGeom = SCNGeometry(sources: [vSrc], elements: [elem])
        let mat = SCNMaterial()
        mat.fillMode = .lines
        mat.diffuse.contents = UIColor(red: 0.04, green: 0.72, blue: 0.75, alpha: 0.78)
        mat.isDoubleSided = true
        scnGeom.materials = [mat]

        if let existing = meshNodes[anchor.identifier] {
            existing.geometry = scnGeom
            existing.simdTransform = anchor.transform
        } else {
            let node = SCNNode(geometry: scnGeom)
            node.simdTransform = anchor.transform
            arView.scene.rootNode.addChildNode(node)
            meshNodes[anchor.identifier] = node
        }
    }

    private func recountMesh() {
        anchorCount = meshAnchors.count
        vertexCount = meshAnchors.values.reduce(0) { $0 + $1.geometry.vertices.count }
        faceCount = meshAnchors.values.reduce(0) { $0 + $1.geometry.faces.count }
    }

    nonisolated func session(_ session: ARSession, didUpdate frame: ARFrame) {
        let now = CACurrentMediaTime()
        frameTickLock.lock()
        let shouldSample = now - lastFrameTick >= 0.1
        if shouldSample { lastFrameTick = now }
        frameTickLock.unlock()
        guard shouldSample else { return }

        var centerDist: Float? = nil
        if let dMap = (frame.smoothedSceneDepth ?? frame.sceneDepth)?.depthMap {
            CVPixelBufferLockBaseAddress(dMap, .readOnly)
            if let base = CVPixelBufferGetBaseAddress(dMap) {
                let w = CVPixelBufferGetWidth(dMap)
                let h = CVPixelBufferGetHeight(dMap)
                let stride = CVPixelBufferGetBytesPerRow(dMap) / MemoryLayout<Float32>.size
                let d = base.advanced(by: ((h / 2) * stride + (w / 2)) * MemoryLayout<Float32>.size).loadUnaligned(as: Float32.self)
                if d.isFinite && d > 0.05 && d < 12.0 { centerDist = d }
            }
            CVPixelBufferUnlockBaseAddress(dMap, .readOnly)
        }

        let measuredDist = centerDist
        Task { @MainActor [weak self] in
            guard let self, self.isSessionActive, self.activeTab == .caliper else { return }
            self.liveAimDistanceM = measuredDist
        }
    }

    func makeBody(compact: Bool, context: SharedSensorContext) -> AnyView {
        boundContext = context
        return AnyView(LiDARARMeasureView(plugin: self, compact: compact))
    }
}

private struct ARSCNContainerView: UIViewRepresentable {
    let view: ARSCNView
    func makeUIView(context: Context) -> ARSCNView { view }
    func updateUIView(_ uiView: ARSCNView, context: Context) {}
}

private struct LiDARARMeasureView: View {
    @ObservedObject var plugin: LiDARARMeasurePlugin
    let compact: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            LabSegmentBar(items: LiDARARTab.allCases, selection: $plugin.activeTab, title: \.rawValue, accent: plugin.accent)

            HStack {
                Text(plugin.statusText)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(LabTheme.secondaryText)
                    .lineLimit(2)
                Spacer()
                Button(plugin.isSessionActive ? "Stop AR" : "Start AR") { plugin.toggleSession() }
                    .buttonStyle(LabActionButtonStyle(color: plugin.isSessionActive ? LabTheme.crimson : LabTheme.teal, isActive: plugin.isSessionActive))
            }

            if !compact {
                ZStack {
                    ARSCNContainerView(view: plugin.arView)
                        .frame(height: 210)
                        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    if plugin.activeTab == .caliper {
                        VStack(spacing: 4) {
                            Image(systemName: "plus")
                                .font(.system(size: 20, weight: .bold))
                                .foregroundStyle(.white)
                            if let d = plugin.liveAimDistanceM {
                                Text(String(format: "%.2f m", d))
                                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 3)
                                    .background(Color.black.opacity(0.72))
                                    .foregroundStyle(.white)
                                    .clipShape(RoundedRectangle(cornerRadius: 6))
                            }
                        }
                    }
                }

                if plugin.activeTab == .mesh {
                    HStack(spacing: 8) {
                        MetricCell(label: "ANCHORS", value: "\(plugin.anchorCount)")
                        MetricCell(label: "VERTICES", value: "\(plugin.vertexCount)")
                        MetricCell(label: "TRIANGLES", value: "\(plugin.faceCount)")
                    }
                    HStack(spacing: 6) {
                        ForEach(MeshExportFormat.allCases) { fmt in
                            Button(fmt.rawValue) { plugin.exportMesh(format: fmt) }
                                .buttonStyle(LabActionButtonStyle(color: LabTheme.cobalt))
                                .disabled(plugin.isExporting || plugin.anchorCount == 0)
                        }
                        Button("Clear") { plugin.clearMesh() }
                            .buttonStyle(LabActionButtonStyle(color: LabTheme.slate))
                    }
                    if let url = plugin.exportedURL {
                        ShareLink(item: url) {
                            Label("Share \(url.lastPathComponent)", systemImage: "square.and.arrow.up")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(LabActionButtonStyle(color: LabTheme.emerald, isActive: true))
                    }
                } else {
                    HStack(spacing: 8) {
                        MetricCell(label: "SEGMENT", value: String(format: "%.3f m", plugin.segmentLengthM))
                        MetricCell(label: "PERIMETER", value: String(format: "%.2f m", plugin.totalPerimeterM))
                        MetricCell(label: "AREA", value: String(format: "%.2f m2", plugin.areaM2))
                    }
                    HStack {
                        Text(String(format: "Extrude Height: %.2f m  (Vol: %.2f m3)", plugin.extrudeHeightM, Double(plugin.areaM2) * plugin.extrudeHeightM))
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(LabTheme.secondaryText)
                    }
                    Slider(value: $plugin.extrudeHeightM, in: 0.1...5.0, step: 0.05)
                    HStack(spacing: 8) {
                        Button("Drop Point (\(plugin.points.count))") { plugin.dropPoint() }
                            .buttonStyle(LabActionButtonStyle(color: LabTheme.teal, isActive: true))
                            .disabled(!plugin.isSessionActive)
                        Button("Undo") { plugin.undoLastPoint() }
                            .buttonStyle(LabActionButtonStyle(color: LabTheme.amber))
                            .disabled(plugin.points.isEmpty)
                        Button("Clear") { plugin.clearPoints() }
                            .buttonStyle(LabActionButtonStyle(color: LabTheme.slate))
                    }
                }
            }
        }
    }
}
