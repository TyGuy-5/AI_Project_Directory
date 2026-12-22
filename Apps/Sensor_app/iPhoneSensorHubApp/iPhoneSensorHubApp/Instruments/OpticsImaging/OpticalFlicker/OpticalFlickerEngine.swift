import Combine
import Foundation
@preconcurrency import AVFoundation
import Accelerate
import QuartzCore
import Darwin

@MainActor
final class OpticalFlickerPlugin: NSObject, ObservableObject, AVCaptureVideoDataOutputSampleBufferDelegate {
    let id = "plugin.opticalFlicker"
    var isRunning: Bool { isActive }

    @Published var isActive: Bool = false
    @Published var flickerFreqHz: Double = 0
    @Published var modulationDepthPct: Double = 0
    @Published var flickerIndex: Double = 0
    @Published var riskRating: String = "Idle"
    @Published var sensorReadoutMs: Double = 4.0 // Calibratable scanout time (typically 3.8–4.2 ms @ 240 fps, 8–12 ms @ 60 fps)
    @Published var activeFrameRate: Double = 60
    @Published var scanlineWave: [Double] = Array(repeating: 0.5, count: 64)
    @Published var statusText: String = "Optical Flicker / PWM Meter Standby"

    private var session: AVCaptureSession?
    private let videoQueue = DispatchQueue(label: "com.sensorhub.flicker", qos: .userInitiated)
    private var sessionGen: Int = 0
    private nonisolated let lock = NSLock()
    private nonisolated(unsafe) var readoutMsMirror: Double = 4.0
    private nonisolated(unsafe) var lastUITick: CFTimeInterval = 0
    weak var boundContext: SharedSensorContext?

    func syncReadoutMs() {
        lock.lock()
        readoutMsMirror = sensorReadoutMs
        lock.unlock()
    }

    func toggle(context: SharedSensorContext) {
        boundContext = context
        if isActive { pause() } else { start(context: context) }
    }

