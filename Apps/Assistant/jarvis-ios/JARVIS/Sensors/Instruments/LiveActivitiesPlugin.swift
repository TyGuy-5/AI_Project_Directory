import SwiftUI
import Combine
import Foundation
import ActivityKit

struct SensorHubLiveAttributes: ActivityAttributes {
    public struct ContentState: Codable, Hashable {
        var altitudeText: String
        var luxText: String
        var atomicTimeText: String
        var sampleCount: Int
    }
    var sessionName: String
}

@MainActor
final class LiveActivitiesPlugin: InstrumentPlugin, ObservableObject {
    let id = "plugin.liveActivities"
    let title = "Dynamic Island & Live Activity"
    let subtitle = "Pin live Altitude, Lux, Atomic Time & Log Count via ActivityKit"
    let icon = "platter.filled.top.and.arrow.up.iphone"
    let accent = LabTheme.cobalt
    let category = InstrumentCategory.siliconSystem

    let infoOverview = "Publishes live Sensor Hub telemetry (Altitude, Lux, Atomic Time, and Recording Sample Count) to iOS ActivityKit for Dynamic Island and Lock Screen Always-On Display updates."
    let hardwareSource = "ActivityKit | Dynamic Island & Lock Screen ContentState"
    let usageTips = "Note: Displaying the Dynamic Island / Lock Screen banner visually requires adding a Widget Extension target in Xcode with NSSupportsLiveActivities = YES in Info.plist."

    @Published var isSupported: Bool = false
    @Published var isActive: Bool = false
    @Published var lastPayloadPreview: String = "--"
    @Published var statusText: String = "Live Activity Standby"

    private var activity: Activity<SensorHubLiveAttributes>? = nil
    private var updateTimer: Timer?
    private weak var boundContext: SharedSensorContext?

    init() {
        isSupported = ActivityAuthorizationInfo().areActivitiesEnabled
    }

    func toggle(context: SharedSensorContext) {
        boundContext = context
        if isActive { pause() } else { startActivity(context: context) }
    }

    func startActivity(context: SharedSensorContext) {
        boundContext = context
        isSupported = ActivityAuthorizationInfo().areActivitiesEnabled
        let state = buildState(context: context)
        lastPayloadPreview = "\(state.altitudeText) | \(state.luxText) | \(state.atomicTimeText)"

        guard isSupported else {
            statusText = "Enable Live Activities + Widget Extension in Xcode"
            return
        }

        do {
            let attrs = SensorHubLiveAttributes(sessionName: "Sensor Hub Telemetry")
            let content = ActivityContent(state: state, staleDate: Date().addingTimeInterval(30))
            activity = try Activity.request(attributes: attrs, content: content, pushType: nil)
            isActive = true
            statusText = "Live Activity Running"
            updateTimer?.invalidate()
            updateTimer = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: true) { [weak self] _ in
                Task { @MainActor [weak self] in
                    await self?.pushUpdate()
                }
            }
        } catch {
            statusText = "Needs Widget Extension target (\(error.localizedDescription))"
            isActive = false
        }
    }

    private func buildState(context: SharedSensorContext?) -> SensorHubLiveAttributes.ContentState {
        let alt = context?.location?.altitudeMeters.map { String(format: "%.0fm", $0) } ?? "--m"
        let lux = context?.optical?.lensReadings["back-wide"].map { String(format: "%.0flx", $0.lux) } ?? "--lx"
        let fmt = DateFormatter(); fmt.dateFormat = "HH:mm:ss"
        let timeStr = fmt.string(from: context?.atomicTime?.atomicDate ?? Date())
        let count = context?.recorder?.samples.count ?? 0
        return SensorHubLiveAttributes.ContentState(altitudeText: alt, luxText: lux, atomicTimeText: timeStr, sampleCount: count)
    }

    private func pushUpdate() async {
        guard isActive, let act = activity else { return }
        let state = buildState(context: boundContext)
        lastPayloadPreview = "\(state.altitudeText) | \(state.luxText) | \(state.atomicTimeText)"
        await act.update(ActivityContent(state: state, staleDate: Date().addingTimeInterval(30)))
    }

    func pause() {
        updateTimer?.invalidate(); updateTimer = nil
        if let act = activity {
            Task {
                await act.end(nil, dismissalPolicy: .immediate)
            }
        }
        activity = nil
        isActive = false
        statusText = "Live Activity Standby"
    }

    func resume() {}

    func makeBody(compact: Bool, context: SharedSensorContext) -> AnyView {
        AnyView(LiveActivitiesView(plugin: self, context: context, compact: compact))
    }
}

private struct LiveActivitiesView: View {
    @ObservedObject var plugin: LiveActivitiesPlugin
    @ObservedObject var context: SharedSensorContext
    let compact: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(plugin.isSupported ? "ActivityKit Enabled" : "Widget Ext Required")
                        .font(.system(size: 15, weight: .bold, design: .monospaced))
                        .foregroundStyle(LabTheme.primaryText)
                    Text(plugin.statusText)
                        .font(.system(size: 11))
                        .foregroundStyle(LabTheme.secondaryText)
                        .lineLimit(1)
                }
                Spacer()
                Button(plugin.isActive ? "End" : "Pin Live") { plugin.toggle(context: context) }
                    .font(.system(size: 12, weight: .bold))
                    .padding(.horizontal, 12)
                    .frame(minHeight: 38)
                    .background(plugin.isActive ? LabTheme.crimson.opacity(0.14) : LabTheme.cobalt.opacity(0.14))
                    .foregroundStyle(plugin.isActive ? LabTheme.crimson : LabTheme.cobalt)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
            }

            if !compact {
                Text("Payload Preview: \(plugin.lastPayloadPreview)")
                    .font(.system(size: 11, design: .monospaced))
                    .padding(8)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(LabTheme.wellSurface)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
            }
        }
    }
}
