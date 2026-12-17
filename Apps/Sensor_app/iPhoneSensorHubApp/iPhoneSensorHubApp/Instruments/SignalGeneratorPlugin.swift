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
    let title = "Stereo Signal Generator"
    let subtitle = "Sine, Square, Tri, Saw, Chirp & White/Pink/Brown noise"
    let icon = "waveform.badge.plus"
    let accent = LabTheme.cobalt
    let category = InstrumentCategory.acousticsDSP

    let infoOverview = "Synthesizes real-time stereo audio waveforms (Sine, Square, Triangle, Sawtooth, smooth logarithmic Chirp sweep 40 Hz–16 kHz, White, Pink, and Brown noise) via AVAudioSourceNode with logarithmic frequency sliders and independent L/R frequency and phase offset."
    let hardwareSource = "AVAudioEngine | AVAudioSourceNode Stereo DSP | SharedAudioSessionHelper"
    let usageTips = "Start with lower gain (15–25%) before attaching headphones or USB-C audio interfaces. Log-scaled frequency sliders give fine low-bass resolution."
    var shouldResumeAfterMasterPause: Bool { false }
    var isRunning: Bool { isPlaying }

    @Published var isPlaying: Bool = false
    @Published var waveform: SignalWaveform = .sine { didSet { syncDSP() } }
    @Published var leftFreqLog: Double = log10(440.0) { didSet { syncDSP() } }
    @Published var rightFreqLog: Double = log10(440.0) { didSet { syncDSP() } }
    @Published var rightPhaseDeg: Double = 0.0 { didSet { syncDSP() } }
    @Published var gain: Double = 0.20 { didSet { syncDSP() } }
    @Published var linkStereoFreq: Bool = true { didSet { syncDSP() } }
    @Published var statusText: String = "Generator Standby"

    var leftFreqHz: Double { pow(10.0, leftFreqLog) }
    var rightFreqHz: Double { pow(10.0, rightFreqLog) }

    private var engine: AVAudioEngine?
    private var sourceNode: AVAudioSourceNode?
    private nonisolated let dsp = SignalGeneratorDSPState()
    private weak var boundContext: SharedSensorContext?

    func toggle(context: SharedSensorContext) {
        if isPlaying { pause() } else { start(context: context) }
    }

    func start(context: SharedSensorContext) {
        pause()
        boundContext = context
        context.acquireResources([.audioOutput], ownerID: id, label: "Signal Gen") { [weak self] in
            self?.pause()
        }
        syncDSP()
        do {
            try SharedAudioSessionHelper.configure(category: .playback, mode: .default)
            let session = AVAudioSession.sharedInstance()
            let eng = AVAudioEngine()
            let sr = session.sampleRate > 0 ? session.sampleRate : 48000.0
            guard let format = AVAudioFormat(standardFormatWithSampleRate: sr, channels: 2) else {
                statusText = "Stereo output format unavailable"
                context.releaseResources(ownerID: id)
                return
            }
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
            context.setPluginActive(id, isActive: true)
            updateStatusText()
        } catch {
            statusText = "Audio TX Error: \(error.localizedDescription)"
            isPlaying = false
            context.releaseResources(ownerID: id)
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
        if isPlaying { updateStatusText() }
    }

    private func updateStatusText() {
        switch waveform {
        case .chirp:
            statusText = "Outputting Log Chirp (40 Hz–16 kHz, 3s)"
        case .whiteNoise, .pinkNoise, .brownNoise:
            statusText = "Outputting \(waveform.rawValue) Noise (Mono L=R)"
        default:
            let rFreq = linkStereoFreq ? leftFreqHz : rightFreqHz
            statusText = String(format: "%@ | L %.0f Hz | R %.0f Hz", waveform.rawValue, leftFreqHz, rFreq)
        }
    }

    func pause() {
        engine?.stop()
        engine = nil
        sourceNode = nil
        isPlaying = false
        statusText = "Generator Standby"
        boundContext?.setPluginActive(id, isActive: false)
        boundContext?.releaseResources(ownerID: id)
    }

    func resume() {}

    func makeBody(compact: Bool, context: SharedSensorContext) -> AnyView {
        boundContext = context
        return AnyView(SignalGeneratorView(plugin: self, context: context, compact: compact))
    }
}

