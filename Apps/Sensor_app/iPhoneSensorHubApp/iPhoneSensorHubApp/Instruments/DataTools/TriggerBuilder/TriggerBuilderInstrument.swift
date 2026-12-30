import Foundation
import SwiftUI

extension TriggerBuilderPlugin: InstrumentPlugin {
    var descriptor: InstrumentDescriptor {
        InstrumentDescriptor(
            id: "plugin.triggerBuilder",
            title: "Trigger Builder (10 s Pre/Post)",
            subtitle: "Compound AND/OR rules saving 20 s event windows",
            symbol: "bolt.badge.clock.fill",
            accentHex: 0xBF2126,
            category: .dataTools,
            tags: [.tools, .data, .dsp, .lowPower],
            resources: [],
            permissions: [],
            requirements: [],
            isPassiveSafe: false,
            infoOverview: "Replaces fixed anomaly thresholds with composable AND/OR rules across vibration, total G, EMF, SPL, barometer, and CPU. Maintains a continuous 10-second pre-event ring buffer at 5 Hz and saves 10 seconds before plus 10 seconds after every trigger to a calibration-stamped CSV.",
            hardwareSource: "SharedSensorContext Ring Buffer (no duplicate hardware owners)",
            usageTips: "Start Motion (IMU/EMF) or Acoustic FFT before arming so live channels populate. Each capture saves to SensorLogs as trigger_<timestamp>.csv."
        )
    }

    func makeBody(compact: Bool, context: SharedSensorContext) -> AnyView {
        boundContext = context
        return AnyView(TriggerBuilderView(plugin: self, context: context, compact: compact))
    }
}
