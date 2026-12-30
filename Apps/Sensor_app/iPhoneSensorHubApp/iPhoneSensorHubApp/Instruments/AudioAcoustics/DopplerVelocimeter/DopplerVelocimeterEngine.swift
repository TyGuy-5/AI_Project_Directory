import Combine
import Foundation
@preconcurrency import AVFoundation
import Accelerate
import Darwin

@MainActor
final class DopplerVelocimeterPlugin: ObservableObject {
    let id = "plugin.dopplerRadar"
    var isRunning: Bool { isActive }

    @Published var isActive: Bool = false
    @Published var carrierFreqHz: Double = 19500.0
    @Published var velocityMps: Double = 0
    @Published var dopplerShiftHz: Double = 0
    @Published var peakVelocityMps: Double = 0
    @Published var spectrumBins: [Double] = Array(repeating: 0, count: 48)
    @Published var velocityHistory: [Double] = Array(repeating: 0, count: 60)
    @Published var statusText: String = "CW Doppler Radar Standby"

    private var engine: AVAudioEngine?
    private var runGen: Int = 0
    private nonisolated let dsp = DopplerIQDSP()
    weak var boundContext: SharedSensorContext?

    func toggle(context: SharedSensorContext) {
        boundContext = context
        if isActive { pause() } else { start(context: context) }
    }

    func start(context: SharedSensorContext) {
        boundContext = context
        pause()
        runGen &+= 1
        let gen = runGen
        context.acquireResources([.audioPlayAndRecord], ownerID: id, label: "CW Doppler") { [weak self] in
            self?.pause()
        }
        AVAudioApplication.requestRecordPermission { granted in
            Task { @MainActor [weak self] in
                guard let self, self.runGen == gen else { return }
                if granted { self.launch(gen: gen) }
                else {
                    self.statusText = "Microphone permission denied"
                    self.boundContext?.releaseResources(ownerID: self.id)
                }
            }
        }
    }

    private func launch(gen: Int) {
        do {
            try SharedAudioSessionHelper.configure(for: .playAndRecord, measurement: true)
            let eng = AVAudioEngine()
            let input = eng.inputNode
            let inFmt = input.outputFormat(forBus: 0)
            guard inFmt.sampleRate >= 44100, inFmt.channelCount > 0,
                  let outFmt = AVAudioFormat(standardFormatWithSampleRate: inFmt.sampleRate, channels: 1) else {
                statusText = "Audio duplex unavailable"
                pause()
                return
            }
            let sr = inFmt.sampleRate
            let f0 = Swift.min(carrierFreqHz, sr * 0.43)
            let state = dsp
            state.configure(sampleRate: sr, carrierHz: f0)

            let src = AVAudioSourceNode(format: outFmt) { _, _, frameCount, ablPtr -> OSStatus in
                let abl = UnsafeMutableAudioBufferListPointer(ablPtr)
                guard let ptr = abl[0].mData?.assumingMemoryBound(to: Float.self) else { return noErr }
                state.renderCarrier(ptr: ptr, count: Int(frameCount))
                return noErr
            }
            eng.attach(src)
            eng.connect(src, to: eng.mainMixerNode, format: outFmt)

            input.installTap(onBus: 0, bufferSize: 1024, format: inFmt) { [weak self] buf, _ in
                guard let ch = buf.floatChannelData?[0] else { return }
                if let res = state.ingestMic(ptr: ch, count: Int(buf.frameLength)) {
                    Task { @MainActor [weak self] in
                        guard let self, self.runGen == gen, self.isActive else { return }
                        self.dopplerShiftHz = res.shiftHz
                        self.velocityMps = res.velMps
                        if abs(res.velMps) > self.peakVelocityMps { self.peakVelocityMps = abs(res.velMps) }
                        self.spectrumBins = res.bins
                        self.velocityHistory.append(res.velMps)
                        if self.velocityHistory.count > 60 { self.velocityHistory.removeFirst() }
                    }
                }
            }

            try eng.start()
            engine = eng
            isActive = true
            peakVelocityMps = 0
            boundContext?.setPluginActive(id, isActive: true)
            statusText = String(format: "CW %.1f kHz Active — move hand near mic/speaker", f0 / 1000.0)
        } catch {
            statusText = "Doppler Error: \(error.localizedDescription)"
            pause()
        }
    }

    func pause() {
        runGen &+= 1
        engine?.inputNode.removeTap(onBus: 0)
        engine?.stop()
        engine = nil
        isActive = false
        statusText = "CW Doppler Radar Standby"
        boundContext?.setPluginActive(id, isActive: false)
        boundContext?.releaseResources(ownerID: id)
    }

    func resume() {}
}

