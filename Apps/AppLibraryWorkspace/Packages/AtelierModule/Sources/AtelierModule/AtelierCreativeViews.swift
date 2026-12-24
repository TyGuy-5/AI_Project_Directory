import SwiftUI
import PhotosUI
import CoreImage
import CoreImage.CIFilterBuiltins
import PDFKit
import AVFoundation
import UniformTypeIdentifiers

// MARK: - 5. Atelier Photo (CoreImage Non-Destructive Editor)

struct AtelierPhotoView: View {
    @State private var pickerItem: PhotosPickerItem?
    @State private var originalImage: UIImage?
    @State private var editedImage: UIImage?
    @State private var exposure: Double = 0
    @State private var contrast: Double = 1
    @State private var saturation: Double = 1
    @State private var preset: PhotoPreset = .none

    private let ciContext = CIContext()

    enum PhotoPreset: String, CaseIterable, Identifiable {
        case none = "Original"
        case noir = "Noir"
        case sepia = "Sepia"
        case vivid = "Vivid"
        var id: String { rawValue }
    }

    var body: some View {
        VStack(spacing: 14) {
            ZStack {
                Color(.secondarySystemBackground)
                if let img = editedImage ?? originalImage {
                    Image(uiImage: img)
                        .resizable()
                        .scaledToFit()
                        .padding(8)
                } else {
                    ContentUnavailableView {
                        Label("No Photo Selected", systemImage: "photo.on.rectangle.angled")
                    } description: {
                        Text("Pick a photo to apply real-time CoreImage filters and adjustments.")
                    }
                }
            }
            .frame(maxWidth: .infinity)
            .frame(height: 290)
            .clipShape(RoundedRectangle(cornerRadius: 16))
            .padding(.horizontal)

            Picker("Preset", selection: $preset) {
                ForEach(PhotoPreset.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            .padding(.horizontal)

            VStack(spacing: 10) {
                sliderRow("Exposure", value: $exposure, range: -2...2)
                sliderRow("Contrast", value: $contrast, range: 0.5...1.8)
                sliderRow("Saturation", value: $saturation, range: 0...2)
            }
            .padding(.horizontal)

            HStack(spacing: 12) {
                PhotosPicker(selection: $pickerItem, matching: .images) {
                    Label("Choose Photo", systemImage: "photo.badge.plus")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(.indigo)

                if let img = editedImage ?? originalImage {
                    ShareLink(item: Image(uiImage: img), preview: SharePreview("Atelier Photo", image: Image(uiImage: img))) {
                        Label("Export", systemImage: "square.and.arrow.up")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                }
            }
            .padding(.horizontal)
            Spacer()
        }
        .padding(.top)
        .navigationTitle("Atelier Photo")
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: pickerItem) { _, item in
            Task {
                if let data = try? await item?.loadTransferable(type: Data.self),
                   let ui = UIImage(data: data) {
                    originalImage = ui
                    applyFilters()
                }
            }
        }
        .onChange(of: exposure) { _, _ in applyFilters() }
        .onChange(of: contrast) { _, _ in applyFilters() }
        .onChange(of: saturation) { _, _ in applyFilters() }
        .onChange(of: preset) { _, _ in applyFilters() }
    }

    private func sliderRow(_ title: String, value: Binding<Double>, range: ClosedRange<Double>) -> some View {
        HStack {
            Text(title)
                .font(.caption.weight(.semibold))
                .frame(width: 72, alignment: .leading)
            Slider(value: value, in: range)
            Text(String(format: "%.2f", value.wrappedValue))
                .font(.caption.monospacedDigit())
                .frame(width: 42, alignment: .trailing)
        }
    }

    private func applyFilters() {
        guard let originalImage, var ci = CIImage(image: originalImage) else { return }

        let colorControls = CIFilter.colorControls()
        colorControls.inputImage = ci
        colorControls.contrast = Float(contrast)
        colorControls.saturation = preset == .vivid ? Float(min(2.0, saturation * 1.35)) : Float(saturation)
        if let out = colorControls.outputImage { ci = out }

        let exp = CIFilter.exposureAdjust()
        exp.inputImage = ci
        exp.ev = Float(exposure)
        if let out = exp.outputImage { ci = out }

        switch preset {
        case .noir:
            let f = CIFilter.photoEffectNoir()
            f.inputImage = ci
            if let out = f.outputImage { ci = out }
        case .sepia:
            let f = CIFilter.sepiaTone()
            f.inputImage = ci
            f.intensity = 0.85
            if let out = f.outputImage { ci = out }
        case .none, .vivid:
            break
        }

        if let cg = ciContext.createCGImage(ci, from: ci.extent) {
            editedImage = UIImage(cgImage: cg, scale: originalImage.scale, orientation: originalImage.imageOrientation)
        }
    }
}

// MARK: - 6. Atelier Vector (Canvas + Shapes + PNG Export)

struct VectorStroke: Identifiable {
    enum ShapeKind: String, CaseIterable, Identifiable {
        case freehand = "Draw"
        case rect = "Rect"
        case circle = "Circle"
        case line = "Line"
        var id: String { rawValue }
    }

    let id = UUID()
    var kind: ShapeKind
    var points: [CGPoint]
    var color: Color
    var lineWidth: CGFloat
}

struct AtelierVectorView: View {
    @State private var strokes: [VectorStroke] = []
    @State private var activeStroke: VectorStroke?
    @State private var tool: VectorStroke.ShapeKind = .freehand
    @State private var color: Color = .orange
    @State private var lineWidth: CGFloat = 4
    @State private var exportedImage: UIImage?

    private let palette: [Color] = [.orange, .cyan, .pink, .green, .yellow, .white, .primary]

    var body: some View {
        VStack(spacing: 12) {
            vectorCanvas
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 16))
                .overlay(RoundedRectangle(cornerRadius: 16).stroke(Color.secondary.opacity(0.25), lineWidth: 1))
                .padding(.horizontal)
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { val in
                            if activeStroke == nil {
                                activeStroke = VectorStroke(kind: tool, points: [val.startLocation, val.location], color: color, lineWidth: lineWidth)
                            } else {
                                if tool == .freehand {
                                    activeStroke?.points.append(val.location)
                                } else {
                                    activeStroke?.points = [val.startLocation, val.location]
                                }
                            }
                        }
                        .onEnded { _ in
                            if let s = activeStroke {
                                strokes.append(s)
                                activeStroke = nil
                                renderExport()
                            }
                        }
                )

            Picker("Tool", selection: $tool) {
                ForEach(VectorStroke.ShapeKind.allCases) { Text($0.rawValue).tag($0) }
            }
            .pickerStyle(.segmented)
            .padding(.horizontal)

            HStack(spacing: 10) {
                ForEach(Array(palette.enumerated()), id: \.offset) { _, c in
                    Circle()
                        .fill(c)
                        .frame(width: 24, height: 24)
                        .overlay(Circle().stroke(Color.primary, lineWidth: color == c ? 2.5 : 0))
                        .onTapGesture { color = c }
                }
                Spacer()
                Slider(value: $lineWidth, in: 1...16)
                    .frame(width: 90)
            }
            .padding(.horizontal)
            .padding(.bottom, 8)
        }
        .padding(.top)
        .navigationTitle("Atelier Vector")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                Button {
                    if !strokes.isEmpty {
                        strokes.removeLast()
                        renderExport()
                    }
                } label: { Image(systemName: "arrow.uturn.backward") }
                .disabled(strokes.isEmpty)

                if let exportedImage {
                    ShareLink(item: Image(uiImage: exportedImage), preview: SharePreview("Atelier Vector", image: Image(uiImage: exportedImage))) {
                        Image(systemName: "square.and.arrow.up")
                    }
                }

                Button("Clear") {
                    strokes.removeAll()
                    exportedImage = nil
                }
            }
        }
    }

    private var vectorCanvas: some View {
        Canvas { context, _ in
            for stroke in strokes {
                draw(stroke, in: &context)
            }
            if let activeStroke {
                draw(activeStroke, in: &context)
            }
        }
    }

    private func draw(_ stroke: VectorStroke, in context: inout GraphicsContext) {
        guard let first = stroke.points.first, let last = stroke.points.last else { return }
        var path = Path()
        switch stroke.kind {
        case .freehand:
            path.move(to: first)
            for pt in stroke.points.dropFirst() { path.addLine(to: pt) }
        case .line:
            path.move(to: first)
            path.addLine(to: last)
        case .rect:
            let rect = CGRect(x: min(first.x, last.x), y: min(first.y, last.y), width: abs(last.x - first.x), height: abs(last.y - first.y))
            path.addRect(rect)
        case .circle:
            let rect = CGRect(x: min(first.x, last.x), y: min(first.y, last.y), width: abs(last.x - first.x), height: abs(last.y - first.y))
            path.addEllipse(in: rect)
        }
        context.stroke(path, with: .color(stroke.color), style: StrokeStyle(lineWidth: stroke.lineWidth, lineCap: .round, lineJoin: .round))
    }

    @MainActor
    private func renderExport() {
        let renderer = ImageRenderer(content: vectorCanvas.frame(width: 600, height: 600).background(Color.black))
        exportedImage = renderer.uiImage
    }
}

