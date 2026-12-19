import Foundation
import SwiftUI

extension RoomRT60Plugin: InstrumentPlugin {
    var descriptor: InstrumentDescriptor {
        InstrumentDescriptor(
            id: "plugin.roomRT60",
            title: "Room Acoustics & RT60 Meter",
            subtitle: "Clap or calibrated chirp impulse with Schroeder T20 regression",
            symbol: "building.columns",
            accentHex: 0xBF2126,
            category: .audioAcoustics,
            tags: [.audio, .dsp],
            resources: [.audioPlayAndRecord],
            permissions: [.microphone],
            requirements: [],
            isPassiveSafe: false,
            infoOverview: "Measures room reverberation decay time (RT60) using either a sharp hand-clap trigger or a 180 ms integrated logarithmic sine burst, applying noise-floor energy truncation, Schroeder backward integration, and least-squares linear regression over -5 to -25 dB (T20 x 3).",
            hardwareSource: "AVAudioEngine | Phase-Integrated Log Sweep | Schroeder T20 Regression",
            usageTips: "Tap Arm Clap and clap sharply, or tap Emit Pulse. Keep the room quiet during the 1.8-second tail capture."
        )
    }

    func makeBody(compact: Bool, context: SharedSensorContext) -> AnyView {
        boundContext = context
        return AnyView(RoomRT60View(plugin: self, context: context, compact: compact))
    }
}
