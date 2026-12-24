import Foundation
import Darwin

/// Public cross-module facade allowing AppLibraryHost (and J.A.R.V.I.S.) to sample
/// SensorHubModule's full 57-instrument suite and physical sensor plugins without exposing internal SensorHub types.
@MainActor
public final class SensorHubPhysicalBridge {
    public static let shared = SensorHubPhysicalBridge()

    private let context = SharedSensorContext()
    private let displayEDR = DisplayEDRPlugin()
    private let gamepadIMU = GamepadIMUPlugin()
    private let batchedFFT = BatchedVibrationFFTPlugin()
    private let dopplerRadar = DopplerVelocimeterPlugin()
    private let opticalFlicker = OpticalFlickerPlugin()
    private let ppgHeartRate = PPGHeartRatePlugin()
    private var appEnv: AppEnvironment?

    private init() {
        displayEDR.pause()
    }

    private func ensureEnv() -> AppEnvironment {
        if let appEnv { return appEnv }
        let created = AppEnvironment()
        appEnv = created
        return created
    }

    public func stopAll() {
        displayEDR.pause()
        gamepadIMU.pause()
        batchedFFT.pause()
        dopplerRadar.pause()
        opticalFlicker.pause()
        ppgHeartRate.pause()
        appEnv?.registry.pauseAll()
        context.releaseResources(matching: Set(HardwareResource.allCases))
    }

    public func query(sensor key: String, args: String = "") async -> String {
        let lower = key.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let wantsStop = args.lowercased().contains("stop")
        if wantsStop || lower == "stop" {
            stopAll()
            return "All Sensor Hub physical sensor pipelines stopped and hardware leases released."
        }

        switch lower {
        case "edr", "display", "xdr":
            return await sampleEDR()
        case "gamepad", "controller", "dualsense":
            return await sampleGamepad()
        case "vib800", "batched", "fft800":
            return await sampleBatchedFFT()
        case "doppler", "radar", "velocity":
            return await sampleDoppler()
        case "flicker", "pwm", "optical":
            return await sampleOpticalFlicker()
        case "ppg", "heart", "hr", "bpm":
            return await samplePPG()
        case "catalog", "list", "instruments":
            return catalogSummary()
        case "snapshot", "telemetry":
            return await liveTelemetrySnapshot()
        case "power", "battery", "pmu":
            return powerSummary()
        case "atomic", "clock":
            return atomicSummary()
        case "cellular", "network", "ip":
            return cellularSummary()
        case "proximity":
            return proximitySummary()
        case "compute", "cpu", "promotion":
            return computeSummary()
        default:
            let edr = await sampleEDR()
            let pad = await sampleGamepad()
            let vib = await sampleBatchedFFT()
            let snap = await liveTelemetrySnapshot()
            let count = ensureEnv().registry.descriptors.count
            return """
            ── Sensor Hub Physical Bridge (\(count) Instruments) ──
            \(snap)
            \(edr)
            \(pad)
            \(vib)
            • Additional probes: `/phys doppler` (19.5 kHz CW radar), `/phys flicker` (camera PWM), `/phys ppg` (optical heart rate), `/phys catalog` (all \(count) instruments).
            """
        }
    }

    private func catalogSummary() -> String {
        let descriptors = ensureEnv().registry.descriptors
        var grouped: [InstrumentCategory: [InstrumentDescriptor]] = [:]
        for d in descriptors {
            grouped[d.category, default: []].append(d)
        }
        var lines: [String] = ["── Sensor Hub Catalog (\(descriptors.count) Instruments) ──"]
        for cat in InstrumentCategory.allCases {
            let items = grouped[cat] ?? []
            guard !items.isEmpty else { continue }
            let names = items.map(\.title).joined(separator: ", ")
            lines.append("• \(cat.rawValue) (\(items.count)): \(names)")
        }
        return lines.joined(separator: "\n")
    }

    private func liveTelemetrySnapshot() async -> String {
        let env = ensureEnv()
        env.motion.start()
        try? await Task.sleep(for: .milliseconds(150))
        let s = env.makeCurrentTelemetrySample()
        let locStr: String
        if let lat = s.lat, let lon = s.lon {
            locStr = String(format: "%.5f, %.5f (Alt %.1f m)", lat, lon, s.altM ?? 0)
        } else {
            locStr = "No GNSS fix"
        }
        let baroStr = s.pressureHPa.map { String(format: "%.1f hPa", $0) } ?? "--"
        let totalGStr = s.totalG.map { String(format: "%.2f g", $0) } ?? "--"
        let magStr = s.magUT.map { String(format: "%.1f µT", $0) } ?? "--"
        return """
        ── Sensor Hub Live Telemetry ──
        • Battery: \(s.batteryPct)% | CPU: \(String(format: "%.1f%%", s.cpuPct)) | Display: \(Int(s.liveHz)) Hz
        • GNSS: \(locStr) | Barometer: \(baroStr)
        • IMU: \(totalGStr) | Mag: \(magStr) | Local IP: \(env.cellular.localIPv4)
        """
    }

    private func powerSummary() -> String {
        let p = ensureEnv().power
        let watts = p.netWatts.map { String(format: "%+.2f W", $0) } ?? "N/A"
        return "── Power & Thermal ──\n• Battery: \(p.batteryPercent)% (\(p.batteryStateText)) | Thermal: \(p.thermalStateText) | Net: \(watts)"
    }

