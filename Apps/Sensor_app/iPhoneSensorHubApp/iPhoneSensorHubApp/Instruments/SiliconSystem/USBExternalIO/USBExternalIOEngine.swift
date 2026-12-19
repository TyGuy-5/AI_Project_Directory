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
final class USBExternalIOPlugin: ObservableObject {
    let id = "plugin.usbExternalIO"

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
    weak var boundContext: SharedSensorContext?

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

}
