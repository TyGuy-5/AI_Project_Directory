import SwiftUI
import Combine
import Foundation
import AVFoundation
import UIKit

/// Instrument domain grouping used for dashboard filter chips, presets, and guides.
enum InstrumentCategory: String, CaseIterable, Identifiable {
    case opticsVision = "Optics & AR"
    case acousticsDSP = "Acoustics & DSP"
    case motionPhysics = "Motion & Nav"
    case rfConnectivity = "RF & Network"
    case siliconSystem = "Silicon & System"

    var id: String { rawValue }

    var icon: String {
        switch self {
        case .opticsVision:   return "camera.aperture"
        case .acousticsDSP:   return "waveform"
        case .motionPhysics:  return "gyroscope"
        case .rfConnectivity: return "dot.radiowaves.left.and.right"
        case .siliconSystem:  return "cpu"
        }
    }

    var accent: Color {
        switch self {
        case .opticsVision:   return LabTheme.teal
        case .acousticsDSP:   return LabTheme.crimson
        case .motionPhysics:  return LabTheme.copper
        case .rfConnectivity: return LabTheme.cobalt
        case .siliconSystem:  return LabTheme.slate
        }
    }
}

/// Exclusive hardware resources coordinated across all core managers and plugins.
enum HardwareResource: String, CaseIterable, Hashable, Identifiable, Sendable {
    case camera
    case torch
    case audioInput
    case audioOutput
    case nfc

    var id: String { rawValue }

    var shortLabel: String {
        switch self {
        case .camera:      return "CAM"
        case .torch:       return "TORCH"
        case .audioInput:  return "MIC"
        case .audioOutput: return "AUDIO"
        case .nfc:         return "NFC"
        }
    }

    var icon: String {
        switch self {
        case .camera:      return "camera.fill"
        case .torch:       return "flashlight.on.fill"
        case .audioInput:  return "mic.fill"
        case .audioOutput: return "speaker.wave.2.fill"
        case .nfc:         return "wave.3.right.circle.fill"
        }
    }

    var accent: Color {
        switch self {
        case .camera:      return LabTheme.teal
        case .torch:       return LabTheme.amber
        case .audioInput:  return LabTheme.crimson
        case .audioOutput: return LabTheme.cobalt
        case .nfc:         return LabTheme.navy
        }
    }

    /// Resources that cannot safely run concurrently on iOS hardware.
    var conflictingResources: Set<HardwareResource> {
        switch self {
        case .camera, .torch:
            return [.camera, .torch]
        case .audioInput, .audioOutput:
            return [.audioInput, .audioOutput]
        case .nfc:
            return [.nfc]
        }
    }
}

struct HardwareLease: Identifiable, Equatable {
    let ownerID: String
    let label: String
    let resources: Set<HardwareResource>

    var id: String { ownerID }

    var badgeText: String {
        let sorted = HardwareResource.allCases.filter { resources.contains($0) }.map(\.shortLabel)
        return sorted.joined(separator: "+")
    }

    var primaryResource: HardwareResource {
        HardwareResource.allCases.first(where: { resources.contains($0) }) ?? .camera
    }
}

/// Shared FIFO serial queue for AVCaptureSession startRunning / stopRunning transitions
/// so switching between camera instruments finishes stopping the previous session first.
enum SharedCameraQueue {
    static let queue = DispatchQueue(label: "com.sensorhub.shared.camera", qos: .userInitiated)
}

/// Shared safe AVAudioSession configuration & deactivation helper.
enum SharedAudioSessionHelper {
    static func configure(
        category: AVAudioSession.Category,
        mode: AVAudioSession.Mode,
        options: AVAudioSession.CategoryOptions = []
    ) throws {
        let session = AVAudioSession.sharedInstance()
        try session.setCategory(category, mode: mode, options: options)
        try session.setActive(true)
    }

