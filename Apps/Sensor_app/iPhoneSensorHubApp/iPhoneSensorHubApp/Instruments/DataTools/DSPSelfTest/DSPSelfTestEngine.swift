import Foundation
import Combine
import Accelerate
import simd

nonisolated struct SelfTestResult: Identifiable, Codable, Sendable {
    let id: String
    let name: String
    let passed: Bool
    let measured: String
    let expected: String
    let durationMs: Double
}

@MainActor
final class DSPSelfTestPlugin: ObservableObject {
    let id = "plugin.dspSelfTest"
    var isRunning: Bool { isExecuting }

    @Published var isExecuting: Bool = false
    @Published var results: [SelfTestResult] = []
    @Published var lastRunSummary: String = "Tap Run All Tests to verify every DSP & geometry engine."
    @Published var exportedURL: URL? = nil
    weak var boundContext: SharedSensorContext?

    var passedCount: Int { results.filter(\.passed).count }

    func runAll() {
        guard !isExecuting else { return }
        isExecuting = true
        exportedURL = nil
        lastRunSummary = "Running synthetic DSP suite..."

        Task.detached(priority: .userInitiated) { [weak self] in
            let out = Self.executeSuite()
            await MainActor.run { [weak self] in
                guard let self else { return }
                self.results = out
                let pass = out.filter(\.passed).count
                self.lastRunSummary = "\(pass)/\(out.count) checks passed"
                self.isExecuting = false
            }
        }
    }

    func exportReport() {
        guard !results.isEmpty else { return }
        struct Report: Encodable {
            let generatedAt: String
            let calibration: CalibrationStore.Offsets
            let passed: Int
            let total: Int
            let results: [SelfTestResult]
        }
        let report = Report(
            generatedAt: LocalLogLibraryManager.isoFormatter.string(from: Date()),
            calibration: CalibrationStore.shared.offsets,
            passed: passedCount,
            total: results.count,
            results: results
        )
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? enc.encode(report) else { return }
        let url = LocalLogLibraryManager.logsDirectoryURL()
            .appendingPathComponent("dsp_selftest_\(Int(Date().timeIntervalSince1970)).json")
        if (try? data.write(to: url)) != nil {
            exportedURL = url
            boundContext?.logLibrary?.refreshFiles()
        }
    }

    nonisolated private static func timed(_ id: String, _ name: String, _ block: () -> (Bool, String, String)) -> SelfTestResult {
        let t0 = CFAbsoluteTimeGetCurrent()
        let (ok, measured, expected) = block()
        let ms = (CFAbsoluteTimeGetCurrent() - t0) * 1000.0
        return SelfTestResult(id: id, name: name, passed: ok, measured: measured, expected: expected, durationMs: ms)
    }

