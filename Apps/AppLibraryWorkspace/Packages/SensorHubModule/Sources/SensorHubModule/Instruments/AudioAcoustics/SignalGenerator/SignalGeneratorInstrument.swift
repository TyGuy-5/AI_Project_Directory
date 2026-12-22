import Foundation
import SwiftUI

extension SignalGeneratorPlugin: InstrumentPlugin {
    var descriptor: InstrumentDescriptor {
        InstrumentDescriptor(
            id: "plugin.signalGenerator",
            title: "Stereo Signal Generator",
            subtitle: "Sine, Square, Tri, Saw, Chirp & White/Pink/Brown noise",
            symbol: "waveform.badge.plus",
            accentHex: 0x1459C7,
            category: .audioAcoustics,
            tags: [.audio, .dsp],
            resources: [.audioPlayback],
            permissions: [],
            requirements: [],
            isPassiveSafe: false,
            infoOverview: "Synthesizes real-time stereo audio waveforms (Sine, Square, Triangle, Sawtooth, smooth logarithmic Chirp sweep 40 Hz–16 kHz, White, Pink, and Brown noise) via AVAudioSourceNode with logarithmic frequency sliders and independent L/R frequency and phase offset.",
            hardwareSource: "AVAudioEngine | AVAudioSourceNode Stereo DSP | SharedAudioSessionHelper",
            usageTips: "Start with lower gain (15–25%) before attaching headphones or USB-C audio interfaces. Log-scaled frequency sliders give fine low-bass resolution."
        )
    }

    func makeBody(compact: Bool, context: SharedSensorContext) -> AnyView {
        boundContext = context
        return AnyView(SignalGeneratorView(plugin: self, context: context, compact: compact))
    }
}
