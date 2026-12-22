import Foundation
import Combine
import CoreMotion
import AVFoundation
import Darwin

private final class VarioToneState: @unchecked Sendable {
    private nonisolated let lock = NSLock()
    private nonisolated(unsafe) var vsi: Double = 0.0
    private nonisolated(unsafe) var phase: Double = 0.0
    private nonisolated(unsafe) var beepClock: Double = 0.0
    private nonisolated(unsafe) var env: Double = 0.0

    nonisolated init() {}
    nonisolated func setVSI(_ v: Double) { lock.lock(); vsi = v; lock.unlock() }
    nonisolated func reset() { lock.lock(); vsi = 0; phase = 0; beepClock = 0; env = 0; lock.unlock() }

    nonisolated func nextSample(sampleRate: Double) -> Float {
        lock.lock()
        let v = vsi
        var ph = phase
        var clk = beepClock
        var e = env
        lock.unlock()

        let target: Double
        let freq: Double
        if v > 0.25 {
            freq = Swift.min(1400.0, 560.0 + v * 150.0)
            let period = Swift.max(0.18, 0.72 - v * 0.11)
            clk += 1.0 / sampleRate
            if clk >= period { clk -= period }
            target = (clk < period * 0.45) ? 0.18 : 0.0
        } else if v < -1.0 {
            freq = Swift.max(180.0, 320.0 + v * 28.0)
            target = 0.12
        } else {
            freq = 440.0
            target = 0.0
        }
        // Smooth envelope (~4 ms ramp) prevents clicks on beep edges.
        e += (target - e) * 0.008
        ph += 2.0 * Double.pi * freq / sampleRate
        if ph >= 2.0 * Double.pi { ph -= 2.0 * Double.pi }

        lock.lock()
        phase = ph; beepClock = clk; env = e
        lock.unlock()
        return Float(Darwin.sin(ph) * e)
    }
}


@MainActor
final class VariometerEngine: ObservableObject {
    @Published var qnhHPa: Double = 1013.25 {
        didSet { recomputeVarioAltitude(resetBaseline: true) }
    }
    @Published var rawPressureHPa: Double = 1013.25
    @Published var calibratedAltM: Double = 0
    @Published var verticalSpeedMps: Double = 0
    @Published var varioHistory: [Double] = Array(repeating: 0, count: 60)
    @Published var varioAudioEnabled: Bool = false
    @Published var varioStatusText: String = "Barometric Variometer Active"
    private var prevVarioAltM: Double? = nil
    private var prevVarioTS: TimeInterval? = nil
    private var varioAudioEngine: AVAudioEngine?
    private nonisolated let varioTone = VarioToneState()
    private var isVarioSubscribed: Bool = false
    weak var sharedContext: SharedSensorContext?

    func ensureVarioSubscribed() {
        guard !isVarioSubscribed, let motion = sharedContext?.motion else { return }
        isVarioSubscribed = true
        if !CMAltimeter.isRelativeAltitudeAvailable() {
            varioStatusText = "Barometer unavailable on this device"
            return
        }
        if let pKPa = motion.pressureKPa {
            rawPressureHPa = pKPa * 10.0
            recomputeVarioAltitude(resetBaseline: true)
        }
        motion.subscribeAltimeter(ownerID: "instrument.variometer") { [weak self] pKPa, _, ts in
            guard let self else { return }
            self.rawPressureHPa = pKPa * 10.0
            self.recomputeVarioAltitude(sampleTS: ts, resetBaseline: false)
        }
        varioStatusText = "Live QNH Altimeter (Shared Barometer)"
    }

    private func recomputeVarioAltitude(sampleTS: TimeInterval? = nil, resetBaseline: Bool) {
        let ratio = Swift.max(0.01, rawPressureHPa / Swift.max(850.0, qnhHPa))
        let alt = 44330.0 * (1.0 - Darwin.pow(ratio, 1.0 / 5.255))
        calibratedAltM = alt
        if resetBaseline {
            prevVarioAltM = alt
            verticalSpeedMps = 0
            varioTone.setVSI(0)
            return
        }
        if let ts = sampleTS {
            if let prevA = prevVarioAltM, let prevT = prevVarioTS, ts - prevT >= 0.15 {
                let rawVSI = (alt - prevA) / (ts - prevT)
                verticalSpeedMps = verticalSpeedMps * 0.65 + rawVSI * 0.35
                varioHistory.append(verticalSpeedMps)
                if varioHistory.count > 60 { varioHistory.removeFirst() }
                varioTone.setVSI(verticalSpeedMps)
                prevVarioAltM = alt
                prevVarioTS = ts
            } else if prevVarioAltM == nil {
                prevVarioAltM = alt
                prevVarioTS = ts
            }
        }
    }

    func toggleVarioAudio() {
        if varioAudioEnabled { stopVarioAudio() } else { startVarioAudio() }
    }

    private func startVarioAudio() {
        stopVarioAudio()
        varioTone.reset()
        sharedContext?.acquireResources([.audioPlayback], ownerID: "instrument.variometer", label: "Vario Tone") { [weak self] in
            self?.stopVarioAudio()
        }
        do {
            try SharedAudioSessionHelper.configure(for: .playback, measurement: false)
            let engine = AVAudioEngine()
            let sr = AVAudioSession.sharedInstance().sampleRate > 0 ? AVAudioSession.sharedInstance().sampleRate : 44100.0
            guard let fmt = AVAudioFormat(standardFormatWithSampleRate: sr, channels: 1) else {
                sharedContext?.releaseResources(ownerID: "instrument.variometer")
                return
            }
            let tone = varioTone
            let node = AVAudioSourceNode(format: fmt) { _, _, frameCount, audioBufferList -> OSStatus in
                let abl = UnsafeMutableAudioBufferListPointer(audioBufferList)
                guard let buf = abl.first, let ptr = buf.mData?.assumingMemoryBound(to: Float.self) else { return noErr }
                for i in 0..<Int(frameCount) { ptr[i] = tone.nextSample(sampleRate: sr) }
                return noErr
            }
            engine.attach(node)
            engine.connect(node, to: engine.mainMixerNode, format: fmt)
            try engine.start()
            varioAudioEngine = engine
            varioAudioEnabled = true
        } catch {
            varioStatusText = "Audio tone error: \(error.localizedDescription)"
            sharedContext?.releaseResources(ownerID: "instrument.variometer")
        }
    }

    func stopVarioAudio() {
        varioAudioEngine?.stop()
        varioAudioEngine = nil
        varioAudioEnabled = false
        varioTone.reset()
        sharedContext?.releaseResources(ownerID: "instrument.variometer")
    }
}
