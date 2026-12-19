import Foundation
import SwiftUI

@MainActor
final class AstronomySkyInstrument: InstrumentPlugin {
    let atomicTime: AtomicTimeManager
    let location: LocationHub
    let motion: MotionHub

    let descriptor = InstrumentDescriptor(
        id: "instrument.astronomySky",
        title: "Celestial Sky Map",
        subtitle: "54 J2000 stars, 8 constellations planetarium",
        symbol: "sparkles",
        accentHex: 0x1F3B85,
        category: .navigationSky,
        tags: [.sky, .field, .navigation],
        resources: [],
        permissions: [.locationWhenInUse, .motion],
        requirements: [],
        isPassiveSafe: false,
        infoOverview: "Fullscreen interactive celestial planetarium rendering J2000 catalog stars and constellations aligned to live location, heading, pitch, and SNTP time.",
        hardwareSource: "star_catalog.json | LocationHub | MotionHub | AtomicTimeManager",
        usageTips: "Launch once GPS locks or use manual drag mode indoors."
    )

    init(atomicTime: AtomicTimeManager, location: LocationHub, motion: MotionHub) {
        self.atomicTime = atomicTime
        self.location = location
        self.motion = motion
    }

    var isRunning: Bool { false }
    func pause() {}
    func resume() {}

    func makeBody(compact: Bool, context: SharedSensorContext) -> AnyView {
        AnyView(AstronomySkyView(location: location, motion: motion, atomicTime: atomicTime, compact: compact))
    }
}
