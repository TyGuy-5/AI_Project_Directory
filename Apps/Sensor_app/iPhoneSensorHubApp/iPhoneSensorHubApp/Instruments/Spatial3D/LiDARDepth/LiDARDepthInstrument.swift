import Foundation
import SwiftUI

@MainActor
final class LiDARDepthInstrument: InstrumentPlugin {
    let optical: OpticalDepthManager

    let descriptor = InstrumentDescriptor(
        id: "instrument.lidarDepth",
        title: "LiDAR Depth & 3D Scan",
        subtitle: "Depth heatmap & .ply/.xyz/.asc/.pts export",
        symbol: "camera.metering.matrix",
        accentHex: 0x1F3B85,
        category: .spatial3D,
        tags: [.spatial, .optics, .field],
        resources: [.arSession],
        permissions: [.camera],
        requirements: [.lidar],
        isPassiveSafe: false,
        infoOverview: "Centered and full-screen ARKit LiDAR depth imaging plus 3D point-cloud object scanning with ASC/XYZ/PTS/PLY export.",
        hardwareSource: "ARKit LiDAR SceneDepth | PointCloud Exporter",
        usageTips: "Tap Fullscreen for an unobstructed LiDAR viewfinder, or Start 3D Scan to export point clouds."
    )

    init(optical: OpticalDepthManager) { self.optical = optical }
    var isRunning: Bool { optical.mode == .lidarAR || optical.mode == .multiCamDual }
    func pause() { if isRunning { optical.setMode(.off) } }
    func resume() {}

    func makeBody(compact: Bool, context: SharedSensorContext) -> AnyView {
        optical.sharedContext = context
        return AnyView(LiDARDepthView(optical: optical, compact: compact))
    }
}
