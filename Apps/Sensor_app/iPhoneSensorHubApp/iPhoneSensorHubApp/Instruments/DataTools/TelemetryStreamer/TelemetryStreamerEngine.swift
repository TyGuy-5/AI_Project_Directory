import Combine
import Foundation
import Network

enum StreamProtocolMode: String, CaseIterable, Identifiable {
    case udpJSON = "UDP JSON"
    case tcpJSON = "TCP JSON"
    case udpOSC = "UDP OSC"
    var id: String { rawValue }
}

@MainActor
final class TelemetryStreamerPlugin: ObservableObject {
    let id = "plugin.telemetryStreamer"

    var isRunning: Bool { isStreaming }

    @Published var targetIP: String = "192.168.1.100"
    @Published var targetPortText: String = "9000"
    @Published var mode: StreamProtocolMode = .udpJSON {
        didSet {
            if isStreaming && oldValue != mode, let ctx = boundContext {
                start(context: ctx)
            }
        }
    }
    @Published var rateHz: Double = 10.0 {
        didSet {
            if isStreaming { rescheduleTimer() }
        }
    }
    @Published var isStreaming: Bool = false
    @Published var isConnReady: Bool = false
    @Published var packetsSent: Int = 0
    @Published var statusText: String = "Streamer Standby"

    private var connection: NWConnection?
    private var timer: Timer?
    private var streamGeneration: Int = 0
    private var activeEndpointLabel: String = ""
    weak var boundContext: SharedSensorContext?
    private let queue = DispatchQueue(label: "com.sensorhub.streamer")

    func toggle(context: SharedSensorContext) {
        boundContext = context
        if isStreaming { pause() } else { start(context: context) }
    }

    func start(context: SharedSensorContext) {
        boundContext = context
        pause()
        let hostStr = targetIP.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !hostStr.isEmpty else {
            statusText = "Enter a valid host or IPv4/IPv6 address"
            return
        }
        guard let portNum = UInt16(targetPortText.filter(\.isNumber)), portNum > 0,
              let port = NWEndpoint.Port(rawValue: portNum) else {
            statusText = "Enter a valid port (1–65535)"
            return
        }

        streamGeneration &+= 1
        let gen = streamGeneration
        activeEndpointLabel = "\(hostStr):\(portNum)"
        let params: NWParameters = (mode == .tcpJSON) ? .tcp : .udp
        let conn = NWConnection(host: NWEndpoint.Host(hostStr), port: port, using: params)
        connection = conn
        isStreaming = true
        isConnReady = false
        packetsSent = 0
        statusText = "Connecting to \(activeEndpointLabel)..."
        context.setPluginActive(id, isActive: true)

        conn.stateUpdateHandler = { [weak self] state in
            Task { @MainActor [weak self] in
                guard let self, self.streamGeneration == gen, self.isStreaming else { return }
                switch state {
                case .ready:
                    self.isConnReady = true
                    self.statusText = "Streaming to \(self.activeEndpointLabel)"
                case .waiting(let e):
                    self.isConnReady = false
                    self.statusText = "Waiting: \(e.localizedDescription)"
                case .failed(let e):
                    self.isConnReady = false
                    self.pause()
                    self.statusText = "Stream Failed: \(e.localizedDescription)"
                default:
                    break
                }
            }
        }
        conn.start(queue: queue)
        rescheduleTimer()
    }

    private func rescheduleTimer() {
        timer?.invalidate()
        let interval = 1.0 / Swift.max(1.0, Swift.min(20.0, rateHz))
        timer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.sendTick()
            }
        }
    }

    private func sendTick() {
        guard isStreaming, isConnReady, let conn = connection, let ctx = boundContext else { return }
        let gen = streamGeneration
        let ax = ctx.motion?.accelX ?? 0
        let ay = ctx.motion?.accelY ?? 0
        let az = ctx.motion?.accelZ ?? 1
        let gx = ctx.motion?.gyroX ?? 0
        let gy = ctx.motion?.gyroY ?? 0
        let gz = ctx.motion?.gyroZ ?? 0
        let mag = ctx.motion?.magMagnitudeUT ?? 0
        let snap = ctx.snapshotProvider?()
        let spl = snap?.estSPL ?? ctx.audioSPLProvider?().estimatedSPL ?? 0
        let cpu = snap?.cpuPct ?? 0

        let payload: Data
        if mode == .udpOSC {
            payload = buildOSCPacket(address: "/sensorhub/imu", floats: [Float(ax), Float(ay), Float(az), Float(gx), Float(gy), Float(gz), Float(mag), spl, Float(cpu)])
        } else {
            let dict: [String: Any] = [
                "ts": ctx.atomicEpochProvider?() ?? Date().timeIntervalSince1970,
                "ax": ax, "ay": ay, "az": az,
                "gx": gx, "gy": gy, "gz": gz,
                "mag_ut": mag,
                "spl": spl,
                "cpu_pct": cpu,
                "lat": ctx.location?.latitude ?? 0,
                "lon": ctx.location?.longitude ?? 0,
                "bat": snap?.batteryPct ?? 0
            ]
            var json = (try? JSONSerialization.data(withJSONObject: dict)) ?? Data()
            json.append(0x0A)
            payload = json
        }

        conn.send(content: payload, completion: .contentProcessed { [weak self] err in
            Task { @MainActor [weak self] in
                guard let self, self.streamGeneration == gen, self.isStreaming else { return }
                if let err {
                    self.statusText = "Send error: \(err.localizedDescription)"
                } else {
                    self.packetsSent += 1
                }
            }
        })
    }

    private func buildOSCPacket(address: String, floats: [Float]) -> Data {
        var data = Data()
        func appendPaddedString(_ s: String) {
            data.append(contentsOf: s.utf8)
            data.append(0)
            while data.count % 4 != 0 { data.append(0) }
        }
        appendPaddedString(address)
        appendPaddedString("," + String(repeating: "f", count: floats.count))
        for f in floats {
            var big = f.bitPattern.bigEndian
            withUnsafeBytes(of: &big) { data.append(contentsOf: $0) }
        }
        return data
    }

    func pause() {
        streamGeneration &+= 1
        timer?.invalidate(); timer = nil
        connection?.cancel()
        connection = nil
        isStreaming = false
        isConnReady = false
        statusText = "Streamer Standby"
        boundContext?.setPluginActive(id, isActive: false)
    }

    func resume() {}

}
