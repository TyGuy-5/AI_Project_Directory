import SwiftUI
import Combine
import Foundation
@preconcurrency import AVFoundation
import Darwin

enum SignalWaveform: String, CaseIterable, Identifiable {
    case sine = "Sine"
    case square = "Square"
    case triangle = "Triangle"
    case sawtooth = "Saw"
    case chirp = "Chirp"
    case whiteNoise = "White"
    case pinkNoise = "Pink"
    case brownNoise = "Brown"
    var id: String { rawValue }
}

@MainActor
final class SignalGeneratorPlugin: InstrumentPlugin, ObservableObject {
    let id = "plugin.signalGenerator"
    let title = "Precision Stereo Signal Generator"
    let subtitle = "Sine, Square, Triangle, Saw, Chirp & White/Pink/Brown noise with L/R phase"
    let icon = "waveform.badge.plus"
    let accent = LabTheme.cobalt
    let category = InstrumentCategory.acousticsDSP

    let infoOverview = "Synthesizes real-time sample-accurate audio waveforms (Sine, Square, Triangle, Sawtooth, logarithmic Chirp sweep, White, Pink, and Brown noise) via AVAudioSourceNode with independent Left/Right frequency and phase offset controls."
    let hardwareSource = "AVAudioEngine | AVAudioSourceNode Stereo DSP Synthesizer"
    let usageTips = "Start with lower gain (15-25%) before attaching headphones or USB-C audio interfaces. Use independent Right frequency & phase offset for stereo speaker polarity and beat-frequency tests."

    @Published var isPlaying: Bool = false
    @Published var waveform: SignalWaveform = .sine { didSet { syncDSP() } }
    @Published var leftFreqHz: Double = 440.0 { didSet { syncDSP() } }
    @Published var rightFreqHz: Double = 440.0 { didSet { syncDSP() } }
    @Published var rightPhaseDeg: Double = 0.0 { didSet { syncDSP() } }
    @Published var gain: Double = 0.20 { didSet { syncDSP() } }
    @Published var linkStereoFreq: Bool = true
    @Published var statusText: String = "Generator Standby"

    private var engine: AVAudioEngine?
    private var sourceNode: AVAudioSourceNode?
    private nonisolated let dsp = SignalGeneratorDSPState()

    func toggle(context: SharedSensorContext) {
        if isPlaying { pause() } else { start(context: context) }
    }

    func start(context: SharedSensorContext) {
        context.pauseConflictingAudio()
        syncDSP()
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .default, options: [])
            try session.setActive(true)

            let eng = AVAudioEngine()
            let sr = session.sampleRate > 0 ? session.sampleRate : 48000.0
            guard let format = AVAudioFormat(standardFormatWithSampleRate: sr, channels: 2) else { return }
            let dspRef = dsp
            dspRef.reset(sampleRate: sr)

            let node = AVAudioSourceNode(format: format) { _, _, frameCount, audioBufferList -> OSStatus in
                let abl = UnsafeMutableAudioBufferListPointer(audioBufferList)
                guard abl.count >= 2,
                      let lPtr = abl[0].mData?.assumingMemoryBound(to: Float.self),
                      let rPtr = abl[1].mData?.assumingMemoryBound(to: Float.self) else {
                    return noErr
                }
                dspRef.render(left: lPtr, right: rPtr, count: Int(frameCount))
                return noErr
            }

            eng.attach(node)
            eng.connect(node, to: eng.mainMixerNode, format: format)
            try eng.start()
            engine = eng
            sourceNode = node
            isPlaying = true
            statusText = String(format: "Outputting %@ @ %.0f Hz", waveform.rawValue, leftFreqHz)
        } catch {
            statusText = "Audio TX Error: \(error.localizedDescription)"
            isPlaying = false
        }
    }

    private func syncDSP() {
        let rFreq = linkStereoFreq ? leftFreqHz : rightFreqHz
        dsp.update(
            waveform: waveform,
            leftHz: leftFreqHz,
            rightHz: rFreq,
            rightPhaseRad: rightPhaseDeg * .pi / 180.0,
            gain: Float(gain)
        )
        if isPlaying {
            statusText = String(format: "%@ | L %.0f Hz | R %.0f Hz", waveform.rawValue, leftFreqHz, rFreq)
        }
    }

    func pause() {
        engine?.stop()
        engine = nil
        sourceNode = nil
        isPlaying = false
        statusText = "Generator Standby"
    }

    func resume() {}

    func makeBody(compact: Bool, context: SharedSensorContext) -> AnyView {
        AnyView(SignalGeneratorView(plugin: self, context: context, compact: compact))
    }
}

