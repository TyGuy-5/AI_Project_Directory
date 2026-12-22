import SwiftUI

struct DopplerVelocimeterView: View {
    @ObservedObject var plugin: DopplerVelocimeterPlugin
    @ObservedObject var context: SharedSensorContext
    let compact: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(String(format: "%+.2f m/s", plugin.velocityMps))
                        .font(.system(size: 18, weight: .bold, design: .monospaced))
                        .monospacedDigit()
                        .foregroundStyle(plugin.velocityMps > 0.05 ? LabTheme.emerald : (plugin.velocityMps < -0.05 ? LabTheme.crimson : LabTheme.primaryText))
                    Text(plugin.statusText)
                        .font(.system(size: 10.5, design: .monospaced))
                        .foregroundStyle(LabTheme.secondaryText)
                        .lineLimit(1)
                }
                Spacer()
                Button(plugin.isActive ? "Stop" : "Start CW") { plugin.toggle(context: context) }
                    .buttonStyle(LabActionButtonStyle(color: plugin.isActive ? LabTheme.crimson : LabTheme.teal, isActive: plugin.isActive))
            }

            HStack(spacing: 8) {
                MetricCell(label: "SHIFT Δf", value: String(format: "%+.1f Hz", plugin.dopplerShiftHz))
                MetricCell(label: "PEAK |V|", value: String(format: "%.2f m/s", plugin.peakVelocityMps))
                MetricCell(label: "CARRIER", value: String(format: "%.1f kHz", plugin.carrierFreqHz / 1000.0))
            }

            if !compact {
                SparklineChartView(values: plugin.velocityHistory, color: LabTheme.teal, title: "SIGNED VELOCITY (m/s)", unit: "m/s")
            }
        }
    }
}
