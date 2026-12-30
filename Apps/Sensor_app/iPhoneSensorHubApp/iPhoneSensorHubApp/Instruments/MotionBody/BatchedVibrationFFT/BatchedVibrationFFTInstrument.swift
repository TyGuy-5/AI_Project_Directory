import Foundation
import SwiftUI

extension BatchedVibrationFFTPlugin: InstrumentPlugin {
    var descriptor: InstrumentDescriptor {
        InstrumentDescriptor(
            id: "plugin.batchedVibFFT",
            title: "800 Hz Bearing FFT (watchOS Only)",
            subtitle: "Requires Apple Watch + active HKWorkoutSession",
            symbol: "waveform.path.ecg.rectangle.fill",
            accentHex: 0xB84517,
            category: .motionBody,
            tags: [.field, .dsp, .hardware],
            resources: [],
            permissions: [.motion],
            requirements: [],
            isPassiveSafe: false,
            infoOverview: "Apple's CMBatchedSensorManager (800 Hz accelerometer) is designed for Apple Watch with an active HKWorkoutSession and does not run standalone on iPhone. Retained here with exact Parseval/Hann scaling for watchOS compatibility; use the 100 Hz Vibration FFT on iPhone.",
            hardwareSource: "CMBatchedSensorManager (watchOS 10+ / HKWorkoutSession)",
            usageTips: "On iPhone, switch to the Vib FFT tab (100 Hz CMMotionManager raw accelerometer)."
        )
    }

    func makeBody(compact: Bool, context: SharedSensorContext) -> AnyView {
        boundContext = context
        return AnyView(BatchedVibrationFFTView(plugin: self, context: context, compact: compact))
    }
}
