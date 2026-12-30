import Foundation
import Combine
import AVFoundation
import Accelerate
import UIKit
import Darwin

enum TunerInstrument: String, CaseIterable, Identifiable {
    case chromatic = "Chromatic"
    case guitar = "Guitar (Std)"
    case bass = "Bass (4-Str)"
    case ukulele = "Ukulele (GCEA)"

    var id: String { rawValue }

    var targets: [(name: String, hz: Double)] {
        switch self {
        case .chromatic: return []
        case .guitar:    return [("E2", 82.41), ("A2", 110.00), ("D3", 146.83), ("G3", 196.00), ("B3", 246.94), ("E4", 329.63)]
        case .bass:      return [("E1", 41.20), ("A1", 55.00), ("D2", 73.42), ("G2", 98.00)]
        case .ukulele:   return [("G4", 392.00), ("C4", 261.63), ("E4", 329.63), ("A4", 440.00)]
        }
    }
}

struct HarmonicPeak: Identifiable, Sendable {
    let id: Int
    let frequencyHz: Float
    let dbFS: Float
}

private final class LockInDSPState: @unchecked Sendable {
    private nonisolated let lock = NSLock()
    private nonisolated(unsafe) var refFreqHz: Double = 440.0
    private nonisolated(unsafe) var timeConstantSec: Double = 0.25
    private nonisolated(unsafe) var phase: Double = 0.0
    private nonisolated(unsafe) var filtX: Double = 0.0
    private nonisolated(unsafe) var filtY: Double = 0.0

    nonisolated init() {}

    nonisolated func updateConfig(freqHz: Double, tauSec: Double) {
        lock.lock()
        refFreqHz = Swift.max(20.0, Swift.min(freqHz, 12000.0))
        timeConstantSec = Swift.max(0.02, Swift.min(tauSec, 3.0))
        lock.unlock()
    }

    nonisolated func reset() {
        lock.lock()
        phase = 0.0; filtX = 0.0; filtY = 0.0
        lock.unlock()
    }

    nonisolated func process(samples: [Float], count: Int, sampleRate: Double) -> (x: Double, y: Double, mag: Double, magDB: Double, phaseDeg: Double) {
        lock.lock()
        let fRef = refFreqHz
        let tau = timeConstantSec
        var ph = phase
        var xAcc = filtX
        var yAcc = filtY
        lock.unlock()

        let twoPi = 2.0 * Double.pi
        let dPhase = twoPi * fRef / Swift.max(sampleRate, 1.0)
        let alpha = 1.0 - Darwin.exp(-1.0 / Swift.max(tau * sampleRate, 1.0))

        for i in 0..<count {
            let s = Double(samples[i])
            let mixI = 2.0 * s * Darwin.cos(ph)
            let mixQ = -2.0 * s * Darwin.sin(ph)
            xAcc += alpha * (mixI - xAcc)
            yAcc += alpha * (mixQ - yAcc)
            ph += dPhase
            if ph >= twoPi { ph -= twoPi }
        }

        lock.lock()
        phase = ph; filtX = xAcc; filtY = yAcc
        lock.unlock()

        let mag = Darwin.sqrt((xAcc * xAcc) + (yAcc * yAcc))
        let magDB = Swift.max(-110.0, 20.0 * Darwin.log10(Swift.max(mag, 1e-6)))
        let deg = Darwin.atan2(yAcc, xAcc) * 180.0 / Double.pi
        return (xAcc, yAcc, mag, magDB, deg)
    }
}

@MainActor
final class AudioSensorManager: ObservableObject {
    @Published var isActive: Bool = false
    @Published var statusText: String = "Tap Start to Enable Mic"
    @Published var rmsDBFS: Float = -100.0
    @Published var peakDBFS: Float = -100.0
    @Published var estimatedSPL: Float = 0.0
    @Published var dominantFrequencyHz: Float = 0.0
    @Published var spectralCentroidHz: Float = 0.0
    @Published var topPeaks: [HarmonicPeak] = []
    @Published var spectrumBars: [Float] = Array(repeating: 0, count: 48)
    @Published var peakHoldBars: [Float] = Array(repeating: 0, count: 48)
    @Published var splHistory: [Double] = Array(repeating: 30, count: 60)

