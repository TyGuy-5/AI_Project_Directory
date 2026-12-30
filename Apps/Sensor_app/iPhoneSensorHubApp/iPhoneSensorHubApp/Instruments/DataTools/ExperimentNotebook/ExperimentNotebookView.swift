import SwiftUI

struct ExperimentNotebookView: View {
    @ObservedObject var plugin: ExperimentNotebookPlugin
    @ObservedObject var context: SharedSensorContext
    let compact: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(plugin.statusText)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(plugin.isRecording ? LabTheme.crimson : LabTheme.secondaryText)
                        .lineLimit(2)
                    Text("\(plugin.samples.count) samples · \(plugin.annotations.count) notes")
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(LabTheme.secondaryText)
                }
                Spacer()
                Button(plugin.isRecording ? "Stop" : "Record") {
                    plugin.toggleRecording(context: context)
                }
                .buttonStyle(LabActionButtonStyle(color: plugin.isRecording ? LabTheme.crimson : LabTheme.teal, isActive: plugin.isRecording))
            }

            if !compact {
                TextField("Experiment title", text: $plugin.title)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 12))

                // Channel selector chips
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 84), spacing: 6)], spacing: 6) {
                    ForEach(ExperimentNotebookPlugin.availableChannels, id: \.key) { ch in
                        let selected = plugin.selectedChannels.contains(ch.key)
                        Button(ch.label) {
                            plugin.toggleChannel(ch.key)
                        }
                        .font(.system(size: 10.5, weight: .semibold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 6)
                        .frame(maxWidth: .infinity)
                        .background(selected ? LabTheme.teal.opacity(0.18) : LabTheme.wellSurface)
                        .foregroundStyle(selected ? LabTheme.teal : LabTheme.secondaryText)
                        .clipShape(Capsule())
                        .buttonStyle(.plain)
                    }
                }

                // Inline quick sparkline for first populated channel
                if let firstKey = plugin.selectedChannels.sorted().first(where: { k in plugin.samples.contains { $0.values[k] != nil } }) {
                    let vals = plugin.samples.suffix(120).compactMap { $0.values[firstKey] }
                    if vals.count > 1 {
                        Canvas { ctx, size in
                            let mn = vals.min() ?? 0
                            let mx = vals.max() ?? 1
                            let span = max(1e-6, mx - mn)
                            var p = Path()
                            for (i, v) in vals.enumerated() {
                                let x = CGFloat(i) / CGFloat(max(1, vals.count - 1)) * size.width
                                let y = size.height * (1.0 - CGFloat((v - mn) / span))
                                if i == 0 { p.move(to: CGPoint(x: x, y: y)) } else { p.addLine(to: CGPoint(x: x, y: y)) }
                            }
                            ctx.stroke(p, with: .color(LabTheme.teal), lineWidth: 2)
                        }
                        .frame(height: 60)
                        .padding(8)
                        .background(LabTheme.wellSurface)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                    }
                }

                HStack(spacing: 8) {
                    TextField("Add timestamped note...", text: $plugin.noteDraft)
                        .textFieldStyle(.roundedBorder)
                        .font(.system(size: 11.5))
                    Button("Note") {
                        plugin.addAnnotation()
                    }
                    .buttonStyle(LabActionButtonStyle(color: LabTheme.cobalt))
                }

                HStack(spacing: 8) {
                    Button("Export CSV + Report") {
                        plugin.exportBundle()
                    }
                    .buttonStyle(LabActionButtonStyle(color: LabTheme.emerald))
                    if let md = plugin.exportedReportURL {
                        ShareLink(item: md) { Label("Report", systemImage: "doc.text") }
                            .buttonStyle(LabActionButtonStyle(color: LabTheme.cobalt, isActive: true))
                    }
                    if let csv = plugin.exportedCSVURL {
                        ShareLink(item: csv) { Label("CSV", systemImage: "tablecells") }
                            .buttonStyle(LabActionButtonStyle(color: LabTheme.teal, isActive: true))
                    }
                }

                if !plugin.annotations.isEmpty {
                    ForEach(plugin.annotations.suffix(5).reversed()) { a in
                        Text(String(format: "t=%.1fs · %@", a.tSec, a.note))
                            .font(.system(size: 10.5, design: .monospaced))
                            .foregroundStyle(LabTheme.secondaryText)
                    }
                }
            }
        }
    }
}
