import SwiftUI

struct DSPSelfTestView: View {
    @ObservedObject var plugin: DSPSelfTestPlugin
    let compact: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(plugin.lastRunSummary)
                        .font(.system(size: 12.5, weight: .bold, design: .monospaced))
                        .foregroundStyle(plugin.results.isEmpty ? LabTheme.primaryText : (plugin.passedCount == plugin.results.count ? LabTheme.emerald : LabTheme.crimson))
                    Text("Feeds known synthetic signals through DSP engines")
                        .font(.system(size: 10.5))
                        .foregroundStyle(LabTheme.secondaryText)
                }
                Spacer()
                Button(plugin.isExecuting ? "Running..." : "Run All") {
                    plugin.runAll()
                }
                .buttonStyle(LabActionButtonStyle(color: LabTheme.emerald, isActive: !plugin.isExecuting))
                .disabled(plugin.isExecuting)
            }

            if !compact && !plugin.results.isEmpty {
                VStack(spacing: 6) {
                    ForEach(plugin.results) { item in
                        HStack(alignment: .top, spacing: 8) {
                            Image(systemName: item.passed ? "checkmark.circle.fill" : "xmark.circle.fill")
                                .foregroundStyle(item.passed ? LabTheme.emerald : LabTheme.crimson)
                                .font(.system(size: 13))
                                .padding(.top, 2)
                            VStack(alignment: .leading, spacing: 2) {
                                HStack {
                                    Text(item.name)
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundStyle(LabTheme.primaryText)
                                    Spacer()
                                    Text(String(format: "%.1f ms", item.durationMs))
                                        .font(.system(size: 9.5, design: .monospaced))
                                        .foregroundStyle(LabTheme.secondaryText)
                                }
                                Text("\(item.measured)  ·  exp: \(item.expected)")
                                    .font(.system(size: 10, design: .monospaced))
                                    .foregroundStyle(LabTheme.secondaryText)
                            }
                        }
                        .padding(8)
                        .background(LabTheme.wellSurface)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                    }
                }

                HStack(spacing: 8) {
                    Button("Export JSON Report") {
                        plugin.exportReport()
                    }
                    .buttonStyle(LabActionButtonStyle(color: LabTheme.cobalt))
                    if let url = plugin.exportedURL {
                        ShareLink(item: url) {
                            Label("Share", systemImage: "square.and.arrow.up")
                        }
                        .buttonStyle(LabActionButtonStyle(color: LabTheme.emerald, isActive: true))
                    }
                }
            }
        }
    }
}