    @Published var lockInRefFreqHz: Double = 440.0 {
        didSet { lockInDSP.updateConfig(freqHz: lockInRefFreqHz, tauSec: lockInTimeConstantSec) }
    }
    @Published var lockInTimeConstantSec: Double = 0.25 {
        didSet { lockInDSP.updateConfig(freqHz: lockInRefFreqHz, tauSec: lockInTimeConstantSec) }
    }
    @Published var lockInX: Double = 0.0
    @Published var lockInY: Double = 0.0
    @Published var lockInMagnitude: Double = 0.0
    @Published var lockInMagnitudeDB: Double = -100.0
    @Published var lockInPhaseDeg: Double = 0.0
    @Published var lockInHistory: [Double] = Array(repeating: -100.0, count: 60)

    @Published var tunerA4Hz: Double = 440.0
    @Published var selectedInstrument: TunerInstrument = .chromatic
    @Published var tunerNoteName: String = "--"
    @Published var tunerOctave: Int = 4
    @Published var tunerCents: Double = 0.0
    @Published var tunerLockedFreqHz: Double = 0.0
    @Published var tunerHasSignal: Bool = false

    @Published var inputPortName: String = "--"
    @Published var outputPortName: String = "--"
    @Published var sampleRateHz: Int = 0
    @Published var outputVolumePct: Int = 0

    @Published var isLoggingAudio: Bool = false
    @Published var audioLogCount: Int = 0
    @Published var lastAudioLogMessage: String? = nil

    // Absorbed Scrolling Waterfall Spectrogram (driven by the single 4096-pt FFT engine)
    @Published var waterfallImage: UIImage? = nil
    @Published var waterfallWindowSeconds: Double = 15.0 {
        didSet {
            let clamped = Swift.max(10.0, Swift.min(30.0, waterfallWindowSeconds))
            waterfallRenderer.setWindowSeconds(clamped)
        }
    }
    @Published var waterfallMaxFreqHz: Float = 16000.0

    private var audioEngine: AVAudioEngine?
    private let fftSize = 4096
    private let log2n = vDSP_Length(12)
    private var sessionGeneration: Int = 0
    private var isWantingActive: Bool = false
    private var pendingStartLogging: Bool = false
    private nonisolated let lockInDSP = LockInDSPState()
    private nonisolated let waterfallRenderer = AudioWaterfallRenderer()
    private var audioLogTimer: Timer?
    private var audioLogStartTime: Date = Date()
    private var audioLogRows: [AudioLogRow] = []
    weak var sharedContext: SharedSensorContext?

    struct AudioLogRow: Codable {
        let elapsed_s: Double
        let rms_dbfs: Double
        let peak_dbfs: Double
        let est_spl: Double
        let peak_freq_hz: Double
        let centroid_hz: Double
        let lockin_mag_db: Double
        let lockin_phase_deg: Double
        let tuner_cents: Double
    }

    init() {
        lockInDSP.updateConfig(freqHz: lockInRefFreqHz, tauSec: lockInTimeConstantSec)
        refreshAudioRoute()
    }

    func refreshAudioRoute() {
        let session = AVAudioSession.sharedInstance()
        inputPortName = session.currentRoute.inputs.first?.portName ?? "Built-In Mic"
        outputPortName = session.currentRoute.outputs.first?.portName ?? "iPhone Speaker"
        sampleRateHz = Int(session.sampleRate)
        outputVolumePct = Int((session.outputVolume * 100.0).rounded())
    }

    func toggle() {
        if isActive { stop() } else { start() }
    }

    func lockToCurrentPeak() {
        if dominantFrequencyHz >= 25.0 {
            lockInRefFreqHz = Double(dominantFrequencyHz)
        }
    }

    func start() {
        sessionGeneration &+= 1
        let gen = sessionGeneration
        isWantingActive = true
        statusText = "Requesting Mic Permission..."
        sharedContext?.acquireResources([.audioRecord], ownerID: "instrument.acousticFFT", label: "Acoustic FFT", isSharedAudioTap: true) { [weak self] in
            self?.stop()
        }
        AVAudioApplication.requestRecordPermission { granted in
            Task { @MainActor [weak self] in
                guard let self, self.sessionGeneration == gen, self.isWantingActive else { return }
                if granted {
                    self.launchEngine(generation: gen)
                } else {
                    self.statusText = "Microphone Permission Denied"
                    self.isActive = false
                    self.isWantingActive = false
                    self.pendingStartLogging = false
                    self.sharedContext?.releaseResources(ownerID: "instrument.acousticFFT")
                }
            }
        }
    }

