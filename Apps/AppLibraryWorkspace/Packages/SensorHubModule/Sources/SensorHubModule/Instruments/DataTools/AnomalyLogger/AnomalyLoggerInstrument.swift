import Foundation
import SwiftUI

extension AnomalyLoggerPlugin: InstrumentPlugin {
    var descriptor: InstrumentDescriptor {
        InstrumentDescriptor(
            id: "plugin.anomalyLogger",
            title: "Anomaly Trigger Logger",
            subtitle: "Threshold watchdog for Vibration G, EMF µT & SPL",
            symbol: "exclamationmark.triangle",
            accentHex: 0xBF2126,
            category: .dataTools,
            tags: [.data, .tools, .passive, .lowPower],
            resources: [],
            permissions: [.microphone],
            requirements: [],
            isPassiveSafe: true,
            infoOverview: "Monitors live Vibration (g), Magnetic Field (µT), and Acoustic SPL (dB) with independent per-rule 3-second cooldowns and saves timestamped JSON snapshots automatically whenever thresholds are exceeded. Optionally attaches to AudioEngineHub as a shared input tap alongside Acoustic FFT.",
            hardwareSource: "SharedSensorContext Watchdog | AudioEngineHub Shared Tap | JSON Capture",
            usageTips: "Enable 'Shared Mic SPL Tap' to monitor SPL even when Acoustic FFT is stopped, or leave it off to passively read SPL whenever Acoustic FFT is running without claiming the mic."
        )
    }

    func makeBody(compact: Bool, context: SharedSensorContext) -> AnyView {
        boundContext = context
        return AnyView(AnomalyLoggerView(plugin: self, context: context, compact: compact))
    }
}
