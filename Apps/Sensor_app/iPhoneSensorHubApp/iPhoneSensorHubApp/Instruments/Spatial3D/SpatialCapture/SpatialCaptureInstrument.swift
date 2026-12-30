import Foundation
import SwiftUI

extension SpatialCapturePlugin: InstrumentPlugin {
    var descriptor: InstrumentDescriptor {
        InstrumentDescriptor(
            id: "plugin.spatialCapture",
            title: "Spatial Video, RoomPlan & Object 3D",
            subtitle: "Stereo .mov, parametric floor plans & USDZ capture",
            symbol: "arkit",
            accentHex: 0x0A7D85,
            category: .optics3D,
            tags: [.spatial, .optics, .camera],
            resources: [.arSession, .camera],
            permissions: [.camera, .photosAdd],
            requirements: [],
            isPassiveSafe: false,
            infoOverview: "Consolidates three spatial capture pipelines under one exclusive camera lease: Spatial Stereo Video recording (iOS 18+, Main + Ultra Wide on capable iPhones), RoomPlan parametric room scanning (walls, doors, windows, furniture USDZ), and RealityKit Object Capture.",
            hardwareSource: "AVCaptureMovieFileOutput (spatialVideo) | RoomPlan | RealityKit ObjectCaptureSession",
            usageTips: "Spatial Video supports iPhone 15 Pro+ and newer dual-wide non-Pro iPhones with spatial video capture support (checked at runtime). RoomPlan and Object Capture require a LiDAR-equipped iPhone Pro and physical movement around the subject."
        )
    }

    func makeBody(compact: Bool, context: SharedSensorContext) -> AnyView {
        boundContext = context
        return AnyView(SpatialCapturePluginView(plugin: self, context: context, compact: compact))
    }
}
