import Foundation
import SwiftUI

@MainActor
final class GNSSGlobeInstrument: InstrumentPlugin {
    let location: LocationHub

    let descriptor = InstrumentDescriptor(
        id: "instrument.gnssGlobe",
        title: "GNSS & 3D Globe",
        subtitle: "L1+L5 GPS, heading & orthographic globe",
        symbol: "globe",
        accentHex: 0x1459C7,
        category: .navigationSky,
        tags: [.field, .navigation, .passive],
        resources: [],
        permissions: [.locationWhenInUse],
        requirements: [],
        isPassiveSafe: true,
        infoOverview: "Dual-frequency GNSS receiver (L1+L5) with interactive 3D orthographic wireframe globe, True/Magnetic heading, and solar azimuth alignment.",
        hardwareSource: "LocationHub (CoreLocation) | Magnetometer | SwiftUI Canvas",
        usageTips: "Unlocks automatically on outdoor sky view; drag the globe to inspect arbitrary coordinates."
    )

    init(location: LocationHub) {
        self.location = location
    }

    var isRunning: Bool { location.isActive }
    func pause() { location.releaseLocation(ownerID: "instrument.gnssGlobe") }
    func resume() { location.requestLocation(ownerID: "instrument.gnssGlobe", needsHeading: true) }

    func makeBody(compact: Bool, context: SharedSensorContext) -> AnyView {
        AnyView(GNSSGlobeView(location: location, compact: compact))
    }
}
