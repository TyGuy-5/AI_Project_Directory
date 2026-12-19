import Foundation
import Combine
@preconcurrency import AVFoundation
import CoreImage
import CoreLocation
import ImageIO
import Photos
import UIKit
import UniformTypeIdentifiers
import Darwin

enum ManualCameraLens: String, CaseIterable, Identifiable {
    case mainWide = "Main 48MP"
    case ultraWide = "Ultra Wide"
    case telephoto = "Telephoto"
    case frontTrueDepth = "Front"

    var id: String { rawValue }

    var deviceType: AVCaptureDevice.DeviceType {
        switch self {
        case .mainWide:       return .builtInWideAngleCamera
        case .ultraWide:      return .builtInUltraWideCamera
        case .telephoto:      return .builtInTelephotoCamera
        case .frontTrueDepth: return .builtInWideAngleCamera
        }
    }

    var position: AVCaptureDevice.Position {
        self == .frontTrueDepth ? .front : .back
    }
}

enum ManualFlashSetting: String, CaseIterable, Identifiable {
    case off = "Off"
    case auto = "Auto"
    case on = "On"

    var id: String { rawValue }
    var avMode: AVCaptureDevice.FlashMode {
        switch self {
        case .off:  return .off
        case .auto: return .auto
        case .on:   return .on
        }
    }
}

@MainActor
final class ManualCameraManager: NSObject, ObservableObject, AVCapturePhotoCaptureDelegate {
    @Published var isSessionRunning: Bool = false
    @Published var selectedLens: ManualCameraLens = .mainWide
    @Published var physicalAperture: Float = 1.78
    @Published var targetVirtualFStop: Double = 2.8

    @Published var manualExposureEnabled: Bool = false
    @Published var isoValue: Float = 100
    @Published var minISO: Float = 32
    @Published var maxISO: Float = 3200
    @Published var shutterSeconds: Double = 1.0 / 60.0
    @Published var minShutterSeconds: Double = 1.0 / 8000.0
    @Published var maxShutterSeconds: Double = 1.0

    @Published var photonicEngineEnabled: Bool = true
    @Published var longExposureStackEnabled: Bool = false
    @Published var longExposureTotalSeconds: Double = 4.0
    @Published var hdrEnabled: Bool = true
    @Published var appleLogEnabled: Bool = false
    @Published var appleLogSupported: Bool = false
    @Published var autoStabilizationEnabled: Bool = true
    @Published var geotaggingEnabled: Bool = true
    @Published var flashMode: ManualFlashSetting = .off

    @Published var isCapturing: Bool = false
    @Published var captureProgress: Double = 0.0
    @Published var statusText: String = "Manual Camera Standby"
    @Published var lastCapturedImage: UIImage? = nil

    let captureSession = AVCaptureSession()
    private var photoOutput = AVCapturePhotoOutput()
    private var currentDevice: AVCaptureDevice?
    private var sessionGeneration: Int = 0
    private var isWantingActive: Bool = false
    private var pendingLocation: CLLocation? = nil
    private var stackFrames: [CIImage] = []
    private var stackRemainingCount: Int = 0
    private var stackTotalCount: Int = 0
    private let ciContext = CIContext()
    weak var sharedContext: SharedSensorContext?

