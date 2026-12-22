import Foundation
import SwiftUI

@MainActor
final class CellularIPInstrument: InstrumentPlugin {
    let cellular: CellularIPEngine

    let descriptor = InstrumentDescriptor(
        id: "instrument.cellularIP",
        title: "Cellular, Interface & IPv4",
        subtitle: "5G/LTE radio tech, active link & local IP",
        symbol: "antenna.radiowaves.left.and.right",
        accentHex: 0x1459C7,
        category: .wirelessNetwork,
        tags: [.wireless, .network, .lowPower, .passive],
        resources: [],
        permissions: [],
        requirements: [],
        isPassiveSafe: true,
        infoOverview: "Reports active network interface (Wi-Fi/Cellular/Ethernet), local IPv4 address, and CoreTelephony cellular radio access technology.",
        hardwareSource: "NWPathMonitor | CoreTelephony | getifaddrs",
        usageTips: "Radio streaming and IR proximity now live in their own focused instruments."
    )

    init(cellular: CellularIPEngine) { self.cellular = cellular }
    var isRunning: Bool { cellular.isActive }
    func pause() { cellular.stop() }
    func resume() { cellular.start() }

    func makeBody(compact: Bool, context: SharedSensorContext) -> AnyView {
        AnyView(CellularIPView(cellular: cellular, compact: compact))
    }
}
