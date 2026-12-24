import Combine
import Foundation
@preconcurrency import AVFoundation
import QuartzCore
import Darwin

@MainActor
final class PPGHeartRatePlugin: NSObject, ObservableObject {
    let id = "plugin.ppgHeartRate"

    var isRunning: Bool { isActive }

    @Published var isActive: Bool = false
    @Published var fingerDetected: Bool = false
    @Published var isExposureLocked: Bool = false
    @Published var captureFPS: Int = 30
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
    private nonisolated let tickLock = NSLock()
    private nonisolated(unsafe) var lastUITick: Double = 0
    private var fingerStableSince: Double? = nil
    private var clipDurationStart: Double? = nil
    weak var boundContext: SharedSensorContext?

    func toggle(context: SharedSensorContext) {
        if isActive { pause() } else { start(context: context) }
    }

    func start(context: SharedSensorContext) {
        boundContext = context
        sessionGeneration &+= 1
        let gen = sessionGeneration
        isWantingActive = true
        isExposureLocked = false
        fingerStableSince = nil
        clipDurationStart = nil
        bpm = nil
        rmssdMs = nil
        sdnnMs = nil
        lastRRMs = nil
        fingerDetected = false
        waveform = Array(repeating: 0, count: 90)
        dsp.reset()
        tickLock.lock(); lastUITick = 0; tickLock.unlock()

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
            ses.inputs.forEach { ses.removeInput($0) }
            ses.outputs.forEach { ses.removeOutput($0) }

            // .inputPriority prevents commitConfiguration/startRunning from overriding activeFormat
            ses.sessionPreset = .inputPriority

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

            // Choose smallest resolution supporting 60 fps (cuts HRV quantization in half vs 30 fps)
            var chosenFPS = 30
            var bestFormat: AVCaptureDevice.Format? = nil
            var bestPixels = Int32.max
            for fmt in cam.formats {
                let dims = CMVideoFormatDescriptionGetDimensions(fmt.formatDescription)
                let pixels = dims.width * dims.height
                let supports60 = fmt.videoSupportedFrameRateRanges.contains { $0.minFrameRate <= 60.0 && $0.maxFrameRate >= 60.0 }
                if supports60 && pixels < bestPixels && dims.width >= 320 {
                    bestPixels = pixels
                    bestFormat = fmt
                }
            }

            if (try? cam.lockForConfiguration()) != nil {
                if let bestFormat {
                    cam.activeFormat = bestFormat
                    let frameDur = CMTime(value: 1, timescale: 60)
                    cam.activeVideoMinFrameDuration = frameDur
                    cam.activeVideoMaxFrameDuration = frameDur
                    chosenFPS = 60
                }
                if cam.isExposureModeSupported(.continuousAutoExposure) {
                    cam.exposureMode = .continuousAutoExposure
                }
                if cam.isWhiteBalanceModeSupported(.continuousAutoWhiteBalance) {
                    cam.whiteBalanceMode = .continuousAutoWhiteBalance
                }
                if cam.isLockingFocusWithCustomLensPositionSupported {
                    cam.setFocusModeLocked(lensPosition: 0.0, completionHandler: nil)
                }
                if cam.isLowLightBoostSupported {
                    cam.automaticallyEnablesLowLightBoostWhenAvailable = false
                }
                cam.unlockForConfiguration()
            }

            let finalFPS = chosenFPS
            Task { @MainActor [weak self] in
                guard let self, self.sessionGeneration == gen, self.isWantingActive else {
                    SharedCameraQueue.queue.async {
                        _ = SharedTorchHelper.setTorch(on: false, level: 0, device: cam)
                        if ses.isRunning { ses.stopRunning() }
                    }
                    return
                }
                self.activeDevice = cam
                self.captureFPS = finalFPS
                self.isActive = true
                self.statusText = "Cover lens + torch lightly (\(finalFPS) fps)"
                self.boundContext?.setPluginActive(self.id, isActive: true)

                SharedCameraQueue.queue.async {
                    if !ses.isRunning { ses.startRunning() }
                    // Torch level 0.45 penetrates fingertips reliably across multi-lens iPhones
                    _ = SharedTorchHelper.setTorch(on: true, level: 0.45, device: cam)
                }
                // Re-assert torch after camera pipeline finishes spinning up
                SharedCameraQueue.queue.asyncAfter(deadline: .now() + 0.18) { [weak self] in
                    guard let self else { return }
                    Task { @MainActor in
                        guard self.sessionGeneration == gen, self.isWantingActive else { return }
                        SharedCameraQueue.queue.async {
                            if cam.torchMode != .on {
                                _ = SharedTorchHelper.setTorch(on: true, level: 0.45, device: cam)
                            }
                        }
                    }
                }
            }
        }
    }

    private func setExposureLock(_ locked: Bool) {
        guard isExposureLocked != locked, let cam = activeDevice else { return }
        isExposureLocked = locked
        SharedCameraQueue.queue.async {
            guard (try? cam.lockForConfiguration()) != nil else { return }
            defer { cam.unlockForConfiguration() }
            if locked {
                if cam.isExposureModeSupported(.locked) { cam.exposureMode = .locked }
                if cam.isWhiteBalanceModeSupported(.locked) { cam.whiteBalanceMode = .locked }
            } else {
                if cam.isExposureModeSupported(.continuousAutoExposure) { cam.exposureMode = .continuousAutoExposure }
                if cam.isWhiteBalanceModeSupported(.continuousAutoWhiteBalance) { cam.whiteBalanceMode = .continuousAutoWhiteBalance }
            }
        }
    }

    func pause() {
        sessionGeneration &+= 1
        isWantingActive = false
        isActive = false
        isExposureLocked = false
        fingerStableSince = nil
        clipDurationStart = nil
        let ses = session
        let dev = activeDevice
        activeDevice = nil
        SharedCameraQueue.queue.async {
            if let dev, (try? dev.lockForConfiguration()) != nil {
                if dev.isExposureModeSupported(.continuousAutoExposure) { dev.exposureMode = .continuousAutoExposure }
                if dev.isWhiteBalanceModeSupported(.continuousAutoWhiteBalance) { dev.whiteBalanceMode = .continuousAutoWhiteBalance }
                dev.unlockForConfiguration()
            }
            _ = SharedTorchHelper.setTorch(on: false, level: 0, device: dev)
            if ses.isRunning { ses.stopRunning() }
        }
        statusText = "PPG Standby"
        boundContext?.setPluginActive(id, isActive: false)
        boundContext?.releaseResources(ownerID: id)
    }

    func resume() {}
}

