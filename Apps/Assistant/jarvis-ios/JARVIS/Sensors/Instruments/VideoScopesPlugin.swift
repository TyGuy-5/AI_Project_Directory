import SwiftUI
import Combine
import Foundation
@preconcurrency import AVFoundation
import CoreImage
import UIKit

enum VideoScopeMode: String, CaseIterable, Identifiable {
    case rgbParade = "RGB Parade"
    case lumaWave = "Luma Wave"
    case vectorscope = "Vectorscope"
    var id: String { rawValue }
}

@MainActor
final class VideoScopesPlugin: NSObject, InstrumentPlugin, ObservableObject {
    let id = "plugin.videoScopes"
    let title = "Live Video Scopes & Focus Peaking"
    let subtitle = "RGB Parade, Luma Waveform, Vectorscope, Zebra & Sobel Focus Peaking"
    let icon = "camera.viewfinder"
    let accent = LabTheme.crimson
    let category = InstrumentCategory.opticsVision

    let infoOverview = "Real-time cinematography exposure and focus analyzer. Computes RGB Parade and Luma Waveform columns, Cb/Cr chroma Vectorscope scatter, IRE Zebra overexposure stripes, and Sobel edge-detection focus peaking directly from the live camera pixel stream."
    let hardwareSource = "AVCaptureVideoDataOutput (BGRA) | Sobel 3x3 Edge Kernel | Rec.709 Luma/Chroma"
    let usageTips = "Start Video Scopes to inspect live exposure distribution. Toggle Focus Peaking to highlight sharp edges in green, or Zebras to flag pixels above the IRE clip threshold."

    @Published var isActive: Bool = false
    @Published var scopeMode: VideoScopeMode = .rgbParade
    @Published var focusPeakingEnabled: Bool = true {
        didSet { peakingFlag = focusPeakingEnabled }
    }
    @Published var zebrasEnabled: Bool = true {
        didSet { zebrasFlag = zebrasEnabled }
    }
    @Published var zebraIREThreshold: Double = 0.90 {
        didSet { zebraThreshMirror = zebraIREThreshold }
    }
    @Published var previewImage: UIImage? = nil

    @Published var rBins: [Double] = Array(repeating: 0, count: 32)
    @Published var gBins: [Double] = Array(repeating: 0, count: 32)
    @Published var bBins: [Double] = Array(repeating: 0, count: 32)
    @Published var lumaWave: [Double] = Array(repeating: 0.5, count: 48)
    @Published var vectorPoints: [(x: Double, y: Double)] = []
    @Published var clipPct: Double = 0
    @Published var meanIRE: Double = 0

    private let session = AVCaptureSession()
    private let videoQueue = DispatchQueue(label: "com.sensorhub.videoscopes", qos: .userInitiated)
    private nonisolated(unsafe) var lastProcessTime: CFAbsoluteTime = 0
    private nonisolated(unsafe) var peakingFlag: Bool = true
    private nonisolated(unsafe) var zebrasFlag: Bool = true
    private nonisolated(unsafe) var zebraThreshMirror: Double = 0.90

    func toggle(context: SharedSensorContext) {
        if isActive { pause() } else { start(context: context) }
    }

    func start(context: SharedSensorContext) {
        context.pauseConflictingCameras()
        AVCaptureDevice.requestAccess(for: .video) { granted in
            Task { @MainActor [weak self] in
                guard let self, granted else { return }
                self.configureSession()
            }
        }
    }

    private func configureSession() {
        let ses = session
        videoQueue.async { [weak self] in
            guard let self else { return }
            ses.beginConfiguration()
            ses.sessionPreset = .vga640x480
            ses.inputs.forEach { ses.removeInput($0) }
            ses.outputs.forEach { ses.removeOutput($0) }

            if let cam = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
               let input = try? AVCaptureDeviceInput(device: cam),
               ses.canAddInput(input) {
                ses.addInput(input)
            }

            let out = AVCaptureVideoDataOutput()
            out.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]
            out.alwaysDiscardsLateVideoFrames = true
            out.setSampleBufferDelegate(self, queue: self.videoQueue)
            if ses.canAddOutput(out) { ses.addOutput(out) }
            if let conn = out.connection(with: .video), conn.isVideoRotationAngleSupported(90) {
                conn.videoRotationAngle = 90
            }
            ses.commitConfiguration()
            ses.startRunning()
            Task { @MainActor [weak self] in
                self?.isActive = true
            }
        }
    }

    func pause() {
        let ses = session
        videoQueue.async {
            if ses.isRunning { ses.stopRunning() }
        }
        isActive = false
    }

    func resume() {}

    func makeBody(compact: Bool, context: SharedSensorContext) -> AnyView {
        AnyView(VideoScopesView(plugin: self, context: context, compact: compact))
    }
}

