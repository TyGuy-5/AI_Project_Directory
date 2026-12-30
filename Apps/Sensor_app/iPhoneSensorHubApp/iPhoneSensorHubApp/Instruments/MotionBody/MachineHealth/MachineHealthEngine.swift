import Foundation
import Combine

nonisolated struct MachineBaseline: Codable, Identifiable, Sendable {
    let id: UUID
    let name: String
    let savedAtISO: String
    let dominantHz: Double
    let peakG: Double
    let bins: [Float] // 48-bin normalized spectrum from VibrationFFTEngine (0..50 Hz)
}

@MainActor
final class MachineHealthPlugin: ObservableObject {
    let id = "plugin.machineHealth"
    var isRunning: Bool { isComparing }

    @Published var baselineNameDraft: String = "Washer / Fan"
    @Published var baselines: [MachineBaseline] = []
    @Published var selectedBaselineID: UUID? = nil
    @Published var isComparing: Bool = false
    @Published var healthStatus: String = "Idle"
    @Published var maxDeltaDB: Double = 0
    @Published var worstFreqHz: Double = 0
    @Published var rmsDeltaDB: Double = 0
    @Published var currentBins: [Float] = Array(repeating: 0, count: 48)
    @Published var deltaDBBins: [Double] = Array(repeating: 0, count: 48)
    @Published var statusText: String = "Start Vib FFT or tap Save Baseline to snapshot a machine signature."

    let vibrationFFT: VibrationFFTEngine
    private var compareTimer: Timer?
    weak var boundContext: SharedSensorContext?

    private var storeURL: URL {
        LocalLogLibraryManager.logsDirectoryURL().appendingPathComponent("machine_baselines.json")
    }

    init(vibrationFFT: VibrationFFTEngine) {
        self.vibrationFFT = vibrationFFT
        loadBaselines()
    }

    var selectedBaseline: MachineBaseline? {
        baselines.first { $0.id == selectedBaselineID }
    }

    func saveCurrentBaseline() {
        if !vibrationFFT.isVibFFTActive {
            vibrationFFT.sharedContext = boundContext
            vibrationFFT.startVibFFT()
            statusText = "Started Vib FFT — wait for buffer to fill, then tap Save Baseline again."
            return
        }
        let name = baselineNameDraft.trimmingCharacters(in: .whitespacesAndNewlines)
        let label = name.isEmpty ? "Machine \(baselines.count + 1)" : name
        let item = MachineBaseline(
            id: UUID(),
            name: label,
            savedAtISO: LocalLogLibraryManager.isoFormatter.string(from: Date()),
            dominantHz: vibrationFFT.vibDominantHz,
            peakG: vibrationFFT.vibPeakAmplitudeG,
            bins: vibrationFFT.vibSpectrumBins
        )
        baselines.insert(item, at: 0)
        selectedBaselineID = item.id
        saveBaselines()
        statusText = "Saved baseline '\(label)' (peak \(String(format: "%.1f Hz", item.dominantHz)))."
    }

    func deleteBaseline(_ id: UUID) {
        baselines.removeAll { $0.id == id }
        if selectedBaselineID == id { selectedBaselineID = baselines.first?.id }
        saveBaselines()
    }

    func toggleCompare() {
        if isComparing { pause() } else { startCompare() }
    }

    func startCompare() {
        guard selectedBaseline != nil else {
            statusText = "Save or select a reference baseline first."
            return
        }
        if !vibrationFFT.isVibFFTActive {
            vibrationFFT.sharedContext = boundContext
            vibrationFFT.startVibFFT()
        }
        isComparing = true
        boundContext?.setPluginActive(id, isActive: true)
        statusText = "Comparing live spectrum vs '\(selectedBaseline?.name ?? "")'..."

        compareTimer?.invalidate()
        compareTimer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.evaluateDiff()
            }
        }
    }

    private func evaluateDiff() {
        guard isComparing, let base = selectedBaseline else { return }
        let live = vibrationFFT.vibSpectrumBins
        guard live.count == base.bins.count, !live.isEmpty else { return }
        currentBins = live

        var deltas = [Double](repeating: 0, count: live.count)
        var maxD = 0.0
        var worstIdx = 0
        var sqSum = 0.0
        for i in 0..<live.count {
            let db = 20.0 * log10(Double(Swift.max(live[i], 0.002)) / Double(Swift.max(base.bins[i], 0.002)))
            deltas[i] = db
            sqSum += db * db
            if db > maxD {
                maxD = db
                worstIdx = i
            }
        }
        deltaDBBins = deltas
        maxDeltaDB = maxD
        rmsDeltaDB = sqrt(sqSum / Double(live.count))
        worstFreqHz = (Double(worstIdx) + 0.5) * (50.0 / Double(live.count))

        if maxD >= 12.0 || rmsDeltaDB >= 6.0 {
            healthStatus = "Anomaly (+ΔdB)"
        } else if maxD >= 6.0 || rmsDeltaDB >= 3.0 {
            healthStatus = "Monitor"
        } else {
            healthStatus = "Healthy"
        }
    }

    func pause() {
        compareTimer?.invalidate()
        compareTimer = nil
        isComparing = false
        healthStatus = "Idle"
        boundContext?.setPluginActive(id, isActive: false)
    }

    func resume() {}

    private func saveBaselines() {
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? enc.encode(baselines) {
            try? data.write(to: storeURL)
            boundContext?.logLibrary?.refreshFiles()
        }
    }

    private func loadBaselines() {
        guard let data = try? Data(contentsOf: storeURL),
              let decoded = try? JSONDecoder().decode([MachineBaseline].self, from: data) else { return }
        baselines = decoded
        selectedBaselineID = decoded.first?.id
    }
}
