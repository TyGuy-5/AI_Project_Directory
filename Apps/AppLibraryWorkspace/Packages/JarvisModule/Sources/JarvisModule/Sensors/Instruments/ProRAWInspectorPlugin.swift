import SwiftUI
import Combine
import Foundation
@preconcurrency import AVFoundation
import ImageIO
import Photos
import UIKit

@MainActor
final class ProRAWInspectorPlugin: NSObject, InstrumentPlugin, ObservableObject {
    let id = "plugin.proRawInspector"
    let title = "ProRAW DNG & EXIF Inspector"
    let subtitle = "Capture 12-bit DNG/ProRAW & inspect EXIF, DNG & MakerNote metadata"
    let icon = "camera.filters"
    let accent = LabTheme.slate
    let category = InstrumentCategory.opticsVision

    let infoOverview = "Captures raw 12-bit Bayer DNG or Apple ProRAW DNG files via AVCapturePhotoOutput and parses the full ImageIO metadata dictionary tree including EXIF shutter/ISO/focal length, DNG calibration matrices, and Apple MakerNote tags."
    let hardwareSource = "AVCapturePhotoOutput (Apple ProRAW / Bayer DNG) | ImageIO CGImageSource"
    let usageTips = "Tap Capture Raw DNG to shoot a raw frame from the rear Main camera, inspect its DNG/EXIF/MakerNote properties below, and optionally share or save the DNG file."

    @Published var isCapturing: Bool = false
    @Published var proRAWSupported: Bool = false
    @Published var preferAppleProRAW: Bool = true
    @Published var statusText: String = "DNG Inspector Standby"
    @Published var dngFileURL: URL? = nil
    @Published var fileSizeMB: Double = 0
    @Published var metadataRows: [(key: String, value: String)] = []

    private let session = AVCaptureSession()
    private let photoOutput = AVCapturePhotoOutput()
    private let queue = DispatchQueue(label: "com.sensorhub.proraw", qos: .userInitiated)
    private nonisolated(unsafe) var isConfigured: Bool = false

    func captureDNG(context: SharedSensorContext) {
        context.pauseConflictingCameras()
        isCapturing = true
        statusText = "Preparing 12-bit Raw pipeline..."

        AVCaptureDevice.requestAccess(for: .video) { granted in
            Task { @MainActor [weak self] in
                guard let self else { return }
                guard granted else {
                    self.isCapturing = false
                    self.statusText = "Camera permission denied"
                    return
                }
                self.configureAndShoot()
            }
        }
    }

    private func configureAndShoot() {
        let ses = session
        let out = photoOutput
        let wantProRAW = preferAppleProRAW

        queue.async { [weak self] in
            guard let self else { return }
            if !self.isConfigured {
                ses.beginConfiguration()
                ses.sessionPreset = .photo
                if let cam = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
                   let input = try? AVCaptureDeviceInput(device: cam),
                   ses.canAddInput(input) {
                    ses.addInput(input)
                }
                if ses.canAddOutput(out) {
                    ses.addOutput(out)
                }
                out.isAppleProRAWEnabled = out.isAppleProRAWSupported
                ses.commitConfiguration()
                self.isConfigured = true
            }
            if !ses.isRunning { ses.startRunning() }

            let proFormats = out.availableRawPhotoPixelFormatTypes.filter {
                AVCapturePhotoOutput.isAppleProRAWPixelFormat($0)
            }
            let proAvailable = out.isAppleProRAWSupported && !proFormats.isEmpty
            let rawType: OSType? = (wantProRAW && proAvailable)
                ? proFormats.first
                : out.availableRawPhotoPixelFormatTypes.first

            Task { @MainActor [weak self] in
                self?.proRAWSupported = proAvailable
            }

            guard let rawType else {
                Task { @MainActor [weak self] in
                    self?.isCapturing = false
                    self?.statusText = "Raw DNG unavailable on this lens/device"
                }
                return
            }

            let settings = AVCapturePhotoSettings(rawPixelFormatType: rawType)
            out.capturePhoto(with: settings, delegate: self)
        }
    }

    private func parseMetadata(from data: Data) -> [(String, String)] {
        guard let src = CGImageSourceCreateWithData(data as CFData, nil),
              let props = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [String: Any] else {
            return []
        }
        var rows: [(String, String)] = []
        func appendDict(_ name: String, _ dict: [String: Any]?) {
            guard let dict else { return }
            for key in dict.keys.sorted() {
                let val = dict[key]
                let desc = String(describing: val ?? "--")
                rows.append(("\(name).\(key)", String(desc.prefix(120))))
            }
        }
        for topKey in ["PixelWidth", "PixelHeight", "ColorModel", "Depth", "ProfileName"] {
            if let v = props[topKey] { rows.append((topKey, "\(v)")) }
        }
        appendDict("EXIF", props[kCGImagePropertyExifDictionary as String] as? [String: Any])
        appendDict("TIFF", props[kCGImagePropertyTIFFDictionary as String] as? [String: Any])
        appendDict("DNG", props[kCGImagePropertyDNGDictionary as String] as? [String: Any])
        appendDict("MakerApple", props[kCGImagePropertyMakerAppleDictionary as String] as? [String: Any])
        return rows
    }

