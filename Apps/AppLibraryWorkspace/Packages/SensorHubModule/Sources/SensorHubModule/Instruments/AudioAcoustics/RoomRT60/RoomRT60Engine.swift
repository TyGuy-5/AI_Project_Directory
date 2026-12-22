import Combine
import Foundation
@preconcurrency import AVFoundation
import Accelerate
import Darwin

@MainActor
final class RoomRT60Plugin: ObservableObject {
    let id = "plugin.roomRT60"

    var isRunning: Bool { isListening }

    @Published var isListening: Bool = false
    @Published var rt60Seconds: Double? = nil
    @Published var edtSeconds: Double? = nil
    @Published var peakImpulseDB: Double = -60
    @Published var schroederCurveDB: [Double] = Array(repeating: -60, count: 60)
    @Published var bodeResponseDB: [Double] = Array(repeating: 0, count: 32)
    @Published var statusText: String = "RT60 Standby"

    private var engine: AVAudioEngine?
    private nonisolated let captureState = RT60CaptureState()
    private var runGeneration: Int = 0
    private var isWantingActive: Bool = false
    weak var boundContext: SharedSensorContext?

    func armClapTrigger(context: SharedSensorContext) {
        if isListening { pause(); return }
        beginPermissionFlow(context: context, emitPulse: false)
    }

    func fireChirpMeasurement(context: SharedSensorContext) {
        beginPermissionFlow(context: context, emitPulse: true)
    }

    private func beginPermissionFlow(context: SharedSensorContext, emitPulse: Bool) {
        boundContext = context
        pause()
        runGeneration &+= 1
        let gen = runGeneration
        isWantingActive = true
        context.acquireResources([.audioPlayAndRecord], ownerID: id, label: "Room RT60") { [weak self] in
            self?.pause()
        }
        AVAudioApplication.requestRecordPermission { granted in
            Task { @MainActor [weak self] in
                guard let self, self.runGeneration == gen, self.isWantingActive else { return }
                if granted {
                    self.startCapture(emitPulse: emitPulse, generation: gen)
                } else {
                    self.statusText = "Microphone permission denied"
                    self.isWantingActive = false
                    self.boundContext?.releaseResources(ownerID: self.id)
                }
            }
        }
    }

    private func startCapture(emitPulse: Bool, generation gen: Int) {
        do {
            try SharedAudioSessionHelper.configure(
                category: .playAndRecord,
                mode: .measurement,
                options: [.defaultToSpeaker]
            )
            let eng = AVAudioEngine()
            let input = eng.inputNode
            let format = input.outputFormat(forBus: 0)
            guard format.sampleRate > 0, format.channelCount > 0 else {
                statusText = "Audio input unavailable"
                pause()
                return
            }
            let sr = format.sampleRate
            let state = captureState

            var inverseFilter: [Float]? = nil
            if emitPulse, let outFmt = AVAudioFormat(standardFormatWithSampleRate: sr, channels: 1) {
                let (sweep, inv) = Self.makeFarinaLogSweep(sampleRate: sr, durationSec: 0.35, f0: 200.0, f1: min(4000.0, sr * 0.42))
                inverseFilter = inv
                let playerBox = PulseCursorBox(samples: sweep)
                let src = AVAudioSourceNode(format: outFmt) { _, _, frameCount, ablPtr -> OSStatus in
                    let abl = UnsafeMutableAudioBufferListPointer(ablPtr)
                    guard let ptr = abl[0].mData?.assumingMemoryBound(to: Float.self) else { return noErr }
                    playerBox.fill(ptr: ptr, count: Int(frameCount))
                    return noErr
                }
                eng.attach(src)
                eng.connect(src, to: eng.mainMixerNode, format: outFmt)
            }

            state.arm(sampleRate: sr, inverseFilter: inverseFilter)

            input.installTap(onBus: 0, bufferSize: 2048, format: format) { [weak self] buffer, _ in
                guard let ch = buffer.floatChannelData?[0] else { return }
                let n = Int(buffer.frameLength)
                if let res = state.feed(samples: ch, count: n) {
                    Task { @MainActor [weak self] in
                        guard let self, self.runGeneration == gen, self.isListening else { return }
                        self.rt60Seconds = res.rt60
                        self.edtSeconds = res.edt
                        self.peakImpulseDB = res.peakDB
                        self.schroederCurveDB = res.curve
                        self.bodeResponseDB = res.bodeDB
                        let tag = emitPulse ? "Deconvolved RT60" : "Clap RT60"
                        let msg = String(format: "%@: %.2f s (EDT %.2f s)", tag, res.rt60, res.edt)
                        self.pause()
                        self.statusText = msg
                    }
                }
            }

            try eng.start()
            engine = eng
            isListening = true
            boundContext?.setPluginActive(id, isActive: true)
            statusText = emitPulse ? "Emitting 350ms Farina log sweep..." : "Armed — clap sharply in the room"
        } catch {
            statusText = "RT60 Error: \(error.localizedDescription)"
            pause()
        }
    }

