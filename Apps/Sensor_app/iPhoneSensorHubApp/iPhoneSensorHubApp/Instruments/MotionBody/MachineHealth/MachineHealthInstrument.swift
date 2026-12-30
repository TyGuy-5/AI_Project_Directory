import Foundation
import SwiftUI

extension MachineHealthPlugin: InstrumentPlugin {
    var descriptor: InstrumentDescriptor {
        InstrumentDescriptor(
            id: "plugin.machineHealth",
            title: "Machine Health (Spectrum Diff)",
            subtitle: "Save baseline vibration FFT & compare delta dB",
            symbol: "gearshape.2.fill",
            accentHex: 0xB84517,
            category: .motionBody,
            tags: [.field, .dsp, .data, .tools],
            resources: [],
            permissions: [.motion],
            requirements: [],
            isPassiveSafe: false,
            infoOverview: "Snapshots a reference machine vibration spectrum (0–50 Hz) from the shared Vibration FFT engine to SensorLogs/machine_baselines.json, then compares future runs bin-by-bin in ΔdB to detect bearing wear, imbalance, or loose mounts.",
            hardwareSource: "Shared VibrationFFTEngine (100 Hz CMMotionManager)",
            usageTips: "Rest the phone against the exact same spot on a washer, fan, or motor each time. Save a known-good baseline first, then tap Compare months later."
        )
    }

    func makeBody(compact: Bool, context: SharedSensorContext) -> AnyView {
        boundContext = context
        return AnyView(MachineHealthView(plugin: self, compact: compact))
    }
}
