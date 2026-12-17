import SwiftUI
import Combine
import Foundation
@preconcurrency import AVFoundation
import CoreImage
import UIKit

// MARK: - Unified Live Video Scopes, Focus Peaking & CIE L*a*b* Colorimeter

enum ScopesColorTab: String, CaseIterable, Identifiable {
    case scopes = "Video Scopes"
    case colorimeter = "Colorimeter"
    var id: String { rawValue }
}

private struct LabSwatch: Identifiable, Sendable {
    let id: String
    let name: String
    let code: String
    let r: Double
    let g: Double
    let b: Double
    let lab: (l: Double, a: Double, b: Double)
}

@MainActor
final class CameraScopesColorPlugin: NSObject, ObservableObject, InstrumentPlugin, AVCaptureVideoDataOutputSampleBufferDelegate {
    let id = "plugin.scopesColor"
    let title = "Video Scopes & Colorimeter"
    let subtitle = "RGB Parade, Waveform, Vectorscope, Peaking & CIE Lab"
    let icon = "camera.filters"
    let accent = LabTheme.crimson
    let category: InstrumentCategory = .opticsVision
    let infoOverview = "Combines live broadcast-grade 2D luma waveform & RGB parade histograms, Rec.709 vectorscope, true 3x3 Sobel focus peaking, adjustable zebra clipping, and a CIE L*a*b*/XYZ/HEX colorimeter matching against gel & RAL reference swatches."
    let hardwareSource = "Single Shared AVCaptureSession (32BGRA) | Rec.709 DSP | 3x3 Sobel | D65 CIE Lab"
    let usageTips = "Adjust the Zebra IRE threshold slider live. Switch cleanly between Video Scopes and Colorimeter on the same rear camera feed without restarting."
    var shouldResumeAfterMasterPause: Bool { false }
    var isRunning: Bool { isActive }

    @Published var activeTab: ScopesColorTab = .scopes
    @Published var isActive: Bool = false
    @Published var statusText: String = "Scopes & Colorimeter Standby"

    // Shared preview
    @Published var previewImage: UIImage? = nil

    // Video Scopes state
    @Published var showPeaking: Bool = true
    @Published var showZebras: Bool = true
    @Published var zebraIREThreshold: Double = 90.0
    @Published var peakClipPct: Double = 0
    @Published var meanLumaIRE: Double = 0
    @Published var waveformImage: UIImage? = nil
    @Published var paradeImage: UIImage? = nil
    @Published var vectorDots: [CGPoint] = []

    // Colorimeter state
    @Published var isFrozen: Bool = false
    @Published var sampleR: Int = 0
    @Published var sampleG: Int = 0
    @Published var sampleB: Int = 0
    @Published var hexText: String = "#000000"
    @Published var cieL: Double = 0
    @Published var cieA: Double = 0
    @Published var cieB: Double = 0
    @Published var xyzText: String = "--"
    @Published var matchedSwatchName: String = "--"
    @Published var matchedDeltaE: Double = 0

    private var captureSession: AVCaptureSession?
    private let videoQueue = DispatchQueue(label: "com.sensorhub.scopescolor", qos: .userInitiated)
    private var sessionGeneration: Int = 0
    private var isWantingActive: Bool = false
    private nonisolated let configLock = NSLock()
    private nonisolated(unsafe) var peakingFlag: Bool = true
    private nonisolated(unsafe) var zebrasFlag: Bool = true
    private nonisolated(unsafe) var zebraThresh: Double = 90.0
    private nonisolated(unsafe) var frozenFlag: Bool = false
    private nonisolated(unsafe) var modeIsColor: Bool = false
    private nonisolated(unsafe) var lastFrameTime: CFTimeInterval = 0
    private weak var boundContext: SharedSensorContext?

