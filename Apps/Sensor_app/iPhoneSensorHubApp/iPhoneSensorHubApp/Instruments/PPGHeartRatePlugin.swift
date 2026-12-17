import SwiftUI
import Combine
import Foundation
@preconcurrency import AVFoundation
import QuartzCore
import Darwin

@MainActor
final class PPGHeartRatePlugin: NSObject, InstrumentPlugin, ObservableObject {
    let id = "plugin.ppgHeartRate"
    let title = "Camera PPG Heart Rate & HRV"
    let subtitle = "Photoplethysmography BPM, RR intervals & RMSSD variability"
    let icon = "heart.text.square"
    let accent = LabTheme.crimson
    let category = InstrumentCategory.opticsVision

    let infoOverview = "Illuminates fingertip capillaries with the rear torch at low power and extracts the red-channel optical pulse wave plethysmogram (PPG) using presentation timestamps and sample-corrected SDNN/RMSSD HRV metrics."
    let hardwareSource = "Rear Wide Camera (Red Channel) | Low-Power Torch | Bandpass Peak Detector"
    let usageTips = "Gently cover the main rear camera lens and flash with your fingertip without pressing hard. Hold steady for 8–12 seconds."
    var shouldResumeAfterMasterPause: Bool { false }
    var isRunning: Bool { isActive }

    @Published var isActive: Bool = false
    @Published var fingerDetected: Bool = false
    @Published var bpm: Int? = nil
    @Published var rmssdMs: Double? = nil
    @Published var sdnnMs: Double? = nil
    @Published var lastRRMs: Double? = nil
    @Published var statusText: String = "Place fingertip over lens & flash"
    @Published var waveform: [Double] = Array(repeating: 0, count: 90)

    private let session = AVCaptureSession()
    private let videoQueue = DispatchQueue(label: "com.sensorhub.ppg", qos: .userInitiated)
    private var activeDevice: AVCaptureDevice?
    private var sessionGeneration: Int = 0
    private var isWantingActive: Bool = false
    private nonisolated let dsp = PPGDSPState()
    private nonisolated(unsafe) var lastUITick: Double = 0
    private weak var boundContext: SharedSensorContext?

    func toggle(context: SharedSensorContext) {
        if isActive { pause() } else { start(context: context) }
    }

    func start(context: SharedSensorContext) {
        boundContext = context
        sessionGeneration &+= 1
        let gen = sessionGeneration
        isWantingActive = true
        dsp.reset()
        // Claim BOTH camera and torch under one ownerID so they don't evict each other.
        context.acquireResources([.camera, .torch], ownerID: id, label: "PPG Heart Rate") { [weak self] in
            self?.pause()
        }

        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            configureSession(generation: gen)
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { granted in
                Task { @MainActor [weak self] in
                    guard let self, self.sessionGeneration == gen, self.isWantingActive else { return }
                    if granted {
                        self.configureSession(generation: gen)
                    } else {
                        self.statusText = "Camera permission denied"
                        self.isWantingActive = false
                        self.boundContext?.releaseResources(ownerID: self.id)
                    }
                }
            }
        default:
            statusText = "Enable Camera access in Settings"
            isWantingActive = false
            context.releaseResources(ownerID: id)
        }
    }

    private func configureSession(generation gen: Int) {
        let ses = session
        SharedCameraQueue.queue.async { [weak self] in
            guard let self else { return }
            ses.beginConfiguration()
            ses.sessionPreset = .cif352x288
            ses.inputs.forEach { ses.removeInput($0) }
            ses.outputs.forEach { ses.removeOutput($0) }

            guard let cam = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
                  let input = try? AVCaptureDeviceInput(device: cam),
                  ses.canAddInput(input) else {
                ses.commitConfiguration()
                Task { @MainActor [weak self] in
                    guard let self, self.sessionGeneration == gen else { return }
                    self.statusText = "Rear camera unavailable"
                    self.pause()
                }
                return
            }
            ses.addInput(input)

            let out = AVCaptureVideoDataOutput()
            out.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]
            out.alwaysDiscardsLateVideoFrames = true
            out.setSampleBufferDelegate(self, queue: self.videoQueue)
            if ses.canAddOutput(out) { ses.addOutput(out) }
            ses.commitConfiguration()

            Task { @MainActor [weak self] in
                guard let self, self.sessionGeneration == gen, self.isWantingActive else {
                    SharedCameraQueue.queue.async {
                        _ = SharedTorchHelper.setTorch(on: false, level: 0, device: cam)
                        if ses.isRunning { ses.stopRunning() }
                    }
                    return
                }
                self.activeDevice = cam
                self.isActive = true
                self.statusText = "Cover lens + torch lightly with fingertip"
                self.boundContext?.setPluginActive(self.id, isActive: true)

                SharedCameraQueue.queue.async {
                    if !ses.isRunning { ses.startRunning() }
                    _ = SharedTorchHelper.setTorch(on: true, level: 0.16, device: cam)
                }
            }
        }
    }

    func pause() {
        sessionGeneration &+= 1
        isWantingActive = false
        isActive = false
        let ses = session
        let dev = activeDevice
        activeDevice = nil
        SharedCameraQueue.queue.async {
            _ = SharedTorchHelper.setTorch(on: false, level: 0, device: dev)
            if ses.isRunning { ses.stopRunning() }
        }
        statusText = "PPG Standby"
        boundContext?.setPluginActive(id, isActive: false)
        boundContext?.releaseResources(ownerID: id)
    }

    func resume() {}

    func makeBody(compact: Bool, context: SharedSensorContext) -> AnyView {
        boundContext = context
        return AnyView(PPGHeartRateView(plugin: self, context: context, compact: compact))
    }
}