extension VideoScopesPlugin: AVCaptureVideoDataOutputSampleBufferDelegate {
    nonisolated func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        let now = CFAbsoluteTimeGetCurrent()
        let showPeaking = true
        guard now - lastProcessTime > 0.08 else { return }
        lastProcessTime = now

        guard let pb = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        CVPixelBufferLockBaseAddress(pb, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(pb, .readOnly) }

        let width = CVPixelBufferGetWidth(pb)
        let height = CVPixelBufferGetHeight(pb)
        let strideBytes = CVPixelBufferGetBytesPerRow(pb)
        guard let base = CVPixelBufferGetBaseAddress(pb)?.assumingMemoryBound(to: UInt8.self) else { return }

        var rCols = [Double](repeating: 0, count: 32)
        var gCols = [Double](repeating: 0, count: 32)
        var bCols = [Double](repeating: 0, count: 32)
        var lumaCols = [Double](repeating: 0, count: 48)
        var colCounts = [Int](repeating: 0, count: 48)
        var vecPts: [(Double, Double)] = []
        vecPts.reserveCapacity(120)

        var clipped = 0
        var totalSampled = 0
        var lumaSum = 0.0

        // Downsampled preview with Sobel focus peaking & zebras (step 3)
        let pw = max(1, width / 3)
        let ph = max(1, height / 3)
        var rgba = [UInt8](repeating: 255, count: pw * ph * 4)

        let wantPeaking = peakingFlag
        let wantZebra = zebrasFlag
        let zebraThresh = zebraThreshMirror

        for py in 0..<ph {
            let y = py * 3
            let rowPtr = base.advanced(by: y * strideBytes)
            let prevRow = base.advanced(by: max(0, y - 3) * strideBytes)
            let nextRow = base.advanced(by: min(height - 1, y + 3) * strideBytes)

            for px in 0..<pw {
                let x = px * 3
                let off = x * 4
                let b = Double(rowPtr[off]) / 255.0
                let g = Double(rowPtr[off + 1]) / 255.0
                let r = Double(rowPtr[off + 2]) / 255.0
                let yLuma = 0.2126 * r + 0.7152 * g + 0.0722 * b

                let rIdx = min(31, (px * 32) / pw)
                rCols[rIdx] += r
                gCols[rIdx] += g
                bCols[rIdx] += b

                let lIdx = min(47, (px * 48) / pw)
                lumaCols[lIdx] += yLuma
                colCounts[lIdx] += 1

                lumaSum += yLuma
                totalSampled += 1
                if yLuma >= zebraThresh { clipped += 1 }

                if (px % 11 == 0) && (py % 11 == 0) && vecPts.count < 140 {
                    let cb = -0.1687 * r - 0.3313 * g + 0.5 * b
                    let cr = 0.5 * r - 0.4187 * g - 0.0813 * b
                    vecPts.append((cb, cr))
                }

                var outR = rowPtr[off + 2]
                var outG = rowPtr[off + 1]
                var outB = rowPtr[off]

                if wantZebra && yLuma >= zebraThresh && ((px + py) % 4 < 2) {
                    outR = 235; outG = 60; outB = 60
                } else if wantPeaking && showPeaking && x > 3 && x < width - 4 {
                    let gx = Int(rowPtr[(x + 3) * 4 + 1]) - Int(rowPtr[(x - 3) * 4 + 1])
                    let gy = Int(nextRow[off + 1]) - Int(prevRow[off + 1])
                    if (gx * gx + gy * gy) > 2200 {
                        outR = 40; outG = 235; outB = 90
                    }
                }

                let dst = (py * pw + px) * 4
                rgba[dst] = outR
                rgba[dst + 1] = outG
                rgba[dst + 2] = outB
                rgba[dst + 3] = 255
            }
        }

        let per32 = max(1.0, Double(totalSampled) / 32.0)
        for i in 0..<32 {
            rCols[i] /= per32
            gCols[i] /= per32
            bCols[i] /= per32
        }
        for i in 0..<48 {
            if colCounts[i] > 0 { lumaCols[i] /= Double(colCounts[i]) }
        }

        let clipPercent = (Double(clipped) / Double(max(1, totalSampled))) * 100.0
        let avgIRE = (lumaSum / Double(max(1, totalSampled))) * 100.0

        var uiImg: UIImage? = nil
        if let provider = CGDataProvider(data: Data(rgba) as CFData),
           let cg = CGImage(
               width: pw, height: ph, bitsPerComponent: 8, bitsPerPixel: 32,
               bytesPerRow: pw * 4, space: CGColorSpaceCreateDeviceRGB(),
               bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
               provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent
           ) {
            uiImg = UIImage(cgImage: cg)
        }

        let outR = rCols
        let outG = gCols
        let outB = bCols
        let outLuma = lumaCols
        let outVec = vecPts
        let outImg = uiImg

