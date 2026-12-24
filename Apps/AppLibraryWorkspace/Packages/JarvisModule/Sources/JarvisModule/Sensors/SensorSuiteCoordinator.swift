import Foundation
import Combine

/// Central coordinator that owns all 17+ hardware, optical, RF, acoustic, and telemetry
/// managers from the Sensor Hub suite so both the SwiftUI dashboard and J.A.R.V.I.S.
/// voice/slash-command tools share live state seamlessly.
@MainActor
final class SensorSuiteCoordinator: ObservableObject {
    let layout = DashboardLayoutStore()
    let atomicTime = AtomicTimeManager()
    let power = PowerTelemetryManager()
    let temperature = TemperatureTelemetryManager()
    let location = LocationSensorManager()
    let optical = OpticalDepthManager()
    let manualCam = ManualCameraManager()
    let motion = MotionSensorManager()
    let headphone = HeadphoneMotionSensorManager()
    let audio = AudioSensorManager()
    let taptic = TapticResonanceManager()
    let sysRadio = SystemRadioManager()
    let speedTest = NetworkSpeedTestManager()
    let radioScanner = RadioStationManager()
    let nfcRfid = NFCRFIDManager()
    let flashlight = FlashlightLabManager()
    let satellite = SatelliteRadarManager()
    let recorder = TelemetryRecorderManager()
    let logLibrary = LocalLogLibraryManager()
    let registry = InstrumentRegistry()
    let sharedContext = SharedSensorContext()

    init() {
        sharedContext.bindIfNeeded(
            atomicTime: atomicTime,
            location: location,
            motion: motion,
            power: power,
            temperature: temperature,
            sysRadio: sysRadio,
            audio: audio,
            optical: optical,
            manualCam: manualCam,
            flashlight: flashlight,
            recorder: recorder
        )
        layout.syncPlugins(registry.plugins)
        motion.onVibrationSample = { [weak taptic] vibG in
            taptic?.recordChassisVibration(vibG)
        }
        refreshSatelliteGeometry()
    }

    func refreshSatelliteGeometry() {
        satellite.updateGeometry(
            latDeg: location.latitude,
            lonDeg: location.longitude,
            date: atomicTime.atomicDate,
            phoneAzDeg: location.trueHeadingDeg ?? location.magneticHeadingDeg,
            phonePitchDeg: motion.pitchDeg
        )
    }

    func pauseOpticalPipelinesForTacticalHUD() {
        sharedContext.pauseConflictingCameras()
    }
}

extension SensorSuiteCoordinator {
    /// Grounded telemetry snapshot for /sensors and live hardware status checks.
    func liveHardwareSnapshot() -> String {
        let locText: String
        if let lat = location.latitude, let lon = location.longitude {
            let place = [location.resolvedCity, location.resolvedState, location.resolvedCountryCode]
                .compactMap { $0 }.joined(separator: ", ")
            let placeStr = place.isEmpty ? "Resolving locality" : place
            locText = String(format: "%.5f, %.5f (%@) | Alt: %.1f m", lat, lon, placeStr, location.altitudeMeters ?? 0)
        } else {
            locText = "UNAVAILABLE (no GPS lock yet; auth=\(location.authorizationStatus.rawValue))"
        }

        let baroText = motion.pressureKPa.map { String(format: "%.1f hPa", $0 * 10.0) } ?? "UNAVAILABLE"
        let headingText = location.trueHeadingDeg.map { String(format: "%.0f° True", $0) } ?? "UNAVAILABLE"
        let audioText = audio.isActive
            ? String(format: "%.1f dB SPL (Dom %.0f Hz)", audio.estimatedSPL, audio.dominantFrequencyHz)
            : "MIC OFF"
        let lidarText = optical.centerDistanceM.map { String(format: "%.2f m", $0) } ?? "LIDAR OFF"

        return """
        LIVE IPHONE 15 PRO HARDWARE TELEMETRY (USE ONLY THESE VALUES):
        - Battery: \(power.batteryPercent)% (\(power.batteryStateText)) | Thermal: \(power.thermalStateText)
        - CPU: \(String(format: "%.1f%%", sysRadio.totalCPUPct)) | RAM: \(String(format: "%.2f/%.2f GB", sysRadio.ramUsedGB, sysRadio.ramTotalGB)) | Network: \(sysRadio.activeInterface)
        - GPS Location: \(locText)
        - Compass: \(headingText)
        - IMU: Accel \(String(format: "%.2fg", motion.totalG)) | Pitch \(String(format: "%.1f°", motion.pitchDeg)) | Roll \(String(format: "%.1f°", motion.rollDeg))
        - Magnetometer: \(String(format: "%.1f µT", motion.magMagnitudeUT)) | Barometer: \(baroText)
        - Microphone SPL: \(audioText)
        - LiDAR Range: \(lidarText)
        - Optical PPG Heart Rate: Available on-demand via /phys ppg (camera + flash)
        UNAVAILABLE HARDWARE (DO NOT INVENT): No air quality sensor, no ambient thermometer/hygrometer, no thermal imaging camera, no blood pressure/skin temp sensor.
        """
    }
}
