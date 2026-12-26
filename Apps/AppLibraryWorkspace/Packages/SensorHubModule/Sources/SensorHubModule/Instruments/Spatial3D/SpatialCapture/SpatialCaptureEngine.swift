import Combine
import Foundation
@preconcurrency import AVFoundation
import Photos
import RoomPlan
import RealityKit
import UIKit

// MARK: - Spatial Capture Lab: Spatial Video, RoomPlan Floor Plans & 3D Object Capture

enum SpatialCaptureTab: String, CaseIterable, Identifiable {
    case spatialVideo = "Spatial Video"
    case roomPlan = "RoomPlan"
    case objectCapture = "Object Capture"
    var id: String { rawValue }
}

@MainActor
final class SpatialCapturePlugin: NSObject, ObservableObject, AVCaptureFileOutputRecordingDelegate {
    let id = "plugin.spatialCapture"
    var isRunning: Bool { isSpatialRecording || isSpatialPreviewActive || isRoomPlanPresented || isObjectCapturePresented }

    @Published var activeTab: SpatialCaptureTab = .spatialVideo
    @Published var statusText: String = "Spatial Capture Standby"

    // Spatial Video
    @Published var isSpatialSupportedHardware: Bool = false
    @Published var isSpatialPreviewActive: Bool = false
    @Published var isSpatialRecording: Bool = false
    @Published var saveSpatialToPhotos: Bool = false
    @Published var recordedSeconds: Double = 0
    @Published var lastSpatialURL: URL? = nil

    // RoomPlan
    @Published var isRoomPlanSupported: Bool = RoomCaptureSession.isSupported
    @Published var isRoomPlanPresented: Bool = false
    @Published var lastRoomSummary: String = "No room scanned yet"
    @Published var lastRoomUSDZURL: URL? = nil

    // Object Capture (populated by SpatialCaptureView via _RealityKit_SwiftUI without importing SwiftUI in Engine)
    @Published var isObjectCaptureSupported: Bool = false
    @Published var isObjectCapturePresented: Bool = false
    @Published var lastObjectCaptureNote: String = "No object captured yet"
    @Published var lastObjectUSDZURL: URL? = nil

    let previewSession = AVCaptureSession()
    private var movieOutput: AVCaptureMovieFileOutput?
    private var recordTimer: Timer?
    private var sessionGeneration: Int = 0
    weak var boundContext: SharedSensorContext?

    func toggleSpatialPreview(context: SharedSensorContext) {
        boundContext = context
        if isSpatialPreviewActive {
            stopSpatialSession()
        } else {
            startSpatialPreview(context: context)
        }
    }

