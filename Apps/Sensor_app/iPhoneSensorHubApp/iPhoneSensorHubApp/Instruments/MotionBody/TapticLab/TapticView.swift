import SwiftUI

struct TapticView: View {
    @ObservedObject var taptic: TapticResonanceManager
    @ObservedObject var motion: MotionHub
    let compact: Bool

    var body: some View {
VStack(alignment: .leading, spacing: 12) {
    Text(taptic.statusText).font(.system(size: 11, design: .monospaced)).foregroundStyle(LabTheme.secondaryText)
    HStack(spacing: 8) {
        Button { taptic.fireTransientPulse() } label: { Label("Pulse", systemImage: "bolt.horizontal.fill").frame(maxWidth: .infinity) }
            .buttonStyle(LabActionButtonStyle(color: LabTheme.amber))
        Button { taptic.toggleContinuousDrive() } label: { Label(taptic.isContinuousActive ? "Stop" : "Drive", systemImage: taptic.isContinuousActive ? "stop.fill" : "infinity").frame(maxWidth: .infinity) }
            .buttonStyle(LabActionButtonStyle(color: taptic.isContinuousActive ? LabTheme.crimson : LabTheme.emerald, isActive: taptic.isContinuousActive))
        Button { taptic.fireResonanceSweep() } label: { Label(taptic.isSweeping ? "\(taptic.currentSweepSharpnessPct)%" : "Sweep", systemImage: "waveform").frame(maxWidth: .infinity) }
            .buttonStyle(LabActionButtonStyle(color: LabTheme.cobalt, isActive: taptic.isSweeping))
    }
    if !compact {
        VStack(spacing: 6) {
            HStack {
                Text(String(format: "Intensity: %.0f%%", taptic.intensity * 100)).font(.system(size: 11, weight: .bold, design: .monospaced))
                Spacer()
                Text(String(format: "Sweep: %.1fs", taptic.sweepDurationSec)).font(.system(size: 11, weight: .bold, design: .monospaced)).foregroundStyle(LabTheme.cobalt)
            }
            Slider(value: $taptic.intensity, in: 0.1...1.0)
            HStack { Text(String(format: "Sharpness: %.0f%%", taptic.sharpness * 100)).font(.system(size: 11, weight: .bold, design: .monospaced)); Spacer() }
            Slider(value: $taptic.sharpness, in: 0.0...1.0)
            Slider(value: $taptic.sweepDurationSec, in: 0.5...5.0, step: 0.5)
        }
        LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 6) {
            ForEach(TapticPatternPreset.allCases) { preset in
                Button(preset.rawValue) { taptic.firePattern(preset) }
                    .font(.system(size: 11, weight: .bold)).lineLimit(1).minimumScaleFactor(0.8)
                    .frame(maxWidth: .infinity, minHeight: 36).background(LabTheme.wellSurface).foregroundStyle(LabTheme.primaryText)
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(LabTheme.hairline, lineWidth: 1)).clipShape(RoundedRectangle(cornerRadius: 8))
            }
        }
        HStack(spacing: 10) {
            Button { taptic.toggleMetronome() } label: { Label(taptic.isMetronomeActive ? "Stop BPM" : "Metronome", systemImage: "metronome") }
                .buttonStyle(LabActionButtonStyle(color: LabTheme.amber, isActive: taptic.isMetronomeActive))
            VStack(alignment: .leading, spacing: 2) {
                Text("\(Int(taptic.metronomeBPM)) BPM").font(.system(size: 11, weight: .bold, design: .monospaced))
                Slider(value: $taptic.metronomeBPM, in: 40...200, step: 2)
            }
        }
        HStack(spacing: 8) {
            MetricCell(label: "PEAK G", value: String(format: "%.3f g", taptic.peakMeasuredG))
            MetricCell(label: "RESONANCE", value: taptic.peakMeasuredG > 0 ? "\(taptic.peakResonanceSharpnessPct)% Sharp" : "--")
            MetricCell(label: "LIVE VIB", value: String(format: "%.3f g", motion.userVibrationG))
        }
    }
}
    }
}
