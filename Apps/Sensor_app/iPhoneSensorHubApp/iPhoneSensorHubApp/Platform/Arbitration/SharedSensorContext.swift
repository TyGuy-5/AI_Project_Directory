import Foundation
import Combine
import AVFoundation

/// Platform-level live hardware arbitration & hub access context.
/// Knows NOTHING about SwiftUI views or concrete Instrument classes.
@MainActor
final class SharedSensorContext: ObservableObject {
    weak var motion: MotionHub?
    weak var location: LocationHub?
    weak var audioHub: AudioEngineHub?
    weak var recorder: TelemetryRecorderManager?
    weak var logLibrary: LocalLogLibraryManager?

    /// Injected by AppEnvironment so Platform can capture multi-sensor snapshots
    /// without importing or knowing any instrument manager types.
    var snapshotProvider: (@MainActor () -> TelemetrySample)?

    /// Optional passive SPL provider wired by AppEnvironment (e.g., from AcousticFFT engine).
    var audioSPLProvider: (@MainActor () -> (isActive: Bool, estimatedSPL: Float))?

    /// Optional instrument-agnostic providers wired by AppEnvironment so Platform never imports Instruments.
    var atomicEpochProvider: (@MainActor () -> TimeInterval)?
    var localIPv4Provider: (@MainActor () -> String)?
    var torchToggleHandler: (@MainActor () -> Void)?
    var torchStopHandler: (@MainActor () -> Void)?
    var torchIsActiveProvider: (@MainActor () -> Bool)?

    /// Live active hardware leases for UI status pills & mutual exclusion.
    @Published private(set) var activeLeases: [HardwareLease] = []

    /// Published set of active plugin IDs so cards show live status dots without polling.
    @Published private(set) var activePluginIDs: Set<String> = []

    private var revokeHandlers: [String: @MainActor () -> Void] = [:]
    private var leaseMap: [String: HardwareLease] = [:]
    private var audioInterruptionObserver: NSObjectProtocol?

    var isBound: Bool {
        motion != nil && location != nil && audioHub != nil
    }

    var isHeavyComputeActive: Bool {
        isResourceHeld(.heavyCompute)
    }

    init() {
        audioInterruptionObserver = NotificationCenter.default.addObserver(
            forName: AVAudioSession.interruptionNotification,
            object: nil,
            queue: .main
        ) { [weak self] note in
            guard let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
                  let type = AVAudioSession.InterruptionType(rawValue: raw),
                  type == .began else { return }
            Task { @MainActor [weak self] in
                self?.releaseResources(matching: [.audioRecord, .audioPlayback, .audioPlayAndRecord])
            }
        }
    }

    deinit {
        if let obs = audioInterruptionObserver {
            NotificationCenter.default.removeObserver(obs)
        }
    }

    func bindIfNeeded(
        motion: MotionHub,
        location: LocationHub,
        audioHub: AudioEngineHub,
        recorder: TelemetryRecorderManager,
        logLibrary: LocalLogLibraryManager
    ) {
        guard !isBound else { return }
        self.motion = motion
        self.location = location
        self.audioHub = audioHub
        self.recorder = recorder
        self.logLibrary = logLibrary
        audioHub.bindContext(self)
    }

    func setPluginActive(_ pluginID: String, isActive: Bool) {
        if isActive {
            if !activePluginIDs.contains(pluginID) {
                activePluginIDs.insert(pluginID)
            }
        } else if activePluginIDs.contains(pluginID) {
            activePluginIDs.remove(pluginID)
        }
    }

    func isResourceHeld(_ resource: HardwareResource) -> Bool {
        leaseMap.values.contains { $0.resources.contains(resource) }
    }

    func owner(of resource: HardwareResource) -> HardwareLease? {
        leaseMap.values.first { $0.resources.contains(resource) }
    }

    /// Claims one or more hardware resources for `ownerID`, revoking any conflicting
    /// lease owner FIRST (avoiding re-entrant deadlocks).
    /// Pass `isSharedAudioTap: true` with `[.audioRecord]` to share the `AudioEngineHub` tap.
    func acquireResources(
        _ resources: Set<HardwareResource>,
        ownerID: String,
        label: String,
        isSharedAudioTap: Bool = false,
        onRevoke: @escaping @MainActor () -> Void
    ) {
        let candidate = HardwareLease(
            ownerID: ownerID,
            label: label,
            resources: resources,
            isSharedAudioTap: isSharedAudioTap
        )

        var toRevoke: [(String, @MainActor () -> Void)] = []
        for (id, lease) in leaseMap where lease.conflicts(with: candidate) {
            if let handler = revokeHandlers[id] {
                toRevoke.append((id, handler))
            }
        }

        // Remove conflicting entries BEFORE calling handlers so nested release() calls are no-ops.
        for (id, _) in toRevoke {
            leaseMap.removeValue(forKey: id)
            revokeHandlers.removeValue(forKey: id)
            activePluginIDs.remove(id)
        }

        for (_, handler) in toRevoke {
            handler()
        }

        leaseMap[ownerID] = candidate
        revokeHandlers[ownerID] = onRevoke
        publishLeases()
    }

