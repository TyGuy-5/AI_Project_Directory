import SwiftUI
import Combine
import Foundation
@preconcurrency import AVFoundation
import Photos
import UIKit

@MainActor
final class MacroFocusStackPlugin: NSObject, InstrumentPlugin, ObservableObject {
    let id = "plugin.macroFocusStack"
    let title = "Macro Focus-Stacking Helper"
    let subtitle = "Ultra Wide macro lensPosition stepping (0.0–1.0) bracketed burst"
    let icon = "camera.macro"
    let accent = LabTheme.emerald
    let category = InstrumentCategory.opticsVision

    let infoOverview = "Uses the rear Ultra Wide macro lens with programmatic setFocusModeLocked(lensPosition:) stepping across a configurable focus range (0.0 near to 1.0 infinity) to capture focus-bracketed photo sequences ready for depth stacking."
    let hardwareSource = "AVCaptureDevice.builtInUltraWideCamera | Locked LensPosition Stepping | Photos"
    let usageTips = "Position the Ultra Wide lens 2-10 cm from a circuit board, insect, or mineral. Set Near/Far lensPosition bounds and frame count, then tap Capture Stack."

    @Published var nearPosition: Double = 0.05
    @Published var farPosition: Double = 0.55
    @Published var stepCount: Int = 6
    @Published var isCapturing: Bool = false
    @Published var capturedCount: Int = 0
    @Published var saveToPhotos: Bool = true
    @Published var lastThumbnails: [UIImage] = []
    @Published var statusText: String = "Macro Bracket Standby"

    private let session = AVCaptureSession()
    private let photoOutput = AVCapturePhotoOutput()
    private let queue = DispatchQueue(label: "com.sensorhub.macrostack", qos: .userInitiated)
    private var ultraWideDevice: AVCaptureDevice?
    private var pendingPositions: [Float] = []
    private nonisolated(unsafe) var isConfigured: Bool = false

    func captureBracket(context: SharedSensorContext) {
        context.pauseConflictingCameras()
        guard !isCapturing else { return }
        isCapturing = true
        capturedCount = 0
        lastThumbnails.removeAll()
        statusText = "Initializing Ultra Wide Macro..."

        let count = max(2, stepCount)
        var positions: [Float] = []
        for i in 0..<count {
            let frac = Double(i) / Double(count - 1)
            positions.append(Float(nearPosition + (farPosition - nearPosition) * frac))
        }
        pendingPositions = positions

        AVCaptureDevice.requestAccess(for: .video) { granted in
            Task { @MainActor [weak self] in
                guard let self else { return }
                guard granted else {
                    self.isCapturing = false
                    self.statusText = "Camera permission denied"
                    return
                }
                self.startAndStep()
            }
        }
    }

    private func startAndStep() {
        let ses = session
        let out = photoOutput
        queue.async { [weak self] in
            guard let self else { return }
            if !self.isConfigured {
                ses.beginConfiguration()
                ses.sessionPreset = .photo
                let cam = AVCaptureDevice.default(.builtInUltraWideCamera, for: .video, position: .back)
                    ?? AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back)
                if let cam, let input = try? AVCaptureDeviceInput(device: cam), ses.canAddInput(input) {
                    ses.addInput(input)
                    Task { @MainActor [weak self] in self?.ultraWideDevice = cam }
                }
                if ses.canAddOutput(out) { ses.addOutput(out) }
                ses.commitConfiguration()
                self.isConfigured = true
            }
            if !ses.isRunning { ses.startRunning() }
            Task { @MainActor [weak self] in
                self?.shootNextStep()
            }
        }
    }

    private func shootNextStep() {
        guard !pendingPositions.isEmpty, let dev = ultraWideDevice else {
            finishStack()
            return
        }
        let pos = pendingPositions.removeFirst()
        statusText = String(format: "Stepping lensPosition %.2f...", pos)
        let out = photoOutput

        queue.async { [weak self] in
            guard let self else { return }
            if dev.isLockingFocusWithCustomLensPositionSupported {
                try? dev.lockForConfiguration()
                dev.setFocusModeLocked(lensPosition: pos) { _ in
                    self.queue.asyncAfter(deadline: .now() + 0.14) {
                        let settings = AVCapturePhotoSettings()
                        out.capturePhoto(with: settings, delegate: self)
                    }
                }
                dev.unlockForConfiguration()
            } else {
                let settings = AVCapturePhotoSettings()
                out.capturePhoto(with: settings, delegate: self)
            }
        }
    }

    private func finishStack() {
        let ses = session
        queue.async {
            if ses.isRunning { ses.stopRunning() }
        }
        isCapturing = false
        statusText = "Captured \(capturedCount) focus-bracketed frames"
    }

    func pause() {
        pendingPositions.removeAll()
        let ses = session
        queue.async {
            if ses.isRunning { ses.stopRunning() }
        }
        isCapturing = false
    }

    func resume() {}

    func makeBody(compact: Bool, context: SharedSensorContext) -> AnyView {
        AnyView(MacroFocusStackView(plugin: self, context: context, compact: compact))
    }
}

