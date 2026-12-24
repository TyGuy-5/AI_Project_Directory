import Foundation

/// Host-injected bridge allowing JarvisModule to query SensorHubModule's 5 new physical sensors
/// while keeping JarvisModule independently buildable.
public struct PhysicalSensorBridge: Sendable {
    public let query: @MainActor @Sendable (_ sensorKey: String, _ args: String) async -> String
    public let stopAll: @MainActor @Sendable () -> Void

    public init(
        query: @escaping @MainActor @Sendable (_ sensorKey: String, _ args: String) async -> String,
        stopAll: @escaping @MainActor @Sendable () -> Void
    ) {
        self.query = query
        self.stopAll = stopAll
    }
}

@MainActor
struct PhysicalSensorBridgeTool: JarvisTool {
    let name = "phys"
    let description = "Query Sensor Hub's 57-instrument suite & physical sensors: edr, vib800, flicker, doppler, gamepad, ppg, snapshot, catalog (/phys <sensor>)"
    let usage = "/phys [edr|vib800|flicker|doppler|gamepad|ppg|snapshot|catalog|power|atomic|cellular|proximity|compute|all|stop]"

    weak var engine: JarvisEngine?

    func execute(args: String) async -> ToolResult {
        guard let bridge = engine?.physicalSensorBridge else {
            return ToolResult(
                success: false,
                output: "",
                error: "SensorHub physical bridge is only available when running inside AppLibraryHost."
            )
        }
        let parts = args.trimmingCharacters(in: .whitespacesAndNewlines)
            .split(separator: " ", maxSplits: 1, omittingEmptySubsequences: true)
        let key = parts.first.map(String.init) ?? "all"
        let rest = parts.count > 1 ? String(parts[1]) : ""

        // Pause Jarvis's local audio/vision sessions before duplex Doppler, Flicker, or PPG runs.
        if ["doppler", "radar", "velocity"].contains(key.lowercased()) {
            engine?.voiceService.stopListening()
            engine?.sensorSuite.audio.stop()
        } else if ["flicker", "pwm", "optical", "ppg", "heart", "hr", "bpm"].contains(key.lowercased()) {
            engine?.visionManager.stop()
            engine?.sensorSuite.optical.setMode(.off)
        }
        let report = await bridge.query(key, rest)
        return ToolResult(success: true, output: report)
    }
}
