import Foundation
import SwiftUI

extension ExperimentNotebookPlugin: InstrumentPlugin {
    var descriptor: InstrumentDescriptor {
        InstrumentDescriptor(
            id: "plugin.experimentNotebook",
            title: "Experiment Notebook",
            subtitle: "Multi-channel logger, annotations & stamped reports",
            symbol: "note.text.badge.plus",
            accentHex: 0x0A7D85,
            category: .dataTools,
            tags: [.tools, .data, .lowPower],
            resources: [],
            permissions: [],
            requirements: [],
            isPassiveSafe: false,
            infoOverview: "Select any subset of live sensor channels, record timestamped runs at 1–5 Hz, add inline annotations during the experiment, and export a calibration-stamped CSV plus a Markdown report containing per-channel min/mean/max/SD statistics.",
            hardwareSource: "SharedSensorContext Snapshot Feed | CalibrationStore",
            usageTips: "Activate the source instruments you want to log (e.g., Motion/IMU, Acoustic FFT, Light Meter) before pressing Record."
        )
    }

    func makeBody(compact: Bool, context: SharedSensorContext) -> AnyView {
        boundContext = context
        return AnyView(ExperimentNotebookView(plugin: self, context: context, compact: compact))
    }
}
