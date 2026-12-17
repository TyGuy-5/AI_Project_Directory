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

    let infoOverview = "Illuminates fingertip capillaries with the rear torch at low power and extracts the 30 Hz red-channel optical pulse wave plethysmogram (PPG). Detects systolic peaks to compute live BPM and beat-to-beat heart rate variability (RMSSD & SDNN)."
    let hardwareSource = "Rear Wide Camera (30 fps Red Channel) | Low-Power Torch | Bandpass Peak Detector"
    let usageTips = "Gently cover the main rear camera lens and flash with your fingertip without pressing too hard (excess pressure restricts capillary blood flow). Hold steady for 8-12 seconds."

    @Published var isActive: Bool = false
    @Published var fingerDetected: Bool = false
    @Published var bpm: Int? = nil
    @Published var rmssdMs: Double? = nil
    @Published var sdnnMs: Double? = nil
    @Published var lastRRMs: Double? = nil
    @Published var statusText: String = "Place fingertip over lens & flash"
    @Published var waveform: [Double] = Array(repeating: 0, count: 90)

    private let session = AVCaptureSession()
    private let queue = DispatchQueue(label: "com.sensorhub.ppg", qos: .userInitiated)
    private var device: AVCaptureDevice?
    private nonisolated let dsp = PPGDSPState()

    func toggle(context: SharedSensorContext) {
        if isActive { pause() } else { start(context: context) }
    }

    func start(context: SharedSensorContext) {
        context.pauseConflictingCameras()
        dsp.reset()
        AVCaptureDevice.requestAccess(for: .video) { granted in
            Task { @MainActor [weak self] in
                guard let self, granted else { return }
                self.configureSession()
            }
        }
    }

    private func configureSession() {
        let ses = session
        queue.async { [weak self] in
            guard let self else { return }
            ses.beginConfiguration()
            ses.sessionPreset = .cif352x288
            ses.inputs.forEach { ses.removeInput($0) }
            ses.outputs.forEach { ses.removeOutput($0) }

            if let cam = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
               let input = try? AVCaptureDeviceInput(device: cam),
               ses.canAddInput(input) {
                ses.addInput(input)
                Task { @MainActor [weak self] in self?.device = cam }
                try? cam.lockForConfiguration()
                if cam.hasTorch {
                    try? cam.setTorchModeOn(level: 0.16)
                }
                cam.unlockForConfiguration()
            }

            let out = AVCaptureVideoDataOutput()
            out.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_32BGRA]
            out.alwaysDiscardsLateVideoFrames = true
            out.setSampleBufferDelegate(self, queue: self.queue)
            if ses.canAddOutput(out) { ses.addOutput(out) }
            ses.commitConfiguration()
            ses.startRunning()
            Task { @MainActor [weak self] in
                self?.isActive = true
                self?.statusText = "Cover lens + torch lightly with fingertip"
            }
        }
    }

    func pause() {
        let ses = session
        let dev = device
        queue.async {
            if let dev {
                try? dev.lockForConfiguration()
                if dev.hasTorch { dev.torchMode = .off }
                dev.unlockForConfiguration()
            }
            if ses.isRunning { ses.stopRunning() }
        }
        isActive = false
        statusText = "PPG Standby"
    }

    func resume() {}

    func makeBody(compact: Bool, context: SharedSensorContext) -> AnyView {
        AnyView(PPGHeartRateView(plugin: self, context: context, compact: compact))
    }
}

private nonisolated final class PPGDSPState: @unchecked Sendable {
    private let lock = NSLock()
    private var samples: [(t: Double, v: Double)] = []
    private var rrIntervalsMs: [Double] = []
    private var lastPeakTime: Double = 0
    private var prevFiltered: Double = 0
    private var prevPrevFiltered: Double = 0
    private var dcMean: Double = 0

    func reset() {
        lock.lock(); defer { lock.unlock() }
        samples.removeAll()
        rrIntervalsMs.removeAll()
        lastPeakTime = 0
        prevFiltered = 0
        prevPrevFiltered = 0
        dcMean = 0
    }

    func process(redMean: Double, greenMean: Double, time: Double) -> (finger: Bool, wave: [Double], bpm: Int?, rmssd: Double?, sdnn: Double?, lastRR: Double?) {
        lock.lock(); defer { lock.unlock() }
        let finger = redMean > 130.0 && redMean > greenMean * 1.45
        guard finger else {
            samples.removeAll()
            return (false, Array(repeating: 0, count: 90), nil, nil, nil, nil)
        }

        if dcMean == 0 { dcMean = redMean }
        dcMean = dcMean * 0.92 + redMean * 0.08
        let ac = -(redMean - dcMean) // inverted absorbance correlates with systolic peak
        let filtered = 0.65 * prevFiltered + 0.35 * ac

        samples.append((time, filtered))
        if samples.count > 180 { samples.removeFirst() }

        // Peak detection with refractory period (0.35s => max 171 BPM)
        if samples.count > 12 {
            let recent = samples.suffix(45).map { abs($0.v) }
            let rms = Darwin.sqrt(recent.reduce(0) { $0 + $1 * $1 } / Double(max(1, recent.count)))
            if prevFiltered > prevPrevFiltered && prevFiltered > filtered && prevFiltered > rms * 0.65 {
                if lastPeakTime > 0 {
                    let dt = time - lastPeakTime
                    if dt >= 0.35 && dt <= 1.65 {
                        let rr = dt * 1000.0
                        rrIntervalsMs.append(rr)
                        if rrIntervalsMs.count > 24 { rrIntervalsMs.removeFirst() }
                        lastPeakTime = time
                    } else if dt > 1.65 {
                        lastPeakTime = time
                    }
                } else {
                    lastPeakTime = time
                }
            }
        }
        prevPrevFiltered = prevFiltered
        prevFiltered = filtered

        var wave = samples.suffix(90).map { $0.v }
        if wave.count < 90 {
            wave = Array(repeating: 0, count: 90 - wave.count) + wave
        }

        var bpmOut: Int? = nil
        var rmssdOut: Double? = nil
        var sdnnOut: Double? = nil
        if rrIntervalsMs.count >= 3 {
            let meanRR = rrIntervalsMs.reduce(0, +) / Double(rrIntervalsMs.count)
            bpmOut = Int((60000.0 / meanRR).rounded())
            let variance = rrIntervalsMs.reduce(0) { $0 + pow($1 - meanRR, 2) } / Double(rrIntervalsMs.count)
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

        var rSum = 0.0, gSum = 0.0
        var count = 0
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
        let now = CACurrentMediaTime()
        let result = dsp.process(redMean: rMean, greenMean: gMean, time: now)

        Task { @MainActor [weak self] in
            guard let self else { return }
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
                        .foregroundStyle(plugin.fingerDetected ? LabTheme.crimson : LabTheme.primaryText)
                    Text(plugin.statusText)
                        .font(.system(size: 11))
                        .foregroundStyle(LabTheme.secondaryText)
                        .lineLimit(1)
                }
                Spacer()
                Button(plugin.isActive ? "Stop" : "Measure") { plugin.toggle(context: context) }
                    .font(.system(size: 12, weight: .bold))
                    .padding(.horizontal, 12)
                    .frame(minHeight: 38)
                    .background(plugin.isActive ? LabTheme.crimson.opacity(0.14) : LabTheme.crimson.opacity(0.10))
                    .foregroundStyle(LabTheme.crimson)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
            }

            HStack(spacing: 10) {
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
