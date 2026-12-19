import SwiftUI
import Combine
import Foundation
@preconcurrency import AVFoundation
import Photos
import RoomPlan
import RealityKit
import UIKit

struct SpatialCapturePluginView: View {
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

// MARK: - RealityKit Object Capture Fullscreen Sheet

struct ObjectCaptureSheetView: View {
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
