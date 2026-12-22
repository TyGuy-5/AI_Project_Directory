#if HEALTHKIT_ENABLED
import Foundation
import SwiftUI

extension HealthKitPlugin: InstrumentPlugin {
    var descriptor: InstrumentDescriptor {
        InstrumentDescriptor(
            id: "plugin.healthKit",
            title: "HealthKit Telemetry (Read-Only)",
            subtitle: "Steps, gait, walking steadiness, audio & Watch metrics",
            symbol: "heart.text.square",
            accentHex: 0x0F8547,
            category: .motionBody,
            tags: [.body, .lowPower],
            resources: [],
            permissions: [.healthKit],
            requirements: [.healthKit],
            isPassiveSafe: false,
            infoOverview: "Read-only HealthKit query panel for iPhone-recorded gait/mobility and headphone audio metrics, plus Watch-synced Heart Rate, SpO2, HRV (SDNN), and Resting HR when present.",
            hardwareSource: "HealthKit HKHealthStore (Read-Only)",
            usageTips: "Requires adding the HealthKit capability in Xcode Signing & Capabilities for physical device builds. HealthKit is a store (not a raw live sensor); Watch metrics appear only if recorded by an external device."
        )
    }

    func makeBody(compact: Bool, context: SharedSensorContext) -> AnyView {
        AnyView(HealthKitPluginView(plugin: self, compact: compact))
    }
}
#endif