// MARK: - 7. Atelier PDF (PDFKit Viewer & Page Trimmer)

struct AtelierPDFView: View {
    @State private var document: PDFDocument?
    @State private var showImporter = false
    @State private var pageCount = 0
    @State private var exportedURL: URL?

    var body: some View {
        VStack(spacing: 12) {
            if let document {
                PDFKitRepresentable(document: document)
                    .clipShape(RoundedRectangle(cornerRadius: 14))
                    .padding(.horizontal)

                HStack {
                    Text("\(pageCount) \(pageCount == 1 ? "page" : "pages")")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                    Spacer()
                    if pageCount > 1 {
                        Button("Remove Last Page", role: .destructive) {
                            document.removePage(at: pageCount - 1)
                            pageCount = document.pageCount
                            writeTempPDF(document)
                        }
                        .buttonStyle(.bordered)
                        .controlSize(.small)
                    }
                    if let exportedURL {
                        ShareLink(item: exportedURL) {
                            Label("Export", systemImage: "square.and.arrow.up")
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(.red)
                        .controlSize(.small)
                    }
                }
                .padding(.horizontal)
                .padding(.bottom, 8)
            } else {
                ContentUnavailableView {
                    Label("No PDF Loaded", systemImage: "doc.viewfinder")
                } description: {
                    Text("Import a PDF to inspect pages, trim trailing pages, and export.")
                } actions: {
                    Button("Import PDF") { showImporter = true }
                        .buttonStyle(.borderedProminent)
                        .tint(.red)
                }
            }
        }
        .padding(.top)
        .navigationTitle("Atelier PDF")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button("Open") { showImporter = true }
            }
        }
        .fileImporter(isPresented: $showImporter, allowedContentTypes: [.pdf]) { result in
            if case .success(let url) = result {
                let accessed = url.startAccessingSecurityScopedResource()
                defer { if accessed { url.stopAccessingSecurityScopedResource() } }
                if let doc = PDFDocument(url: url) {
                    self.document = doc
                    self.pageCount = doc.pageCount
                    writeTempPDF(doc)
                }
            }
        }
    }

    private func writeTempPDF(_ doc: PDFDocument) {
        let outURL = FileManager.default.temporaryDirectory.appendingPathComponent("atelier_export.pdf")
        if doc.write(to: outURL) {
            exportedURL = outURL
        }
    }
}