    private func launchEngine(generation gen: Int) {
        teardownEngine(releaseLease: false)
        lockInDSP.reset()
        waterfallRenderer.reset()
        waterfallRenderer.setWindowSeconds(waterfallWindowSeconds)

        do {
            let hub = sharedContext?.audioHub
            var srCandidate: Double = AVAudioSession.sharedInstance().sampleRate
            if hub == nil {
                try SharedAudioSessionHelper.configure(for: .record, measurement: true)
                refreshAudioRoute()
                let fallbackEng = AVAudioEngine()
                let format = fallbackEng.inputNode.outputFormat(forBus: 0)
                guard format.sampleRate > 0, format.channelCount > 0 else {
                    statusText = "Audio input format unavailable"
                    isWantingActive = false
                    sharedContext?.releaseResources(ownerID: "instrument.acousticFFT")
                    return
                }
                srCandidate = format.sampleRate
                audioEngine = fallbackEng
            } else {
                refreshAudioRoute()
                srCandidate = AVAudioSession.sharedInstance().sampleRate > 0 ? AVAudioSession.sharedInstance().sampleRate : 48000.0
            }
            let format = (audioEngine?.inputNode.outputFormat(forBus: 0)) ?? AVAudioFormat(standardFormatWithSampleRate: srCandidate, channels: 1)!

            let sampleRate = Float(format.sampleRate)
            let sampleRateD = Double(format.sampleRate)
            let n = fftSize
            let halfN = n / 2
            let log2nVal = log2n
            let lockInProcessor = lockInDSP
            let wfRenderer = waterfallRenderer
            let fMax = Swift.min(16000.0, sampleRate * 0.45)
            waterfallMaxFreqHz = fMax

            // Precompute Hann window & exact coherent amplitude normalizer once outside the audio tap.
            // vDSP_HANN_NORM is energy-normalized (wRMS = 1.0, wMean = sqrt(2/3)), NOT amplitude-normalized (0.5).
            // Since vDSP_fft_zrip has 2x forward gain, coherent peak = A * sum(w), so scale = 1 / sum(w).
            var hannBuf = [Float](repeating: 0, count: n)
            vDSP_hann_window(&hannBuf, vDSP_Length(n), Int32(vDSP_HANN_NORM))
            var hannSumVal: Float = 0
            vDSP_sve(hannBuf, 1, &hannSumVal, vDSP_Length(n))
            let coherentAmpScale = 1.0 / Swift.max(hannSumVal, 1e-6)
            let hannWindow = hannBuf
            let fftSetupBox = FFTSetupBox(log2n: log2nVal)

            let processTapBuffer: @Sendable (AVAudioPCMBuffer, AVAudioTime) -> Void = { [weak self] buffer, _ in
                guard let channelData = buffer.floatChannelData?[0] else { return }
                let frameCount = Int(buffer.frameLength)
                guard frameCount > 0 else { return }

                let bufSRD = buffer.format.sampleRate > 0 ? buffer.format.sampleRate : sampleRateD
                let bufSR = Float(bufSRD)
                let bufFMax = Swift.min(16000.0, bufSR * 0.45)

                var rawSamples = [Float](repeating: 0, count: n)
                let copyCount = Swift.min(frameCount, n)
                for i in 0..<copyCount { rawSamples[i] = channelData[i] }

                let lockRes = lockInProcessor.process(samples: rawSamples, count: copyCount, sampleRate: bufSRD)

                var rms: Float = 0
                vDSP_rmsqv(rawSamples, 1, &rms, vDSP_Length(copyCount))
                var peak: Float = 0
                vDSP_maxmgv(rawSamples, 1, &peak, vDSP_Length(copyCount))

                let rmsDb = Swift.max(-100.0, 20.0 * Darwin.log10f(Swift.max(rms, 1e-6)))
                let peakDb = Swift.max(-100.0, 20.0 * Darwin.log10f(Swift.max(peak, 1e-6)))
                let estSPL = Swift.max(25.0, Swift.min(120.0, rmsDb + 108.0))

                var samples = rawSamples
                vDSP_vmul(samples, 1, hannWindow, 1, &samples, 1, vDSP_Length(n))

                var real = [Float](repeating: 0, count: halfN)
                var imag = [Float](repeating: 0, count: halfN)
                var magnitudes = [Float](repeating: 0, count: halfN)

                if let fftSetup = fftSetupBox.setup {
                    real.withUnsafeMutableBufferPointer { realPtr in
                        imag.withUnsafeMutableBufferPointer { imagPtr in
                            guard let rBase = realPtr.baseAddress, let iBase = imagPtr.baseAddress else { return }
                            var splitComplex = DSPSplitComplex(realp: rBase, imagp: iBase)
                            samples.withUnsafeBufferPointer { samplePtr in
                                samplePtr.baseAddress?.withMemoryRebound(to: DSPComplex.self, capacity: halfN) { complexPtr in
                                    vDSP_ctoz(complexPtr, 2, &splitComplex, 1, vDSP_Length(halfN))
                                }
                            }
                            vDSP_fft_zrip(fftSetup, &splitComplex, 1, log2nVal, FFTDirection(FFT_FORWARD))
                            vDSP_zvmags(&splitComplex, 1, &magnitudes, 1, vDSP_Length(halfN))
                        }
                    }
                }

                // Clear packed DC/Nyquist bin 0 so low-frequency peaks never alias to 0 Hz.
                magnitudes[0] = 0

                let binHz = bufSR / Float(n)
                let minBin = Swift.max(3, Int(30.0 / binHz))
                let maxBin = Swift.min(halfN - 2, Int(10000.0 / binHz))

                var weightedFreqSum: Double = 0
                var magSum: Double = 0
                var candidatePeaks: [(bin: Int, mag: Float)] = []

                if maxBin > minBin + 2 {
                    for k in minBin..<maxBin {
                        let m = Darwin.sqrtf(Swift.max(magnitudes[k], 0))
                        weightedFreqSum += Double(Float(k) * binHz) * Double(m)
                        magSum += Double(m)
                        if magnitudes[k] > magnitudes[k - 1] && magnitudes[k] >= magnitudes[k + 1] {
                            candidatePeaks.append((k, magnitudes[k]))
                        }
                    }
                }

                let centroidHz = magSum > 1e-6 ? Float(weightedFreqSum / magSum) : 0
                let sortedPeaks = candidatePeaks.sorted { $0.mag > $1.mag }

                // Exact unity coherent peak scale (1 / sum(w)) for vDSP_fft_zrip + vDSP_HANN_NORM.
                let ampScale = coherentAmpScale
                var interpolatedDomHz: Float = 0
                var top3: [HarmonicPeak] = []
                for (rank, p) in sortedPeaks.prefix(3).enumerated() {
                    let k = p.bin
                    let a = Darwin.logf(Swift.max(magnitudes[k - 1], 1e-12))
                    let b = Darwin.logf(Swift.max(magnitudes[k], 1e-12))
                    let c = Darwin.logf(Swift.max(magnitudes[k + 1], 1e-12))
                    let denom = (a - 2.0 * b + c)
                    let delta = abs(denom) > 1e-6 ? 0.5 * (a - c) / denom : 0
                    let clampedDelta = Swift.max(-0.5, Swift.min(0.5, delta))
                    let refinedHz = (Float(k) + clampedDelta) * binHz
                    let peakBinDB = 20.0 * Darwin.log10f(Swift.max(Darwin.sqrtf(p.mag) * ampScale, 1e-6))
                    if rank == 0 { interpolatedDomHz = refinedHz }
                    top3.append(HarmonicPeak(id: rank, frequencyHz: refinedHz, dbFS: peakBinDB))
                }

                let bandCount = 48
                var bars = [Float](repeating: 0, count: bandCount)
                for b in 0..<bandCount {
                    let lowBin = Swift.max(1, Int(Darwin.pow(Double(halfN - 1), Double(b) / Double(bandCount))))
                    let highBin = Swift.max(lowBin + 1, Int(Darwin.pow(Double(halfN - 1), Double(b + 1) / Double(bandCount))))
                    var sum: Float = 0
                    for k in lowBin..<Swift.min(highBin, halfN) { sum += Darwin.sqrtf(magnitudes[k]) }
                    let avg = sum / Float(Swift.max(1, highBin - lowBin))
                    let db = 20.0 * Darwin.log10f(Swift.max(avg * ampScale, 1e-6))
                    bars[b] = Swift.min(Swift.max((db + 80.0) / 70.0, 0.03), 1.0)
                }

                let wfImg = wfRenderer.ingest(magnitudes: magnitudes, sampleRate: bufSR, fftSize: n, maxFreqHz: bufFMax, ampScale: coherentAmpScale)
                let domHz = interpolatedDomHz
                let peaksSnapshot = top3
                let barsSnapshot = bars

                Task { @MainActor [weak self] in
                    guard let self, self.sessionGeneration == gen, self.isActive else { return }
                    if self.sampleRateHz != Int(bufSRD) {
                        self.sampleRateHz = Int(bufSRD)
                        self.waterfallMaxFreqHz = bufFMax
                        self.statusText = "Live 4096-pt FFT | \(Int(bufSRD)) Hz"
                    }
                    self.rmsDBFS = rmsDb
                    self.peakDBFS = peakDb
                    self.estimatedSPL = estSPL
                    self.dominantFrequencyHz = domHz
                    self.spectralCentroidHz = centroidHz
                    self.topPeaks = peaksSnapshot
                    self.spectrumBars = barsSnapshot
                    if let wfImg { self.waterfallImage = wfImg }

                    if self.peakHoldBars.count != bandCount {
                        self.peakHoldBars = barsSnapshot
                    } else {
                        for i in 0..<bandCount {
                            self.peakHoldBars[i] = Swift.max(barsSnapshot[i], self.peakHoldBars[i] - 0.025)
                        }
                    }

                    self.splHistory.append(Double(estSPL))
                    if self.splHistory.count > 60 { self.splHistory.removeFirst() }

                    self.lockInX = lockRes.x
                    self.lockInY = lockRes.y
                    self.lockInMagnitude = lockRes.mag
                    self.lockInMagnitudeDB = lockRes.magDB
                    self.lockInPhaseDeg = lockRes.phaseDeg
                    self.lockInHistory.append(lockRes.magDB)
                    if self.lockInHistory.count > 60 { self.lockInHistory.removeFirst() }

                    self.updateTuner(frequencyHz: Double(domHz), rmsDB: rmsDb)
                }
            }

            if let hub {
                try hub.addInputTap(
                    ownerID: "instrument.acousticFFT",
                    label: "Acoustic FFT",
                    bufferSize: AVAudioFrameCount(n),
                    handler: processTapBuffer,
                    onRevoke: { [weak self] in self?.stop() }
                )
                refreshAudioRoute()
            } else if let engine = audioEngine {
                let inputNode = engine.inputNode
                inputNode.installTap(onBus: 0, bufferSize: AVAudioFrameCount(n), format: format, block: processTapBuffer)
                engine.prepare()
                try engine.start()
            }
            let activeSR: Double = (hub?.inputFormatSampleRate ?? 0) > 0 ? (hub?.inputFormatSampleRate ?? sampleRateD) : sampleRateD
            isActive = true
            sampleRateHz = Int(activeSR)
            waterfallMaxFreqHz = Swift.min(16000.0, Float(activeSR) * 0.45)
            statusText = "Live 4096-pt FFT | \(Int(activeSR)) Hz"
            if pendingStartLogging {
                pendingStartLogging = false
                startAudioLogging()
            }
        } catch {
            statusText = "Audio Error: \(error.localizedDescription)"
            isActive = false
            isWantingActive = false
            pendingStartLogging = false
            sharedContext?.releaseResources(ownerID: "instrument.acousticFFT")
        }
    }