private nonisolated final class SignalGeneratorDSPState: @unchecked Sendable {
    private let lock = NSLock()
    private var waveform: SignalWaveform = .sine
    private var leftHz: Double = 440
    private var rightHz: Double = 440
    private var rightPhaseOffset: Double = 0
    private var gain: Float = 0.2
    private var sampleRate: Double = 48000
    private var phaseL: Double = 0
    private var phaseR: Double = 0
    private var chirpPhase: Double = 0
    private var chirpElapsed: Double = 0
    private var pinkB: (Double, Double, Double, Double, Double, Double, Double) = (0, 0, 0, 0, 0, 0, 0)
    private var brownLast: Double = 0
    private var rngState: UInt64 = 0x123456789ABCDEF

    func reset(sampleRate: Double) {
        lock.lock(); defer { lock.unlock() }
        self.sampleRate = sampleRate
        phaseL = 0; phaseR = 0; chirpPhase = 0; chirpElapsed = 0; brownLast = 0
    }

    func update(waveform: SignalWaveform, leftHz: Double, rightHz: Double, rightPhaseRad: Double, gain: Float) {
        lock.lock(); defer { lock.unlock() }
        self.waveform = waveform
        self.leftHz = leftHz
        self.rightHz = rightHz
        self.rightPhaseOffset = rightPhaseRad
        self.gain = gain
    }

    private func nextWhite() -> Double {
        rngState = rngState &* 6364136223846793005 &+ 1
        let v = Double(Int64(bitPattern: rngState) >> 11) / Double(1 << 52)
        return max(-1.0, min(1.0, v))
    }

    func render(left: UnsafeMutablePointer<Float>, right: UnsafeMutablePointer<Float>, count: Int) {
        lock.lock()
        let wf = waveform
        let lHz = leftHz
        let rHz = rightHz
        let rOff = rightPhaseOffset
        let g = gain
        let sr = sampleRate
        lock.unlock()

        let twoPi = 2.0 * Double.pi
        for i in 0..<count {
            let sL: Double
            let sR: Double
            switch wf {
            case .sine:
                sL = sin(phaseL)
                sR = sin(phaseR + rOff)
            case .square:
                sL = sin(phaseL) >= 0 ? 1.0 : -1.0
                sR = sin(phaseR + rOff) >= 0 ? 1.0 : -1.0
            case .triangle:
                sL = 2.0 * abs(2.0 * (phaseL / twoPi - floor(phaseL / twoPi + 0.5))) - 1.0
                let pR = phaseR + rOff
                sR = 2.0 * abs(2.0 * (pR / twoPi - floor(pR / twoPi + 0.5))) - 1.0
            case .sawtooth:
                sL = 2.0 * (phaseL / twoPi - floor(phaseL / twoPi + 0.5))
                let pR = phaseR + rOff
                sR = 2.0 * (pR / twoPi - floor(pR / twoPi + 0.5))
            case .chirp:
                let duration = 3.0
                let t = chirpElapsed.truncatingRemainder(dividingBy: duration) / duration
                let instHz = 40.0 * pow(16000.0 / 40.0, t)
                chirpPhase += twoPi * instHz / sr
                if chirpPhase > twoPi { chirpPhase -= twoPi }
                chirpElapsed += 1.0 / sr
                let val = sin(chirpPhase)
                sL = val; sR = val
            case .whiteNoise:
                let w = nextWhite()
                sL = w; sR = w
            case .pinkNoise:
                let w = nextWhite()
                pinkB.0 = 0.99886 * pinkB.0 + w * 0.0555179
                pinkB.1 = 0.99332 * pinkB.1 + w * 0.0750759
                pinkB.2 = 0.96900 * pinkB.2 + w * 0.1538520
                pinkB.3 = 0.86650 * pinkB.3 + w * 0.3104856
                pinkB.4 = 0.55000 * pinkB.4 + w * 0.5329522
                pinkB.5 = -0.7616 * pinkB.5 - w * 0.0168980
                let p = (pinkB.0 + pinkB.1 + pinkB.2 + pinkB.3 + pinkB.4 + pinkB.5 + pinkB.6 + w * 0.5362) * 0.11
                pinkB.6 = w * 0.115926
                sL = p; sR = p
            case .brownNoise:
                let w = nextWhite()
                brownLast = (brownLast + 0.02 * w) / 1.02
                let br = max(-1.0, min(1.0, brownLast * 3.5))
                sL = br; sR = br
            }

            left[i] = Float(sL) * g
            right[i] = Float(sR) * g
            phaseL += twoPi * lHz / sr
            if phaseL > twoPi { phaseL -= twoPi }
            phaseR += twoPi * rHz / sr
            if phaseR > twoPi { phaseR -= twoPi }
        }
    }
}

