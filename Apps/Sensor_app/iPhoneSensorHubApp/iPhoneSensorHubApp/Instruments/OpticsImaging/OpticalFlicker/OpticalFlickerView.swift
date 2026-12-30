import SwiftUI

struct OpticalFlickerView: View {
    @ObservedObject var plugin: OpticalFlickerPlugin
    @ObservedObject var context: SharedSensorContext
    let compact: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(plugin.flickerFreqHz > 0 ? String(format: "%.1f Hz", plugin.flickerFreqHz) : "DC / Unresolved")
                        .font(.system(size: 17, weight: .bold, design: .monospaced))
                        .monospacedDigit()
                        .foregroundStyle(LabTheme.primaryText)
                    Text("\(plugin.statusText) · \(plugin.activeBandLabel)")
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(LabTheme.secondaryText)
                        .lineLimit(2)
                }
                Spacer()
                Button(plugin.isActive ? "Stop" : "Measure") { plugin.toggle(context: context) }
                    .buttonStyle(LabActionButtonStyle(color: plugin.isActive ? LabTheme.crimson : LabTheme.amber, isActive: plugin.isActive))
            }

            HStack(spacing: 8) {
                MetricCell(label: "MOD DEPTH", value: String(format: "%.1f%%", plugin.modulationDepthPct))
                MetricCell(label: "FLICKER IDX", value: String(format: "%.3f", plugin.flickerIndex))
                MetricCell(label: "IEEE 1789", value: plugin.riskRating, accent: plugin.riskRating.contains("High") ? LabTheme.crimson : LabTheme.emerald)
            }

            if !compact {
                SparklineChartView(values: plugin.scanlineWave, color: LabTheme.amber, title: "ROLLING-SHUTTER LUMA PROFILE", unit: "Y")
                HStack {
                    Text(String(format: "Readout Cal: %.1f ms", plugin.sensorReadoutMs))
                        .font(.system(size: 10.5, design: .monospaced))
                        .foregroundStyle(LabTheme.secondaryText)
                    Slider(value: $plugin.sensorReadoutMs, in: 2.0...16.0, step: 0.1)
                        .onChange(of: plugin.sensorReadoutMs) { _, _ in plugin.syncReadoutMs() }
                }
            }
        }
    }
}
