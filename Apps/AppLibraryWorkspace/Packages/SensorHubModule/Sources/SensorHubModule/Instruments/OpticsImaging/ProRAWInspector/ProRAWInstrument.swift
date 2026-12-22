import Foundation
import SwiftUI

@MainActor
final class ProRAWInstrument: InstrumentPlugin {
    let cameraExtras: CameraExtrasManager

    let descriptor = InstrumentDescriptor(
        id: "instrument.proRAW",
        title: "ProRAW DNG Inspector",
        subtitle: "Apple ProRAW / Bayer DNG capture & EXIF tags",
        symbol: "camera.badge.ellipsis",
        accentHex: 0x1F3B85,
        category: .opticsImaging,
        tags: [.optics, .imaging, .camera],
        resources: [.camera],
        permissions: [.camera, .photosAdd],
        requirements: [],
        isPassiveSafe: false,
        infoOverview: "Captures Apple ProRAW or Bayer DNG images and inspects full EXIF, DNG, TIFF, and MakerApple metadata dictionaries.",
        hardwareSource: "AVCapturePhotoOutput (ProRAW/DNG) | ImageIO",
        usageTips: "Requires Pro-series iPhone for Apple ProRAW; falls back to Bayer RAW when supported."
    )

    init(cameraExtras: CameraExtrasManager) { self.cameraExtras = cameraExtras }
    var isRunning: Bool { cameraExtras.isCapturingRAW }
    func pause() { if isRunning { cameraExtras.stopAll() } }
    func resume() {}

    func makeBody(compact: Bool, context: SharedSensorContext) -> AnyView {
        cameraExtras.sharedContext = context
        return AnyView(ProRAWView(cameraExtras: cameraExtras, compact: compact))
    }
}
