import Combine
import Foundation
import SwiftUI

nonisolated struct WiFiRSSIFrame: Codable, Identifiable, Sendable {
    var id: Double { timestamp }
    let timestamp: Double
    let backend: String
    let metricUnit: String?
    let rssi: Double?
    let rttMs: Double?
    let baselineRSSI: Double
    let motionEnergy: Double
    let zScore: Double
    let state: String
    let anomaly: Bool
    let calibrating: Bool
    let calibrationProgress: Double

    var displayValue: Double { rssi ?? rttMs ?? 0 }
    var displayUnit: String { metricUnit ?? (rttMs != nil && rssi == nil ? "ms" : "dBm") }
    var displayLabel: String { displayUnit == "ms" ? "PING RTT" : "RSSI" }

    enum CodingKeys: String, CodingKey {
        case timestamp, backend, rssi, state, anomaly, calibrating
        case metricUnit = "metric_unit"
        case rttMs = "rtt_ms"
        case baselineRSSI = "baseline_rssi"
        case motionEnergy = "motion_energy"
        case zScore = "z_score"
        case calibrationProgress = "calibration_progress"
    }
}

@MainActor
final class WiFiRSSIRadarPlugin: ObservableObject {
    let id = "plugin.wifiRSSIRadar"
    var isRunning: Bool { isConnected || isLocalSimulating }

    private static let hostKey = "sensorhub.wifiRSSI.hostAddress"
    private let maxPoints = 90

    @Published var hostAddress: String {
        didSet { UserDefaults.standard.set(hostAddress, forKey: Self.hostKey) }
    }
    @Published var isConnected: Bool = false
    @Published var isLocalSimulating: Bool = false
    @Published var statusLine: String = "Enter laptop IP:8731 and tap Connect"
    @Published var latest: WiFiRSSIFrame = WiFiRSSIFrame(
        timestamp: 0,
        backend: "OFFLINE",
        metricUnit: "dBm",
        rssi: -60,
        rttMs: nil,
        baselineRSSI: -60,
        motionEnergy: 0,
        zScore: 0,
        state: "EMPTY",
        anomaly: false,
        calibrating: false,
        calibrationProgress: 0
    )
    @Published var history: [WiFiRSSIFrame] = []
    @Published var sampleRateHz: Double = 0

    private var streamTask: Task<Void, Never>?
    private var simTimer: Timer?
    private var simPhase: Double = 0
    private var tickTimes: [Date] = []
    private var sessionGeneration: UInt64 = 0
    weak var boundContext: SharedSensorContext?

    init() {
        let saved = UserDefaults.standard.string(forKey: Self.hostKey)
        self.hostAddress = (saved?.isEmpty == false) ? saved! : "192.168.1.100:8731"
    }

    var normalizedBaseURL: URL? {
        var raw = hostAddress.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !raw.isEmpty else { return nil }
        if !raw.lowercased().hasPrefix("http://") && !raw.lowercased().hasPrefix("https://") {
            raw = "http://\(raw)"
        }
        while raw.hasSuffix("/") {
            raw.removeLast()
        }
        guard var components = URLComponents(string: raw), components.host?.isEmpty == false else {
            return nil
        }
        if components.port == nil && components.scheme == "http" {
            components.port = 8731
        }
        return components.url
    }

    func toggleConnection(context: SharedSensorContext) {
        boundContext = context
        if isConnected {
            disconnect()
        } else {
            connect(context: context)
        }
    }

    func connect(context: SharedSensorContext? = nil) {
        if let context { boundContext = context }
        stopLocalSim()
        disconnect()

        guard let baseURL = normalizedBaseURL else {
            statusLine = "Invalid address (use IP:8731)"
            return
        }
        let eventsURL = baseURL.appendingPathComponent("events")
        let displayHost = baseURL.host.map { h in
            baseURL.port.map { "\(h):\($0)" } ?? h
        } ?? hostAddress

        sessionGeneration &+= 1
        let gen = sessionGeneration
        statusLine = "Connecting to \(displayHost)..."
        boundContext?.setPluginActive(id, isActive: true)

        streamTask = Task { [weak self] in
            guard let self else { return }
            do {
                var req = URLRequest(url: eventsURL)
                req.timeoutInterval = .infinity
                req.setValue("text/event-stream", forHTTPHeaderField: "Accept")
                req.cachePolicy = .reloadIgnoringLocalAndRemoteCacheData

                let (bytes, response) = try await URLSession.shared.bytes(for: req)
                guard !Task.isCancelled, self.sessionGeneration == gen else { return }
                guard let http = response as? HTTPURLResponse, http.statusCode == 200 else {
                    self.statusLine = "Laptop rejected connection"
                    self.isConnected = false
                    self.boundContext?.setPluginActive(self.id, isActive: false)
                    return
                }

                self.isConnected = true
                self.statusLine = "Streaming from \(displayHost)"
                let decoder = JSONDecoder()

                for try await line in bytes.lines {
                    if Task.isCancelled || self.sessionGeneration != gen { break }
                    guard line.hasPrefix("data:") else { continue }
                    let jsonStr = line.dropFirst(5).trimmingCharacters(in: .whitespaces)
                    if let data = jsonStr.data(using: .utf8),
                       let frame = try? decoder.decode(WiFiRSSIFrame.self, from: data) {
                        self.ingest(frame)
                    }
                }
                if self.sessionGeneration == gen {
                    self.isConnected = false
                    self.statusLine = "Stream ended"
                    self.boundContext?.setPluginActive(self.id, isActive: false)
                }
            } catch is CancellationError {
                if self.sessionGeneration == gen {
                    self.isConnected = false
                    self.statusLine = "Disconnected"
                    self.boundContext?.setPluginActive(self.id, isActive: false)
                }
            } catch {
                if self.sessionGeneration == gen {
                    self.isConnected = false
                    self.statusLine = "Error: \(error.localizedDescription)"
                    self.boundContext?.setPluginActive(self.id, isActive: false)
                }
            }
        }
    }

