import Foundation
import CoreLocation

// MARK: - 1. Atomic Time, Solar & Lunar Telemetry (/atomic)

@MainActor
struct AtomicTimeTool: JarvisTool {
    let name = "atomic"
    let description = "SNTP atomic clock sync, offset/RTT, solar elevation/azimuth & lunar phase"
    let usage = "/atomic"
    let suite: SensorSuiteCoordinator

    func execute(args: String) async -> ToolResult {
        let at = suite.atomicTime
        let loc = suite.location
        let df = DateFormatter()
        df.dateFormat = "yyyy-MM-dd HH:mm:ss.SSS zzz"

        var lines: [String] = [
            "── Atomic Time & Ephemeris ──",
            "• Atomic Clock: \(df.string(from: at.atomicDate))",
            String(format: "• SNTP Sync: %@ (Offset: %+.1f ms | RTT: %.1f ms | Stratum %d)",
                   at.isSynced ? "LOCKED" : at.syncStatus, at.offsetMs, at.roundTripMs, at.stratum)
        ]

        if let sol = loc.solarPosition {
            lines.append(String(format: "• Solar Position: Azimuth %.1f° | Elevation %.1f° (%@)",
                                sol.azimuthDeg, sol.elevationDeg, sol.phaseLabel))
        } else {
            lines.append("• Solar Position: Awaiting GNSS coordinates for local elevation/azimuth.")
        }

        let moon = loc.moonTelemetry
        lines.append(String(format: "• Lunar Phase: %@ (%.0f%% Illuminated | Age %.1f days)",
                            moon.phaseName, moon.illuminationPct, moon.ageDays))
        return ToolResult(success: true, output: lines.joined(separator: "\n"))
    }
}

// MARK: - 2. Power & PMU Wattage Telemetry (/power)

@MainActor
struct PowerTelemetryTool: JarvisTool {
    let name = "power"
    let description = "Battery charge state, live PMU wattage, voltage/amperage & time remaining"
    let usage = "/power"
    let suite: SensorSuiteCoordinator

    func execute(args: String) async -> ToolResult {
        let p = suite.power
        var lines: [String] = [
            "── Power & PMU Wattage ──",
            "• Device: \(p.deviceModelName) (\(String(format: "%.2f", p.ratedBatteryWh)) Wh rated)",
            "• Battery: \(p.batteryPercent)% — \(p.batteryStateText)\(p.isLowPowerMode ? " [LOW POWER]" : "")",
            "• PMU Probe: \(p.pmuAccessMode)"
        ]
        if let w = p.netWatts {
            lines.append(String(format: "• Net Power: %+.2f W", w))
        } else if let est = p.estimatedUpperBoundW {
            lines.append(String(format: "• Estimated Draw: ~%.2f W (%@)", est, p.estimatedTimeRemainingText))
        }
        if let v = p.voltageV, let a = p.amperageA {
            lines.append(String(format: "• Bus: %.2f V | %+.2f A", v, a))
        }
        if let cycles = p.cycleCount {
            lines.append("• Cycle Count: \(cycles)")
        }
        return ToolResult(success: true, output: lines.joined(separator: "\n"))
    }
}

// MARK: - 3. Thermal & GPS-Matched Ambient Weather (/weather)

@MainActor
struct ThermalWeatherTool: JarvisTool {
    let name = "weather"
    let description = "Silicon thermal envelope & GPS-matched ambient air temp, humidity, pressure"
    let usage = "/weather [c|f]"
    let suite: SensorSuiteCoordinator

    func execute(args: String) async -> ToolResult {
        let temp = suite.temperature
        let power = suite.power
        let loc = suite.location

        let lower = args.lowercased().trimmingCharacters(in: .whitespaces)
        if lower == "f" || lower == "fahrenheit" { temp.useFahrenheit = true }
        if lower == "c" || lower == "celsius" { temp.useFahrenheit = false }

        if temp.ambientTempC == nil, let lat = loc.latitude, let lon = loc.longitude {
            temp.fetchLocalAmbientTemperature(lat: lat, lon: lon)
            try? await Task.sleep(for: .milliseconds(900))
        }

        func fmt(_ c: Double?) -> String {
            guard let c else { return "--" }
            return temp.useFahrenheit
                ? String(format: "%.1f°F", c * 9.0 / 5.0 + 32.0)
                : String(format: "%.1f°C", c)
        }

        var lines: [String] = [
            "── Thermal & Ambient Environment ──",
            "• Silicon Thermal State: \(power.thermalStateText)"
        ]
        if let batC = power.batteryTempC {
            lines.append("• Internal Battery Probe: \(fmt(batC))")
        }
        if temp.ambientTempC != nil {
            lines.append("• Local Air Temp: \(fmt(temp.ambientTempC)) (Feels Like \(fmt(temp.apparentTempC)))")
            lines.append(String(format: "• Dew Point: %@ | Humidity: %.0f%% | Station Pressure: %.1f hPa",
                                fmt(temp.dewPointC), temp.relativeHumidityPct ?? 0, temp.stationPressureHPa ?? 0))
        } else {
            lines.append("• Ambient Weather: \(temp.ambientStatusText)")
        }
        return ToolResult(success: true, output: lines.joined(separator: "\n"))
    }
}

// MARK: - 4. Dual-Frequency GNSS & Compass (/gps)

