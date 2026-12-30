import Foundation
import Combine

enum TriggerChannel: String, CaseIterable, Identifiable, Codable, Sendable {
    case vibG = "vib_g"
    case totalG = "total_g"
    case magUT = "mag_ut"
    case splDB = "spl_db"
    case pressureHPa = "pressure_hpa"
    case cpuPct = "cpu_pct"

    var id: String { rawValue }
    var label: String {
        switch self {
        case .vibG: return "Vibration (g)"
        case .totalG: return "Total G"
        case .magUT: return "EMF (µT)"
        case .splDB: return "Sound (dB)"
        case .pressureHPa: return "Pressure (hPa)"
        case .cpuPct: return "CPU (%)"
        }
    }
    var defaultThreshold: Double {
        switch self {
        case .vibG: return 0.25
        case .totalG: return 1.5
        case .magUT: return 100.0
        case .splDB: return 78.0
        case .pressureHPa: return 1020.0
        case .cpuPct: return 80.0
        }
    }
}

enum TriggerOperator: String, CaseIterable, Identifiable, Codable, Sendable {
    case gt = ">"
    case lt = "<"
    var id: String { rawValue }
}

enum TriggerCombineMode: String, CaseIterable, Identifiable, Codable, Sendable {
    case all = "AND"
    case any = "OR"
    var id: String { rawValue }
}

struct TriggerRuleCondition: Identifiable, Codable, Sendable {
    var id = UUID()
    var channel: TriggerChannel
    var op: TriggerOperator = .gt
    var threshold: Double
}

struct TriggerCaptureEvent: Identifiable, Sendable {
    let id = UUID()
    let triggeredAt: String
    let ruleSummary: String
    let sampleCount: Int
    let fileURL: URL?
}

@MainActor
final class TriggerBuilderPlugin: ObservableObject {
    let id = "plugin.triggerBuilder"
    var isRunning: Bool { isArmed }

    @Published var isArmed: Bool = false
    @Published var combineMode: TriggerCombineMode = .all
    @Published var conditions: [TriggerRuleCondition] = [
        TriggerRuleCondition(channel: .vibG, op: .gt, threshold: 0.25),
        TriggerRuleCondition(channel: .splDB, op: .gt, threshold: 75.0)
    ]
    @Published var isPostCapturing: Bool = false
    @Published var preBufferCount: Int = 0
    @Published var statusText: String = "Standby — configure AND/OR rules (10 s pre + 10 s post)."
    @Published var events: [TriggerCaptureEvent] = []

    private struct RingFrame: Sendable {
        let timeOffset: Double
        let iso: String
        let values: [String: Double]
    }

    private let sampleInterval: TimeInterval = 0.2 // 5 Hz -> 50 frames = 10 s
    private let windowSamples = 50
    private var ringBuffer: [RingFrame] = []
    private var activeCaptureFrames: [RingFrame] = []
    private var activeCaptureSummary: String = ""
    private var activeTriggerISO: String = ""
    private var postRemaining: Int = 0
    private var cooldownTicks: Int = 0
    private var timer: Timer?
    private var runStart = Date()
    weak var boundContext: SharedSensorContext?

    func toggle(context: SharedSensorContext) {
        boundContext = context
        if isArmed { pause() } else { arm(context: context) }
    }

    func addCondition() {
        conditions.append(TriggerRuleCondition(channel: .magUT, op: .gt, threshold: TriggerChannel.magUT.defaultThreshold))
    }

    func removeCondition(_ id: UUID) {
        guard conditions.count > 1 else { return }
        conditions.removeAll { $0.id == id }
    }

