import SwiftUI
import Combine
import Foundation
@preconcurrency import AVFoundation
import CoreImage
import Vision
import UIKit

enum VisionLabMode: String, CaseIterable, Identifiable {
    case barcodes = "Barcodes / QR"
    case ocrText = "Live OCR"
    var id: String { rawValue }
}

struct DecodedSymbolItem: Identifiable {
    let id = UUID()
    let symbology: String
    let payload: String
    let hexDump: String
}

@MainActor
final class VisionOCRBarcodePlugin: NSObject, InstrumentPlugin, ObservableObject {
    let id = "plugin.visionOCR"
    let title = "Barcode & OCR Vision Lab"
    let subtitle = "QR, Aztec, DataMatrix, PDF417, EAN/UPC & live text"
    let icon = "qrcode.viewfinder"
    let accent = LabTheme.navy
    let category = InstrumentCategory.opticsVision

    let infoOverview = "Runs Apple's Vision pipeline on live rear camera frames to decode QR, Aztec, DataMatrix, PDF417, EAN-13, UPC-E, and Code128 barcodes (with UTF-8 hex preview) or perform real-time printed text OCR."
    let hardwareSource = "AVCaptureVideoDataOutput | Vision VNDetectBarcodesRequest & VNRecognizeTextRequest"
    let usageTips = "Switch between Barcodes/QR and Live OCR, tap Scan, and point at any label, PCB DataMatrix, or printed page."
    var shouldResumeAfterMasterPause: Bool { false }
    var isRunning: Bool { isActive }

    @Published var isActive: Bool = false
    @Published var mode: VisionLabMode = .barcodes {
        didSet {
            modeLock.lock()
            modeMirror = mode
            modeLock.unlock()
        }
    }
    @Published var decodedCodes: [DecodedSymbolItem] = []
    @Published var ocrLines: [String] = []
    @Published var previewImage: UIImage? = nil
    @Published var statusText: String = "Vision Lab Standby"

    private let session = AVCaptureSession()
    private let videoQueue = DispatchQueue(label: "com.sensorhub.visionlab", qos: .userInitiated)
    private let ciContext = CIContext()
    private var sessionGeneration: Int = 0
    private var isWantingActive: Bool = false
    private nonisolated let modeLock = NSLock()
    private nonisolated(unsafe) var modeMirror: VisionLabMode = .barcodes
    private nonisolated(unsafe) var lastFrameTime: CFAbsoluteTime = 0
    private weak var boundContext: SharedSensorContext?

    func toggle(context: SharedSensorContext) {
        if isActive { pause() } else { start(context: context) }
    }

    func start(context: SharedSensorContext) {
        boundContext = context
        sessionGeneration &+= 1
        let gen = sessionGeneration
        isWantingActive = true
        context.acquireResources([.camera], ownerID: id, label: "Vision OCR") { [weak self] in
            self?.pause()
        }

        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            configureSession(generation: gen)
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { granted in
                Task { @MainActor [weak self] in
                    guard let self, self.sessionGeneration == gen, self.isWantingActive else { return }
                    if granted {
                        self.configureSession(generation: gen)
                    } else {
                        self.statusText = "Camera permission denied"
                        self.isWantingActive = false
                        self.boundContext?.releaseResources(ownerID: self.id)
                    }
                }
            }
        default:
            statusText = "Enable Camera access in Settings"
            isWantingActive = false
            context.releaseResources(ownerID: id)
        }
    }

    private func configureSession(generation gen: Int) {
        let ses = session
        SharedCameraQueue.queue.async { [weak self] in
            guard let self else { return }
            ses.beginConfiguration()
            ses.sessionPreset = .hd1280x720
            ses.inputs.forEach { ses.removeInput($0) }
            ses.outputs.forEach { ses.removeOutput($0) }
            guard let cam = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
                  let input = try? AVCaptureDeviceInput(device: cam),
                  ses.canAddInput(input) else {
                ses.commitConfiguration()
                Task { @MainActor [weak self] in
                    guard let self, self.sessionGeneration == gen else { return }
                    self.statusText = "Rear camera unavailable"
                    self.pause()
                }
                return
            }
            ses.addInput(input)
            let out = AVCaptureVideoDataOutput()
            out.alwaysDiscardsLateVideoFrames = true
            out.setSampleBufferDelegate(self, queue: self.videoQueue)
            if ses.canAddOutput(out) { ses.addOutput(out) }
            if let conn = out.connection(with: .video), conn.isVideoRotationAngleSupported(90) {
                conn.videoRotationAngle = 90
            }
            ses.commitConfiguration()

            Task { @MainActor [weak self] in
                guard let self, self.sessionGeneration == gen, self.isWantingActive else { return }
                SharedCameraQueue.queue.async {
                    if !ses.isRunning { ses.startRunning() }
                }
                self.isActive = true
                self.statusText = "Scanning..."
                self.boundContext?.setPluginActive(self.id, isActive: true)
            }
        }
    }

    func pause() {
        sessionGeneration &+= 1
        isWantingActive = false
        isActive = false
        let ses = session
        SharedCameraQueue.queue.async {
            if ses.isRunning { ses.stopRunning() }
        }
        statusText = "Vision Lab Standby"
        boundContext?.setPluginActive(id, isActive: false)
        boundContext?.releaseResources(ownerID: id)
    }

    func resume() {}

    func makeBody(compact: Bool, context: SharedSensorContext) -> AnyView {
        boundContext = context
        return AnyView(VisionOCRBarcodeView(plugin: self, context: context, compact: compact))
    }
}

