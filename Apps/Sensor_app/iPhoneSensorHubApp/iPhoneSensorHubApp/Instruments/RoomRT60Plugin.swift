import SwiftUI
import Combine
import Foundation
@preconcurrency import AVFoundation
import Darwin

@MainActor
final class RoomRT60Plugin: InstrumentPlugin, ObservableObject {
    let id = "plugin.roomRT60"
    let title = "Room Acoustics & RT60 Meter"
    let subtitle = "Clap or calibrated chirp impulse with Schroeder T20 regression"
    let icon = "building.columns"
    let accent = LabTheme.teal
    let category = InstrumentCategory.acousticsDSP

    let infoOverview = "Measures room reverberation decay time (RT60) using either a sharp hand-clap trigger or a 180 ms integrated logarithmic sine burst, applying noise-floor energy truncation, Schroeder backward integration, and least-squares linear regression over -5 to -25 dB (T20 x 3)."
    let hardwareSource = "AVAudioEngine | Phase-Integrated Log Sweep | Schroeder T20 Regression"
    let usageTips = "Tap Arm Clap and clap sharply, or tap Emit Pulse. Keep the room quiet during the 1.8-second tail capture."
    var shouldResumeAfterMasterPause: Bool { false }
    var isRunning: Bool { isListening }

    @Published var isListening: Bool = false
    @Published var rt60Seconds: Double? = nil
    @Published var edtSeconds: Double? = nil
    @Published var peakImpulseDB: Double = -60
    @Published var schroederCurveDB: [Double] = Array(repeating: -60, count: 60)
    @Published var statusText: String = "RT60 Standby"

    private var engine: AVAudioEngine?
    private nonisolated let captureState = RT60CaptureState()
    private var runGeneration: Int = 0
    private var isWantingActive: Bool = false
    private weak var boundContext: SharedSensorContext?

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
        context.acquireResources([.audioInput, .audioOutput], ownerID: id, label: "Room RT60") { [weak self] in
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
            // Always trigger on acoustic arrival (peak) so direct speaker pulse aligns t=0 cleanly!
            state.arm(sampleRate: sr, autoTrigger: false)

            if emitPulse, let outFmt = AVAudioFormat(standardFormatWithSampleRate: sr, channels: 1) {
                let pulseLen = max(512, Int(sr * 0.18))
                var pulse = [Float](repeating: 0, count: pulseLen)
                let f0 = 200.0
                let f1 = min(4000.0, sr * 0.42)
                var phase = 0.0
                for i in 0..<pulseLen {
                    let t = Double(i) / Double(max(1, pulseLen - 1))
                    let instF = f0 * pow(f1 / f0, t)
                    phase += 2.0 * Double.pi * instF / sr
                    let env = sin(Double.pi * t)
                    pulse[i] = Float(sin(phase) * env * 0.50)
                }
                let playerBox = PulseCursorBox(samples: pulse)
                let src = AVAudioSourceNode(format: outFmt) { _, _, frameCount, ablPtr -> OSStatus in
                    let abl = UnsafeMutableAudioBufferListPointer(ablPtr)
                    guard let ptr = abl[0].mData?.assumingMemoryBound(to: Float.self) else { return noErr }
                    playerBox.fill(ptr: ptr, count: Int(frameCount))
                    return noErr
                }
                eng.attach(src)
                eng.connect(src, to: eng.mainMixerNode, format: outFmt)
            }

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
                        let msg = String(format: "Measured RT60: %.2f s (EDT %.2f s)", res.rt60, res.edt)
                        self.pause()
                        self.statusText = msg
                    }
                }
            }

            try eng.start()
            engine = eng
            isListening = true
            boundContext?.setPluginActive(id, isActive: true)
            statusText = emitPulse ? "Emitting 180ms log sweep & capturing tail..." : "Armed — clap sharply in the room"
        } catch {
            statusText = "RT60 Error: \(error.localizedDescription)"
            pause()
        }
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

    func makeBody(compact: Bool, context: SharedSensorContext) -> AnyView {
        boundContext = context
        return AnyView(RoomRT60View(plugin: self, context: context, compact: compact))
    }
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
    private var triggered: Bool = false
    private var buffer: [Float] = []
    private var targetSamples: Int = 86400

    func arm(sampleRate: Double, autoTrigger: Bool) {
        lock.lock(); defer { lock.unlock() }
        self.sampleRate = sampleRate
        self.triggered = autoTrigger
        self.targetSamples = Int(sampleRate * 1.8)
        self.buffer.removeAll(keepingCapacity: true)
        self.buffer.reserveCapacity(self.targetSamples + 4096)
    }

    func feed(samples: UnsafePointer<Float>, count: Int) -> (rt60: Double, edt: Double, peakDB: Double, curve: [Double])? {
        lock.lock(); defer { lock.unlock() }
        if !triggered {
            var peak: Float = 0, peakIdx = 0
            for i in 0..<count {
                let a = abs(samples[i])
                if a > peak { peak = a; peakIdx = i }
            }
            if peak > 0.10 {
                triggered = true
                for i in peakIdx..<count { buffer.append(samples[i]) }
            }
            return nil
        }
        for i in 0..<count { buffer.append(samples[i]) }
        guard buffer.count >= targetSamples else { return nil }
        return computeRT60()
    }

    private func computeRT60() -> (rt60: Double, edt: Double, peakDB: Double, curve: [Double]) {
        let n = min(buffer.count, targetSamples)
        var sq = [Double](repeating: 0, count: n)
        var maxSample: Float = 1e-6
        for i in 0..<n {
            let s = buffer[i]
            if abs(s) > maxSample { maxSample = abs(s) }
            sq[i] = Double(s * s)
        }
        let peakDB = 20.0 * log10(Double(maxSample))

        // Estimate tail noise floor from final 10% and subtract it (clamped >= 0) so flat noise doesn't inflate RT60.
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

        // Linear regression slope helper over [dbHigh ... dbLow]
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
            let slope = (count * sxy - sx * sy) / denom // dB per second (negative)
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
        return (rt60, edt, peakDB, downsampled)
    }
}

