import Foundation
import SwiftUI

extension LiDARARMeasurePlugin: InstrumentPlugin {
    var descriptor: InstrumentDescriptor {
        InstrumentDescriptor(
            id: "plugin.lidarARMeasure",
            title: "LiDAR Mesh & AR Caliper",
            subtitle: "3D Room Mesh (.obj/.stl/.usdz) & 3D Measure",
            symbol: "cube.transparent",
            accentHex: 0x1F3B85,
            category: .spatial3D,
            tags: [.spatial, .optics],
            resources: [.arSession],
            permissions: [.camera],
            requirements: [.lidar],
            isPassiveSafe: false,
            infoOverview: "Combines ARKit LiDAR wireframe room-mesh reconstruction (with live SceneKit wireframe overlay and background OBJ/STL/USDZ export) and precision AR point-to-point caliper, perimeter, Newell polygon area, and extruded volume measurement with visible 3D pins.",
            hardwareSource: "ARKit ARMeshAnchor + Raycast | SceneKit Wireframe & Markers | ModelIO",
            usageTips: "Requires an iPhone Pro with LiDAR for Mesh Scan; AR Caliper uses LiDAR depth or raycast plane fallback. Both modes share a single ARSession."
        )
    }

    func makeBody(compact: Bool, context: SharedSensorContext) -> AnyView {
        boundContext = context
        return AnyView(LiDARARMeasureView(plugin: self, compact: compact))
    }
}
