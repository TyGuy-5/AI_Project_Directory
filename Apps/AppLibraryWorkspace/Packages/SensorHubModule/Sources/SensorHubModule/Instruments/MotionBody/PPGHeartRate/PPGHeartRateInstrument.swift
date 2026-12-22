import Foundation
import SwiftUI

extension PPGHeartRatePlugin: InstrumentPlugin {
    var descriptor: InstrumentDescriptor {
        InstrumentDescriptor(
            id: "plugin.ppgHeartRate",
            title: "Camera PPG Heart Rate & HRV",
            subtitle: "Photoplethysmography BPM, RR intervals & RMSSD variability",
            symbol: "heart.text.square",
            accentHex: 0xBF2126,
            category: .motionBody,
            tags: [.body, .camera, .torch],
            resources: [.camera, .torch],
            permissions: [.camera],
            requirements: [.torch],
            isPassiveSafe: false,
            infoOverview: "Illuminates fingertip capillaries with the rear torch at low power and extracts the red-channel optical pulse wave plethysmogram (PPG) using presentation timestamps and sample-corrected SDNN/RMSSD HRV metrics.",
            hardwareSource: "Rear Wide Camera (Red Channel) | Low-Power Torch | Bandpass Peak Detector",
            usageTips: "Gently cover the main rear camera lens and flash with your fingertip without pressing hard. Hold steady for 8–12 seconds."
        )
    }

    func makeBody(compact: Bool, context: SharedSensorContext) -> AnyView {
        boundContext = context
        return AnyView(PPGHeartRateView(plugin: self, context: context, compact: compact))
    }
}