private nonisolated final class DopplerIQDSP: @unchecked Sendable {
    private let lock = NSLock()
    private var sampleRate: Double = 48000
    private var carrierHz: Double = 19500
    private var txPhase: Double = 0
    private var rxPhase: Double = 0
    private let decimation = 32
    private var accI: Double = 0
    private var accQ: Double = 0
    private var decCount: Int = 0
    private let fftN = 256
    private let log2n = vDSP_Length(8)
    private var bufI: [Float] = []
    private var bufQ: [Float] = []
    private var setup: FFTSetup?
    private var hann: [Float] = []

    init() {
        setup = vDSP_create_fftsetup(vDSP_Length(8), FFTRadix(kFFTRadix2))
        hann = [Float](repeating: 0, count: 256)
        vDSP_hann_window(&hann, vDSP_Length(256), Int32(vDSP_HANN_NORM))
    }

    deinit {
        if let setup { vDSP_destroy_fftsetup(setup) }
    }

    func configure(sampleRate: Double, carrierHz: Double) {
        lock.lock(); defer { lock.unlock() }
        self.sampleRate = sampleRate
        self.carrierHz = carrierHz
        txPhase = 0; rxPhase = 0; accI = 0; accQ = 0; decCount = 0
        bufI.removeAll(keepingCapacity: true)
        bufQ.removeAll(keepingCapacity: true)
    }

    func renderCarrier(ptr: UnsafeMutablePointer<Float>, count: Int) {
        lock.lock()
        let dPhase = 2.0 * Double.pi * carrierHz / sampleRate
        var ph = txPhase
        lock.unlock()
        for i in 0..<count {
            ptr[i] = Float(0.32 * Darwin.sin(ph))
            ph += dPhase
            if ph >= 2.0 * Double.pi { ph -= 2.0 * Double.pi }
        }
        lock.lock(); txPhase = ph; lock.unlock()
    }

    func ingestMic(ptr: UnsafePointer<Float>, count: Int) -> (shiftHz: Double, velMps: Double, bins: [Double])? {
        lock.lock(); defer { lock.unlock() }
        let dPhase = 2.0 * Double.pi * carrierHz / sampleRate
        for i in 0..<count {
            let x = Double(ptr[i])
            accI += x * Darwin.cos(rxPhase)
            accQ += -x * Darwin.sin(rxPhase)
            rxPhase += dPhase
            if rxPhase >= 2.0 * Double.pi { rxPhase -= 2.0 * Double.pi }
            decCount += 1
            if decCount >= decimation {
                bufI.append(Float(accI / Double(decimation)))
                bufQ.append(Float(accQ / Double(decimation)))
                accI = 0; accQ = 0; decCount = 0
            }
        }
        guard bufI.count >= fftN else { return nil }
        var r = Array(bufI.suffix(fftN))
        var im = Array(bufQ.suffix(fftN))
        if bufI.count > fftN { bufI.removeFirst(bufI.count - fftN); bufQ.removeFirst(bufQ.count - fftN) }

        vDSP_vmul(r, 1, hann, 1, &r, 1, vDSP_Length(fftN))
        vDSP_vmul(im, 1, hann, 1, &im, 1, vDSP_Length(fftN))

        var mags = [Float](repeating: 0, count: fftN)
        if let setup {
            r.withUnsafeMutableBufferPointer { rp in
                im.withUnsafeMutableBufferPointer { ip in
                    var split = DSPSplitComplex(realp: rp.baseAddress!, imagp: ip.baseAddress!)
                    vDSP_fft_zip(setup, &split, 1, log2n, FFTDirection(FFT_FORWARD))
                    vDSP_zvabs(&split, 1, &mags, 1, vDSP_Length(fftN))
                }
            }
        }

        // Baseband Fs = sampleRate / 32 (~1500 Hz -> ±750 Hz, ~5.86 Hz/bin)
        let baseFs = sampleRate / Double(decimation)
        let binHz = baseFs / Double(fftN)
        let dcCarrier = Swift.max(mags[0], 1e-5)

        // Inspect ±100 bins around DC (±586 Hz -> ±5.16 m/s at 48 kHz, within ±128 Nyquist),
        // ignoring direct speaker-to-mic leakage within ±2 bins. Max-pool into 48 display bars.
        let maxSearchBin = 100
        var bestShiftBin = 0
        var bestMag: Float = 0
        for signedBin in (-maxSearchBin)...maxSearchBin where abs(signedBin) >= 3 {
            let k = (signedBin + fftN) % fftN
            let m = mags[k]
            if m > bestMag {
                bestMag = m
                bestShiftBin = signedBin
            }
        }

        var display = [Double](repeating: 0, count: 48)
        let totalBins = maxSearchBin * 2 + 1
        for idx in 0..<48 {
            let b0 = -maxSearchBin + (idx * totalBins) / 48
            let b1 = -maxSearchBin + Swift.max((idx * totalBins) / 48 + 1, ((idx + 1) * totalBins) / 48)
            var peakBar: Float = 0
            for signedBin in b0..<Swift.min(b1, maxSearchBin + 1) {
                let k = (signedBin + fftN) % fftN
                if mags[k] > peakBar { peakBar = mags[k] }
            }
            display[idx] = Double(Swift.min(1.0, (peakBar / dcCarrier) * 25.0))
        }

        let detected = bestMag > dcCarrier * 0.015
        let shift = detected ? Double(bestShiftBin) * binHz : 0.0
        let vel = (343.2 * shift) / (2.0 * carrierHz)
        return (shift, vel, display)
    }
}
