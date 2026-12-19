import Foundation
import SwiftUI

@MainActor
final class ManualCameraInstrument: InstrumentPlugin {
    let manualCam: ManualCameraManager
    let location: LocationHub

    let descriptor = InstrumentDescriptor(
        id: "instrument.manualCamera",
        title: "Manual Camera & Long Exposure",
        subtitle: "ISO/shutter, Photonic Engine, Apple Log & HDR",
        symbol: "camera.aperture",
        accentHex: 0x38475E,
        category: .opticsImaging,
        tags: [.optics, .imaging, .camera],
        resources: [.camera],
        permissions: [.camera, .photosAdd],
        requirements: [],
        isPassiveSafe: false,
        infoOverview: "Manual lens selector, ISO/shutter controls, multi-frame long exposure stacker, Apple Log / P3 pipeline, GPS EXIF, and opt-in Photos save.",
        hardwareSource: "AVCapturePhotoOutput | CoreImage | ImageIO | Photos",
        usageTips: "iPhone lenses have fixed physical apertures; use shutter speed and ISO to control exposure."
    )

    init(manualCam: ManualCameraManager, location: LocationHub) {
        self.manualCam = manualCam
        self.location = location
    }
    var isRunning: Bool { manualCam.isSessionRunning }
    func pause() { manualCam.stopCamera() }
    func resume() {}

    func makeBody(compact: Bool, context: SharedSensorContext) -> AnyView {
        manualCam.sharedContext = context
        return AnyView(ManualCameraView(manualCam: manualCam, location: location, compact: compact))
    }
}
