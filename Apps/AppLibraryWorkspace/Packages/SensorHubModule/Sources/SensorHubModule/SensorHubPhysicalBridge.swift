import Foundation
import Darwin

/// Public cross-module facade allowing AppLibraryHost (and J.A.R.V.I.S.) to sample
/// SensorHubModule's 5 new physical sensors without exposing internal SensorHub types.
@MainActor
public final class SensorHubPhysicalBridge {
    public static let shared = SensorHubPhysicalBridge()

    private let context = SharedSensorContext()
    private let displayEDR = DisplayEDRPlugin()
    private let gamepadIMU = GamepadIMUPlugin()
    private let batchedFFT = BatchedVibrationFFTPlugin()
    private let dopplerRadar = DopplerVelocimeterPlugin()
    private let opticalFlicker = OpticalFlickerPlugin()

    private init() {
        displayEDR.pause()
    }

    public func stopAll() {
        displayEDR.pause()
        gamepadIMU.pause()
        batchedFFT.pause()
        dopplerRadar.pause()
        opticalFlicker.pause()
        context.releaseResources(matching: Set(HardwareResource.allCases))
    }

    public func query(sensor key: String, args: String = "") async -> String {
        let lower = key.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let wantsStop = args.lowercased().contains("stop")
        if wantsStop || lower == "stop" {
            stopAll()
            return "All 5 Sensor Hub physical sensor pipelines stopped and hardware leases released."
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
        default:
            let edr = await sampleEDR()
            let pad = await sampleGamepad()
            let vib = await sampleBatchedFFT()
            return """
            ── Sensor Hub Physical Bridge (5 New Sensors) ──
            \(edr)
            \(pad)
            \(vib)
            • Active duplex/camera sensors: run `/phys doppler` (19.5 kHz CW radar) or `/phys flicker` (camera PWM).
            """
        }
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
