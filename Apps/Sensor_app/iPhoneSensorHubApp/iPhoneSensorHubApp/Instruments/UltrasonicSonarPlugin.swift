import SwiftUI
import Combine
import Foundation
@preconcurrency import AVFoundation
import Accelerate
import Darwin

@MainActor
final class UltrasonicSonarPlugin: InstrumentPlugin, ObservableObject {
    let id = "plugin.ultrasonicSonar"
    let title = "Ultrasonic Acoustic Sonar"
    let subtitle = "18.5–20.5 kHz matched-filter echo rangefinder"
    let icon = "wave.3.forward"
    let accent = LabTheme.navy
    let category = InstrumentCategory.acousticsDSP

    let infoOverview = "Transmits a phase-integrated 6 ms near-ultrasonic chirp (18.5–20.5 kHz) and cross-correlates incoming microphone echoes against the un-reversed reference chirp via Accelerate vDSP_conv (pulse compression) to estimate close-range target distance."
    let hardwareSource = "AVAudioEngine Duplex I/O | Accelerate vDSP Cross-Correlation | 18.5–20.5 kHz Chirp"
    let usageTips = "Point the bottom speaker/mic toward a flat wall or hand 0.25–2.5 m away in a quiet room. Adjust speed of sound for ambient temperature if needed."
    var shouldResumeAfterMasterPause: Bool { false }
    var isRunning: Bool { isActive }

    @Published var isActive: Bool = false
    @Published var isContinuous: Bool = false
    @Published var estimatedDistanceM: Double? = nil
    @Published var speedOfSoundMps: Double = 343.2
    @Published var correlationPeak: Double = 0
    @Published var echoProfile: [Double] = Array(repeating: 0, count: 64)
    @Published var statusText: String = "Ultrasonic Sonar Standby"

    private var engine: AVAudioEngine?
    private var timer: Timer?
    private nonisolated let sonarState = SonarDSPState()
    private var runGeneration: Int = 0
    private var isWantingActive: Bool = false
    private weak var boundContext: SharedSensorContext?

    func toggleContinuous(context: SharedSensorContext) {
        if isContinuous { pause() } else { startEngine(context: context, continuous: true) }
    }

    func singlePing(context: SharedSensorContext) {
        startEngine(context: context, continuous: false)
    }

    private func startEngine(context: SharedSensorContext, continuous: Bool) {
        boundContext = context
        pause()
        runGeneration &+= 1
        let gen = runGeneration
        isWantingActive = true
        context.acquireResources([.audioInput, .audioOutput], ownerID: id, label: "Ultrasonic Sonar") { [weak self] in
            self?.pause()
        }
        AVAudioApplication.requestRecordPermission { granted in
            Task { @MainActor [weak self] in
                guard let self, self.runGeneration == gen, self.isWantingActive else { return }
                if granted {
                    self.launchDuplex(continuous: continuous, generation: gen)
                } else {
                    self.statusText = "Microphone permission denied"
                    self.isWantingActive = false
                    self.boundContext?.releaseResources(ownerID: self.id)
                }
            }
        }
    }