    /// Generates an analytical Farina log-sine sweep with 5% Tukey edge tapers
    /// and its exact -6 dB/octave time-reversed inverse deconvolution filter.
    nonisolated private static func makeFarinaLogSweep(
        sampleRate: Double,
        durationSec: Double,
        f0: Double,
        f1: Double
    ) -> (sweep: [Float], inverse: [Float]) {
        let len = max(1024, Int(sampleRate * durationSec))
        let lnRatio = log(f1 / f0)
        let k = (2.0 * Double.pi * f0 * durationSec) / lnRatio
        let taperSamples = max(16, Int(Double(len) * 0.05))

        var sweep = [Float](repeating: 0, count: len)
        for i in 0..<len {
            let u = Double(i) / Double(len - 1)
            let phase = k * (exp(u * lnRatio) - 1.0)
            var env = 1.0
            if i < taperSamples {
                env = 0.5 * (1.0 - cos(Double.pi * Double(i) / Double(taperSamples)))
            } else if i >= len - taperSamples {
                let rem = len - 1 - i
                env = 0.5 * (1.0 - cos(Double.pi * Double(rem) / Double(taperSamples)))
            }
            sweep[i] = Float(sin(phase) * env * 0.50)
        }

        // Farina inverse filter: reverse in time and weight by exp(-u * ln(f1/f0))
        // so |S(f) * K(f)| = const across all frequencies.
        var inv = [Float](repeating: 0, count: len)
        var energy: Float = 0
        for i in 0..<len {
            let u = Double(i) / Double(len - 1)
            let weight = Float(exp(-u * lnRatio))
            let val = sweep[len - 1 - i] * weight
            inv[i] = val
            energy += val * val
        }
        let norm = 1.0 / max(sqrtf(energy), 1e-6)
        var s = norm
        vDSP_vsmul(inv, 1, &s, &inv, 1, vDSP_Length(len))
        return (sweep, inv)
    }

    func pause() {
        runGeneration &+= 1
        isWantingActive = false
        engine?.inputNode.removeTap(onBus: 0)
        engine?.stop()
        engine = nil
        isListening = false
        if statusText.contains("Armed") || statusText.contains("Emitting") {
            statusText = "RT60 Standby"
        }
        boundContext?.setPluginActive(id, isActive: false)
        boundContext?.releaseResources(ownerID: id)
    }

    func resume() {}
}

private nonisolated final class PulseCursorBox: @unchecked Sendable {
    private let samples: [Float]
    private var cursor: Int = 0
    init(samples: [Float]) { self.samples = samples }
    func fill(ptr: UnsafeMutablePointer<Float>, count: Int) {
        for i in 0..<count {
            if cursor < samples.count {
                ptr[i] = samples[cursor]; cursor += 1
            } else {
                ptr[i] = 0
            }
        }
    }
}

