import SwiftUI
import Combine
import Foundation
@preconcurrency import AVFoundation
import Darwin

@MainActor
final class RoomRT60Plugin: InstrumentPlugin, ObservableObject {
    let id = "plugin.roomRT60"
    let title = "Room Acoustics & RT60 Meter"
    let subtitle = "Impulse clap / chirp trigger with Schroeder decay curve & RT60"
    let icon = "building.columns"
    let accent = LabTheme.teal
    let category = InstrumentCategory.acousticsDSP

    let infoOverview = "Measures room reverberation decay time (RT60) using either an acoustic hand-clap impulse trigger or a calibrated speaker log-sine burst, then applies Schroeder backward energy integration and linear regression over the -5 dB to -25 dB decay slope (T20 × 3)."
    let hardwareSource = "AVAudioEngine | Schroeder Backward Energy Integration | RT60 T20 Estimator"
    let usageTips = "Tap Arm Clap Trigger and make a sharp hand clap in the room, or tap Fire Sweep Pulse. Avoid ambient speech while the 2-second decay tail is recorded."

    @Published var isListening: Bool = false
    @Published var rt60Seconds: Double? = nil
    @Published var edtSeconds: Double? = nil
    @Published var peakImpulseDB: Double = -60
    @Published var schroederCurveDB: [Double] = Array(repeating: -60, count: 60)
    @Published var statusText: String = "RT60 Standby"

    private var engine: AVAudioEngine?
    private nonisolated let captureState = RT60CaptureState()

    func armClapTrigger(context: SharedSensorContext) {
        if isListening {
            pause()
            return
        }
        context.pauseConflictingAudio()
        AVAudioApplication.requestRecordPermission { granted in
            Task { @MainActor [weak self] in
                guard let self, granted else { return }
                self.startCapture(emitPulse: false)
            }
        }
    }

    func fireChirpMeasurement(context: SharedSensorContext) {
        context.pauseConflictingAudio()
        AVAudioApplication.requestRecordPermission { granted in
            Task { @MainActor [weak self] in
                guard let self, granted else { return }
                self.startCapture(emitPulse: true)
            }
        }
    }

    private func startCapture(emitPulse: Bool) {
        pause()
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playAndRecord, mode: .measurement, options: [.defaultToSpeaker])
            try session.setActive(true)

            let eng = AVAudioEngine()
            let input = eng.inputNode
            let format = input.outputFormat(forBus: 0)
            let sr = format.sampleRate > 0 ? format.sampleRate : 48000.0
            let state = captureState
            state.arm(sampleRate: sr, autoTrigger: emitPulse)

            if emitPulse {
                let outFmt = AVAudioFormat(standardFormatWithSampleRate: sr, channels: 1)!
                var played = false
                let src = AVAudioSourceNode(format: outFmt) { _, _, frameCount, ablPtr -> OSStatus in
                    let abl = UnsafeMutableAudioBufferListPointer(ablPtr)
                    guard let ptr = abl[0].mData?.assumingMemoryBound(to: Float.self) else { return noErr }
                    if !played {
                        played = true
                        for i in 0..<Int(frameCount) {
                            let t = Double(i) / Double(frameCount)
                            let f = 200.0 * pow(4000.0 / 200.0, t)
                            let env = sin(.pi * t)
                            ptr[i] = Float(sin(2.0 * .pi * f * Double(i) / sr) * env * 0.45)
                        }
                    } else {
                        for i in 0..<Int(frameCount) { ptr[i] = 0 }
                    }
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
                        guard let self else { return }
                        self.rt60Seconds = res.rt60
                        self.edtSeconds = res.edt
                        self.peakImpulseDB = res.peakDB
                        self.schroederCurveDB = res.curve
                        self.statusText = String(format: "Measured RT60: %.2f s (EDT %.2f s)", res.rt60, res.edt)
                        self.pause()
                    }
                }
            }

            try eng.start()
            engine = eng
            isListening = true
            statusText = emitPulse ? "Emitting pulse & recording decay..." : "Armed — clap sharply in the room"
        } catch {
            statusText = "RT60 Error: \(error.localizedDescription)"
            isListening = false
        }
    }

    func pause() {
        engine?.inputNode.removeTap(onBus: 0)
        engine?.stop()
        engine = nil
        isListening = false
    }

    func resume() {}

    func makeBody(compact: Bool, context: SharedSensorContext) -> AnyView {
        AnyView(RoomRT60View(plugin: self, context: context, compact: compact))
    }
}