extension VisionOCRBarcodePlugin: AVCaptureVideoDataOutputSampleBufferDelegate {
    nonisolated func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        let now = CFAbsoluteTimeGetCurrent()
        guard now - lastFrameTime > 0.22 else { return }
        lastFrameTime = now

        guard let pb = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        modeLock.lock()
        let activeMode = modeMirror
        modeLock.unlock()

        let ci = CIImage(cvPixelBuffer: pb)
        let preview = ciContext.createCGImage(ci, from: ci.extent).map { UIImage(cgImage: $0) }

        let handler = VNImageRequestHandler(cvPixelBuffer: pb, orientation: .up, options: [:])
        if activeMode == .barcodes {
            let req = VNDetectBarcodesRequest()
            try? handler.perform([req])
            let results = req.results ?? []
            let items: [DecodedSymbolItem] = results.map { obs in
                let payload = obs.payloadStringValue ?? "(Binary Payload)"
                let data = payload.data(using: .utf8) ?? Data()
                let truncated = data.count > 32 ? " ..." : ""
                let hex = data.prefix(32).map { String(format: "%02X", $0) }.joined(separator: " ") + truncated
                let sym = obs.symbology.rawValue.replacingOccurrences(of: "VNBarcodeSymbology", with: "")
                return DecodedSymbolItem(symbology: sym, payload: payload, hexDump: hex)
            }
            Task { @MainActor [weak self] in
                guard let self, self.isActive else { return }
                if let preview { self.previewImage = preview }
                self.decodedCodes = items
                self.statusText = items.isEmpty ? "Scanning for barcodes..." : "Decoded \(items.count) code(s)"
            }
        } else {
            let req = VNRecognizeTextRequest()
            req.recognitionLevel = .accurate
            try? handler.perform([req])
            let lines = (req.results ?? []).compactMap { $0.topCandidates(1).first?.string }
            Task { @MainActor [weak self] in
                guard let self, self.isActive else { return }
                if let preview { self.previewImage = preview }
                self.ocrLines = lines
                self.statusText = "\(lines.count) OCR lines"
            }
        }
    }
}

private struct VisionOCRBarcodeView: View {
    @ObservedObject var plugin: VisionOCRBarcodePlugin
    @ObservedObject var context: SharedSensorContext
    let compact: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(plugin.mode == .barcodes ? "\(plugin.decodedCodes.count) Codes" : "\(plugin.ocrLines.count) Text Lines")
                        .font(.system(size: 16, weight: .bold, design: .monospaced))
                        .foregroundStyle(LabTheme.primaryText)
                    Text(plugin.statusText)
                        .font(.system(size: 11))
                        .foregroundStyle(LabTheme.secondaryText)
                }
                Spacer()
                Button(plugin.isActive ? "Stop" : "Scan") { plugin.toggle(context: context) }
                    .buttonStyle(LabActionButtonStyle(color: plugin.isActive ? LabTheme.crimson : LabTheme.navy, isActive: plugin.isActive))
            }

            if !compact {
                LabSegmentBar(items: VisionLabMode.allCases, selection: $plugin.mode, title: \.rawValue, accent: LabTheme.navy)

                if let img = plugin.previewImage {
                    Image(uiImage: img)
                        .resizable()
                        .scaledToFill()
                        .frame(height: 120)
                        .clipped()
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                }

                ScrollView {
                    LazyVStack(alignment: .leading, spacing: 6) {
                        if plugin.mode == .barcodes {
                            ForEach(plugin.decodedCodes) { code in
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(code.symbology)
                                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                                        .foregroundStyle(LabTheme.navy)
                                    Text(code.payload)
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundStyle(LabTheme.primaryText)
                                        .textSelection(.enabled)
                                    Text("UTF-8 HEX: \(code.hexDump)")
                                        .font(.system(size: 10, design: .monospaced))
                                        .foregroundStyle(LabTheme.secondaryText)
                                }
                                .padding(8)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .background(LabTheme.wellSurface)
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                            }
                        } else {
                            ForEach(Array(plugin.ocrLines.enumerated()), id: \.offset) { _, line in
                                Text(line)
                                    .font(.system(size: 11, design: .monospaced))
                                    .foregroundStyle(LabTheme.primaryText)
                                    .textSelection(.enabled)
                                    .padding(6)
                                    .frame(maxWidth: .infinity, alignment: .leading)
                                    .background(LabTheme.wellSurface)
                                    .clipShape(RoundedRectangle(cornerRadius: 6))
                            }
                        }
                    }
                }
                .frame(maxHeight: 130)
            }
        }
    }
}
