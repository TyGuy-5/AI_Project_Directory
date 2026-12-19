import Foundation
import SwiftUI

extension VehicleGGTimerPlugin: InstrumentPlugin {
    var descriptor: InstrumentDescriptor {
        InstrumentDescriptor(
            id: "plugin.vehicleGG",
            title: "G-G Friction Circle & Accel Timer",
            subtitle: "Lateral/longitudinal G polar plot, 0–60, 0–100 & 1/4-mile",
            symbol: "gauge.with.dots.needle.67percent",
            accentHex: 0xBD610A,
            category: .motionBody,
            tags: [.field, .navigation],
            resources: [],
            permissions: [.motion, .locationWhenInUse],
            requirements: [],
            isPassiveSafe: false,
            infoOverview: "Tracks lateral (cornering) and longitudinal (accel/braking) G-forces using the single shared MotionSensorManager at 50 Hz with gravity-aligned mount zeroing, fused with fresh GPS speed for 0–60 mph, 0–100 km/h, and 1/4-mile splits.",
            hardwareSource: "Shared MotionSensorManager (50 Hz) | Shared CoreLocation GPS Speed",
            usageTips: "Mount the phone securely, start the meter, tap Zero Mount while stationary, and tap Arm Launch Timer before accelerating."
        )
    }

    func makeBody(compact: Bool, context: SharedSensorContext) -> AnyView {
        boundContext = context
        return AnyView(VehicleGGTimerView(plugin: self, context: context, compact: compact))
    }
}
