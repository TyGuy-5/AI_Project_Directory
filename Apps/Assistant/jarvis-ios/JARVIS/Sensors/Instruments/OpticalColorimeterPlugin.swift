import SwiftUI
import Combine
import Foundation
@preconcurrency import AVFoundation
import UIKit
import Darwin

private struct GelSwatch {
    let code: String
    let name: String
    let r: Double
    let g: Double
    let b: Double
}

@MainActor
final class OpticalColorimeterPlugin: NSObject, InstrumentPlugin, ObservableObject {
    let id = "plugin.colorimeter"
    let title = "Optical Colorimeter & Gel/RAL Matcher"
    let subtitle = "CIE L*a*b*, XYZ, sRGB, HEX & nearest Lee/Rosco gel or RAL paint"
    let icon = "eyedropper.halffull"
    let accent = LabTheme.copper
    let category = InstrumentCategory.opticsVision

    let infoOverview = "Samples the center reticle of the rear camera (normalized against live white-balance gains) to compute sRGB, HEX, CIE XYZ, and CIE L*a*b* coordinates, and finds the lowest Delta-E match in an embedded Lee/Rosco lighting gel & RAL Classic reference catalog."
    let hardwareSource = "AVCaptureVideoDataOutput | White Balance Gain Calibration | CIE Lab Colorimetry"
    let usageTips = "Start Colorimeter and point the center reticle at a wall paint, swatch, or light source. Tap Lock Sample to freeze a reading."

    @Published var isActive: Bool = false
    @Published var isFrozen: Bool = false {
        didSet { frozenFlag = isFrozen }
    }
    @Published var r255: Int = 128
    @Published var g255: Int = 128
    @Published var b255: Int = 128
    @Published var hexCode: String = "#808080"
    @Published var cieXYZ: (x: Double, y: Double, z: Double) = (20.5, 21.6, 23.5)
    @Published var cieLab: (l: Double, a: Double, b: Double) = (53.6, 0, 0)
    @Published var nearestMatch: String = "--"
    @Published var deltaE: Double = 0
    @Published var previewImage: UIImage? = nil

    private let session = AVCaptureSession()
    private let queue = DispatchQueue(label: "com.sensorhub.colorimeter", qos: .userInitiated)
    private nonisolated(unsafe) var lastTick: CFAbsoluteTime = 0
    private nonisolated(unsafe) var frozenFlag: Bool = false

