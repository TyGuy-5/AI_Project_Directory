import Foundation
import Combine
import Accelerate
import QuartzCore
import Darwin

private final class VibFFTBuffer: @unchecked Sendable {
    private nonisolated let lock = NSLock()
    private let n = 256
    private let log2n = vDSP_Length(8)
    private nonisolated(unsafe) var xs: [Float] = []
    private nonisolated(unsafe) var ys: [Float] = []
    private nonisolated(unsafe) var zs: [Float] = []
    private nonisolated(unsafe) var timestamps: [TimeInterval] = []
    private nonisolated(unsafe) var lastCompute: CFTimeInterval = 0
    private nonisolated(unsafe) let fftSetup: FFTSetup?
    private nonisolated let hann: [Float]
    private nonisolated let hannSum: Float

    nonisolated init() {
        fftSetup = vDSP_create_fftsetup(vDSP_Length(8), FFTRadix(kFFTRadix2))
        var w = [Float](repeating: 0, count: 256)
        vDSP_hann_window(&w, vDSP_Length(256), Int32(vDSP_HANN_NORM))
        var s: Float = 0
        vDSP_sve(w, 1, &s, vDSP_Length(256))
        hannSum = s
        hann = w
    }

    deinit {
        if let fftSetup { vDSP_destroy_fftsetup(fftSetup) }
    }

    nonisolated func reset() {
        lock.lock()
        xs.removeAll(); ys.removeAll(); zs.removeAll(); timestamps.removeAll()
        lastCompute = 0
        lock.unlock()
    }

    nonisolated func ingest(x: Double, y: Double, z: Double, ts: TimeInterval) -> (progress: Double, result: (px: Double, py: Double, pz: Double, dom: Double, amp: Double, bins: [Float])?) {
        lock.lock()
        xs.append(Float(x)); ys.append(Float(y)); zs.append(Float(z)); timestamps.append(ts)
        if xs.count > n { xs.removeFirst(); ys.removeFirst(); zs.removeFirst(); timestamps.removeFirst() }
        let count = xs.count
        let now = CACurrentMediaTime()
        guard count == n, now - lastCompute >= 0.16 else {
            lock.unlock()
            return (Double(count) / Double(n), nil)
        }
        lastCompute = now
        let xBuf = xs, yBuf = ys, zBuf = zs
        let span = Swift.max(0.5, timestamps.last! - timestamps.first!)
        let actualFs = Double(n - 1) / span
        lock.unlock()

        func axisSpectrum(_ arr: [Float]) -> (peakHz: Double, peakG: Double, mags: [Float]) {
            var mean: Float = 0
            vDSP_meanv(arr, 1, &mean, vDSP_Length(n))
            var centered = [Float](repeating: 0, count: n)
            var negMean = -mean
            vDSP_vsadd(arr, 1, &negMean, &centered, 1, vDSP_Length(n))
            vDSP_vmul(centered, 1, hann, 1, &centered, 1, vDSP_Length(n))

            let half = n / 2
            var real = [Float](repeating: 0, count: half)
            var imag = [Float](repeating: 0, count: half)
            var mags = [Float](repeating: 0, count: half)
            if let fftSetup {
                real.withUnsafeMutableBufferPointer { rp in
                    imag.withUnsafeMutableBufferPointer { ip in
                        var split = DSPSplitComplex(realp: rp.baseAddress!, imagp: ip.baseAddress!)
                        centered.withUnsafeBufferPointer { sp in
                            sp.baseAddress?.withMemoryRebound(to: DSPComplex.self, capacity: half) { cp in
                                vDSP_ctoz(cp, 2, &split, 1, vDSP_Length(half))
                            }
                        }
                        vDSP_fft_zrip(fftSetup, &split, 1, log2n, FFTDirection(FFT_FORWARD))
                        vDSP_zvabs(&split, 1, &mags, 1, vDSP_Length(half))
                    }
                }
            }
            // Exact unity coherent peak scale (1 / sum(w)) for vDSP_fft_zrip + vDSP_HANN_NORM
            // (vDSP_HANN_NORM is energy-normalized with wMean = sqrt(2/3), NOT 0.5).
            let scale = 1.0 / Swift.max(hannSum, 1e-6)
            var s = scale
            vDSP_vsmul(mags, 1, &s, &mags, 1, vDSP_Length(half))
            mags[0] = 0

            var bestK = 1
            var bestV: Float = 0
            for k in 1..<half where mags[k] > bestV {
                bestV = mags[k]; bestK = k
            }
            let freq = bestV > 0.002 ? Double(bestK) * actualFs / Double(n) : 0.0
            return (freq, Double(bestV), mags)
        }

        let rx = axisSpectrum(xBuf)
        let ry = axisSpectrum(yBuf)
        let rz = axisSpectrum(zBuf)
        let domPair = [(rx.peakHz, rx.peakG), (ry.peakHz, ry.peakG), (rz.peakHz, rz.peakG)].max(by: { $0.1 < $1.1 }) ?? (0, 0)

        // Max-pool all 126 bins into 48 display bars so narrowband peaks are never skipped.
        let half = n / 2
        let bars = 48
        var outBins = [Float](repeating: 0, count: bars)
        for b in 0..<bars {
            let k0 = 1 + (b * (half - 2)) / bars
            let k1 = Swift.max(k0 + 1, 1 + ((b + 1) * (half - 2)) / bars)
            var peakVal: Float = 0
            for k in k0..<Swift.min(k1, half) {
                let m = Swift.max(rx.mags[k], Swift.max(ry.mags[k], rz.mags[k]))
                if m > peakVal { peakVal = m }
            }
            outBins[b] = Swift.min(1.0, peakVal * 4.0)
        }
        return (1.0, (rx.peakHz, ry.peakHz, rz.peakHz, domPair.0, domPair.1, outBins))
    }
}