extension MacroFocusStackPlugin: AVCapturePhotoCaptureDelegate {
    nonisolated func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        let data = photo.fileDataRepresentation()
        Task { @MainActor [weak self] in
            guard let self else { return }
            if let data, let img = UIImage(data: data) {
                self.capturedCount += 1
                self.lastThumbnails.append(img)
                let stamp = Int(Date().timeIntervalSince1970 * 1000)
                let url = LocalLogLibraryManager.logsDirectoryURL().appendingPathComponent("macro_\(stamp)_\(self.capturedCount).jpg")
                try? data.write(to: url)

                if self.saveToPhotos {
                    PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
                        guard status == .authorized || status == .limited else { return }
                        PHPhotoLibrary.shared().performChanges {
                            let req = PHAssetCreationRequest.forAsset()
                            req.addResource(with: .photo, data: data, options: nil)
                        }
                    }
                }
            }
            self.shootNextStep()
        }
    }
}

private struct MacroFocusStackView: View {
    @ObservedObject var plugin: MacroFocusStackPlugin
    @ObservedObject var context: SharedSensorContext
    let compact: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(plugin.capturedCount)/\(plugin.stepCount) Frames")
                        .font(.system(size: 16, weight: .bold, design: .monospaced))
                        .foregroundStyle(LabTheme.primaryText)
                    Text(plugin.statusText)
                        .font(.system(size: 11))
                        .foregroundStyle(LabTheme.secondaryText)
                        .lineLimit(1)
                }
                Spacer()
                Button(plugin.isCapturing ? "Stacking..." : "Capture Stack") {
                    plugin.captureBracket(context: context)
                }
                .font(.system(size: 12, weight: .bold))
                .padding(.horizontal, 12)
                .frame(minHeight: 38)
                .background(LabTheme.emerald.opacity(0.14))
                .foregroundStyle(LabTheme.emerald)
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .disabled(plugin.isCapturing)
            }

            if !compact {
                VStack(spacing: 6) {
                    HStack {
                        Text(String(format: "Near: %.2f", plugin.nearPosition))
                            .font(.system(size: 11, design: .monospaced))
                        Slider(value: $plugin.nearPosition, in: 0.0...0.95, step: 0.05)
                    }
                    HStack {
                        Text(String(format: "Far:  %.2f", plugin.farPosition))
                            .font(.system(size: 11, design: .monospaced))
                        Slider(value: $plugin.farPosition, in: 0.05...1.0, step: 0.05)
                    }
                    HStack {
                        Stepper("Steps: \(plugin.stepCount)", value: $plugin.stepCount, in: 2...15)
                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                        Toggle("Photos", isOn: $plugin.saveToPhotos)
                            .font(.system(size: 11, weight: .semibold))
                    }
                }

                if !plugin.lastThumbnails.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(Array(plugin.lastThumbnails.enumerated()), id: \.offset) { _, img in
                                Image(uiImage: img)
                                    .resizable()
                                    .scaledToFill()
                                    .frame(width: 56, height: 56)
                                    .clipShape(RoundedRectangle(cornerRadius: 6))
                            }
                        }
                    }
                }
            }
        }
    }
}
