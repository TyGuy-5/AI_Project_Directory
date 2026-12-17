import SwiftUI
import Combine
import Foundation
import CoreMotion
import Accelerate
import Darwin

@MainActor
final class VibrationFFTPlugin: InstrumentPlugin, ObservableObject {
    let id = "plugin.vibrationFFT"
    let title = "3-Axis Vibration FFT Analyzer"
    let subtitle = "100 Hz accelerometer FFT for motor, fan & bearing diagnostics (Hz / RPM)"
    let icon = "waveform.path"
    let accent = LabTheme.copper
    let category = InstrumentCategory.motionPhysics

    let infoOverview = "Samples the 3-axis accelerometer at 100 Hz (Nyquist 50 Hz / 3000 RPM) and runs a 256-point Hann-windowed vDSP FFT across X, Y, and Z axes to pinpoint dominant mechanical vibration frequencies in Hz and RPM."
    let hardwareSource = "CoreMotion CMMotionManager (100 Hz) | Accelerate vDSP 256-pt Real FFT"
    let usageTips = "Rest the iPhone firmly against a motor housing, appliance, HVAC duct, or dashboard and tap Start 100 Hz FFT."

    @Published var isActive: Bool = false
    @Published var peakFreqX: Double = 0
    @Published var peakFreqY: Double = 0
    @Published var peakFreqZ: Double = 0
    @Published var dominantHz: Double = 0
    @Published var dominantRPM: Double = 0
    @Published var peakAmplitudeG: Double = 0
    @Published var spectrumBins: [Double] = Array(repeating: 0, count: 48)
    @Published var statusText: String = "Vibration FFT Standby"

    private let motionManager = CMMotionManager()
    private let queue = OperationQueue()
    private nonisolated let dsp = VibFFTState()

    init() {
        queue.maxConcurrentOperationCount = 1
        queue.qualityOfService = .userInitiated
    }

    func toggle() {
        if isActive { pause() } else { start() }
    }

    func start() {
        guard motionManager.isAccelerometerAvailable else {
            statusText = "Accelerometer unavailable"
            return
        }
        dsp.reset()
        motionManager.accelerometerUpdateInterval = 0.01 // 100 Hz
        let state = dsp
        motionManager.startAccelerometerUpdates(to: queue) { [weak self] data, _ in
            guard let data else { return }
            if let res = state.push(x: data.acceleration.x, y: data.acceleration.y, z: data.acceleration.z) {
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    self.peakFreqX = res.fx
                    self.peakFreqY = res.fy
                    self.peakFreqZ = res.fz
                    self.dominantHz = res.domHz
                    self.dominantRPM = res.domHz * 60.0
                    self.peakAmplitudeG = res.ampG
                    self.spectrumBins = res.bins
                }
            }
        }
        isActive = true
        statusText = "Sampling 3-axis @ 100 Hz (0–50 Hz)"
    }

    func pause() {
        motionManager.stopAccelerometerUpdates()
        isActive = false
        statusText = "Vibration FFT Standby"
    }

    func resume() {}

    func makeBody(compact: Bool, context: SharedSensorContext) -> AnyView {
        AnyView(VibrationFFTView(plugin: self, compact: compact))
    }
}