    func startCamera() {
        sessionGeneration &+= 1
        let gen = sessionGeneration
        isWantingActive = true
        sharedContext?.acquireResources([.camera], ownerID: "instrument.manualCamera", label: "Manual Camera") { [weak self] in
            self?.stopCamera()
        }
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            configureSession(for: selectedLens, generation: gen)
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { granted in
                Task { @MainActor [weak self] in
                    guard let self, self.sessionGeneration == gen, self.isWantingActive else { return }
                    if granted {
                        self.configureSession(for: self.selectedLens, generation: gen)
                    } else {
                        self.statusText = "Camera permission denied"
                        self.isWantingActive = false
                        self.sharedContext?.releaseResources(ownerID: "instrument.manualCamera")
                    }
                }
            }
        default:
            statusText = "Enable Camera access in Settings"
            isWantingActive = false
            sharedContext?.releaseResources(ownerID: "instrument.manualCamera")
        }
    }

    func stopCamera() {
        sessionGeneration &+= 1
        isWantingActive = false
        isCapturing = false
        stackFrames.removeAll()
        stackRemainingCount = 0
        stackTotalCount = 0
        let sess = captureSession
        SharedCameraQueue.queue.async {
            if sess.isRunning { sess.stopRunning() }
        }
        isSessionRunning = false
        statusText = "Manual Camera Standby"
        sharedContext?.releaseResources(ownerID: "instrument.manualCamera")
    }

    func selectLens(_ lens: ManualCameraLens) {
        selectedLens = lens
        if isSessionRunning || isWantingActive {
            sessionGeneration &+= 1
            configureSession(for: lens, generation: sessionGeneration)
        }
    }

    private func configureSession(for lens: ManualCameraLens, generation gen: Int) {
        let sess = captureSession
        let pOut = photoOutput
        let wantHDR = hdrEnabled
        let wantLog = appleLogEnabled
        let wantStab = autoStabilizationEnabled

        SharedCameraQueue.queue.async { [weak self] in
            guard let device = AVCaptureDevice.default(lens.deviceType, for: .video, position: lens.position) else {
                Task { @MainActor [weak self] in
                    guard let self, self.sessionGeneration == gen else { return }
                    self.statusText = "\(lens.rawValue) unavailable on this device"
                }
                return
            }

            sess.beginConfiguration()
            sess.sessionPreset = .photo
            for existing in sess.inputs { sess.removeInput(existing) }
            var addedInput = false
            if let input = try? AVCaptureDeviceInput(device: device), sess.canAddInput(input) {
                sess.addInput(input)
                addedInput = true
            }
            if !sess.outputs.contains(pOut), sess.canAddOutput(pOut) {
                sess.addOutput(pOut)
            }
            pOut.maxPhotoQualityPrioritization = .quality

            let logAvailable: Bool
            if #available(iOS 17.0, *) {
                logAvailable = device.activeFormat.supportedColorSpaces.contains(.appleLog)
            } else {
                logAvailable = false
            }

            if (try? device.lockForConfiguration()) != nil {
                if device.activeFormat.isVideoHDRSupported {
                    device.automaticallyAdjustsVideoHDREnabled = false
                    device.isVideoHDREnabled = wantHDR
                }
                if #available(iOS 17.0, *), wantLog, logAvailable {
                    device.activeColorSpace = .appleLog
                } else if device.activeFormat.supportedColorSpaces.contains(.P3_D65) {
                    device.activeColorSpace = .P3_D65
                }
                device.unlockForConfiguration()
            }

            if let conn = pOut.connection(with: .video), conn.isVideoStabilizationSupported {
                conn.preferredVideoStabilizationMode = wantStab ? .auto : .off
            }

            sess.commitConfiguration()
            guard addedInput else {
                Task { @MainActor [weak self] in
                    guard let self, self.sessionGeneration == gen else { return }
                    self.statusText = "Failed to bind \(lens.rawValue) input"
                    self.stopCamera()
                }
                return
            }

            let fStop = device.lensAperture
            let minI = device.activeFormat.minISO
            let maxI = device.activeFormat.maxISO
            let minD = Swift.max(1.0 / 8000.0, CMTimeGetSeconds(device.activeFormat.minExposureDuration))
            let maxD = Swift.min(1.0, CMTimeGetSeconds(device.activeFormat.maxExposureDuration))

            Task { @MainActor [weak self] in
                guard let self, self.sessionGeneration == gen, self.isWantingActive else {
                    SharedCameraQueue.queue.async {
                        if sess.isRunning { sess.stopRunning() }
                    }
                    return
                }
                SharedCameraQueue.queue.async {
                    if !sess.isRunning { sess.startRunning() }
                }
                self.currentDevice = device
                self.physicalAperture = fStop
                self.minISO = minI
                self.maxISO = maxI
                self.isoValue = Swift.max(minI, Swift.min(maxI, self.isoValue))
                self.minShutterSeconds = minD
                self.maxShutterSeconds = maxD
                self.shutterSeconds = Swift.max(minD, Swift.min(maxD, self.shutterSeconds))
                self.appleLogSupported = logAvailable
                self.isSessionRunning = true
                self.statusText = String(format: "%@ Active | Fixed f/%.2f | %@", lens.rawValue, fStop, logAvailable ? "Apple Log Ready" : "P3 Wide Color")
                self.applyExposureSettings()
            }
        }
    }

    func applyExposureSettings() {
        guard let device = currentDevice else { return }
        let manual = manualExposureEnabled
        let targetISO = Swift.max(minISO, Swift.min(maxISO, isoValue))
        let targetSec = Swift.max(minShutterSeconds, Swift.min(maxShutterSeconds, shutterSeconds))
        let wantHDR = hdrEnabled
        let wantLog = appleLogEnabled
        let wantStab = autoStabilizationEnabled
        let pOut = photoOutput

        SharedCameraQueue.queue.async {
            do {
                try device.lockForConfiguration()
                defer { device.unlockForConfiguration() }
                if manual {
                    let cmDur = CMTimeMakeWithSeconds(targetSec, preferredTimescale: 1_000_000)
                    device.setExposureModeCustom(duration: cmDur, iso: targetISO)
                } else if device.isExposureModeSupported(.continuousAutoExposure) {
                    device.exposureMode = .continuousAutoExposure
                }

                if device.activeFormat.isVideoHDRSupported {
                    device.automaticallyAdjustsVideoHDREnabled = false
                    device.isVideoHDREnabled = wantHDR
                }
                if #available(iOS 17.0, *) {
                    if wantLog && device.activeFormat.supportedColorSpaces.contains(.appleLog) {
                        device.activeColorSpace = .appleLog
                    } else if device.activeFormat.supportedColorSpaces.contains(.P3_D65) {
                        device.activeColorSpace = .P3_D65
                    }
                }
                if let conn = pOut.connection(with: .video), conn.isVideoStabilizationSupported {
                    conn.preferredVideoStabilizationMode = wantStab ? .auto : .off
                }
            } catch {
                Task { @MainActor [weak self] in
                    self?.statusText = "Config error: \(error.localizedDescription)"
                }
            }
        }
    }

    func capturePhoto(currentLocation: CLLocation?) {
        guard isSessionRunning, !isCapturing else { return }
        isCapturing = true
        pendingLocation = geotaggingEnabled ? currentLocation : nil
        stackFrames.removeAll()

        if longExposureStackEnabled {
            let perFrame = Swift.max(0.25, Swift.min(maxShutterSeconds, manualExposureEnabled ? shutterSeconds : 0.5))
            let frames = Swift.max(2, Swift.min(20, Int((longExposureTotalSeconds / perFrame).rounded())))
            stackTotalCount = frames
            stackRemainingCount = frames
            captureProgress = 0.0
            statusText = "Photonic Long Exposure: blending \(frames) frames (\(String(format: "%.1fs", longExposureTotalSeconds)))..."
            fireSingleShot()
        } else {
            stackTotalCount = 1
            stackRemainingCount = 1
            captureProgress = 0.25
            statusText = photonicEngineEnabled ? "Capturing via Photonic Engine (.quality)..." : "Capturing fast frame..."
            fireSingleShot()
        }
    }

    private func fireSingleShot() {
        let settings = AVCapturePhotoSettings()
        settings.photoQualityPrioritization = (photonicEngineEnabled || autoStabilizationEnabled) ? .quality : .speed
        if let dev = currentDevice, dev.hasFlash, photoOutput.supportedFlashModes.contains(flashMode.avMode) {
            settings.flashMode = flashMode.avMode
        }
        photoOutput.capturePhoto(with: settings, delegate: self)
    }

    nonisolated func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        if let error {
            Task { @MainActor [weak self] in
                self?.isCapturing = false
                self?.statusText = "Capture failed: \(error.localizedDescription)"
            }
            return
        }
        guard let rawData = photo.fileDataRepresentation() else {
            Task { @MainActor [weak self] in
                self?.isCapturing = false
                self?.statusText = "No photo data returned"
            }
            return
        }

        Task { @MainActor [weak self] in
            guard let self else { return }
            if self.stackTotalCount > 1 {
                if let ci = CIImage(data: rawData) {
                    self.stackFrames.append(ci)
                }
                self.stackRemainingCount -= 1
                self.captureProgress = Double(self.stackFrames.count) / Double(self.stackTotalCount)
                if self.stackRemainingCount > 0 {
                    self.fireSingleShot()
                } else {
                    self.finishLongExposureStack()
                }
            } else {
                let finalData = self.geotaggingEnabled ? (self.injectGPSMetadata(into: rawData, location: self.pendingLocation) ?? rawData) : rawData
                self.lastCapturedImage = UIImage(data: finalData)
                self.saveToPhotoLibrary(data: finalData)
            }
        }
    }

    private func finishLongExposureStack() {
        guard let first = stackFrames.first else {
            isCapturing = false
            statusText = "Long exposure stack empty"
            return
        }
        // Progressive computational average blend (Photonic Long Exposure)
        var blended = first
        for idx in 1..<stackFrames.count {
            let weight = 1.0 / Double(idx + 1)
            if let filter = CIFilter(name: "CIDissolveTransition") {
                filter.setValue(blended, forKey: kCIInputImageKey)
                filter.setValue(stackFrames[idx], forKey: kCIInputTargetImageKey)
                filter.setValue(weight, forKey: kCIInputTimeKey)
                if let out = filter.outputImage { blended = out }
            }
        }
        if let cg = ciContext.createCGImage(blended, from: first.extent) {
            let uiOrient: UIImage.Orientation = (selectedLens == .frontTrueDepth) ? .leftMirrored : .right
            let ui = UIImage(cgImage: cg, scale: 1.0, orientation: uiOrient)
            lastCapturedImage = ui
            if let jpeg = ui.jpegData(compressionQuality: 0.94) {
                let finalData = geotaggingEnabled ? (injectGPSMetadata(into: jpeg, location: pendingLocation) ?? jpeg) : jpeg
                saveToPhotoLibrary(data: finalData)
            } else {
                isCapturing = false
                statusText = "Blended long exposure ready"
            }
        } else {
            isCapturing = false
            statusText = "Could not render long exposure stack"
        }
        stackFrames.removeAll()
    }

    private func injectGPSMetadata(into data: Data, location: CLLocation?) -> Data? {
        guard let location,
              let source = CGImageSourceCreateWithData(data as CFData, nil),
              let uti = CGImageSourceGetType(source) else { return nil }
        let mutable = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(mutable, uti, 1, nil) else { return nil }

        let lat = location.coordinate.latitude
        let lon = location.coordinate.longitude
        let gpsDict: [CFString: Any] = [
            kCGImagePropertyGPSLatitude: abs(lat),
            kCGImagePropertyGPSLatitudeRef: lat >= 0 ? "N" : "S",
            kCGImagePropertyGPSLongitude: abs(lon),
            kCGImagePropertyGPSLongitudeRef: lon >= 0 ? "E" : "W",
            kCGImagePropertyGPSAltitude: abs(location.altitude),
            kCGImagePropertyGPSAltitudeRef: location.altitude >= 0 ? 0 : 1
        ]
        let props: [CFString: Any] = [kCGImagePropertyGPSDictionary: gpsDict]
        CGImageDestinationAddImageFromSource(dest, source, 0, props as CFDictionary)
        guard CGImageDestinationFinalize(dest) else { return nil }
        return mutable as Data
    }

    private func saveToPhotoLibrary(data: Data) {
        PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
            if status == .authorized || status == .limited {
                PHPhotoLibrary.shared().performChanges({
                    let req = PHAssetCreationRequest.forAsset()
                    req.addResource(with: .photo, data: data, options: nil)
                }) { success, err in
                    Task { @MainActor [weak self] in
                        self?.isCapturing = false
                        self?.captureProgress = 1.0
                        if success {
                            self?.statusText = "Saved photo to Library\(self?.geotaggingEnabled == true ? " (GPS Geotagged)" : "")"
                        } else {
                            self?.statusText = "Captured (Photos save error: \(err?.localizedDescription ?? "denied"))"
                        }
                    }
                }
            } else {
                Task { @MainActor [weak self] in
                    self?.isCapturing = false
                    self?.statusText = "Captured in preview (Grant Photos Add permission to save)"
                }
            }
        }
    }
}
