import Foundation
import SwiftUI

extension CameraScopesColorPlugin: InstrumentPlugin {
    var descriptor: InstrumentDescriptor {
        InstrumentDescriptor(
            id: "plugin.scopesColor",
            title: "Video Scopes & Colorimeter",
            subtitle: "RGB Parade, Waveform, Vectorscope, Peaking & CIE Lab",
            symbol: "camera.filters",
            accentHex: 0x0A7D85,
            category: .opticsImaging,
            tags: [.optics, .imaging, .camera],
            resources: [.camera],
            permissions: [.camera],
            requirements: [],
            isPassiveSafe: false,
            infoOverview: "Combines live broadcast-grade 2D luma waveform & RGB parade histograms, Rec.709 vectorscope, true 3x3 Sobel focus peaking, adjustable zebra clipping, and a CIE L*a*b*/XYZ/HEX colorimeter matching against gel & RAL reference swatches.",
            hardwareSource: "Single Shared AVCaptureSession (32BGRA) | Rec.709 DSP | 3x3 Sobel | D65 CIE Lab",
            usageTips: "Adjust the Zebra IRE threshold slider live. Switch cleanly between Video Scopes and Colorimeter on the same rear camera feed without restarting."
        )
    }

    func makeBody(compact: Bool, context: SharedSensorContext) -> AnyView {
        boundContext = context
        return AnyView(CameraScopesColorView(plugin: self, compact: compact))
    }
}