    private func launchDuplex(continuous: Bool, generation gen: Int) {
        do {
            try SharedAudioSessionHelper.configure(
                category: .playAndRecord,
                mode: .measurement,
                options: [.defaultToSpeaker]
            )
            let eng = AVAudioEngine()
            let input = eng.inputNode
            let inFmt = input.outputFormat(forBus: 0)
            guard inFmt.sampleRate > 0, inFmt.channelCount > 0 else {
                statusText = "Audio input unavailable"
                pause()
                return
            }
            let sr = inFmt.sampleRate
            guard let outFmt = AVAudioFormat(standardFormatWithSampleRate: sr, channels: 1) else {
                pause()
                return
            }
            let state = sonarState
            state.configure(sampleRate: sr)

            let src = AVAudioSourceNode(format: outFmt) { _, _, frameCount, ablPtr -> OSStatus in
                let abl = UnsafeMutableAudioBufferListPointer(ablPtr)
                guard let ptr = abl[0].mData?.assumingMemoryBound(to: Float.self) else { return noErr }
                state.fillPlayback(ptr: ptr, count: Int(frameCount))
                return noErr
            }
            eng.attach(src)
            eng.connect(src, to: eng.mainMixerNode, format: outFmt)

            let speed = speedOfSoundMps
            input.installTap(onBus: 0, bufferSize: 1024, format: inFmt) { [weak self] buffer, _ in
                guard let ch = buffer.floatChannelData?[0] else { return }
                let n = Int(buffer.frameLength)
                if let res = state.feedMic(ptr: ch, count: n, speedOfSound: speed) {
                    Task { @MainActor [weak self] in
                        guard let self, self.runGeneration == gen, self.isActive else { return }
                        self.estimatedDistanceM = res.distM
                        self.correlationPeak = res.peak
                        self.echoProfile = res.profile
                        let msg = res.distM.map { String(format: "Echo @ %.2f m (%.0f cm)", $0, $0 * 100.0) } ?? "No strong echo detected"
                        if !self.isContinuous {
                            self.pause()
                            self.statusText = msg
                        } else {
                            self.statusText = msg
                        }
                    }
                }
            }

            try eng.start()
            engine = eng
            isActive = true
            isContinuous = continuous
            boundContext?.setPluginActive(id, isActive: true)
            state.triggerPing()
            statusText = "Pinging 18.5–20.5 kHz..."

            if continuous {
                timer = Timer.scheduledTimer(withTimeInterval: 0.45, repeats: true) { [weak self] _ in
                    Task { @MainActor [weak self] in
                        guard let self, self.runGeneration == gen, self.isContinuous else { return }
                        self.sonarState.triggerPing()
                    }
                }
            }
        } catch {
            statusText = "Sonar Error: \(error.localizedDescription)"
            pause()
        }
    }

    func pause() {
        runGeneration &+= 1
        isWantingActive = false
        timer?.invalidate()
        timer = nil
        engine?.inputNode.removeTap(onBus: 0)
        engine?.stop()
        engine = nil
        isActive = false
        isContinuous = false
        if statusText.contains("Pinging") { statusText = "Ultrasonic Sonar Standby" }
        boundContext?.setPluginActive(id, isActive: false)
        boundContext?.releaseResources(ownerID: id)
    }

    func resume() {}

    func makeBody(compact: Bool, context: SharedSensorContext) -> AnyView {
        boundContext = context
        return AnyView(UltrasonicSonarView(plugin: self, context: context, compact: compact))
    }
}

