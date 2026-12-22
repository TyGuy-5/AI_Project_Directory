import Foundation
import SwiftUI

extension BatchedVibrationFFTPlugin: InstrumentPlugin {
    var descriptor: InstrumentDescriptor {
        InstrumentDescriptor(
            id: "plugin.batchedVibFFT",
            title: "800 Hz Bearing & Impact FFT",
            subtitle: "CMBatchedSensorManager 0–400 Hz un-aliased vibration",
            symbol: "waveform.path.ecg.rectangle.fill",
            accentHex: 0xB84517,
            category: .motionBody,
            tags: [.field, .dsp, .hardware],
            resources: [],
            permissions: [.motion],
            requirements: [],
            isPassiveSafe: false,
            infoOverview: "Streams hardware-batched 800 Hz triaxial accelerometer frames via iOS 17+ CMBatchedSensorManager and computes a 1024-pt Hann-windowed vDSP FFT with parabolic peak interpolation across 0–400 Hz.",
            hardwareSource: "CMBatchedSensorManager (800 Hz) | Accelerate vDSP 1024-pt FFT",
            usageTips: "Resolves 50/60 Hz mains hum, ~170 Hz Taptic LRA resonance, fan blade-pass frequencies, and motor bearing harmonics without 100 Hz Nyquist aliasing."
        )
    }

    func makeBody(compact: Bool, context: SharedSensorContext) -> AnyView {
        boundContext = context
        return AnyView(BatchedVibrationFFTView(plugin: self, context: context, compact: compact))
    }
}
