import Foundation
import SwiftUI

@MainActor
final class SatelliteRadarInstrument: InstrumentPlugin {
    let satellite: SatelliteRadarManager
    let location: LocationHub
    let motion: MotionHub
    let cellular: CellularIPEngine

    let descriptor = InstrumentDescriptor(
        id: "instrument.satelliteRadar",
        title: "Satellite Link & Orbital Radar",
        subtitle: "Off-grid readiness, sky-azimuth radar",
        symbol: "antenna.radiowaves.left.and.right.circle",
        accentHex: 0x1F3B85,
        category: .navigationSky,
        tags: [.field, .navigation, .sky, .wireless],
        resources: [],
        permissions: [.locationWhenInUse],
        requirements: [],
        isPassiveSafe: false,
        infoOverview: "Monitors off-grid cellular loss and hardware satellite eligibility, paired with a polar sky-azimuth aiming radar displaying modeled Globalstar LEO and GPS/Galileo MEO geometry.",
        hardwareSource: "NWPathMonitor | CoreTelephony | Modeled Orbital Polar Radar",
        usageTips: "Orbital positions use representative seeds rather than live TLE feeds."
    )

    init(satellite: SatelliteRadarManager, location: LocationHub, motion: MotionHub, cellular: CellularIPEngine) {
        self.satellite = satellite
        self.location = location
        self.motion = motion
        self.cellular = cellular
    }

    var isRunning: Bool { location.isActive && !satellite.trackedSatellites.isEmpty }
    func pause() {}
    func resume() {}

    func makeBody(compact: Bool, context: SharedSensorContext) -> AnyView {
        AnyView(SatelliteRadarView(satellite: satellite, location: location, motion: motion, cellular: cellular, compact: compact))
    }
}