private struct SignalGeneratorView: View {
    @ObservedObject var plugin: SignalGeneratorPlugin
    @ObservedObject var context: SharedSensorContext
    let compact: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(String(format: "%.0f Hz | %.0f%% Gain", plugin.leftFreqHz, plugin.gain * 100))
                        .font(.system(size: 16, weight: .bold, design: .monospaced))
                        .foregroundStyle(LabTheme.primaryText)
                    Text(plugin.statusText)
                        .font(.system(size: 11))
                        .foregroundStyle(LabTheme.secondaryText)
                        .lineLimit(1)
                }
                Spacer()
                Button(plugin.isPlaying ? "Mute" : "Generate") { plugin.toggle(context: context) }
                    .font(.system(size: 12, weight: .bold))
                    .padding(.horizontal, 12)
                    .frame(minHeight: 38)
                    .background(plugin.isPlaying ? LabTheme.crimson.opacity(0.14) : LabTheme.cobalt.opacity(0.14))
                    .foregroundStyle(plugin.isPlaying ? LabTheme.crimson : LabTheme.cobalt)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
            }

            if !compact {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(SignalWaveform.allCases) { wf in
                            Button(wf.rawValue) { plugin.waveform = wf }
                                .font(.system(size: 11, weight: .bold))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(plugin.waveform == wf ? LabTheme.cobalt : LabTheme.wellSurface)
                                .foregroundStyle(plugin.waveform == wf ? .white : LabTheme.primaryText)
                                .clipShape(RoundedRectangle(cornerRadius: 7))
                        }
                    }
                }

                VStack(spacing: 6) {
                    HStack {
                        Text(String(format: "L Freq: %.0f Hz", plugin.leftFreqHz))
                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                        Spacer()
                        Toggle("Link L/R", isOn: $plugin.linkStereoFreq)
                            .font(.system(size: 11))
                            .fixedSize()
                    }
                    Slider(value: $plugin.leftFreqHz, in: 20...18000)

                    if !plugin.linkStereoFreq {
                        HStack {
                            Text(String(format: "R Freq: %.0f Hz", plugin.rightFreqHz))
                                .font(.system(size: 11, design: .monospaced))
                            Slider(value: $plugin.rightFreqHz, in: 20...18000)
                        }
                    }

                    HStack {
                        Text(String(format: "R Phase: %.0f°", plugin.rightPhaseDeg))
                            .font(.system(size: 11, design: .monospaced))
                        Slider(value: $plugin.rightPhaseDeg, in: 0...360, step: 5)
                    }
                    HStack {
                        Text(String(format: "Gain: %.0f%%", plugin.gain * 100))
                            .font(.system(size: 11, design: .monospaced))
                        Slider(value: $plugin.gain, in: 0.01...0.95)
                    }
                }
            }
        }
    }
}
