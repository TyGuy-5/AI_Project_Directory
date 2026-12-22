import SwiftUI

struct VariometerView: View {
    @ObservedObject var engine: VariometerEngine
    let compact: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if compact {
                HStack(spacing: 8) {
                    MetricCell(label: "QNH ALT", value: String(format: "%.1f m", engine.calibratedAltM))
                    MetricCell(label: "VSI", value: String(format: "%+.2f m/s", engine.verticalSpeedMps))
                }
            } else {
                variometerSection
            }
        }
        .onAppear { engine.ensureVarioSubscribed() }
    }

private var variometerSection: some View {
    VStack(alignment: .leading, spacing: 10) {
        HStack {
            VStack(alignment: .leading, spacing: 2) {
                Text(String(format: "%+.2f m/s (%+.0f fpm)", engine.verticalSpeedMps, engine.verticalSpeedMps * 196.85))
                    .font(.system(size: 15, weight: .bold, design: .monospaced))
                    .foregroundStyle(engine.verticalSpeedMps > 0.25 ? LabTheme.emerald : (engine.verticalSpeedMps < -0.5 ? LabTheme.crimson : LabTheme.primaryText))
                Text(engine.varioStatusText).font(.system(size: 10.5, design: .monospaced)).foregroundStyle(LabTheme.secondaryText)
            }
            Spacer()
            Button(engine.varioAudioEnabled ? "Mute Tone" : "Audio Cue") { engine.toggleVarioAudio() }
                .buttonStyle(LabActionButtonStyle(color: engine.varioAudioEnabled ? LabTheme.crimson : LabTheme.cobalt, isActive: engine.varioAudioEnabled))
        }
        HStack(spacing: 8) {
            MetricCell(label: "ALT (QNH)", value: String(format: "%.1f m", engine.calibratedAltM))
            MetricCell(label: "ALT (FT)", value: String(format: "%.0f ft", engine.calibratedAltM * 3.28084))
            MetricCell(label: "PRESSURE", value: String(format: "%.1f hPa", engine.rawPressureHPa))
        }
        HStack {
            Text(String(format: "QNH: %.2f hPa", engine.qnhHPa)).font(.system(size: 11, design: .monospaced))
            Slider(value: $engine.qnhHPa, in: 950...1050, step: 0.25)
        }
        SparklineChartView(values: engine.varioHistory, color: LabTheme.emerald, title: "VERTICAL SPEED (m/s)", unit: "m/s")
    }
    .onAppear { engine.ensureVarioSubscribed() }
}
}
