import Foundation
import SwiftUI

extension AudioIntelligencePlugin: InstrumentPlugin {
    var descriptor: InstrumentDescriptor {
        InstrumentDescriptor(
            id: "plugin.audioIntel",
            title: "Audio AI: Sound, Speech & Shazam",
            subtitle: "SoundAnalysis (300+ classes), Speech-to-Text & ShazamKit",
            symbol: "waveform.badge.magnifyingglass",
            accentHex: 0xBF2126,
            category: .audioAcoustics,
            tags: [.audio, .dsp],
            resources: [.audioPlayAndRecord],
            permissions: [.microphone, .speechRecognition],
            requirements: [],
            isPassiveSafe: false,
            infoOverview: "Combines three on-device/Apple audio intelligence pipelines sharing one AVAudioEngine and exclusive microphone lease: SoundAnalysis acoustic event classification, Speech live transcription (with SensorLogs export), and ShazamKit track matching.",
            hardwareSource: "AVAudioEngine | SoundAnalysis (.version1) | Speech | ShazamKit",
            usageTips: "SoundAnalysis runs fully on-device. Speech may prompt for Speech Recognition access. ShazamKit requires enabling the ShazamKit app service in Apple Developer portal for signed builds."
        )
    }

    func makeBody(compact: Bool, context: SharedSensorContext) -> AnyView {
        boundContext = context
        return AnyView(AudioIntelligenceView(plugin: self, context: context, compact: compact))
    }
}