private struct PDFKitRepresentable: UIViewRepresentable {
    let document: PDFDocument

    func makeUIView(context: Context) -> PDFView {
        let v = PDFView()
        v.autoScales = true
        v.document = document
        return v
    }

    func updateUIView(_ uiView: PDFView, context: Context) {
        if uiView.document !== document {
            uiView.document = document
        }
    }
}

// MARK: - 8. Atelier Audio (AVAudioRecorder + Player Studio)

@MainActor
final class AtelierAudioStudioModel: NSObject, ObservableObject, AVAudioPlayerDelegate {
    @Published var isRecording = false
    @Published var isPlaying = false
    @Published var levelDB: Float = -60
    @Published var durationText = "00:00"
    @Published var recordedURL: URL?
    @Published var errorText: String?

    private var recorder: AVAudioRecorder?
    private var player: AVAudioPlayer?
    private var meterTimer: Timer?
    private var startTime: Date?

    func toggleRecording() {
        if isRecording {
            stopRecording()
        } else {
            startRecording()
        }
    }

    private func startRecording() {
        stopPlayback()
        errorText = nil
        let session = AVAudioSession.sharedInstance()
        do {
            try session.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker])
            try session.setActive(true)
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("atelier_recording.m4a")
            let settings: [String: Any] = [
                AVFormatIDKey: Int(kAudioFormatMPEG4AAC),
                AVSampleRateKey: 44100,
                AVNumberOfChannelsKey: 1,
                AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue
            ]
            let rec = try AVAudioRecorder(url: url, settings: settings)
            rec.isMeteringEnabled = true
            rec.record()
            self.recorder = rec
            self.recordedURL = url
            self.isRecording = true
            self.startTime = Date()
            startMeterTimer()
        } catch {
            errorText = "Microphone unavailable: \(error.localizedDescription)"
        }
    }

    private func stopRecording() {
        recorder?.stop()
        recorder = nil
        isRecording = false
        meterTimer?.invalidate()
        meterTimer = nil
        levelDB = -60
    }

    func togglePlayback() {
        if isPlaying {
            stopPlayback()
            return
        }
        guard let url = recordedURL else { return }
        do {
            let p = try AVAudioPlayer(contentsOf: url)
            p.delegate = self
            p.play()
            player = p
            isPlaying = true
        } catch {
            errorText = "Playback failed: \(error.localizedDescription)"
        }
    }

    func stopPlayback() {
        player?.stop()
        player = nil
        isPlaying = false
    }

    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor [weak self] in
            self?.isPlaying = false
        }
    }

    private func startMeterTimer() {
        meterTimer?.invalidate()
        meterTimer = Timer.scheduledTimer(withTimeInterval: 0.08, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, let rec = self.recorder else { return }
                rec.updateMeters()
                self.levelDB = rec.averagePower(forChannel: 0)
                if let start = self.startTime {
                    let secs = Int(Date().timeIntervalSince(start))
                    self.durationText = String(format: "%02d:%02d", secs / 60, secs % 60)
                }
            }
        }
    }
}