    nonisolated private static let catalog: [LabSwatch] = {
        let raw: [(String, String, Double, Double, Double)] = [
            ("Lee 106 Primary Red", "L106", 222, 24, 34),
            ("Lee 135 Deep Golden Amber", "L135", 232, 118, 12),
            ("Lee 101 Yellow", "L101", 246, 224, 24),
            ("Lee 124 Dark Green", "L124", 16, 138, 68),
            ("Lee 116 Medium Blue-Green", "L116", 10, 152, 168),
            ("Lee 119 Dark Blue", "L119", 24, 62, 178),
            ("Lee 201 Full CTB", "L201", 122, 174, 242),
            ("Lee 204 Full CTO", "L204", 245, 166, 98),
            ("Lee 218 Eighth CTB", "L218", 220, 232, 248),
            ("Rosco 3308 Tough Minusgreen", "R3308", 238, 198, 224),
            ("RAL 3020 Traffic Red", "RAL3020", 193, 18, 28),
            ("RAL 5015 Sky Blue", "RAL5015", 0, 124, 176),
            ("RAL 6018 Yellow Green", "RAL6018", 97, 153, 59),
            ("RAL 1021 Rape Yellow", "RAL1021", 246, 182, 0),
            ("RAL 7016 Anthracite Grey", "RAL7016", 56, 62, 66),
            ("RAL 9010 Pure White", "RAL9010", 241, 236, 225),
            ("RAL 9005 Jet Black", "RAL9005", 14, 14, 16),
            ("Middle Grey 18%", "GREY18", 119, 119, 119)
        ]
        return raw.map { name, code, r, g, b in
            LabSwatch(id: code, name: name, code: code, r: r, g: g, b: b, lab: srgbToLab(r: r / 255.0, g: g / 255.0, b: b / 255.0).lab)
        }
    }()

    func syncFlags() {
        configLock.lock()
        peakingFlag = showPeaking
        zebrasFlag = showZebras
        zebraThresh = zebraIREThreshold
        frozenFlag = isFrozen
        modeIsColor = (activeTab == .colorimeter)
        configLock.unlock()
    }

    func toggle() {
        if isActive { pause() } else { start() }
    }

    func start() {
        sessionGeneration &+= 1
        let gen = sessionGeneration
        isWantingActive = true
        syncFlags()

        boundContext?.acquireResources([.camera], ownerID: id, label: "Scopes / Color") { [weak self] in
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
            boundContext?.releaseResources(ownerID: id)
        }
    }

