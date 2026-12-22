import SwiftUI
import Combine
import Foundation
@preconcurrency import AVFoundation
import Darwin

struct RoomRT60View: View {
    @ObservedObject var plugin: RoomRT60Plugin
    @ObservedObject var context: SharedSensorContext
    let compact: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(plugin.rt60Seconds.map { String(format: "RT60 %.2f s", $0) } ?? "-- s")
                        .font(.system(size: 18, weight: .bold, design: .monospaced))
                        .monospacedDigit()
                        .foregroundStyle(LabTheme.primaryText)
                    Text(plugin.statusText)
                        .font(.system(size: 11))
                        .foregroundStyle(LabTheme.secondaryText)
                        .lineLimit(1)
                }
                Spacer()
                Button(plugin.isListening ? "Cancel" : "Arm Clap") {
                    plugin.armClapTrigger(context: context)
                }
                .buttonStyle(LabActionButtonStyle(color: plugin.isListening ? LabTheme.crimson : LabTheme.teal, isActive: plugin.isListening))
            }

            HStack(spacing: 8) {
                MetricCell(label: "RT60 (T20)", value: plugin.rt60Seconds.map { String(format: "%.2f s", $0) } ?? "--")
                MetricCell(label: "EARLY DECAY", value: plugin.edtSeconds.map { String(format: "%.2f s", $0) } ?? "--")
                MetricCell(label: "IMPULSE PEAK", value: String(format: "%.1f dB", plugin.peakImpulseDB))
            }

            if !compact {
                Button("Emit Acoustic Pulse & Measure") {
                    plugin.fireChirpMeasurement(context: context)
                }
                .buttonStyle(LabActionButtonStyle(color: LabTheme.cobalt))
                .frame(maxWidth: .infinity)
                .disabled(plugin.isListening)

                SparklineChartView(values: plugin.schroederCurveDB, color: LabTheme.teal, title: "SCHROEDER DECAY CURVE", unit: "dB")
                SparklineChartView(values: plugin.bodeResponseDB, color: LabTheme.cobalt, title: "ROOM FREQ RESPONSE (200 Hz–4 kHz)", unit: "dB")
            }
        }
    }
}
