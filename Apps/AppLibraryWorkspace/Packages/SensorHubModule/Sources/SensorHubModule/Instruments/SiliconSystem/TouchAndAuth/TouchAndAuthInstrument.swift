import Foundation
import SwiftUI

extension TouchAndAuthPlugin: InstrumentPlugin {
    var descriptor: InstrumentDescriptor {
        InstrumentDescriptor(
            id: "plugin.touchAuth",
            title: "Multitouch & Face ID Lab",
            subtitle: "Live touch coordinates/radius & LocalAuthentication check",
            symbol: "hand.tap.fill",
            accentHex: 0x38475E,
            category: .siliconSystem,
            tags: [.system, .hardware],
            resources: [],
            permissions: [.faceID],
            requirements: [],
            isPassiveSafe: false,
            infoOverview: "Inspects raw multitouch input (simultaneous finger count, X/Y coordinates, majorRadius, radiusTolerance, and force where supported) and runs LocalAuthentication pass/fail biometric checks (Secure Enclave never exposes raw Face ID geometry).",
            hardwareSource: "UIKit UITouch | LocalAuthentication (LAContext)",
            usageTips: "Place multiple fingers on the touch pad to inspect radii and tracking IDs. Face ID requires NSFaceIDUsageDescription and a physical device with Face ID enrolled."
        )
    }

    func makeBody(compact: Bool, context: SharedSensorContext) -> AnyView {
        AnyView(TouchAndAuthView(plugin: self, compact: compact))
    }
}
