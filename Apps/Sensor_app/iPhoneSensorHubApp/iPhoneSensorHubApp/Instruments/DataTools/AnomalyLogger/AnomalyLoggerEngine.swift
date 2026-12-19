import Combine
import Foundation
import UIKit
import AVFoundation
import Accelerate
import Darwin

struct AnomalyEventLog: Identifiable {
    let id = UUID()
    let timestamp: String
    let ruleName: String
    let reading: String
    let fileURL: URL?
}

@MainActor
final class AnomalyLoggerPlugin: ObservableObject {
    let id = "plugin.anomalyLogger"

    var isRunning: Bool { isArmed }

    @Published var isArmed: Bool = false
    @Published var monitorMicSPL: Bool = false {
        didSet {
            if isArmed && oldValue != monitorMicSPL {
                if monitorMicSPL {
                    attachSharedMicTapIfWanted()
                } else {
                    detachSharedMicTap()
                }
            }
        }
    }
    @Published var isMicTapActive: Bool = false
    @Published var latestTapSPL: Float = 0
    @Published var vibThresholdG: Double = 0.25
    @Published var emfThresholdUT: Double = 120.0
    @Published var splThresholdDB: Double = 85.0
    @Published var events: [AnomalyEventLog] = []
    @Published var statusText: String = "Watchdog Standby"

    private var timer: Timer?
    private var lastTriggerByRule: [String: Date] = [:]
    private let haptic = UINotificationFeedbackGenerator()
    private var micTapGeneration: Int = 0
    private var resumeMicTap: Bool = false
    weak var boundContext: SharedSensorContext?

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
        if monitorMicSPL {
            attachSharedMicTapIfWanted()
        }
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 0.2, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.evaluateRules()
            }
        }
    }

    private func attachSharedMicTapIfWanted() {
        guard isArmed, monitorMicSPL, let ctx = boundContext, let hub = ctx.audioHub else { return }
        micTapGeneration &+= 1
        let gen = micTapGeneration
        AVAudioApplication.requestRecordPermission { granted in
            Task { @MainActor [weak self] in
                guard let self, self.micTapGeneration == gen, self.isArmed, self.monitorMicSPL else { return }
                guard granted else {
                    self.isMicTapActive = false
                    self.statusText = "Mic permission denied (IMU/EMF still armed)"
                    return
                }
                do {
                    try hub.addInputTap(
                        ownerID: self.id,
                        label: "Anomaly SPL",
                        bufferSize: 4096,
                        handler: { [weak self] buffer, _ in
                            guard let channelData = buffer.floatChannelData?[0] else { return }
                            let count = Int(buffer.frameLength)
                            guard count > 0 else { return }
                            var rms: Float = 0
                            vDSP_rmsqv(channelData, 1, &rms, vDSP_Length(count))
                            let rmsDb = Swift.max(-100.0, 20.0 * Darwin.log10f(Swift.max(rms, 1e-6)))
                            let estSPL = Swift.max(25.0, Swift.min(120.0, rmsDb + 108.0))
                            Task { @MainActor [weak self] in
                                guard let self, self.micTapGeneration == gen, self.isMicTapActive else { return }
                                self.latestTapSPL = estSPL
                            }
                        },
                        onRevoke: { [weak self] in
                            guard let self else { return }
                            self.detachSharedMicTap()
                            if self.isArmed {
                                self.statusText = "Mic tap released (another audio tool active); IMU/EMF still armed"
                            }
                        }
                    )
                    self.isMicTapActive = true
                    self.statusText = "Monitoring IMU/EMF + shared Mic tap (5 Hz)..."
                } catch {
                    self.isMicTapActive = false
                    self.statusText = "Mic tap error: \(error.localizedDescription)"
                }
            }
        }
    }

    private func detachSharedMicTap() {
        micTapGeneration &+= 1
        isMicTapActive = false
        latestTapSPL = 0
        boundContext?.audioHub?.removeInputTap(ownerID: id)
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
        let splSample: Float?
        if isMicTapActive {
            splSample = latestTapSPL
        } else if let splInfo = ctx.audioSPLProvider?(), splInfo.isActive {
            splSample = splInfo.estimatedSPL
        } else {
            splSample = nil
        }
        if let splSample {
            let spl = Double(splSample)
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
        resumeMicTap = isMicTapActive
        timer?.invalidate(); timer = nil
        detachSharedMicTap()
        isArmed = false
        statusText = "Watchdog Standby"
        boundContext?.setPluginActive(id, isActive: false)
    }

    func resume() {
        guard let ctx = boundContext else { return }
        monitorMicSPL = resumeMicTap
        arm(context: ctx)
    }

}
