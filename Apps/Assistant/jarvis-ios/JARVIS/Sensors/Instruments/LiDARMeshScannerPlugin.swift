import SwiftUI
import Combine
import Foundation
import ARKit
import ModelIO
import MetalKit
import QuickLook
import UIKit
import simd

enum MeshExportFormat: String, CaseIterable, Identifiable {
    case usdz = "USDZ"
    case obj = "OBJ"
    case stl = "STL"
    var id: String { rawValue }
    var ext: String { rawValue.lowercased() }
}

@MainActor
final class LiDARMeshScannerPlugin: NSObject, InstrumentPlugin, ObservableObject {
    let id = "plugin.lidarMesh"
    let title = "LiDAR 3D Mesh & Room Scanner"
    let subtitle = "Triangulated ARMeshAnchor capture with OBJ, STL & Quick Look USDZ export"
    let icon = "cube.transparent"
    let accent = LabTheme.teal
    let category = InstrumentCategory.opticsVision

    let infoOverview = "Captures real-time triangulated 3D architectural meshes using ARKit Scene Reconstruction (.meshWithClassification) on LiDAR-equipped iPhones and exports watertight/triangulated geometry as .obj, binary .stl, or .usdz viewable natively in Apple Quick Look."
    let hardwareSource = "ARKit ARWorldTrackingConfiguration (.meshWithClassification) | ModelIO | QuickLook"
    let usageTips = "Tap Start Mesh Scan and pan slowly across walls, furniture, or objects. Tap Export Mesh to generate OBJ, STL, or USDZ, then tap Quick Look to inspect in 3D/AR."

    @Published var isSupported: Bool = false
    @Published var isScanning: Bool = false
    @Published var anchorCount: Int = 0
    @Published var vertexCount: Int = 0
    @Published var faceCount: Int = 0
    @Published var selectedFormat: MeshExportFormat = .usdz
    @Published var exportedURL: URL? = nil
    @Published var statusText: String = "LiDAR Mesh Standby"
    @Published var showQuickLook: Bool = false

    let session = ARSession()
    private var meshAnchors: [UUID: ARMeshAnchor] = [:]

    override init() {
        super.init()
        isSupported = ARWorldTrackingConfiguration.supportsSceneReconstruction(.mesh)
        session.delegate = self
    }

    func toggleScan(context: SharedSensorContext) {
        if isScanning { pause() } else { startScan(context: context) }
    }

    func startScan(context: SharedSensorContext) {
        guard isSupported else {
            statusText = "LiDAR Scene Reconstruction unavailable"
            return
        }
        context.pauseConflictingCameras()
        meshAnchors.removeAll()
        exportedURL = nil
        anchorCount = 0
        vertexCount = 0
        faceCount = 0

        let cfg = ARWorldTrackingConfiguration()
        cfg.sceneReconstruction = ARWorldTrackingConfiguration.supportsSceneReconstruction(.meshWithClassification)
            ? .meshWithClassification
            : .mesh
        cfg.planeDetection = [.horizontal, .vertical]
        session.run(cfg, options: [.resetTracking, .removeExistingAnchors])
        isScanning = true
        statusText = "Scanning 3D mesh..."
    }

