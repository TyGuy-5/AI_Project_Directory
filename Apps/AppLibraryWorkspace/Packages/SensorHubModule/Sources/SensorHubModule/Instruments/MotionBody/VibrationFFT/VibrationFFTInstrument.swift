import Foundation
import SwiftUI

@MainActor
final class VibrationFFTInstrument: InstrumentPlugin {
    let engine: VibrationFFTEngine

    let descriptor = InstrumentDescriptor(
        id: "instrument.vibFFT",
        title: "100 Hz Vibration FFT",
        subtitle: "3-axis accelerometer modal spectrum",
        symbol: "waveform.path.ecg.rectangle",
        accentHex: 0xBF2126,
        category: .motionBody,
        tags: [.field, .dsp, .hardware],
        resources: [],
        permissions: [.motion],
        requirements: [],
        isPassiveSafe: false,
        infoOverview: "Requests 100 Hz raw accelerometer samples from the shared MotionHub and computes 3-axis vDSP FFT peaks and dominant vibration frequency.",
        hardwareSource: "MotionHub (100 Hz Raw Accelerometer) | Accelerate vDSP",
        usageTips: "Set the phone directly on vibrating machinery or a desk to inspect modal resonance."
    )

    init(engine: VibrationFFTEngine) { self.engine = engine }
    var isRunning: Bool { engine.isVibFFTActive }
    func pause() { engine.stopVibFFT() }
    func resume() {}

    func makeBody(compact: Bool, context: SharedSensorContext) -> AnyView {
        engine.sharedContext = context
        return AnyView(VibrationFFTView(engine: engine, compact: compact))
    }
}
