import Foundation
import SwiftUI

@MainActor
final class TorchStrobeInstrument: InstrumentPlugin {
    let flashlight: FlashlightLabManager

    let descriptor = InstrumentDescriptor(
        id: "instrument.torchStrobe",
        title: "Torch, Strobe RPM & Morse Lab",
        subtitle: "Dimmer, 1–60 Hz strobe, Morse TX & Lightbox",
        symbol: "flashlight.on.fill",
        accentHex: 0xBD610A,
        category: .opticsImaging,
        tags: [.optics, .torch, .field],
        resources: [.torch],
        permissions: [.camera],
        requirements: [.torch],
        isPassiveSafe: false,
        infoOverview: "Rear LED torch dimmer (5–100%), calibrated 1–60 Hz optical tachometer strobe with duty-cycle & x2/div2 controls, Morse TX with SOS, and fullscreen 2200K–9000K screen lightbox.",
        hardwareSource: "SharedTorchHelper (AVCaptureDevice Torch) | Lightbox",
        usageTips: "Avoid prolonged 100% strobe duty cycles to prevent LED thermal throttling."
    )

    init(flashlight: FlashlightLabManager) { self.flashlight = flashlight }
    var isRunning: Bool { flashlight.isAnyTorchModeActive }
    func pause() { flashlight.stopAll() }
    func resume() {}

    func makeBody(compact: Bool, context: SharedSensorContext) -> AnyView {
        flashlight.sharedContext = context
        return AnyView(TorchStrobeView(flashlight: flashlight, compact: compact))
    }
}