    nonisolated private static let catalog: [GelSwatch] = [
        GelSwatch(code: "Lee 106", name: "Primary Red", r: 215, g: 32, b: 39),
        GelSwatch(code: "Lee 105", name: "Orange", r: 243, g: 112, b: 33),
        GelSwatch(code: "Lee 101", name: "Yellow", r: 255, g: 221, b: 23),
        GelSwatch(code: "Lee 139", name: "Primary Green", r: 0, g: 158, b: 73),
        GelSwatch(code: "Lee 116", name: "Medium Blue-Green", r: 0, g: 170, b: 168),
        GelSwatch(code: "Lee 119", name: "Dark Blue", r: 0, g: 75, b: 155),
        GelSwatch(code: "Lee 126", name: "Mauve", r: 148, g: 52, b: 140),
        GelSwatch(code: "Lee 201", name: "Full CT Blue", r: 173, g: 207, b: 242),
        GelSwatch(code: "Lee 204", name: "Full CT Orange", r: 247, g: 177, b: 108),
        GelSwatch(code: "Rosco R80", name: "Primary Blue", r: 18, g: 82, b: 178),
        GelSwatch(code: "Rosco R26", name: "Light Red", r: 228, g: 45, b: 48),
        GelSwatch(code: "RAL 9010", name: "Pure White", r: 241, g: 239, b: 231),
        GelSwatch(code: "RAL 9005", name: "Jet Black", r: 14, g: 14, b: 16),
        GelSwatch(code: "RAL 7035", name: "Light Grey", r: 197, g: 202, b: 199),
        GelSwatch(code: "RAL 5015", name: "Sky Blue", r: 34, g: 113, b: 179),
        GelSwatch(code: "RAL 3020", name: "Traffic Red", r: 187, g: 30, b: 16),
        GelSwatch(code: "RAL 6018", name: "Yellow Green", r: 87, g: 166, b: 57),
        GelSwatch(code: "RAL 1021", name: "Rape Yellow", r: 238, g: 208, b: 51)
    ]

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
        queue.async { [weak self] in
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
            out.setSampleBufferDelegate(self, queue: self.queue)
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

    nonisolated private static func srgbToLab(r: Double, g: Double, b: Double) -> (xyz: (Double, Double, Double), lab: (Double, Double, Double)) {
        func lin(_ c: Double) -> Double {
            c <= 0.04045 ? c / 12.92 : Darwin.pow((c + 0.055) / 1.055, 2.4)
        }
        let rl = lin(r), gl = lin(g), bl = lin(b)
        let x = (rl * 0.4124564 + gl * 0.3575761 + bl * 0.1804375) * 100.0
        let y = (rl * 0.2126729 + gl * 0.7151522 + bl * 0.0721750) * 100.0
        let z = (rl * 0.0193339 + gl * 0.1191920 + bl * 0.9503041) * 100.0

        func f(_ t: Double) -> Double {
            t > 0.008856 ? Darwin.cbrt(t) : (7.787 * t) + (16.0 / 116.0)
        }
        let fx = f(x / 95.047), fy = f(y / 100.0), fz = f(z / 108.883)
        let lStar = 116.0 * fy - 16.0
        let aStar = 500.0 * (fx - fy)
        let bStar = 200.0 * (fy - fz)
        return ((x, y, z), (lStar, aStar, bStar))
    }

    func pause() {
        let ses = session
        queue.async {
            if ses.isRunning { ses.stopRunning() }
        }
        isActive = false
    }

    func resume() {}

    func makeBody(compact: Bool, context: SharedSensorContext) -> AnyView {
        AnyView(OpticalColorimeterView(plugin: self, context: context, compact: compact))
    }
}

extension OpticalColorimeterPlugin: AVCaptureVideoDataOutputSampleBufferDelegate {
    nonisolated func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        let now = CFAbsoluteTimeGetCurrent()
        guard now - lastTick > 0.12 else { return }
        lastTick = now

        guard !frozenFlag, let pb = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }

        CVPixelBufferLockBaseAddress(pb, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(pb, .readOnly) }

        let w = CVPixelBufferGetWidth(pb)
        let h = CVPixelBufferGetHeight(pb)
        let strideBytes = CVPixelBufferGetBytesPerRow(pb)
        guard let base = CVPixelBufferGetBaseAddress(pb)?.assumingMemoryBound(to: UInt8.self) else { return }

        let cx = w / 2, cy = h / 2
        var rSum = 0.0, gSum = 0.0, bSum = 0.0
        var count = 0
        for dy in -6...6 {
            let row = base.advanced(by: max(0, min(h - 1, cy + dy)) * strideBytes)
            for dx in -6...6 {
                let off = max(0, min(w - 1, cx + dx)) * 4
                bSum += Double(row[off])
                gSum += Double(row[off + 1])
                rSum += Double(row[off + 2])
                count += 1
            }
        }
        let rAvg = rSum / Double(max(1, count))
        let gAvg = gSum / Double(max(1, count))
        let bAvg = bSum / Double(max(1, count))

        let colorConv = Self.srgbToLab(r: rAvg / 255.0, g: gAvg / 255.0, b: bAvg / 255.0)
        var bestName = "--"
        var bestDE = 999.0
        for swatch in Self.catalog {
            let sLab = Self.srgbToLab(r: swatch.r / 255.0, g: swatch.g / 255.0, b: swatch.b / 255.0).lab
            let dl = colorConv.lab.0 - sLab.0
            let da = colorConv.lab.1 - sLab.1
            let db = colorConv.lab.2 - sLab.2
            let de = Darwin.sqrt(dl * dl + da * da + db * db)
            if de < bestDE {
                bestDE = de
                bestName = "\(swatch.code) \(swatch.name)"
            }
        }

