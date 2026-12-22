import Foundation
import SwiftUI

@MainActor
final class MacroBracketInstrument: InstrumentPlugin {
    let cameraExtras: CameraExtrasManager

    let descriptor = InstrumentDescriptor(
        id: "instrument.macroBracket",
        title: "Macro Focus Bracket",
        subtitle: "Automated lens-position focus stack sequence",
        symbol: "camera.macro",
        accentHex: 0x0A7D85,
        category: .opticsImaging,
        tags: [.optics, .imaging, .camera],
        resources: [.camera],
        permissions: [.camera, .photosAdd],
        requirements: [],
        isPassiveSafe: false,
        infoOverview: "Steps the camera lens position across a user-defined focus range to capture focus-bracketed macro image stacks.",
        hardwareSource: "AVCaptureDevice Focus Locking | Photos",
        usageTips: "Stabilize the phone on a tripod or rail for crisp focus-stack alignment."
    )

    init(cameraExtras: CameraExtrasManager) { self.cameraExtras = cameraExtras }
    var isRunning: Bool { cameraExtras.isBracketing }
    func pause() { if isRunning { cameraExtras.stopAll() } }
    func resume() {}

    func makeBody(compact: Bool, context: SharedSensorContext) -> AnyView {
        cameraExtras.sharedContext = context
        return AnyView(MacroBracketView(cameraExtras: cameraExtras, compact: compact))
    }
}