    static func deactivateIfIdle() {
        let session = AVAudioSession.sharedInstance()
        try? session.setActive(false, options: .notifyOthersOnDeactivation)
    }
}

/// Safe LED torch helper that only calls unlockForConfiguration() after lock succeeds.
enum SharedTorchHelper {
    @discardableResult
    static func setTorch(
        on: Bool,
        level: Float = 0.75,
        device: AVCaptureDevice? = AVCaptureDevice.default(for: .video)
    ) -> Bool {
        guard let dev = device, dev.hasTorch else { return false }
        let targetMode: AVCaptureDevice.TorchMode = on ? .on : .off
        guard dev.isTorchModeSupported(targetMode) else { return false }
        do {
            try dev.lockForConfiguration()
            defer { dev.unlockForConfiguration() }
            if on {
                let clamped = Swift.max(0.01, Swift.min(1.0, level))
                try dev.setTorchModeOn(level: clamped)
            } else {
                dev.torchMode = .off
            }
            return true
        } catch {
            return false
        }
    }
}

/// Shared cached formatters to avoid per-frame DateFormatter allocations.
enum LabFormatters {
    static let localClock: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm:ss.SS"
        return f
    }()

    static let utcClock: DateFormatter = {
        let f = DateFormatter()
        f.timeZone = TimeZone(secondsFromGMT: 0)
        f.dateFormat = "yyyy-MM-dd HH:mm:ss.S 'Z'"
        return f
    }()

    static let shortTime: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm:ss"
        return f
    }()

    static let iso8601: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()
}

/// Shared live data and centralized hardware-arbitration hub used by both core instruments and plugins.
@MainActor
final class SharedSensorContext: ObservableObject {
    weak var atomicTime: AtomicTimeManager?
    weak var location: LocationSensorManager?
    weak var motion: MotionSensorManager?
    weak var power: PowerTelemetryManager?
    weak var temperature: TemperatureTelemetryManager?
    weak var sysRadio: SystemRadioManager?
    weak var audio: AudioSensorManager?
    weak var optical: OpticalDepthManager?
    weak var manualCam: ManualCameraManager?
    weak var flashlight: FlashlightLabManager?
    weak var radioScanner: RadioStationManager?
    weak var nfcRfid: NFCRFIDManager?
    weak var recorder: TelemetryRecorderManager?
    weak var logLibrary: LocalLogLibraryManager?

    /// Live active hardware leases for UI status pills & mutual exclusion.
    @Published private(set) var activeLeases: [HardwareLease] = []

    /// Published set of active plugin IDs so cards show live green status dots without polling.
    @Published private(set) var activePluginIDs: Set<String> = []

    private var revokeHandlers: [String: @MainActor () -> Void] = [:]
    private var leaseMap: [String: HardwareLease] = [:]
    private var audioInterruptionObserver: NSObjectProtocol?

