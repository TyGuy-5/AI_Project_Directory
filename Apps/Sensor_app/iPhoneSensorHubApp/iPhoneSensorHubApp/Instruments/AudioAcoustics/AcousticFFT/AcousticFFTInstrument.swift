import Foundation
import SwiftUI

@MainActor
final class AcousticFFTInstrument: InstrumentPlugin {
    let audio: AudioSensorManager
    let logLibrary: LocalLogLibraryManager

    let descriptor = InstrumentDescriptor(
        id: "instrument.acousticFFT",
        title: "Acoustic FFT, Waterfall & Tuner",
        subtitle: "4096-pt 48-band FFT, lock-in amp & tuner",
        symbol: "waveform.path.ecg",
        accentHex: 0xBF2126,
        category: .audioAcoustics,
        tags: [.audio, .dsp, .hardware],
        resources: [.audioRecord],
        permissions: [.microphone],
        requirements: [],
        isPassiveSafe: false,
        infoOverview: "Shared AudioEngineHub acoustic suite: 4096-pt 48-band Hann vDSP FFT, 10–30 s scrolling waterfall spectrogram, quadrature Lock-In Amplifier, chromatic tuner, and 10 Hz CSV/JSON logger.",
        hardwareSource: "AudioEngineHub | Accelerate vDSP 4096-pt FFT",
        usageTips: "Can share the mic input tap simultaneously with passive monitors like Anomaly Logger."
    )

    init(audio: AudioSensorManager, logLibrary: LocalLogLibraryManager) {
        self.audio = audio
        self.logLibrary = logLibrary
    }

    var isRunning: Bool { audio.isActive }
    func pause() { audio.stop() }
    func resume() {}

    func makeBody(compact: Bool, context: SharedSensorContext) -> AnyView {
        audio.sharedContext = context
        return AnyView(AcousticFFTView(audio: audio, logLibrary: logLibrary, compact: compact))
    }
}
