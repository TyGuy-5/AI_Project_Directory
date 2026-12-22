import Combine
import Foundation
import ActivityKit
import AppIntents
import AVFoundation

// MARK: - Merged Live Activity & Action Button / Shortcuts Integrations

enum SysIntegrationsTab: String, CaseIterable, Identifiable {
    case liveActivity = "Live Activity"
    case shortcuts = "Action Button"
    var id: String { rawValue }
}

struct SensorHubLiveAttributes: ActivityAttributes {
    public struct ContentState: Codable, Hashable {
        var batteryPct: Int
        var totalG: Double
        var splDB: Int
        var headingText: String
        var updatedAtText: String
    }
    var sessionLabel: String
}

struct CaptureSensorSnapshotIntent: AppIntent {
    static var title: LocalizedStringResource = "Capture Sensor Snapshot"
    static var description = IntentDescription("Logs a live multi-sensor snapshot to SensorLogs (when app is active) or records trigger timestamp.")
    static var openAppWhenRun: Bool = true

    func perform() async throws -> some IntentResult & ProvidesDialog {
        await MainActor.run {
            NotificationCenter.default.post(name: .sensorHubCaptureSnapshotIntent, object: nil)
        }
        return .result(dialog: "Triggered live multi-sensor snapshot capture.")
    }
}

struct ToggleTorchBeaconIntent: AppIntent {
    static var title: LocalizedStringResource = "Toggle Sensor Hub Torch"
    static var description = IntentDescription("Safely toggles the rear LED torch via Sensor Hub.")
    static var openAppWhenRun: Bool = false

    func perform() async throws -> some IntentResult & ProvidesDialog {
        let state = await MainActor.run { () -> String in
            if let ctx = SystemIntegrationsPlugin.activeContext, let toggle = ctx.torchToggleHandler {
                toggle()
                let isOn = ctx.torchIsActiveProvider?() ?? false
                NotificationCenter.default.post(name: .sensorHubTorchIntent, object: isOn)
                return isOn ? "Torch enabled" : "Torch turned off"
            }
            guard let dev = AVCaptureDevice.default(for: .video), dev.hasTorch else {
                return "Torch unavailable"
            }
            let nextOn = (dev.torchMode != .on)
            let ok = SharedTorchHelper.setTorch(on: nextOn, level: 0.75, device: dev)
            NotificationCenter.default.post(name: .sensorHubTorchIntent, object: nextOn)
            return ok ? (nextOn ? "Torch enabled" : "Torch turned off") : "Torch locked by another process"
        }
        return .result(dialog: "\(state)")
    }
}

struct SensorHubShortcutsProvider: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: CaptureSensorSnapshotIntent(),
            phrases: ["Capture snapshot in \(.applicationName)"],
            shortTitle: "Sensor Snapshot",
            systemImageName: "camera.metering.spot"
        )
        AppShortcut(
            intent: ToggleTorchBeaconIntent(),
            phrases: ["Toggle torch in \(.applicationName)"],
            shortTitle: "Toggle Torch",
            systemImageName: "flashlight.on.fill"
        )
    }
}

extension Notification.Name {
    static let sensorHubCaptureSnapshotIntent = Notification.Name("com.sensorhub.intent.captureSnapshot")
    static let sensorHubTorchIntent = Notification.Name("com.sensorhub.intent.toggleTorch")
}

struct IntentEventItem: Identifiable {
    let id = UUID()
    let message: String
}

@MainActor
final class SystemIntegrationsPlugin: ObservableObject {
    static weak var activeContext: SharedSensorContext?
    let id = "plugin.sysIntegrations"
    var isRunning: Bool { isActivityActive }

    @Published var activeTab: SysIntegrationsTab = .liveActivity

    // Live Activity
    @Published var isActivitySupported: Bool = ActivityAuthorizationInfo().areActivitiesEnabled
    @Published var isActivityActive: Bool = false
    @Published var activityStatusText: String = "Standby (Widget Extension target not bundled)"
    private var activity: Activity<SensorHubLiveAttributes>?
    private var updateTimer: Timer?

