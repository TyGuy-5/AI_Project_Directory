import Foundation
import Combine
import CoreMotion
import Accelerate
import Darwin

@MainActor
final class BatchedVibrationFFTPlugin: ObservableObject {
    let id = "plugin.batchedVibFFT"
    var isRunning: Bool { isActive }

    @Published var isSupported: Bool = false
    @Published var isActive: Bool = false
    @Published var effectiveRateHz: Double = 0
    @Published var dominantHz: Double = 0
    @Published var peakAmpG: Double = 0
    @Published var rmsG: Double = 0
    @Published var peakRPM: Double = 0
    @Published var spectrumBars: [Float] = Array(repeating: 0, count: 64)
    @Published var statusText: String = "watchOS-only API — unavailable on iPhone (use 100 Hz Vib FFT)"

    private var streamTask: Task<Void, Never>? = nil
    weak var boundContext: SharedSensorContext?

    init() {
        #if os(watchOS)
        if #available(watchOS 10.0, *) {
            isSupported = CMBatchedSensorManager.isAccelerometerSupported
        }
        #else
        // Apple presents CMBatchedSensorManager as a watchOS workout-session feature
        // requiring an active HKWorkoutSession; it is not supported for standalone iPhone apps.
        isSupported = false
        #endif
    }

    func toggle(context: SharedSensorContext) {
        boundContext = context
        if isActive { pause() } else { start(context: context) }
    }

    func start(context: SharedSensorContext) {
        boundContext = context
        #if os(watchOS)
        guard #available(watchOS 10.0, *), CMBatchedSensorManager.isAccelerometerSupported else {
            statusText = "Requires Apple Watch with an active HKWorkoutSession"
            return
        }
        #else
        statusText = "Unavailable on iPhone — CMBatchedSensorManager requires Apple Watch + HKWorkoutSession. Use 100 Hz Vib FFT."
        return
        #endif
        #if os(watchOS)
        pause()
        isActive = true
        statusText = "Streaming 800 Hz hardware batches..."
        context.setPluginActive(id, isActive: true)

        streamTask = Task.detached(priority: .userInitiated) { [weak self] in
            let manager = CMBatchedSensorManager()
            let fftN = 1024
            let log2n = vDSP_Length(10)
            let half = fftN / 2
            guard let setup = vDSP_create_fftsetup(log2n, FFTRadix(kFFTRadix2)) else { return }
            defer { vDSP_destroy_fftsetup(setup) }

            var hann = [Float](repeating: 0, count: fftN)
            vDSP_hann_window(&hann, vDSP_Length(fftN), Int32(vDSP_HANN_NORM))
            // Exact coherent & Parseval normalizers for vDSP_HANN_NORM (energy-normalized, wRMS=1.0, wMean=sqrt(2/3)).
            var hannSum: Float = 0
            vDSP_sve(hann, 1, &hannSum, vDSP_Length(fftN))
            var hannSqSum: Float = 0
            vDSP_svesq(hann, 1, &hannSqSum, vDSP_Length(fftN))
            let scale = 1.0 / Swift.max(hannSum, 1e-6)

            var ringX = [Float](repeating: 0, count: fftN)
            var ringY = [Float](repeating: 0, count: fftN)
            var ringZ = [Float](repeating: 0, count: fftN)
            var ringTS = [TimeInterval](repeating: 0, count: fftN)
            var writeIdx = 0
            var filled = 0

            // Pre-allocated scratch buffers (zero heap churn per batch)
            var centered = [Float](repeating: 0, count: fftN)
            var real = [Float](repeating: 0, count: half)
            var imag = [Float](repeating: 0, count: half)
            var magSq = [Float](repeating: 0, count: half)
            var combined = [Float](repeating: 0, count: half)

            func analyzeAxis(_ ring: [Float]) {
                var linear = [Float](repeating: 0, count: fftN)
                let tail = fftN - writeIdx
                for i in 0..<tail { linear[i] = ring[writeIdx + i] }
                for i in 0..<writeIdx { linear[tail + i] = ring[i] }

                var mean: Float = 0
                vDSP_meanv(linear, 1, &mean, vDSP_Length(fftN))
                var negMean = -mean
                vDSP_vsadd(linear, 1, &negMean, &centered, 1, vDSP_Length(fftN))
                vDSP_vmul(centered, 1, hann, 1, &centered, 1, vDSP_Length(fftN))

                real.withUnsafeMutableBufferPointer { rp in
                    imag.withUnsafeMutableBufferPointer { ip in
                        var split = DSPSplitComplex(realp: rp.baseAddress!, imagp: ip.baseAddress!)
                        centered.withUnsafeBufferPointer { sp in
                            sp.baseAddress?.withMemoryRebound(to: DSPComplex.self, capacity: half) { cp in
                                vDSP_ctoz(cp, 2, &split, 1, vDSP_Length(half))
                            }
                        }
                        vDSP_fft_zrip(setup, &split, 1, log2n, FFTDirection(FFT_FORWARD))
                        vDSP_zvmags(&split, 1, &magSq, 1, vDSP_Length(half))
                    }
                }
                magSq[0] = 0
                vDSP_vadd(combined, 1, magSq, 1, &combined, 1, vDSP_Length(half))
            }

            let updates = AsyncThrowingStream<[CMAccelerometerData], Error> { continuation in
                manager.startAccelerometerUpdates { batch, error in
                    if let error {
                        continuation.finish(throwing: error)
                    } else if let batch {
                        continuation.yield(batch)
                    }
                }
                continuation.onTermination = { _ in
                    manager.stopAccelerometerUpdates()
                }
            }

            do {
                for try await batch in updates {
                    if Task.isCancelled { break }
                    for sample in batch {
                        ringX[writeIdx] = Float(sample.acceleration.x)
                        ringY[writeIdx] = Float(sample.acceleration.y)
                        ringZ[writeIdx] = Float(sample.acceleration.z)
                        ringTS[writeIdx] = sample.timestamp
                        writeIdx = (writeIdx + 1) % fftN
                        if filled < fftN { filled += 1 }
                    }
                    guard filled == fftN else { continue }

                    let oldestTS = ringTS[writeIdx]
                    let newestTS = ringTS[(writeIdx + fftN - 1) % fftN]
                    let dtSpan = Swift.max(0.1, newestTS - oldestTS)
                    let fs = Double(fftN - 1) / dtSpan

                    for k in 0..<half { combined[k] = 0 }
                    analyzeAxis(ringX)
                    analyzeAxis(ringY)
                    analyzeAxis(ringZ)

                    var bestK = 2
                    var bestPwr: Float = 0
                    var totalPwr: Double = 0
                    for k in 2..<(half - 1) {
                        totalPwr += Double(combined[k])
                        if combined[k] > bestPwr {
                            bestPwr = combined[k]
                            bestK = k
                        }
                    }

                    // Parabolic interpolation on log-power for sub-bin accuracy
                    let a = Darwin.logf(Swift.max(combined[bestK - 1], 1e-12))
                    let b = Darwin.logf(Swift.max(combined[bestK], 1e-12))
                    let c = Darwin.logf(Swift.max(combined[bestK + 1], 1e-12))
                    let denom = a - 2.0 * b + c
                    let delta = abs(denom) > 1e-6 ? Swift.max(-0.5, Swift.min(0.5, 0.5 * (a - c) / denom)) : 0
                    let domHz = (Double(bestK) + Double(delta)) * fs / Double(fftN)
                    let ampG = Double(Darwin.sqrtf(bestPwr) * scale)
                    // Exact Parseval RMS for vDSP_fft_zrip one-sided power (2x forward gain):
                    let rms = Darwin.sqrt(totalPwr / Swift.max(2.0 * Double(fftN) * Double(hannSqSum), 1e-12))

                    // Max-pool 510 bins -> 64 display bars (0 .. fs/2)
                    var bars = [Float](repeating: 0, count: 64)
                    for idx in 0..<64 {
                        let k0 = 1 + (idx * (half - 2)) / 64
                        let k1 = Swift.max(k0 + 1, 1 + ((idx + 1) * (half - 2)) / 64)
                        var pk: Float = 0
                        for k in k0..<Swift.min(k1, half) {
                            let v = Darwin.sqrtf(combined[k]) * scale
                            if v > pk { pk = v }
                        }
                        bars[idx] = Swift.min(1.0, pk * 6.0)
                    }

                    let barsSnap = bars
                    await MainActor.run { [weak self] in
                        guard let self, self.isActive else { return }
                        self.effectiveRateHz = fs
                        self.dominantHz = ampG > 0.002 ? domHz : 0
                        self.peakAmpG = ampG
                        self.rmsG = rms
                        self.peakRPM = self.dominantHz * 60.0
                        self.spectrumBars = barsSnap
                        self.statusText = String(format: "Live %.0f Hz (Nyquist %.0f Hz)", fs, fs * 0.5)
                    }
                }
            } catch {
                await MainActor.run { [weak self] in
                    guard let self else { return }
                    self.statusText = "Batched IMU error: \(error.localizedDescription)"
                    self.pause()
                }
            }
        }
        #endif
    }

    func pause() {
        streamTask?.cancel()
        streamTask = nil
        isActive = false
        statusText = "800 Hz Batched IMU Standby"
        boundContext?.setPluginActive(id, isActive: false)
    }

    func resume() {}
}