    func exportMesh() {
        let anchors = Array(meshAnchors.values)
        guard !anchors.isEmpty else {
            statusText = "No mesh triangles captured yet"
            return
        }
        let format = selectedFormat
        statusText = "Exporting \(format.rawValue)..."

        var allVertices: [SIMD3<Float>] = []
        var allTriangles: [(UInt32, UInt32, UInt32)] = []

        for anchor in anchors {
            let geom = anchor.geometry
            let transform = anchor.transform
            let vSource = geom.vertices
            let fSource = geom.faces
            let baseIdx = UInt32(allVertices.count)

            for i in 0..<vSource.count {
                let ptr = vSource.buffer.contents().advanced(by: vSource.offset + i * vSource.stride)
                let localPos = ptr.assumingMemoryBound(to: SIMD3<Float>.self).pointee
                let world4 = transform * SIMD4<Float>(localPos.x, localPos.y, localPos.z, 1.0)
                allVertices.append(SIMD3<Float>(world4.x, world4.y, world4.z))
            }

            let bytesPerIndex = fSource.bytesPerIndex
            for f in 0..<fSource.count {
                let facePtr = fSource.buffer.contents().advanced(by: f * fSource.indexCountPerPrimitive * bytesPerIndex)
                func readIdx(_ offset: Int) -> UInt32 {
                    if bytesPerIndex == 4 {
                        return facePtr.advanced(by: offset * 4).assumingMemoryBound(to: UInt32.self).pointee
                    } else {
                        return UInt32(facePtr.advanced(by: offset * 2).assumingMemoryBound(to: UInt16.self).pointee)
                    }
                }
                if fSource.indexCountPerPrimitive >= 3 {
                    allTriangles.append((baseIdx + readIdx(0), baseIdx + readIdx(1), baseIdx + readIdx(2)))
                }
            }
        }

        let dir = LocalLogLibraryManager.logsDirectoryURL()
        let stamp = Int(Date().timeIntervalSince1970)
        let outURL = dir.appendingPathComponent("lidar_mesh_\(stamp).\(format.ext)")

        Task.detached(priority: .userInitiated) {
            let ok: Bool
            switch format {
            case .obj:
                ok = Self.writeOBJ(vertices: allVertices, triangles: allTriangles, to: outURL)
            case .stl:
                ok = Self.writeBinarySTL(vertices: allVertices, triangles: allTriangles, to: outURL)
            case .usdz:
                let tmpObj = dir.appendingPathComponent("lidar_mesh_\(stamp)_tmp.obj")
                if Self.writeOBJ(vertices: allVertices, triangles: allTriangles, to: tmpObj) {
                    let asset = MDLAsset(url: tmpObj)
                    ok = (try? asset.export(to: outURL)) != nil
                    try? FileManager.default.removeItem(at: tmpObj)
                } else {
                    ok = false
                }
            }
            await MainActor.run {
                if ok {
                    self.exportedURL = outURL
                    self.statusText = "Exported \(outURL.lastPathComponent) (\(allTriangles.count) tris)"
                } else {
                    self.statusText = "Mesh export failed"
                }
            }
        }
    }

    nonisolated private static func writeOBJ(vertices: [SIMD3<Float>], triangles: [(UInt32, UInt32, UInt32)], to url: URL) -> Bool {
        var out = "# iPhone Sensor Hub LiDAR Mesh\n"
        out.reserveCapacity(vertices.count * 28 + triangles.count * 24)
        for v in vertices {
            out += String(format: "v %.5f %.5f %.5f\n", v.x, v.y, v.z)
        }
        for t in triangles {
            out += "f \(t.0 + 1) \(t.1 + 1) \(t.2 + 1)\n"
        }
        return (try? out.write(to: url, atomically: true, encoding: .utf8)) != nil
    }

    nonisolated private static func writeBinarySTL(vertices: [SIMD3<Float>], triangles: [(UInt32, UInt32, UInt32)], to url: URL) -> Bool {
        var data = Data(count: 80)
        var count = UInt32(triangles.count).littleEndian
        withUnsafeBytes(of: &count) { data.append(contentsOf: $0) }
        var zeroAttr: UInt16 = 0
        for t in triangles {
            let a = vertices[Int(t.0)]
            let b = vertices[Int(t.1)]
            let c = vertices[Int(t.2)]
            let n = simd_normalize(simd_cross(b - a, c - a))
            func appendVec(_ v: SIMD3<Float>) {
                var fx = v.x.bitPattern.littleEndian
                var fy = v.y.bitPattern.littleEndian
                var fz = v.z.bitPattern.littleEndian
                withUnsafeBytes(of: &fx) { data.append(contentsOf: $0) }
                withUnsafeBytes(of: &fy) { data.append(contentsOf: $0) }
                withUnsafeBytes(of: &fz) { data.append(contentsOf: $0) }
            }
            appendVec(n.x.isNaN ? SIMD3<Float>(0, 1, 0) : n)
            appendVec(a)
            appendVec(b)
            appendVec(c)
            withUnsafeBytes(of: &zeroAttr) { data.append(contentsOf: $0) }
        }
        return (try? data.write(to: url)) != nil
    }

    func pause() {
        session.pause()
        isScanning = false
        statusText = isSupported ? "Mesh Scanner Standby" : "LiDAR Unsupported"
    }

    func resume() {}

    func makeBody(compact: Bool, context: SharedSensorContext) -> AnyView {
        AnyView(LiDARMeshScannerView(plugin: self, context: context, compact: compact))
    }
}

extension LiDARMeshScannerPlugin: ARSessionDelegate {
    nonisolated func session(_ session: ARSession, didAdd anchors: [ARAnchor]) {
        let meshes = anchors.compactMap { $0 as? ARMeshAnchor }
        guard !meshes.isEmpty else { return }
        Task { @MainActor [weak self] in
            self?.mergeAnchors(meshes)
        }
    }

    nonisolated func session(_ session: ARSession, didUpdate anchors: [ARAnchor]) {
        let meshes = anchors.compactMap { $0 as? ARMeshAnchor }
        guard !meshes.isEmpty else { return }
        Task { @MainActor [weak self] in
            self?.mergeAnchors(meshes)
        }
    }