    func pause() {
        let ses = session
        queue.async {
            if ses.isRunning { ses.stopRunning() }
        }
        isCapturing = false
    }

    func resume() {}

    func makeBody(compact: Bool, context: SharedSensorContext) -> AnyView {
        AnyView(ProRAWInspectorView(plugin: self, context: context, compact: compact))
    }
}

extension ProRAWInspectorPlugin: AVCapturePhotoCaptureDelegate {
    nonisolated func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        let data = photo.fileDataRepresentation()
        let errText = error?.localizedDescription
        let isRaw = photo.isRawPhoto

        Task { @MainActor [weak self] in
            guard let self else { return }
            self.pause()
            self.isCapturing = false
            if let errText {
                self.statusText = "Capture failed: \(errText)"
                return
            }
            guard let data else {
                self.statusText = "No DNG data returned"
                return
            }

            let stamp = Int(Date().timeIntervalSince1970)
            let url = LocalLogLibraryManager.logsDirectoryURL().appendingPathComponent("capture_\(stamp).dng")
            try? data.write(to: url)
            self.dngFileURL = url
            self.fileSizeMB = Double(data.count) / 1_048_576.0
            self.metadataRows = self.parseMetadata(from: data)
            self.statusText = String(format: "%@ DNG Captured (%.1f MB, %d tags)", isRaw ? "12-bit" : "Photo", self.fileSizeMB, self.metadataRows.count)

            PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
                guard status == .authorized || status == .limited else { return }
                PHPhotoLibrary.shared().performChanges {
                    let req = PHAssetCreationRequest.forAsset()
                    req.addResource(with: .photo, data: data, options: nil)
                }
            }
        }
    }
}

private struct ProRAWInspectorView: View {
    @ObservedObject var plugin: ProRAWInspectorPlugin
    @ObservedObject var context: SharedSensorContext
    let compact: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(plugin.dngFileURL != nil ? String(format: "%.1f MB DNG", plugin.fileSizeMB) : "12-Bit DNG Ready")
                        .font(.system(size: 16, weight: .bold, design: .monospaced))
                        .foregroundStyle(LabTheme.primaryText)
                    Text(plugin.statusText)
                        .font(.system(size: 11))
                        .foregroundStyle(LabTheme.secondaryText)
                        .lineLimit(1)
                }
                Spacer()
                Button(plugin.isCapturing ? "Shooting..." : "Capture DNG") {
                    plugin.captureDNG(context: context)
                }
                .font(.system(size: 12, weight: .bold))
                .padding(.horizontal, 12)
                .frame(minHeight: 38)
                .background(LabTheme.slate.opacity(0.14))
                .foregroundStyle(LabTheme.slate)
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .disabled(plugin.isCapturing)
            }

            if !compact {
                HStack {
                    Toggle("Prefer Apple ProRAW", isOn: $plugin.preferAppleProRAW)
                        .font(.system(size: 12, weight: .semibold))
                    if let url = plugin.dngFileURL {
                        ShareLink(item: url) {
                            Label("Share DNG", systemImage: "square.and.arrow.up")
                                .font(.system(size: 11, weight: .bold))
                                .padding(.horizontal, 10)
                                .frame(minHeight: 32)
                                .background(LabTheme.cobalt.opacity(0.14))
                                .foregroundStyle(LabTheme.cobalt)
                                .clipShape(RoundedRectangle(cornerRadius: 7))
                        }
                    }
                }

                if !plugin.metadataRows.isEmpty {
                    ScrollView {
                        LazyVStack(alignment: .leading, spacing: 4) {
                            ForEach(Array(plugin.metadataRows.enumerated()), id: \.offset) { _, row in
                                HStack(alignment: .top) {
                                    Text(row.key)
                                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                                        .foregroundStyle(LabTheme.cobalt)
                                        .frame(width: 135, alignment: .leading)
                                    Text(row.value)
                                        .font(.system(size: 10, design: .monospaced))
                                        .foregroundStyle(LabTheme.primaryText)
                                        .frame(maxWidth: .infinity, alignment: .leading)
                                }
                                .padding(.vertical, 2)
                            }
                        }
                        .padding(8)
                    }
                    .frame(height: 150)
                    .background(LabTheme.wellSurface)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                }
            }
        }
    }
}
