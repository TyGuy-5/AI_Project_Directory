import SwiftUI
import Combine
import Foundation
@preconcurrency import AVFoundation
import Photos
import RoomPlan
import RealityKit
import SceneKit
import QuickLook
import UIKit

struct SpatialCapturePluginView: View {
    @ObservedObject var plugin: SpatialCapturePlugin
    @ObservedObject var context: SharedSensorContext
    let compact: Bool
    @State private var showSavedObjectViewer = false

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
                    MetricCell(
                        label: "OBJECT CAPTURE",
                        value: plugin.isObjectCaptureSupported ? "Supported (LiDAR)" : "Requires LiDAR Pro",
                        accent: plugin.isObjectCaptureSupported ? LabTheme.emerald : LabTheme.amber
                    )
                    Text(plugin.lastObjectCaptureNote)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(LabTheme.secondaryText)

                    HStack(spacing: 8) {
                        Button("Launch 3D Object Capture") {
                            plugin.openObjectCapture(context: context)
                        }
                        .buttonStyle(LabActionButtonStyle(color: LabTheme.navy, filledWhenInactive: true))
                        .disabled(!plugin.isObjectCaptureSupported)

                        if plugin.lastObjectUSDZURL != nil {
                            Button("View 3D") {
                                showSavedObjectViewer = true
                            }
                            .buttonStyle(LabActionButtonStyle(color: LabTheme.teal, filledWhenInactive: true))
                        }
                    }

                    if let url = plugin.lastObjectUSDZURL {
                        ShareLink(item: url) {
                            Label("Share \(url.lastPathComponent)", systemImage: "square.and.arrow.up")
                                .font(.system(size: 11, weight: .bold))
                        }
                    }
                }
            }
        }
        .onAppear {
            plugin.isObjectCaptureSupported = ObjectCaptureSession.isSupported
            PermissionService.objectCaptureSupportProvider = { ObjectCaptureSession.isSupported }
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
        .sheet(isPresented: $showSavedObjectViewer) {
            if let url = plugin.lastObjectUSDZURL {
                USDZModelInspectorSheet(url: url, title: "3D Object Model")
            }
        }
    }
}

// MARK: - RoomPlan Fullscreen Sheet

struct RoomPlanSheetView: View {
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

struct RoomCaptureContainerView: UIViewRepresentable {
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

// MARK: - RealityKit Object Capture Fullscreen Sheet (Multi-Pass Flip + On-Device USDZ + 3D Viewer)

struct ObjectCaptureSheetView: View {
    @ObservedObject var plugin: SpatialCapturePlugin
    @Environment(\.dismiss) private var dismiss

    private enum CapturePhase {
        case capturing
        case reconstructing
        case viewingModel(URL)
        case error(String)
    }

    @State private var phase: CapturePhase = .capturing
    @State private var session: ObjectCaptureSession? = nil
    @State private var sessionID = UUID()

    @State private var imagesDir: URL? = nil
    @State private var checkpointsDir: URL? = nil

    @State private var passNumber: Int = 1
    @State private var isFlippedPass: Bool = false
    @State private var showPassReview: Bool = false
    @State private var reviewedPassNumber: Int = 0

    @State private var photogrammetrySession: PhotogrammetrySession? = nil
    @State private var reconstructionProgress: Double = 0
    @State private var reconstructionStatus: String = "Preparing photogrammetry..."
    @State private var showQuickLookAR: Bool = false
    @State private var viewerResetToken = UUID()

    private var sessionStateTag: String {
        guard let session else { return "none" }
        switch session.state {
        case .initializing: return "initializing"
        case .ready: return "ready"
        case .detecting: return "detecting"
        case .capturing: return "capturing"
        case .finishing: return "finishing"
        case .completed: return "completed"
        case .failed: return "failed"
        @unknown default: return "other"
        }
    }