private nonisolated final class SignalGeneratorDSPState: @unchecked Sendable {
    private let lock = NSLock()
    private var waveform: SignalWaveform = .sine
    private var leftHz: Double = 440
    private var rightHz: Double = 440
    private var rightPhaseOffset: Double = 0
    private var gain: Float = 0.2
    private var smoothGain: Float = 0.0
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
        phaseL = 0; phaseR = 0; chirpPhase = 0; chirpElapsed = 0
        pinkB = (0, 0, 0, 0, 0, 0, 0)
        brownLast = 0
        smoothGain = 0.0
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
        let targetGain = gain
        let sr = sampleRate
        lock.unlock()

        let twoPi = 2.0 * Double.pi
        for i in 0..<count {
            smoothGain += (targetGain - smoothGain) * 0.005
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
                let pos = chirpElapsed.truncatingRemainder(dividingBy: duration)
                let t = pos / duration
                let instHz = 40.0 * pow(min(16000.0, sr * 0.45) / 40.0, t)
                // Taper ends by 30 ms to eliminate loop-wrap clicks.
                let env = min(1.0, min(pos / 0.03, (duration - pos) / 0.03))
                chirpPhase += twoPi * instHz / sr
                if chirpPhase > twoPi { chirpPhase -= twoPi }
                chirpElapsed += 1.0 / sr
                let val = sin(chirpPhase) * env
                sL = val; sR = val
            case .whiteNoise:
                let w = nextWhite(); sL = w; sR = w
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
            left[i] = Float(sL) * smoothGain
            right[i] = Float(sR) * smoothGain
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

    private var headerText: String {
        switch plugin.waveform {
        case .chirp: return "40–16k Hz Sweep"
        case .whiteNoise, .pinkNoise, .brownNoise: return "\(plugin.waveform.rawValue) Noise"
        default: return String(format: "%.0f Hz | %.0f%%", plugin.leftFreqHz, plugin.gain * 100)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(headerText)
                        .font(.system(size: 16, weight: .bold, design: .monospaced))
                        .monospacedDigit()
                        .foregroundStyle(LabTheme.primaryText)
                    Text(plugin.statusText)
                        .font(.system(size: 11))
                        .foregroundStyle(LabTheme.secondaryText)
                        .lineLimit(1)
                }
                Spacer()
                Button(plugin.isPlaying ? "Mute" : "Generate") { plugin.toggle(context: context) }
                    .buttonStyle(LabActionButtonStyle(color: plugin.isPlaying ? LabTheme.crimson : LabTheme.cobalt, isActive: plugin.isPlaying))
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
                    let isTone = ![SignalWaveform.chirp, .whiteNoise, .pinkNoise, .brownNoise].contains(plugin.waveform)
                    if isTone {
                        HStack {
                            Text(String(format: "L Freq: %.0f Hz", plugin.leftFreqHz))
                                .font(.system(size: 11, weight: .bold, design: .monospaced))
                            Spacer()
                            Toggle("Link L/R", isOn: $plugin.linkStereoFreq)
                                .font(.system(size: 11))
                                .fixedSize()
                        }
                        Slider(value: $plugin.leftFreqLog, in: log10(20.0)...log10(18000.0))

                        if !plugin.linkStereoFreq {
                            HStack {
                                Text(String(format: "R Freq: %.0f Hz", plugin.rightFreqHz))
                                    .font(.system(size: 11, design: .monospaced))
                                Slider(value: $plugin.rightFreqLog, in: log10(20.0)...log10(18000.0))
                            }
                        }
                        HStack {
                            Text(String(format: "R Phase: %.0f°", plugin.rightPhaseDeg))
                                .font(.system(size: 11, design: .monospaced))
                            Slider(value: $plugin.rightPhaseDeg, in: 0...360, step: 5)
                        }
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
