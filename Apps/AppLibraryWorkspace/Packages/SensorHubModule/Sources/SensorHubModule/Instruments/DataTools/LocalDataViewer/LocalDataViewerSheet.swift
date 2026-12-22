import SwiftUI
import UniformTypeIdentifiers

private enum ViewerCategoryFilter: String, CaseIterable, Identifiable {
    case all = "All"
    case logs = "Logs"
    case spatial3D = "3D & LiDAR"
    case media = "Media"
    case text = "Text"

    var id: String { rawValue }

    func matches(_ item: LocalLogFileItem) -> Bool {
        switch self {
        case .all:       return true
        case .logs:      return item.kind == .log
        case .spatial3D: return item.kind.is3D
        case .media:     return item.kind.isMedia
        case .text:      return item.kind == .text || item.kind == .other
        }
    }
}

struct LocalDataViewerSheet: View {
    @ObservedObject var library: LocalLogLibraryManager
    @Environment(\.dismiss) private var dismiss

    @State private var categoryFilter: ViewerCategoryFilter = .all
    @State private var selectedItem: LocalLogFileItem? = nil
    @State private var activeDataset: ParsedDataset? = nil
    @State private var selectedColumn: String = ""
    @State private var scrubIndex: Int? = nil
    @State private var showFileImporter: Bool = false
    @State private var quickLookURL: IdentifiableURL? = nil
    @State private var statusMessage: String? = nil

    private var filteredFiles: [LocalLogFileItem] {
        library.files.filter { categoryFilter.matches($0) }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if let item = selectedItem {
                        selectedPreviewContainer(for: item)
                    } else {
                        Text(statusMessage ?? "Select any saved file below — CSV, JSON, GPX, KML, LiDAR point clouds (.ply/.xyz/.asc/.pts), 3D meshes (.obj/.stl/.usdz), ProRAW DNG, photos, videos, audio, or scripts.")
                            .font(.subheadline)
                            .foregroundStyle(LabTheme.secondaryText)
                            .padding(14)
                            .frame(maxWidth: .infinity, alignment: .leading)
                            .background(LabTheme.cardSurface)
                            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(LabTheme.hairline, lineWidth: 1))
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    }

