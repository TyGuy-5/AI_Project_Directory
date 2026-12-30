import Foundation
import SwiftUI

extension TwoPhonePhysicsSyncPlugin: InstrumentPlugin {
    var descriptor: InstrumentDescriptor {
        InstrumentDescriptor(
            id: "plugin.twoPhonePhysics",
            title: "Two-Phone Physics Sync",
            subtitle: "Ping-pong clock sync & speed-of-sound lab",
            symbol: "iphone.radiowaves.left.and.right",
            accentHex: 0x1459C7,
            category: .wirelessNetwork,
            tags: [.wireless, .network, .field, .dsp],
            resources: [],
            permissions: [],
            requirements: [],
            isPassiveSafe: false,
            infoOverview: "Pairs two iPhones via encrypted MultipeerConnectivity and runs a 4-timestamp NTP-style ping-pong clock sync (keeping the lowest-RTT half for median offset ± jitter). Once synced, mark an acoustic clap/impulse on both phones at a known separation to estimate the speed of sound (c = d / Δt).",
            hardwareSource: "MultipeerConnectivity (AWDL / Local Wi-Fi) | CFAbsoluteTime",
            usageTips: "Wait for at least 10 ping-pong sync samples before marking events. Best accuracy uses a 10–30 m baseline so 1–2 ms sync jitter is < 5% error."
        )
    }

    func makeBody(compact: Bool, context: SharedSensorContext) -> AnyView {
        boundContext = context
        return AnyView(TwoPhonePhysicsSyncView(plugin: self, context: context, compact: compact))
    }
}
