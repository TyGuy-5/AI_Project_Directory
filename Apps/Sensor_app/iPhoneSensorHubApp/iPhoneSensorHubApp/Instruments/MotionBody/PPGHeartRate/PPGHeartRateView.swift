import SwiftUI
import Combine
import Foundation
@preconcurrency import AVFoundation
import QuartzCore
import Darwin

struct PPGHeartRateView: View {
    @ObservedObject var plugin: PPGHeartRatePlugin
    @ObservedObject var context: SharedSensorContext
    let compact: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(plugin.bpm.map { "\($0) BPM" } ?? "-- BPM")
                        .font(.system(size: 20, weight: .bold, design: .monospaced))
                        .monospacedDigit()
                        .foregroundStyle(plugin.fingerDetected ? LabTheme.crimson : LabTheme.primaryText)
                    Text(plugin.statusText)
                        .font(.system(size: 11))
                        .foregroundStyle(LabTheme.secondaryText)
                        .lineLimit(1)
                }
                Spacer()
                Button(plugin.isActive ? "Stop" : "Measure") { plugin.toggle(context: context) }
                    .buttonStyle(LabActionButtonStyle(color: LabTheme.crimson, isActive: plugin.isActive))
            }

            HStack(spacing: 8) {
                MetricCell(label: "LAST RR", value: plugin.lastRRMs.map { String(format: "%.0f ms", $0) } ?? "--")
                MetricCell(label: "HRV RMSSD", value: plugin.rmssdMs.map { String(format: "%.1f ms", $0) } ?? "--")
                MetricCell(label: "SDNN", value: plugin.sdnnMs.map { String(format: "%.1f ms", $0) } ?? "--")
            }

            if !compact {
                SparklineChartView(values: plugin.waveform, color: LabTheme.crimson, title: "OPTICAL PPG WAVEFORM", unit: "ac")
            }
        }
    }
}
