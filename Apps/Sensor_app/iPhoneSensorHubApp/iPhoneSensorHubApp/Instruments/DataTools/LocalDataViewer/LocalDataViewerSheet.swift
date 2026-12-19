import SwiftUI
import UniformTypeIdentifiers

struct LocalDataViewerSheet: View {
    @ObservedObject var library: LocalLogLibraryManager
    @Environment(\.dismiss) private var dismiss

    @State private var activeDataset: ParsedDataset? = nil
    @State private var selectedColumn: String = ""
    @State private var scrubIndex: Int? = nil
    @State private var showFileImporter: Bool = false
    @State private var statusMessage: String? = nil

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if let ds = activeDataset {
                        datasetChartCard(ds)
                    } else {
                        Text(statusMessage ?? "Select a saved recording below or import any CSV/JSON/GPX/KML file.")
                            .font(.system(size: 13)).foregroundStyle(LabTheme.secondaryText)
                            .padding(14).frame(maxWidth: .infinity, alignment: .leading)
                            .background(LabTheme.cardSurface).overlay(RoundedRectangle(cornerRadius: 12).stroke(LabTheme.hairline, lineWidth: 1)).clipShape(RoundedRectangle(cornerRadius: 12))
                    }
                    savedLogsSection
                }
                .padding(16)
            }
            .background(LabTheme.canvas.ignoresSafeArea())
            .navigationTitle("Local Data Viewer")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Done") { dismiss() } } }
            .fileImporter(isPresented: $showFileImporter, allowedContentTypes: [.commaSeparatedText, .json, .plainText, .xml]) { result in
                if case .success(let url) = result {
                    if let imported = library.importExternalFile(from: url) { loadDataset(from: imported.url) }
                    else { loadDataset(from: url) }
                }
            }
            .onAppear {
                library.refreshFiles()
                if activeDataset == nil, let first = library.files.first { loadDataset(from: first.url) }
            }
        }
    }

    @ViewBuilder
    private func datasetChartCard(_ ds: ParsedDataset) -> some View {
        let values = ds.columnValues[selectedColumn] ?? []
        let minV = values.min() ?? 0
        let maxV = values.max() ?? 1
        let meanV = values.isEmpty ? 0 : values.reduce(0, +) / Double(values.count)
        let activeIdx = Swift.min(Swift.max(0, scrubIndex ?? (ds.rowCount - 1)), Swift.max(0, ds.rowCount - 1))

        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(ds.fileName).font(.system(size: 13, weight: .bold, design: .monospaced)).lineLimit(1)
                    Text("\(ds.rowCount) rows · Drag chart to scrub exact sample").font(.system(size: 11)).foregroundStyle(LabTheme.cobalt)
                }
                Spacer()
                ShareLink(item: ds.fileURL) { Image(systemName: "square.and.arrow.up").foregroundStyle(LabTheme.cobalt).frame(width: LabTheme.minTap, height: LabTheme.minTap) }
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(ds.numericColumns, id: \.self) { col in
                        Button(col) { selectedColumn = col }
                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                            .padding(.horizontal, 10).frame(minHeight: 34)
                            .background(selectedColumn == col ? LabTheme.cobalt : LabTheme.wellSurface)
                            .foregroundStyle(selectedColumn == col ? .white : LabTheme.primaryText)
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                    }
                }
            }
            GeometryReader { geo in
                Canvas { ctx, size in
                    guard values.count >= 2 else { return }
                    let span = Swift.max(maxV - minV, 1e-6)
                    let padTop: CGFloat = 14, padBot: CGFloat = 14, plotH = size.height - padTop - padBot
                    for step in 0...2 {
                        let y = padTop + plotH * CGFloat(step) / 2.0
                        var grid = Path(); grid.move(to: CGPoint(x: 0, y: y)); grid.addLine(to: CGPoint(x: size.width, y: y))
                        ctx.stroke(grid, with: .color(LabTheme.hairline), lineWidth: 1)
                    }
                    var line = Path()
                    for (i, v) in values.enumerated() {
                        let x = size.width * CGFloat(i) / CGFloat(values.count - 1)
                        let y = padTop + plotH * (1.0 - CGFloat((v - minV) / span))
                        if i == 0 { line.move(to: CGPoint(x: x, y: y)) } else { line.addLine(to: CGPoint(x: x, y: y)) }
                    }
                    ctx.stroke(line, with: .color(LabTheme.cobalt), lineWidth: 2)
                    if activeIdx < values.count {
                        let sx = size.width * CGFloat(activeIdx) / CGFloat(Swift.max(1, values.count - 1))
                        let sy = padTop + plotH * (1.0 - CGFloat((values[activeIdx] - minV) / span))
                        var hair = Path(); hair.move(to: CGPoint(x: sx, y: 0)); hair.addLine(to: CGPoint(x: sx, y: size.height))
                        ctx.stroke(hair, with: .color(LabTheme.crimson), lineWidth: 1.5)
                        ctx.fill(Path(ellipseIn: CGRect(x: sx - 5, y: sy - 5, width: 10, height: 10)), with: .color(LabTheme.crimson))
                    }
                }
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0).onChanged { gesture in
                    guard ds.rowCount > 1 else { return }
                    let frac = Swift.max(0.0, Swift.min(1.0, gesture.location.x / Swift.max(1.0, geo.size.width)))
                    scrubIndex = Int((frac * Double(ds.rowCount - 1)).rounded())
                })
            }
            .frame(height: 190).background(LabTheme.wellSurface).overlay(RoundedRectangle(cornerRadius: 10).stroke(LabTheme.hairline, lineWidth: 1)).clipShape(RoundedRectangle(cornerRadius: 10))
            if activeIdx < ds.timeLabels.count && activeIdx < values.count {
                HStack(spacing: 8) {
                    MetricCell(label: "TIMESTAMP", value: ds.timeLabels[activeIdx])
                    MetricCell(label: selectedColumn.uppercased(), value: String(format: "%.4f", values[activeIdx]))
                }
                HStack(spacing: 8) {
                    MetricCell(label: "MIN", value: String(format: "%.3f", minV))
                    MetricCell(label: "MEAN", value: String(format: "%.3f", meanV))
                    MetricCell(label: "MAX", value: String(format: "%.3f", maxV))
                }
            }
        }
        .padding(14).background(LabTheme.cardSurface).overlay(RoundedRectangle(cornerRadius: 14).stroke(LabTheme.hairline, lineWidth: 1)).clipShape(RoundedRectangle(cornerRadius: 14))
    }

    private var savedLogsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("LOCAL SAVED LOGS (\(library.files.count))").font(.system(size: 11, weight: .bold, design: .monospaced)).foregroundStyle(LabTheme.secondaryText)
                Spacer()
                Button { showFileImporter = true } label: { Label("Import", systemImage: "folder.badge.plus") }
                    .buttonStyle(LabActionButtonStyle(color: LabTheme.cobalt))
            }
            if library.files.isEmpty {
                Text("No logs saved yet.").font(.system(size: 12)).foregroundStyle(LabTheme.secondaryText).padding(12).frame(maxWidth: .infinity, alignment: .leading).background(LabTheme.cardSurface).clipShape(RoundedRectangle(cornerRadius: 10))
            } else {
                ForEach(library.files) { item in
                    HStack(spacing: 10) {
                        Button { loadDataset(from: item.url) } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.name).font(.system(size: 12, weight: .semibold, design: .monospaced)).foregroundStyle(LabTheme.primaryText).lineLimit(1)
                                Text("\(item.ext) · \(ByteCountFormatter.string(fromByteCount: item.byteSize, countStyle: .file))").font(.system(size: 11)).foregroundStyle(LabTheme.secondaryText)
                            }
                            .frame(maxWidth: .infinity, minHeight: LabTheme.minTap, alignment: .leading)
                        }
                        ShareLink(item: item.url) { Image(systemName: "square.and.arrow.up").foregroundStyle(LabTheme.cobalt).frame(width: 40, height: LabTheme.minTap) }
                        Button(role: .destructive) {
                            if activeDataset?.fileURL == item.url { activeDataset = nil }
                            library.deleteFile(item)
                        } label: { Image(systemName: "trash").foregroundStyle(LabTheme.crimson).frame(width: 40, height: LabTheme.minTap) }
                    }
                    .padding(.horizontal, 12).background(LabTheme.cardSurface).overlay(RoundedRectangle(cornerRadius: 10).stroke(LabTheme.hairline, lineWidth: 1)).clipShape(RoundedRectangle(cornerRadius: 10))
                }
            }
        }
    }

    private func loadDataset(from url: URL) {
        if let parsed = library.parseFile(at: url) {
            activeDataset = parsed
            selectedColumn = parsed.numericColumns.first(where: { !$0.lowercased().contains("elapsed") }) ?? parsed.numericColumns.first ?? ""
            scrubIndex = nil
            statusMessage = nil
        } else {
            statusMessage = "Could not parse numeric columns from \(url.lastPathComponent)."
        }
    }
}