    private func updateTuner(frequencyHz: Double, rmsDB: Float) {
        guard rmsDB > -58.0, frequencyHz >= 32.0, frequencyHz <= 4200.0 else {
            tunerHasSignal = false
            return
        }
        tunerHasSignal = true
        tunerLockedFreqHz = frequencyHz

        let noteNames = ["C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"]
        let exactMidi = 69.0 + 12.0 * Darwin.log2(frequencyHz / tunerA4Hz)
        let nearestMidi = Int(exactMidi.rounded())
        let cents = (exactMidi - Double(nearestMidi)) * 100.0
        let nameIdx = ((nearestMidi % 12) + 12) % 12
        let octave = (nearestMidi / 12) - 1

        tunerNoteName = noteNames[nameIdx]
        tunerOctave = octave
        tunerCents = Swift.max(-50.0, Swift.min(50.0, cents))
    }

    private func teardownEngine(releaseLease: Bool = true) {
        if releaseLease {
            sharedContext?.audioHub?.removeInputTap(ownerID: "instrument.acousticFFT")
        }
        audioEngine?.inputNode.removeTap(onBus: 0)
        audioEngine?.stop()
        audioEngine = nil
    }

    func stop() {
        sessionGeneration &+= 1
        isWantingActive = false
        pendingStartLogging = false
        // Preserve any recorded audio rows instead of silently losing them on pause/switch.
        if isLoggingAudio {
            stopAudioLogging(save: true)
        }
        teardownEngine()
        isActive = false
        statusText = "Paused"
        sharedContext?.releaseResources(ownerID: "instrument.acousticFFT")
    }