    func disconnect() {
        sessionGeneration &+= 1
        streamTask?.cancel()
        streamTask = nil
        isConnected = false
        if !isLocalSimulating {
            sampleRateHz = 0
            tickTimes.removeAll()
            boundContext?.setPluginActive(id, isActive: false)
        }
    }

    func triggerLaptopRecalibrate() {
        guard isConnected, !isLocalSimulating, let baseURL = normalizedBaseURL else { return }
        let recalURL = baseURL.appendingPathComponent("recalibrate")
        var req = URLRequest(url: recalURL)
        req.httpMethod = "POST"
        req.timeoutInterval = 4.0
        statusLine = "Recalibrating room baseline..."
        Task { [weak self] in
            do {
                let (_, response) = try await URLSession.shared.data(for: req)
                guard let self else { return }
                if let http = response as? HTTPURLResponse, http.statusCode == 200 {
                    self.statusLine = "Room recalibration triggered"
                } else {
                    self.statusLine = "Recalibrate rejected by server"
                }
            } catch {
                self?.statusLine = "Recalibrate failed: \(error.localizedDescription)"
            }
        }
    }

    func toggleLocalSimulation(context: SharedSensorContext? = nil) {
        if let context { boundContext = context }
        if isLocalSimulating {
            stopLocalSim()
            statusLine = "Simulator stopped"
            boundContext?.setPluginActive(id, isActive: false)
        } else {
            disconnect()
            isLocalSimulating = true
            statusLine = "On-device RSSI Simulator"
            boundContext?.setPluginActive(id, isActive: true)
            tickSim()
            simTimer = Timer.scheduledTimer(withTimeInterval: 0.15, repeats: true) { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.tickSim()
                }
            }
        }
    }

    func pause() {
        stopLocalSim()
        disconnect()
        statusLine = "Paused"
    }

    func resume() {}

    private func stopLocalSim() {
        simTimer?.invalidate()
        simTimer = nil
        isLocalSimulating = false
        if !isConnected {
            sampleRateHz = 0
            tickTimes.removeAll()
        }
    }

    private func tickSim() {
        simPhase += 0.15
        let burst = max(0.0, sin(simPhase * 0.45)) * abs(sin(simPhase * 2.2))
        let energy = min(1.0, max(0.02, burst * 0.85 + Double.random(in: 0...0.04)))
        let rssi = -54.0 + (burst * 5.2 * sin(simPhase * 3.5)) + Double.random(in: -0.3...0.3)
        let z = energy * 7.6
        let state = energy > 0.55 ? "ACTIVE" : (energy > 0.22 ? "MOTION" : (energy > 0.10 ? "STILL" : "EMPTY"))
        ingest(
            WiFiRSSIFrame(
                timestamp: Date().timeIntervalSince1970,
                backend: "LOCAL SIM",
                metricUnit: "dBm",
                rssi: rssi,
                rttMs: nil,
                baselineRSSI: -54.0,
                motionEnergy: energy,
                zScore: z,
                state: state,
                anomaly: z > 5.5,
                calibrating: false,
                calibrationProgress: 1.0
            )
        )
    }

    private func ingest(_ frame: WiFiRSSIFrame) {
        latest = frame
        history.append(frame)
        if history.count > maxPoints {
            history.removeFirst(history.count - maxPoints)
        }
        let now = Date()
        tickTimes.append(now)
        let cutoff = now.addingTimeInterval(-3.0)
        tickTimes.removeAll { $0 < cutoff }
        sampleRateHz = Double(tickTimes.count) / 3.0
    }
}
