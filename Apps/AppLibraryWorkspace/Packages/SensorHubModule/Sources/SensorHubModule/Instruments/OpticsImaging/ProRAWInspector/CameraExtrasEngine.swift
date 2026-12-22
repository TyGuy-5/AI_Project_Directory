import Foundation
import Combine
@preconcurrency import AVFoundation
import CoreImage
import ImageIO
import Photos
import UIKit
import UniformTypeIdentifiers

struct EXIFMetadataRow: Identifiable, Sendable {
    let id: String
    let section: String
    let key: String
    let value: String
}

@MainActor
final class CameraExtrasManager: NSObject, ObservableObject, AVCapturePhotoCaptureDelegate {
    // ProRAW / DNG Inspector state
    @Published var preferAppleProRAW: Bool = true
    @Published var proRAWSupported: Bool = false
    @Published var saveDNGToPhotos: Bool = false
    @Published var isCapturingRAW: Bool = false
    @Published var rawStatusText: String = "ProRAW / Bayer DNG Inspector Ready"
    @Published var dngFileURL: URL? = nil
    @Published var dngSizeBytes: Int64 = 0
    @Published var bitDepthText: String = "--"
    @Published var metadataRows: [EXIFMetadataRow] = []

    // Macro Focus Bracket state
    @Published var nearPosition: Double = 0.05
    @Published var farPosition: Double = 0.65
    @Published var bracketSteps: Int = 5
    @Published var saveBracketsToPhotos: Bool = false
    @Published var isBracketing: Bool = false
    @Published var currentStep: Int = 0
    @Published var totalSteps: Int = 0
    @Published var bracketStatusText: String = "Ultra Wide Macro Focus Bracket Ready"
    @Published var lastThumbnails: [UIImage] = []
    @Published var savedBracketURLs: [URL] = []

    private enum ActiveOp { case none, raw, bracket }
    private var activeOp: ActiveOp = .none
    private var activeOwnerID: String? = nil
    private var captureSession: AVCaptureSession?
    private var photoOutput: AVCapturePhotoOutput?
    private var activeDevice: AVCaptureDevice?
    private var pendingPositions: [Float] = []
    private var opGeneration: Int = 0
    weak var sharedContext: SharedSensorContext?

    // MARK: ProRAW DNG Capture

    func captureRAW() {
        guard !isCapturingRAW && !isBracketing else { return }
        opGeneration &+= 1
        let gen = opGeneration
        activeOp = .raw
        isCapturingRAW = true
        rawStatusText = "Requesting camera access..."

        activeOwnerID = "instrument.proRAW"
        sharedContext?.acquireResources([.camera], ownerID: "instrument.proRAW", label: "ProRAW DNG") { [weak self] in
            self?.stopAll()
        }

        requestCameraAccess(generation: gen) {
            self.configureAndShootRAW(generation: gen)
        }
    }