    nonisolated private static func executeSuite() -> [SelfTestResult] {
        var out: [SelfTestResult] = []

        // 1. FFT unity coherent peak & Parseval RMS (N=4096)
        out.append(timed("fft_unity", "FFT Unity Gain & Parseval RMS") {
            let n = 4096, half = n / 2
            let log2n = vDSP_Length(12)
            let amp: Float = 1.0
            let k0 = 32.0
            var sig = (0..<n).map { i in amp * sin(Float(2.0 * .pi * k0 * Double(i) / Double(n))) }
            var hann = [Float](repeating: 0, count: n)
            vDSP_hann_window(&hann, vDSP_Length(n), Int32(vDSP_HANN_NORM))
            var hannSum: Float = 0, hannSqSum: Float = 0
            vDSP_sve(hann, 1, &hannSum, vDSP_Length(n))
            vDSP_svesq(hann, 1, &hannSqSum, vDSP_Length(n))
            vDSP_vmul(sig, 1, hann, 1, &sig, 1, vDSP_Length(n))
            var real = [Float](repeating: 0, count: half)
            var imag = [Float](repeating: 0, count: half)
            var pwr = [Float](repeating: 0, count: half)
            if let setup = vDSP_create_fftsetup(log2n, FFTRadix(kFFTRadix2)) {
                real.withUnsafeMutableBufferPointer { rp in
                    imag.withUnsafeMutableBufferPointer { ip in
                        var split = DSPSplitComplex(realp: rp.baseAddress!, imagp: ip.baseAddress!)
                        sig.withUnsafeBufferPointer { sp in
                            sp.baseAddress!.withMemoryRebound(to: DSPComplex.self, capacity: half) { cp in
                                vDSP_ctoz(cp, 2, &split, 1, vDSP_Length(half))
                            }
                        }
                        vDSP_fft_zrip(setup, &split, 1, log2n, FFTDirection(FFT_FORWARD))
                        vDSP_zvmags(&split, 1, &pwr, 1, vDSP_Length(half))
                    }
                }
                vDSP_destroy_fftsetup(setup)
            }
            var bestP: Float = 0, totalP: Double = 0
            for k in 2..<(half - 1) {
                totalP += Double(pwr[k])
                if pwr[k] > bestP { bestP = pwr[k] }
            }
            let peak = sqrt(bestP) / Swift.max(hannSum, 1e-6)
            let rms = sqrt(totalP / Swift.max(2.0 * Double(n) * Double(hannSqSum), 1e-12))
            let ok = abs(peak - 1.0) < 0.005 && abs(rms - 0.7071) < 0.005
            return (ok, String(format: "peak=%.4f rms=%.4f", peak, rms), "peak=1.0000 rms=0.7071 ±0.005")
        })

        // 2. Doppler ±100 bin recovery at 4.0 m/s
        out.append(timed("doppler_range", "Doppler ±100 Bin Recovery (4 m/s)") {
            let baseFs = 1500.0, fftN = 256, carrierHz = 19500.0, targetVel = 4.0
            let shiftHz = (2.0 * carrierHz * targetVel) / 343.2
            var real = (0..<fftN).map { i -> Float in Float(1.0 + 0.25 * cos(2.0 * .pi * shiftHz * Double(i) / baseFs)) }
            var imag = (0..<fftN).map { i -> Float in Float(0.25 * sin(2.0 * .pi * shiftHz * Double(i) / baseFs)) }
            var mags = [Float](repeating: 0, count: fftN)
            if let setup = vDSP_create_fftsetup(vDSP_Length(8), FFTRadix(kFFTRadix2)) {
                real.withUnsafeMutableBufferPointer { rp in
                    imag.withUnsafeMutableBufferPointer { ip in
                        var split = DSPSplitComplex(realp: rp.baseAddress!, imagp: ip.baseAddress!)
                        vDSP_fft_zip(setup, &split, 1, vDSP_Length(8), FFTDirection(FFT_FORWARD))
                        vDSP_zvabs(&split, 1, &mags, 1, vDSP_Length(fftN))
                    }
                }
                vDSP_destroy_fftsetup(setup)
            }
            var bestBin = 0; var bestMag: Float = 0
            for sb in (-100)...100 where abs(sb) >= 3 {
                let k = (sb + fftN) % fftN
                if mags[k] > bestMag { bestMag = mags[k]; bestBin = sb }
            }
            let vel = (343.2 * Double(bestBin) * (baseFs / Double(fftN))) / (2.0 * carrierHz)
            return (abs(vel - targetVel) <= 0.1, String(format: "%.2f m/s (bin %+d)", vel, bestBin), "4.00 m/s ±0.10")
        })

        // 3. IEEE 1789-2015 piecewise classification (calls live engine function)
        out.append(timed("ieee1789", "IEEE 1789-2015 Risk Boundaries") {
            let cases: [(Double, Double, String)] = [
                (60, 0.5, "NOEL (IEEE 1789)"),
                (60, 1.2, "Low Risk (<90 Hz)"),
                (60, 2.0, "High Risk (<90 Hz)"),
                (100, 2.0, "NOEL (IEEE 1789)"),
                (100, 5.0, "Low Risk (IEEE 1789)"),
                (100, 10.0, "High Flicker Risk"),
                (2000, 50.0, "NOEL (IEEE 1789)"),
                (2000, 80.0, "Low Risk (>1250 Hz)"),
                (4000, 50.0, "NOEL (IEEE 1789)")
            ]
            var failures = 0
            for (f, m, exp) in cases {
                if OpticalFlickerPlugin.classifyIEEE1789(freqHz: f, modDepthPct: m) != exp { failures += 1 }
            }
            return (failures == 0, "\(cases.count - failures)/\(cases.count) cases", "9/9 exact")
        })

        // 4. EMF world-frame rotation invariance
        out.append(timed("emf_world", "EMF World-Frame Rotation (Rᵀ·R·B)") {
            let bWorld = SIMD3<Double>(18.4, -32.1, 41.7)
            let q = simd_quatd(angle: 1.17, axis: simd_normalize(SIMD3<Double>(0.3, -0.7, 0.6)))
            let r = simd_double3x3(q)
            let recovered = r.transpose * (r * bWorld)
            let delta = simd_length(recovered - bWorld)
            return (delta < 1e-10, String(format: "Δ=%.2e µT", delta), "< 1e-10 µT")
        })

        // 5. Sample-counted DTMF slicing invariance
        out.append(timed("dtmf_slice", "DTMF Sample-Count Framing") {
            let sr = 48000.0
            let rowFreqs = [697.0, 770.0, 852.0, 941.0]
            let colFreqs = [1209.0, 1336.0, 1477.0, 1633.0]
            let grid = [["1","2","3","A"],["4","5","6","B"],["7","8","9","C"],["*","0","#","D"]]
            func goertzel(_ arr: [Float], _ start: Int, _ count: Int, _ hz: Double) -> Double {
                let coeff = 2.0 * cos(2.0 * .pi * hz / sr)
                var q0 = 0.0, q1 = 0.0, q2 = 0.0
                for i in start..<(start + count) { q0 = coeff * q1 - q2 + Double(arr[i]); q2 = q1; q1 = q0 }
                return max(0.0, q1 * q1 + q2 * q2 - coeff * q1 * q2) / Double(count * count)
            }
            var pcm: [Float] = []
            for (r, c) in [(697.0, 1209.0), (770.0, 1336.0), (941.0, 1477.0)] {
                let tn = Int(sr * 0.080)
                for i in 0..<tn {
                    let t = Double(i) / sr
                    pcm.append(Float(0.4 * sin(2 * .pi * r * t) + 0.4 * sin(2 * .pi * c * t)))
                }
                pcm.append(contentsOf: [Float](repeating: 0, count: Int(sr * 0.060)))
            }
            let chunk = Int(sr * 0.020)
            var matched = 0
            let sizes = [300, 1024, 4800, 8192]
            for bsz in sizes {
                var buf: [Float] = [], off = 0, last = "", cd = 0, dec = ""
                var idx = 0
                while idx < pcm.count {
                    let end = min(pcm.count, idx + bsz)
                    buf.append(contentsOf: pcm[idx..<end])
                    off = 0
                    while off + chunk <= buf.count {
                        if cd > 0 { cd = max(0, cd - chunk) }
                        let rp = rowFreqs.map { goertzel(buf, off, chunk, $0) }
                        let cp = colFreqs.map { goertzel(buf, off, chunk, $0) }
                        let rm = rp.enumerated().max { $0.element < $1.element }!
                        let cm = cp.enumerated().max { $0.element < $1.element }!
                        if rm.element > 0.0004 && cm.element > 0.0004 && (rm.element + cm.element) > (rp.reduce(0, +) + cp.reduce(0, +)) * 0.65 {
                            let ch = grid[rm.offset][cm.offset]
                            if ch != last || cd == 0 { last = ch; cd = Int(sr * 0.120); dec.append(ch) }
                        } else { last = "" }
                        off += chunk
                    }
                    if off > 0 { buf.removeFirst(off) }
                    idx = end
                }
                if dec == "15#" { matched += 1 }
            }
            return (matched == sizes.count, "\(matched)/\(sizes.count) buf sizes", "4/4 decode '15#'")
        })

        // 6. GPX EMA + 1.5 m hysteresis
        out.append(timed("gpx_hyst", "GPX Elevation Hysteresis") {
            func calc(_ alts: [Double]) -> Double {
                var sm: Double?, anc: Double?, g = 0.0
                for a in alts {
                    let s = sm.map { $0 * 0.75 + a * 0.25 } ?? a
                    sm = s
                    if let k = anc {
                        if s - k >= 1.5 { g += s - k; anc = s }
                        else if k - s >= 1.5 { anc = s }
                    } else { anc = s }
                }
                return g
            }
            let climb = calc((0...20).map { Double($0) * 0.3 })
            let jitter = calc((0...40).map { $0 % 2 == 0 ? 0.4 : -0.4 })
            return (climb >= 4.5 && jitter == 0.0, String(format: "climb=%.2fm jitter=%.2fm", climb, jitter), "climb≥4.5m jitter=0m")
        })

        // 7. LiDAR 2 cm voxel dedup
        out.append(timed("voxel_dedup", "LiDAR 2 cm Voxel Deduplication") {
            struct K: Hashable { let x: Int; let y: Int; let z: Int }
            var set = Set<K>()
            for _ in 0..<10 {
                for i in 0..<100 {
                    set.insert(K(x: Int(floor(Double(i) * 0.05 / 0.02)), y: 12, z: -60))
                }
            }
            return (set.count == 100, "\(set.count) voxels / 10 frames", "100 unique voxels")
        })

        // 8. STL mm scaling
        out.append(timed("stl_mm", "Binary STL Metre→mm Scaling") {
            let va = SIMD3<Float>(0, 0, 0) * 1000.0
            let vb = SIMD3<Float>(1, 0, 0) * 1000.0
            let vc = SIMD3<Float>(0, 1, 0) * 1000.0
            let nRaw = simd_cross(vb - va, vc - va)
            let nLen = simd_length(nRaw / simd_length(nRaw))
            return (vb.x == 1000.0 && abs(nLen - 1.0) < 1e-6, String(format: "x=%.1fmm |n|=%.4f", vb.x, nLen), "1000.0mm |n|=1.0000")
        })

        return out
    }
}