struct AtelierAudioView: View {
    @StateObject private var studio = AtelierAudioStudioModel()

    private var normalizedLevel: Double {
        let clamped = max(-60.0, min(0.0, Double(studio.levelDB)))
        return (clamped + 60.0) / 60.0
    }

    var body: some View {
        VStack(spacing: 24) {
            Spacer()

            VStack(spacing: 12) {
                Text(studio.durationText)
                    .font(.system(size: 48, weight: .bold, design: .monospaced))
                    .monospacedDigit()

                ProgressView(value: normalizedLevel)
                    .tint(studio.isRecording ? .red : .mint)
                    .frame(width: 240)

                Text(studio.isRecording ? "Recording…" : (studio.recordedURL != nil ? "Ready to play or export" : "Tap Record to start"))
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
            }

            if let err = studio.errorText {
                Text(err)
                    .font(.caption)
                    .foregroundStyle(.red)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal)
            }

            HStack(spacing: 18) {
                Button {
                    studio.toggleRecording()
                } label: {
                    Label(studio.isRecording ? "Stop" : "Record", systemImage: studio.isRecording ? "stop.circle.fill" : "mic.circle.fill")
                        .font(.headline)
                        .frame(width: 130, height: 48)
                }
                .buttonStyle(.borderedProminent)
                .tint(studio.isRecording ? .red : .mint)

                if studio.recordedURL != nil && !studio.isRecording {
                    Button {
                        studio.togglePlayback()
                    } label: {
                        Label(studio.isPlaying ? "Pause" : "Play", systemImage: studio.isPlaying ? "pause.fill" : "play.fill")
                            .font(.headline)
                            .frame(width: 110, height: 48)
                    }
                    .buttonStyle(.bordered)
                }
            }

            if let url = studio.recordedURL, !studio.isRecording {
                ShareLink(item: url) {
                    Label("Export .m4a Audio", systemImage: "square.and.arrow.up")
                }
                .buttonStyle(.bordered)
            }

            Spacer()
        }
        .navigationTitle("Atelier Audio")
        .navigationBarTitleDisplayMode(.inline)
        .onDisappear {
            studio.stopPlayback()
        }
    }
}
