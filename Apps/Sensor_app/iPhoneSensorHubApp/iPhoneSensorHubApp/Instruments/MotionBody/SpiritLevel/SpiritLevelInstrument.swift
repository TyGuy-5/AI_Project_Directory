import Foundation
import SwiftUI

@MainActor
final class SpiritLevelInstrument: InstrumentPlugin {
    let motion: MotionHub

    let descriptor = InstrumentDescriptor(
        id: "instrument.spiritLevel",
        title: "Dual-Axis Spirit Level",
        subtitle: "2-axis bullseye bubble, zero calibration",
        symbol: "level",
        accentHex: 0x0F8547,
        category: .motionBody,
        tags: [.field, .lowPower, .passive, .optics],
        resources: [],
        permissions: [.motion],
        requirements: [],
        isPassiveSafe: true,
        infoOverview: "High-precision 2-axis surface bubble level and single-axis inclinometer driven by the shared 20 Hz fused IMU with zero-point calibration and haptic lock feedback.",
        hardwareSource: "MotionHub (CoreMotion Gravity Vector) | Taptic Level Lock",
        usageTips: "Lay the iPhone flat on a reference surface and tap Zero Cal to calibrate relative slope."
    )

    init(motion: MotionHub) { self.motion = motion }
    var isRunning: Bool { motion.isActive }
    func pause() {}
    func resume() { if !motion.isActive { motion.start() } }

    func makeBody(compact: Bool, context: SharedSensorContext) -> AnyView {
        AnyView(SpiritLevelView(motion: motion, compact: compact))
    }
}
