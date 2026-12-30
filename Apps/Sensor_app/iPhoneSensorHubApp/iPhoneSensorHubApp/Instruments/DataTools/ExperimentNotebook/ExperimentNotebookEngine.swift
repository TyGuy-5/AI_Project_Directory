import Foundation
import Combine

struct NotebookSample: Codable, Identifiable, Sendable {
    var id: Double { tSec }
    let tSec: Double
    let iso: String
    let values: [String: Double]
}

struct NotebookAnnotation: Codable, Identifiable, Sendable {
    let id: UUID
    let tSec: Double
    let iso: String
    let note: String
}

@MainActor
final class ExperimentNotebookPlugin: ObservableObject {
    let id = "plugin.experimentNotebook"
    var isRunning: Bool { isRecording }

    static let availableChannels: [(key: String, label: String)] = [
        ("vib_g", "Vib (g)"),
        ("total_g", "Total G"),
        ("mag_ut", "EMF (µT)"),
        ("pressure_hpa", "Baro (hPa)"),
        ("spl_db", "SPL (dB)"),
        ("main_lux", "Lux"),
        ("lidar_m", "LiDAR (m)"),
        ("alt_m", "Alt (m)"),
        ("cpu_pct", "CPU (%)"),
        ("battery_pct", "Batt (%)")
    ]

    @Published var title: String = "Lab Experiment"
    @Published var selectedChannels: Set<String> = ["vib_g", "pressure_hpa", "spl_db"]
    @Published var sampleRateHz: Double = 2.0
    @Published var isRecording: Bool = false
    @Published var samples: [NotebookSample] = []
    @Published var annotations: [NotebookAnnotation] = []
    @Published var noteDraft: String = ""
    @Published var statusText: String = "Pick channels, record, annotate, and export report."
    @Published var exportedCSVURL: URL? = nil
    @Published var exportedReportURL: URL? = nil

    private var timer: Timer?
    private var startDate = Date()
    weak var boundContext: SharedSensorContext?

    func toggleChannel(_ key: String) {
        if selectedChannels.contains(key) {
            if selectedChannels.count > 1 { selectedChannels.remove(key) }
        } else {
            selectedChannels.insert(key)
        }
    }

    func toggleRecording(context: SharedSensorContext) {
        boundContext = context
        if isRecording { stopRecording() } else { startRecording(context: context) }
    }