private nonisolated final class RT60CaptureState: @unchecked Sendable {
    private let lock = NSLock()
    private var sampleRate: Double = 48000
    private var triggered: Bool = false
    private var buffer: [Float] = []
    private var targetSamples: Int = 96000

    func arm(sampleRate: Double, autoTrigger: Bool) {
        lock.lock(); defer { lock.unlock() }
        self.sampleRate = sampleRate
        self.triggered = autoTrigger
        self.buffer.removeAll(keepingCapacity: true)
        self.targetSamples = Int(sampleRate * 1.8)
    }

    func feed(samples: UnsafePointer<Float>, count: Int) -> (rt60: Double, edt: Double, peakDB: Double, curve: [Double])? {
        lock.lock(); defer { lock.unlock() }
        if !triggered {
            var peak: Float = 0
            var peakIdx = 0
            for i in 0..<count {
                let a = abs(samples[i])
                if a > peak { peak = a; peakIdx = i }
            }
            if peak > 0.12 {
                triggered = true
                for i in peakIdx..<count { buffer.append(samples[i]) }
            }
            return nil
        } else {
            for i in 0..<count { buffer.append(samples[i]) }
            guard buffer.count >= targetSamples else { return nil }
            return computeRT60()
        }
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

        // Backward Schroeder integration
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

        // Downsample curve to 60 points for chart
        var downsampled: [Double] = []
        let step = max(1, n / 60)
        for i in stride(from: 0, to: n, by: step) {
            downsampled.append(dbCurve[i])
            if downsampled.count >= 60 { break }
        }

        func timeAt(dbTarget: Double) -> Double? {
            for i in 0..<n {
                if dbCurve[i] <= dbTarget { return Double(i) / sampleRate }
            }
            return nil
        }

        let t0 = timeAt(dbTarget: 0.0) ?? 0.0
        let t10 = timeAt(dbTarget: -10.0) ?? 0.15
        let edt = max(0.05, (t10 - t0) * 6.0)

        let t5 = timeAt(dbTarget: -5.0) ?? 0.03
        let t25 = timeAt(dbTarget: -25.0) ?? (Double(n) / sampleRate * 0.5)
        let rt60 = max(0.08, min(8.0, (t25 - t5) * 3.0))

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
                .font(.system(size: 12, weight: .bold))
                .padding(.horizontal, 10)
                .frame(minHeight: 38)
                .background(plugin.isListening ? LabTheme.crimson.opacity(0.14) : LabTheme.teal.opacity(0.14))
                .foregroundStyle(plugin.isListening ? LabTheme.crimson : LabTheme.teal)
                .clipShape(RoundedRectangle(cornerRadius: 8))
            }

            HStack(spacing: 10) {
                MetricCell(label: "RT60 (T20×3)", value: plugin.rt60Seconds.map { String(format: "%.2f s", $0) } ?? "--")
                MetricCell(label: "EARLY DECAY", value: plugin.edtSeconds.map { String(format: "%.2f s", $0) } ?? "--")
                MetricCell(label: "IMPULSE PEAK", value: String(format: "%.1f dB", plugin.peakImpulseDB))
            }

            if !compact {
                Button("Emit Acoustic Pulse & Measure") {
                    plugin.fireChirpMeasurement(context: context)
                }
                .font(.system(size: 12, weight: .bold))
                .frame(maxWidth: .infinity, minHeight: 38)
                .background(LabTheme.cobalt.opacity(0.14))
                .foregroundStyle(LabTheme.cobalt)
                .clipShape(RoundedRectangle(cornerRadius: 8))

                SparklineChartView(values: plugin.schroederCurveDB, color: LabTheme.teal, title: "SCHROEDER DECAY CURVE", unit: "dB")
            }
        }
    }
}