    func arm(context: SharedSensorContext) {
        boundContext = context
        ringBuffer.removeAll()
        activeCaptureFrames.removeAll()
        preBufferCount = 0
        postRemaining = 0
        isPostCapturing = false
        cooldownTicks = 0
        runStart = Date()
        isArmed = true
        statusText = "Armed (5 Hz · filling 10 s pre-event ring)..."
        context.setPluginActive(id, isActive: true)

        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: sampleInterval, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.tick()
            }
        }
    }

    private func tick() {
        guard isArmed, let ctx = boundContext else { return }
        let snap = ctx.snapshotProvider?()
        let values: [String: Double] = [
            TriggerChannel.vibG.rawValue: snap?.vibG ?? ctx.motion?.userVibrationG ?? 0,
            TriggerChannel.totalG.rawValue: snap?.totalG ?? ctx.motion?.totalG ?? 1,
            TriggerChannel.magUT.rawValue: snap?.magUT ?? ctx.motion?.magMagnitudeUT ?? 0,
            TriggerChannel.splDB.rawValue: Double(snap?.estSPL ?? ctx.audioSPLProvider?().estimatedSPL ?? 0),
            TriggerChannel.pressureHPa.rawValue: snap?.pressureHPa ?? (ctx.motion?.pressureKPa.map { $0 * 10.0 } ?? 0),
            TriggerChannel.cpuPct.rawValue: snap?.cpuPct ?? 0
        ]
        let frame = RingFrame(
            timeOffset: Date().timeIntervalSince(runStart),
            iso: LocalLogLibraryManager.isoFormatter.string(from: Date()),
            values: values
        )

        ringBuffer.append(frame)
        if ringBuffer.count > windowSamples {
            ringBuffer.removeFirst(ringBuffer.count - windowSamples)
        }
        preBufferCount = ringBuffer.count

        if isPostCapturing {
            activeCaptureFrames.append(frame)
            postRemaining -= 1
            if postRemaining <= 0 {
                finalizeCapture()
            }
            return
        }

        if cooldownTicks > 0 {
            cooldownTicks -= 1
            return
        }

        if evaluate(values: values) {
            isPostCapturing = true
            postRemaining = windowSamples
            activeCaptureFrames = ringBuffer
            activeTriggerISO = frame.iso
            activeCaptureSummary = conditions
                .map { "\($0.channel.rawValue) \($0.op.rawValue) \(String(format: "%.2f", $0.threshold))" }
                .joined(separator: " \(combineMode.rawValue) ")
            statusText = "TRIGGERED! Capturing 10 s post-event window..."
        }
    }

    private func evaluate(values: [String: Double]) -> Bool {
        guard !conditions.isEmpty else { return false }
        let hits = conditions.map { cond -> Bool in
            let v = values[cond.channel.rawValue] ?? 0
            return cond.op == .gt ? (v > cond.threshold) : (v < cond.threshold)
        }
        return combineMode == .all ? hits.allSatisfy { $0 } : hits.contains { $0 }
    }

    private func finalizeCapture() {
        isPostCapturing = false
        cooldownTicks = 15 // 3 s cooldown after event completes
        let frames = activeCaptureFrames
        let stamp = Int(Date().timeIntervalSince1970 * 1000)
        let cols = TriggerChannel.allCases.map(\.rawValue)

        var csv = CalibrationStore.shared.stampHeaderComment() + "\n"
        csv += "# trigger_rule: \(activeCaptureSummary)\n"
        csv += "# trigger_time: \(activeTriggerISO)\n"
        csv += "timestamp,t_s," + cols.joined(separator: ",") + "\n"
        for f in frames {
            let rowVals = cols.map { String(format: "%.4f", f.values[$0] ?? 0) }
            csv += "\(f.iso),\(String(format: "%.2f", f.timeOffset))," + rowVals.joined(separator: ",") + "\n"
        }

        let url = LocalLogLibraryManager.logsDirectoryURL().appendingPathComponent("trigger_\(stamp).csv")
        let savedURL: URL? = (try? csv.write(to: url, atomically: true, encoding: .utf8)) != nil ? url : nil
        if savedURL != nil {
            boundContext?.logLibrary?.refreshFiles()
        }
        events.insert(TriggerCaptureEvent(
            triggeredAt: LabFormatters.shortTime.string(from: Date()),
            ruleSummary: activeCaptureSummary,
            sampleCount: frames.count,
            fileURL: savedURL
        ), at: 0)
        if events.count > 20 { events.removeLast() }
        statusText = savedURL == nil ? "Trigger saved failed" : "Saved \(frames.count) frames (10 s pre + 10 s post)."
    }

    func pause() {
        timer?.invalidate()
        timer = nil
        isArmed = false
        isPostCapturing = false
        statusText = "Standby"
        boundContext?.setPluginActive(id, isActive: false)
    }

    func resume() {}
}