private struct RoomRT60View: View {
    @ObservedObject var plugin: RoomRT60Plugin
    @ObservedObject var context: SharedSensorContext
    let compact: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(plugin.rt60Seconds.map { String(format: "RT60 %.2f s", $0) } ?? "-- s")
                        .font(.system(size: 18, weight: .bold, design: .monospaced))
                        .monospacedDigit()
                        .foregroundStyle(LabTheme.primaryText)
                    Text(plugin.statusText)
                        .font(.system(size: 11))
                        .foregroundStyle(LabTheme.secondaryText)
                        .lineLimit(1)
                }
                Spacer()
                Button(plugin.isListening ? "Cancel" : "Arm Clap") {
                    plugin.armClapTrigger(context: context)
                }
                .buttonStyle(LabActionButtonStyle(color: plugin.isListening ? LabTheme.crimson : LabTheme.teal, isActive: plugin.isListening))
            }

            HStack(spacing: 8) {
                MetricCell(label: "RT60 (T20)", value: plugin.rt60Seconds.map { String(format: "%.2f s", $0) } ?? "--")
                MetricCell(label: "EARLY DECAY", value: plugin.edtSeconds.map { String(format: "%.2f s", $0) } ?? "--")
                MetricCell(label: "IMPULSE PEAK", value: String(format: "%.1f dB", plugin.peakImpulseDB))
            }

            if !compact {
                Button("Emit Acoustic Pulse & Measure") {
                    plugin.fireChirpMeasurement(context: context)
                }
                .buttonStyle(LabActionButtonStyle(color: LabTheme.cobalt))
                .frame(maxWidth: .infinity)
                .disabled(plugin.isListening)

                SparklineChartView(values: plugin.schroederCurveDB, color: LabTheme.teal, title: "SCHROEDER DECAY CURVE", unit: "dB")
            }
        }
    }
}
