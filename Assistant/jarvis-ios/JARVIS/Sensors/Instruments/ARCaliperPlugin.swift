import SwiftUI
import Combine
import Foundation
import ARKit
import SceneKit
import simd

@MainActor
final class ARCaliperPlugin: NSObject, InstrumentPlugin, ObservableObject {
    let id = "plugin.arCaliper"
    let title = "AR Precision Caliper, Area & Volume"
    let subtitle = "3D LiDAR point-to-point distance, polygon area & extruded room volume"
    let icon = "ruler"
    let accent = LabTheme.amber
    let category = InstrumentCategory.opticsVision

    let infoOverview = "Raycasts into live ARKit LiDAR world space from a center crosshair reticle to drop 3D pins. Two points measure millimeter/centimeter distance; 3+ points calculate planar polygon surface area; setting ceiling height computes room volume."
    let hardwareSource = "ARKit ARWorldTrackingConfiguration | LiDAR Raycasting | Newell 3D Polygon Area"
    let usageTips = "Start AR Caliper, aim the center reticle at a corner, and tap Drop Point. Add 2 points for distance or trace a floor/wall polygon (3+ points) for surface area and volume."

    @Published var isActive: Bool = false
    @Published var points: [SIMD3<Float>] = []
    @Published var liveAimDistanceM: Float? = nil
    @Published var lastSegmentMM: Double? = nil
    @Published var totalPerimeterM: Double = 0
    @Published var polygonAreaM2: Double = 0
    @Published var extrusionHeightM: Double = 2.4
    @Published var statusText: String = "AR Caliper Standby"

    let session = ARSession()
    weak var arView: ARSCNView?

    override init() {
        super.init()
        session.delegate = self
    }

    var roomVolumeM3: Double {
        polygonAreaM2 * extrusionHeightM
    }

    func toggle(context: SharedSensorContext) {
        if isActive { pause() } else { start(context: context) }
    }

    func start(context: SharedSensorContext) {
        context.pauseConflictingCameras()
        let cfg = ARWorldTrackingConfiguration()
        cfg.planeDetection = [.horizontal, .vertical]
        if ARWorldTrackingConfiguration.supportsFrameSemantics(.sceneDepth) {
            cfg.frameSemantics.insert(.sceneDepth)
        }
        session.run(cfg, options: [.resetTracking, .removeExistingAnchors])
        isActive = true
        statusText = "Aim reticle & tap Drop Point"
    }

    func dropPoint() {
        guard isActive, let view = arView else { return }
        let center = CGPoint(x: view.bounds.midX, y: view.bounds.midY)
        let query = view.raycastQuery(from: center, allowing: .estimatedPlane, alignment: .any)
        if let query, let hit = session.raycast(query).first {
            let t = hit.worldTransform.columns.3
            appendPoint(SIMD3<Float>(t.x, t.y, t.z))
            return
        }
        if let frame = session.currentFrame, let depth = frame.sceneDepth?.depthMap {
            CVPixelBufferLockBaseAddress(depth, .readOnly)
            defer { CVPixelBufferUnlockBaseAddress(depth, .readOnly) }
            let w = CVPixelBufferGetWidth(depth)
            let h = CVPixelBufferGetHeight(depth)
            if let base = CVPixelBufferGetBaseAddress(depth) {
                let rowBytes = CVPixelBufferGetBytesPerRow(depth)
                let ptr = base.advanced(by: (h / 2) * rowBytes).assumingMemoryBound(to: Float32.self)
                let z = ptr[w / 2]
                if z.isFinite && z > 0.05 && z < 8.0 {
                    let cam = frame.camera.transform
                    let forward = -SIMD3<Float>(cam.columns.2.x, cam.columns.2.y, cam.columns.2.z)
                    let origin = SIMD3<Float>(cam.columns.3.x, cam.columns.3.y, cam.columns.3.z)
                    appendPoint(origin + forward * z)
                    return
                }
            }
        }
        statusText = "Move phone slightly to lock surface plane"
    }

    private func appendPoint(_ pt: SIMD3<Float>) {
        points.append(pt)
        recomputeGeometry()
        UIImpactFeedbackGenerator(style: .light).impactOccurred()
    }

    func clearPoints() {
        points.removeAll()
        lastSegmentMM = nil
        totalPerimeterM = 0
        polygonAreaM2 = 0
        statusText = isActive ? "Cleared — tap Drop Point" : "AR Caliper Standby"
    }

    private func recomputeGeometry() {
        guard points.count >= 2 else {
            lastSegmentMM = nil
            totalPerimeterM = 0
            polygonAreaM2 = 0
            statusText = "1 point placed — drop next point"
            return
        }
        let seg = Double(simd_distance(points[points.count - 2], points[points.count - 1]))
        lastSegmentMM = seg * 1000.0
        var perim = 0.0
        for i in 1..<points.count {
            perim += Double(simd_distance(points[i - 1], points[i]))
        }
        if points.count >= 3 {
            perim += Double(simd_distance(points.last!, points.first!))
            var normal = SIMD3<Double>(0, 0, 0)
            for i in 0..<points.count {
                let a = SIMD3<Double>(Double(points[i].x), Double(points[i].y), Double(points[i].z))
                let next = points[(i + 1) % points.count]
                let b = SIMD3<Double>(Double(next.x), Double(next.y), Double(next.z))
                normal += simd_cross(a, b)
            }
            polygonAreaM2 = 0.5 * simd_length(normal)
            statusText = String(format: "%d pts | Area %.3f m²", points.count, polygonAreaM2)
        } else {
            polygonAreaM2 = 0
            statusText = String(format: "Span: %.1f mm (%.3f m)", seg * 1000.0, seg)
        }
        totalPerimeterM = perim
    }

