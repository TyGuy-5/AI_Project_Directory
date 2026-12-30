import Foundation
import SwiftUI

extension WiFiRSSIRadarPlugin: InstrumentPlugin {
    var descriptor: InstrumentDescriptor {
        InstrumentDescriptor(
            id: "plugin.wifiRSSIRadar",
            title: "Wi-Fi RSSI Presence Radar",
            subtitle: "Laptop SSE stream · motion energy, Z-score & anomalies",
            symbol: "dot.radiowaves.left.and.right",
            accentHex: 0x1459C7,
            category: .wirelessNetwork,
            tags: [.wireless, .network, .field, .dsp],
            resources: [],
            permissions: [.localNetwork],
            requirements: [],
            isPassiveSafe: false,
            infoOverview: "Streams Hampel-filtered Wi-Fi RSSI, slow baseline detrending, RMS motion energy, robust Z-score, and hysteretic room state (EMPTY / STILL / MOTION / ACTIVE) over Server-Sent Events from your laptop running laptop_wifi_sensor.py (port 8731). Detects presence and coarse motion — including someone crossing behind a thin interior wall along the laptop-to-router line. Breathing rate, heart rate, and skeletal pose physically require multi-subcarrier CSI hardware and are intentionally omitted.",
            hardwareSource: "Companion laptop Wi-Fi radio (macOS/Windows/Linux or ping RTT fallback) via HTTP SSE + URLSession.bytes",
            usageTips: "Run `python3 laptop_wifi_sensor.py` (from Apps/Sensor_app/) or add `--backend simulate` / `--backend ping`. Disable VPNs, enter the printed IP:8731, tap Connect, and stay still 6–10 s until CALIBRATING clears to EMPTY. Tap the radar scope for Full-Screen Mode."
        )
    }

    func makeBody(compact: Bool, context: SharedSensorContext) -> AnyView {
        boundContext = context
        return AnyView(WiFiRSSIRadarView(plugin: self, context: context, compact: compact))
    }
}
