import Foundation
import SwiftUI

extension SystemIntegrationsPlugin: InstrumentPlugin {
    var descriptor: InstrumentDescriptor {
        InstrumentDescriptor(
            id: "plugin.sysIntegrations",
            title: "Live Activity & Action Button",
            subtitle: "ActivityKit Telemetry & AppIntents Shortcuts",
            symbol: "platter.filled.top.iphone",
            accentHex: 0x38475E,
            category: .siliconSystem,
            tags: [.system, .tools],
            resources: [],
            permissions: [],
            requirements: [],
            isPassiveSafe: false,
            infoOverview: "Combines ActivityKit Live Activity session controls (note: a separate Widget Extension target is required for custom Dynamic Island / Lock Screen UI rendering) with iOS Action Button / Shortcuts AppIntents.",
            hardwareSource: "ActivityKit | AppIntents | SharedTorchHelper | SharedSensorContext",
            usageTips: "Because there is no Widget Extension target in this project yet, Live Activities run in API-only mode. Both Action Button intents safely coordinate with the hardware arbitrator when the app is open."
        )
    }

    func makeBody(compact: Bool, context: SharedSensorContext) -> AnyView {
        boundContext = context
        return AnyView(SystemIntegrationsView(plugin: self, context: context, compact: compact))
    }
}
