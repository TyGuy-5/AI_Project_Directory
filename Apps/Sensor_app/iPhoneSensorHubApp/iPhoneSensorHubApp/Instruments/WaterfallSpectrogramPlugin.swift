import SwiftUI
import Combine
import Foundation
@preconcurrency import AVFoundation
import Accelerate
import UIKit

@MainActor
final class WaterfallSpectrogramPlugin: InstrumentPlugin, ObservableObject {
    let id = "plugin.waterfallSpectrogram"
    let title = "Scrolling Waterfall Spectrogram"
    let subtitle = "Time-vs-frequency acoustic heatmap over 10–30 second rolling window"
    let icon = "waveform.path.ecg.rectangle"
    let accent = LabTheme.crimson
    let category = InstrumentCategory.acousticsDSP

    let infoOverview = "Computes 2048-point Hann-windowed vDSP FFT frames from the live microphone and stacks 64 logarithmic frequency bins (50 Hz – 16 kHz) onto a scrolling time-frequency heatmap over a configurable 10 to 30 second history."
    let hardwareSource = "AVAudioEngine | Accelerate vDSP FFT | Rolling Time-Frequency Heatmap"
    let usageTips = "Tap Start Waterfall to visualize transient clicks, speech formants, bird calls, or motor whine signatures over time."

    @Published var isActive: Bool = false
    @Published var windowSeconds: Double = 15.0
    @Published var peakHz: Double = 0
    @Published var peakDB: Double = -90
    @Published var spectrogramImage: UIImage? = nil
    @Published var statusText: String = "Spectrogram Standby"

    private var engine: AVAudioEngine?
    private nonisolated let dsp = WaterfallDSPState()

    func toggle(context: SharedSensorContext) {
        if isActive { pause() } else { start(context: context) }
    }

    func start(context: SharedSensorContext) {
        context.pauseConflictingAudio()
        AVAudioApplication.requestRecordPermission { granted in
            Task { @MainActor [weak self] in
                guard let self, granted else { return }
                self.launchEngine()
            }
        }
    }

    private func launchEngine() {
        pause()
        dsp.reset()
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playAndRecord, mode: .measurement, options: [.defaultToSpeaker, .allowBluetoothHFP])
            try session.setActive(true)

            let eng = AVAudioEngine()
            let input = eng.inputNode
            let format = input.outputFormat(forBus: 0)
            let sr = format.sampleRate > 0 ? format.sampleRate : 48000.0
            let dspRef = dsp

            input.installTap(onBus: 0, bufferSize: 2048, format: format) { [weak self] buffer, _ in
                guard let ch = buffer.floatChannelData?[0] else { return }
                let n = Int(buffer.frameLength)
                guard n >= 1024 else { return }
                let result = dspRef.pushSamples(ptr: ch, count: n, sampleRate: sr)
                if let result {
                    Task { @MainActor [weak self] in
                        guard let self else { return }
                        self.peakHz = result.peakHz
                        self.peakDB = result.peakDB
                        self.spectrogramImage = result.image
                    }
                }
            }
            try eng.start()
            engine = eng
            isActive = true
            statusText = String(format: "Live Waterfall (%.0f Hz)", sr)
        } catch {
            statusText = "Audio Error: \(error.localizedDescription)"
            isActive = false
        }
    }

    func pause() {
        engine?.inputNode.removeTap(onBus: 0)
        engine?.stop()
        engine = nil
        isActive = false
        statusText = "Spectrogram Standby"
    }

    func resume() {}

    func makeBody(compact: Bool, context: SharedSensorContext) -> AnyView {
        AnyView(WaterfallSpectrogramView(plugin: self, context: context, compact: compact))
    }
}

