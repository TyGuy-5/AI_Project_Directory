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
    let title = "Anomaly Trigger Logger"
    let subtitle = "Threshold watchdog for Vibration G, EMF µT & SPL"
    let icon = "exclamationmark.triangle"
    let accent = LabTheme.crimson
    let category = InstrumentCategory.siliconSystem

    let infoOverview = "Monitors live Vibration (g), Magnetic Field (µT), and Acoustic SPL (dB) with independent per-rule 3-second cooldowns and saves timestamped JSON snapshots automatically whenever thresholds are exceeded."
    let hardwareSource = "SharedSensorContext Watchdog | Independent Rule Cooldowns | JSON Capture"
    let usageTips = "Start the Acoustic FFT card if you want SPL threshold monitoring active. Triggered snapshots appear immediately in Local Data Viewer and can be shared from the event list."
    var shouldResumeAfterMasterPause: Bool { true }
    var isRunning: Bool { isArmed }

    @Published var isArmed: Bool = false
    @Published var vibThresholdG: Double = 0.25
    @Published var emfThresholdUT: Double = 120.0
    @Published var splThresholdDB: Double = 85.0
    @Published var events: [AnomalyEventLog] = []
    @Published var statusText: String = "Watchdog Standby"

    private var timer: Timer?
    private var lastTriggerByRule: [String: Date] = [:]
    private let haptic = UINotificationFeedbackGenerator()
    private weak var boundContext: SharedSensorContext?

    func toggle(context: SharedSensorContext) {
        boundContext = context
        if isArmed { pause() } else { arm(context: context) }
    }

    func arm(context: SharedSensorContext) {
        boundContext = context
        isArmed = true
        haptic.prepare()
        statusText = "Monitoring active sensors (5 Hz)..."
        context.setPluginActive(id, isActive: true)
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 0.2, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.evaluateRules()
            }
        }
    }

    private func evaluateRules() {
        guard isArmed, let ctx = boundContext else { return }
        let now = Date()

        func canFire(_ key: String) -> Bool {
            guard let prev = lastTriggerByRule[key] else { return true }
            return now.timeIntervalSince(prev) >= 3.0
        }

        if ctx.motion?.isActive == true {
            let vib = ctx.motion?.userVibrationG ?? 0
            if vib > vibThresholdG && canFire("vib") {
                recordTrigger(key: "vib", rule: "Vib > \(String(format: "%.2f g", vibThresholdG))", reading: String(format: "%.3f g", vib), ctx: ctx)
            }
            let emf = ctx.motion?.magMagnitudeUT ?? 0
            if emf > emfThresholdUT && canFire("emf") {
                recordTrigger(key: "emf", rule: "EMF > \(String(format: "%.0f µT", emfThresholdUT))", reading: String(format: "%.1f µT", emf), ctx: ctx)
            }
        }
        if ctx.audio?.isActive == true {
            let spl = Double(ctx.audio?.estimatedSPL ?? 0)
            if spl > splThresholdDB && canFire("spl") {
                recordTrigger(key: "spl", rule: "SPL > \(String(format: "%.0f dB", splThresholdDB))", reading: String(format: "%.1f dB", spl), ctx: ctx)
            }
        }
    }

    private func recordTrigger(key: String, rule: String, reading: String, ctx: SharedSensorContext) {
        lastTriggerByRule[key] = Date()
        let url = ctx.captureInstantSnapshot(tag: "anomaly_\(key)")
        let item = AnomalyEventLog(
            timestamp: LabFormatters.shortTime.string(from: Date()),
            ruleName: rule,
            reading: reading,
            fileURL: url
        )
        events.insert(item, at: 0)
        if events.count > 20 { events.removeLast() }
        statusText = url == nil ? "TRIGGERED (write failed): \(rule)" : "TRIGGERED: \(rule) (\(reading))"
        haptic.notificationOccurred(.warning)
    }

    func pause() {
        timer?.invalidate(); timer = nil
        isArmed = false
        statusText = "Watchdog Standby"
        boundContext?.setPluginActive(id, isActive: false)
    }

    func resume() {
        guard let ctx = boundContext else { return }
        arm(context: ctx)
    }

    func makeBody(compact: Bool, context: SharedSensorContext) -> AnyView {
        boundContext = context
        return AnyView(AnomalyLoggerView(plugin: self, context: context, compact: compact))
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
                        .monospacedDigit()
                        .foregroundStyle(LabTheme.primaryText)
                    Text(plugin.statusText)
                        .font(.system(size: 11))
                        .foregroundStyle(LabTheme.secondaryText)
                        .lineLimit(1)
                }
                Spacer()
                Button(plugin.isArmed ? "Disarm" : "Arm Rules") { plugin.toggle(context: context) }
                    .buttonStyle(LabActionButtonStyle(color: LabTheme.crimson, isActive: plugin.isArmed))
            }

            if !compact {
                HStack(spacing: 6) {
                    sensorBadge("IMU", active: context.motion?.isActive == true)
                    sensorBadge("MIC / SPL", active: context.audio?.isActive == true)
                }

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
                                HStack(spacing: 6) {
                                    Text("\(ev.timestamp) | \(ev.ruleName)")
                                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                                        .lineLimit(1)
                                    Spacer()
                                    Text(ev.reading)
                                        .font(.system(size: 10, design: .monospaced))
                                        .foregroundStyle(LabTheme.crimson)
                                    if let url = ev.fileURL {
                                        ShareLink(item: url) {
                                            Image(systemName: "square.and.arrow.up")
                                                .font(.system(size: 11))
                                                .foregroundStyle(LabTheme.cobalt)
                                        }
                                    }
                                }
                                .padding(7)
                                .background(LabTheme.wellSurface)
                                .clipShape(RoundedRectangle(cornerRadius: 6))
                            }
                        }
                    }
                    .frame(maxHeight: 115)
                }
            }
        }
    }

    private func sensorBadge(_ label: String, active: Bool) -> some View {
        HStack(spacing: 4) {
            Circle().fill(active ? LabTheme.emerald : LabTheme.secondaryText.opacity(0.4)).frame(width: 6, height: 6)
            Text(active ? "\(label) ON" : "\(label) OFF")
                .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                .foregroundStyle(active ? LabTheme.emerald : LabTheme.secondaryText)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .background(LabTheme.wellSurface)
        .clipShape(Capsule())
    }
}