    func startRecording(context: SharedSensorContext) {
        boundContext = context
        samples.removeAll()
        annotations.removeAll()
        exportedCSVURL = nil
        exportedReportURL = nil
        startDate = Date()
        isRecording = true
        statusText = String(format: "Recording %d channels @ %.0f Hz...", selectedChannels.count, sampleRateHz)
        context.setPluginActive(id, isActive: true)

        captureSample()
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 1.0 / Swift.max(1.0, sampleRateHz), repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.captureSample()
            }
        }
    }

    func stopRecording() {
        timer?.invalidate()
        timer = nil
        isRecording = false
        statusText = "Stopped · \(samples.count) samples, \(annotations.count) notes."
        boundContext?.setPluginActive(id, isActive: false)
    }

    func addAnnotation() {
        let trimmed = noteDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let t = isRecording ? Date().timeIntervalSince(startDate) : (samples.last?.tSec ?? 0)
        annotations.append(NotebookAnnotation(
            id: UUID(),
            tSec: t,
            iso: LocalLogLibraryManager.isoFormatter.string(from: Date()),
            note: trimmed
        ))
        noteDraft = ""
        statusText = "Added note at t=\(String(format: "%.1fs", t))"
    }

    func exportBundle() {
        guard !samples.isEmpty else {
            statusText = "Record at least 1 sample before exporting."
            return
        }
        let stamp = Int(Date().timeIntervalSince1970)
        let dir = LocalLogLibraryManager.logsDirectoryURL()
        let cols = Self.availableChannels.map(\.key).filter { selectedChannels.contains($0) }

        // CSV export (calibration stamped)
        var csv = CalibrationStore.shared.stampHeaderComment() + "\n"
        csv += "# experiment: \(title)\n"
        csv += "t_s,timestamp," + cols.joined(separator: ",") + "\n"
        for s in samples {
            let row = cols.map { k in s.values[k].map { String(format: "%.4f", $0) } ?? "" }
            csv += "\(String(format: "%.2f", s.tSec)),\(s.iso)," + row.joined(separator: ",") + "\n"
        }
        let csvURL = dir.appendingPathComponent("notebook_\(stamp).csv")
        if (try? csv.write(to: csvURL, atomically: true, encoding: .utf8)) != nil {
            exportedCSVURL = csvURL
        }

        // Markdown report export with stats, sparklines, and annotations
        var md = "# Experiment Report: \(title)\n\n"
        md += "- **Exported:** \(LocalLogLibraryManager.isoFormatter.string(from: Date()))\n"
        md += "- **Samples:** \(samples.count) @ \(String(format: "%.1f Hz", sampleRateHz))\n"
        md += "- **Duration:** \(String(format: "%.1f s", samples.last?.tSec ?? 0))\n"
        md += "- **Calibration:** `\(CalibrationStore.shared.stampHeaderComment())`\n\n"
        md += "## Channel Summary\n\n| Channel | Min | Mean | Max | SD |\n|---|---:|---:|---:|---:|\n"
        for k in cols {
            let vals = samples.compactMap { $0.values[k] }
            guard !vals.isEmpty else { continue }
            let mn = vals.min() ?? 0
            let mx = vals.max() ?? 0
            let mean = vals.reduce(0, +) / Double(vals.count)
            let varSum = vals.reduce(0.0) { $0 + ($1 - mean) * ($1 - mean) }
            let sd = sqrt(varSum / Double(Swift.max(1, vals.count)))
            md += String(format: "| `%@` | %.3f | %.3f | %.3f | %.3f |\n", k, mn, mean, mx, sd)
        }
        md += "\n## Annotations\n\n"
        if annotations.isEmpty {
            md += "_No annotations recorded._\n"
        } else {
            for a in annotations {
                md += String(format: "- **t=%.2fs** (%@): %@\n", a.tSec, a.iso, a.note)
            }
        }
        let mdURL = dir.appendingPathComponent("notebook_report_\(stamp).md")
        if (try? md.write(to: mdURL, atomically: true, encoding: .utf8)) != nil {
            exportedReportURL = mdURL
        }
        boundContext?.logLibrary?.refreshFiles()
        statusText = "Exported CSV & Markdown report."
    }

    private func captureSample() {
        guard isRecording, let ctx = boundContext else { return }
        let snap = ctx.snapshotProvider?()
        var vals: [String: Double] = [:]
        if selectedChannels.contains("vib_g"), let v = snap?.vibG { vals["vib_g"] = v }
        if selectedChannels.contains("total_g"), let v = snap?.totalG { vals["total_g"] = v }
        if selectedChannels.contains("mag_ut"), let v = snap?.magUT { vals["mag_ut"] = v }
        if selectedChannels.contains("pressure_hpa"), let v = snap?.pressureHPa { vals["pressure_hpa"] = v }
        if selectedChannels.contains("spl_db"), let v = snap?.estSPL { vals["spl_db"] = Double(v) }
        if selectedChannels.contains("main_lux"), let v = snap?.mainLux { vals["main_lux"] = v }
        if selectedChannels.contains("lidar_m"), let v = snap?.lidarCenterM { vals["lidar_m"] = Double(v) }
        if selectedChannels.contains("alt_m"), let v = snap?.altM { vals["alt_m"] = v }
        if selectedChannels.contains("cpu_pct"), let v = snap?.cpuPct { vals["cpu_pct"] = v }
        if selectedChannels.contains("battery_pct"), let v = snap?.batteryPct { vals["battery_pct"] = Double(v) }

        samples.append(NotebookSample(
            tSec: Date().timeIntervalSince(startDate),
            iso: LocalLogLibraryManager.isoFormatter.string(from: Date()),
            values: vals
        ))
        if samples.count > 3000 { samples.removeFirst() }
    }

    func pause() {
        if isRecording { stopRecording() }
    }

    func resume() {}
}