    func pause() {
        session.pause()
        isActive = false
        statusText = "AR Caliper Standby"
    }

    func resume() {}

    func makeBody(compact: Bool, context: SharedSensorContext) -> AnyView {
        AnyView(ARCaliperView(plugin: self, context: context, compact: compact))
    }
}

extension ARCaliperPlugin: ARSessionDelegate {
    nonisolated func session(_ session: ARSession, didUpdate frame: ARFrame) {
        guard let depth = frame.sceneDepth?.depthMap else { return }
        CVPixelBufferLockBaseAddress(depth, .readOnly)
        let w = CVPixelBufferGetWidth(depth)
        let h = CVPixelBufferGetHeight(depth)
        var centerDist: Float? = nil
        if let base = CVPixelBufferGetBaseAddress(depth) {
            let ptr = base.advanced(by: (h / 2) * CVPixelBufferGetBytesPerRow(depth)).assumingMemoryBound(to: Float32.self)
            let val = ptr[w / 2]
            if val.isFinite && val > 0.05 && val < 10.0 {
                centerDist = val
            }
        }
        CVPixelBufferUnlockBaseAddress(depth, .readOnly)

        let measuredDist = centerDist
        Task { @MainActor [weak self] in
            self?.liveAimDistanceM = measuredDist
        }
    }
}

private struct ARCaliperSCNView: UIViewRepresentable {
    let plugin: ARCaliperPlugin
    func makeUIView(context: Context) -> ARSCNView {
        let view = ARSCNView()
        view.session = plugin.session
        plugin.arView = view
        return view
    }
    func updateUIView(_ uiView: ARSCNView, context: Context) {}
}

private struct ARCaliperView: View {
    @ObservedObject var plugin: ARCaliperPlugin
    @ObservedObject var context: SharedSensorContext
    let compact: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(plugin.lastSegmentMM.map { String(format: "%.1f mm", $0) } ?? "-- mm")
                        .font(.system(size: 18, weight: .bold, design: .monospaced))
                        .foregroundStyle(LabTheme.primaryText)
                    Text(plugin.statusText)
                        .font(.system(size: 11))
                        .foregroundStyle(LabTheme.secondaryText)
                        .lineLimit(1)
                }
                Spacer()
                Button(plugin.isActive ? "Stop" : "Start AR") {
                    plugin.toggle(context: context)
                }
                .font(.system(size: 12, weight: .bold))
                .padding(.horizontal, 12)
                .frame(minHeight: 38)
                .background(plugin.isActive ? LabTheme.crimson.opacity(0.14) : LabTheme.amber.opacity(0.14))
                .foregroundStyle(plugin.isActive ? LabTheme.crimson : LabTheme.amber)
                .clipShape(RoundedRectangle(cornerRadius: 8))
            }

            HStack(spacing: 10) {
                MetricCell(label: "AIM DIST", value: plugin.liveAimDistanceM.map { String(format: "%.3f m", $0) } ?? "--")
                MetricCell(label: "AREA", value: String(format: "%.3f m²", plugin.polygonAreaM2))
                MetricCell(label: "VOLUME", value: String(format: "%.2f m³", plugin.roomVolumeM3))
            }

            if !compact {
                if plugin.isActive {
                    ZStack {
                        ARCaliperSCNView(plugin: plugin)
                        Image(systemName: "plus")
                            .font(.system(size: 20, weight: .bold))
                            .foregroundStyle(.white)
                            .shadow(radius: 2)
                    }
                    .frame(height: 170)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                }

                HStack(spacing: 8) {
                    Button("Drop Point (\(plugin.points.count))") { plugin.dropPoint() }
                        .font(.system(size: 12, weight: .bold))
                        .frame(maxWidth: .infinity, minHeight: 38)
                        .background(LabTheme.cobalt.opacity(0.14))
                        .foregroundStyle(LabTheme.cobalt)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                        .disabled(!plugin.isActive)

                    Button("Clear") { plugin.clearPoints() }
                        .font(.system(size: 12, weight: .bold))
                        .padding(.horizontal, 14)
                        .frame(minHeight: 38)
                        .background(LabTheme.wellSurface)
                        .foregroundStyle(LabTheme.primaryText)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                }

                HStack {
                    Text(String(format: "Ceiling Height: %.2f m", plugin.extrusionHeightM))
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                    Slider(value: $plugin.extrusionHeightM, in: 0.5...6.0, step: 0.05)
                }
            }
        }
    }
}
