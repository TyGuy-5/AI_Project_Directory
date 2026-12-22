import Foundation
import SwiftUI

extension DopplerVelocimeterPlugin: InstrumentPlugin {
    var descriptor: InstrumentDescriptor {
        InstrumentDescriptor(
            id: "plugin.dopplerRadar",
            title: "Acoustic CW Doppler Radar",
            subtitle: "19.5 kHz I/Q baseband signed velocity (±m/s)",
            symbol: "dot.radiowaves.forward",
            accentHex: 0x0A7D85,
            category: .audioAcoustics,
            tags: [.audio, .dsp, .spatial],
            resources: [.audioPlayAndRecord],
            permissions: [.microphone],
            requirements: [],
            isPassiveSafe: false,
            infoOverview: "Emits a continuous 19.5 kHz ultrasonic sine wave and demodulates returning echoes in quadrature (I/Q) baseband to measure signed Doppler shift and object velocity v = c·Δf / (2·f₀).",
            hardwareSource: "AVAudioEngine Duplex | Baseband I/Q Mixer | Complex vDSP FFT",
            usageTips: "Wave a flat hand or notebook toward and away from the bottom speaker/mic at 15–80 cm to observe positive (approaching) and negative (receding) velocity."
        )
    }

    func makeBody(compact: Bool, context: SharedSensorContext) -> AnyView {
        boundContext = context
        return AnyView(DopplerVelocimeterView(plugin: self, context: context, compact: compact))
    }
}