                    savedFilesSection
                }
                .padding(16)
            }
            .background(LabTheme.canvas.ignoresSafeArea())
            .navigationTitle("Universal File Viewer")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                }
            }
            .fileImporter(isPresented: $showFileImporter, allowedContentTypes: [.item]) { result in
                if case .success(let url) = result {
                    if let imported = library.importExternalFile(from: url) {
                        selectFile(imported)
                    } else {
                        let fallback = LocalLogFileItem(
                            id: url,
                            url: url,
                            name: url.lastPathComponent,
                            ext: url.pathExtension.uppercased(),
                            modifiedAt: Date(),
                            byteSize: 0
                        )
                        selectFile(fallback)
                    }
                }
            }
            .sheet(item: $quickLookURL) { wrap in
                QuickLookPreviewSheet(url: wrap.url)
                    .ignoresSafeArea()
            }
            .onAppear {
                library.refreshFiles()
                if selectedItem == nil, let first = library.files.first {
                    selectFile(first)
                }
            }
        }
    }

    @ViewBuilder
    private func selectedPreviewContainer(for item: LocalLogFileItem) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: item.kind.symbol)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(LabTheme.cobalt)
                    .frame(width: 34, height: 34)
                    .background(LabTheme.cobalt.opacity(0.10))
                    .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))

                VStack(alignment: .leading, spacing: 1) {
                    Text(item.name)
                        .font(.subheadline.monospaced().weight(.semibold))
                        .foregroundStyle(LabTheme.primaryText)
                        .lineLimit(1)
                    Text("\(item.kind.rawValue) · \(item.ext) · \(ByteCountFormatter.string(fromByteCount: item.byteSize, countStyle: .file))")
                        .font(.caption)
                        .foregroundStyle(LabTheme.secondaryText)
                }

                Spacer()

                ShareLink(item: item.url) {
                    Image(systemName: "square.and.arrow.up")
                        .foregroundStyle(LabTheme.cobalt)
                        .frame(minWidth: LabTheme.minTap, minHeight: LabTheme.minTap)
                }
            }

            switch item.kind {
            case .log:
                if let ds = activeDataset, !ds.numericColumns.isEmpty {
                    datasetChartBody(ds)
                } else {
                    TextCodePreviewView(url: item.url)
                }
            case .pointCloud:
                PointCloud3DPreviewView(url: item.url) {
                    quickLookURL = IdentifiableURL(url: item.url)
                }
            case .mesh3D:
                Model3DPreviewView(url: item.url) {
                    quickLookURL = IdentifiableURL(url: item.url)
                }
            case .image:
                ImageFilePreviewView(url: item.url) {
                    quickLookURL = IdentifiableURL(url: item.url)
                }
            case .video:
                MediaFilePreviewView(url: item.url, isAudioOnly: false) {
                    quickLookURL = IdentifiableURL(url: item.url)
                }
            case .audio:
                MediaFilePreviewView(url: item.url, isAudioOnly: true) {
                    quickLookURL = IdentifiableURL(url: item.url)
                }
            case .text:
                TextCodePreviewView(url: item.url)
            case .other:
                VStack(alignment: .leading, spacing: 10) {
                    Text("No custom inline renderer for .\(item.ext.lowercased()) files. Open in iOS Quick Look or share it to another app.")
                        .font(.subheadline)
                        .foregroundStyle(LabTheme.secondaryText)
                    Button {
                        quickLookURL = IdentifiableURL(url: item.url)
                    } label: {
                        Label("Open in Quick Look", systemImage: "eye")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(LabActionButtonStyle(color: LabTheme.cobalt, isActive: true))
                }
            }
        }
        .padding(14)
        .background(LabTheme.cardSurface)
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(LabTheme.hairline, lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    @ViewBuilder
    private func datasetChartBody(_ ds: ParsedDataset) -> some View {
        let values = ds.columnValues[selectedColumn] ?? []
        let minV = values.min() ?? 0
        let maxV = values.max() ?? 1
        let meanV = values.isEmpty ? 0 : values.reduce(0, +) / Double(values.count)
        let activeIdx = Swift.min(Swift.max(0, scrubIndex ?? (ds.rowCount - 1)), Swift.max(0, ds.rowCount - 1))

        VStack(alignment: .leading, spacing: 10) {
            Text("\(ds.rowCount) rows · Drag chart to scrub sample")
                .font(.caption)
                .foregroundStyle(LabTheme.cobalt)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(ds.numericColumns, id: \.self) { col in
                        Button(col) { selectedColumn = col }
                            .font(.caption2.monospaced().weight(.bold))
                            .padding(.horizontal, 10)
                            .frame(minHeight: 32)
                            .background(selectedColumn == col ? LabTheme.cobalt : LabTheme.wellSurface)
                            .foregroundStyle(selectedColumn == col ? .white : LabTheme.primaryText)
                            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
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
                        var grid = Path()
                        grid.move(to: CGPoint(x: 0, y: y))
                        grid.addLine(to: CGPoint(x: size.width, y: y))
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
                        var hair = Path()
                        hair.move(to: CGPoint(x: sx, y: 0))
                        hair.addLine(to: CGPoint(x: sx, y: size.height))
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
            .frame(height: 190)
            .background(LabTheme.wellSurface)
            .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(LabTheme.hairline, lineWidth: 1))
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))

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
    }

    private var savedFilesSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("SAVED FILES (\(filteredFiles.count)/\(library.files.count))")
                    .font(.caption2.monospaced().weight(.bold))
                    .foregroundStyle(LabTheme.secondaryText)
                Spacer()
                Button { showFileImporter = true } label: {
                    Label("Import", systemImage: "folder.badge.plus")
                }
                .buttonStyle(LabActionButtonStyle(color: LabTheme.cobalt))
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(ViewerCategoryFilter.allCases) { cat in
                        let isSel = categoryFilter == cat
                        Button(cat.rawValue) {
                            categoryFilter = cat
                        }
                        .font(.caption.weight(.semibold))
                        .padding(.horizontal, 12)
                        .frame(minHeight: 32)
                        .background(isSel ? LabTheme.cobalt : LabTheme.cardSurface)
                        .foregroundStyle(isSel ? .white : LabTheme.primaryText)
                        .overlay(Capsule().stroke(isSel ? Color.clear : LabTheme.hairline, lineWidth: 1))
                        .clipShape(Capsule())
                    }
                }
            }

            if filteredFiles.isEmpty {
                Text(library.files.isEmpty ? "No files saved yet." : "No files in \(categoryFilter.rawValue).")
                    .font(.subheadline)
                    .foregroundStyle(LabTheme.secondaryText)
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(LabTheme.cardSurface)
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            } else {
                ForEach(filteredFiles) { item in
                    let isSel = selectedItem?.id == item.id
                    HStack(spacing: 10) {
                        Button { selectFile(item) } label: {
                            HStack(spacing: 10) {
                                Image(systemName: item.kind.symbol)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(isSel ? LabTheme.cobalt : LabTheme.secondaryText)
                                    .frame(width: 24)

                                VStack(alignment: .leading, spacing: 2) {
                                    Text(item.name)
                                        .font(.caption.monospaced().weight(.semibold))
                                        .foregroundStyle(LabTheme.primaryText)
                                        .lineLimit(1)
                                    Text("\(item.kind.rawValue) · \(item.ext) · \(ByteCountFormatter.string(fromByteCount: item.byteSize, countStyle: .file))")
                                        .font(.caption2)
                                        .foregroundStyle(LabTheme.secondaryText)
                                }
                            }
                            .frame(maxWidth: .infinity, minHeight: LabTheme.minTap, alignment: .leading)
                        }

                        ShareLink(item: item.url) {
                            Image(systemName: "square.and.arrow.up")
                                .foregroundStyle(LabTheme.cobalt)
                                .frame(width: 38, height: LabTheme.minTap)
                        }

                        Button(role: .destructive) {
                            if selectedItem?.id == item.id {
                                selectedItem = nil
                                activeDataset = nil
                            }
                            library.deleteFile(item)
                        } label: {
                            Image(systemName: "trash")
                                .foregroundStyle(LabTheme.crimson)
                                .frame(width: 38, height: LabTheme.minTap)
                        }
                    }
                    .padding(.horizontal, 12)
                    .background(LabTheme.cardSurface)
                    .overlay(
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .stroke(isSel ? LabTheme.cobalt.opacity(0.6) : LabTheme.hairline, lineWidth: isSel ? 1.5 : 1)
                    )
                    .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                }
            }
        }
    }

    private func selectFile(_ item: LocalLogFileItem) {
        selectedItem = item
        statusMessage = nil
        scrubIndex = nil
        if item.kind == .log, let parsed = library.parseFile(at: item.url) {
            activeDataset = parsed
            selectedColumn = parsed.numericColumns.first(where: { !$0.lowercased().contains("elapsed") }) ?? parsed.numericColumns.first ?? ""
        } else {
            activeDataset = nil
        }
    }
}

private struct IdentifiableURL: Identifiable {
    let id: String
    let url: URL
    init(url: URL) {
        self.id = url.absoluteString
        self.url = url
    }
}
