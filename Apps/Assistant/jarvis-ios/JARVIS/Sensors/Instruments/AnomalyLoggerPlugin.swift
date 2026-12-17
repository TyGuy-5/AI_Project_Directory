import SwiftUI
import Combine
import Foundation
import UIKit

struct AnomalyEventLog: Identifiable {
    let id = UUID()
    let timestamp: String
    let ruleName: String
    let reading: String
    let fileURL: URL?
}

@MainActor
final class AnomalyLoggerPlugin: InstrumentPlugin, ObservableObject {
    let id = "plugin.anomalyLogger"
    let title = "Automated Trigger & Anomaly Logger"
    let subtitle = "Watchdog threshold rules for Vibration G, EMF µT & Acoustic SPL"
    let icon = "exclamationmark.triangle"
    let accent = LabTheme.crimson
    let category = InstrumentCategory.siliconSystem

    let infoOverview = "Monitors live Vibration (g), Magnetic Field (µT), and Acoustic SPL (dB) streams continuously against user-defined threshold rules and automatically writes a timestamped multi-sensor JSON snapshot whenever an anomaly threshold is exceeded."
    let hardwareSource = "SharedSensorContext Watchdog | Automated JSON Event Capture"
    let usageTips = "Adjust thresholds for Vibration, EMF, or SPL, tap Arm Watchdog, and leave the bench running. Triggered events save automatically to the Local Data Viewer."

    @Published var isArmed: Bool = false
    @Published var vibThresholdG: Double = 0.25
    @Published var emfThresholdUT: Double = 120.0
    @Published var splThresholdDB: Double = 85.0
    @Published var events: [AnomalyEventLog] = []
    @Published var statusText: String = "Watchdog Standby"

    private var timer: Timer?
    private var lastTriggerTime: Date = .distantPast
    private weak var boundContext: SharedSensorContext?

    func toggle(context: SharedSensorContext) {
        boundContext = context
        if isArmed { pause() } else { arm(context: context) }
    }

    func arm(context: SharedSensorContext) {
        boundContext = context
        isArmed = true
        statusText = "Monitoring thresholds (5 Hz)..."
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 0.2, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.evaluateRules()
            }
        }
    }

    private func evaluateRules() {
        guard isArmed, let ctx = boundContext else { return }
        guard Date().timeIntervalSince(lastTriggerTime) >= 3.0 else { return }

        let vib = ctx.motion?.userVibrationG ?? 0
        let emf = ctx.motion?.magMagnitudeUT ?? 0
        let spl = Double(ctx.audio?.estimatedSPL ?? 0)

        if vib > vibThresholdG {
            recordTrigger(rule: "Vibration > \(String(format: "%.2f g", vibThresholdG))", reading: String(format: "%.3f g", vib), ctx: ctx)
        } else if emf > emfThresholdUT {
            recordTrigger(rule: "EMF > \(String(format: "%.0f µT", emfThresholdUT))", reading: String(format: "%.1f µT", emf), ctx: ctx)
        } else if spl > splThresholdDB && (ctx.audio?.isActive == true) {
            recordTrigger(rule: "SPL > \(String(format: "%.0f dB", splThresholdDB))", reading: String(format: "%.1f dB", spl), ctx: ctx)
        }
    }

    private func recordTrigger(rule: String, reading: String, ctx: SharedSensorContext) {
        lastTriggerTime = Date()
        let url = ctx.captureInstantSnapshot(tag: "anomaly")
        let fmt = DateFormatter(); fmt.dateFormat = "HH:mm:ss"
        let item = AnomalyEventLog(timestamp: fmt.string(from: Date()), ruleName: rule, reading: reading, fileURL: url)
        events.insert(item, at: 0)
        if events.count > 20 { events.removeLast() }
        statusText = "TRIGGERED: \(rule) (\(reading))"
        UINotificationFeedbackGenerator().notificationOccurred(.warning)
    }

    func pause() {
        timer?.invalidate(); timer = nil
        isArmed = false
        statusText = "Watchdog Standby"
    }

    func resume() {}

    func makeBody(compact: Bool, context: SharedSensorContext) -> AnyView {
        AnyView(AnomalyLoggerView(plugin: self, context: context, compact: compact))
    }
}

private struct AnomalyLoggerView: View {
    @ObservedObject var plugin: AnomalyLoggerPlugin
    @ObservedObject var context: SharedSensorContext
    let compact: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(plugin.events.count) Anomaly Events")
                        .font(.system(size: 16, weight: .bold, design: .monospaced))
                        .foregroundStyle(LabTheme.primaryText)
                    Text(plugin.statusText)
                        .font(.system(size: 11))
                        .foregroundStyle(LabTheme.secondaryText)
                        .lineLimit(1)
                }
                Spacer()
                Button(plugin.isArmed ? "Disarm" : "Arm Rules") { plugin.toggle(context: context) }
                    .font(.system(size: 12, weight: .bold))
                    .padding(.horizontal, 12)
                    .frame(minHeight: 38)
                    .background(plugin.isArmed ? LabTheme.crimson.opacity(0.14) : LabTheme.crimson.opacity(0.10))
                    .foregroundStyle(plugin.isArmed ? LabTheme.crimson : LabTheme.crimson)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
            }

            if !compact {
                VStack(spacing: 6) {
                    HStack {
                        Text(String(format: "Vib > %.2f g", plugin.vibThresholdG))
                            .font(.system(size: 11, design: .monospaced))
                        Slider(value: $plugin.vibThresholdG, in: 0.05...2.0, step: 0.05)
                    }
                    HStack {
                        Text(String(format: "EMF > %.0f µT", plugin.emfThresholdUT))
                            .font(.system(size: 11, design: .monospaced))
                        Slider(value: $plugin.emfThresholdUT, in: 60...500, step: 10)
                    }
                    HStack {
                        Text(String(format: "SPL > %.0f dB", plugin.splThresholdDB))
                            .font(.system(size: 11, design: .monospaced))
                        Slider(value: $plugin.splThresholdDB, in: 55...115, step: 5)
                    }
                }

                if !plugin.events.isEmpty {
                    ScrollView {
                        LazyVStack(spacing: 4) {
                            ForEach(plugin.events) { ev in
                                HStack {
                                    Text("\(ev.timestamp) | \(ev.ruleName)")
                                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                                    Spacer()
                                    Text(ev.reading)
                                        .font(.system(size: 10, design: .monospaced))
                                        .foregroundStyle(LabTheme.crimson)
                                }
                                .padding(6)
                                .background(LabTheme.wellSurface)
                                .clipShape(RoundedRectangle(cornerRadius: 6))
                            }
                        }
                    }
                    .frame(height: 100)
                }
            }
        }
    }
}