    private func configureAndShootRAW(generation gen: Int) {
        rawStatusText = "Preparing RAW sensor..."
        let wantProRAW = preferAppleProRAW
        let session = AVCaptureSession()
        let output = AVCapturePhotoOutput()
        captureSession = session
        photoOutput = output

        SharedCameraQueue.queue.async { [weak self] in
            guard let dev = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back) else {
                Task { @MainActor [weak self] in
                    guard let self, self.opGeneration == gen else { return }
                    self.rawStatusText = "Rear wide camera unavailable"
                    self.stopAll()
                }
                return
            }

            session.beginConfiguration()
            session.sessionPreset = .photo
            guard let input = try? AVCaptureDeviceInput(device: dev), session.canAddInput(input), session.canAddOutput(output) else {
                session.commitConfiguration()
                Task { @MainActor [weak self] in
                    guard let self, self.opGeneration == gen else { return }
                    self.rawStatusText = "Failed to configure RAW capture pipeline"
                    self.stopAll()
                }
                return
            }
            session.addInput(input)
            session.addOutput(output)
            let supportsPro = output.isAppleProRAWSupported
            output.isAppleProRAWEnabled = supportsPro && wantProRAW
            session.commitConfiguration()
            session.startRunning()

            // Brief AE/AWB warmup before shooting RAW
            SharedCameraQueue.queue.asyncAfter(deadline: .now() + 0.35) { [weak self] in
                Task { @MainActor [weak self] in
                    guard let self, self.opGeneration == gen, self.activeOp == .raw, self.captureSession === session else { return }
                    self.proRAWSupported = supportsPro
                    self.activeDevice = dev

                    let formats = output.availableRawPhotoPixelFormatTypes
                    let chosenFormat: OSType?
                    if wantProRAW && supportsPro {
                        chosenFormat = formats.first(where: { AVCapturePhotoOutput.isAppleProRAWPixelFormat($0) }) ?? formats.first
                    } else {
                        chosenFormat = formats.first(where: { !AVCapturePhotoOutput.isAppleProRAWPixelFormat($0) }) ?? formats.first
                    }
                    guard let fmt = chosenFormat else {
                        self.rawStatusText = "No RAW/DNG format available on this device"
                        self.stopAll()
                        return
                    }
                    let isPro = AVCapturePhotoOutput.isAppleProRAWPixelFormat(fmt)
                    self.rawStatusText = isPro ? "Capturing Apple ProRAW DNG..." : "Capturing Bayer RAW DNG..."
                    let settings = AVCapturePhotoSettings(rawPixelFormatType: fmt)
                    output.capturePhoto(with: settings, delegate: self)
                }
            }
        }
    }

    // MARK: Macro Focus Bracketing

    func startFocusBracket() {
        guard !isBracketing && !isCapturingRAW else { return }
        let lo = Float(Swift.min(nearPosition, farPosition))
        let hi = Float(Swift.max(nearPosition, farPosition))
        guard hi - lo >= 0.01 else {
            bracketStatusText = "Near and Far focus positions must differ by at least 0.01"
            return
        }
        let steps = Swift.max(2, Swift.min(15, bracketSteps))
        pendingPositions = (0..<steps).map { idx in
            let frac = Float(idx) / Float(steps - 1)
            return lo + (hi - lo) * frac
        }
        totalSteps = steps
        currentStep = 0
        lastThumbnails.removeAll()
        savedBracketURLs.removeAll()
        opGeneration &+= 1
        let gen = opGeneration
        activeOp = .bracket
        isBracketing = true
        bracketStatusText = "Preparing macro lens..."

        activeOwnerID = "instrument.macroBracket"
        sharedContext?.acquireResources([.camera], ownerID: "instrument.macroBracket", label: "Focus Bracket") { [weak self] in
            self?.stopAll()
        }

        requestCameraAccess(generation: gen) {
            self.configureAndShootBracket(generation: gen)
        }
    }

    private func configureAndShootBracket(generation gen: Int) {
        let session = AVCaptureSession()
        let output = AVCapturePhotoOutput()
        captureSession = session
        photoOutput = output

        SharedCameraQueue.queue.async { [weak self] in
            let ultra = AVCaptureDevice.default(.builtInUltraWideCamera, for: .video, position: .back)
            let wide = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back)
            guard let dev = ultra ?? wide else {
                Task { @MainActor [weak self] in
                    guard let self, self.opGeneration == gen else { return }
                    self.bracketStatusText = "Rear camera unavailable"
                    self.stopAll()
                }
                return
            }
            let lensName = (dev === ultra) ? "Ultra Wide Macro" : "Main Wide"
            session.beginConfiguration()
            session.sessionPreset = .photo
            guard let input = try? AVCaptureDeviceInput(device: dev), session.canAddInput(input), session.canAddOutput(output) else {
                session.commitConfiguration()
                Task { @MainActor [weak self] in
                    guard let self, self.opGeneration == gen else { return }
                    self.bracketStatusText = "Failed to configure \(lensName)"
                    self.stopAll()
                }
                return
            }
            session.addInput(input)
            session.addOutput(output)
            session.commitConfiguration()
            session.startRunning()

            Task { @MainActor [weak self] in
                guard let self, self.opGeneration == gen, self.activeOp == .bracket else { return }
                self.activeDevice = dev
                self.bracketStatusText = "\(lensName) locked — capturing \(self.totalSteps) focus slices..."
                self.shootNextBracketStep(generation: gen)
            }
        }
    }

    private func shootNextBracketStep(generation gen: Int) {
        guard opGeneration == gen, activeOp == .bracket, isBracketing else { return }
        guard !pendingPositions.isEmpty, let dev = activeDevice, let out = photoOutput, let ses = captureSession else {
            finishBracket()
            return
        }
        let targetPos = pendingPositions.removeFirst()
        currentStep += 1
        let stepNum = currentStep
        let tot = totalSteps
        bracketStatusText = String(format: "Slice %d/%d @ lens %.2f", stepNum, tot, targetPos)

        SharedCameraQueue.queue.async { [weak self] in
            guard ses.isRunning else { return }
            if dev.isFocusModeSupported(.locked), (try? dev.lockForConfiguration()) != nil {
                defer { dev.unlockForConfiguration() }
                dev.setFocusModeLocked(lensPosition: targetPos) { _ in
                    SharedCameraQueue.queue.asyncAfter(deadline: .now() + 0.16) { [weak self] in
                        Task { @MainActor [weak self] in
                            guard let self, self.opGeneration == gen, self.activeOp == .bracket, self.isBracketing, ses.isRunning else { return }
                            let settings = AVCapturePhotoSettings()
                            out.capturePhoto(with: settings, delegate: self)
                        }
                    }
                }
            } else {
                Task { @MainActor [weak self] in
                    guard let self, self.opGeneration == gen, self.activeOp == .bracket, self.isBracketing, ses.isRunning else { return }
                    let settings = AVCapturePhotoSettings()
                    out.capturePhoto(with: settings, delegate: self)
                }
            }
        }
    }

    private func finishBracket() {
        let count = lastThumbnails.count
        stopAll()
        bracketStatusText = "Captured \(count) focus-bracketed slices (saved to SensorLogs)."
    }

    func stopAll() {
        opGeneration &+= 1
        let prevOp = activeOp
        activeOp = .none
        isCapturingRAW = false
        isBracketing = false
        pendingPositions.removeAll()

        if let dev = activeDevice, dev.isFocusModeSupported(.continuousAutoFocus) {
            let device = dev
            SharedCameraQueue.queue.async {
                if (try? device.lockForConfiguration()) != nil {
                    defer { device.unlockForConfiguration() }
                    device.focusMode = .continuousAutoFocus
                }
            }
        }
        activeDevice = nil
        photoOutput = nil
        if let ses = captureSession {
            captureSession = nil
            SharedCameraQueue.queue.async {
                if ses.isRunning { ses.stopRunning() }
            }
        }
        if prevOp == .raw && rawStatusText.contains("Capturing") {
            rawStatusText = "RAW Capture Cancelled"
        }
        let ownerToRelease = activeOwnerID
        activeOwnerID = nil
        if let ownerToRelease {
            sharedContext?.releaseResources(ownerID: ownerToRelease)
        } else {
            sharedContext?.releaseResources(ownerID: "instrument.proRAW")
            sharedContext?.releaseResources(ownerID: "instrument.macroBracket")
        }
    }

    private func requestCameraAccess(generation gen: Int, onGranted: @escaping @MainActor () -> Void) {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            onGranted()
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { granted in
                Task { @MainActor [weak self] in
                    guard let self, self.opGeneration == gen, self.activeOp != .none else { return }
                    if granted {
                        onGranted()
                    } else {
                        if self.activeOp == .raw { self.rawStatusText = "Camera permission denied" }
                        else { self.bracketStatusText = "Camera permission denied" }
                        self.stopAll()
                    }
                }
            }
        default:
            if activeOp == .raw { rawStatusText = "Enable Camera access in Settings" }
            else { bracketStatusText = "Enable Camera access in Settings" }
            stopAll()
        }
    }

    // MARK: AVCapturePhotoCaptureDelegate

    nonisolated func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        if let error {
            let msg = error.localizedDescription
            Task { @MainActor [weak self] in
                guard let self else { return }
                if self.activeOp == .raw { self.rawStatusText = "RAW error: \(msg)" }
                else { self.bracketStatusText = "Bracket error: \(msg)" }
                self.stopAll()
            }
            return
        }
        guard let data = photo.fileDataRepresentation() else {
            Task { @MainActor [weak self] in
                self?.stopAll()
            }
            return
        }
        let isRaw = photo.isRawPhoto
        let stamp = Int(Date().timeIntervalSince1970 * 1000)

        Task { @MainActor [weak self] in
            guard let self else { return }
            let gen = self.opGeneration
            if self.activeOp == .raw && isRaw {
                let wantPhotos = self.saveDNGToPhotos
                self.rawStatusText = "Writing DNG & parsing EXIF..."
                self.stopAll()

                Task.detached(priority: .userInitiated) {
                    let url = LocalLogLibraryManager.logsDirectoryURL().appendingPathComponent("sensorhub_raw_\(stamp).dng")
                    var writeErr: String? = nil
                    do {
                        try data.write(to: url, options: .atomic)
                    } catch {
                        writeErr = error.localizedDescription
                    }
                    let parsed = Self.parseEXIF(from: data)
                    if writeErr == nil && wantPhotos {
                        PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
                            if status == .authorized || status == .limited {
                                PHPhotoLibrary.shared().performChanges {
                                    let req = PHAssetCreationRequest.forAsset()
                                    let opts = PHAssetResourceCreationOptions()
                                    opts.originalFilename = url.lastPathComponent
                                    req.addResource(with: .photo, data: data, options: opts)
                                }
                            }
                        }
                    }
                    let writeErrorText = writeErr
                    await MainActor.run {
                        if let writeErrorText {
                            self.rawStatusText = "DNG write failed: \(writeErrorText)"
                        } else {
                            self.dngFileURL = url
                            self.dngSizeBytes = Int64(data.count)
                            self.bitDepthText = parsed.bitDepth
                            self.metadataRows = parsed.rows
                            self.sharedContext?.logLibrary?.refreshFiles()
                            self.rawStatusText = String(format: "Saved %.1f MB DNG (%@ tags)", Double(data.count) / 1_048_576.0, "\(parsed.rows.count)")
                        }
                    }
                }
            } else if self.activeOp == .bracket {
                let stepIdx = self.currentStep
                let wantPhotos = self.saveBracketsToPhotos
                let thumb = Self.makeThumbnail(from: data, maxDimension: 320)
                if let thumb { self.lastThumbnails.append(thumb) }

                let fileURL = LocalLogLibraryManager.logsDirectoryURL().appendingPathComponent("macro_slice_\(stamp)_\(stepIdx).jpg")
                Task.detached(priority: .utility) {
                    do {
                        try data.write(to: fileURL, options: .atomic)
                        await MainActor.run {
                            self.savedBracketURLs.append(fileURL)
                        }
                    } catch {}
                    if wantPhotos {
                        PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
                            if status == .authorized || status == .limited {
                                PHPhotoLibrary.shared().performChanges {
                                    let req = PHAssetCreationRequest.forAsset()
                                    req.addResource(with: .photo, data: data, options: nil)
                                }
                            }
                        }
                    }
                }
                self.shootNextBracketStep(generation: gen)
            }
        }
    }

    nonisolated private static func makeThumbnail(from data: Data, maxDimension: Int) -> UIImage? {
        guard let src = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let opts: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: maxDimension,
            kCGImageSourceCreateThumbnailWithTransform: true
        ]
        guard let cg = CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary) else { return nil }
        return UIImage(cgImage: cg)
    }

    nonisolated private static func parseEXIF(from data: Data) -> (rows: [EXIFMetadataRow], bitDepth: String) {
        guard let src = CGImageSourceCreateWithData(data as CFData, nil),
              let props = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any] else {
            return ([], "--")
        }
        var out: [EXIFMetadataRow] = []
        let depthVal = (props[kCGImagePropertyDepth] as? NSNumber)?.intValue
        let bitStr = depthVal.map { "\($0)-bit" } ?? "--"

        func formatVal(_ raw: Any) -> String {
            if let arr = raw as? [Any] {
                return arr.prefix(6).map { "\($0)" }.joined(separator: ", ")
            }
            if let num = raw as? NSNumber {
                if CFGetTypeID(num) == CFBooleanGetTypeID() { return num.boolValue ? "true" : "false" }
                return num.stringValue
            }
            return "\(raw)"
        }

        func appendDict(_ section: String, _ dict: [String: Any]?, keys: [String]? = nil) {
            guard let dict else { return }
            let sortedKeys = keys ?? dict.keys.sorted()
            for k in sortedKeys {
                guard let v = dict[k] else { continue }
                let str = formatVal(v)
                out.append(EXIFMetadataRow(id: "\(section):\(k)", section: section, key: k, value: str))
            }
        }

        appendDict("EXIF", props[kCGImagePropertyExifDictionary] as? [String: Any])
        appendDict("TIFF", props[kCGImagePropertyTIFFDictionary] as? [String: Any])
        appendDict("DNG", props[kCGImagePropertyDNGDictionary] as? [String: Any])
        appendDict("MAKER", props[kCGImagePropertyMakerAppleDictionary] as? [String: Any])
        return (out, bitStr)
    }
}
