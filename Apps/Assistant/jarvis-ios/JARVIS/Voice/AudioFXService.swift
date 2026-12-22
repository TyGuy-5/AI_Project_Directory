import Foundation
import AVFoundation

enum HUDEffect {
    case boot
    case notify
    case pulse
}

/// Synthesizes crisp J.A.R.V.I.S. HUD sound effects directly in memory via AVAudioEngine.
/// Requires zero external audio asset files and works completely offline.
@MainActor
final class AudioFXService {
    private let engine = AVAudioEngine()
    private let player = AVAudioPlayerNode()
    private let sampleRate: Double = 44100.0
    private var isSetup = false

    private func setupIfNeeded() {
        guard !isSetup else { return }
        let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1)!
        engine.attach(player)
        engine.connect(player, to: engine.mainMixerNode, format: format)
        engine.mainMixerNode.outputVolume = 0.25
        try? engine.start()
        isSetup = true
    }

    func playEffect(_ effect: HUDEffect) {
        setupIfNeeded()
        if !engine.isRunning {
            try? engine.start()
        }

        let buffer: AVAudioPCMBuffer
        switch effect {
        case .boot:
            buffer = synthesizeChord(freqs: [440, 554.37, 659.25, 880], duration: 0.45)
        case .notify:
            buffer = synthesizeChord(freqs: [783.99, 1046.5], duration: 0.22)
        case .pulse:
            buffer = synthesizeChord(freqs: [620], duration: 0.10)
        }

        player.play()
        player.scheduleBuffer(buffer, at: nil, options: [])
    }

    func stop() {
        player.stop()
        if engine.isRunning {
            engine.stop()
        }
    }

    private func synthesizeChord(freqs: [Double], duration: Double) -> AVAudioPCMBuffer {
        let format = AVAudioFormat(standardFormatWithSampleRate: sampleRate, channels: 1)!
        let frameCount = AVAudioFrameCount(sampleRate * duration)
        let buffer = AVAudioPCMBuffer(pcmFormat: format, frameCapacity: frameCount)!
        buffer.frameLength = frameCount

        guard let samples = buffer.floatChannelData?[0] else { return buffer }
        let total = Int(frameCount)
        let norm = 1.0 / Double(max(1, freqs.count))

        for i in 0..<total {
            let t = Double(i) / sampleRate
            // Smooth attack and exponential decay envelope
            let attack = min(1.0, t / 0.015)
            let decay = exp(-3.5 * (t / duration))
            let env = attack * decay

            var val = 0.0
            for f in freqs {
                val += sin(2.0 * .pi * f * t)
            }
            samples[i] = Float(val * norm * env * 0.5)
        }
        return buffer
    }
}
