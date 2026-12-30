import SwiftUI

struct BatchedVibrationFFTView: View {
    @ObservedObject var plugin: BatchedVibrationFFTPlugin
    @ObservedObject var context: SharedSensorContext
    let compact: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(String(format: "%.1f Hz (%.0f RPM)", plugin.dominantHz, plugin.peakRPM))
                        .font(.system(size: 16, weight: .bold, design: .monospaced))
                        .monospacedDigit()
                        .foregroundStyle(LabTheme.primaryText)
                    Text(plugin.statusText)
                        .font(.system(size: 10.5, design: .monospaced))
                        .foregroundStyle(LabTheme.secondaryText)
                        .lineLimit(2)
                }
                Spacer()
                Button(plugin.isActive ? "Stop" : "Unavailable") { plugin.toggle(context: context) }
                    .buttonStyle(LabActionButtonStyle(color: plugin.isActive ? LabTheme.crimson : LabTheme.slate, isActive: plugin.isActive))
                    .disabled(!plugin.isSupported)
            }
            if !plugin.isSupported {
                Text("Apple presents CMBatchedSensorManager as an Apple Watch feature requiring an active HKWorkoutSession. Use the 100 Hz Vib FFT tab on iPhone.")
                    .font(.system(size: 10))
                    .foregroundStyle(LabTheme.amber)
            }

            HStack(spacing: 8) {
                MetricCell(label: "RATE", value: plugin.effectiveRateHz > 0 ? String(format: "%.0f Hz", plugin.effectiveRateHz) : "--")
                MetricCell(label: "PEAK G", value: String(format: "%.4f g", plugin.peakAmpG))
                MetricCell(label: "RMS G", value: String(format: "%.4f g", plugin.rmsG))
            }

            if !compact {
                HStack(alignment: .bottom, spacing: 1.5) {
                    ForEach(0..<plugin.spectrumBars.count, id: \.self) { i in
                        let v = CGFloat(plugin.spectrumBars[i])
                        RoundedRectangle(cornerRadius: 1.5)
                            .fill(v > 0.7 ? LabTheme.crimson : LabTheme.copper)
                            .frame(height: Swift.max(3, v * 78))
                            .frame(maxWidth: .infinity)
                    }
                }
                .frame(height: 84, alignment: .bottom)
                .padding(6)
                .background(LabTheme.wellSurface)
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(LabTheme.hairline, lineWidth: 1))
                .clipShape(RoundedRectangle(cornerRadius: 8))
            }
        }
    }
}