@MainActor
struct GNSSTool: JarvisTool {
    let name = "gps"
    let description = "Dual-frequency L1+L5 GNSS coordinates, altitude, speed & True/Magnetic heading"
    let usage = "/gps"
    let suite: SensorSuiteCoordinator

    func execute(args: String) async -> ToolResult {
        let loc = suite.location
        guard let lat = loc.latitude, let lon = loc.longitude else {
            return ToolResult(
                success: true,
                output: "── GNSS & Compass ──\n• Status: Awaiting GNSS lock (Authorization: \(loc.authorizationStatus.rawValue)). Ensure Location Services are permitted."
            )
        }

        let place = [loc.resolvedCity, loc.resolvedState, loc.resolvedCountryCode]
            .compactMap { $0 }.joined(separator: ", ")

        var lines: [String] = [
            "── Dual-Frequency GNSS & Compass ──",
            String(format: "• Coordinates: %.6f°, %.6f°", lat, lon)
        ]
        if !place.isEmpty { lines.append("• Locality: \(place)") }
        if let alt = loc.altitudeMeters {
            lines.append(String(format: "• MSL Altitude: %.1f m (±%.1f m V / ±%.1f m H)",
                                alt, loc.verticalAccuracyM ?? 0, loc.horizontalAccuracyM ?? 0))
        }
        if let spd = loc.speedMps {
            lines.append(String(format: "• Ground Speed: %.2f m/s (%.1f mph)", max(0, spd), max(0, spd) * 2.23694))
        }
        if let th = loc.trueHeadingDeg, let mh = loc.magneticHeadingDeg {
            lines.append(String(format: "• Compass: %.1f° True | %.1f° Magnetic", th, mh))
        }
        return ToolResult(success: true, output: lines.joined(separator: "\n"))
    }
}

// MARK: - 5. Satellite Link & Orbital Radar (/sat)

@MainActor
struct SatelliteRadarTool: JarvisTool {
    let name = "sat"
    let description = "iPhone satellite link readiness & overhead LEO/MEO orbital aiming radar"
    let usage = "/sat"
    let suite: SensorSuiteCoordinator

    func execute(args: String) async -> ToolResult {
        suite.refreshSatelliteGeometry()
        let sat = suite.satellite
        var lines: [String] = [
            "── Satellite Link & Orbital Radar ──",
            "• Hardware: \(sat.hardwareModelLabel) — Satellite Capable: \(sat.hardwareSupportsSatellite ? "YES (Globalstar LEO)" : "NO")",
            "• Status: \(sat.statusText)"
        ]
        if let target = sat.primaryTarget {
            lines.append(String(format: "• Primary Target: %@ (Az %.0f° | El %.0f° | Aligned: %@)",
                                target.name, target.azimuthDeg, target.elevationDeg,
                                sat.isAlignedWithTarget ? "LOCKED" : "OFF-AXIS"))
        }
        for s in sat.trackedSatellites.prefix(4) {
            lines.append(String(format: "  - %@ [%@]: Az %.0f° El %.0f°", s.name, s.constellation, s.azimuthDeg, s.elevationDeg))
        }
        return ToolResult(success: true, output: lines.joined(separator: "\n"))
    }
}

// MARK: - 6. Dual-Axis Spirit Level (/level)

@MainActor
struct SpiritLevelTool: JarvisTool {
    let name = "level"
    let description = "20 Hz dual-axis spirit level & inclinometer (/level [zero|reset])"
    let usage = "/level [zero|reset]"
    let suite: SensorSuiteCoordinator

    func execute(args: String) async -> ToolResult {
        let m = suite.motion
        let lower = args.lowercased().trimmingCharacters(in: .whitespaces)
        if lower == "zero" || lower == "calibrate" {
            m.calibrateLevelZero()
            return ToolResult(success: true, output: "Spirit level zero-reference calibrated to current attitude.")
        }
        if lower == "reset" {
            m.resetLevelCalibration()
            return ToolResult(success: true, output: "Spirit level zero-calibration reset to factory horizon.")
        }
        let isLevel = m.combinedTiltDeg < 0.8
        let report = String(
            format: """
            ── Dual-Axis Spirit Level ──
            • Pitch: %+.2f° | Roll: %+.2f°
            • Combined Tilt: %.2f° (%@)
            """,
            m.calibratedPitchDeg, m.calibratedRollDeg, m.combinedTiltDeg,
            isLevel ? "LEVEL" : "INCLINED"
        )
        return ToolResult(success: true, output: report)
    }
}

// MARK: - 7. Barometer, EMF Magnetometer & Pedometer (/baro)

@MainActor
struct BarometerEMFTool: JarvisTool {
    let name = "baro"
    let description = "Barometric pressure, relative altitude, 3-axis EMF magnetometer & pedometer"
    let usage = "/baro"
    let suite: SensorSuiteCoordinator