    var body: some View {
        NavigationStack {
            Group {
                switch phase {
                case .capturing:
                    captureContent
                case .reconstructing:
                    reconstructingContent
                case .viewingModel(let url):
                    modelViewerContent(url: url)
                case .error(let message):
                    errorContent(message: message)
                }
            }
            .navigationTitle(navigationTitleText)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Close") {
                        cancelAllWork()
                        dismiss()
                    }
                }
                if case .viewingModel(let url) = phase {
                    ToolbarItem(placement: .topBarTrailing) {
                        ShareLink(item: url) {
                            Image(systemName: "square.and.arrow.up")
                        }
                    }
                }
            }
        }
        .sheet(isPresented: $showQuickLookAR) {
            if case .viewingModel(let url) = phase {
                QuickLookPreviewView(url: url)
                    .ignoresSafeArea()
            }
        }
        .task {
            UIApplication.shared.isIdleTimerDisabled = true
            if session == nil, case .capturing = phase {
                await startNewSession()
            }
        }
        .onChange(of: sessionStateTag) { _, newTag in
            guard let session else { return }
            if newTag == "completed" {
                beginOnDeviceReconstruction(shotCount: session.numberOfShotsTaken)
            } else if newTag == "failed", case .failed(let err) = session.state {
                self.session = nil
                self.phase = .error(err.localizedDescription)
            }
        }
        .onChange(of: session?.userCompletedScanPass ?? false) { _, completedPass in
            if completedPass, reviewedPassNumber < passNumber {
                showPassReview = true
            }
        }
        .onDisappear {
            UIApplication.shared.isIdleTimerDisabled = false
            cancelAllWork()
        }
    }

    private var navigationTitleText: String {
        switch phase {
        case .capturing:
            return isFlippedPass ? "3D Capture · Pass \(passNumber) (Flipped)" : "3D Object Capture · Pass \(passNumber)"
        case .reconstructing:
            return "Building 3D Model"
        case .viewingModel:
            return "3D Model Preview"
        case .error:
            return "3D Object Capture"
        }
    }

    // MARK: - Phase 1: Live Capture & Flip Pass Review

    @ViewBuilder
    private var captureContent: some View {
        if let session, sessionStateTag != "completed", sessionStateTag != "failed" {
            if showPassReview {
                passReviewOverlay(for: session)
            } else {
                ZStack {
                    ObjectCaptureView(session: session)
                        .id(sessionID)
                        .ignoresSafeArea(edges: .bottom)

                    VStack {
                        // Top status & guidance banners
                        VStack(spacing: 6) {
                            if isFlippedPass, (sessionStateTag == "ready" || sessionStateTag == "detecting") {
                                Text("Keep a previously scanned edge visible so LiDAR aligns the flipped pass.")
                                    .font(.system(size: 11.5, weight: .semibold))
                                    .multilineTextAlignment(.center)
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 8)
                                    .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 10))
                            }

                            if let hint = primaryFeedbackHint(for: session) {
                                Text(hint)
                                    .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 6)
                                    .background(.ultraThinMaterial, in: Capsule())
                            }
                        }
                        .padding(.top, 12)
                        .padding(.horizontal, 16)

                        Spacer()

                        // Bottom live telemetry & controls
                        VStack(spacing: 10) {
                            if sessionStateTag == "capturing" {
                                Text("Pass \(passNumber) · Shots: \(session.numberOfShotsTaken)")
                                    .font(.system(size: 12, weight: .bold, design: .monospaced))
                                    .padding(.horizontal, 12)
                                    .padding(.vertical, 6)
                                    .background(.ultraThinMaterial, in: Capsule())
                            }
                            activeControls(for: session)
                        }
                        .padding(.bottom, 28)
                    }
                }
            }
        } else {
            VStack(spacing: 10) {
                ProgressView()
                Text("Initializing LiDAR Object Capture...")
                    .font(.system(size: 13))
                    .foregroundStyle(LabTheme.secondaryText)
            }
        }
    }

    @ViewBuilder
    private func activeControls(for session: ObjectCaptureSession) -> some View {
        HStack(spacing: 10) {
            switch session.state {
            case .ready:
                Button(isFlippedPass ? "Detect Flipped Object" : "Start Detecting") {
                    _ = session.startDetecting()
                }
                .buttonStyle(LabActionButtonStyle(color: LabTheme.cobalt, filledWhenInactive: true))

            case .detecting:
                Button("Reset Box") {
                    session.resetDetection()
                }
                .buttonStyle(LabActionButtonStyle(color: LabTheme.slate, filledWhenInactive: true))

                Button("Start Capturing") {
                    session.startCapturing()
                }
                .buttonStyle(LabActionButtonStyle(color: LabTheme.emerald, filledWhenInactive: true))

            case .capturing:
                if session.numberOfShotsTaken >= 15 {
                    Button("Flip / Next Pass") {
                        showPassReview = true
                    }
                    .buttonStyle(LabActionButtonStyle(color: LabTheme.cobalt, filledWhenInactive: true))
                }

                Button("Build 3D") {
                    session.finish()
                }
                .buttonStyle(LabActionButtonStyle(color: LabTheme.amber, filledWhenInactive: true))

            case .initializing:
                ProgressView("Starting LiDAR...")
                    .font(.system(size: 12, weight: .semibold, design: .monospaced))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(.ultraThinMaterial, in: Capsule())

            case .finishing:
                ProgressView("Finalizing scan passes...")
                    .font(.system(size: 12, weight: .semibold, design: .monospaced))
                    .padding(.horizontal, 14)
                    .padding(.vertical, 8)
                    .background(.ultraThinMaterial, in: Capsule())

            default:
                EmptyView()
            }
        }
    }

    /// Shown after an orbit completes (or when tapping "Flip / Next Pass") so the user can inspect point-cloud coverage and flip the object.
    @ViewBuilder
    private func passReviewOverlay(for session: ObjectCaptureSession) -> some View {
        VStack(spacing: 14) {
            ObjectCapturePointCloudView(session: session)
                .frame(maxWidth: .infinity, maxHeight: 320)
                .background(Color.black.opacity(0.9))
                .clipShape(RoundedRectangle(cornerRadius: 14))
                .padding(.horizontal, 16)

            VStack(spacing: 6) {
                Text("Pass \(passNumber) Complete (\(session.numberOfShotsTaken) total shots)")
                    .font(.headline)
                    .foregroundStyle(LabTheme.primaryText)

                Text("To seal the bottom for a floating 360° model, flip the object onto a new side while keeping a previously scanned edge visible for shared-edge alignment.")
                    .font(.system(size: 12))
                    .foregroundStyle(LabTheme.secondaryText)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 20)

                if session.feedback.contains(.objectNotFlippable) {
                    Text("Note: RealityKit flagged this surface as low-texture/symmetrical; ensure a distinct shared edge stays visible if flipping.")
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(LabTheme.amber)
                        .multilineTextAlignment(.center)
                        .padding(.horizontal, 20)
                }
            }

            VStack(spacing: 10) {
                Button {
                    reviewedPassNumber = passNumber
                    passNumber += 1
                    isFlippedPass = true
                    showPassReview = false
                    session.beginNewScanPassAfterFlip()
                } label: {
                    Label("Flip Object (Shared-Edge Pass \(passNumber + 1))", systemImage: "arrow.triangle.2.circlepath")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(LabActionButtonStyle(color: LabTheme.cobalt, filledWhenInactive: true))

                HStack(spacing: 10) {
                    Button {
                        reviewedPassNumber = passNumber
                        passNumber += 1
                        isFlippedPass = false
                        showPassReview = false
                        session.beginNewScanPass()
                    } label: {
                        Label("Add Angle", systemImage: "camera.rotate")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(LabActionButtonStyle(color: LabTheme.slate, filledWhenInactive: true))

                    Button {
                        showPassReview = false
                        session.finish()
                    } label: {
                        Label("Build 3D Model", systemImage: "cube.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(LabActionButtonStyle(color: LabTheme.emerald, filledWhenInactive: true))
                }

                Button("Continue Scanning Pass \(passNumber)") {
                    reviewedPassNumber = passNumber
                    showPassReview = false
                }
                .font(.system(size: 12, weight: .semibold))
                .foregroundStyle(LabTheme.secondaryText)
                .padding(.top, 2)
            }
            .padding(.horizontal, 16)
        }
        .padding(.vertical, 16)
    }

    private func primaryFeedbackHint(for session: ObjectCaptureSession) -> String? {
        let fb = session.feedback
        if fb.contains(.movingTooFast) { return "Move slower" }
        if fb.contains(.objectTooClose) { return "Step back slightly" }
        if fb.contains(.objectTooFar) { return "Move closer to object" }
        if fb.contains(.outOfFieldOfView) { return "Center object in frame" }
        if fb.contains(.environmentTooDark) || fb.contains(.environmentLowLight) { return "Need brighter even lighting" }
        if fb.contains(.overCapturing) { return "Enough shots here — rotate further or finish" }
        return nil
    }

    // MARK: - Phase 2: On-Device Photogrammetry Reconstruction

    private var reconstructingContent: some View {
        VStack(spacing: 16) {
            Image(systemName: "cube.transparent.fill")
                .font(.system(size: 46))
                .foregroundStyle(LabTheme.teal)

            Text("Reconstructing Watertight 3D Model")
                .font(.headline)
                .foregroundStyle(LabTheme.primaryText)

            ProgressView(value: reconstructionProgress, total: 1.0)
                .tint(LabTheme.teal)
                .padding(.horizontal, 36)

            Text(String(format: "%.0f%% · %@", reconstructionProgress * 100, reconstructionStatus))
                .font(.system(size: 12, design: .monospaced))
                .foregroundStyle(LabTheme.secondaryText)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 24)

            Button("Cancel Build") {
                photogrammetrySession?.cancel()
                photogrammetrySession = nil
                dismiss()
            }
            .buttonStyle(LabActionButtonStyle(color: LabTheme.crimson, filledWhenInactive: true))
            .padding(.top, 8)
        }
        .padding(24)
    }

    // MARK: - Phase 3: Embedded 360° Vacuum Studio 3D Viewer

    @ViewBuilder
    private func modelViewerContent(url: URL) -> some View {
        VStack(spacing: 0) {
            ZStack(alignment: .topTrailing) {
                SceneKitUSDZView(url: url, resetToken: viewerResetToken)
                    .ignoresSafeArea(edges: .horizontal)

                Button {
                    viewerResetToken = UUID()
                } label: {
                    Label("Reset Orbit", systemImage: "arrow.counterclockwise")
                        .font(.system(size: 11, weight: .semibold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(.ultraThinMaterial, in: Capsule())
                }
                .padding(12)
            }

            VStack(spacing: 10) {
                Text("Drag to orbit 360° (including underside) · Pinch to zoom")
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(LabTheme.secondaryText)

                HStack(spacing: 10) {
                    Button {
                        showQuickLookAR = true
                    } label: {
                        Label("Quick Look / AR", systemImage: "arkit")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(LabActionButtonStyle(color: LabTheme.cobalt, filledWhenInactive: true))

                    Button {
                        dismiss()
                    } label: {
                        Text("Done")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(LabActionButtonStyle(color: LabTheme.emerald, filledWhenInactive: true))
                }
            }
            .padding(16)
            .background(.bar)
        }
    }

    // MARK: - Error View

    @ViewBuilder
    private func errorContent(message: String) -> some View {
        VStack(spacing: 14) {
            Image(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 44))
                .foregroundStyle(LabTheme.crimson)
            Text("3D Object Capture Error")
                .font(.headline)
                .foregroundStyle(LabTheme.primaryText)
            Text(message)
                .font(.system(size: 12, design: .monospaced))
                .foregroundStyle(LabTheme.secondaryText)
                .multilineTextAlignment(.center)

            Button("Start New Scan") {
                passNumber = 1
                isFlippedPass = false
                showPassReview = false
                reviewedPassNumber = 0
                phase = .capturing
                Task { await startNewSession() }
            }
            .buttonStyle(LabActionButtonStyle(color: LabTheme.cobalt, filledWhenInactive: true))
        }
        .padding(24)
    }

    // MARK: - Lifecycle & Pipeline Helpers

    @MainActor
    private func startNewSession() async {
        guard ObjectCaptureSession.isSupported else {
            phase = .error("LiDAR Object Capture is not supported on this device.")
            return
        }

        // Wait for any previous AVCaptureSession.stopRunning() on SharedCameraQueue to finish
        await withCheckedContinuation { continuation in
            SharedCameraQueue.queue.async {
                continuation.resume()
            }
        }

        let stamp = Int(Date().timeIntervalSince1970 * 1000)
        let workRoot = FileManager.default.temporaryDirectory
            .appendingPathComponent("ObjectCaptureWork_\(stamp)", isDirectory: true)
        let imgs = workRoot.appendingPathComponent("Images", isDirectory: true)
        let ckpts = workRoot.appendingPathComponent("Checkpoints", isDirectory: true)

        do {
            try FileManager.default.createDirectory(at: imgs, withIntermediateDirectories: true)
            try FileManager.default.createDirectory(at: ckpts, withIntermediateDirectories: true)
        } catch {
            phase = .error("Could not prepare capture directories: \(error.localizedDescription)")
            return
        }

        var cfg = ObjectCaptureSession.Configuration()
        cfg.checkpointDirectory = ckpts
        cfg.isOverCaptureEnabled = true

        let newSession = ObjectCaptureSession()
        newSession.start(imagesDirectory: imgs, configuration: cfg)

        imagesDir = imgs
        checkpointsDir = ckpts
        sessionID = UUID()
        session = newSession
    }

    @MainActor
    private func beginOnDeviceReconstruction(shotCount: Int) {
        guard let imgs = imagesDir, let ckpts = checkpointsDir else {
            phase = .error("Capture directory unavailable for reconstruction.")
            return
        }

        // Release ObjectCaptureSession FIRST to unmount ObjectCaptureView and free Metal/RAM for Photogrammetry
        self.session = nil
        self.showPassReview = false

        guard PhotogrammetrySession.isSupported else {
            phase = .error("On-device Photogrammetry is not supported on this device.")
            return
        }

        self.phase = .reconstructing
        self.reconstructionProgress = 0
        self.reconstructionStatus = "Aligning \(shotCount) shots & masking background..."

        let stamp = Int(Date().timeIntervalSince1970 * 1000)
        let outURL = LocalLogLibraryManager.logsDirectoryURL()
            .appendingPathComponent("object3d_\(stamp).usdz")

        Task { @MainActor in
            do {
                var pgConfig = PhotogrammetrySession.Configuration()
                pgConfig.checkpointDirectory = ckpts
                // Strips floor/tabletop so flipped multi-pass objects float cleanly in a vacuum
                pgConfig.isObjectMaskingEnabled = true

                let pg = try PhotogrammetrySession(input: imgs, configuration: pgConfig)
                self.photogrammetrySession = pg

                // .reduced is the supported on-device iOS Photogrammetry detail level
                let request = PhotogrammetrySession.Request.modelFile(url: outURL, detail: .reduced)
                try pg.process(requests: [request])

                var producedURL: URL? = nil
                for try await output in pg.outputs {
                    switch output {
                    case .requestProgress(_, let fraction):
                        self.reconstructionProgress = fraction
                        if fraction < 0.45 {
                            self.reconstructionStatus = "Matching shared edges & point cloud..."
                        } else if fraction < 0.80 {
                            self.reconstructionStatus = "Meshing watertight 3D surface..."
                        } else {
                            self.reconstructionStatus = "Baking textures & exporting USDZ..."
                        }
                    case .requestComplete(_, let result):
                        if case .modelFile(let url) = result {
                            producedURL = url
                        }
                    case .requestError(_, let err):
                        self.photogrammetrySession = nil
                        self.phase = .error("Reconstruction failed: \(err.localizedDescription)")
                        return
                    case .processingCancelled:
                        self.photogrammetrySession = nil
                        return
                    case .processingComplete:
                        self.photogrammetrySession = nil
                        if let finalURL = producedURL ?? (FileManager.default.fileExists(atPath: outURL.path) ? outURL : nil) {
                            self.plugin.lastObjectUSDZURL = finalURL
                            self.plugin.lastObjectCaptureNote = "\(finalURL.lastPathComponent) (\(passNumber) pass\(passNumber == 1 ? "" : "es"), \(shotCount) shots)"
                            self.plugin.statusText = "Built \(finalURL.lastPathComponent)"
                            self.plugin.boundContext?.logLibrary?.refreshFiles()
                            // Clean up temporary working images/checkpoints once USDZ is saved
                            try? FileManager.default.removeItem(at: imgs.deletingLastPathComponent())
                            self.phase = .viewingModel(finalURL)
                        } else {
                            self.phase = .error("Photogrammetry finished without generating a USDZ file.")
                        }
                        return
                    default:
                        break
                    }
                }
            } catch {
                self.photogrammetrySession = nil
                self.phase = .error("Photogrammetry error: \(error.localizedDescription)")
            }
        }
    }

    @MainActor
    private func cancelAllWork() {
        if let session, sessionStateTag != "completed" {
            session.cancel()
        }
        session = nil
        photogrammetrySession?.cancel()
        photogrammetrySession = nil
    }
}

// MARK: - Standalone USDZ Inspector Sheet (for reopening saved scans from the dashboard card)

struct USDZModelInspectorSheet: View {
    let url: URL
    let title: String
    @Environment(\.dismiss) private var dismiss
    @State private var showQuickLook = false
    @State private var resetToken = UUID()

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                SceneKitUSDZView(url: url, resetToken: resetToken)
                    .ignoresSafeArea(edges: .horizontal)

                HStack(spacing: 10) {
                    Button {
                        resetToken = UUID()
                    } label: {
                        Label("Reset Orbit", systemImage: "arrow.counterclockwise")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(LabActionButtonStyle(color: LabTheme.slate, filledWhenInactive: true))

                    Button {
                        showQuickLook = true
                    } label: {
                        Label("Quick Look / AR", systemImage: "arkit")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(LabActionButtonStyle(color: LabTheme.cobalt, filledWhenInactive: true))
                }
                .padding(14)
                .background(.bar)
            }
            .navigationTitle(title)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Done") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    ShareLink(item: url) {
                        Image(systemName: "square.and.arrow.up")
                    }
                }
            }
            .sheet(isPresented: $showQuickLook) {
                QuickLookPreviewView(url: url)
                    .ignoresSafeArea()
            }
        }
    }
}

