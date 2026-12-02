import SwiftUI
import Combine
import Foundation
import AppIntents
@preconcurrency import AVFoundation

struct CaptureSensorSnapshotIntent: AppIntent {
    static let title: LocalizedStringResource = "Capture Sensor Hub Snapshot"
    static let description = IntentDescription("Logs an immediate multi-sensor telemetry snapshot to Sensor Hub Logs.")

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        let now = ISO8601DateFormatter().string(from: Date())
        let url = LocalLogLibraryManager.logsDirectoryURL().appendingPathComponent("intent_snapshot_\(Int(Date().timeIntervalSince1970)).json")
        let payload: [String: String] = ["timestamp": now, "trigger": "AppIntent / Action Button"]
        if let data = try? JSONSerialization.data(withJSONObject: payload, options: .prettyPrinted) {
            try? data.write(to: url)
        }
        NotificationCenter.default.post(name: .sensorHubIntentSnapshot, object: url.lastPathComponent)
        return .result(dialog: "Sensor Hub snapshot saved to \(url.lastPathComponent).")
    }
}

struct ToggleTorchBeaconIntent: AppIntent {
    static let title: LocalizedStringResource = "Toggle Sensor Hub Torch"
    static let description = IntentDescription("Toggles the iPhone rear optical LED torch from Shortcuts or Action Button.")

    @MainActor
    func perform() async throws -> some IntentResult & ProvidesDialog {
        guard let dev = AVCaptureDevice.default(for: .video), dev.hasTorch else {
            return .result(dialog: "No torch available on this device.")
        }
        try? dev.lockForConfiguration()
        let nextOn = dev.torchMode != .on
        if nextOn { try? dev.setTorchModeOn(level: 0.75) } else { dev.torchMode = .off }
        dev.unlockForConfiguration()
        NotificationCenter.default.post(name: .sensorHubIntentTorch, object: nextOn)
        return .result(dialog: nextOn ? "Optical torch enabled." : "Optical torch turned off.")
    }
}

struct SensorHubShortcutsProvider: AppShortcutsProvider {
    static var appShortcuts: [AppShortcut] {
        AppShortcut(
            intent: CaptureSensorSnapshotIntent(),
            phrases: ["Capture snapshot in \(.applicationName)"],
            shortTitle: "Sensor Snapshot",
            systemImageName: "waveform.and.magnifyingglass"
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
    static let sensorHubIntentSnapshot = Notification.Name("com.sensorhub.intentSnapshot")
    static let sensorHubIntentTorch = Notification.Name("com.sensorhub.intentTorch")
}

@MainActor
final class ActionButtonIntentsPlugin: InstrumentPlugin, ObservableObject {
    let id = "plugin.actionButtonIntents"
    let title = "Action Button & Shortcuts Intents"
    let subtitle = "AppIntents for Action Button snapshot logging & optical torch"
    let icon = "button.programmable"
    let accent = LabTheme.navy
    let category = InstrumentCategory.siliconSystem

    let infoOverview = "Registers native iOS AppIntents and AppShortcutsProvider actions ('Sensor Snapshot' and 'Toggle Torch') that can be bound directly to the iPhone Action Button, Siri, or Apple Shortcuts."
    let hardwareSource = "AppIntents Framework | iPhone Action Button | LocalLogLibraryManager"
    let usageTips = "Open iOS Settings -> Action Button -> Shortcut -> iPhone Sensor Hub to map instant sensor logging or torch toggling to the hardware Action Button."

    @Published var recentEvents: [String] = []
    @Published var statusText: String = "2 AppIntents Registered"

    init() {
        NotificationCenter.default.addObserver(forName: .sensorHubIntentSnapshot, object: nil, queue: .main) { [weak self] note in
            let file = (note.object as? String) ?? "snapshot.json"
            Task { @MainActor [weak self] in
                self?.record("Action/Intent saved \(file)")
            }
        }
        NotificationCenter.default.addObserver(forName: .sensorHubIntentTorch, object: nil, queue: .main) { [weak self] note in
            let on = (note.object as? Bool) ?? false
            Task { @MainActor [weak self] in
                self?.record("Intent Torch -> \(on ? "ON" : "OFF")")
            }
        }
    }

    func testSnapshot(context: SharedSensorContext) {
        if let url = context.captureInstantSnapshot(tag: "action_btn") {
            record("Saved \(url.lastPathComponent)")
        }
    }

    func testTorch(context: SharedSensorContext) {
        context.flashlight?.toggleTorch()
        record("Toggled Optical Torch")
    }

    private func record(_ text: String) {
        let fmt = DateFormatter(); fmt.dateFormat = "HH:mm:ss"
        recentEvents.insert("\(fmt.string(from: Date())) | \(text)", at: 0)
        if recentEvents.count > 12 { recentEvents.removeLast() }
        statusText = text
    }

    func pause() {}
    func resume() {}

    func makeBody(compact: Bool, context: SharedSensorContext) -> AnyView {
        AnyView(ActionButtonIntentsView(plugin: self, context: context, compact: compact))
    }
}

private struct ActionButtonIntentsView: View {
    @ObservedObject var plugin: ActionButtonIntentsPlugin
    @ObservedObject var context: SharedSensorContext
    let compact: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("AppIntents Ready")
                        .font(.system(size: 15, weight: .bold, design: .monospaced))
                        .foregroundStyle(LabTheme.primaryText)
                    Text(plugin.statusText)
                        .font(.system(size: 11))
                        .foregroundStyle(LabTheme.secondaryText)
                        .lineLimit(1)
                }
                Spacer()
                Button("Snap Now") { plugin.testSnapshot(context: context) }
                    .font(.system(size: 12, weight: .bold))
                    .padding(.horizontal, 12)
                    .frame(minHeight: 38)
                    .background(LabTheme.navy.opacity(0.14))
                    .foregroundStyle(LabTheme.navy)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
            }

            if !compact {
                HStack(spacing: 8) {
                    Button("Toggle Torch") { plugin.testTorch(context: context) }
                        .font(.system(size: 11, weight: .bold))
                        .frame(maxWidth: .infinity, minHeight: 36)
                        .background(LabTheme.amber.opacity(0.14))
                        .foregroundStyle(LabTheme.amber)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                    ShortcutsLink()
                        .frame(height: 36)
                }

                if !plugin.recentEvents.isEmpty {
                    ForEach(plugin.recentEvents.prefix(4), id: \.self) { ev in
                        Text(ev)
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundStyle(LabTheme.secondaryText)
                    }
                }
            }
        }
    }
}