private nonisolated final class VibFFTState: @unchecked Sendable {
    private let lock = NSLock()
    private let n = 256
    private let log2n = vDSP_Length(8)
    private var bufX: [Float] = []
    private var bufY: [Float] = []
    private var bufZ: [Float] = []
    private var sampleCounter = 0
    private var setup: FFTSetup?
    private var window: [Float]

    init() {
        setup = vDSP_create_fftsetup(log2n, FFTRadix(kFFTRadix2))
        window = [Float](repeating: 0, count: n)
        vDSP_hann_window(&window, vDSP_Length(n), Int32(vDSP_HANN_NORM))
    }

    deinit {
        if let setup { vDSP_destroy_fftsetup(setup) }
    }

    func reset() {
        lock.lock(); defer { lock.unlock() }
        bufX.removeAll(); bufY.removeAll(); bufZ.removeAll()
        sampleCounter = 0
    }

    func push(x: Double, y: Double, z: Double) -> (fx: Double, fy: Double, fz: Double, domHz: Double, ampG: Double, bins: [Double])? {
        lock.lock(); defer { lock.unlock() }
        bufX.append(Float(x)); bufY.append(Float(y)); bufZ.append(Float(z))
        if bufX.count > n { bufX.removeFirst() }
        if bufY.count > n { bufY.removeFirst() }
        if bufZ.count > n { bufZ.removeFirst() }
        sampleCounter += 1
        guard bufX.count == n, sampleCounter % 15 == 0 else { return nil }

        let magX = fftMags(bufX)
        let magY = fftMags(bufY)
        let magZ = fftMags(bufZ)
        let half = n / 2

        func peak(of mags: [Float]) -> (hz: Double, amp: Double) {
            var bestK = 1
            var bestV: Float = 0
            for k in 2..<half {
                if mags[k] > bestV { bestV = mags[k]; bestK = k }
            }
            return (Double(bestK) * 100.0 / Double(n), Double(bestV) / Double(n) * 2.0)
        }

        let px = peak(of: magX)
        let py = peak(of: magY)
        let pz = peak(of: magZ)

        let best = [px, py, pz].max(by: { $0.amp < $1.amp }) ?? px
        var bins = [Double](repeating: 0, count: 48)
        for i in 0..<48 {
            let k = min(half - 1, 1 + (i * (half - 2)) / 48)
            let combined = sqrt(magX[k] * magX[k] + magY[k] * magY[k] + magZ[k] * magZ[k]) / Float(n)
            bins[i] = Double(combined)
        }
        return (px.hz, py.hz, pz.hz, best.hz, best.amp, bins)
    }

    private func fftMags(_ input: [Float]) -> [Float] {
        guard let setup else { return [Float](repeating: 0, count: n / 2) }
        let mean = input.reduce(0, +) / Float(n)
        var frame = [Float](repeating: 0, count: n)
        for i in 0..<n { frame[i] = (input[i] - mean) * window[i] }

        let half = n / 2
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
        return mags
    }
}

private struct VibrationFFTView: View {
    @ObservedObject var plugin: VibrationFFTPlugin
    let compact: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(String(format: "%.1f Hz | %.0f RPM", plugin.dominantHz, plugin.dominantRPM))
                        .font(.system(size: 17, weight: .bold, design: .monospaced))
                        .foregroundStyle(LabTheme.primaryText)
                    Text(plugin.statusText)
                        .font(.system(size: 11))
                        .foregroundStyle(LabTheme.secondaryText)
                }
                Spacer()
                Button(plugin.isActive ? "Stop" : "Start FFT") { plugin.toggle() }
                    .font(.system(size: 12, weight: .bold))
                    .padding(.horizontal, 12)
                    .frame(minHeight: 38)
                    .background(plugin.isActive ? LabTheme.crimson.opacity(0.14) : LabTheme.copper.opacity(0.14))
                    .foregroundStyle(plugin.isActive ? LabTheme.crimson : LabTheme.copper)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
            }

            HStack(spacing: 10) {
                MetricCell(label: "X PEAK", value: String(format: "%.1f Hz", plugin.peakFreqX))
                MetricCell(label: "Y PEAK", value: String(format: "%.1f Hz", plugin.peakFreqY))
                MetricCell(label: "Z PEAK", value: String(format: "%.1f Hz", plugin.peakFreqZ))
            }

            if !compact {
                SparklineChartView(values: plugin.spectrumBins, color: LabTheme.copper, title: "3-AXIS VIBRATION SPECTRUM (0–50 Hz)", unit: "g")
            }
        }
    }
}