// MARK: - Centered 360° Vacuum Studio SceneKit USDZ Viewer

struct SceneKitUSDZView: UIViewRepresentable {
    let url: URL
    let resetToken: UUID

    final class Coordinator {
        var lastResetToken: UUID?
        var lastLoadedURL: URL?
    }

    func makeCoordinator() -> Coordinator { Coordinator() }

    func makeUIView(context: Context) -> SCNView {
        let view = SCNView(frame: .zero)
        view.backgroundColor = UIColor(red: 0.08, green: 0.09, blue: 0.11, alpha: 1.0)
        view.allowsCameraControl = true
        view.autoenablesDefaultLighting = true
        view.antialiasingMode = .multisampling4X
        loadCenteredScene(into: view, context: context)
        return view
    }

    func updateUIView(_ uiView: SCNView, context: Context) {
        if context.coordinator.lastLoadedURL != url || context.coordinator.lastResetToken != resetToken {
            loadCenteredScene(into: uiView, context: context)
        }
    }

    private func loadCenteredScene(into view: SCNView, context: Context) {
        context.coordinator.lastLoadedURL = url
        context.coordinator.lastResetToken = resetToken

        let scene = (try? SCNScene(url: url, options: nil)) ?? SCNScene()

        // Wrap and center the model at (0, 0, 0) so orbital gestures rotate smoothly around its center
        let modelContainer = SCNNode()
        for child in scene.rootNode.childNodes {
            modelContainer.addChildNode(child)
        }
        scene.rootNode.addChildNode(modelContainer)

        let (minVec, maxVec) = modelContainer.boundingBox
        let cx = (minVec.x + maxVec.x) * 0.5
        let cy = (minVec.y + maxVec.y) * 0.5
        let cz = (minVec.z + maxVec.z) * 0.5
        modelContainer.position = SCNVector3(-cx, -cy, -cz)

        let dx = maxVec.x - minVec.x
        let dy = maxVec.y - minVec.y
        let dz = maxVec.z - minVec.z
        let radius = max(sqrt(dx * dx + dy * dy + dz * dz) * 0.5, 0.05)

        // Soft ambient fill so the flipped underside is well lit when orbiting beneath it
        let ambientNode = SCNNode()
        let ambientLight = SCNLight()
        ambientLight.type = .ambient
        ambientLight.intensity = 450
        ambientNode.light = ambientLight
        scene.rootNode.addChildNode(ambientNode)

        let cameraNode = SCNNode()
        let camera = SCNCamera()
        camera.automaticallyAdjustsZRange = true
        camera.fieldOfView = 45
        cameraNode.camera = camera
        cameraNode.position = SCNVector3(0, radius * 0.35, radius * 2.6)
        cameraNode.look(at: SCNVector3Zero)
        scene.rootNode.addChildNode(cameraNode)

        view.scene = scene
        view.pointOfView = cameraNode
    }
}

// MARK: - Native Quick Look / AR Preview

struct QuickLookPreviewView: UIViewControllerRepresentable {
    let url: URL

    final class Coordinator: NSObject, QLPreviewControllerDataSource {
        let url: URL
        init(url: URL) { self.url = url }

        func numberOfPreviewItems(in controller: QLPreviewController) -> Int { 1 }
        func previewController(_ controller: QLPreviewController, previewItemAt index: Int) -> QLPreviewItem {
            url as NSURL
        }
    }

    func makeCoordinator() -> Coordinator { Coordinator(url: url) }

    func makeUIViewController(context: Context) -> QLPreviewController {
        let controller = QLPreviewController()
        controller.dataSource = context.coordinator
        return controller
    }

    func updateUIViewController(_ uiViewController: QLPreviewController, context: Context) {}
}