        Task { @MainActor [weak self] in
            guard let self else { return }
            self.rBins = outR
            self.gBins = outG
            self.bBins = outB
            self.lumaWave = outLuma
            self.vectorPoints = outVec
            self.clipPct = clipPercent
            self.meanIRE = avgIRE
            if let outImg { self.previewImage = outImg }
        }
    }
}

private struct VideoScopesView: View {
    @ObservedObject var plugin: VideoScopesPlugin
    @ObservedObject var context: SharedSensorContext
    let compact: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(String(format: "%.0f IRE | %.1f%% Clip", plugin.meanIRE, plugin.clipPct))
                        .font(.system(size: 16, weight: .bold, design: .monospaced))
                        .foregroundStyle(LabTheme.primaryText)
                    Text(plugin.isActive ? "Live Video DSP Scopes Active" : "Video Scopes Standby")
                        .font(.system(size: 11))
                        .foregroundStyle(LabTheme.secondaryText)
                }
                Spacer()
                Button(plugin.isActive ? "Stop" : "Start Scopes") {
                    plugin.toggle(context: context)
                }
                .font(.system(size: 12, weight: .bold))
                .padding(.horizontal, 12)
                .frame(minHeight: 38)
                .background(plugin.isActive ? LabTheme.crimson.opacity(0.14) : LabTheme.crimson.opacity(0.10))
                .foregroundStyle(LabTheme.crimson)
                .clipShape(RoundedRectangle(cornerRadius: 8))
            }

            if !compact {
                if let img = plugin.previewImage {
                    Image(uiImage: img)
                        .resizable()
                        .scaledToFill()
                        .frame(height: 150)
                        .clipped()
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                }

                HStack(spacing: 8) {
                    Toggle("Peaking", isOn: $plugin.focusPeakingEnabled)
                        .toggleStyle(.button)
                        .font(.system(size: 11, weight: .bold))
                    Toggle("Zebras", isOn: $plugin.zebrasEnabled)
                        .toggleStyle(.button)
                        .font(.system(size: 11, weight: .bold))
                    Spacer()
                    Text(String(format: "Clip %.0f%%", plugin.zebraIREThreshold * 100))
                        .font(.system(size: 10, design: .monospaced))
                }

                Picker("Scope", selection: $plugin.scopeMode) {
                    ForEach(VideoScopeMode.allCases) { m in
                        Text(m.rawValue).tag(m)
                    }
                }
                .pickerStyle(.segmented)

                Canvas { ctx, size in
                    switch plugin.scopeMode {
                    case .rgbParade:
                        let third = size.width / 3.0
                        let channels: [([Double], Color, CGFloat)] = [
                            (plugin.rBins, .red, 0),
                            (plugin.gBins, .green, third),
                            (plugin.bBins, .blue, third * 2)
                        ]
                        for (bins, col, xOff) in channels {
                            let step = third / CGFloat(max(1, bins.count))
                            for (i, v) in bins.enumerated() {
                                let h = CGFloat(min(1.0, v)) * (size.height - 8)
                                let rect = CGRect(x: xOff + CGFloat(i) * step, y: size.height - h, width: max(1.5, step - 1), height: h)
                                ctx.fill(Path(rect), with: .color(col.opacity(0.85)))
                            }
                        }
                    case .lumaWave:
                        var path = Path()
                        let step = size.width / CGFloat(max(1, plugin.lumaWave.count - 1))
                        for (i, v) in plugin.lumaWave.enumerated() {
                            let x = CGFloat(i) * step
                            let y = size.height - 6 - CGFloat(min(1.0, max(0.0, v))) * (size.height - 12)
                            if i == 0 { path.move(to: CGPoint(x: x, y: y)) }
                            else { path.addLine(to: CGPoint(x: x, y: y)) }
                        }
                        ctx.stroke(path, with: .color(LabTheme.primaryText), lineWidth: 2)
                    case .vectorscope:
                        let center = CGPoint(x: size.width / 2, y: size.height / 2)
                        let r = min(size.width, size.height) * 0.42
                        ctx.stroke(Path(ellipseIn: CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2)), with: .color(LabTheme.hairline), lineWidth: 1)
                        for pt in plugin.vectorPoints {
                            let px = center.x + CGFloat(pt.x * 2.0) * r
                            let py = center.y - CGFloat(pt.y * 2.0) * r
                            ctx.fill(Path(ellipseIn: CGRect(x: px - 1.5, y: py - 1.5, width: 3, height: 3)), with: .color(LabTheme.cobalt))
                        }
                    }
                }
                .frame(height: 110)
                .background(LabTheme.wellSurface)
                .clipShape(RoundedRectangle(cornerRadius: 10))
            }
        }
    }
}
