import Foundation
import SwiftUI

extension SpatialMicMatrixPlugin: InstrumentPlugin {
    var descriptor: InstrumentDescriptor {
        InstrumentDescriptor(
            id: "plugin.spatialMicMatrix",
            title: "Spatial Mic Capsule Matrix",
            subtitle: "Switch mic capsules, L/R phase correlation & DSP mode",
            symbol: "mic.and.signal.meter",
            accentHex: 0x0A7D85,
            category: .audioAcoustics,
            tags: [.audio, .dsp],
            resources: [.audioPlayAndRecord],
            permissions: [.microphone],
            requirements: [],
            isPassiveSafe: false,
            infoOverview: "Enumerates the iPhone's physical microphone capsules via AVAudioSession dataSources, compares Measurement vs. Voice Chat processing (with optional Bluetooth HFP), and measures L/R RMS dBFS and stereo Pearson phase correlation.",
            hardwareSource: "AVAudioSession DataSources | AVAudioEngine Stereo Tap | L/R Correlation",
            usageTips: "Start monitoring first to activate input capsules on iOS. If only 1 mono channel is available from the current route, a Mono badge appears."
        )
    }

    func makeBody(compact: Bool, context: SharedSensorContext) -> AnyView {
        boundContext = context
        return AnyView(SpatialMicMatrixView(plugin: self, context: context, compact: compact))
    }
}
