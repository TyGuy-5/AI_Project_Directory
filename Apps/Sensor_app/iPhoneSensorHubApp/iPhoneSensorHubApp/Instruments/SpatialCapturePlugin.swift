import SwiftUI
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
final class SpatialCapturePlugin: NSObject, ObservableObject, InstrumentPlugin, AVCaptureFileOutputRecordingDelegate {
    let id = "plugin.spatialCapture"
    let title = "Spatial Video, RoomPlan & Object 3D"
    let subtitle = "Stereo .mov, parametric floor plans & USDZ capture"
    let icon = "arkit"
    let accent = LabTheme.teal
    let category: InstrumentCategory = .opticsVision
    let infoOverview = "Consolidates three high-end iPhone Pro spatial capture pipelines under one exclusive camera lease: Spatial Stereo Video recording (iOS 18+, Main + Ultra Wide), RoomPlan parametric room scanning (walls, doors, windows, furniture USDZ), and RealityKit Object Capture."
    let hardwareSource = "AVCaptureMovieFileOutput (spatialVideo) | RoomPlan | RealityKit ObjectCaptureSession"
    let usageTips = "Spatial Video requires iPhone 15 Pro+ with Cinematic stabilization. RoomPlan and Object Capture require a LiDAR-equipped iPhone Pro and physical movement around the subject."
    var shouldResumeAfterMasterPause: Bool { false }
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

    // Object Capture
    @Published var isObjectCaptureSupported: Bool = ObjectCaptureSession.isSupported
    @Published var isObjectCapturePresented: Bool = false
    @Published var lastObjectCaptureNote: String = "No object captured yet"

    let previewSession = AVCaptureSession()
    private var movieOutput: AVCaptureMovieFileOutput?
    private var recordTimer: Timer?
    private var sessionGeneration: Int = 0
    private weak var boundContext: SharedSensorContext?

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

            Task { @MainActor [weak self] in
                guard let self, self.sessionGeneration == gen else {
                    SharedCameraQueue.queue.async { if sess.isRunning { sess.stopRunning() } }
                    return
                }
                self.movieOutput = mOut
                self.isSpatialSupportedHardware = spatialReady
                self.isSpatialPreviewActive = true
                self.statusText = spatialReady ? "Spatial Stereo Video Ready" : "Standard video only (Spatial unsupported here)"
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
        context.acquireResources([.camera], ownerID: id, label: "RoomPlan") { [weak self] in
            self?.pause()
        }
        isRoomPlanPresented = true
        context.setPluginActive(id, isActive: true)
    }

