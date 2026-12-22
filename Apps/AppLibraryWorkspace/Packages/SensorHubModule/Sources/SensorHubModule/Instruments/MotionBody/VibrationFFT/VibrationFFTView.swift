import SwiftUI

struct VibrationFFTView: View {
    @ObservedObject var engine: VibrationFFTEngine
    let compact: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if compact {
                HStack(spacing: 8) {
                    MetricCell(label: "DOM FREQ", value: String(format: "%.1f Hz", engine.vibDominantHz))
                    MetricCell(label: "PEAK AMP", value: String(format: "%.3f g", engine.vibPeakAmplitudeG))
                }
            } else {
                vibFFTSection
            }
        }
    }

private var vibFFTSection: some View {
    VStack(alignment: .leading, spacing: 10) {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(String(format: "Peak: %.1f Hz (%.0f RPM)", engine.vibDominantHz, engine.vibDominantHz * 60.0))
                    .font(.system(size: 15, weight: .bold, design: .monospaced))
                    .monospacedDigit()
                Text(engine.isVibFFTActive ? String(format: "100 Hz Shared IMU | Peak %.3f g", engine.vibPeakAmplitudeG) : "Shared IMU idle (tap Start for 100 Hz FFT)")
                    .font(.system(size: 10.5, design: .monospaced))
                    .foregroundStyle(LabTheme.secondaryText)
            }
            Spacer()
            Button(engine.isVibFFTActive ? "Stop" : "Start FFT") { engine.toggleVibFFT() }
                .buttonStyle(LabActionButtonStyle(color: engine.isVibFFTActive ? LabTheme.crimson : LabTheme.copper, isActive: engine.isVibFFTActive))
        }
        if engine.isVibFFTActive && engine.vibBufferProgress < 1.0 {
            ProgressView(value: engine.vibBufferProgress).tint(LabTheme.copper)
        }
        HStack(alignment: .bottom, spacing: 2) {
            ForEach(0..<engine.vibSpectrumBins.count, id: \.self) { idx in
                let v = CGFloat(engine.vibSpectrumBins[idx])
                RoundedRectangle(cornerRadius: 1.5)
                    .fill(v > 0.7 ? LabTheme.crimson : LabTheme.copper)
                    .frame(height: Swift.max(3, v * 68))
                    .frame(maxWidth: .infinity)
            }
        }
        .frame(height: 74, alignment: .bottom)
        .padding(6)
        .background(LabTheme.wellSurface)
        .clipShape(RoundedRectangle(cornerRadius: 8))
        HStack(spacing: 8) {
            MetricCell(label: "X PEAK", value: String(format: "%.1f Hz", engine.vibPeakXHz))
            MetricCell(label: "Y PEAK", value: String(format: "%.1f Hz", engine.vibPeakYHz))
            MetricCell(label: "Z PEAK", value: String(format: "%.1f Hz", engine.vibPeakZHz))
        }
    }
}
}
