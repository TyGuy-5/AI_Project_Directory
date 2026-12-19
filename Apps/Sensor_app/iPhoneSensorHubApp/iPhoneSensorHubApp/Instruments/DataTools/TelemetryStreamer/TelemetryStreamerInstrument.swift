import Foundation
import SwiftUI

extension TelemetryStreamerPlugin: InstrumentPlugin {
    var descriptor: InstrumentDescriptor {
        InstrumentDescriptor(
            id: "plugin.telemetryStreamer",
            title: "Live UDP / TCP / OSC Streamer",
            subtitle: "Stream JSON or Open Sound Control packets over Wi-Fi",
            symbol: "antenna.radiowaves.left.and.right.circle",
            accentHex: 0x1459C7,
            category: .dataTools,
            tags: [.data, .network, .tools],
            resources: [],
            permissions: [.localNetwork],
            requirements: [],
            isPassiveSafe: false,
            infoOverview: "Streams live multi-sensor telemetry (IMU, magnetometer, GPS, battery, acoustic SPL, CPU) at 1–20 Hz over local Wi-Fi as newline-delimited JSON (UDP/TCP) or binary Open Sound Control (OSC 1.0) packets.",
            hardwareSource: "Network.framework NWConnection (UDP / TCP) | Binary OSC 1.0 Encoder",
            usageTips: "Enter target IP and port (1–65535), select protocol, and tap Stream. Changing rate reschedules the timer live."
        )
    }

    func makeBody(compact: Bool, context: SharedSensorContext) -> AnyView {
        boundContext = context
        return AnyView(TelemetryStreamerView(plugin: self, context: context, compact: compact))
    }
}