    func execute(args: String) async -> ToolResult {
        let m = suite.motion
        var lines: [String] = ["── Barometer, EMF & Pedometer ──"]
        if let p = m.pressureKPa {
            lines.append(String(format: "• Barometric Pressure: %.2f hPa (%.3f kPa)", p * 10.0, p))
        } else {
            lines.append("• Barometric Pressure: Sampling / unavailable on Simulator")
        }
        if let rel = m.relativeAltitudeM {
            lines.append(String(format: "• Relative Altitude Δ: %+.2f m", rel))
        }
        lines.append(String(format: "• Magnetometer EMF: |B| = %.1f µT (X: %.1f  Y: %.1f  Z: %.1f)",
                            m.magMagnitudeUT, m.magX, m.magY, m.magZ))
        if let steps = m.stepCount {
            lines.append(String(format: "• Pedometer: %d steps (%.0f m)", steps, m.distanceMeters ?? 0))
        }
        return ToolResult(success: true, output: lines.joined(separator: "\n"))
    }
}

// MARK: - 8. AirPods Spatial IMU (/airpods)

@MainActor
struct AirPodsIMUTool: JarvisTool {
    let name = "airpods"
    let description = "Stream 9-axis spatial head IMU from paired AirPods Pro/Max (/airpods [start|stop])"
    let usage = "/airpods [start|stop]"
    let suite: SensorSuiteCoordinator

    func execute(args: String) async -> ToolResult {
        let hp = suite.headphone
        let lower = args.lowercased().trimmingCharacters(in: .whitespaces)
        if lower == "stop" {
            hp.stop()
            return ToolResult(success: true, output: "AirPods spatial IMU stream stopped.")
        }
        if lower == "start" || !hp.isActive {
            hp.start()
            try? await Task.sleep(for: .milliseconds(250))
        }
        if !hp.isAvailable {
            return ToolResult(success: true, output: "── AirPods Spatial IMU ──\n• \(hp.statusText)")
        }
        return ToolResult(
            success: true,
            output: String(
                format: "── AirPods Spatial IMU ──\n• Status: %@\n• Head Attitude: Pitch %.1f° | Roll %.1f° | Yaw %.1f°\n• Head Accel: %.3fg",
                hp.statusText, hp.headPitchDeg, hp.headRollDeg, hp.headYawDeg, hp.headAccelG
            )
        )
    }
}

// MARK: - 9. Acoustic FFT, Lock-In & Tuner (/audio)

@MainActor
struct AcousticTool: JarvisTool {
    let name = "audio"
    let description = "4096-pt vDSP FFT spectrum, SPL dB, dominant frequency & tuner (/audio [start|stop])"
    let usage = "/audio [start|stop]"
    let suite: SensorSuiteCoordinator

    func execute(args: String) async -> ToolResult {
        let a = suite.audio
        let lower = args.lowercased().trimmingCharacters(in: .whitespaces)
        if lower == "stop" {
            a.stop()
            return ToolResult(success: true, output: "Acoustic FFT analyzer stopped.")
        }
        if !a.isActive {
            a.start()
            try? await Task.sleep(for: .milliseconds(350))
        }
        var lines: [String] = [
            "── Acoustic FFT & Telemetry ──",
            "• Route: In: \(a.inputPortName) | Out: \(a.outputPortName) (\(a.sampleRateHz) Hz)",
            String(format: "• Loudness: %.1f dB SPL (RMS %.1f dBFS | Peak %.1f dBFS)", a.estimatedSPL, a.rmsDBFS, a.peakDBFS),
            String(format: "• Dominant Freq: %.1f Hz | Centroid: %.1f Hz", a.dominantFrequencyHz, a.spectralCentroidHz)
        ]
        if a.tunerHasSignal {
            lines.append(String(format: "• Tuner: %@%d (%+.0f cents @ %.1f Hz)",
                                a.tunerNoteName, a.tunerOctave, a.tunerCents, a.tunerLockedFreqHz))
        }
        if !a.topPeaks.isEmpty {
            let peaks = a.topPeaks.prefix(3).map { String(format: "%.0f Hz (%.1f dBFS)", $0.frequencyHz, $0.dbFS) }.joined(separator: ", ")
            lines.append("• Top Harmonics: \(peaks)")
        }
        return ToolResult(success: true, output: lines.joined(separator: "\n"))
    }
}

// MARK: - 10. Taptic Resonance Lab (/taptic)

@MainActor
struct TapticTool: JarvisTool {
    let name = "taptic"
    let description = "Fire Taptic Engine pulses, patterns, or resonance sweep (/taptic [pulse|sweep|heartbeat|alarm|sos])"
    let usage = "/taptic [pulse|sweep|heartbeat|alarm|sos]"
    let suite: SensorSuiteCoordinator

    func execute(args: String) async -> ToolResult {
        let t = suite.taptic
        guard t.isSupported else {
            return ToolResult(success: true, output: "Taptic Engine hardware unavailable in Simulator.")
        }
        let lower = args.lowercased().trimmingCharacters(in: .whitespaces)
        switch lower {
        case "sweep":
            t.fireResonanceSweep()
            return ToolResult(success: true, output: "Taptic resonance frequency sweep initiated (\(String(format: "%.1f", t.sweepDurationSec))s).")
        case "heartbeat":
            t.firePattern(.heartbeat)
            return ToolResult(success: true, output: "Taptic pattern fired: Heartbeat.")
        case "double":
            t.firePattern(.doubleClick)
            return ToolResult(success: true, output: "Taptic pattern fired: Double Click.")
        case "geiger":
            t.firePattern(.geigerBurst)
            return ToolResult(success: true, output: "Taptic pattern fired: Geiger Burst.")
        case "ramp":
            t.firePattern(.rampUp)
            return ToolResult(success: true, output: "Taptic pattern fired: Torque Ramp.")
        case "sos":
            t.firePattern(.morseSOS)
            return ToolResult(success: true, output: "Taptic pattern fired: Morse SOS.")
        default:
            t.fireTransientPulse()
            return ToolResult(success: true, output: "Taptic transient pulse fired (Intensity \(Int(t.intensity * 100))%, Sharpness \(Int(t.sharpness * 100))%).")
        }
    }
}