private nonisolated final class WaterfallDSPState: @unchecked Sendable {
    private let lock = NSLock()
    private let fftSize = 2048
    private let log2n = vDSP_Length(11)
    private let bins = 64
    private let maxCols = 140
    private var history: [[UInt8]] = []
    private var lastRender: CFAbsoluteTime = 0
    private var fftSetup: FFTSetup?
    private var window: [Float]

    init() {
        fftSetup = vDSP_create_fftsetup(log2n, FFTRadix(kFFTRadix2))
        window = [Float](repeating: 0, count: fftSize)
        vDSP_hann_window(&window, vDSP_Length(fftSize), Int32(vDSP_HANN_NORM))
    }

    deinit {
        if let fftSetup { vDSP_destroy_fftsetup(fftSetup) }
    }

    func reset() {
        lock.lock(); defer { lock.unlock() }
        history.removeAll()
        lastRender = 0
    }

    func pushSamples(ptr: UnsafePointer<Float>, count: Int, sampleRate: Double) -> (peakHz: Double, peakDB: Double, image: UIImage?)? {
        lock.lock(); defer { lock.unlock() }
        let now = CFAbsoluteTimeGetCurrent()
        guard now - lastRender >= 0.08, let setup = fftSetup else { return nil }
        lastRender = now

        let n = min(count, fftSize)
        var frame = [Float](repeating: 0, count: fftSize)
        for i in 0..<n { frame[i] = ptr[i] * window[i] }

        let half = fftSize / 2
        var real = [Float](repeating: 0, count: half)
        var imag = [Float](repeating: 0, count: half)
        var mags = [Float](repeating: 0, count: half)

        real.withUnsafeMutableBufferPointer { rBuf in
            imag.withUnsafeMutableBufferPointer { iBuf in
                var split = DSPSplitComplex(realp: rBuf.baseAddress!, imagp: iBuf.baseAddress!)
                frame.withUnsafeBufferPointer { fBuf in
                    fBuf.baseAddress!.withMemoryRebound(to: DSPComplex.self, capacity: half) { cPtr in
                        vDSP_ctoz(cPtr, 2, &split, 1, vDSP_Length(half))
                    }
                }
                vDSP_fft_zrip(setup, &split, 1, log2n, FFTDirection(FFT_FORWARD))
                vDSP_zvabs(&split, 1, &mags, 1, vDSP_Length(half))
            }
        }

        var maxMag: Float = 0
        var maxIdx: vDSP_Length = 1
        vDSP_maxvi(mags, 1, &maxMag, &maxIdx, vDSP_Length(half))
        let peakHz = Double(maxIdx) * sampleRate / Double(fftSize)
        let peakDB = 20.0 * log10(Double(max(maxMag / Float(fftSize), 1e-6)))

        // Map to 64 log-spaced bins (50 Hz - 16000 Hz)
        var col = [UInt8](repeating: 0, count: bins)
        let fMin = 50.0, fMax = min(16000.0, sampleRate * 0.45)
        for b in 0..<bins {
            let t0 = Double(b) / Double(bins)
            let t1 = Double(b + 1) / Double(bins)
            let fl = fMin * pow(fMax / fMin, t0)
            let fh = fMin * pow(fMax / fMin, t1)
            let k0 = max(1, min(half - 1, Int(fl * Double(fftSize) / sampleRate)))
            let k1 = max(k0 + 1, min(half, Int(fh * Double(fftSize) / sampleRate)))
            var binPeak: Float = 0
            for k in k0..<k1 {
                if mags[k] > binPeak { binPeak = mags[k] }
            }
            let db = 20.0 * log10(Double(max(binPeak / Float(fftSize), 1e-6)))
            let norm = max(0.0, min(1.0, (db + 85.0) / 70.0))
            col[bins - 1 - b] = UInt8(norm * 255.0)
        }

        history.append(col)
        if history.count > maxCols { history.removeFirst() }

        let w = maxCols
        let h = bins
        var rgba = [UInt8](repeating: 255, count: w * h * 4)
        let startCol = max(0, maxCols - history.count)
        for x in 0..<w {
            let srcCol = x >= startCol ? history[x - startCol] : nil
            for y in 0..<h {
                let v = srcCol?[y] ?? 0
                let (r, g, b) = heatRGB(v)
                let off = (y * w + x) * 4
                rgba[off] = r; rgba[off + 1] = g; rgba[off + 2] = b; rgba[off + 3] = 255
            }
        }

        var img: UIImage? = nil
        if let provider = CGDataProvider(data: Data(rgba) as CFData),
           let cg = CGImage(
               width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32,
               bytesPerRow: w * 4, space: CGColorSpaceCreateDeviceRGB(),
               bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
               provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent
           ) {
            img = UIImage(cgImage: cg)
        }
        return (peakHz, peakDB, img)
    }

    private func heatRGB(_ v: UInt8) -> (UInt8, UInt8, UInt8) {
        let t = Double(v) / 255.0
        if t < 0.25 {
            let k = t / 0.25
            return (UInt8(245 - k * 210), UInt8(247 - k * 190), UInt8(250 - k * 80))
        } else if t < 0.55 {
            let k = (t - 0.25) / 0.30
            return (UInt8(35 - k * 15), UInt8(57 + k * 140), UInt8(170 - k * 10))
        } else if t < 0.80 {
            let k = (t - 0.55) / 0.25
            return (UInt8(20 + k * 225), UInt8(197 - k * 50), UInt8(160 - k * 140))
        } else {
            let k = (t - 0.80) / 0.20
            return (UInt8(245), UInt8(147 - k * 120), UInt8(20 + k * 10))
        }
    }
}

private struct WaterfallSpectrogramView: View {
    @ObservedObject var plugin: WaterfallSpectrogramPlugin
    @ObservedObject var context: SharedSensorContext
    let compact: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(String(format: "%.0f Hz (%.1f dB)", plugin.peakHz, plugin.peakDB))
                        .font(.system(size: 16, weight: .bold, design: .monospaced))
                        .foregroundStyle(LabTheme.primaryText)
                    Text(plugin.statusText)
                        .font(.system(size: 11))
                        .foregroundStyle(LabTheme.secondaryText)
                }
                Spacer()
                Button(plugin.isActive ? "Stop" : "Start") { plugin.toggle(context: context) }
                    .font(.system(size: 12, weight: .bold))
                    .padding(.horizontal, 12)
                    .frame(minHeight: 38)
                    .background(plugin.isActive ? LabTheme.crimson.opacity(0.14) : LabTheme.crimson.opacity(0.10))
                    .foregroundStyle(LabTheme.crimson)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
            }

            if !compact {
                ZStack(alignment: .topLeading) {
                    if let img = plugin.spectrogramImage {
                        Image(uiImage: img)
                            .resizable()
                            .interpolation(.none)
                            .frame(height: 150)
                    } else {
                        Rectangle().fill(LabTheme.wellSurface).frame(height: 150)
                    }
                    Text("16 kHz\n\n\n50 Hz")
                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                        .foregroundStyle(LabTheme.primaryText)
                        .padding(6)
                }
                .clipShape(RoundedRectangle(cornerRadius: 10))
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(LabTheme.hairline, lineWidth: 1))
            }
        }
    }
}