@MainActor
final class VibrationFFTEngine: ObservableObject {
    @Published var isVibFFTActive: Bool = false
    @Published var vibBufferProgress: Double = 0
    @Published var vibPeakXHz: Double = 0
    @Published var vibPeakYHz: Double = 0
    @Published var vibPeakZHz: Double = 0
    @Published var vibDominantHz: Double = 0
    @Published var vibPeakAmplitudeG: Double = 0
    @Published var vibSpectrumBins: [Float] = Array(repeating: 0, count: 48)
    private nonisolated let vibBuffer = VibFFTBuffer()
    weak var sharedContext: SharedSensorContext?

    func toggleVibFFT() {
        if isVibFFTActive { stopVibFFT() } else { startVibFFT() }
    }

    func startVibFFT() {
        guard let motion = sharedContext?.motion else { return }
        if !motion.isActive { motion.start() }
        vibBuffer.reset()
        vibBufferProgress = 0
        isVibFFTActive = true
        motion.requestRate(100.0, ownerID: "instrument.vibFFT")
        motion.subscribeRawAccel(ownerID: "instrument.vibFFT") { [weak self] ax, ay, az, ts in
            guard let self else { return }
            let out = self.vibBuffer.ingest(x: ax, y: ay, z: az, ts: ts)
            Task { @MainActor [weak self] in
                guard let self, self.isVibFFTActive else { return }
                self.vibBufferProgress = out.progress
                if let r = out.result {
                    self.vibPeakXHz = r.px
                    self.vibPeakYHz = r.py
                    self.vibPeakZHz = r.pz
                    self.vibDominantHz = r.dom
                    self.vibPeakAmplitudeG = r.amp
                    self.vibSpectrumBins = r.bins
                }
            }
        }
    }

    func stopVibFFT() {
        isVibFFTActive = false
        sharedContext?.motion?.unsubscribeRawAccel(ownerID: "instrument.vibFFT")
        sharedContext?.motion?.releaseRate(ownerID: "instrument.vibFFT")
    }
}