    /// Releases hardware resources owned by `ownerID`. Deactivates AVAudioSession if no audio owners remain.
    func releaseResources(ownerID: String) {
        guard let removed = leaseMap.removeValue(forKey: ownerID) else { return }
        revokeHandlers.removeValue(forKey: ownerID)
        let hadAudio = removed.hasAudio
        publishLeases()

        if hadAudio && !hasAnyAudioLease {
            SharedAudioSessionHelper.deactivateIfIdle()
        }
    }

    /// Stops a specific lease owner by ID (used by the top bar active-hardware stop pill).
    func stopOwner(_ ownerID: String) {
        let handler = revokeHandlers.removeValue(forKey: ownerID)
        let removed = leaseMap.removeValue(forKey: ownerID)
        activePluginIDs.remove(ownerID)
        publishLeases()
        handler?()
        if let removed, removed.hasAudio, !hasAnyAudioLease {
            SharedAudioSessionHelper.deactivateIfIdle()
        }
    }

    /// Stops all owners currently holding any of the given resources.
    func releaseResources(matching resources: Set<HardwareResource>) {
        var targets: [(String, @MainActor () -> Void)] = []
        for (id, lease) in leaseMap where !lease.resources.isDisjoint(with: resources) {
            if let handler = revokeHandlers[id] {
                targets.append((id, handler))
            }
            leaseMap.removeValue(forKey: id)
            revokeHandlers.removeValue(forKey: id)
            activePluginIDs.remove(id)
        }
        let hadAudio = resources.contains(where: \.isAudio)
        publishLeases()
        for (_, handler) in targets {
            handler()
        }
        if hadAudio && !hasAnyAudioLease {
            SharedAudioSessionHelper.deactivateIfIdle()
        }
    }

    private var hasAnyAudioLease: Bool {
        leaseMap.values.contains(where: \.hasAudio)
    }

    private func publishLeases() {
        activeLeases = leaseMap.values.sorted {
            if $0.primaryResource.rawValue != $1.primaryResource.rawValue {
                return $0.primaryResource.rawValue < $1.primaryResource.rawValue
            }
            return $0.label < $1.label
        }
    }

    /// Captures a single multi-sensor snapshot immediately to the app's Logs directory.
    @discardableResult
    func captureInstantSnapshot(tag: String = "snapshot") -> URL? {
        let sample: TelemetrySample
        if let provider = snapshotProvider {
            sample = provider()
        } else {
            let now = Date()
            let iso = LocalLogLibraryManager.isoFormatter.string(from: now)
            let motionActive = motion?.isActive ?? false
            let splInfo = audioSPLProvider?()
            sample = TelemetrySample(
                timestampISO: iso,
                offsetMs: 0,
                batteryPct: 0,
                netWatts: nil,
                lat: location?.latitude,
                lon: location?.longitude,
                altM: location?.altitudeMeters,
                speedMps: location?.speedMps,
                headingDeg: location?.trueHeadingDeg,
                totalG: motionActive ? motion?.totalG : nil,
                vibG: motionActive ? motion?.userVibrationG : nil,
                magUT: motionActive ? motion?.magMagnitudeUT : nil,
                pressureHPa: motionActive ? motion?.pressureKPa.map { $0 * 10.0 } : nil,
                lidarCenterM: nil,
                mainLux: nil,
                estSPL: (splInfo?.isActive ?? false) ? splInfo?.estimatedSPL : nil,
                cpuPct: 0,
                netDownKBps: 0,
                liveHz: 60
            )
        }
        let now = Date()
        let stamp = Int(now.timeIntervalSince1970 * 1000)
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        guard let data = try? encoder.encode([sample]) else { return nil }
        let safeTag = tag.replacingOccurrences(of: " ", with: "_").lowercased()
        let url = LocalLogLibraryManager.logsDirectoryURL().appendingPathComponent("\(safeTag)_\(stamp).json")
        do {
            try data.write(to: url)
            logLibrary?.refreshFiles()
            return url
        } catch {
            return nil
        }
    }
}
