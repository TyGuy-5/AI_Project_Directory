import Foundation
import SwiftUI

extension MDNSInspectorPlugin: InstrumentPlugin {
    var descriptor: InstrumentDescriptor {
        InstrumentDescriptor(
            id: "plugin.mdnsInspector",
            title: "mDNS TXT & LAN Inspector",
            subtitle: "Bonjour, Matter, Thread, AirPlay & HomeKit IP/Port + TXT",
            symbol: "bonjour",
            accentHex: 0x1459C7,
            category: .wirelessNetwork,
            tags: [.network, .wireless, .passive, .lowPower],
            resources: [],
            permissions: [.localNetwork],
            requirements: [],
            isPassiveSafe: true,
            infoOverview: "Single unified Bonjour/mDNS radar replacing the duplicate core LAN list. Discovers Matter (_matter._tcp, _matterc._udp), Thread Border Router (_meshcop._udp), HomeKit (_hap._tcp), AirPlay, SSH, SMB, and HTTP services, tracks removals live, parses TXT records (with hex fallback for binary values), and resolves IP/port on demand.",
            hardwareSource: "Network.framework NWBrowser | NWTXTRecord | NWConnection",
            usageTips: "Tap Scan mDNS to discover local services. Tap a row to inspect TXT records and resolve its endpoint (tap again to collapse)."
        )
    }

    func makeBody(compact: Bool, context: SharedSensorContext) -> AnyView {
        boundContext = context
        return AnyView(MDNSInspectorView(plugin: self, compact: compact))
    }
}