    func toggleAudioLogging(onSaved: (() -> Void)? = nil) {
        if isLoggingAudio {
            stopAudioLogging(save: true)
            onSaved?()
        } else if isActive {
            startAudioLogging()
        } else {
            pendingStartLogging = true
            start()
        }
    }

    private func startAudioLogging() {
        audioLogRows.removeAll()
        audioLogCount = 0
        audioLogStartTime = Date()
        isLoggingAudio = true
        lastAudioLogMessage = "Recording Audio at 10 Hz..."

        audioLogTimer?.invalidate()
        audioLogTimer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, self.isLoggingAudio else { return }
                let row = AudioLogRow(
                    elapsed_s: Date().timeIntervalSince(self.audioLogStartTime),
                    rms_dbfs: Double(self.rmsDBFS),
                    peak_dbfs: Double(self.peakDBFS),
                    est_spl: Double(self.estimatedSPL),
                    peak_freq_hz: Double(self.dominantFrequencyHz),
                    centroid_hz: Double(self.spectralCentroidHz),
                    lockin_mag_db: self.lockInMagnitudeDB,
                    lockin_phase_deg: self.lockInPhaseDeg,
                    tuner_cents: self.tunerCents
                )
                self.audioLogRows.append(row)
                self.audioLogCount = self.audioLogRows.count
            }
        }
    }

    private func stopAudioLogging(save: Bool) {
        isLoggingAudio = false
        audioLogTimer?.invalidate()
        audioLogTimer = nil
        guard save, !audioLogRows.isEmpty else { return }

        let dir = LocalLogLibraryManager.logsDirectoryURL()
        let stamp = Int(Date().timeIntervalSince1970)
        var csv = "elapsed_s,rms_dbfs,peak_dbfs,est_spl,peak_freq_hz,centroid_hz,lockin_mag_db,lockin_phase_deg,tuner_cents\n"
        for r in audioLogRows {
            csv += String(
                format: "%.3f,%.2f,%.2f,%.2f,%.2f,%.1f,%.2f,%.1f,%.2f\n",
                r.elapsed_s, r.rms_dbfs, r.peak_dbfs, r.est_spl,
                r.peak_freq_hz, r.centroid_hz, r.lockin_mag_db,
                r.lockin_phase_deg, r.tuner_cents
            )
        }
        try? csv.write(to: dir.appendingPathComponent("audio_fft_\(stamp).csv"), atomically: true, encoding: .utf8)
        if let jsonData = try? JSONEncoder().encode(audioLogRows) {
            try? jsonData.write(to: dir.appendingPathComponent("audio_fft_\(stamp).json"))
        }
        lastAudioLogMessage = "Saved \(audioLogRows.count) rows to Viewer"
    }
}