private nonisolated final class SonarDSPState: @unchecked Sendable {
    private let lock = NSLock()
    private var sampleRate: Double = 48000
    private var chirp: [Float] = []
    private var playIndex: Int = -1
    private var collecting: Bool = false
    private var micBuffer: [Float] = []
    private var collectWindowSamples: Int = 3840 // ~80 ms

    func configure(sampleRate: Double) {
        lock.lock(); defer { lock.unlock() }
        self.sampleRate = sampleRate
        collectWindowSamples = Int(sampleRate * 0.08) // accommodates iOS duplex latency + 50 ms echo window
        let len = max(128, Int(sampleRate * 0.006))
        var c = [Float](repeating: 0, count: len)
        let f0 = 18500.0
        let f1 = min(20500.0, sampleRate * 0.44)
        // Proper phase-integrated linear chirp (never multiplies f(t) * t!).
        var phase = 0.0
        for i in 0..<len {
            let t = Double(i) / Double(max(1, len - 1))
            let instF = f0 + (f1 - f0) * t
            phase += 2.0 * Double.pi * instF / sampleRate
            let win = 0.5 * (1.0 - cos(2.0 * Double.pi * t))
            c[i] = Float(sin(phase) * win * 0.65)
        }
        chirp = c
        playIndex = -1
        collecting = false
        micBuffer.removeAll(keepingCapacity: true)
        micBuffer.reserveCapacity(collectWindowSamples + len + 4096)
    }

    func triggerPing() {
        lock.lock(); defer { lock.unlock() }
        playIndex = 0
        collecting = true
        micBuffer.removeAll(keepingCapacity: true)
    }

    func fillPlayback(ptr: UnsafeMutablePointer<Float>, count: Int) {
        lock.lock(); defer { lock.unlock() }
        for i in 0..<count {
            if playIndex >= 0 && playIndex < chirp.count {
                ptr[i] = chirp[playIndex]; playIndex += 1
            } else {
                ptr[i] = 0
            }
        }
    }

    func feedMic(ptr: UnsafePointer<Float>, count: Int, speedOfSound: Double) -> (distM: Double?, peak: Double, profile: [Double])? {
        lock.lock(); defer { lock.unlock() }
        guard collecting, !chirp.isEmpty else { return nil }
        for i in 0..<count { micBuffer.append(ptr[i]) }
        guard micBuffer.count >= collectWindowSamples + chirp.count else { return nil }
        collecting = false

        let outLen = collectWindowSamples
        var corr = [Float](repeating: 0, count: outLen)
        // vDSP_conv with filter stride +1 computes TRUE cross-correlation against the reference chirp!
        micBuffer.withUnsafeBufferPointer { mBuf in
            chirp.withUnsafeBufferPointer { kBuf in
                vDSP_conv(mBuf.baseAddress!, 1, kBuf.baseAddress!, 1, &corr, 1, vDSP_Length(outLen), vDSP_Length(chirp.count))
            }
        }

        var env = [Float](repeating: 0, count: outLen)
        vDSP_vabs(corr, 1, &env, 1, vDSP_Length(outLen))

        // Locate global direct speaker-to-mic arrival across the first 60% of the window (covers typical iOS duplex latency).
        var directIdx = 0
        var directVal: Float = 0
        let directSearchEnd = Int(Double(outLen) * 0.60)
        for i in 0..<directSearchEnd where env[i] > directVal {
            directVal = env[i]; directIdx = i
        }
        let minOffset = Int(0.25 * 2.0 / speedOfSound * sampleRate)
        let searchStart = min(outLen - 1, directIdx + max(30, minOffset))

        var bestEchoIdx = searchStart
        var bestEchoVal: Float = 0
        for i in searchStart..<outLen where env[i] > bestEchoVal {
            bestEchoVal = env[i]; bestEchoIdx = i
        }

        let deltaSamples = bestEchoIdx - directIdx
        let dt = Double(deltaSamples) / sampleRate
        let distM = (dt * speedOfSound) / 2.0

        var profile = [Double](repeating: 0, count: 64)
        let step = max(1, outLen / 64)
        for b in 0..<64 {
            let k0 = b * step
            let k1 = min(outLen, k0 + step)
            var peak: Float = 0
            for k in k0..<k1 where env[k] > peak { peak = env[k] }
            profile[b] = Double(peak)
        }

        let valid = directVal > 0.05 && bestEchoVal > directVal * 0.08
        return (valid ? distM : nil, Double(bestEchoVal), profile)
    }
}

private struct UltrasonicSonarView: View {
    @ObservedObject var plugin: UltrasonicSonarPlugin
    @ObservedObject var context: SharedSensorContext
    let compact: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(plugin.estimatedDistanceM.map { String(format: "%.2f m", $0) } ?? "-- m")
                        .font(.system(size: 20, weight: .bold, design: .monospaced))
                        .monospacedDigit()
                        .foregroundStyle(LabTheme.primaryText)
                    Text(plugin.statusText)
                        .font(.system(size: 11))
                        .foregroundStyle(LabTheme.secondaryText)
                        .lineLimit(1)
                }
                Spacer()
                Button(plugin.isContinuous ? "Stop" : "Continuous") {
                    plugin.toggleContinuous(context: context)
                }
                .buttonStyle(LabActionButtonStyle(color: plugin.isContinuous ? LabTheme.crimson : LabTheme.navy, isActive: plugin.isContinuous))
            }

            if !compact {
                HStack(spacing: 8) {
                    Button("Single Ping") { plugin.singlePing(context: context) }
                        .buttonStyle(LabActionButtonStyle(color: LabTheme.cobalt))
                        .frame(maxWidth: .infinity)
                    MetricCell(label: "CORR PEAK", value: String(format: "%.2f", plugin.correlationPeak))
                }
                HStack {
                    Text(String(format: "Speed of Sound: %.1f m/s", plugin.speedOfSoundMps))
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(LabTheme.secondaryText)
                    Slider(value: $plugin.speedOfSoundMps, in: 325...360, step: 0.2)
                }
                SparklineChartView(values: plugin.echoProfile, color: LabTheme.navy, title: "MATCHED FILTER ECHO ENVELOPE", unit: "")
            }
        }
    }
}