    private func configureSession(generation gen: Int) {
        let session = AVCaptureSession()
        captureSession = session

        SharedCameraQueue.queue.async { [weak self] in
            guard let self else { return }
            session.beginConfiguration()
            session.sessionPreset = .vga640x480
            guard let dev = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
                  let input = try? AVCaptureDeviceInput(device: dev),
                  session.canAddInput(input) else {
                session.commitConfiguration()
                Task { @MainActor [weak self] in
                    guard let self, self.sessionGeneration == gen else { return }
                    self.statusText = "Rear camera unavailable"
                    self.pause()
                }
                return
            }
            session.addInput(input)
            let output = AVCaptureVideoDataOutput()
            output.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]
            output.alwaysDiscardsLateVideoFrames = true
            output.setSampleBufferDelegate(self, queue: self.videoQueue)
            if session.canAddOutput(output) { session.addOutput(output) }
            session.commitConfiguration()

            Task { @MainActor [weak self] in
                guard let self, self.sessionGeneration == gen, self.isWantingActive, self.captureSession === session else { return }
                SharedCameraQueue.queue.async {
                    session.startRunning()
                }
                self.isActive = true
                self.statusText = "Live 640x480 Rec.709 Analysis"
                self.boundContext?.setPluginActive(self.id, isActive: true)
            }
        }
    }

    func pause() {
        sessionGeneration &+= 1
        isWantingActive = false
        isActive = false
        isFrozen = false
        syncFlags()
        previewImage = nil
        waveformImage = nil
        paradeImage = nil
        vectorDots.removeAll()
        if let ses = captureSession {
            captureSession = nil
            SharedCameraQueue.queue.async {
                if ses.isRunning { ses.stopRunning() }
            }
        }
        statusText = "Scopes & Colorimeter Standby"
        boundContext?.setPluginActive(id, isActive: false)
        boundContext?.releaseResources(ownerID: id)
    }

    func resume() {}

    nonisolated func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        let now = CACurrentMediaTime()
        configLock.lock()
        let shouldSkip = now - lastFrameTime < 0.12
        if !shouldSkip { lastFrameTime = now }
        let wantPeaking = peakingFlag
        let wantZebras = zebrasFlag
        let zThresh = zebraThresh
        let frozen = frozenFlag
        let isColor = modeIsColor
        configLock.unlock()
        guard !shouldSkip else { return }
        if isColor && frozen { return }

        guard let pb = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        CVPixelBufferLockBaseAddress(pb, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(pb, .readOnly) }

        let w = CVPixelBufferGetWidth(pb)
        let h = CVPixelBufferGetHeight(pb)
        let bpr = CVPixelBufferGetBytesPerRow(pb)
        guard let base = CVPixelBufferGetBaseAddress(pb)?.assumingMemoryBound(to: UInt8.self), w >= 8, h >= 8 else { return }

        if isColor {
            // Sample 13x13 patch around center
            var rSum = 0.0, gSum = 0.0, bSum = 0.0, count = 0.0
            let cx = w / 2, cy = h / 2
            for y in (cy - 6)...(cy + 6) {
                for x in (cx - 6)...(cx + 6) {
                    let i = y * bpr + x * 4
                    bSum += Double(base[i])
                    gSum += Double(base[i + 1])
                    rSum += Double(base[i + 2])
                    count += 1.0
                }
            }
            let r = rSum / count, g = gSum / count, b = bSum / count
            let res = Self.srgbToLab(r: r / 255.0, g: g / 255.0, b: b / 255.0)
            var bestName = "--"
            var bestDE = Double.greatestFiniteMagnitude
            for sw in Self.catalog {
                let dL = res.lab.l - sw.lab.l
                let dA = res.lab.a - sw.lab.a
                let dB = res.lab.b - sw.lab.b
                let de = Darwin.sqrt(dL * dL + dA * dA + dB * dB)
                if de < bestDE { bestDE = de; bestName = "\(sw.code) · \(sw.name)" }
            }
            let preview = Self.renderDownsampledPreview(base: base, w: w, h: h, bpr: bpr, peaking: false, zebras: false, zThresh: zThresh)
            let ri = Int(r.rounded()), gi = Int(g.rounded()), bi = Int(b.rounded())
            let hex = String(format: "#%02X%02X%02X", ri, gi, bi)
            let xyz = String(format: "%.1f, %.1f, %.1f", res.xyz.x * 100.0, res.xyz.y * 100.0, res.xyz.z * 100.0)

            let matchedName = bestName
            let matchedDE = bestDE
            Task { @MainActor [weak self] in
                guard let self, self.isActive else { return }
                self.sampleR = ri; self.sampleG = gi; self.sampleB = bi
                self.hexText = hex
                self.cieL = res.lab.l; self.cieA = res.lab.a; self.cieB = res.lab.b
                self.xyzText = xyz
                self.matchedSwatchName = matchedName
                self.matchedDeltaE = matchedDE
                self.previewImage = preview
            }
        } else {
            // True 2D Luma Waveform (128x64), RGB Parade (128x64), Rec.709 Vectorscope dots
            let sw = 128, sh = 64
            var lumaGrid = [UInt16](repeating: 0, count: sw * sh)
            var rGrid = [UInt16](repeating: 0, count: sw * sh)
            var gGrid = [UInt16](repeating: 0, count: sw * sh)
            var bGrid = [UInt16](repeating: 0, count: sw * sh)
            var dots: [CGPoint] = []
            dots.reserveCapacity(180)
            var lumaSum = 0.0, clipped = 0, total = 0
            let stepX = Swift.max(1, w / 128)
            let stepY = Swift.max(1, h / 64)

            for y in stride(from: 0, to: h, by: stepY) {
                let rowPtr = base.advanced(by: y * bpr)
                for x in stride(from: 0, to: w, by: stepX) {
                    let i = x * 4
                    let bf = Double(rowPtr[i]) / 255.0
                    let gf = Double(rowPtr[i + 1]) / 255.0
                    let rf = Double(rowPtr[i + 2]) / 255.0
                    // Rec.709 Y', Cb, Cr
                    let y709 = 0.2126 * rf + 0.7152 * gf + 0.0722 * bf
                    let cb = (bf - y709) / 1.8556
                    let cr = (rf - y709) / 1.5748

                    lumaSum += y709
                    total += 1
                    if y709 * 100.0 >= zThresh { clipped += 1 }

                    let gx = Swift.min(sw - 1, (x * sw) / w)
                    let gyL = Swift.min(sh - 1, Swift.max(0, sh - 1 - Int(y709 * Double(sh - 1))))
                    lumaGrid[gyL * sw + gx] &+= 1

                    let third = sw / 3
                    let pxR = Swift.min(third - 1, (x * third) / w)
                    let pxG = third + Swift.min(third - 1, (x * third) / w)
                    let pxB = (2 * third) + Swift.min(sw - 2 * third - 1, (x * third) / w)
                    let ry = Swift.min(sh - 1, Swift.max(0, sh - 1 - Int(rf * Double(sh - 1))))
                    let gy = Swift.min(sh - 1, Swift.max(0, sh - 1 - Int(gf * Double(sh - 1))))
                    let by = Swift.min(sh - 1, Swift.max(0, sh - 1 - Int(bf * Double(sh - 1))))
                    rGrid[ry * sw + pxR] &+= 1
                    gGrid[gy * sw + pxG] &+= 1
                    bGrid[by * sw + pxB] &+= 1

                    if dots.count < 180 && (x % (stepX * 4) == 0) && (y % (stepY * 4) == 0) {
                        dots.append(CGPoint(x: 0.5 + cb * 0.9, y: 0.5 - cr * 0.9))
                    }
                }
            }

            let wfImg = Self.renderWaveform(grid: lumaGrid, w: sw, h: sh)
            let pImg = Self.renderParade(r: rGrid, g: gGrid, b: bGrid, w: sw, h: sh)
            let preview = Self.renderDownsampledPreview(base: base, w: w, h: h, bpr: bpr, peaking: wantPeaking, zebras: wantZebras, zThresh: zThresh)
            let meanIRE = total > 0 ? (lumaSum / Double(total)) * 100.0 : 0
            let clipPct = total > 0 ? (Double(clipped) / Double(total)) * 100.0 : 0

            let vectorDotsSnapshot = dots
            Task { @MainActor [weak self] in
                guard let self, self.isActive else { return }
                self.meanLumaIRE = meanIRE
                self.peakClipPct = clipPct
                self.waveformImage = wfImg
                self.paradeImage = pImg
                self.vectorDots = vectorDotsSnapshot
                self.previewImage = preview
            }
        }
    }

    nonisolated private static func renderDownsampledPreview(base: UnsafePointer<UInt8>, w: Int, h: Int, bpr: Int, peaking: Bool, zebras: Bool, zThresh: Double) -> UIImage? {
        let dw = 160, dh = 120
        var rgba = [UInt8](repeating: 255, count: dw * dh * 4)
        func lumaAt(_ sx: Int, _ sy: Int) -> Float {
            let cx = Swift.max(0, Swift.min(w - 1, sx))
            let cy = Swift.max(0, Swift.min(h - 1, sy))
            let p = cy * bpr + cx * 4
            return (0.2126 * Float(base[p + 2]) + 0.7152 * Float(base[p + 1]) + 0.0722 * Float(base[p])) / 255.0
        }
        let zNorm = Float(zThresh / 100.0)
        for y in 0..<dh {
            let sy = (y * h) / dh
            for x in 0..<dw {
                let sx = (x * w) / dw
                let p = sy * bpr + sx * 4
                var r = base[p + 2], g = base[p + 1], b = base[p]
                let lum = lumaAt(sx, sy)
                if zebras && lum >= zNorm && ((x + y) % 6 < 3) {
                    r = 250; g = 180; b = 20
                }
                if peaking && x > 0 && x < dw - 1 && y > 0 && y < dh - 1 {
                    // True 3x3 Sobel edge operator on Rec.709 luma
                    let tl = lumaAt(sx - 1, sy - 1), tc = lumaAt(sx, sy - 1), tr = lumaAt(sx + 1, sy - 1)
                    let ml = lumaAt(sx - 1, sy), mr = lumaAt(sx + 1, sy)
                    let bl = lumaAt(sx - 1, sy + 1), bc = lumaAt(sx, sy + 1), br = lumaAt(sx + 1, sy + 1)
                    let gx = -tl - 2 * ml - bl + tr + 2 * mr + br
                    let gy = -tl - 2 * tc - tr + bl + 2 * bc + br
                    if Darwin.sqrtf(gx * gx + gy * gy) > 0.55 {
                        r = 230; g = 45; b = 60
                    }
                }
                let oi = (y * dw + x) * 4
                rgba[oi] = r; rgba[oi + 1] = g; rgba[oi + 2] = b; rgba[oi + 3] = 255
            }
        }
        return makeRGBAImage(rgba: rgba, w: dw, h: dh, orientation: .right)
    }

    nonisolated private static func renderWaveform(grid: [UInt16], w: Int, h: Int) -> UIImage? {
        var rgba = [UInt8](repeating: 255, count: w * h * 4)
        for i in 0..<(w * h) {
            let density = Swift.min(1.0, Float(grid[i]) / 4.0)
            let oi = i * 4
            rgba[oi] = UInt8(16 + density * 60)
            rgba[oi + 1] = UInt8(22 + density * 215)
            rgba[oi + 2] = UInt8(30 + density * 150)
            rgba[oi + 3] = 255
        }
        return makeRGBAImage(rgba: rgba, w: w, h: h, orientation: .up)
    }

    nonisolated private static func renderParade(r: [UInt16], g: [UInt16], b: [UInt16], w: Int, h: Int) -> UIImage? {
        var rgba = [UInt8](repeating: 255, count: w * h * 4)
        for i in 0..<(w * h) {
            let dr = Swift.min(1.0, Float(r[i]) / 3.5)
            let dg = Swift.min(1.0, Float(g[i]) / 3.5)
            let db = Swift.min(1.0, Float(b[i]) / 3.5)
            let oi = i * 4
            rgba[oi] = UInt8(16 + dr * 235)
            rgba[oi + 1] = UInt8(20 + dg * 215)
            rgba[oi + 2] = UInt8(26 + db * 225)
            rgba[oi + 3] = 255
        }
        return makeRGBAImage(rgba: rgba, w: w, h: h, orientation: .up)
    }

    nonisolated private static func makeRGBAImage(rgba: [UInt8], w: Int, h: Int, orientation: UIImage.Orientation) -> UIImage? {
        let cs = CGColorSpaceCreateDeviceRGB()
        guard let provider = CGDataProvider(data: Data(rgba) as CFData),
              let cg = CGImage(
                width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32,
                bytesPerRow: w * 4, space: cs,
                bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent
              ) else { return nil }
        return UIImage(cgImage: cg, scale: 1.0, orientation: orientation)
    }

    nonisolated private static func srgbToLab(r: Double, g: Double, b: Double) -> (xyz: (x: Double, y: Double, z: Double), lab: (l: Double, a: Double, b: Double)) {
        func lin(_ c: Double) -> Double { c <= 0.04045 ? c / 12.92 : Darwin.pow((c + 0.055) / 1.055, 2.4) }
        let rl = lin(r), gl = lin(g), bl = lin(b)
        let x = 0.4124564 * rl + 0.3575761 * gl + 0.1804375 * bl
        let y = 0.2126729 * rl + 0.7151522 * gl + 0.0721750 * bl
        let z = 0.0193339 * rl + 0.1191920 * gl + 0.9503041 * bl
        func f(_ t: Double) -> Double { t > 0.008856 ? Darwin.cbrt(t) : (7.787 * t + 16.0 / 116.0) }
        let fx = f(x / 0.95047), fy = f(y / 1.00000), fz = f(z / 1.08883)
        return ((x, y, z), (116.0 * fy - 16.0, 500.0 * (fx - fy), 200.0 * (fy - fz)))
    }

    func makeBody(compact: Bool, context: SharedSensorContext) -> AnyView {
        boundContext = context
        return AnyView(CameraScopesColorView(plugin: self, compact: compact))
    }
}