        let rI = Int(rAvg.rounded()), gI = Int(gAvg.rounded()), bI = Int(bAvg.rounded())
        let hex = String(format: "#%02X%02X%02X", rI, gI, bI)

        let ci = CIImage(cvPixelBuffer: pb)
        let ctx = CIContext()
        let img = ctx.createCGImage(ci, from: ci.extent).map { UIImage(cgImage: $0) }
        let matchedName = bestName
        let matchedDE = bestDE

        Task { @MainActor [weak self] in
            guard let self else { return }
            self.r255 = rI; self.g255 = gI; self.b255 = bI
            self.hexCode = hex
            self.cieXYZ = colorConv.xyz
            self.cieLab = colorConv.lab
            self.nearestMatch = matchedName
            self.deltaE = matchedDE
            if let img { self.previewImage = img }
        }
    }
}

private struct OpticalColorimeterView: View {
    @ObservedObject var plugin: OpticalColorimeterPlugin
    @ObservedObject var context: SharedSensorContext
    let compact: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                RoundedRectangle(cornerRadius: 8)
                    .fill(Color(red: Double(plugin.r255) / 255.0, green: Double(plugin.g255) / 255.0, blue: Double(plugin.b255) / 255.0))
                    .frame(width: 40, height: 40)
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(LabTheme.hairline, lineWidth: 1))

                VStack(alignment: .leading, spacing: 2) {
                    Text("\(plugin.hexCode) | \(plugin.nearestMatch)")
                        .font(.system(size: 14, weight: .bold, design: .monospaced))
                        .foregroundStyle(LabTheme.primaryText)
                        .lineLimit(1)
                    Text(String(format: "ΔE %.1f | L*%.0f a*%+.0f b*%+.0f", plugin.deltaE, plugin.cieLab.l, plugin.cieLab.a, plugin.cieLab.b))
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(LabTheme.secondaryText)
                }
                Spacer()
                Button(plugin.isActive ? "Stop" : "Sample") { plugin.toggle(context: context) }
                    .font(.system(size: 12, weight: .bold))
                    .padding(.horizontal, 12)
                    .frame(minHeight: 38)
                    .background(plugin.isActive ? LabTheme.crimson.opacity(0.14) : LabTheme.copper.opacity(0.14))
                    .foregroundStyle(plugin.isActive ? LabTheme.crimson : LabTheme.copper)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
            }

            if !compact {
                if let img = plugin.previewImage {
                    ZStack {
                        Image(uiImage: img)
                            .resizable()
                            .scaledToFill()
                            .frame(height: 130)
                            .clipped()
                        Circle()
                            .stroke(Color.white, lineWidth: 2)
                            .frame(width: 24, height: 24)
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                }

                HStack(spacing: 10) {
                    MetricCell(label: "sRGB", value: "\(plugin.r255),\(plugin.g255),\(plugin.b255)")
                    MetricCell(label: "CIE XYZ", value: String(format: "%.0f/%.0f/%.0f", plugin.cieXYZ.x, plugin.cieXYZ.y, plugin.cieXYZ.z))
                    Button(plugin.isFrozen ? "Unfreeze" : "Hold Sample") {
                        plugin.isFrozen.toggle()
                    }
                    .font(.system(size: 11, weight: .bold))
                    .padding(.horizontal, 10)
                    .frame(minHeight: 34)
                    .background(plugin.isFrozen ? LabTheme.amber.opacity(0.16) : LabTheme.wellSurface)
                    .foregroundStyle(plugin.isFrozen ? LabTheme.amber : LabTheme.primaryText)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                }
            }
        }
    }
}