    var isBound: Bool {
        atomicTime != nil && location != nil && motion != nil && power != nil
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
                self?.releaseResources(matching: [.audioInput, .audioOutput])
            }
        }
    }

    deinit {
        if let obs = audioInterruptionObserver {
            NotificationCenter.default.removeObserver(obs)
        }
    }

    func bindIfNeeded(
        atomicTime: AtomicTimeManager,
        location: LocationSensorManager,
        motion: MotionSensorManager,
        power: PowerTelemetryManager,
        temperature: TemperatureTelemetryManager,
        sysRadio: SystemRadioManager,
        audio: AudioSensorManager,
        optical: OpticalDepthManager,
        manualCam: ManualCameraManager,
        flashlight: FlashlightLabManager,
        radioScanner: RadioStationManager,
        nfcRfid: NFCRFIDManager,
        recorder: TelemetryRecorderManager,
        logLibrary: LocalLogLibraryManager
    ) {
        guard !isBound else { return }
        self.atomicTime = atomicTime
        self.location = location
        self.motion = motion
        self.power = power
        self.temperature = temperature
        self.sysRadio = sysRadio
        self.audio = audio
        self.optical = optical
        self.manualCam = manualCam
        self.flashlight = flashlight
        self.radioScanner = radioScanner
        self.nfcRfid = nfcRfid
        self.recorder = recorder
        self.logLibrary = logLibrary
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

    /// Claims one or more exclusive hardware resources for `ownerID`, cleanly revoking
    /// any conflicting core manager or plugin FIRST (avoiding re-entrant deadlocks).
    func acquireResources(
        _ resources: Set<HardwareResource>,
        ownerID: String,
        label: String,
        onRevoke: @escaping @MainActor () -> Void
    ) {
        var conflicts = Set<HardwareResource>()
        for r in resources {
            conflicts.formUnion(r.conflictingResources)
        }

        var toRevoke: [(String, @MainActor () -> Void)] = []
        for (id, lease) in leaseMap where id != ownerID {
            if !lease.resources.isDisjoint(with: conflicts) {
                if let handler = revokeHandlers[id] {
                    toRevoke.append((id, handler))
                }
            }
        }

        // Remove conflicting entries BEFORE calling handlers so nested release() calls are no-ops.
        for (id, _) in toRevoke {
            leaseMap.removeValue(forKey: id)
            revokeHandlers.removeValue(forKey: id)
            if id.hasPrefix("plugin.") {
                activePluginIDs.remove(id)
            }
        }

        for (_, handler) in toRevoke {
            handler()
        }

        // Also enforce safety on any unleased legacy core hardware state.
        if conflicts.contains(.audioInput) || conflicts.contains(.audioOutput) {
            if ownerID != "core.audio", audio?.isActive == true { audio?.stop() }
            if ownerID != "core.radio", radioScanner?.playingStationID != nil { radioScanner?.stopPlayback() }
        }
        if conflicts.contains(.camera) {
            if ownerID != "core.opticalDepth", let optical, optical.mode != .off { optical.setMode(.off) }
            if ownerID != "core.manualCamera", manualCam?.isSessionRunning == true { manualCam?.stopCamera() }
        }
        if conflicts.contains(.torch) {
            if ownerID != "core.flashlight", flashlight?.isAnyTorchModeActive == true { flashlight?.stopAll() }
        }
        if conflicts.contains(.nfc) {
            if ownerID != "core.nfcRfid", nfcRfid?.isSessionActive == true { nfcRfid?.stop() }
        }

        let lease = HardwareLease(ownerID: ownerID, label: label, resources: resources)
        leaseMap[ownerID] = lease
        revokeHandlers[ownerID] = onRevoke
        publishLeases()
    }

    /// Releases hardware resources owned by `ownerID`. Deactivates AVAudioSession if no audio owners remain.
    func releaseResources(ownerID: String) {
        guard let removed = leaseMap.removeValue(forKey: ownerID) else { return }
        revokeHandlers.removeValue(forKey: ownerID)
        let hadAudio = removed.resources.contains(.audioInput) || removed.resources.contains(.audioOutput)
        publishLeases()

        if hadAudio && !isResourceHeld(.audioInput) && !isResourceHeld(.audioOutput) {
            SharedAudioSessionHelper.deactivateIfIdle()
        }
    }

    /// Stops a specific lease owner by ID (used by the top bar active-hardware stop pill).
    func stopOwner(_ ownerID: String) {
        let handler = revokeHandlers.removeValue(forKey: ownerID)
        let removed = leaseMap.removeValue(forKey: ownerID)
        if ownerID.hasPrefix("plugin.") {
            activePluginIDs.remove(ownerID)
        }
        publishLeases()
        handler?()
        if let removed,
           (removed.resources.contains(.audioInput) || removed.resources.contains(.audioOutput)),
           !isResourceHeld(.audioInput) && !isResourceHeld(.audioOutput) {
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
            if id.hasPrefix("plugin.") {
                activePluginIDs.remove(id)
            }
        }
        let hadAudio = resources.contains(.audioInput) || resources.contains(.audioOutput)
        publishLeases()
        for (_, handler) in targets {
            handler()
        }
        if hadAudio && !isResourceHeld(.audioInput) && !isResourceHeld(.audioOutput) {
            SharedAudioSessionHelper.deactivateIfIdle()
        }
    }

    /// Backwards-compatible helpers that now revoke ALL conflicting core AND plugin owners.
    func pauseConflictingAudio(except ownerID: String? = nil) {
        let conflicts = Set([HardwareResource.audioInput, .audioOutput])
        var targets: [(String, @MainActor () -> Void)] = []
        for (id, lease) in leaseMap where id != ownerID && !lease.resources.isDisjoint(with: conflicts) {
            if let handler = revokeHandlers[id] { targets.append((id, handler)) }
            leaseMap.removeValue(forKey: id)
            revokeHandlers.removeValue(forKey: id)
        }
        publishLeases()
        for (_, h) in targets { h() }
        if ownerID != "core.audio", audio?.isActive == true { audio?.stop() }
        if ownerID != "core.radio", radioScanner?.playingStationID != nil { radioScanner?.stopPlayback() }
    }

    func pauseConflictingCameras(except ownerID: String? = nil) {
        let conflicts = Set([HardwareResource.camera, .torch])
        var targets: [(String, @MainActor () -> Void)] = []
        for (id, lease) in leaseMap where id != ownerID && !lease.resources.isDisjoint(with: conflicts) {
            if let handler = revokeHandlers[id] { targets.append((id, handler)) }
            leaseMap.removeValue(forKey: id)
            revokeHandlers.removeValue(forKey: id)
        }
        publishLeases()
        for (_, h) in targets { h() }
        if ownerID != "core.opticalDepth", let optical, optical.mode != .off { optical.setMode(.off) }
        if ownerID != "core.manualCamera", manualCam?.isSessionRunning == true { manualCam?.stopCamera() }
        if ownerID != "core.flashlight", flashlight?.isAnyTorchModeActive == true { flashlight?.stopAll() }
    }

    func pauseConflictingTorch(except ownerID: String? = nil) {
        pauseConflictingCameras(except: ownerID)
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
        let now = atomicTime?.atomicDate ?? Date()
        let stamp = Int(now.timeIntervalSince1970 * 1000)
        let iso = LabFormatters.iso8601.string(from: now)
        let sample = TelemetrySample(
            timestampISO: iso,
            offsetMs: atomicTime?.offsetMs ?? 0,
            batteryPct: power?.batteryPercent ?? 0,
            netWatts: power?.netWatts,
            lat: location?.latitude,
            lon: location?.longitude,
            altM: location?.altitudeMeters,
            speedMps: location?.speedMps,
            headingDeg: location?.trueHeadingDeg,
            totalG: motion?.totalG ?? 1.0,
            vibG: motion?.userVibrationG ?? 0.0,
            magUT: motion?.magMagnitudeUT ?? 0.0,
            pressureHPa: motion?.pressureKPa.map { $0 * 10.0 },
            lidarCenterM: optical?.centerDistanceM,
            mainLux: optical?.lensReadings["back-wide"]?.lux,
            estSPL: audio?.estimatedSPL ?? 0,
            cpuPct: sysRadio?.totalCPUPct ?? 0,
            netDownKBps: sysRadio?.netDownKBps ?? 0,
            liveHz: sysRadio?.liveRefreshHz ?? 60
        )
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

/// Every drop-in feature conforms to this protocol in its own standalone file inside Instruments/.
@MainActor
protocol InstrumentPlugin: AnyObject {
    var id: String { get }
    var title: String { get }
    var subtitle: String { get }
    var icon: String { get }
    var accent: Color { get }
    var category: InstrumentCategory { get }
    var infoOverview: String { get }
    var hardwareSource: String { get }
    var usageTips: String { get }

    /// Whether this plugin should automatically resume after Master Pause if it was active beforehand.
    /// Defaults to false so camera/torch/mic/emitters never surprise-restart without explicit user tap.
    var shouldResumeAfterMasterPause: Bool { get }

    /// Current live activity state for dashboard indicator dots & "Active" filter.
    var isRunning: Bool { get }

    func pause()
    func resume()
    func makeBody(compact: Bool, context: SharedSensorContext) -> AnyView
}

extension InstrumentPlugin {
    var shouldResumeAfterMasterPause: Bool { false }
    var isRunning: Bool { false }
}

// MARK: - Reusable Scientific Light UI Components & Plugin Card Chrome

struct LabSegmentBar<T: Hashable & Identifiable>: View {
    let items: [T]
    @Binding var selection: T
    let title: (T) -> String
    var accent: Color = LabTheme.cobalt

    var body: some View {
        HStack(spacing: 4) {
            ForEach(items) { item in
                let isSelected = item.id == selection.id
                Button {
                    withAnimation(.snappy(duration: 0.2)) {
                        selection = item
                    }
                } label: {
                    Text(title(item))
                        .font(.system(size: 11.5, weight: isSelected ? .bold : .semibold))
                        .lineLimit(1)
                        .minimumScaleFactor(0.75)
                        .foregroundStyle(isSelected ? .white : LabTheme.primaryText)
                        .frame(maxWidth: .infinity, minHeight: 34)
                        .padding(.horizontal, 6)
                        .background(isSelected ? accent : Color.clear)
                        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
        .padding(4)
        .background(LabTheme.wellSurface)
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(LabTheme.hairline, lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}

struct LabActionButtonStyle: ButtonStyle {
    var color: Color
    var isActive: Bool = false
    var filledWhenInactive: Bool = false

    func makeBody(configuration: Configuration) -> some View {
        let solid = isActive || filledWhenInactive
        configuration.label
            .font(.system(size: 13, weight: .bold))
            .frame(minHeight: LabTheme.minTap)
            .padding(.horizontal, 12)
            .background(solid ? color : color.opacity(0.11))
            .foregroundStyle(solid ? .white : color)
            .overlay(
                RoundedRectangle(cornerRadius: 10, style: .continuous)
                    .stroke(solid ? Color.clear : color.opacity(0.24), lineWidth: 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
            .opacity(configuration.isPressed ? 0.8 : 1.0)
            .scaleEffect(configuration.isPressed ? 0.985 : 1.0)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

struct PluginWidgetCard: View {
    let plugin: any InstrumentPlugin
    @ObservedObject var layout: DashboardLayoutStore
    @ObservedObject var context: SharedSensorContext
    let isCompact: Bool
    @State private var showInfoSheet: Bool = false

    private var isActive: Bool {
        context.activePluginIDs.contains(plugin.id) || plugin.isRunning
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                ZStack(alignment: .bottomTrailing) {
                    Image(systemName: plugin.icon)
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(plugin.accent)
                        .frame(width: 34, height: 34)
                        .background(plugin.accent.opacity(0.12))
                        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))

                    if isActive {
                        Circle()
                            .fill(LabTheme.emerald)
                            .frame(width: 9, height: 9)
                            .overlay(Circle().stroke(Color.white, lineWidth: 1.5))
                            .offset(x: 2, y: 2)
                    }
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(plugin.title)
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(LabTheme.primaryText)
                        .lineLimit(1)
                    HStack(spacing: 6) {
                        Text(plugin.category.rawValue)
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(LabTheme.secondaryText)
                        if isActive {
                            Text("LIVE")
                                .font(.system(size: 9, weight: .heavy, design: .monospaced))
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1)
                                .background(LabTheme.emerald.opacity(0.14))
                                .foregroundStyle(LabTheme.emerald)
                                .clipShape(Capsule())
                        }
                    }
                }

                Spacer(minLength: 4)

                Button {
                    withAnimation(.snappy(duration: 0.22)) {
                        layout.toggleCompact(plugin.id)
                    }
                } label: {
                    Image(systemName: isCompact ? "chevron.down" : "chevron.up")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(LabTheme.secondaryText)
                        .frame(width: 34, height: 34)
                        .background(LabTheme.wellSurface)
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(isCompact ? "Expand \(plugin.title)" : "Compact \(plugin.title)")

                Menu {
                    Button { showInfoSheet = true } label: {
                        Label("Technical Specs", systemImage: "info.circle")
                    }
                    if isActive {
                        Button(role: .destructive) {
                            plugin.pause()
                            context.setPluginActive(plugin.id, isActive: false)
                        } label: {
                            Label("Stop Instrument", systemImage: "stop.circle")
                        }
                    }
                    Divider()
                    Button { layout.toggleCompact(plugin.id) } label: {
                        Label(
                            isCompact ? "Expand Instrument" : "Compact Instrument",
                            systemImage: isCompact ? "arrow.up.left.and.arrow.down.right" : "arrow.down.right.and.arrow.up.left"
                        )
                    }
                    Button { layout.moveWidget(plugin.id, direction: -1) } label: {
                        Label("Move Up", systemImage: "arrow.up")
                    }
                    Button { layout.moveWidget(plugin.id, direction: 1) } label: {
                        Label("Move Down", systemImage: "arrow.down")
                    }
                    Divider()
                    Button(role: .destructive) {
                        if isActive {
                            plugin.pause()
                            context.setPluginActive(plugin.id, isActive: false)
                        }
                        layout.toggleEnabled(plugin.id)
                    } label: {
                        Label("Hide Instrument", systemImage: "eye.slash")
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(LabTheme.secondaryText)
                        .frame(width: 34, height: 34)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("\(plugin.title) Options")
            }

            plugin.makeBody(compact: isCompact, context: context)
        }
        .padding(14)
        .background(LabTheme.cardSurface)
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(isActive ? plugin.accent.opacity(0.45) : LabTheme.hairline, lineWidth: isActive ? 1.5 : 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .shadow(color: Color.black.opacity(0.035), radius: 8, x: 0, y: 2)
        .sheet(isPresented: $showInfoSheet) {
            PluginInfoSheet(plugin: plugin)
        }
    }
}

struct PluginInfoSheet: View {
    let plugin: any InstrumentPlugin
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(spacing: 12) {
                        Image(systemName: plugin.icon)
                            .font(.system(size: 24, weight: .bold))
                            .foregroundStyle(plugin.accent)
                            .frame(width: 50, height: 50)
                            .background(plugin.accent.opacity(0.12))
                            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                        VStack(alignment: .leading, spacing: 3) {
                            Text(plugin.title)
                                .font(.system(size: 18, weight: .bold))
                                .foregroundStyle(LabTheme.primaryText)
                            Text(plugin.subtitle)
                                .font(.system(size: 13))
                                .foregroundStyle(LabTheme.secondaryText)
                        }
                    }

                    infoSection(title: "WHAT IT MEASURES", text: plugin.infoOverview)
                    infoSection(title: "HARDWARE & FRAMEWORKS", text: plugin.hardwareSource)
                    infoSection(title: "OPERATING NOTES", text: plugin.usageTips)
                }
                .padding(16)
            }
            .background(LabTheme.canvas.ignoresSafeArea())
            .navigationTitle("Technical Specifications")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }.fontWeight(.semibold)
                }
            }
        }
    }

    private func infoSection(title: String, text: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.system(size: 11, weight: .bold, design: .monospaced))
                .foregroundStyle(plugin.accent)
            Text(text)
                .font(.system(size: 14))
                .foregroundStyle(LabTheme.primaryText)
                .lineSpacing(3)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(LabTheme.cardSurface)
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(LabTheme.hairline, lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}