private nonisolated final class PPGDSPState: @unchecked Sendable {
    private let lock = NSLock()
    private var samples: [(t: Double, v: Double)] = []
    private var rrIntervalsMs: [Double] = []
    private var lastPeakTime: Double = 0
    private var prevFiltered: Double = 0
    private var prevPrevFiltered: Double = 0
    private var prevTime: Double = 0
    private var dcMean: Double = 0

    func reset() {
        lock.lock(); defer { lock.unlock() }
        samples.removeAll()
        rrIntervalsMs.removeAll()
        lastPeakTime = 0
        prevFiltered = 0
        prevPrevFiltered = 0
        prevTime = 0
        dcMean = 0
    }

    func process(redMean: Double, greenMean: Double, time: Double) -> (finger: Bool, wave: [Double], bpm: Int?, rmssd: Double?, sdnn: Double?, lastRR: Double?) {
        lock.lock(); defer { lock.unlock() }
        let finger = redMean > 100.0 && redMean > greenMean * 1.35
        guard finger else {
            // Reset ALL beat-detection state when finger lifts so stale intervals never pollute next run.
            samples.removeAll()
            rrIntervalsMs.removeAll()
            lastPeakTime = 0
            prevFiltered = 0
            prevPrevFiltered = 0
            prevTime = 0
            dcMean = 0
            return (false, Array(repeating: 0, count: 90), nil, nil, nil, nil)
        }

        if dcMean == 0 { dcMean = redMean }
        dcMean = dcMean * 0.92 + redMean * 0.08
        let ac = -(redMean - dcMean)
        let filtered = 0.65 * prevFiltered + 0.35 * ac

        samples.append((time, filtered))
        if samples.count > 180 { samples.removeFirst() }

        if samples.count > 12 && prevTime > 0 {
            let recent = samples.suffix(45).map { abs($0.v) }
            let rms = Darwin.sqrt(recent.reduce(0) { $0 + $1 * $1 } / Double(max(1, recent.count)))
            if prevFiltered > prevPrevFiltered && prevFiltered > filtered && prevFiltered > rms * 0.65 {
                let peakT = prevTime
                if lastPeakTime > 0 {
                    let dt = peakT - lastPeakTime
                    if dt >= 0.35 && dt <= 1.65 {
                        rrIntervalsMs.append(dt * 1000.0)
                        if rrIntervalsMs.count > 24 { rrIntervalsMs.removeFirst() }
                        lastPeakTime = peakT
                    } else if dt > 1.65 {
                        lastPeakTime = peakT
                    }
                } else {
                    lastPeakTime = peakT
                }
            }
        }
        prevPrevFiltered = prevFiltered
        prevFiltered = filtered
        prevTime = time

        var wave = samples.suffix(90).map { $0.v }
        if wave.count < 90 { wave = Array(repeating: 0, count: 90 - wave.count) + wave }

        var bpmOut: Int? = nil
        var rmssdOut: Double? = nil
        var sdnnOut: Double? = nil
        if rrIntervalsMs.count >= 3 {
            let meanRR = rrIntervalsMs.reduce(0, +) / Double(rrIntervalsMs.count)
            bpmOut = Int((60000.0 / meanRR).rounded())
            // Sample variance (N - 1) for unbiased SDNN
            let variance = rrIntervalsMs.reduce(0) { $0 + pow($1 - meanRR, 2) } / Double(max(1, rrIntervalsMs.count - 1))
            sdnnOut = Darwin.sqrt(variance)
            var sqDiffSum = 0.0
            for i in 1..<rrIntervalsMs.count {
                let d = rrIntervalsMs[i] - rrIntervalsMs[i - 1]
                sqDiffSum += d * d
            }
            rmssdOut = Darwin.sqrt(sqDiffSum / Double(rrIntervalsMs.count - 1))
        }
        return (true, wave, bpmOut, rmssdOut, sdnnOut, rrIntervalsMs.last)
    }
}

