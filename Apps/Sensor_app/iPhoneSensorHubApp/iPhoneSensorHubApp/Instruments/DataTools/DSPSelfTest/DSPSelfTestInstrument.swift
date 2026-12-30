import Foundation
import SwiftUI

extension DSPSelfTestPlugin: InstrumentPlugin {
    var descriptor: InstrumentDescriptor {
        InstrumentDescriptor(
            id: "plugin.dspSelfTest",
            title: "DSP Self-Test Suite",
            subtitle: "Synthetic verification for FFT, Doppler, IEEE 1789 & math",
            symbol: "checkmark.shield.fill",
            accentHex: 0x0F8547,
            category: .dataTools,
            tags: [.tools, .dsp, .data, .lowPower],
            resources: [],
            permissions: [],
            requirements: [],
            isPassiveSafe: true,
            infoOverview: "Feeds deterministic synthetic signals through the app's exact math routines: vDSP Hann FFT unity gain & Parseval RMS, Doppler ±100 bin velocity recovery, IEEE 1789-2015 flicker boundaries, EMF world-frame rotation, sample-counted DTMF framing, GPX elevation hysteresis, 2 cm voxel deduplication, and binary STL millimetre scaling.",
            hardwareSource: "Accelerate vDSP | simd | In-App Synthetic Generators",
            usageTips: "Run after any DSP edit or iOS update to catch regressions before field measurements. Exports a calibration-stamped JSON report."
        )
    }

    func makeBody(compact: Bool, context: SharedSensorContext) -> AnyView {
        boundContext = context
        return AnyView(DSPSelfTestView(plugin: self, compact: compact))
    }

    func pause() {}
    func resume() {}
}
