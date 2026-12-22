import Foundation
import SwiftUI

@MainActor
final class IndoorPDRInstrument: InstrumentPlugin {
    let navTrack: NavigationTrackManager

    let descriptor = InstrumentDescriptor(
        id: "instrument.indoorPDR",
        title: "Indoor PDR Dead-Reckoning",
        subtitle: "Pedometer + heading step trajectory",
        symbol: "figure.walk.motion",
        accentHex: 0x0A7D85,
        category: .navigationSky,
        tags: [.field, .navigation],
        resources: [],
        permissions: [.motion],
        requirements: [],
        isPassiveSafe: false,
        infoOverview: "Tracks indoor pedestrian dead-reckoning (PDR) trajectory using the shared CMPedometer and magnetometer heading.",
        hardwareSource: "MotionHub (CMPedometer) | Magnetometer",
        usageTips: "Walk normally with the phone facing your direction of travel; calibrate stride length for better accuracy."
    )

    init(navTrack: NavigationTrackManager) {
        self.navTrack = navTrack
    }

    var isRunning: Bool { navTrack.isPDRActive }
    func pause() { navTrack.stopPDR() }
    func resume() {}

    func makeBody(compact: Bool, context: SharedSensorContext) -> AnyView {
        AnyView(IndoorPDRView(navTrack: navTrack, compact: compact))
    }
}