// MARK: - 11. CPU, ProMotion & Network Speed Test (/net)

@MainActor
struct NetworkSpeedTool: JarvisTool {
    let name = "net"
    let description = "Per-core CPU, ProMotion Hz, IP/cellular & active speed test (/net [speedtest])"
    let usage = "/net [speedtest]"
    let suite: SensorSuiteCoordinator

    func execute(args: String) async -> ToolResult {
        let s = suite.sysRadio
        let st = suite.speedTest
        let lower = args.lowercased().trimmingCharacters(in: .whitespaces)

        if lower.contains("speed") || lower.contains("test") {
            if !st.isRunning {
                st.runSpeedTest()
                for _ in 0..<25 {
                    try? await Task.sleep(for: .milliseconds(300))
                    if !st.isRunning { break }
                }
            }
            if let r = st.lastResult {
                return ToolResult(
                    success: true,
                    output: String(
                        format: "── Network Speed Benchmark ──\n• Profile: %@\n• Throughput: %.2f Mbps (%.2f MB/s)\n• Latency: %.0f ms (Jitter %.0f ms) | Payload: %.1f KB",
                        r.fileType.rawValue, r.downloadMbps, r.downloadMBps, r.latencyMs, r.jitterMs, Double(r.bytesTransferred) / 1024.0
                    )
                )
            }
            return ToolResult(success: true, output: "Network speed benchmark status: \(st.statusText)")
        }

        let cores = s.perCoreCPU.enumerated().map { "C\($0.offset):\(Int($0.element))%" }.joined(separator: " ")
        let lines = [
            "── Silicon, Display & Network ──",
            String(format: "• Total CPU: %.1f%% (%@)", s.totalCPUPct, cores.isEmpty ? "sampling" : cores),
            String(format: "• RAM: %.2f / %.2f GB | Free Storage: %.1f GB | Up: %@",
                   s.ramUsedGB, s.ramTotalGB, s.freeStorageGB, s.systemUptimeText),
            "• ProMotion Display: \(s.liveRefreshHz) Hz (Max \(s.maxRefreshHz) Hz) | Brightness \(s.brightnessPct)%",
            "• Network: \(s.activeInterface) | IPv4: \(s.localIPv4) | Cell: \(s.cellularRadio)",
            String(format: "• Live Traffic: ↓ %.1f KB/s | ↑ %.1f KB/s", s.netDownKBps, s.netUpKBps)
        ]
        return ToolResult(success: true, output: lines.joined(separator: "\n"))
    }
}

// MARK: - 12. Bluetooth 5.3 RSSI Scanner (/ble)

@MainActor
struct BLEScannerTool: JarvisTool {
    let name = "ble"
    let description = "Scan nearby Bluetooth 5.3 peripherals and RSSI (/ble [stop])"
    let usage = "/ble [stop]"
    let suite: SensorSuiteCoordinator

    func execute(args: String) async -> ToolResult {
        let s = suite.sysRadio
        if args.lowercased().trimmingCharacters(in: .whitespaces) == "stop" {
            s.stopBLEScan()
            return ToolResult(success: true, output: "Bluetooth 5.3 scanner stopped.")
        }
        if !s.isScanningBLE {
            s.toggleBLEScan()
            try? await Task.sleep(for: .milliseconds(1200))
        }
        if s.bleDevices.isEmpty {
            return ToolResult(success: true, output: "── BLE 5.3 Scanner ──\n• Status: \(s.bleStatusText) (0 peripherals cached yet)")
        }
        let rows = s.bleDevices.prefix(10).map { d in
            "  • \(d.name) | RSSI: \(d.rssi) dBm"
        }
        return ToolResult(success: true, output: "── BLE 5.3 Scanner (\(s.bleDevices.count) found) ──\n" + rows.joined(separator: "\n"))
    }
}

// MARK: - 13. Bonjour / Matter / Thread LAN Radar (/lan)

@MainActor
struct LANRadarTool: JarvisTool {
    let name = "lan"
    let description = "Discover Bonjour, Matter & Thread mDNS services on local LAN (/lan [stop])"
    let usage = "/lan [stop]"
    let suite: SensorSuiteCoordinator

    func execute(args: String) async -> ToolResult {
        let s = suite.sysRadio
        if args.lowercased().trimmingCharacters(in: .whitespaces) == "stop" {
            s.stopLANRadar()
            return ToolResult(success: true, output: "Bonjour LAN radar stopped.")
        }
        if !s.isBrowsingLAN {
            s.toggleLANRadar()
            try? await Task.sleep(for: .milliseconds(1000))
        }
        if s.lanServices.isEmpty {
            return ToolResult(success: true, output: "── Bonjour / Matter / Thread LAN Radar ──\n• Browsing local network... (0 services resolved yet)")
        }
        let rows = s.lanServices.prefix(12).map { "  • \($0.name) [\($0.serviceType)]" }
        return ToolResult(success: true, output: "── LAN Services (\(s.lanServices.count)) ──\n" + rows.joined(separator: "\n"))
    }
}

