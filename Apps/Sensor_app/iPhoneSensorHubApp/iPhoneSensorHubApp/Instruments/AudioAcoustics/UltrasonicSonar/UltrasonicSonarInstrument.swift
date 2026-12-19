import Foundation
import SwiftUI

extension UltrasonicSonarPlugin: InstrumentPlugin {
    var descriptor: InstrumentDescriptor {
        InstrumentDescriptor(
            id: "plugin.ultrasonicSonar",
            title: "Ultrasonic Acoustic Sonar",
            subtitle: "18.5–20.5 kHz matched-filter echo rangefinder",
            symbol: "wave.3.forward",
            accentHex: 0x0A7D85,
            category: .audioAcoustics,
            tags: [.audio, .dsp, .spatial],
            resources: [.audioPlayAndRecord],
            permissions: [.microphone],
            requirements: [],
            isPassiveSafe: false,
            infoOverview: "Transmits a phase-integrated 6 ms near-ultrasonic chirp (18.5–20.5 kHz) and cross-correlates incoming microphone echoes against the un-reversed reference chirp via Accelerate vDSP_conv (pulse compression) to estimate close-range target distance.",
            hardwareSource: "AVAudioEngine Duplex I/O | Accelerate vDSP Cross-Correlation | 18.5–20.5 kHz Chirp",
            usageTips: "Point the bottom speaker/mic toward a flat wall or hand 0.25–2.5 m away in a quiet room. Adjust speed of sound for ambient temperature if needed."
        )
    }

    func makeBody(compact: Bool, context: SharedSensorContext) -> AnyView {
        boundContext = context
        return AnyView(UltrasonicSonarView(plugin: self, context: context, compact: compact))
    }
}