    func start(context: SharedSensorContext) {
        boundContext = context
        sessionGen &+= 1
        let gen = sessionGen
        context.acquireResources([.camera], ownerID: id, label: "Flicker / PWM") { [weak self] in
            self?.pause()
        }

        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            configureSession(gen: gen)
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { granted in
                Task { @MainActor [weak self] in
                    guard let self, self.sessionGen == gen else { return }
                    if granted { self.configureSession(gen: gen) }
                    else {
                        self.statusText = "Camera permission denied"
                        self.boundContext?.releaseResources(ownerID: self.id)
                    }
                }
            }
        default:
            statusText = "Enable Camera access in Settings"
            context.releaseResources(ownerID: id)
        }
    }

    private func configureSession(gen: Int) {
        let ses = AVCaptureSession()
        session = ses

        SharedCameraQueue.queue.async { [weak self] in
            guard let self else { return }
            ses.beginConfiguration()
            guard let dev = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
                  let input = try? AVCaptureDeviceInput(device: dev),
                  ses.canAddInput(input) else {
                ses.commitConfiguration()
                Task { @MainActor [weak self] in self?.pause(); self?.statusText = "Rear camera unavailable" }
                return
            }
            ses.addInput(input)

            // Pick highest-FPS format (up to 240 fps) for tightest, most predictable rolling-shutter readout time
            var chosenFPS: Double = 60
            var bestFormat: AVCaptureDevice.Format? = nil
            for fmt in dev.formats {
                let dims = CMVideoFormatDescriptionGetDimensions(fmt.formatDescription)
                guard dims.height >= 480 && dims.height <= 1080 else { continue }
                for range in fmt.videoSupportedFrameRateRanges where range.maxFrameRate > chosenFPS && range.maxFrameRate <= 240 {
                    chosenFPS = range.maxFrameRate
                    bestFormat = fmt
                }
            }

            if (try? dev.lockForConfiguration()) != nil {
                if let bestFormat {
                    dev.activeFormat = bestFormat
                    let frameDur = CMTime(value: 1, timescale: CMTimeScale(chosenFPS))
                    dev.activeVideoMinFrameDuration = frameDur
                    dev.activeVideoMaxFrameDuration = frameDur
                }
                // Short shutter freezes rolling-shutter PWM stripes cleanly
                let targetShutter = CMTimeMakeWithSeconds(1.0 / 4000.0, preferredTimescale: 1_000_000)
                let minDur = dev.activeFormat.minExposureDuration
                let clampedDur = CMTimeMaximum(minDur, targetShutter)
                let iso = Swift.min(dev.activeFormat.maxISO, Swift.max(dev.activeFormat.minISO, 400))
                dev.setExposureModeCustom(duration: clampedDur, iso: iso)
                dev.unlockForConfiguration()
            }

            let out = AVCaptureVideoDataOutput()
            out.videoSettings = [kCVPixelBufferPixelFormatTypeKey as String: kCVPixelFormatType_420YpCbCr8BiPlanarFullRange]
            out.alwaysDiscardsLateVideoFrames = true
            out.setSampleBufferDelegate(self, queue: self.videoQueue)
            if ses.canAddOutput(out) { ses.addOutput(out) }
            ses.commitConfiguration()

            let defaultReadout = chosenFPS >= 200 ? 3.9 : (chosenFPS >= 110 ? 7.8 : 11.5)
            self.lock.lock()
            self.readoutMsMirror = defaultReadout
            self.lock.unlock()

            Task { @MainActor [weak self] in
                guard let self, self.sessionGen == gen, self.session === ses else { return }
                self.activeFrameRate = chosenFPS
                self.sensorReadoutMs = defaultReadout
                self.isActive = true
                self.statusText = String(format: "Rolling-Shutter FFT @ %.0f fps (1/4000s)", chosenFPS)
                self.boundContext?.setPluginActive(self.id, isActive: true)
                SharedCameraQueue.queue.async { ses.startRunning() }
            }
        }
    }

    func pause() {
        sessionGen &+= 1
        isActive = false
        if let ses = session {
            session = nil
            SharedCameraQueue.queue.async { if ses.isRunning { ses.stopRunning() } }
        }
        statusText = "Optical Flicker / PWM Meter Standby"
        riskRating = "Idle"
        boundContext?.setPluginActive(id, isActive: false)
        boundContext?.releaseResources(ownerID: id)
    }

    func resume() {}

    nonisolated func captureOutput(_ output: AVCaptureOutput, didOutput sampleBuffer: CMSampleBuffer, from connection: AVCaptureConnection) {
        let now = CACurrentMediaTime()
        lock.lock()
        guard now - lastUITick >= 0.10 else { lock.unlock(); return }
        lastUITick = now
        let readoutSec = Swift.max(0.001, readoutMsMirror / 1000.0)
        lock.unlock()

        guard let pb = CMSampleBufferGetImageBuffer(sampleBuffer) else { return }
        CVPixelBufferLockBaseAddress(pb, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(pb, .readOnly) }

        let w = CVPixelBufferGetWidthOfPlane(pb, 0)
        let h = CVPixelBufferGetHeightOfPlane(pb, 0)
        let strideBytes = CVPixelBufferGetBytesPerRowOfPlane(pb, 0)
        guard h >= 256, w >= 64,
              let base = CVPixelBufferGetBaseAddressOfPlane(pb, 0)?.assumingMemoryBound(to: UInt8.self) else { return }

        // Collapse center vertical band horizontally into 1D scanline brightness (Y plane)
        let x0 = w / 3
        let x1 = (2 * w) / 3
        let xStep = Swift.max(1, (x1 - x0) / 32)
        var rows = [Float](repeating: 0, count: h)
        for y in 0..<h {
            let rowPtr = base.advanced(by: y * strideBytes)
            var sum: Float = 0
            var cnt: Float = 0
            for x in stride(from: x0, to: x1, by: xStep) {
                sum += Float(rowPtr[x])
                cnt += 1
            }
            rows[y] = (sum / Swift.max(1, cnt)) / 255.0
        }

        // Modulation depth & IEEE 1789 flicker index
        var minV: Float = 1, maxV: Float = 0, meanV: Float = 0
        vDSP_minv(rows, 1, &minV, vDSP_Length(h))
        vDSP_maxv(rows, 1, &maxV, vDSP_Length(h))
        vDSP_meanv(rows, 1, &meanV, vDSP_Length(h))
        let modDepth = (maxV + minV) > 0.04 ? Double((maxV - minV) / (maxV + minV)) * 100.0 : 0.0
        var aboveArea: Double = 0, totalArea: Double = 0
        for v in rows {
            totalArea += Double(v)
            if v > meanV { aboveArea += Double(v - meanV) }
        }
        let fIndex = totalArea > 1e-4 ? aboveArea / totalArea : 0.0

        // 512-pt FFT on scanline vector (effective sample rate = h / readoutSec)
        let fftN = 512
        let log2n = vDSP_Length(9)
        let half = fftN / 2
        let startY = (h - fftN) / 2
        var signal = Array(rows[startY..<(startY + fftN)])
        var negMean = -meanV
        vDSP_vsadd(signal, 1, &negMean, &signal, 1, vDSP_Length(fftN))
        var hann = [Float](repeating: 0, count: fftN)
        vDSP_hann_window(&hann, vDSP_Length(fftN), Int32(vDSP_HANN_NORM))
        vDSP_vmul(signal, 1, hann, 1, &signal, 1, vDSP_Length(fftN))

        var real = [Float](repeating: 0, count: half)
        var imag = [Float](repeating: 0, count: half)
        var mags = [Float](repeating: 0, count: half)
        if let setup = vDSP_create_fftsetup(log2n, FFTRadix(kFFTRadix2)) {
            real.withUnsafeMutableBufferPointer { rp in
                imag.withUnsafeMutableBufferPointer { ip in
                    var split = DSPSplitComplex(realp: rp.baseAddress!, imagp: ip.baseAddress!)
                    signal.withUnsafeBufferPointer { sp in
                        sp.baseAddress?.withMemoryRebound(to: DSPComplex.self, capacity: half) { cp in
                            vDSP_ctoz(cp, 2, &split, 1, vDSP_Length(half))
                        }
                    }
                    vDSP_fft_zrip(setup, &split, 1, log2n, FFTDirection(FFT_FORWARD))
                    vDSP_zvmags(&split, 1, &mags, 1, vDSP_Length(half))
                }
            }
            vDSP_destroy_fftsetup(setup)
        }

        let lineFs = Double(h) / readoutSec
        var bestK = 2
        var bestVal: Float = 0
        for k in 2..<(half - 1) where mags[k] > bestVal {
            bestVal = mags[k]; bestK = k
        }
        let a = Darwin.logf(Swift.max(mags[bestK - 1], 1e-12))
        let b = Darwin.logf(Swift.max(mags[bestK], 1e-12))
        let c = Darwin.logf(Swift.max(mags[bestK + 1], 1e-12))
        let denom = a - 2.0 * b + c
        let delta = abs(denom) > 1e-6 ? Swift.max(-0.5, Swift.min(0.5, 0.5 * (a - c) / denom)) : 0
        let estHz = modDepth > 4.0 ? (Double(bestK) + Double(delta)) * lineFs / Double(fftN) : 0.0

        // IEEE 1789-2015 NOEL / Low-Risk classification
        let risk: String
        if modDepth < 4.0 || estHz >= 3125.0 {
            risk = "Flicker-Free (NOEL)"
        } else if modDepth <= 0.08 * estHz {
            risk = "Low Risk (IEEE 1789)"
        } else {
            risk = "High Flicker Risk"
        }

        var wave = [Double](repeating: 0, count: 64)
        for i in 0..<64 { wave[i] = Double(rows[(i * h) / 64]) }

        Task { @MainActor [weak self] in
            guard let self, self.isActive else { return }
            self.flickerFreqHz = estHz
            self.modulationDepthPct = modDepth
            self.flickerIndex = fIndex
            self.riskRating = risk
            self.scanlineWave = wave
        }
    }
}

extension OpticalFlickerPlugin {
    var bridgeSummary: String {
        String(
            format: "── Optical Flicker / PWM Analyzer ──\n• Status: %@\n• Dominant Flicker: %.1f Hz | Mod Depth: %.1f%%\n• Flicker Index: %.3f | Rating: %@",
            statusText,
            flickerFreqHz,
            modulationDepthPct,
            flickerIndex,
            riskRating
        )
    }
}