// MARK: - 14. GPS-Matched Local Broadcast Radio (/radio)

@MainActor
struct LocalRadioTool: JarvisTool {
    let name = "radio"
    let description = "Scan & play GPS-matched local broadcast radio streams (/radio [play N|stop])"
    let usage = "/radio [play N|stop]"
    let suite: SensorSuiteCoordinator

    func execute(args: String) async -> ToolResult {
        let r = suite.radioScanner
        let loc = suite.location
        let lower = args.lowercased().trimmingCharacters(in: .whitespaces)
        if lower == "stop" {
            r.stopPlayback()
            return ToolResult(success: true, output: "Radio stream playback stopped.")
        }
        if lower.hasPrefix("play ") {
            let idxStr = lower.replacingOccurrences(of: "play ", with: "").trimmingCharacters(in: .whitespaces)
            if let idx = Int(idxStr), idx >= 1, idx <= r.stations.count {
                let st = r.stations[idx - 1]
                r.togglePlay(st)
                return ToolResult(success: true, output: "Streaming local broadcast: \(st.name) (\(st.tags)).")
            }
        }
        r.scanNearbyStations(lat: loc.latitude, lon: loc.longitude, countryCode: loc.resolvedCountryCode, state: loc.resolvedState)
        try? await Task.sleep(for: .milliseconds(1200))
        if r.stations.isEmpty {
            return ToolResult(success: true, output: "── Local Broadcast Radio ──\n• \(r.statusText)")
        }
        let rows = r.stations.prefix(8).enumerated().map { idx, st in
            "  [\(idx + 1)] \(st.name) — \(st.tags)"
        }
        return ToolResult(success: true, output: "── Local Broadcast Radio (\(r.stations.count) stations) ──\n" + rows.joined(separator: "\n") + "\nUse `/radio play 1` to stream.")
    }
}

// MARK: - 15. Optical Torch, Strobe & Morse Code (/torch)

@MainActor
struct TorchMorseTool: JarvisTool {
    let name = "torch"
    let description = "Control LED torch dimmer, strobe Hz & Morse transmitter (/torch [on|off|0-100|strobe Hz|morse TEXT])"
    let usage = "/torch [on|off|50|strobe 8|morse SOS]"
    let suite: SensorSuiteCoordinator

    func execute(args: String) async -> ToolResult {
        let f = suite.flashlight
        guard f.isHardwareAvailable else {
            return ToolResult(success: true, output: "Optical LED torch hardware unavailable in Simulator.")
        }
        let trimmed = args.trimmingCharacters(in: .whitespacesAndNewlines)
        let lower = trimmed.lowercased()

        if lower == "off" || lower == "stop" {
            f.stopAll()
            return ToolResult(success: true, output: "Optical torch, strobe, and Morse transmitter secured.")
        }
        if lower == "on" {
            if !f.isTorchOn { f.toggleTorch() }
            return ToolResult(success: true, output: "LED torch engaged at \(Int(f.brightness * 100))%.")
        }
        if lower.hasPrefix("strobe") {
            let hzStr = lower.replacingOccurrences(of: "strobe", with: "").trimmingCharacters(in: .whitespaces)
            if let hz = Double(hzStr), hz >= 1, hz <= 20 { f.strobeHz = hz }
            if !f.isStrobeActive { f.toggleStrobe() }
            return ToolResult(success: true, output: String(format: "Optical strobe active at %.1f Hz.", f.strobeHz))
        }
        if lower.hasPrefix("morse") {
            let msg = String(trimmed.dropFirst(5)).trimmingCharacters(in: .whitespaces)
            f.toggleMorse(presetText: msg.isEmpty ? "SOS" : msg)
            return ToolResult(success: true, output: "Transmitting optical Morse code: \"\(f.morseMessage)\" at \(Int(f.morseWPM)) WPM.")
        }
        if let pct = Double(lower), pct >= 1, pct <= 100 {
            f.brightness = pct / 100.0
            if !f.isTorchOn { f.toggleTorch() }
            return ToolResult(success: true, output: "LED torch calibrated to \(Int(pct))%.")
        }
        f.toggleTorch()
        return ToolResult(success: true, output: "LED torch \(f.isTorchOn ? "engaged (\(Int(f.brightness * 100))%)" : "off").")
    }
}

// MARK: - 16. LiDAR Depth & Photometric Lux Meter (/lidar)

@MainActor
struct LiDARTool: JarvisTool {
    let name = "lidar"
    let description = "LiDAR depth rangefinder & 4-lens Lux/Kelvin/EV100 meter (/lidar [start|lux|stop])"
    let usage = "/lidar [start|lux|stop]"
    let suite: SensorSuiteCoordinator

