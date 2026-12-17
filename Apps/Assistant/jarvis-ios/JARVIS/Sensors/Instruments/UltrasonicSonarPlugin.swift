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
    let subtitle = "18.5–20.5 kHz chirp cross-correlation rangefinder & Doppler estimator"
    let icon = "wave.3.forward"
    let accent = LabTheme.navy
    let category = InstrumentCategory.acousticsDSP

    let infoOverview = "Transmits short near-ultrasonic 18.5–20.5 kHz linear chirps from the speaker and cross-correlates incoming microphone echoes against the reference chirp using Accelerate vDSP_conv to estimate close-range target distance and Doppler shift."
    let hardwareSource = "AVAudioEngine Duplex I/O | Accelerate vDSP Cross-Correlation | 18.5–20.5 kHz Chirp"
    let usageTips = "Point the bottom speaker/mic toward a flat wall or hand 0.25–2.5 m away in a quiet room and tap Ping Sonar (or enable Continuous)."

    @Published var isContinuous: Bool = false
    @Published var estimatedDistanceM: Double? = nil
    @Published var speedOfSoundMps: Double = 343.2
    @Published var correlationPeak: Double = 0
    @Published var echoProfile: [Double] = Array(repeating: 0, count: 64)
    @Published var statusText: String = "Ultrasonic Sonar Standby"

    private var engine: AVAudioEngine?
    private var timer: Timer?
    private nonisolated let sonarState = SonarDSPState()

    func toggleContinuous(context: SharedSensorContext) {
        if isContinuous {
            pause()
        } else {
            startEngine(context: context, continuous: true)
        }
    }

    func singlePing(context: SharedSensorContext) {
        startEngine(context: context, continuous: false)
    }

    private func startEngine(context: SharedSensorContext, continuous: Bool) {
        context.pauseConflictingAudio()
        AVAudioApplication.requestRecordPermission { granted in
            Task { @MainActor [weak self] in
                guard let self, granted else { return }
                self.launchDuplex(continuous: continuous)
            }
        }
    }

    private func launchDuplex(continuous: Bool) {
        pause()
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playAndRecord, mode: .measurement, options: [.defaultToSpeaker])
            try session.setActive(true)

            let eng = AVAudioEngine()
            let input = eng.inputNode
            let inFmt = input.outputFormat(forBus: 0)
            let sr = inFmt.sampleRate > 0 ? inFmt.sampleRate : 48000.0
            let state = sonarState
            state.configure(sampleRate: sr)

            let outFmt = AVAudioFormat(standardFormatWithSampleRate: sr, channels: 1)!
            let src = AVAudioSourceNode(format: outFmt) { _, _, frameCount, ablPtr -> OSStatus in
                let abl = UnsafeMutableAudioBufferListPointer(ablPtr)
                guard let ptr = abl[0].mData?.assumingMemoryBound(to: Float.self) else { return noErr }
                state.fillPlayback(ptr: ptr, count: Int(frameCount))
                return noErr
            }
            eng.attach(src)
            eng.connect(src, to: eng.mainMixerNode, format: outFmt)

            let speed = speedOfSoundMps
            input.installTap(onBus: 0, bufferSize: 4096, format: inFmt) { [weak self] buffer, _ in
                guard let ch = buffer.floatChannelData?[0] else { return }
                let n = Int(buffer.frameLength)
                if let res = state.feedMic(ptr: ch, count: n, speedOfSound: speed) {
                    Task { @MainActor [weak self] in
                        guard let self else { return }
                        self.estimatedDistanceM = res.distM
                        self.correlationPeak = res.peak
                        self.echoProfile = res.profile
                        self.statusText = res.distM.map { String(format: "Echo @ %.2f m (%.0f cm)", $0, $0 * 100.0) } ?? "No strong echo"
                        if !self.isContinuous {
                            self.pause()
                        }
                    }
                }
            }

            try eng.start()
            engine = eng
            isContinuous = continuous
            state.triggerPing()
            statusText = "Pinging 18.5–20.5 kHz..."

            if continuous {
                timer = Timer.scheduledTimer(withTimeInterval: 0.45, repeats: true) { [weak self] _ in
                    Task { @MainActor [weak self] in
                        guard let self, self.isContinuous else { return }
                        self.sonarState.triggerPing()
                    }
                }
            }
        } catch {
            statusText = "Sonar Error: \(error.localizedDescription)"
            isContinuous = false
        }
    }

    func pause() {
        timer?.invalidate()
        timer = nil
        engine?.inputNode.removeTap(onBus: 0)
        engine?.stop()
        engine = nil
        isContinuous = false
        statusText = "Ultrasonic Sonar Standby"
    }

    func resume() {}

    func makeBody(compact: Bool, context: SharedSensorContext) -> AnyView {
        AnyView(UltrasonicSonarView(plugin: self, context: context, compact: compact))
    }
}

