import Foundation
import SwiftUI

extension PhysicsLabPlugin: InstrumentPlugin {
    var descriptor: InstrumentDescriptor {
        InstrumentDescriptor(
            id: "plugin.physicsLab",
            title: "Physics Lab (Drop & Pendulum g)",
            subtitle: "Free-fall height timer & pendulum local gravity solver",
            symbol: "atom",
            accentHex: 0xB84517,
            category: .motionBody,
            tags: [.field, .hardware],
            resources: [],
            permissions: [.motion],
            requirements: [],
            isPassiveSafe: false,
            infoOverview: "Driven by the single shared MotionSensorManager at 100 Hz using hardware timestamps: (1) Free-Fall Drop Timer detects microgravity (< 0.28 g) and impact (> 2.0 g) to compute h = 1/2 g t^2; (2) Pendulum Period times X-axis (pitch) gyro zero-crossings with hysteresis to solve g = 4π²L / T².",
            hardwareSource: "Shared MotionSensorManager (100 Hz, Hardware Timestamp) | Kinematics Solver",
            usageTips: "For Free-Fall, drop gently onto a soft pillow. For Pendulum g, swing along the screen pitch axis (X rotation rate) with small amplitude (< 15 deg) and enter length L to center of mass."
        )
    }

    func makeBody(compact: Bool, context: SharedSensorContext) -> AnyView {
        boundContext = context
        return AnyView(PhysicsLabView(plugin: self, context: context, compact: compact))
    }
}