    func execute(args: String) async -> ToolResult {
        let opt = suite.optical
        let lower = args.lowercased().trimmingCharacters(in: .whitespaces)
        if lower == "stop" || lower == "off" {
            opt.setMode(.off)
            return ToolResult(success: true, output: "Optical LiDAR / Photometer pipeline stopped.")
        }
        if lower == "lux" || lower == "light" {
            opt.setMode(.photometerSweep)
            try? await Task.sleep(for: .milliseconds(600))
        } else if lower == "start" || opt.mode == .off {
            opt.setMode(.lidarAR)
            try? await Task.sleep(for: .milliseconds(700))
        }

        var lines: [String] = [
            "── LiDAR & Photometric Telemetry ──",
            "• Mode: \(opt.mode.rawValue) — \(opt.statusText)"
        ]
        if let c = opt.centerDistanceM {
            lines.append(String(format: "• LiDAR Range: Center %.2f m (Min %.2f m | Max %.2f m)",
                                c, opt.minDistanceM ?? c, opt.maxDistanceM ?? c))
        }
        if let wide = opt.lensReadings["back-wide"] {
            lines.append(String(format: "• Main Photometer: %.0f Lux (%.1f fc) | EV100 %.1f | %.0f K",
                                wide.lux, wide.footCandles, wide.ev100, wide.kelvin))
        } else if let arLux = opt.arAmbientLumens {
            lines.append(String(format: "• AR Ambient: %.0f lm | %.0f K", arLux, opt.arColorTempKelvin ?? 5500))
        }
        return ToolResult(success: true, output: lines.joined(separator: "\n"))
    }
}

// MARK: - 17. 13.56 MHz NFC / HF RFID Scanner (/nfc)

@MainActor
struct NFCTool: JarvisTool {
    let name = "nfc"
    let description = "Initiate 13.56 MHz NFC / HF RFID tag reader session"
    let usage = "/nfc"
    let suite: SensorSuiteCoordinator

    func execute(args: String) async -> ToolResult {
        let nfc = suite.nfcRfid
        guard nfc.isHardwareAvailable else {
            return ToolResult(success: true, output: "── 13.56 MHz NFC / RFID ──\n• \(nfc.statusText)")
        }
        nfc.startRFIDTagScan()
        return ToolResult(success: true, output: "13.56 MHz NFC reader session initiated. Hold iPhone top edge near tag.")
    }
}

// MARK: - 18. Multi-Sensor Black-Box Snapshot (/snapshot)

@MainActor
struct TelemetrySnapshotTool: JarvisTool {
    let name = "snapshot"
    let description = "Capture an instant multi-sensor JSON telemetry snapshot to local Logs"
    let usage = "/snapshot [tag]"
    let suite: SensorSuiteCoordinator

    func execute(args: String) async -> ToolResult {
        let tag = args.trimmingCharacters(in: .whitespacesAndNewlines)
        if let url = suite.sharedContext.captureInstantSnapshot(tag: tag.isEmpty ? "jarvis_snapshot" : tag) {
            suite.logLibrary.refreshFiles()
            return ToolResult(success: true, output: "Multi-sensor telemetry snapshot saved to:\n`\(url.lastPathComponent)`")
        }
        return ToolResult(success: false, output: "", error: "Failed to write telemetry snapshot.")
    }
}

// MARK: - 19. Expansion Instrument Catalog & Layout Manager (/instruments)

@MainActor
struct InstrumentsCatalogTool: JarvisTool {
    let name = "instruments"
    let description = "List all 51 instruments, apply Sensor Hub presets, or enable/disable plugins (/instruments [list|preset <name>|enable <query>|disable <query>])"
    let usage = "/instruments [list|rf|optics|acoustics|motion|silicon|preset <all|field|optics|rf|lowpower>|enable <name>|disable <name>|pause|resume]"
    let suite: SensorSuiteCoordinator