private struct CameraScopesColorView: View {
    @ObservedObject var plugin: CameraScopesColorPlugin
    let compact: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            LabSegmentBar(
                items: ScopesColorTab.allCases,
                selection: Binding(
                    get: { plugin.activeTab },
                    set: { plugin.activeTab = $0; plugin.syncFlags() }
                ),
                title: \.rawValue,
                accent: plugin.accent
            )

            HStack {
                Text(plugin.statusText)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(LabTheme.secondaryText)
                Spacer()
                Button(plugin.isActive ? "Stop Cam" : "Start Cam") { plugin.toggle() }
                    .buttonStyle(LabActionButtonStyle(color: plugin.isActive ? LabTheme.crimson : LabTheme.teal, isActive: plugin.isActive))
            }

            if !compact {
                HStack(spacing: 10) {
                    if let img = plugin.previewImage {
                        Image(uiImage: img)
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                            .frame(width: 112, height: 112)
                            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
                            .overlay(
                                Group {
                                    if plugin.activeTab == .colorimeter {
                                        Circle().stroke(.white, lineWidth: 2).frame(width: 18, height: 18)
                                    }
                                }
                            )
                    } else {
                        RoundedRectangle(cornerRadius: 10, style: .continuous)
                            .fill(LabTheme.wellSurface)
                            .frame(width: 112, height: 112)
                            .overlay(Image(systemName: "camera").foregroundStyle(LabTheme.secondaryText))
                    }

                    if plugin.activeTab == .scopes {
                        VStack(alignment: .leading, spacing: 8) {
                            HStack(spacing: 6) {
                                MetricCell(label: "MEAN IRE", value: String(format: "%.0f%%", plugin.meanLumaIRE))
                                MetricCell(label: "CLIPPED", value: String(format: "%.1f%%", plugin.peakClipPct))
                            }
                            HStack(spacing: 6) {
                                Toggle("Peaking", isOn: $plugin.showPeaking)
                                    .toggleStyle(.button)
                                    .tint(LabTheme.crimson)
                                    .font(.system(size: 11, weight: .bold))
                                    .onChange(of: plugin.showPeaking) { _, _ in plugin.syncFlags() }
                                Toggle("Zebras", isOn: $plugin.showZebras)
                                    .toggleStyle(.button)
                                    .tint(LabTheme.amber)
                                    .font(.system(size: 11, weight: .bold))
                                    .onChange(of: plugin.showZebras) { _, _ in plugin.syncFlags() }
                            }
                        }
                    } else {
                        VStack(alignment: .leading, spacing: 6) {
                            RoundedRectangle(cornerRadius: 8)
                                .fill(Color(red: Double(plugin.sampleR) / 255, green: Double(plugin.sampleG) / 255, blue: Double(plugin.sampleB) / 255))
                                .frame(height: 36)
                                .overlay(RoundedRectangle(cornerRadius: 8).stroke(LabTheme.hairline, lineWidth: 1))
                            Text(plugin.hexText)
                                .font(.system(size: 15, weight: .bold, design: .monospaced))
                                .foregroundStyle(LabTheme.primaryText)
                            Text("RGB \(plugin.sampleR), \(plugin.sampleG), \(plugin.sampleB)")
                                .font(.system(size: 10.5, design: .monospaced))
                                .foregroundStyle(LabTheme.secondaryText)
                        }
                    }
                }

                if plugin.activeTab == .scopes {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text("Zebra Clip Threshold: \(Int(plugin.zebraIREThreshold))% IRE")
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundStyle(LabTheme.secondaryText)
                            Spacer()
                        }
                        Slider(value: $plugin.zebraIREThreshold, in: 50...100, step: 1)
                            .onChange(of: plugin.zebraIREThreshold) { _, _ in plugin.syncFlags() }
                    }