private nonisolated final class RT60CaptureState: @unchecked Sendable {
    private let lock = NSLock()
    private var sampleRate: Double = 48000
    private var inverseFilter: [Float]? = nil
    private var triggered: Bool = false
    private var preRing: [Float] = []
    private var preWriteIdx: Int = 0
    private var preFilled: Int = 0
    private var buffer: [Float] = []
    private var targetSamples: Int = 86400

    func arm(sampleRate: Double, inverseFilter: [Float]?) {
        lock.lock(); defer { lock.unlock() }
        self.sampleRate = sampleRate
        self.inverseFilter = inverseFilter
        self.triggered = false
        let preLen = max(256, Int(sampleRate * 0.025)) // 25 ms pre-trigger preserves sweep onset
        self.preRing = [Float](repeating: 0, count: preLen)
        self.preWriteIdx = 0
        self.preFilled = 0
        let tailSamples = Int(sampleRate * 1.65)
        self.targetSamples = (inverseFilter?.count ?? 0) + tailSamples + (inverseFilter != nil ? preLen : 0)
        self.buffer.removeAll(keepingCapacity: true)
        self.buffer.reserveCapacity(self.targetSamples + 4096)
    }

    func feed(samples: UnsafePointer<Float>, count: Int) -> (rt60: Double, edt: Double, peakDB: Double, curve: [Double], bodeDB: [Double])? {
        lock.lock(); defer { lock.unlock() }
        if !triggered {
            var peak: Float = 0
            var peakIdx = 0
            for i in 0..<count {
                let a = abs(samples[i])
                if a > peak { peak = a; peakIdx = i }
            }
            let threshold: Float = inverseFilter != nil ? 0.04 : 0.10
            if peak > threshold {
                triggered = true
                if inverseFilter != nil {
                    // Prepend 25 ms pre-trigger ring + samples before peakIdx so full log sweep is intact
                    let preLen = preRing.count
                    if preFilled == preLen {
                        buffer.append(contentsOf: preRing[preWriteIdx..<preLen])
                        buffer.append(contentsOf: preRing[0..<preWriteIdx])
                    } else if preFilled > 0 {
                        buffer.append(contentsOf: preRing[0..<preFilled])
                    }
                    for i in 0..<count { buffer.append(samples[i]) }
                } else {
                    for i in peakIdx..<count { buffer.append(samples[i]) }
                }
            } else if inverseFilter != nil && !preRing.isEmpty {
                let preLen = preRing.count
                for i in 0..<count {
                    preRing[preWriteIdx] = samples[i]
                    preWriteIdx = (preWriteIdx + 1) % preLen
                    if preFilled < preLen { preFilled += 1 }
                }
            }
            return nil
        }

        for i in 0..<count { buffer.append(samples[i]) }
        guard buffer.count >= targetSamples else { return nil }
        return computeRT60()
    }

    private func computeRT60() -> (rt60: Double, edt: Double, peakDB: Double, curve: [Double], bodeDB: [Double]) {
        let rawCount = min(buffer.count, targetSamples)
        var rawPeak: Float = 1e-6
        for i in 0..<rawCount {
            let a = abs(buffer[i])
            if a > rawPeak { rawPeak = a }
        }
        let peakDB = 20.0 * log10(Double(rawPeak))

        let impulse: [Float]
        if let inv = inverseFilter {
            let fullIR = fftLinearConvolve(signal: Array(buffer.prefix(rawCount)), kernel: inv)
            // Harmonic distortion artifacts appear BEFORE the linear peak; search up to sweep end + 200 ms.
            let searchLimit = min(fullIR.count, inv.count + Int(sampleRate * 0.25))
            var bestIdx = 0
            var bestMag: Float = 0
            for i in 0..<searchLimit {
                let m = abs(fullIR[i])
                if m > bestMag { bestMag = m; bestIdx = i }
            }
            let tailLen = min(fullIR.count - bestIdx, Int(sampleRate * 1.50))
            impulse = Array(fullIR[bestIdx..<(bestIdx + max(1, tailLen))])
        } else {
            impulse = Array(buffer.prefix(rawCount))
        }

        let n = impulse.count
        var sq = [Double](repeating: 0, count: n)
        for i in 0..<n {
            let s = Double(impulse[i])
            sq[i] = s * s
        }

        // Subtract tail noise floor estimated from final 10% so ambient HVAC does not flatten decay
        let tailStart = Int(Double(n) * 0.90)
        var noiseSum = 0.0
        for i in tailStart..<n { noiseSum += sq[i] }
        let noiseFloor = noiseSum / Double(max(1, n - tailStart))
        for i in 0..<n { sq[i] = max(0.0, sq[i] - noiseFloor) }

        var schroeder = [Double](repeating: 0, count: n)
        var running = 0.0
        for i in stride(from: n - 1, through: 0, by: -1) {
            running += sq[i]
            schroeder[i] = running
        }
        let totalEnergy = max(schroeder.first ?? 1e-12, 1e-12)
        var dbCurve = [Double](repeating: 0, count: n)
        for i in 0..<n {
            dbCurve[i] = 10.0 * log10(max(schroeder[i] / totalEnergy, 1e-8))
        }

        func regressDecayTime(fromDB high: Double, toDB low: Double) -> Double? {
            var sx = 0.0, sy = 0.0, sxx = 0.0, sxy = 0.0, count = 0.0
            for i in 0..<n {
                let d = dbCurve[i]
                if d <= high && d >= low {
                    let t = Double(i) / sampleRate
                    sx += t; sy += d; sxx += t * t; sxy += t * d; count += 1.0
                }
            }
            guard count >= 10 else { return nil }
            let denom = count * sxx - sx * sx
            guard abs(denom) > 1e-12 else { return nil }
            let slope = (count * sxy - sx * sy) / denom
            guard slope < -1.0 else { return nil }
            return -60.0 / slope
        }

        let edt = max(0.05, min(8.0, regressDecayTime(fromDB: 0.0, toDB: -10.0) ?? 0.25))
        let rt60 = max(0.08, min(8.0, regressDecayTime(fromDB: -5.0, toDB: -25.0) ?? edt))

        var downsampled: [Double] = []
        let step = max(1, n / 60)
        for i in stride(from: 0, to: n, by: step) {
            downsampled.append(dbCurve[i])
            if downsampled.count >= 60 { break }
        }
        let bode = computeBodeResponse(impulse: impulse, sampleRate: sampleRate)
        return (rt60, edt, peakDB, downsampled, bode)
    }

    private func computeBodeResponse(impulse: [Float], sampleRate: Double) -> [Double] {
        let fftN = 4096
        let log2n = vDSP_Length(12)
        let half = fftN / 2
        let winLen = min(impulse.count, fftN)
        guard winLen >= 64, let setup = vDSP_create_fftsetup(log2n, FFTRadix(kFFTRadix2)) else {
            return Array(repeating: 0, count: 32)
        }
        defer { vDSP_destroy_fftsetup(setup) }

        var padded = [Float](repeating: 0, count: fftN)
        var hann = [Float](repeating: 0, count: winLen)
        vDSP_hann_window(&hann, vDSP_Length(winLen), Int32(vDSP_HANN_NORM))
        for i in 0..<winLen { padded[i] = impulse[i] * hann[i] }

        var real = [Float](repeating: 0, count: half)
        var imag = [Float](repeating: 0, count: half)
        var magSq = [Float](repeating: 0, count: half)
        real.withUnsafeMutableBufferPointer { rp in
            imag.withUnsafeMutableBufferPointer { ip in
                var split = DSPSplitComplex(realp: rp.baseAddress!, imagp: ip.baseAddress!)
                padded.withUnsafeBufferPointer { sp in
                    sp.baseAddress?.withMemoryRebound(to: DSPComplex.self, capacity: half) { cp in
                        vDSP_ctoz(cp, 2, &split, 1, vDSP_Length(half))
                    }
                }
                vDSP_fft_zrip(setup, &split, 1, log2n, FFTDirection(FFT_FORWARD))
                vDSP_zvmags(&split, 1, &magSq, 1, vDSP_Length(half))
            }
        }

        let fMin = 200.0
        let fMax = min(4000.0, sampleRate * 0.42)
        let binHz = sampleRate / Double(fftN)
        let bandCount = 32
        var bandsDB = [Double](repeating: -40.0, count: bandCount)
        let logSpan = log(fMax / fMin)
        for b in 0..<bandCount {
            let f0 = fMin * exp(logSpan * Double(b) / Double(bandCount))
            let f1 = fMin * exp(logSpan * Double(b + 1) / Double(bandCount))
            let k0 = max(1, min(half - 1, Int(floor(f0 / binHz))))
            let k1 = max(k0 + 1, min(half, Int(ceil(f1 / binHz))))
            var sum: Double = 0
            for k in k0..<k1 { sum += Double(magSq[k]) }
            let avg = sum / Double(max(1, k1 - k0))
            bandsDB[b] = 10.0 * log10(max(avg, 1e-10))
        }
        let meanDB = bandsDB.reduce(0, +) / Double(bandCount)
        return bandsDB.map { max(-30.0, min(18.0, $0 - meanDB)) }
    }

    private func fftLinearConvolve(signal: [Float], kernel: [Float]) -> [Float] {
        let outLen = signal.count + kernel.count - 1
        var log2n = 1
        while (1 << log2n) < outLen { log2n += 1 }
        let fftN = 1 << log2n
        let halfN = fftN / 2

        guard let setup = vDSP_create_fftsetup(vDSP_Length(log2n), FFTRadix(kFFTRadix2)) else {
            return signal
        }
        defer { vDSP_destroy_fftsetup(setup) }

        var sPad = [Float](repeating: 0, count: fftN)
        var kPad = [Float](repeating: 0, count: fftN)
        sPad.replaceSubrange(0..<signal.count, with: signal)
        kPad.replaceSubrange(0..<kernel.count, with: kernel)

        var sR = [Float](repeating: 0, count: halfN), sI = [Float](repeating: 0, count: halfN)
        var kR = [Float](repeating: 0, count: halfN), kI = [Float](repeating: 0, count: halfN)
        var oR = [Float](repeating: 0, count: halfN), oI = [Float](repeating: 0, count: halfN)

        sR.withUnsafeMutableBufferPointer { srp in
            sI.withUnsafeMutableBufferPointer { sip in
                var sSplit = DSPSplitComplex(realp: srp.baseAddress!, imagp: sip.baseAddress!)
                sPad.withUnsafeBufferPointer { sp in
                    sp.baseAddress?.withMemoryRebound(to: DSPComplex.self, capacity: halfN) { cp in
                        vDSP_ctoz(cp, 2, &sSplit, 1, vDSP_Length(halfN))
                    }
                }
                vDSP_fft_zrip(setup, &sSplit, 1, vDSP_Length(log2n), FFTDirection(FFT_FORWARD))
            }
        }

        kR.withUnsafeMutableBufferPointer { krp in
            kI.withUnsafeMutableBufferPointer { kip in
                var kSplit = DSPSplitComplex(realp: krp.baseAddress!, imagp: kip.baseAddress!)
                kPad.withUnsafeBufferPointer { kp in
                    kp.baseAddress?.withMemoryRebound(to: DSPComplex.self, capacity: halfN) { cp in
                        vDSP_ctoz(cp, 2, &kSplit, 1, vDSP_Length(halfN))
                    }
                }
                vDSP_fft_zrip(setup, &kSplit, 1, vDSP_Length(log2n), FFTDirection(FFT_FORWARD))
            }
        }

        // Packed real-FFT DC (index 0 real) and Nyquist (index 0 imag) are purely real
        oR[0] = sR[0] * kR[0]
        oI[0] = sI[0] * kI[0]
        for i in 1..<halfN {
            oR[i] = sR[i] * kR[i] - sI[i] * kI[i]
            oI[i] = sR[i] * kI[i] + sI[i] * kR[i]
        }

        var result = [Float](repeating: 0, count: fftN)
        oR.withUnsafeMutableBufferPointer { orp in
            oI.withUnsafeMutableBufferPointer { oip in
                var oSplit = DSPSplitComplex(realp: orp.baseAddress!, imagp: oip.baseAddress!)
                vDSP_fft_zrip(setup, &oSplit, 1, vDSP_Length(log2n), FFTDirection(FFT_INVERSE))
                result.withUnsafeMutableBufferPointer { rp in
                    rp.baseAddress?.withMemoryRebound(to: DSPComplex.self, capacity: halfN) { cp in
                        vDSP_ztoc(&oSplit, 1, cp, 2, vDSP_Length(halfN))
                    }
                }
            }
        }

        var scale = 1.0 / Float(4 * fftN)
        vDSP_vsmul(result, 1, &scale, &result, 1, vDSP_Length(outLen))
        return Array(result.prefix(outLen))
    }
}
