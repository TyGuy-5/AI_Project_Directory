import Foundation
import SwiftUI

extension UWBRadarPlugin: InstrumentPlugin {
    var descriptor: InstrumentDescriptor {
        InstrumentDescriptor(
            id: "plugin.uwbRadar",
            title: "UWB Precision Spatial Radar",
            subtitle: "Centimeter ranging & 3D azimuth/elevation via Ultra Wideband",
            symbol: "scope",
            accentHex: 0x1F3B85,
            category: .spatial3D,
            tags: [.spatial, .wireless, .field],
            resources: [],
            permissions: [.nearbyInteraction, .localNetwork],
            requirements: [.uwb],
            isPassiveSafe: false,
            infoOverview: "Uses the Apple Ultra Wideband (U1 / U2) chip via NearbyInteraction and peer-to-peer MultipeerConnectivity discovery-token exchange to measure centimeter-accurate distance and 3D azimuth/elevation vectors to another iPhone or UWB accessory.",
            hardwareSource: "Ultra Wideband U1/U2 Chip | NearbyInteraction NISession | MultipeerConnectivity",
            usageTips: "Open Sensor Hub on two UWB-equipped iPhones nearby and tap Start UWB on both. Uses unique peer IDs with deterministic invite tie-breaking so iOS 16+ devices connect reliably."
        )
    }

    func makeBody(compact: Bool, context: SharedSensorContext) -> AnyView {
        boundContext = context
        return AnyView(UWBRadarView(plugin: self, compact: compact))
    }
}