    func execute(args: String) async -> ToolResult {
        let trimmed = args.trimmingCharacters(in: .whitespacesAndNewlines)
        let lower = trimmed.lowercased()

        if lower == "pause" {
            suite.registry.pauseAll()
            return ToolResult(success: true, output: "All 34 expansion instrument plugins paused.")
        }
        if lower == "resume" {
            suite.registry.resumeAll()
            return ToolResult(success: true, output: "All expansion instrument plugins resumed.")
        }

        if lower.hasPrefix("preset ") {
            let p = lower.replacingOccurrences(of: "preset ", with: "").trimmingCharacters(in: .whitespaces)
            let preset: DashboardPreset?
            if p.contains("all") { preset = .allSensors }
            else if p.contains("field") || p.contains("nav") { preset = .fieldNav }
            else if p.contains("opt") || p.contains("photo") || p.contains("lidar") { preset = .opticalPhoto }
            else if p.contains("rf") || p.contains("hard") || p.contains("net") { preset = .rfHardware }
            else if p.contains("low") || p.contains("power") { preset = .lowPower }
            else { preset = nil }

            if let preset {
                suite.layout.applyPreset(preset, plugins: suite.registry.plugins)
                return ToolResult(success: true, output: "Applied Sensor Hub preset: \(preset.rawValue) (\(suite.layout.visibleWidgets.count) instruments visible).")
            }
            return ToolResult(success: false, output: "", error: "Unknown preset '\(p)'. Try: all, field, optics, rf, lowpower.")
        }

        if lower.hasPrefix("enable ") || lower.hasPrefix("disable ") {
            let enabling = lower.hasPrefix("enable ")
            let query = String(trimmed.dropFirst(enabling ? 7 : 8)).trimmingCharacters(in: .whitespaces).lowercased()
            guard !query.isEmpty else {
                return ToolResult(success: false, output: "", error: "Specify an instrument name or ID.")
            }

            // Search expansion plugins first, then built-in widgets
            if let plugin = suite.registry.plugins.first(where: {
                $0.id.lowercased().contains(query) || $0.title.lowercased().contains(query)
            }) {
                if let idx = suite.layout.widgets.firstIndex(where: { $0.id == plugin.id }) {
                    suite.layout.widgets[idx].isEnabled = enabling
                }
                return ToolResult(success: true, output: "\(enabling ? "Enabled" : "Disabled") instrument: \(plugin.title).")
            }
            if let builtIn = SensorWidgetID.allCases.first(where: {
                $0.rawValue.lowercased().contains(query) || $0.title.lowercased().contains(query)
            }) {
                if let idx = suite.layout.widgets.firstIndex(where: { $0.id == builtIn.rawValue }) {
                    suite.layout.widgets[idx].isEnabled = enabling
                }
                return ToolResult(success: true, output: "\(enabling ? "Enabled" : "Disabled") core instrument: \(builtIn.title).")
            }
            return ToolResult(success: false, output: "", error: "No instrument matched '\(query)'.")
        }

        let catFilter: InstrumentCategory?
        if lower.contains("rf") || lower.contains("net") { catFilter = .rfConnectivity }
        else if lower.contains("opt") || lower.contains("vision") || lower.contains("cam") { catFilter = .opticsVision }
        else if lower.contains("acoust") || lower.contains("dsp") || lower.contains("audio") { catFilter = .acousticsDSP }
        else if lower.contains("mot") || lower.contains("phys") || lower.contains("nav") { catFilter = .motionPhysics }
        else if lower.contains("sil") || lower.contains("sys") || lower.contains("usb") { catFilter = .siliconSystem }
        else { catFilter = nil }

        var lines: [String] = [
            "── Sensor Hub Suite (\(SensorWidgetID.allCases.count) Core + \(suite.registry.plugins.count) Plugins = \(SensorWidgetID.allCases.count + suite.registry.plugins.count) Modules) ──",
            "• Active on Bench: \(suite.layout.visibleWidgets.count) visible"
        ]

        if catFilter == nil {
            lines.append("• Core Modules (17): " + SensorWidgetID.allCases.map(\.title).joined(separator: ", "))
        }

        let categories = catFilter.map { [$0] } ?? InstrumentCategory.allCases
        for cat in categories {
            let group = suite.registry.plugins.filter { $0.category == cat }
            lines.append("\n[\(cat.rawValue) — \(group.count)]")
            for p in group {
                let enabled = suite.layout.widgets.first(where: { $0.id == p.id })?.isEnabled ?? true
                lines.append("  \(enabled ? "●" : "○") \(p.title) — \(p.subtitle)")
            }
        }
        return ToolResult(success: true, output: lines.joined(separator: "\n"))
    }
}

// MARK: - 20. Direct Expansion Plugin Runner (/plugin)

@MainActor
struct ExpansionPluginTool: JarvisTool {
    let name = "plugin"
    let description = "Inspect or trigger any Sensor Hub expansion plugin (/plugin <metal|usb|netdiag|uwb|anomaly|vario|magnetic|pdr|name> [start|stop])"
    let usage = "/plugin <query> [start|stop]"
    let suite: SensorSuiteCoordinator

    func execute(args: String) async -> ToolResult {
        let trimmed = args.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return ToolResult(success: false, output: "", error: "Usage: /plugin <metal|usb|netdiag|uwb|anomaly|vario|magnetic|pdr|...> [start|stop]")
        }
        let lower = trimmed.lowercased()
        let wantsStop = lower.hasSuffix(" stop") || lower == "stop"
        let wantsStart = lower.hasSuffix(" start") || lower.hasSuffix(" run")
        let query = lower
            .replacingOccurrences(of: " stop", with: "")
            .replacingOccurrences(of: " start", with: "")
            .replacingOccurrences(of: " run", with: "")
            .trimmingCharacters(in: .whitespaces)

        if query.contains("metal") || query.contains("gpu") || query.contains("neural") {
            if let p = suite.registry.plugin(for: "plugin.metalNeuralBench") as? MetalNeuralBenchPlugin {
                if !p.isRunning && (wantsStart || p.gpuGFLOPS == nil) {
                    p.runBenchmark()
                    for _ in 0..<20 {
                        try? await Task.sleep(for: .milliseconds(150))
                        if !p.isRunning { break }
                    }
                }
                return ToolResult(success: true, output: """
                ── \(p.title) ──
                • GPU: \(p.gpuName) | Compute Devices: \(p.neuralDeviceCount)
                • Status: \(p.statusText)
                • GPU GFLOPS: \(p.gpuGFLOPS.map { String(format: "%.1f", $0) } ?? "--") | Matrix GFLOPS: \(p.matrixGFLOPS.map { String(format: "%.1f", $0) } ?? "--")
                """)
            }
        }

        if query.contains("usb") || query.contains("external") || query.contains("display") {
            if let p = suite.registry.plugin(for: "plugin.usbExternalIO") as? USBExternalIOPlugin {
                p.scanIO()
                let vols = p.volumes.map { "  • \($0.name): \(String(format: "%.1f/%.1f GB", $0.freeGB, $0.totalGB))\($0.isRemovable ? " [USB]" : "")" }
                let disps = p.externalDisplays.map { "  • Display \($0.id): \($0.resolution) @ \($0.maxHz) Hz" }
                return ToolResult(success: true, output: (["── \(p.title) ──", "• \(p.statusText)"] + vols + disps).joined(separator: "\n"))
            }
        }