    func startSpatialPreview(context: SharedSensorContext) {
        boundContext = context
        sessionGeneration &+= 1
        let gen = sessionGeneration

        context.acquireResources([.camera], ownerID: id, label: "Spatial Video") { [weak self] in
            self?.pause()
        }

        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            configureSpatialSession(generation: gen)
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { granted in
                Task { @MainActor [weak self] in
                    guard let self, self.sessionGeneration == gen else { return }
                    if granted { self.configureSpatialSession(generation: gen) }
                    else {
                        self.statusText = "Camera permission denied"
                        self.boundContext?.releaseResources(ownerID: self.id)
                    }
                }
            }
        default:
            statusText = "Enable Camera access in Settings"
            boundContext?.releaseResources(ownerID: id)
        }
    }

    private func configureSpatialSession(generation gen: Int) {
        let sess = previewSession
        SharedCameraQueue.queue.async { [weak self] in
            sess.beginConfiguration()
            sess.inputs.forEach { sess.removeInput($0) }
            sess.outputs.forEach { sess.removeOutput($0) }

            let device = AVCaptureDevice.default(.builtInDualWideCamera, for: .video, position: .back)
                ?? AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back)
            guard let dev = device, let vIn = try? AVCaptureDeviceInput(device: dev), sess.canAddInput(vIn) else {
                sess.commitConfiguration()
                Task { @MainActor [weak self] in
                    self?.statusText = "Dual-Wide camera unavailable"
                    self?.boundContext?.releaseResources(ownerID: self?.id ?? "")
                }
                return
            }
            sess.addInput(vIn)
            if let aDev = AVCaptureDevice.default(for: .audio), let aIn = try? AVCaptureDeviceInput(device: aDev), sess.canAddInput(aIn) {
                sess.addInput(aIn)
            }

            // Pick a spatial-capable format if available
            if let spatialFmt = dev.formats.first(where: { $0.isSpatialVideoCaptureSupported }) {
                if (try? dev.lockForConfiguration()) != nil {
                    dev.activeFormat = spatialFmt
                    dev.unlockForConfiguration()
                }
            }

            let mOut = AVCaptureMovieFileOutput()
            guard sess.canAddOutput(mOut) else {
                sess.commitConfiguration()
                Task { @MainActor [weak self] in
                    self?.statusText = "Cannot attach MovieFileOutput"
                    self?.boundContext?.releaseResources(ownerID: self?.id ?? "")
                }
                return
            }
            sess.addOutput(mOut)

            // Spatial video requires Cinematic stabilization mode on the connection
            var spatialReady = false
            if let conn = mOut.connection(with: .video) {
                if conn.isVideoStabilizationSupported {
                    conn.preferredVideoStabilizationMode = .cinematicExtended
                }
            }
            if mOut.isSpatialVideoCaptureSupported {
                mOut.isSpatialVideoCaptureEnabled = true
                spatialReady = true
            }

            sess.commitConfiguration()
            sess.startRunning()

            let spatialEnabled = spatialReady
            Task { @MainActor [weak self] in
                guard let self, self.sessionGeneration == gen else {
                    SharedCameraQueue.queue.async { if sess.isRunning { sess.stopRunning() } }
                    return
                }
                self.movieOutput = mOut
                self.isSpatialSupportedHardware = spatialEnabled
                self.isSpatialPreviewActive = true
                self.statusText = spatialEnabled ? "Spatial Stereo Video Ready" : "Standard video only (Spatial unsupported here)"
                self.boundContext?.setPluginActive(self.id, isActive: true)
            }
        }
    }

    func toggleSpatialRecording() {
        guard let mOut = movieOutput, isSpatialPreviewActive else { return }
        if isSpatialRecording {
            mOut.stopRecording()
            recordTimer?.invalidate()
            recordTimer = nil
            statusText = "Finalizing .mov..."
        } else {
            let stamp = Int(Date().timeIntervalSince1970 * 1000)
            let url = LocalLogLibraryManager.logsDirectoryURL().appendingPathComponent("spatial_\(stamp).mov")
            recordedSeconds = 0
            isSpatialRecording = true
            mOut.startRecording(to: url, recordingDelegate: self)
            statusText = isSpatialSupportedHardware ? "Recording Spatial Video..." : "Recording Video..."
            recordTimer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
                Task { @MainActor [weak self] in
                    guard let self, self.isSpatialRecording else { return }
                    self.recordedSeconds += 0.25
                }
            }
        }
    }

    private func stopSpatialSession() {
        sessionGeneration &+= 1
        recordTimer?.invalidate()
        recordTimer = nil
        if let mOut = movieOutput, mOut.isRecording {
            mOut.stopRecording()
        }
        movieOutput = nil
        let sess = previewSession
        SharedCameraQueue.queue.async {
            if sess.isRunning { sess.stopRunning() }
        }
        isSpatialRecording = false
        isSpatialPreviewActive = false
        statusText = "Spatial Capture Standby"
        boundContext?.releaseResources(ownerID: id)
        boundContext?.setPluginActive(id, isActive: isRunning)
    }

    func openRoomPlan(context: SharedSensorContext) {
        boundContext = context
        stopSpatialSession()
        context.acquireResources([.arSession, .camera], ownerID: id, label: "RoomPlan") { [weak self] in
            self?.pause()
        }
        isRoomPlanPresented = true
        context.setPluginActive(id, isActive: true)
    }

    func openObjectCapture(context: SharedSensorContext) {
        boundContext = context
        stopSpatialSession()
        context.acquireResources([.arSession, .camera], ownerID: id, label: "Object Capture") { [weak self] in
            self?.pause()
        }
        isObjectCapturePresented = true
        context.setPluginActive(id, isActive: true)
    }

    func pause() {
        stopSpatialSession()
        isRoomPlanPresented = false
        isObjectCapturePresented = false
        boundContext?.releaseResources(ownerID: id)
        boundContext?.setPluginActive(id, isActive: false)
    }

    func resume() {}

    // MARK: AVCaptureFileOutputRecordingDelegate

    nonisolated func fileOutput(_ output: AVCaptureFileOutput, didFinishRecordingTo outputFileURL: URL, from connections: [AVCaptureConnection], error: Error?) {
        let errText = error?.localizedDescription
        Task { @MainActor [weak self] in
            guard let self else { return }
            self.isSpatialRecording = false
            self.recordTimer?.invalidate()
            self.recordTimer = nil
            if let errText {
                self.statusText = "Recording error: \(errText)"
                return
            }
            self.lastSpatialURL = outputFileURL
            self.statusText = "Saved \(outputFileURL.lastPathComponent)"
            self.boundContext?.logLibrary?.refreshFiles()
            if self.saveSpatialToPhotos {
                PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
                    if status == .authorized || status == .limited {
                        PHPhotoLibrary.shared().performChanges {
                            PHAssetChangeRequest.creationRequestForAssetFromVideo(atFileURL: outputFileURL)
                        }
                    }
                }
            }
        }
    }

}