private final class FFTSetupBox: @unchecked Sendable {
    nonisolated(unsafe) let setup: FFTSetup?
    nonisolated init(log2n: vDSP_Length) {
        setup = vDSP_create_fftsetup(log2n, FFTRadix(kFFTRadix2))
    }
    deinit {
        if let setup { vDSP_destroy_fftsetup(setup) }
    }
}

private final class AudioWaterfallRenderer: @unchecked Sendable {
    private nonisolated let lock = NSLock()
    private let cols = 140
    private let rows = 64
    private nonisolated(unsafe) var history: [[Float]] = []
    private nonisolated(unsafe) var windowSeconds: Double = 15.0
    private nonisolated(unsafe) var lastPushTime: CFTimeInterval = 0

    nonisolated init() {}

    nonisolated func setWindowSeconds(_ sec: Double) {
        lock.lock()
        windowSeconds = Swift.max(10.0, Swift.min(30.0, sec))
        lock.unlock()
    }

    nonisolated func reset() {
        lock.lock()
        history.removeAll()
        lastPushTime = 0
        lock.unlock()
    }

    nonisolated func ingest(magnitudes: [Float], sampleRate: Float, fftSize: Int, maxFreqHz: Float, ampScale: Float) -> UIImage? {
        let now = CACurrentMediaTime()
        lock.lock()
        let minStep = windowSeconds / Double(cols)
        guard now - lastPushTime >= minStep else {
            lock.unlock()
            return nil
        }
        lastPushTime = now
        lock.unlock()

        let halfN = magnitudes.count
        let binHz = sampleRate / Float(fftSize)
        let fMin: Float = 50.0
        let fMax = Swift.max(fMin + 100.0, maxFreqHz)
        let logRatio = Darwin.logf(fMax / fMin)

        var col = [Float](repeating: 0, count: rows)
        for r in 0..<rows {
            let normLow = Float(r) / Float(rows)
            let normHigh = Float(r + 1) / Float(rows)
            let lowHz = fMin * Darwin.expf(logRatio * normLow)
            let highHz = fMin * Darwin.expf(logRatio * normHigh)
            let k0 = Swift.max(1, Swift.min(halfN - 1, Int(lowHz / binHz)))
            let k1 = Swift.max(k0 + 1, Swift.min(halfN, Int(highHz / binHz) + 1))
            var maxMagSq: Float = 0
            for k in k0..<k1 {
                if magnitudes[k] > maxMagSq { maxMagSq = magnitudes[k] }
            }
            let db = 20.0 * Darwin.log10f(Swift.max(Darwin.sqrtf(maxMagSq) * ampScale, 1e-6))
            col[r] = Swift.max(0.0, Swift.min(1.0, (db + 85.0) / 75.0))
        }

        lock.lock()
        history.append(col)
        if history.count > cols { history.removeFirst() }
        let snap = history
        lock.unlock()

        let w = cols
        let h = rows
        var rgba = [UInt8](repeating: 255, count: w * h * 4)
        let pad = w - snap.count
        for x in 0..<w {
            let srcIdx = x - pad
            for y in 0..<h {
                let row = h - 1 - y
                let v = (srcIdx >= 0 && srcIdx < snap.count) ? snap[srcIdx][row] : 0.0
                let (cr, cg, cb) = Self.colorMap(v)
                let idx = (y * w + x) * 4
                rgba[idx] = cr
                rgba[idx + 1] = cg
                rgba[idx + 2] = cb
                rgba[idx + 3] = 255
            }
        }
        let cs = CGColorSpaceCreateDeviceRGB()
        guard let provider = CGDataProvider(data: Data(rgba) as CFData),
              let cg = CGImage(
                width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32,
                bytesPerRow: w * 4, space: cs,
                bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent
              ) else { return nil }
        return UIImage(cgImage: cg)
    }

    nonisolated private static func colorMap(_ t: Float) -> (UInt8, UInt8, UInt8) {
        let v = Swift.max(0.0, Swift.min(1.0, t))
        if v < 0.25 {
            let k = v / 0.25
            return (UInt8(16 + 18 * k), UInt8(24 + 44 * k), UInt8(42 + 88 * k))
        } else if v < 0.55 {
            let k = (v - 0.25) / 0.30
            return (UInt8(34 + 28 * k), UInt8(68 + 108 * k), UInt8(130 + 28 * k))
        } else if v < 0.80 {
            let k = (v - 0.55) / 0.25
            return (UInt8(62 + 168 * k), UInt8(176 + 14 * k), UInt8(158 - 118 * k))
        } else {
            let k = (v - 0.80) / 0.20
            return (UInt8(230 + 22 * k), UInt8(190 - 115 * k), UInt8(40 - 10 * k))
        }
    }
}

