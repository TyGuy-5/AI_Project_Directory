import SwiftUI

struct EMFAnomalyView: View {
    @ObservedObject var engine: EMFAnomalyEngine
    let compact: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if compact {
                HStack(spacing: 8) {
                    MetricCell(label: "DELTA EMF", value: String(format: "%.1f µT", engine.magAnomalyUT))
                    MetricCell(label: "STATE", value: engine.isMagScopeActive ? "LIVE" : "IDLE")
                }
            } else {
                magScopeSection
            }
        }
    }

    private var magScopeSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(String(format: "|ΔB| = %.1f µT", engine.magAnomalyUT))
                        .font(.system(size: 16, weight: .bold, design: .monospaced))
                        .foregroundStyle(engine.magAnomalyUT > 80.0 ? LabTheme.crimson : (engine.magAnomalyUT > 25.0 ? LabTheme.amber : LabTheme.teal))
                    Text(engine.magStatusText).font(.system(size: 10.5, design: .monospaced)).foregroundStyle(LabTheme.secondaryText)
                }
                Spacer()
                Button(engine.isMagScopeActive ? "Stop" : "Start Scope") { engine.toggleMagScope() }
                    .buttonStyle(LabActionButtonStyle(color: engine.isMagScopeActive ? LabTheme.crimson : LabTheme.teal, isActive: engine.isMagScopeActive))
            }
            LabSegmentBar(items: EMFScopeMode.allCases, selection: $engine.scopeMode, title: \.rawValue, accent: LabTheme.teal)
            HStack(spacing: 8) {
                MetricCell(label: "ΔX", value: String(format: "%+.1f µT", engine.magDeltaX))
                MetricCell(label: "ΔY", value: String(format: "%+.1f µT", engine.magDeltaY))
                MetricCell(label: "ΔZ", value: String(format: "%+.1f µT", engine.magDeltaZ))
            }
            SparklineChartView(values: engine.magHistory, color: LabTheme.teal, title: "CALIBRATED ANOMALY MAGNITUDE (µT)", unit: "µT")
            Button("Zero Baseline Now") { engine.zeroMagBaseline() }
                .buttonStyle(LabActionButtonStyle(color: LabTheme.slate))
                .frame(maxWidth: .infinity)
        }
    }
}
