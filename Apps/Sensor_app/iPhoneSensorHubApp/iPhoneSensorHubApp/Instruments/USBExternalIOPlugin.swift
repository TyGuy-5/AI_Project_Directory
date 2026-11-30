import SwiftUI
import Combine
import Foundation
import UIKit
import UniformTypeIdentifiers
import QuartzCore

struct ExternalDisplayInfo: Identifiable {
    let id: String
    let resolution: String
    let scale: CGFloat
    let maxHz: Int
}

struct MountedVolumeInfo: Identifiable {
    let id: String
    let name: String
    let freeGB: Double
    let totalGB: Double
    let isRemovable: Bool
}

@MainActor
final class USBExternalIOPlugin: InstrumentPlugin, ObservableObject {
    let id = "plugin.usbExternalIO"
    let title = "USB-C Storage & DisplayPort Inspector"
    let subtitle = "External USB 3 drive MB/s benchmark & USB-C DisplayPort telemetry"
    let icon = "externaldrive.connected.to.line.below"
    let accent = LabTheme.slate
    let category = InstrumentCategory.siliconSystem

    let infoOverview = "Inspects mounted storage volumes and external USB-C DisplayPort / AirPlay displays (pixel resolution, scale factor, max Hz), and benchmarks sequential read/write MB/s against either internal flash or a user-selected external USB 3 drive folder."
    let hardwareSource = "FileManager Volume ResourceKeys | Security-Scoped Folder Benchmark | UIScreen DisplayPort"
    let usageTips = "Connect a USB-C SSD or external monitor, tap Scan I/O, or tap Pick USB Folder to run a 64 MB sequential read/write throughput test directly on the external drive."

    @Published var volumes: [MountedVolumeInfo] = []
    @Published var externalDisplays: [ExternalDisplayInfo] = []
    @Published var writeMBps: Double? = nil
    @Published var readMBps: Double? = nil
    @Published var benchmarkTargetName: String = "Internal Sandbox"
    @Published var showFolderPicker: Bool = false
    @Published var isBenchmarking: Bool = false
    @Published var statusText: String = "Tap Scan I/O to inspect buses"

    private var customFolderURL: URL? = nil

    func scanIO() {
        var vols: [MountedVolumeInfo] = []
        let keys: [URLResourceKey] = [.volumeNameKey, .volumeIsRemovableKey, .volumeTotalCapacityKey, .volumeAvailableCapacityForImportantUsageKey]
        if let urls = FileManager.default.mountedVolumeURLs(includingResourceValuesForKeys: keys, options: []) {
            for u in urls {
                if let rv = try? u.resourceValues(forKeys: Set(keys)) {
                    let name = rv.volumeName ?? u.lastPathComponent
                    let total = Double(rv.volumeTotalCapacity ?? 0) / 1_000_000_000.0
                    let free = Double(rv.volumeAvailableCapacityForImportantUsage ?? 0) / 1_000_000_000.0
                    let rem = rv.volumeIsRemovable ?? false
                    vols.append(MountedVolumeInfo(id: u.path, name: name, freeGB: free, totalGB: total, isRemovable: rem))
                }
            }
        }
        volumes = vols

        var displays: [ExternalDisplayInfo] = []
        for (idx, scene) in UIApplication.shared.connectedScenes.enumerated() {
            if let winScene = scene as? UIWindowScene {
                let scr = winScene.screen
                let isExt = scr != UIScreen.main
                let w = Int(scr.nativeBounds.width)
                let h = Int(scr.nativeBounds.height)
                displays.append(ExternalDisplayInfo(
                    id: "\(idx)",
                    resolution: "\(w)×\(h) \(isExt ? "(External)" : "(Built-In)")",
                    scale: scr.scale,
                    maxHz: scr.maximumFramesPerSecond
                ))
            }
        }
        externalDisplays = displays
        statusText = "\(vols.count) volumes | \(displays.count) display scene(s)"
    }

    func setPickedFolder(_ url: URL) {
        customFolderURL = url
        benchmarkTargetName = url.lastPathComponent
        statusText = "Target set: \(url.lastPathComponent)"
    }