                    HStack(spacing: 8) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("LUMA WAVEFORM").font(.system(size: 9, weight: .bold, design: .monospaced)).foregroundStyle(LabTheme.secondaryText)
                            if let wf = plugin.waveformImage {
                                Image(uiImage: wf).resizable().frame(height: 68).clipShape(RoundedRectangle(cornerRadius: 8))
                            } else {
                                RoundedRectangle(cornerRadius: 8).fill(LabTheme.wellSurface).frame(height: 68)
                            }
                        }
                        VStack(alignment: .leading, spacing: 3) {
                            Text("RGB PARADE").font(.system(size: 9, weight: .bold, design: .monospaced)).foregroundStyle(LabTheme.secondaryText)
                            if let p = plugin.paradeImage {
                                Image(uiImage: p).resizable().frame(height: 68).clipShape(RoundedRectangle(cornerRadius: 8))
                            } else {
                                RoundedRectangle(cornerRadius: 8).fill(LabTheme.wellSurface).frame(height: 68)
                            }
                        }
                        VStack(alignment: .leading, spacing: 3) {
                            Text("VECTOR").font(.system(size: 9, weight: .bold, design: .monospaced)).foregroundStyle(LabTheme.secondaryText)
                            Canvas { ctx, size in
                                let c = CGPoint(x: size.width / 2, y: size.height / 2)
                                let r = Swift.min(size.width, size.height) / 2 - 4
                                ctx.stroke(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)), with: .color(.white.opacity(0.25)), lineWidth: 1)
                                for pt in plugin.vectorDots {
                                    let x = pt.x * size.width, y = pt.y * size.height
                                    ctx.fill(Path(ellipseIn: CGRect(x: x - 1.2, y: y - 1.2, width: 2.4, height: 2.4)), with: .color(Color(red: 0.3, green: 0.9, blue: 0.7)))
                                }
                            }
                            .frame(width: 68, height: 68)
                            .background(Color(red: 0.06, green: 0.08, blue: 0.12))
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                        }
                    }
                } else {
                    HStack(spacing: 8) {
                        MetricCell(label: "CIE L*a*b*", value: String(format: "%.0f, %+.0f, %+.0f", plugin.cieL, plugin.cieA, plugin.cieB))
                        MetricCell(label: "XYZ", value: plugin.xyzText)
                    }
                    HStack(spacing: 8) {
                        MetricCell(label: "CLOSEST MATCH", value: plugin.matchedSwatchName)
                        MetricCell(label: "dE76", value: String(format: "%.1f", plugin.matchedDeltaE))
                    }
                    Button(plugin.isFrozen ? "Resume Live Sample" : "Hold Sample") {
                        plugin.isFrozen.toggle()
                        plugin.syncFlags()
                    }
                    .buttonStyle(LabActionButtonStyle(color: plugin.isFrozen ? LabTheme.emerald : LabTheme.cobalt, isActive: plugin.isFrozen))
                    .disabled(!plugin.isActive)
                }
            }
        }
    }
}
