import SwiftUI

struct MachineHealthView: View {
    @ObservedObject var plugin: MachineHealthPlugin
    let compact: Bool

    private var statusAccent: Color {
        if plugin.healthStatus.contains("Anomaly") { return LabTheme.crimson }
        if plugin.healthStatus == "Monitor" { return LabTheme.amber }
        if plugin.healthStatus == "Healthy" { return LabTheme.emerald }
        return LabTheme.secondaryText
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(plugin.healthStatus)
                        .font(.system(size: 14, weight: .bold, design: .monospaced))
                        .foregroundStyle(statusAccent)
                    Text(plugin.statusText)
                        .font(.system(size: 10.5, design: .monospaced))
                        .foregroundStyle(LabTheme.secondaryText)
                        .lineLimit(2)
                }
                Spacer()
                Button(plugin.isComparing ? "Stop" : "Compare") {
                    plugin.toggleCompare()
                }
                .buttonStyle(LabActionButtonStyle(color: plugin.isComparing ? LabTheme.crimson : LabTheme.emerald, isActive: plugin.isComparing))
            }

            HStack(spacing: 8) {
                MetricCell(label: "MAX ΔdB", value: String(format: "%+.1f dB", plugin.maxDeltaDB), accent: statusAccent)
                MetricCell(label: "RMS ΔdB", value: String(format: "%.1f dB", plugin.rmsDeltaDB))
                MetricCell(label: "WORST HZ", value: String(format: "%.1f Hz", plugin.worstFreqHz), accent: LabTheme.copper)
            }

            if !compact {
                // Overlay spectrum: baseline (cobalt) vs live (copper)
                if let base = plugin.selectedBaseline {
                    Canvas { ctx, size in
                        let live = plugin.currentBins
                        let n = base.bins.count
                        guard n > 1 else { return }
                        var basePath = Path()
                        var livePath = Path()
                        for i in 0..<n {
                            let x = CGFloat(i) / CGFloat(n - 1) * size.width
                            let yb = size.height * (1.0 - CGFloat(min(1.0, max(0.0, base.bins[i]))))
                            let yl = size.height * (1.0 - CGFloat(min(1.0, max(0.0, i < live.count ? live[i] : 0))))
                            if i == 0 {
                                basePath.move(to: CGPoint(x: x, y: yb))
                                livePath.move(to: CGPoint(x: x, y: yl))
                            } else {
                                basePath.addLine(to: CGPoint(x: x, y: yb))
                                livePath.addLine(to: CGPoint(x: x, y: yl))
                            }
                        }
                        ctx.stroke(basePath, with: .color(LabTheme.cobalt.opacity(0.75)), lineWidth: 2)
                        ctx.stroke(livePath, with: .color(LabTheme.copper), lineWidth: 2)
                    }
                    .frame(height: 110)
                    .padding(8)
                    .background(LabTheme.wellSurface)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                }

                HStack(spacing: 8) {
                    TextField("Machine name", text: $plugin.baselineNameDraft)
                        .textFieldStyle(.roundedBorder)
                        .font(.system(size: 12))
                    Button("Save Baseline") {
                        plugin.saveCurrentBaseline()
                    }
                    .buttonStyle(LabActionButtonStyle(color: LabTheme.cobalt))
                }

                if !plugin.baselines.isEmpty {
                    ForEach(plugin.baselines) { b in
                        let selected = b.id == plugin.selectedBaselineID
                        HStack {
                            Button {
                                plugin.selectedBaselineID = b.id
                            } label: {
                                HStack {
                                    Image(systemName: selected ? "checkmark.circle.fill" : "circle")
                                        .foregroundStyle(selected ? LabTheme.cobalt : LabTheme.secondaryText)
                                    VStack(alignment: .leading, spacing: 1) {
                                        Text(b.name).font(.system(size: 12, weight: .semibold)).foregroundStyle(LabTheme.primaryText)
                                        Text(String(format: "Peak %.1f Hz · %.3f g", b.dominantHz, b.peakG))
                                            .font(.system(size: 9.5, design: .monospaced))
                                            .foregroundStyle(LabTheme.secondaryText)
                                    }
                                    Spacer()
                                }
                            }
                            .buttonStyle(.plain)

                            Button {
                                plugin.deleteBaseline(b.id)
                            } label: {
                                Image(systemName: "trash").font(.caption).foregroundStyle(LabTheme.crimson)
                            }
                            .buttonStyle(.plain)
                        }
                        .padding(8)
                        .background(LabTheme.wellSurface)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                    }
                }
            }
        }
    }
}