        if query.contains("netdiag") || query.contains("dns") || query.contains("tls") || query.contains("probe") {
            if let p = suite.registry.plugin(for: "plugin.netDiagnostics") as? NetworkDiagnosticsPlugin {
                if wantsStart || p.dnsMs == nil {
                    p.runFullProbe()
                    for _ in 0..<20 {
                        try? await Task.sleep(for: .milliseconds(200))
                        if !p.isProbing { break }
                    }
                }
                return ToolResult(success: true, output: """
                ── \(p.title) (\(p.targetHost):\(p.targetPort)) ──
                • DNS: \(p.dnsMs.map { String(format: "%.1f ms", $0) } ?? "--") (\(p.resolvedIPs.joined(separator: ", ")))
                • TCP: \(p.tcpStateText) | HTTP: \(p.httpTimingText)
                • TLS: \(p.tlsSummary)
                """)
            }
        }

        if query.contains("anomaly") || query.contains("watchdog") {
            if let p = suite.registry.plugin(for: "plugin.anomalyLogger") as? AnomalyLoggerPlugin {
                if wantsStop { p.pause() }
                else if wantsStart { p.arm(context: suite.sharedContext) }
                return ToolResult(success: true, output: "── \(p.title) ──\n• Armed: \(p.isArmed ? "YES" : "NO") | Status: \(p.statusText)\n• Events Logged: \(p.events.count)")
            }
        }

        if query.contains("uwb") {
            if let p = suite.registry.plugin(for: "plugin.uwbRadar") as? UWBRadarPlugin {
                if wantsStop { p.pause() }
                else if wantsStart { p.start() }
                return ToolResult(success: true, output: "── \(p.title) ──\n• Supported: \(p.isSupported ? "YES" : "NO") | Status: \(p.statusText)\n• Distance: \(p.distanceMeters.map { String(format: "%.2f m", $0) } ?? "--") | Peer: \(p.peerName)")
            }
        }

        if query.contains("magnetic") || query.contains("stud") {
            if let p = suite.registry.plugin(for: "plugin.magneticAnomaly") as? MagneticAnomalyPlugin {
                if wantsStop { p.pause() }
                else if wantsStart && !p.isActive { p.start(); try? await Task.sleep(for: .milliseconds(250)) }
                return ToolResult(success: true, output: String(format: "── %@ ──\n• Status: %@\n• Anomaly Δ|B|: %.1f µT (ΔX %.1f, ΔY %.1f, ΔZ %.1f)", p.title, p.statusText, p.anomalyMagnitudeUT, p.deltaX, p.deltaY, p.deltaZ))
            }
        }

        if query.contains("vario") || query.contains("qnh") {
            if let p = suite.registry.plugin(for: "plugin.variometerQNH") as? VariometerQNHPlugin {
                if wantsStop { p.pause() }
                else if wantsStart && !p.isActive { p.start(context: suite.sharedContext); try? await Task.sleep(for: .milliseconds(250)) }
                return ToolResult(success: true, output: "── \(p.title) ──\n• Status: \(p.statusText)\n• QNH: \(String(format: "%.2f", p.qnhHPa)) hPa | Calibrated Alt: \(p.calibratedAltM.map { String(format: "%.1f m", $0) } ?? "--") | Vario: \(String(format: "%+.2f m/s", p.verticalSpeedMps))")
            }
        }

        if query.contains("pdr") || query.contains("indoor") {
            if let p = suite.registry.plugin(for: "plugin.indoorPDR") as? IndoorPDRPlugin {
                if wantsStop { p.pause() }
                else if wantsStart && !p.isActive { p.start(context: suite.sharedContext) }
                return ToolResult(success: true, output: String(format: "── %@ ──\n• Status: %@\n• Steps: %d | Distance: %.1f m | Displacement: %.1f m", p.title, p.statusText, p.stepCount, p.totalDistanceM, p.displacementM))
            }
        }

        // Generic lookup across all 34 plugins
        if let match = suite.registry.plugins.first(where: {
            $0.id.lowercased().contains(query) || $0.title.lowercased().contains(query) || $0.subtitle.lowercased().contains(query)
        }) {
            if wantsStop { match.pause() }
            else if wantsStart { match.resume() }
            return ToolResult(success: true, output: """
            ── \(match.title) ──
            • Category: \(match.category.rawValue)
            • Summary: \(match.subtitle)
            • Hardware: \(match.hardwareSource)
            • Overview: \(match.infoOverview)
            • Usage: \(match.usageTips)
            (Open the INSTRUMENTS tab to operate its interactive panel.)
            """)
        }

        return ToolResult(success: false, output: "", error: "No expansion plugin matched '\(query)'. Try `/instruments` to list all 51 modules.")
    }
}

// MARK: - 21. Live Hardware Sensors Overview (/sensors)

@MainActor
struct SensorsOverviewTool: JarvisTool {
    let name = "sensors"
    let description = "Grounded live hardware telemetry snapshot across all active iPhone sensors"
    let usage = "/sensors"
    let suite: SensorSuiteCoordinator

    func execute(args: String) async -> ToolResult {
        ToolResult(success: true, output: suite.liveHardwareSnapshot())
    }
}
