import Foundation
import CoreMotion
import LocalAuthentication

// MARK: - CoreMotion Accelerometer & Gyroscope Tool

@MainActor
final class MotionTool: JarvisTool {
    let name = "motion"
    let description = "Sample live iPhone CoreMotion accelerometer and gyroscope telemetry"
    let usage = "/motion"

    private let motionManager = CMMotionManager()

    func execute(args: String) async -> ToolResult {
        guard motionManager.isDeviceMotionAvailable else {
            return ToolResult(
                success: true,
                output: "── Motion Telemetry ──\n• Hardware Sensors: Unavailable in Simulator (active on physical iPhone 15 Pro).\n• Optical Tracking: Available via Sensor HUD camera."
            )
        }

        motionManager.deviceMotionUpdateInterval = 0.05
        motionManager.startDeviceMotionUpdates()
        try? await Task.sleep(for: .milliseconds(120))
        let sample = motionManager.deviceMotion
        motionManager.stopDeviceMotionUpdates()

        guard let m = sample else {
            return ToolResult(success: true, output: "CoreMotion sensors warming up. Please retry.")
        }

        let acc = m.userAcceleration
        let rot = m.rotationRate
        let att = m.attitude
        let magnitude = sqrt(acc.x * acc.x + acc.y * acc.y + acc.z * acc.z)

        let report = String(
            format: """
            ── CoreMotion Inertial Telemetry ──
            • User Accel:  X: %.3fg  Y: %.3fg  Z: %.3fg  (|a| = %.3fg)
            • Gyro Rate:   X: %.2f   Y: %.2f   Z: %.2f rad/s
            • Attitude:    Pitch: %.1f°  Roll: %.1f°  Yaw: %.1f°
            • Kinetic State: %@
            """,
            acc.x, acc.y, acc.z, magnitude,
            rot.x, rot.y, rot.z,
            att.pitch * 180 / .pi, att.roll * 180 / .pi, att.yaw * 180 / .pi,
            magnitude > 0.15 ? "ACTIVE MOTION DETECTED" : "STABLE / STATIONARY"
        )
        return ToolResult(success: true, output: report)
    }
}

// MARK: - Face ID Biometric Tool

@MainActor
struct FaceIDTool: JarvisTool {
    let name = "face"
    let description = "Verify Tyler Celotta's ALPHA-1 clearance via iPhone Face ID"
    let usage = "/face [verify]"

    weak var engine: JarvisEngine?

    func execute(args: String) async -> ToolResult {
        let context = LAContext()
        var err: NSError?

        guard context.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &err) else {
            return ToolResult(
                success: true,
                output: "── Biometric Scan ──\n• Hardware Face ID: Unavailable (\(err?.localizedDescription ?? "Simulator")).\n• Camera Facial Reticle: Active in the Sensor HUD tab."
            )
        }

        do {
            let ok = try await context.evaluatePolicy(
                .deviceOwnerAuthenticationWithBiometrics,
                localizedReason: "Verify Tyler Celotta's ALPHA-1 Operator Clearance for J.A.R.V.I.S."
            )
            if ok {
                engine?.isAuthenticatedOperator = true
                engine?.triggerHaptic(.heavy)
                return ToolResult(
                    success: true,
                    output: "── Biometric Enclave Verified ──\n✓ Operator: Tyler Celotta\n• Hardware: TrueDepth Face ID\n• Clearance: ALPHA-1 CONFIRMED"
                )
            }
        } catch {
            return ToolResult(success: false, output: "", error: "Biometric verification declined: \(error.localizedDescription)")
        }

        return ToolResult(success: false, output: "", error: "Biometric verification failed.")
    }
}

// MARK: - Vision Object & OCR Tool

enum VisionScanMode {
    case objects
    case ocr
}

@MainActor
struct VisionObjectsTool: JarvisTool {
    let name: String
    let description: String
    let usage: String

    let visionManager: TacticalVisionManager
    let mode: VisionScanMode

    init(visionManager: TacticalVisionManager, mode: VisionScanMode) {
        self.visionManager = visionManager
        self.mode = mode
        switch mode {
        case .objects:
            self.name = "objects"
            self.description = "Classify objects in latest camera frame via on-device Vision neural net"
            self.usage = "/objects"
        case .ocr:
            self.name = "ocr"
            self.description = "Extract visible text offline from camera frame via Vision OCR"
            self.usage = "/ocr"
        }
    }

    func execute(args: String) async -> ToolResult {
        switch mode {
        case .objects:
            let results = await visionManager.classifyLatestFrame()
            if results.isEmpty {
                return ToolResult(
                    success: true,
                    output: "No camera frame cached yet. Open the **SENSOR** tab to activate the iPhone 15 Pro optical feed and tap **SCAN SECTOR**."
                )
            }
            let lines = results.map { item in
                let padded = item.label.padding(toLength: 22, withPad: " ", startingAt: 0)
                return String(format: "  [TARGET] %@ | Conf: %.1f%%", padded, item.confidence * 100)
            }
            return ToolResult(success: true, output: "── On-Device Vision Object Classification ──\n" + lines.joined(separator: "\n"))
        case .ocr:
            let textLines = await visionManager.recognizeTextInLatestFrame()
            if textLines.isEmpty {
                return ToolResult(
                    success: true,
                    output: "No text captured yet. Activate the **SENSOR** tab to scan printed text or screens offline."
                )
            }
            return ToolResult(success: true, output: "── Vision OCR Telemetry ──\n" + textLines.joined(separator: "\n"))
        }
    }
}
