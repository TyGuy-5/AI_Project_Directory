import SwiftUI
import Combine
import Foundation
import UIKit
import UniformTypeIdentifiers
import QuartzCore
import Darwin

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
    let title = "USB-C Storage & Display Inspector"
    let subtitle = "32 MB uncached drive I/O benchmark & display scenes"
    let icon = "externaldrive.connected.to.line.below"
    let accent = LabTheme.slate
    let category = InstrumentCategory.siliconSystem

    let infoOverview = "Inspects mounted storage volumes and connected display scenes (resolution, scale, max Hz) and runs a real 32 MB sequential write/read test with fsync and F_NOCACHE to bypass RAM cache inflation."
    let hardwareSource = "FileManager Volume Keys | POSIX F_NOCACHE + fsync | UIWindowScene Screen"
    let usageTips = "Connect a USB-C SSD or external monitor, tap Scan I/O, or pick a USB folder to run a 32 MB uncached sequential write/read test."
    var shouldResumeAfterMasterPause: Bool { false }
    var isRunning: Bool { isBenchmarking }

    @Published var volumes: [MountedVolumeInfo] = []
    @Published var externalDisplays: [ExternalDisplayInfo] = []
    @Published var writeMBps: Double? = nil
    @Published var readMBps: Double? = nil
    @Published var benchmarkTargetName: String = "Internal Sandbox"
    @Published var showFolderPicker: Bool = false
    @Published var isBenchmarking: Bool = false
    @Published var statusText: String = "Tap Scan I/O to inspect buses"

    private var customFolderURL: URL? = nil
    private var benchTask: Task<Void, Never>? = nil
    private weak var boundContext: SharedSensorContext?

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
        let scenes = UIApplication.shared.connectedScenes.compactMap { $0 as? UIWindowScene }
        for (idx, winScene) in scenes.enumerated() {
            let scr = winScene.screen
            let isExt = (idx > 0)
            let w = Int(scr.nativeBounds.width)
            let h = Int(scr.nativeBounds.height)
            displays.append(ExternalDisplayInfo(
                id: "\(idx)",
                resolution: "\(w)×\(h) \(isExt ? "(External)" : "(Primary)")",
                scale: scr.scale,
                maxHz: scr.maximumFramesPerSecond
            ))
        }
        externalDisplays = displays
        statusText = "\(vols.count) volume(s) | \(displays.count) display scene(s)"
    }

    func setPickedFolder(_ url: URL) {
        customFolderURL = url
        benchmarkTargetName = url.lastPathComponent
        statusText = "Target set: \(url.lastPathComponent)"
    }

    func runStorageBenchmark() {
        guard !isBenchmarking else { return }
        isBenchmarking = true
        writeMBps = nil
        readMBps = nil
        statusText = "Benchmarking 32 MB sequential uncached I/O..."
        boundContext?.setPluginActive(id, isActive: true)
        let picked = customFolderURL

        benchTask = Task.detached(priority: .userInitiated) { [weak self] in
            let needsScope = picked != nil
            let granted = picked?.startAccessingSecurityScopedResource() ?? false
            defer {
                if granted { picked?.stopAccessingSecurityScopedResource() }
            }
            if needsScope && !granted {
                await MainActor.run { [weak self] in
                    self?.isBenchmarking = false
                    self?.statusText = "Security-scoped folder access denied"
                    self?.boundContext?.setPluginActive(self?.id ?? "", isActive: false)
                }
                return
            }

            let baseDir = picked ?? FileManager.default.temporaryDirectory
            let testFile = baseDir.appendingPathComponent("sensorhub_bench_\(Int(Date().timeIntervalSince1970 * 1000)).bin")
            defer { try? FileManager.default.removeItem(at: testFile) }

            let totalMB = 32
            let chunkBytes = 1024 * 1024
            let chunk = [UInt8](repeating: 0xA5, count: chunkBytes)

            // Write 32 MB with F_NOCACHE + fsync
            let tW0 = CACurrentMediaTime()
            let wfd = open(testFile.path, O_WRONLY | O_CREAT | O_TRUNC, 0o644)
            guard wfd >= 0 else {
                let openErr = errno
                await MainActor.run { [weak self] in
                    self?.isBenchmarking = false
                    self?.statusText = "Write open failed (errno \(openErr))"
                    self?.boundContext?.setPluginActive(self?.id ?? "", isActive: false)
                }
                return
            }
            _ = fcntl(wfd, F_NOCACHE, 1)
            var writeOK = true
            var writeErr: Int32 = 0
            chunk.withUnsafeBytes { raw in
                guard let ptr = raw.baseAddress else { writeOK = false; return }
                for _ in 0..<totalMB {
                    if Task.isCancelled { writeOK = false; break }
                    let n = write(wfd, ptr, chunkBytes)
                    if n != chunkBytes {
                        writeErr = errno
                        writeOK = false
                        break
                    }
                }
            }
            fsync(wfd)
            close(wfd)
            let wElapsed = max(1e-4, CACurrentMediaTime() - tW0)

            guard writeOK else {
                let errCode = writeErr
                await MainActor.run { [weak self] in
                    self?.isBenchmarking = false
                    self?.statusText = Task.isCancelled ? "Benchmark cancelled" : "Write failed (errno \(errCode))"
                    self?.boundContext?.setPluginActive(self?.id ?? "", isActive: false)
                }
                return
            }

            // Read 32 MB with F_NOCACHE to bypass page cache
            let tR0 = CACurrentMediaTime()
            let rfd = open(testFile.path, O_RDONLY)
            var readOK = rfd >= 0
            if rfd >= 0 {
                _ = fcntl(rfd, F_NOCACHE, 1)
                var sink = [UInt8](repeating: 0, count: chunkBytes)
                sink.withUnsafeMutableBytes { raw in
                    guard let ptr = raw.baseAddress else { readOK = false; return }
                    for _ in 0..<totalMB {
                        if Task.isCancelled { readOK = false; break }
                        let n = read(rfd, ptr, chunkBytes)
                        if n != chunkBytes { readOK = false; break }
                    }
                }
                close(rfd)
            }
            let rElapsed = max(1e-4, CACurrentMediaTime() - tR0)
            let wSpeed = Double(totalMB) / wElapsed
            let rSpeed = Double(totalMB) / rElapsed
            let readSucceeded = readOK

            await MainActor.run { [weak self] in
                guard let self else { return }
                self.isBenchmarking = false
                self.boundContext?.setPluginActive(self.id, isActive: false)
                if readSucceeded {
                    self.writeMBps = wSpeed
                    self.readMBps = rSpeed
                    self.statusText = String(format: "Write %.0f MB/s | Read %.0f MB/s (uncached)", wSpeed, rSpeed)
                } else {
                    self.writeMBps = wSpeed
                    self.statusText = Task.isCancelled ? "Benchmark cancelled" : "Read failed"
                }
            }
        }
    }

    func pause() {
        benchTask?.cancel()
        benchTask = nil
        isBenchmarking = false
        boundContext?.setPluginActive(id, isActive: false)
    }

    func resume() {}

    func makeBody(compact: Bool, context: SharedSensorContext) -> AnyView {
        boundContext = context
        return AnyView(USBExternalIOView(plugin: self, compact: compact))
    }
}

