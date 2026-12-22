import Foundation
import SwiftUI

@MainActor
final class AtomicTimeInstrument: InstrumentPlugin {
    let atomicTime: AtomicTimeManager
    let location: LocationHub
    let motion: MotionHub

    let descriptor = InstrumentDescriptor(
        id: "instrument.atomicTime",
        title: "Atomic Time, Sun & Moon",
        subtitle: "SNTP clock, Solar/Lunar ephemeris",
        symbol: "clock.badge.checkmark",
        accentHex: 0x1459C7,
        category: .navigationSky,
        tags: [.field, .navigation, .sky, .lowPower, .passive],
        resources: [],
        permissions: [.locationWhenInUse],
        requirements: [],
        isPassiveSafe: true,
        infoOverview: "Synchronizes with Stratum-1/2 NTP atomic time servers over UDP anchored to the monotonic clock for 20 Hz readouts, paired with Solar/Lunar ephemeris.",
        hardwareSource: "Network.framework UDP SNTP | CACurrentMediaTime | Meeus",
        usageTips: "Tap Sync after changing networks to re-measure NTP drift."
    )

    init(atomicTime: AtomicTimeManager, location: LocationHub, motion: MotionHub) {
        self.atomicTime = atomicTime
        self.location = location
        self.motion = motion
    }

    var isRunning: Bool { atomicTime.isActive }
    func pause() { atomicTime.stop() }
    func resume() { atomicTime.start() }

    func makeBody(compact: Bool, context: SharedSensorContext) -> AnyView {
        AnyView(AtomicTimeView(atomicTime: atomicTime, location: location, motion: motion, compact: compact))
    }
}
