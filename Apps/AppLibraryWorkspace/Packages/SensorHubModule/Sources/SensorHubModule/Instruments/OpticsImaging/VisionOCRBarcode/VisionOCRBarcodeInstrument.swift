import Foundation
import SwiftUI

extension VisionOCRBarcodePlugin: InstrumentPlugin {
    var descriptor: InstrumentDescriptor {
        InstrumentDescriptor(
            id: "plugin.visionOCR",
            title: "Vision Lab: Code, OCR & Pose",
            subtitle: "Barcodes, live text OCR, 2D body & hand skeletons",
            symbol: "figure.stand.line.dotted.figure.stand",
            accentHex: 0x0A7D85,
            category: .opticsImaging,
            tags: [.optics, .imaging, .camera],
            resources: [.camera],
            permissions: [.camera],
            requirements: [],
            isPassiveSafe: false,
            infoOverview: "Runs Apple's Vision pipeline on live rear camera frames to decode QR/Aztec/DataMatrix/PDF417/EAN/UPC barcodes, recognize printed text (OCR), or track 2D human body and hand finger joints with a live skeleton overlay.",
            hardwareSource: "AVCaptureVideoDataOutput | Vision Barcode, OCR, Body Pose & Hand Pose",
            usageTips: "Switch between Barcodes, OCR, Body Pose, and Hand Pose, tap Scan, and frame the target."
        )
    }

    func makeBody(compact: Bool, context: SharedSensorContext) -> AnyView {
        boundContext = context
        return AnyView(VisionOCRBarcodeView(plugin: self, context: context, compact: compact))
    }
}