extension PPGHeartRatePlugin: AVCaptureVideoDataOutputSampleBufferDelegate {
    nonisolated func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        guard let pb = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        CVPixelBufferLockBaseAddress(pb, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(pb, .readOnly) }

        let w = CVPixelBufferGetWidth(pb)
        let h = CVPixelBufferGetHeight(pb)
        let strideBytes = CVPixelBufferGetBytesPerRow(pb)
        guard let base = CVPixelBufferGetBaseAddress(pb)?.assumingMemoryBound(to: UInt8.self) else { return }

        var rSum = 0.0, gSum = 0.0, count = 0
        for y in stride(from: h / 4, to: (3 * h) / 4, by: 4) {
            let row = base.advanced(by: y * strideBytes)
            for x in stride(from: w / 4, to: (3 * w) / 4, by: 4) {
                let off = x * 4
                gSum += Double(row[off + 1])
                rSum += Double(row[off + 2])
                count += 1
            }
        }
        let rMean = rSum / Double(max(1, count))
        let gMean = gSum / Double(max(1, count))
        let pts = CMTimeGetSeconds(CMSampleBufferGetPresentationTimeStamp(sampleBuffer))
        let time = pts.isFinite && pts > 0 ? pts : CACurrentMediaTime()
        let result = dsp.process(redMean: rMean, greenMean: gMean, time: time)

        // Throttle SwiftUI updates to ~15 Hz
        guard time - lastUITick >= 0.065 || lastUITick == 0 else { return }
        lastUITick = time

        Task { @MainActor [weak self] in
            guard let self, self.isActive else { return }
            self.fingerDetected = result.finger
            self.waveform = result.wave
            self.bpm = result.bpm
            self.rmssdMs = result.rmssd
            self.sdnnMs = result.sdnn
            self.lastRRMs = result.lastRR
            if !result.finger {
                self.statusText = "Waiting for fingertip over lens & flash..."
            } else if result.bpm != nil {
                self.statusText = "Pulse waveform locked"
            } else {
                self.statusText = "Stabilizing pulse wave..."
            }
        }
    }
}

private struct PPGHeartRateView: View {
    @ObservedObject var plugin: PPGHeartRatePlugin
    @ObservedObject var context: SharedSensorContext
    let compact: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(plugin.bpm.map { "\($0) BPM" } ?? "-- BPM")
                        .font(.system(size: 20, weight: .bold, design: .monospaced))
                        .monospacedDigit()
                        .foregroundStyle(plugin.fingerDetected ? LabTheme.crimson : LabTheme.primaryText)
                    Text(plugin.statusText)
                        .font(.system(size: 11))
                        .foregroundStyle(LabTheme.secondaryText)
                        .lineLimit(1)
                }
                Spacer()
                Button(plugin.isActive ? "Stop" : "Measure") { plugin.toggle(context: context) }
                    .buttonStyle(LabActionButtonStyle(color: LabTheme.crimson, isActive: plugin.isActive))
            }

            HStack(spacing: 8) {
                MetricCell(label: "LAST RR", value: plugin.lastRRMs.map { String(format: "%.0f ms", $0) } ?? "--")
                MetricCell(label: "HRV RMSSD", value: plugin.rmssdMs.map { String(format: "%.1f ms", $0) } ?? "--")
                MetricCell(label: "SDNN", value: plugin.sdnnMs.map { String(format: "%.1f ms", $0) } ?? "--")
            }

            if !compact {
                SparklineChartView(values: plugin.waveform, color: LabTheme.crimson, title: "OPTICAL PPG WAVEFORM", unit: "ac")
            }
        }
    }
}
