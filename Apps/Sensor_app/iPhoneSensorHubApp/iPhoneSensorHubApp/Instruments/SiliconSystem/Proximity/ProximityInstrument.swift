import Foundation
import SwiftUI

@MainActor
final class ProximityInstrument: InstrumentPlugin {
    let proximity: ProximityEngine

    let descriptor = InstrumentDescriptor(
        id: "instrument.proximity",
        title: "IR Proximity Sensor",
        subtitle: "Opt-in infrared near/far screen detector",
        symbol: "wave.3.forward.circle",
        accentHex: 0x38475E,
        category: .siliconSystem,
        tags: [.silicon, .system, .hardware],
        resources: [],
        permissions: [],
        requirements: [],
        isPassiveSafe: false,
        infoOverview: "Opt-in toggle for the device infrared proximity sensor near the earpiece/Dynamic Island.",
        hardwareSource: "UIDevice.isProximityMonitoringEnabled",
        usageTips: "Moved out of the Cellular/IP card into Silicon & System. Covering the top bezel blanks the screen while enabled."
    )

    init(proximity: ProximityEngine) { self.proximity = proximity }
    var isRunning: Bool { proximity.isEnabled }
    func pause() { proximity.stop() }
    func resume() {}

    func makeBody(compact: Bool, context: SharedSensorContext) -> AnyView {
        AnyView(ProximityView(proximity: proximity, compact: compact))
    }
}