    // Action Button Intents
    @Published var recentEvents: [IntentEventItem] = []
    private var snapshotObs: NSObjectProtocol?
    private var torchObs: NSObjectProtocol?
    weak var boundContext: SharedSensorContext? {
        didSet { Self.activeContext = boundContext }
    }

    init() {
        // End any orphaned activities from prior launches cleanly.
        for orphan in Activity<SensorHubLiveAttributes>.activities {
            Task { await orphan.end(nil, dismissalPolicy: .immediate) }
        }
        snapshotObs = NotificationCenter.default.addObserver(forName: .sensorHubCaptureSnapshotIntent, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                if let url = self.boundContext?.captureInstantSnapshot(tag: "action_btn") {
                    self.record("Action Btn -> \(url.lastPathComponent)")
                } else {
                    self.record("Action Btn snapshot failed")
                }
            }
        }
        torchObs = NotificationCenter.default.addObserver(forName: .sensorHubTorchIntent, object: nil, queue: .main) { [weak self] note in
            let nextOn = (note.object as? Bool) ?? false
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.record("Torch Intent -> \(nextOn ? "ON" : "OFF")")
            }
        }
    }

    deinit {
        if let o = snapshotObs { NotificationCenter.default.removeObserver(o) }
        if let o = torchObs { NotificationCenter.default.removeObserver(o) }
        updateTimer?.invalidate()
    }

    func toggleActivity() {
        if isActivityActive { stopActivity() } else { startActivity() }
    }

    private func startActivity() {
        isActivitySupported = ActivityAuthorizationInfo().areActivitiesEnabled
        guard isActivitySupported else {
            activityStatusText = "Live Activities disabled in iOS Settings"
            return
        }
        stopActivity()
        do {
            let state = buildState()
            let content = ActivityContent(state: state, staleDate: Date().addingTimeInterval(30))
            let act = try Activity.request(
                attributes: SensorHubLiveAttributes(sessionLabel: "Sensor Hub Telemetry"),
                content: content,
                pushType: nil
            )
            activity = act
            isActivityActive = true
            activityStatusText = "Session Active (requires Widget Ext for Island UI)"
            boundContext?.setPluginActive(id, isActive: true)
            updateTimer = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: true) { [weak self] _ in
                Task { @MainActor [weak self] in
                    await self?.pushUpdate()
                }
            }
        } catch {
            activityStatusText = "ActivityKit error: \(error.localizedDescription)"
        }
    }

    private func buildState() -> SensorHubLiveAttributes.ContentState {
        let heading = boundContext?.location?.trueHeadingDeg.map { String(format: "%.0f°", $0) } ?? "--"
        let snap = boundContext?.snapshotProvider?()
        return SensorHubLiveAttributes.ContentState(
            batteryPct: snap?.batteryPct ?? 0,
            totalG: boundContext?.motion?.totalG ?? 1.0,
            splDB: Int(snap?.estSPL ?? boundContext?.audioSPLProvider?().estimatedSPL ?? 0),
            headingText: heading,
            updatedAtText: LabFormatters.shortTime.string(from: Date())
        )
    }

    private func pushUpdate() async {
        guard isActivityActive, let act = activity else { return }
        let content = ActivityContent(state: buildState(), staleDate: Date().addingTimeInterval(30))
        await act.update(content)
    }

    func stopActivity() {
        updateTimer?.invalidate()
        updateTimer = nil
        let actToEnd = activity
        activity = nil
        isActivityActive = false
        boundContext?.setPluginActive(id, isActive: false)
        activityStatusText = "Live Activity Stopped"
        if let actToEnd {
            Task { await actToEnd.end(nil, dismissalPolicy: .immediate) }
        }
    }

    func testSnapshot(context: SharedSensorContext) {
        if let url = context.captureInstantSnapshot(tag: "shortcut") {
            record("Saved \(url.lastPathComponent)")
        } else {
            record("Snapshot write failed")
        }
    }

    private func record(_ text: String) {
        let stamp = LabFormatters.shortTime.string(from: Date())
        recentEvents.insert(IntentEventItem(message: "[\(stamp)] \(text)"), at: 0)
        if recentEvents.count > 10 { recentEvents.removeLast() }
    }

    func pause() {
        stopActivity()
    }

    func resume() {}

}
