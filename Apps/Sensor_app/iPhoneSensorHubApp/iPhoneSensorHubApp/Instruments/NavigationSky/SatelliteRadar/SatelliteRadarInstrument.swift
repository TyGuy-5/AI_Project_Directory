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
        title: "Satellite Readiness & Orbital Sim",
        subtitle: "Off-grid check & simulated sky plot (not live TLE)",
        symbol: "antenna.radiowaves.left.and.right.circle",
        accentHex: 0x1F3B85,
        category: .navigationSky,
        tags: [.field, .navigation, .sky, .wireless],
        resources: [],
        permissions: [.locationWhenInUse],
        requirements: [],
        isPassiveSafe: false,
        infoOverview: "Checks hardware satellite SOS eligibility and cellular off-grid status alongside a SIMULATION-ONLY polar sky plot built from representative orbital seeds (not live TLE feeds). Aiming guidance is intentionally removed so simulated positions cannot mislead off-grid users.",
        hardwareSource: "NWPathMonitor | CoreTelephony | Simulated Orbital Plot",
        usageTips: "NOT FOR EMERGENCY USE. If you need real satellite messaging or Emergency SOS off-grid, use iOS Settings / Control Center's built-in Satellite Connection Assistant."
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
