import SwiftUI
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
final class SystemIntegrationsPlugin: ObservableObject, InstrumentPlugin {
    let id = "plugin.sysIntegrations"
    let title = "Live Activity & Action Button"
    let subtitle = "ActivityKit Telemetry & AppIntents Shortcuts"
    let icon = "platter.filled.top.iphone"
    let accent = LabTheme.navy
    let category: InstrumentCategory = .siliconSystem
    let infoOverview = "Combines ActivityKit Live Activity session controls (note: a separate Widget Extension target is required for custom Dynamic Island / Lock Screen UI rendering) with iOS Action Button / Shortcuts AppIntents."
    let hardwareSource = "ActivityKit | AppIntents | SharedTorchHelper | SharedSensorContext"
    let usageTips = "Because there is no Widget Extension target in this project yet, Live Activities run in API-only mode. Both Action Button intents safely coordinate with the hardware arbitrator when the app is open."
    var shouldResumeAfterMasterPause: Bool { false }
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
    private weak var boundContext: SharedSensorContext?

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
                // Sync FlashlightLabManager state cleanly
                if !nextOn {
                    self.boundContext?.flashlight?.stopAll()
                }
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
        return SensorHubLiveAttributes.ContentState(
            batteryPct: boundContext?.power?.batteryPercent ?? 0,
            totalG: boundContext?.motion?.totalG ?? 1.0,
            splDB: Int(boundContext?.audio?.estimatedSPL ?? 0),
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

    func makeBody(compact: Bool, context: SharedSensorContext) -> AnyView {
        boundContext = context
        return AnyView(SystemIntegrationsView(plugin: self, context: context, compact: compact))
    }
}

private struct SystemIntegrationsView: View {
    @ObservedObject var plugin: SystemIntegrationsPlugin
    @ObservedObject var context: SharedSensorContext
    let compact: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            LabSegmentBar(items: SysIntegrationsTab.allCases, selection: $plugin.activeTab, title: \.rawValue, accent: plugin.accent)

            if plugin.activeTab == .liveActivity {
                HStack {
                    Text(plugin.activityStatusText)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(LabTheme.secondaryText)
                        .lineLimit(2)
                    Spacer()
                    Button(plugin.isActivityActive ? "End" : "Start") { plugin.toggleActivity() }
                        .buttonStyle(LabActionButtonStyle(color: plugin.isActivityActive ? LabTheme.crimson : LabTheme.navy, isActive: plugin.isActivityActive))
                }
                if !compact {
                    Text("Note: Add a Widget Extension target with ActivityConfiguration to display live metrics on Dynamic Island / Lock Screen.")
                        .font(.system(size: 11))
                        .foregroundStyle(LabTheme.secondaryText)
                        .padding(10)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(LabTheme.wellSurface)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                }
            } else {
                HStack(spacing: 8) {
                    Button { plugin.testSnapshot(context: context) } label: {
                        Label("Capture Snapshot", systemImage: "camera.metering.spot")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(LabActionButtonStyle(color: LabTheme.cobalt))

                    Button {
                        context.flashlight?.toggleTorch()
                    } label: {
                        Label(context.flashlight?.isAnyTorchModeActive == true ? "Torch Off" : "Torch On", systemImage: "flashlight.on.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(LabActionButtonStyle(color: LabTheme.amber, isActive: context.flashlight?.isAnyTorchModeActive == true))
                }
                if !compact {
                    ShortcutsLink().frame(maxWidth: .infinity, minHeight: 40)
                    if !plugin.recentEvents.isEmpty {
                        VStack(alignment: .leading, spacing: 3) {
                            ForEach(plugin.recentEvents.prefix(4)) { ev in
                                Text(ev.message)
                                    .font(.system(size: 10.5, design: .monospaced))
                                    .foregroundStyle(LabTheme.primaryText)
                            }
                        }
                        .padding(8)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(LabTheme.wellSurface)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                    }
                }
            }
        }
    }
}