    func openObjectCapture(context: SharedSensorContext) {
        boundContext = context
        context.acquireResources([.camera], ownerID: id, label: "Object Capture") { [weak self] in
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

    func makeBody(compact: Bool, context: SharedSensorContext) -> AnyView {
        boundContext = context
        return AnyView(SpatialCapturePluginView(plugin: self, context: context, compact: compact))
    }
}

private struct SpatialCapturePluginView: View {
    @ObservedObject var plugin: SpatialCapturePlugin
    @ObservedObject var context: SharedSensorContext
    let compact: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(plugin.statusText)
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(LabTheme.secondaryText)

            if !compact {
                LabSegmentBar(items: SpatialCaptureTab.allCases, selection: $plugin.activeTab, title: \.rawValue, accent: plugin.accent)

                switch plugin.activeTab {
                case .spatialVideo:
                    if plugin.isSpatialPreviewActive {
                        CameraPreviewView(session: plugin.previewSession)
                            .frame(height: 170)
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                    }
                    Toggle("Also save .mov to Photos", isOn: $plugin.saveSpatialToPhotos)
                        .font(.system(size: 11.5, weight: .medium))
                    HStack(spacing: 8) {
                        Button(plugin.isSpatialPreviewActive ? "Stop Preview" : "Start Camera") {
                            plugin.toggleSpatialPreview(context: context)
                        }
                        .buttonStyle(LabActionButtonStyle(color: plugin.isSpatialPreviewActive ? LabTheme.slate : LabTheme.teal, isActive: !plugin.isSpatialPreviewActive))
                        if plugin.isSpatialPreviewActive {
                            Button(plugin.isSpatialRecording ? String(format: "Stop (%.1fs)", plugin.recordedSeconds) : "Record") {
                                plugin.toggleSpatialRecording()
                            }
                            .buttonStyle(LabActionButtonStyle(color: LabTheme.crimson, isActive: plugin.isSpatialRecording, filledWhenInactive: true))
                        }
                    }
                    if let url = plugin.lastSpatialURL {
                        ShareLink(item: url) {
                            Label("Share \(url.lastPathComponent)", systemImage: "square.and.arrow.up")
                                .font(.system(size: 11, weight: .bold))
                        }
                    }

                case .roomPlan:
                    MetricCell(label: "ROOMPLAN STATUS", value: plugin.isRoomPlanSupported ? "Supported (LiDAR)" : "Requires LiDAR Pro", accent: plugin.isRoomPlanSupported ? LabTheme.emerald : LabTheme.amber)
                    Text(plugin.lastRoomSummary)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(LabTheme.secondaryText)
                    Button("Launch RoomPlan Scanner") {
                        plugin.openRoomPlan(context: context)
                    }
                    .buttonStyle(LabActionButtonStyle(color: LabTheme.teal, filledWhenInactive: true))
                    .disabled(!plugin.isRoomPlanSupported)
                    if let url = plugin.lastRoomUSDZURL {
                        ShareLink(item: url) {
                            Label("Share \(url.lastPathComponent)", systemImage: "square.and.arrow.up")
                                .font(.system(size: 11, weight: .bold))
                        }
                    }

                case .objectCapture:
                    MetricCell(label: "OBJECT CAPTURE", value: plugin.isObjectCaptureSupported ? "Supported (LiDAR)" : "Requires LiDAR Pro", accent: plugin.isObjectCaptureSupported ? LabTheme.emerald : LabTheme.amber)
                    Text(plugin.lastObjectCaptureNote)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(LabTheme.secondaryText)
                    Button("Launch 3D Object Capture") {
                        plugin.openObjectCapture(context: context)
                    }
                    .buttonStyle(LabActionButtonStyle(color: LabTheme.navy, filledWhenInactive: true))
                    .disabled(!plugin.isObjectCaptureSupported)
                }
            }
        }
        .fullScreenCover(isPresented: $plugin.isRoomPlanPresented, onDismiss: {
            plugin.pause()
        }) {
            RoomPlanSheetView(plugin: plugin)
        }
        .fullScreenCover(isPresented: $plugin.isObjectCapturePresented, onDismiss: {
            plugin.pause()
        }) {
            ObjectCaptureSheetView(plugin: plugin)
        }
    }
}

// MARK: - RoomPlan Fullscreen Sheet

private struct RoomPlanSheetView: View {
    @ObservedObject var plugin: SpatialCapturePlugin
    @Environment(\.dismiss) private var dismiss
    @State private var isStopping = false
    @State private var controller = RoomCaptureController()

    var body: some View {
        NavigationStack {
            RoomCaptureContainerView(controller: controller) { summary, url in
                plugin.lastRoomSummary = summary
                plugin.lastRoomUSDZURL = url
                plugin.statusText = summary
                dismiss()
            }
            .ignoresSafeArea(edges: .bottom)
            .navigationTitle("RoomPlan Scanner")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Cancel") {
                        controller.stop()
                        dismiss()
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button(isStopping ? "Processing..." : "Finish") {
                        isStopping = true
                        controller.stop()
                    }
                    .disabled(isStopping)
                }
            }
        }
    }
}

@MainActor
@objc(SensorHubRoomCaptureController)
final class RoomCaptureController: NSObject, RoomCaptureViewDelegate, NSCoding {
    var captureView: RoomCaptureView?
    var onFinished: ((String, URL?) -> Void)?

    override init() {
        super.init()
    }

    required init?(coder: NSCoder) {
        super.init()
    }

    func encode(with coder: NSCoder) {}

    func stop() {
        captureView?.captureSession.stop()
    }

    func captureView(shouldPresent roomDataForProcessing: CapturedRoomData, error: Error?) -> Bool {
        true
    }

