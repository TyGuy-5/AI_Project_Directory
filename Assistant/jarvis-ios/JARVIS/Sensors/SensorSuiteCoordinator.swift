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