    private func mergeAnchors(_ meshes: [ARMeshAnchor]) {
        for m in meshes { meshAnchors[m.identifier] = m }
        anchorCount = meshAnchors.count
        var v = 0
        var f = 0
        for m in meshAnchors.values {
            v += m.geometry.vertices.count
            f += m.geometry.faces.count
        }
        vertexCount = v
        faceCount = f
    }
}

private struct ARMeshPreviewRepresentable: UIViewRepresentable {
    let session: ARSession
    func makeUIView(context: Context) -> ARSCNView {
        let view = ARSCNView()
        view.session = session
        view.debugOptions = [.showWireframe]
        return view
    }
    func updateUIView(_ uiView: ARSCNView, context: Context) {}
}

private struct QuickLookSheet: UIViewControllerRepresentable {
    let url: URL
    func makeCoordinator() -> Coordinator { Coordinator(url: url) }
    func makeUIViewController(context: Context) -> QLPreviewController {
        let c = QLPreviewController()
        c.dataSource = context.coordinator
        return c
    }
    func updateUIViewController(_ uiViewController: QLPreviewController, context: Context) {}

    final class Coordinator: NSObject, QLPreviewControllerDataSource {
        let url: URL
        init(url: URL) { self.url = url }
        nonisolated func numberOfPreviewItems(in controller: QLPreviewController) -> Int { 1 }
        nonisolated func previewController(_ controller: QLPreviewController, previewItemAt index: Int) -> QLPreviewItem {
            url as NSURL
        }
    }
}

private struct LiDARMeshScannerView: View {
    @ObservedObject var plugin: LiDARMeshScannerPlugin
    @ObservedObject var context: SharedSensorContext
    let compact: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(plugin.faceCount) Triangles")
                        .font(.system(size: 17, weight: .bold, design: .monospaced))
                        .foregroundStyle(LabTheme.primaryText)
                    Text(plugin.statusText)
                        .font(.system(size: 11))
                        .foregroundStyle(LabTheme.secondaryText)
                        .lineLimit(1)
                }
                Spacer()
                Button(plugin.isScanning ? "Stop" : "Scan Mesh") {
                    plugin.toggleScan(context: context)
                }
                .font(.system(size: 12, weight: .bold))
                .padding(.horizontal, 12)
                .frame(minHeight: 38)
                .background(plugin.isScanning ? LabTheme.crimson.opacity(0.14) : LabTheme.teal.opacity(0.14))
                .foregroundStyle(plugin.isScanning ? LabTheme.crimson : LabTheme.teal)
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .disabled(!plugin.isSupported)
            }

            HStack(spacing: 10) {
                MetricCell(label: "ANCHORS", value: "\(plugin.anchorCount)")
                MetricCell(label: "VERTICES", value: "\(plugin.vertexCount)")
                MetricCell(label: "FACES", value: "\(plugin.faceCount)")
            }

            if !compact {
                if plugin.isScanning {
                    ARMeshPreviewRepresentable(session: plugin.session)
                        .frame(height: 160)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                }

                Picker("Export", selection: $plugin.selectedFormat) {
                    ForEach(MeshExportFormat.allCases) { f in
                        Text(f.rawValue).tag(f)
                    }
                }
                .pickerStyle(.segmented)

                HStack(spacing: 8) {
                    Button("Export \(plugin.selectedFormat.rawValue)") { plugin.exportMesh() }
                        .font(.system(size: 12, weight: .bold))
                        .frame(maxWidth: .infinity, minHeight: 38)
                        .background(LabTheme.cobalt.opacity(0.14))
                        .foregroundStyle(LabTheme.cobalt)
                        .clipShape(RoundedRectangle(cornerRadius: 8))

                    if let url = plugin.exportedURL {
                        Button("Quick Look") { plugin.showQuickLook = true }
                            .font(.system(size: 12, weight: .bold))
                            .padding(.horizontal, 12)
                            .frame(minHeight: 38)
                            .background(LabTheme.emerald.opacity(0.14))
                            .foregroundStyle(LabTheme.emerald)
                            .clipShape(RoundedRectangle(cornerRadius: 8))

                        ShareLink(item: url) {
                            Image(systemName: "square.and.arrow.up")
                                .font(.system(size: 14, weight: .bold))
                                .frame(width: 38, height: 38)
                                .background(LabTheme.wellSurface)
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                        }
                    }
                }
            }
        }
        .sheet(isPresented: $plugin.showQuickLook) {
            if let url = plugin.exportedURL {
                QuickLookSheet(url: url)
            }
        }
    }
}
