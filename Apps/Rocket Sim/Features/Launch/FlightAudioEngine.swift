import Foundation
import AVFoundation

/// Procedural SFS-style rocket audio synthesizer using AVAudioEngine (zero external audio files).
/// Synthesizes continuous engine roar (scaled by throttle & air density), RCS hiss,
/// ignition transient, stage separation thunk, and parachute canopy pop.
final class FlightAudioEngine {
    static let shared = FlightAudioEngine()

    private let engine = AVAudioEngine()
    private var sourceNode: AVAudioSourceNode?
    private var isStarted = false

    private var targetEngineLevel: Float = 0
    private var currentEngineLevel: Float = 0
    private var targetAirFactor: Float = 1.0
    private var rcsTimer: Float = 0
    private var stageTimer: Float = 0
    private var chuteTimer: Float = 0
    private var ignitionTimer: Float = 0

    private var brownNoise: Float = 0
    private var lowPassState: Float = 0
    private var subPhase: Float = 0
    private var rngState: UInt32 = 0x1234_5678

    var isMuted: Bool = UserDefaults.standard.bool(forKey: "apogee_audio_muted") {
        didSet {
            UserDefaults.standard.set(isMuted, forKey: "apogee_audio_muted")
            if isMuted {
                targetEngineLevel = 0
                currentEngineLevel = 0
            }
        }
    }

    private init() {}

    func startIfNeeded() {
        guard !isStarted else { return }
        isStarted = true

        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.ambient, mode: .default, options: [.mixWithOthers])
            try session.setActive(true)
        } catch {
            // Audio session optional; fail silently on simulator/restricted routes
        }

        let format = engine.outputNode.inputFormat(forBus: 0)
        let sampleRate = Float(max(format.sampleRate, 44100))

        let node = AVAudioSourceNode { [weak self] _, _, frameCount, audioBufferList -> OSStatus in
            guard let self else { return noErr }
            let ablPointer = UnsafeMutableAudioBufferListPointer(audioBufferList)
            let dt = 1.0 / sampleRate

            for frame in 0..<Int(frameCount) {
                let sample = self.renderSample(dt: dt)
                for buf in ablPointer {
                    let ptr = buf.mData?.assumingMemoryBound(to: Float.self)
                    ptr?[frame] = sample
                }
            }
            return noErr
        }

        sourceNode = node
        engine.attach(node)
        engine.connect(node, to: engine.mainMixerNode, format: format)

        do {
            try engine.start()
        } catch {
            isStarted = false
        }
    }

    func updateEngine(throttle: Double, engineActive: Bool, airDensityRatio: Double) {
        guard !isMuted else {
            targetEngineLevel = 0
            return
        }
        startIfNeeded()
        targetEngineLevel = engineActive ? Float(max(0, min(1, throttle))) : 0
        targetAirFactor = Float(0.32 + 0.68 * max(0, min(1, airDensityRatio)))
    }

    func stopAll() {
        targetEngineLevel = 0
        rcsTimer = 0
    }

    func playIgnition() {
        guard !isMuted else { return }
        startIfNeeded()
        ignitionTimer = 0.28
    }

    func playStageSeparation() {
        guard !isMuted else { return }
        startIfNeeded()
        stageTimer = 0.22
    }

    func playChuteDeploy() {
        guard !isMuted else { return }
        startIfNeeded()
        chuteTimer = 0.30
    }

    func pulseRCS() {
        guard !isMuted else { return }
        startIfNeeded()
        rcsTimer = 0.09
    }

    private func nextWhiteNoise() -> Float {
        rngState = rngState &* 1664525 &+ 1013904223
        let norm = Float(rngState >> 16) / 65535.0
        return norm * 2.0 - 1.0
    }

    private func renderSample(dt: Float) -> Float {
        if isMuted { return 0 }

        currentEngineLevel += (targetEngineLevel - currentEngineLevel) * min(1.0, dt * 14.0)

        let white = nextWhiteNoise()
        brownNoise = (brownNoise + white * 0.06) * 0.985
        brownNoise = max(-1.0, min(1.0, brownNoise))

        var out: Float = 0

        if currentEngineLevel > 0.002 {
            subPhase += 46.0 * dt
            if subPhase >= 1.0 { subPhase -= 1.0 }
            let sub = sin(subPhase * .pi * 2.0) * 0.28

            let cutoff: Float = (0.04 + 0.18 * currentEngineLevel) * targetAirFactor
            lowPassState += (white - lowPassState) * cutoff

            let roar = (brownNoise * 0.72 + lowPassState * 0.55 + sub) * currentEngineLevel * 0.32
            out += roar
        }

        if ignitionTimer > 0 {
            let env = ignitionTimer / 0.28
            out += white * env * env * 0.28
            ignitionTimer = max(0, ignitionTimer - dt)
        }

        if stageTimer > 0 {
            let env = stageTimer / 0.22
            let thump = sin((0.22 - stageTimer) * 180.0) * env * 0.35
            let hiss = white * env * 0.16
            out += thump + hiss
            stageTimer = max(0, stageTimer - dt)
        }

        if chuteTimer > 0 {
            let env = chuteTimer / 0.30
            out += (brownNoise * 0.6 + white * 0.4) * env * 0.26
            chuteTimer = max(0, chuteTimer - dt)
        }

        if rcsTimer > 0 {
            let env = min(1.0, rcsTimer / 0.09)
            out += white * env * 0.10
            rcsTimer = max(0, rcsTimer - dt)
        }

        return max(-0.85, min(0.85, out))
    }
}