    func runStorageBenchmark() {
        guard !isBenchmarking else { return }
        isBenchmarking = true
        statusText = "Benchmarking 32 MB sequential I/O..."
        let picked = customFolderURL

        Task.detached(priority: .userInitiated) {
            let granted = picked?.startAccessingSecurityScopedResource() ?? false
            defer {
                if granted { picked?.stopAccessingSecurityScopedResource() }
            }
            let baseDir = picked ?? FileManager.default.temporaryDirectory
            let testFile = baseDir.appendingPathComponent("sensorhub_bench_\(Int(Date().timeIntervalSince1970)).bin")
            let mb = 32
            let payload = Data(repeating: 0xA5, count: mb * 1024 * 1024)

            let tW0 = CACurrentMediaTime()
            try? payload.write(to: testFile, options: .atomic)
            let wElapsed = max(1e-4, CACurrentMediaTime() - tW0)

            let tR0 = CACurrentMediaTime()
            _ = try? Data(contentsOf: testFile)
            let rElapsed = max(1e-4, CACurrentMediaTime() - tR0)

            try? FileManager.default.removeItem(at: testFile)

            let wSpeed = Double(mb) / wElapsed
            let rSpeed = Double(mb) / rElapsed

            await MainActor.run {
                self.writeMBps = wSpeed
                self.readMBps = rSpeed
                self.isBenchmarking = false
                self.statusText = String(format: "Write %.0f MB/s | Read %.0f MB/s", wSpeed, rSpeed)
            }
        }
    }

    func pause() {}
    func resume() {}

    func makeBody(compact: Bool, context: SharedSensorContext) -> AnyView {
        AnyView(USBExternalIOView(plugin: self, compact: compact))
    }
}

private struct FolderPickerSheet: UIViewControllerRepresentable {
    let onPick: (URL) -> Void
    func makeCoordinator() -> Coordinator { Coordinator(onPick: onPick) }
    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.folder])
        picker.delegate = context.coordinator
        return picker
    }
    func updateUIViewController(_ uiViewController: UIDocumentPickerViewController, context: Context) {}

    final class Coordinator: NSObject, UIDocumentPickerDelegate {
        let onPick: (URL) -> Void
        init(onPick: @escaping (URL) -> Void) { self.onPick = onPick }
        nonisolated func documentPicker(_ controller: UIDocumentPickerViewController, didPickDocumentsAt urls: [URL]) {
            guard let first = urls.first else { return }
            Task { @MainActor in onPick(first) }
        }
    }
}

private struct USBExternalIOView: View {
    @ObservedObject var plugin: USBExternalIOPlugin
    let compact: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(plugin.benchmarkTargetName)
                        .font(.system(size: 15, weight: .bold, design: .monospaced))
                        .foregroundStyle(LabTheme.primaryText)
                    Text(plugin.statusText)
                        .font(.system(size: 11))
                        .foregroundStyle(LabTheme.secondaryText)
                        .lineLimit(1)
                }
                Spacer()
                Button("Scan I/O") { plugin.scanIO() }
                    .font(.system(size: 12, weight: .bold))
                    .padding(.horizontal, 12)
                    .frame(minHeight: 38)
                    .background(LabTheme.slate.opacity(0.14))
                    .foregroundStyle(LabTheme.slate)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
            }

            HStack(spacing: 10) {
                MetricCell(label: "WRITE MB/S", value: plugin.writeMBps.map { String(format: "%.0f", $0) } ?? "--")
                MetricCell(label: "READ MB/S", value: plugin.readMBps.map { String(format: "%.0f", $0) } ?? "--")
                MetricCell(label: "DISPLAYS", value: "\(plugin.externalDisplays.count)")
            }

            if !compact {
                HStack(spacing: 8) {
                    Button("Pick USB Folder") { plugin.showFolderPicker = true }
                        .font(.system(size: 11, weight: .bold))
                        .frame(maxWidth: .infinity, minHeight: 36)
                        .background(LabTheme.wellSurface)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                    Button(plugin.isBenchmarking ? "Testing..." : "Run 32MB Bench") { plugin.runStorageBenchmark() }
                        .font(.system(size: 11, weight: .bold))
                        .frame(maxWidth: .infinity, minHeight: 36)
                        .background(LabTheme.cobalt.opacity(0.14))
                        .foregroundStyle(LabTheme.cobalt)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                        .disabled(plugin.isBenchmarking)
                }

                ForEach(plugin.externalDisplays) { d in
                    Text("Display: \(d.resolution) @ \(d.maxHz) Hz (×\(Int(d.scale)))")
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(LabTheme.primaryText)
                }
                ForEach(plugin.volumes) { v in
                    Text("Vol: \(v.name) | \(String(format: "%.1f/%.1f GB", v.freeGB, v.totalGB)) \(v.isRemovable ? "[USB]" : "")")
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(LabTheme.secondaryText)
                }
            }
        }
        .sheet(isPresented: $plugin.showFolderPicker) {
            FolderPickerSheet { url in plugin.setPickedFolder(url) }
        }
    }
}
