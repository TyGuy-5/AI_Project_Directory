import Foundation
import SwiftUI

@MainActor
final class TrueDepthInstrument: InstrumentPlugin {
    let optical: OpticalDepthManager

    let descriptor = InstrumentDescriptor(
        id: "instrument.trueDepth",
        title: "TrueDepth Face & Gaze",
        subtitle: "Front depth distance, gaze vector & blendshapes",
        symbol: "face.dashed",
        accentHex: 0x1F3B85,
        category: .spatial3D,
        tags: [.spatial, .body],
        resources: [.arSession],
        permissions: [.camera],
        requirements: [.trueDepth],
        isPassiveSafe: false,
        infoOverview: "Front TrueDepth ARKit face tracking providing distance in mm, gaze direction vector, and live facial blendshape coefficients.",
        hardwareSource: "ARKit ARFaceTrackingConfiguration | TrueDepth IR",
        usageTips: "Face the front camera in moderate light; stops cleanly if another AR/camera instrument starts."
    )

    init(optical: OpticalDepthManager) { self.optical = optical }
    var isRunning: Bool { optical.mode == .trueDepthFace }
    func pause() { if isRunning { optical.setMode(.off) } }
    func resume() {}

    func makeBody(compact: Bool, context: SharedSensorContext) -> AnyView {
        optical.sharedContext = context
        return AnyView(TrueDepthView(optical: optical, compact: compact))
    }
}