private nonisolated final class PPGDSPState: @unchecked Sendable {
    private let lock = NSLock()
    private var samples: [(t: Double, v: Double)] = []
    private var rrIntervalsMs: [Double] = []
    private var lastPeakTime: Double = 0
    private var prevFiltered: Double = 0
    private var prevPrevFiltered: Double = 0
    private var prevTime: Double = 0
    private var prevPrevTime: Double = 0
    private var dcMean: Double = 0
    private var missCount: Int = 0

    func reset() {
        lock.lock(); defer { lock.unlock() }
        samples.removeAll()
        rrIntervalsMs.removeAll()
        lastPeakTime = 0
        prevFiltered = 0
        prevPrevFiltered = 0
        prevTime = 0
        prevPrevTime = 0
        dcMean = 0
        missCount = 0
    }

    func process(
        redMean: Double,
        greenMean: Double,
        blueMean: Double,
        time: Double
    ) -> (finger: Bool, redMean: Double, wave: [Double], bpm: Int?, rmssd: Double?, sdnn: Double?, lastRR: Double?) {
        lock.lock(); defer { lock.unlock() }

        // Robust finger detection across dim, normal, and bright AE states
        let finger = (redMean > 55.0 && redMean > greenMean * 1.25 && redMean > blueMean * 1.30)
            || (redMean > 180.0 && (redMean - greenMean) > 35.0)

        guard finger else {
            missCount += 1
            // Allow brief <0.25s frame blips without wiping accumulated wave/RR history
            if missCount > 15 {
                samples.removeAll()
                rrIntervalsMs.removeAll()
                lastPeakTime = 0
                prevFiltered = 0
                prevPrevFiltered = 0
                prevTime = 0
                prevPrevTime = 0
                dcMean = 0
            }
            return (false, redMean, Array(repeating: 0, count: 90), nil, nil, nil, nil)
        }
        missCount = 0

        let dtFrame = (prevTime > 0 && time > prevTime && time - prevTime < 0.2) ? (time - prevTime) : (1.0 / 60.0)
        // True dt-adaptive bandpass: DC high-pass (~0.65 Hz, tau=0.24s) + smoothing low-pass (~3.8 Hz, tau=0.042s)
        let alphaDC = 1.0 - Darwin.exp(-dtFrame / 0.24)
        let alphaLP = 1.0 - Darwin.exp(-dtFrame / 0.042)

        if dcMean == 0 { dcMean = redMean }
        dcMean += alphaDC * (redMean - dcMean)
        let ac = -(redMean - dcMean)
        let filtered = prevFiltered + alphaLP * (ac - prevFiltered)

        samples.append((time, filtered))
        if samples.count > 360 { samples.removeFirst() }

        if samples.count > 30 && prevTime > 0 && prevPrevTime > 0 {
            let windowCount = min(samples.count, 90)
            let recent = samples.suffix(windowCount).map { abs($0.v) }
            let rms = Darwin.sqrt(recent.reduce(0) { $0 + $1 * $1 } / Double(max(1, recent.count)))

            if prevFiltered > prevPrevFiltered && prevFiltered > filtered && prevFiltered > rms * 0.65 {
                let denom = prevPrevFiltered - 2.0 * prevFiltered + filtered
                let deltaSamples = abs(denom) > 1e-9
                    ? max(-0.5, min(0.5, 0.5 * (prevPrevFiltered - filtered) / denom))
                    : 0.0
                let peakT = prevTime + deltaSamples * dtFrame

                if lastPeakTime > 0 {
                    let rr = peakT - lastPeakTime
                    if rr >= 0.36 && rr <= 1.65 {
                        let rrMs = rr * 1000.0
                        // Reject single-beat dicrotic/motion outliers once baseline is established
                        var accept = true
                        if rrIntervalsMs.count >= 4 {
                            let sorted = rrIntervalsMs.sorted()
                            let median = sorted[sorted.count / 2]
                            if abs(rrMs - median) > median * 0.45 {
                                accept = false
                            }
                        }
                        if accept {
                            rrIntervalsMs.append(rrMs)
                            if rrIntervalsMs.count > 24 { rrIntervalsMs.removeFirst() }
                            lastPeakTime = peakT
                        }
                    } else if rr > 1.65 {
                        lastPeakTime = peakT
                    }
                } else {
                    lastPeakTime = peakT
                }
            }
        }

        prevPrevFiltered = prevFiltered
        prevFiltered = filtered
        prevPrevTime = prevTime
        prevTime = time

        // Downsample recent ~3 s window to 90 sparkline points
        let strideStep = max(1, samples.count / 90)
        var wave: [Double] = []
        wave.reserveCapacity(90)
        for i in stride(from: max(0, samples.count - strideStep * 90), to: samples.count, by: strideStep) {
            wave.append(samples[i].v)
        }
        if wave.count < 90 { wave = Array(repeating: 0, count: 90 - wave.count) + wave }
        if wave.count > 90 { wave = Array(wave.suffix(90)) }

        var bpmOut: Int? = nil
        var rmssdOut: Double? = nil
        var sdnnOut: Double? = nil
        if rrIntervalsMs.count >= 3 {
            let recentRR = Array(rrIntervalsMs.suffix(12))
            let sortedRR = recentRR.sorted()
            let medianRR = sortedRR[sortedRR.count / 2]
            bpmOut = Int((60000.0 / medianRR).rounded())

            let meanRR = rrIntervalsMs.reduce(0, +) / Double(rrIntervalsMs.count)
            let variance = rrIntervalsMs.reduce(0) { $0 + pow($1 - meanRR, 2) } / Double(max(1, rrIntervalsMs.count - 1))
            sdnnOut = Darwin.sqrt(variance)
            var sqDiffSum = 0.0
            for i in 1..<rrIntervalsMs.count {
                let d = rrIntervalsMs[i] - rrIntervalsMs[i - 1]
                sqDiffSum += d * d
            }
            rmssdOut = Darwin.sqrt(sqDiffSum / Double(rrIntervalsMs.count - 1))
        }
        return (true, redMean, wave, bpmOut, rmssdOut, sdnnOut, rrIntervalsMs.last)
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

        let xStep = max(2, w / 64)
        let yStep = max(2, h / 64)
        var rSum = 0.0, gSum = 0.0, bSum = 0.0, count = 0
        for y in stride(from: h / 4, to: (3 * h) / 4, by: yStep) {
            let row = base.advanced(by: y * strideBytes)
            for x in stride(from: w / 4, to: (3 * w) / 4, by: xStep) {
                let off = x * 4
                bSum += Double(row[off])
                gSum += Double(row[off + 1])
                rSum += Double(row[off + 2])
                count += 1
            }
        }
        let rMean = rSum / Double(max(1, count))
        let gMean = gSum / Double(max(1, count))
        let bMean = bSum / Double(max(1, count))
        let pts = CMTimeGetSeconds(CMSampleBufferGetPresentationTimeStamp(sampleBuffer))
        let time = pts.isFinite && pts > 0 ? pts : CACurrentMediaTime()
        let result = dsp.process(redMean: rMean, greenMean: gMean, blueMean: bMean, time: time)

        tickLock.lock()
        let shouldPublish = (time - lastUITick >= 0.065 || lastUITick == 0)
        if shouldPublish { lastUITick = time }
        tickLock.unlock()
        guard shouldPublish else { return }

        Task { @MainActor [weak self] in
            guard let self, self.isActive else { return }
            self.fingerDetected = result.finger
            self.waveform = result.wave
            self.bpm = result.bpm
            self.rmssdMs = result.rmssd
            self.sdnnMs = result.sdnn
            self.lastRRMs = result.lastRR

            if !result.finger {
                self.fingerStableSince = nil
                self.clipDurationStart = nil
                self.setExposureLock(false)
                self.statusText = "Waiting for fingertip over lens & flash..."
            } else {
                if !self.isExposureLocked {
                    if result.redMean >= 75.0 && result.redMean <= 248.0 {
                        if self.fingerStableSince == nil { self.fingerStableSince = time }
                        if let t0 = self.fingerStableSince, time - t0 >= 1.0 {
                            self.setExposureLock(true)
                        }
                    } else {
                        self.fingerStableSince = nil
                    }
                } else {
                    if result.redMean > 253.0 || result.redMean < 65.0 {
                        if self.clipDurationStart == nil { self.clipDurationStart = time }
                        if let c0 = self.clipDurationStart, time - c0 >= 1.0 {
                            self.fingerStableSince = nil
                            self.clipDurationStart = nil
                            self.setExposureLock(false)
                        }
                    } else {
                        self.clipDurationStart = nil
                    }
                }

                let lockTag = self.isExposureLocked ? "AE Lock · \(self.captureFPS) fps" : "Settling AE..."
                self.statusText = result.bpm != nil ? "Pulse locked (\(lockTag))" : "Stabilizing wave (\(lockTag))"
            }
        }
    }
}