    func captureView(didPresent processedResult: CapturedRoom, error: Error?) {
        if let error {
            onFinished?("RoomPlan error: \(error.localizedDescription)", nil)
            return
        }
        let stamp = Int(Date().timeIntervalSince1970 * 1000)
        let url = LocalLogLibraryManager.logsDirectoryURL().appendingPathComponent("roomplan_\(stamp).usdz")
        var exported: URL? = nil
        do {
            try processedResult.export(to: url, exportOptions: .parametric)
            exported = url
        } catch {
            // Fall back to mesh if parametric export fails
            try? processedResult.export(to: url, exportOptions: .mesh)
            if FileManager.default.fileExists(atPath: url.path) { exported = url }
        }
        let summary = "\(processedResult.walls.count) walls · \(processedResult.doors.count) doors · \(processedResult.windows.count) windows · \(processedResult.objects.count) objects"
        onFinished?(summary, exported)
    }
}

private struct RoomCaptureContainerView: UIViewRepresentable {
    let controller: RoomCaptureController
    let onFinished: (String, URL?) -> Void

    func makeUIView(context: Context) -> RoomCaptureView {
        let view = RoomCaptureView(frame: .zero)
        controller.captureView = view
        controller.onFinished = onFinished
        view.delegate = controller
        let cfg = RoomCaptureSession.Configuration()
        view.captureSession.run(configuration: cfg)
        return view
    }

    func updateUIView(_ uiView: RoomCaptureView, context: Context) {}

    static func dismantleUIView(_ uiView: RoomCaptureView, coordinator: ()) {
        uiView.captureSession.stop()
    }
}

// MARK: - RealityKit Object Capture Fullscreen Sheet

private struct ObjectCaptureSheetView: View {
    @ObservedObject var plugin: SpatialCapturePlugin
    @Environment(\.dismiss) private var dismiss
    @State private var session: ObjectCaptureSession? = nil
    @State private var captureDir: URL? = nil

    var body: some View {
        NavigationStack {
            ZStack(alignment: .bottom) {
                if let session {
                    ObjectCaptureView(session: session)
                        .ignoresSafeArea()

                    HStack(spacing: 12) {
                        switch session.state {
                        case .ready:
                            Button("Start Detecting") {
                                _ = session.startDetecting()
                            }
                            .buttonStyle(LabActionButtonStyle(color: LabTheme.cobalt, filledWhenInactive: true))
                        case .detecting:
                            Button("Start Capturing") {
                                session.startCapturing()
                            }
                            .buttonStyle(LabActionButtonStyle(color: LabTheme.emerald, filledWhenInactive: true))
                        case .capturing:
                            Button("Finish Capture") {
                                session.finish()
                            }
                            .buttonStyle(LabActionButtonStyle(color: LabTheme.amber, filledWhenInactive: true))
                        case .completed:
                            Button("Done") {
                                plugin.lastObjectCaptureNote = "Captured images saved to \(captureDir?.lastPathComponent ?? "ObjectCapture")"
                                dismiss()
                            }
                            .buttonStyle(LabActionButtonStyle(color: LabTheme.emerald, filledWhenInactive: true))
                        default:
                            Text("\(String(describing: session.state))")
                                .font(.system(size: 12, weight: .bold, design: .monospaced))
                                .padding(10)
                                .background(.ultraThinMaterial, in: Capsule())
                        }
                    }
                    .padding(.bottom, 28)
                } else {
                    Text("Initializing Object Capture...")
                        .font(.system(size: 13))
                        .foregroundStyle(LabTheme.secondaryText)
                }
            }
            .navigationTitle("3D Object Capture")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Close") {
                        session?.cancel()
                        dismiss()
                    }
                }
            }
            .onAppear {
                guard session == nil, ObjectCaptureSession.isSupported else { return }
                let s = ObjectCaptureSession()
                let stamp = Int(Date().timeIntervalSince1970 * 1000)
                let dir = LocalLogLibraryManager.logsDirectoryURL().appendingPathComponent("ObjectCapture_\(stamp)", isDirectory: true)
                try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
                var cfg = ObjectCaptureSession.Configuration()
                cfg.isOverCaptureEnabled = true
                s.start(imagesDirectory: dir, configuration: cfg)
                captureDir = dir
                session = s
            }
            .onDisappear {
                session?.cancel()
                session = nil
            }
        }
    }
}
