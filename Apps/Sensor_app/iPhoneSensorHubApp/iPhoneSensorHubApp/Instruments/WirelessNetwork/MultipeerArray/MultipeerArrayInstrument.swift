import Foundation
import SwiftUI

extension MultipeerArrayPlugin: InstrumentPlugin {
    var descriptor: InstrumentDescriptor {
        InstrumentDescriptor(
            id: "plugin.multipeerArray",
            title: "Multi-Device Sensor Array",
            subtitle: "Encrypted P2P link across 2+ iPhones with live telemetry",
            symbol: "iphone.gen3.radiowaves.left.and.right",
            accentHex: 0x1F3B85,
            category: .wirelessNetwork,
            tags: [.wireless, .network],
            resources: [],
            permissions: [.localNetwork],
            requirements: [],
            isPassiveSafe: false,
            infoOverview: "Forms an encrypted peer-to-peer sensor array across multiple iPhones using MultipeerConnectivity with unique node IDs (avoiding iOS 16+ 'iPhone' name collisions) and deterministic invite tie-breaking, streaming IMU, EMF, pressure, battery, SPL, and atomic time delta.",
            hardwareSource: "MultipeerConnectivity (Encrypted) | SharedSensorContext 2 Hz JSON Sync",
            usageTips: "Open Sensor Hub on two or more iPhones and tap Join Array on each."
        )
    }

    func makeBody(compact: Bool, context: SharedSensorContext) -> AnyView {
        boundContext = context
        return AnyView(MultipeerArrayView(plugin: self, context: context, compact: compact))
    }
}