    private func atomicSummary() -> String {
        let at = ensureEnv().atomicTime
        return String(format: "── Atomic Clock ──\n• Sync: %@ | Offset: %+.1f ms | RTT: %.1f ms", at.syncStatus, at.offsetMs, at.roundTripMs)
    }

    private func cellularSummary() -> String {
        let c = ensureEnv().cellular
        return "── Network & Cellular ──\n• Local IPv4: \(c.localIPv4) | Interface: \(c.activeInterface)"
    }

    private func proximitySummary() -> String {
        let px = ensureEnv().proximity
        return "── Optical Proximity ──\n• Near Face/Object: \(px.isNear ? "YES" : "NO") | Monitoring: \(px.isEnabled ? "ACTIVE" : "IDLE")"
    }

    private func computeSummary() -> String {
        let cp = ensureEnv().compute
        return String(format: "── Compute & ProMotion ──\n• CPU: %.1f%% | Refresh: %d Hz | Downlink: %.1f KB/s", cp.totalCPUPct, cp.liveRefreshHz, cp.netDownKBps)
    }

    private func samplePPG() async -> String {
        ppgHeartRate.start(context: context)
        for _ in 0..<22 {
            try? await Task.sleep(for: .milliseconds(200))
            if ppgHeartRate.bpm != nil && ppgHeartRate.rmssdMs != nil { break }
        }
        let bpmText = ppgHeartRate.bpm.map { "\($0) BPM" } ?? "Measuring (place fingertip over rear camera & flash)"
        let hrvText = ppgHeartRate.rmssdMs.map { String(format: "RMSSD %.1f ms", $0) } ?? "HRV pending"
        let status = ppgHeartRate.statusText
        ppgHeartRate.pause()
        return "── Optical PPG Heart Rate ──\n• Status: \(status)\n• Heart Rate: \(bpmText) | \(hrvText)"
    }

    private func sampleEDR() async -> String {
        displayEDR.start()
        try? await Task.sleep(for: .milliseconds(120))
        let cur = Double(displayEDR.currentHeadroom)
        let pot = Double(displayEDR.potentialHeadroom)
        let curEV = Darwin.log2(Swift.max(1.0, cur))
        let potEV = Darwin.log2(Swift.max(1.0, pot))
        let bri = displayEDR.brightnessPct
        let gamut = displayEDR.colorGamutText
        displayEDR.pause()
        return String(
            format: "── XDR EDR Display Headroom ──\n• Live EDR: %.2fx (+%.2f EV) | Max: %.2fx (+%.2f EV)\n• Brightness: %d%% | Gamut: %@",
            cur, curEV, pot, potEV, bri, gamut
        )
    }

    private func sampleGamepad() async -> String {
        gamepadIMU.refreshControllers()
        gamepadIMU.start(context: context)
        guard gamepadIMU.isStreaming else {
            return "── Remote Gamepad 6-Axis IMU ──\n• \(gamepadIMU.statusText)"
        }
        try? await Task.sleep(for: .milliseconds(350))
        let report = String(
            format: "── Remote Gamepad 6-Axis IMU (%@) ──\n• User Accel: %.3f g | Gyro: %.2f rad/s\n• Tilt: Pitch %+.1f° | Roll %+.1f°",
            gamepadIMU.controllerName,
            gamepadIMU.userAccelG,
            gamepadIMU.gyroMagRadS,
            gamepadIMU.pitchDeg,
            gamepadIMU.rollDeg
        )
        gamepadIMU.pause()
        return report
    }

    private func sampleBatchedFFT() async -> String {
        guard batchedFFT.isSupported else {
            return "── 800 Hz Batched Vibration FFT ──\n• Hardware status: CMBatchedSensorManager accelerometer unavailable on iPhone (watchOS 10+)."
        }
        batchedFFT.start(context: context)
        try? await Task.sleep(for: .milliseconds(1500))
        let report = String(
            format: "── 800 Hz Batched Vibration FFT ──\n• Rate: %.0f Hz | Peak: %.1f Hz (%.0f RPM)\n• Peak Amp: %.4f g | RMS: %.4f g",
            batchedFFT.effectiveRateHz,
            batchedFFT.dominantHz,
            batchedFFT.peakRPM,
            batchedFFT.peakAmpG,
            batchedFFT.rmsG
        )
        batchedFFT.pause()
        return report
    }

    private func sampleDoppler() async -> String {
        dopplerRadar.start(context: context)
        try? await Task.sleep(for: .milliseconds(1200))
        let report = String(
            format: "── Acoustic CW Doppler Radar (%.1f kHz) ──\n• Status: %@\n• Signed Velocity: %+.2f m/s (Δf %+.1f Hz) | Peak: %.2f m/s",
            dopplerRadar.carrierFreqHz / 1000.0,
            dopplerRadar.statusText,
            dopplerRadar.velocityMps,
            dopplerRadar.dopplerShiftHz,
            dopplerRadar.peakVelocityMps
        )
        dopplerRadar.pause()
        return report
    }

    private func sampleOpticalFlicker() async -> String {
        opticalFlicker.start(context: context)
        try? await Task.sleep(for: .milliseconds(1200))
        let report = opticalFlicker.bridgeSummary
        opticalFlicker.pause()
        return report
    }
}
