import Foundation
import SwiftUI

@MainActor
final class LightMeterInstrument: InstrumentPlugin {
    let optical: OpticalDepthManager

    let descriptor = InstrumentDescriptor(
        id: "instrument.lightMeter",
        title: "Light Meter & 4-Lens Photometer",
        subtitle: "Lux, EV100, Kelvin, Mireds & Av/Tv/ISO solver",
        symbol: "light.max",
        accentHex: 0x0A7D85,
        category: .opticsImaging,
        tags: [.optics, .imaging, .camera, .field],
        resources: [.camera],
        permissions: [.camera],
        requirements: [],
        isPassiveSafe: false,
        infoOverview: "Incident/reflective Lux & EV100 exposure calculator with aperture/shutter/ISO priority modes and 4-lens photometric Kelvin/Tint sweep.",
        hardwareSource: "AVFoundation Exposure/WB Metadata | OpticalDepthManager",
        usageTips: "Switch between Light Meter and 4-Lens Lux sweep to compare Wide, Ultra Wide, Telephoto, and Front cameras."
    )

    init(optical: OpticalDepthManager) { self.optical = optical }
    var isRunning: Bool { optical.mode == .lightMeter || optical.mode == .photometerSweep }
    func pause() { if isRunning { optical.setMode(.off) } }
    func resume() {}

    func makeBody(compact: Bool, context: SharedSensorContext) -> AnyView {
        optical.sharedContext = context
        return AnyView(LightMeterView(optical: optical, compact: compact))
    }
}