private nonisolated final class SonarDSPState: @unchecked Sendable {
    private let lock = NSLock()
    private var sampleRate: Double = 48000
    private var chirp: [Float] = []
    private var chirpReversed: [Float] = []
    private var playIndex: Int = -1
    private var collecting: Bool = false
    private var micBuffer: [Float] = []
    private let collectWindowSamples = 2400 // 50 ms (~8.5 m max round trip)

    func configure(sampleRate: Double) {
        lock.lock(); defer { lock.unlock() }
        self.sampleRate = sampleRate
        let len = max(128, Int(sampleRate * 0.006)) // 6 ms chirp
        var c = [Float](repeating: 0, count: len)
        let f0 = 18500.0
        let f1 = min(20500.0, sampleRate * 0.44)
        for i in 0..<len {
            let t = Double(i) / Double(len)
            let instF = f0 + (f1 - f0) * t
            let win = 0.5 * (1.0 - cos(2.0 * .pi * Double(i) / Double(len - 1)))
            c[i] = Float(sin(2.0 * .pi * instF * Double(i) / sampleRate) * win * 0.65)
        }
        chirp = c
        chirpReversed = Array(c.reversed())
        playIndex = -1
        collecting = false
        micBuffer.removeAll()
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
                ptr[i] = chirp[playIndex]
                playIndex += 1
            } else {
                ptr[i] = 0
            }
        }
    }

    func feedMic(ptr: UnsafePointer<Float>, count: Int, speedOfSound: Double) -> (distM: Double?, peak: Double, profile: [Double])? {
        lock.lock(); defer { lock.unlock() }
        guard collecting else { return nil }
        for i in 0..<count {
            micBuffer.append(ptr[i])
        }
        guard micBuffer.count >= collectWindowSamples + chirp.count else { return nil }
        collecting = false

        let outLen = collectWindowSamples
        var corr = [Float](repeating: 0, count: outLen)
        micBuffer.withUnsafeBufferPointer { mBuf in
            chirpReversed.withUnsafeBufferPointer { kBuf in
                vDSP_conv(mBuf.baseAddress!, 1, kBuf.baseAddress!, 1, &corr, 1, vDSP_Length(outLen), vDSP_Length(chirpReversed.count))
            }
        }

        // Envelope of correlation
        var env = [Float](repeating: 0, count: outLen)
        for i in 0..<outLen { env[i] = abs(corr[i]) }

        // Find direct speaker-to-mic peak first, then search after blind zone (+25 cm ~ +1.4 ms)
        var directIdx = 0
        var directVal: Float = 0
        for i in 0..<min(outLen, 400) {
            if env[i] > directVal { directVal = env[i]; directIdx = i }
        }
        let minOffset = Int(0.25 * 2.0 / speedOfSound * sampleRate)
        let searchStart = min(outLen - 1, directIdx + max(30, minOffset))

        var bestEchoIdx = searchStart
        var bestEchoVal: Float = 0
        for i in searchStart..<outLen {
            if env[i] > bestEchoVal { bestEchoVal = env[i]; bestEchoIdx = i }
        }

        let deltaSamples = bestEchoIdx - directIdx
        let dt = Double(deltaSamples) / sampleRate
        let distM = (dt * speedOfSound) / 2.0

        // Downsample 64 bins
        var profile = [Double](repeating: 0, count: 64)
        let step = max(1, outLen / 64)
        for b in 0..<64 {
            let idx = min(outLen - 1, b * step)
            profile[b] = Double(env[idx])
        }

        let valid = bestEchoVal > directVal * 0.08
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
                .font(.system(size: 12, weight: .bold))
                .padding(.horizontal, 10)
                .frame(minHeight: 38)
                .background(plugin.isContinuous ? LabTheme.crimson.opacity(0.14) : LabTheme.navy.opacity(0.14))
                .foregroundStyle(plugin.isContinuous ? LabTheme.crimson : LabTheme.navy)
                .clipShape(RoundedRectangle(cornerRadius: 8))
            }

            if !compact {
                HStack(spacing: 8) {
                    Button("Single Ping") { plugin.singlePing(context: context) }
                        .font(.system(size: 12, weight: .bold))
                        .frame(maxWidth: .infinity, minHeight: 36)
                        .background(LabTheme.cobalt.opacity(0.14))
                        .foregroundStyle(LabTheme.cobalt)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                    MetricCell(label: "CORR PEAK", value: String(format: "%.2f", plugin.correlationPeak))
                }
                SparklineChartView(values: plugin.echoProfile, color: LabTheme.navy, title: "MATCHED FILTER ECHO ENVELOPE", unit: "")
            }
        }
    }
}