private struct FolderPickerSheet: UIViewControllerRepresentable {
    let onPick: @Sendable (URL) -> Void
    func makeCoordinator() -> Coordinator { Coordinator(onPick: onPick) }
    func makeUIViewController(context: Context) -> UIDocumentPickerViewController {
        let picker = UIDocumentPickerViewController(forOpeningContentTypes: [.folder])
        picker.delegate = context.coordinator
        return picker
    }
    func updateUIViewController(_ uiViewController: UIDocumentPickerViewController, context: Context) {}

    final class Coordinator: NSObject, UIDocumentPickerDelegate {
        let onPick: @Sendable (URL) -> Void
        init(onPick: @escaping @Sendable (URL) -> Void) { self.onPick = onPick }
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
                    .buttonStyle(LabActionButtonStyle(color: LabTheme.slate))
            }

            HStack(spacing: 8) {
                MetricCell(label: "WRITE MB/S", value: plugin.writeMBps.map { String(format: "%.0f", $0) } ?? "--")
                MetricCell(label: "READ MB/S", value: plugin.readMBps.map { String(format: "%.0f", $0) } ?? "--")
                MetricCell(label: "DISPLAYS", value: "\(plugin.externalDisplays.count)")
            }

            if !compact {
                HStack(spacing: 8) {
                    Button("Pick USB Folder") { plugin.showFolderPicker = true }
                        .buttonStyle(LabActionButtonStyle(color: LabTheme.slate))
                        .frame(maxWidth: .infinity)
                    Button(plugin.isBenchmarking ? "Cancel" : "Run 32MB Bench") {
                        if plugin.isBenchmarking { plugin.pause() } else { plugin.runStorageBenchmark() }
                    }
                    .buttonStyle(LabActionButtonStyle(color: plugin.isBenchmarking ? LabTheme.crimson : LabTheme.cobalt, isActive: plugin.isBenchmarking))
                    .frame(maxWidth: .infinity)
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
        .onAppear {
            if plugin.externalDisplays.isEmpty { plugin.scanIO() }
        }
        .sheet(isPresented: $plugin.showFolderPicker) {
            FolderPickerSheet { url in
                Task { @MainActor in plugin.setPickedFolder(url) }
            }
        }
    }
}
