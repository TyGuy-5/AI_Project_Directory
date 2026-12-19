import Foundation
import SwiftUI

extension DTMFModemPlugin: InstrumentPlugin {
    var descriptor: InstrumentDescriptor {
        InstrumentDescriptor(
            id: "plugin.dtmfModem",
            title: "DTMF, Morse & FSK Audio Modem",
            subtitle: "Goertzel touch-tone, full A–Z Morse & matched FSK",
            symbol: "phone.badge.waveform",
            accentHex: 0xB84517,
            category: .audioAcoustics,
            tags: [.audio, .dsp, .wireless],
            resources: [.audioPlayAndRecord],
            permissions: [.microphone],
            requirements: [],
            isPassiveSafe: false,
            infoOverview: "Decodes live microphone audio using a normalized 8-frequency Goertzel DTMF filter bank (697–1633 Hz), full A–Z/0–9 Morse tone envelope timing with character decoding, and matched 1200/2200 Hz FSK mark/space tones — plus transmits synthesized packets through the speaker.",
            hardwareSource: "AVAudioEngine | Normalized Goertzel Bank | Matched FSK 1200/2200 Hz",
            usageTips: "Tap Listen to decode DTMF keypads, Morse tones, or matched FSK (~47 baud) packets from another device's speaker, or tap Transmit to send."
        )
    }

    func makeBody(compact: Bool, context: SharedSensorContext) -> AnyView {
        boundContext = context
        return AnyView(DTMFModemView(plugin: self, context: context, compact: compact))
    }
}
