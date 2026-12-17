import SwiftUI
import Combine
import Foundation
import CoreMotion
import Darwin

enum PhysicsExperimentMode: String, CaseIterable, Identifiable {
    case freeFall = "Free-Fall Drop"
    case pendulum = "Pendulum g"
    var id: String { rawValue }
}

@MainActor
final class PhysicsLabPlugin: InstrumentPlugin, ObservableObject {
    let id = "plugin.physicsLab"
    let title = "Physics Lab (Drop & Pendulum g)"
    let subtitle = "Free-fall height timer & pendulum local gravity solver"
    let icon = "atom"
    let accent = LabTheme.amber
    let category = InstrumentCategory.motionPhysics

    let infoOverview = "Driven by the single shared MotionSensorManager at 100 Hz using hardware timestamps: (1) Free-Fall Drop Timer detects microgravity (< 0.28 g) and impact (> 2.0 g) to compute h = 1/2 g t^2; (2) Pendulum Period times X-axis (pitch) gyro zero-crossings with hysteresis to solve g = 4π²L / T²."
    let hardwareSource = "Shared MotionSensorManager (100 Hz, Hardware Timestamp) | Kinematics Solver"
    let usageTips = "For Free-Fall, drop gently onto a soft pillow. For Pendulum g, swing along the screen pitch axis (X rotation rate) with small amplitude (< 15 deg) and enter length L to center of mass."
    var shouldResumeAfterMasterPause: Bool { false }
    var isRunning: Bool { isArmed }

    @Published var mode: PhysicsExperimentMode = .freeFall {
        didSet {
            if isArmed && oldValue != mode { pause() }
        }
    }
    @Published var isArmed: Bool = false
    @Published var freeFallTimeSec: Double? = nil
    @Published var estimatedHeightM: Double? = nil

    @Published var pendulumLengthM: Double = 0.50
    @Published var pendulumPeriodSec: Double? = nil
    @Published var estimatedGravityG: Double? = nil
    @Published var liveG: Double = 1.0
    @Published var statusText: String = "Physics Lab Standby"

    private var inFreeFall: Bool = false
    private var fallStartTime: TimeInterval = 0
    private var lastZeroCrossTime: TimeInterval = 0
    private var prevGyroX: Double = 0
    private var halfPeriods: [Double] = []
    private weak var boundContext: SharedSensorContext?

    func toggleArm(context: SharedSensorContext) {
        boundContext = context
        if isArmed { pause() } else { startExperiment(context: context) }
    }

    func startExperiment(context: SharedSensorContext) {
        boundContext = context
        guard let motion = context.motion else {
            statusText = "Motion manager unavailable"
            return
        }
        if !motion.isActive { motion.start() }

        inFreeFall = false
        fallStartTime = 0
        lastZeroCrossTime = 0
        prevGyroX = 0
        halfPeriods.removeAll()
        freeFallTimeSec = nil
        estimatedHeightM = nil
        pendulumPeriodSec = nil
        estimatedGravityG = nil
        isArmed = true
        context.setPluginActive(id, isActive: true)
        statusText = mode == .freeFall ? "Armed — drop onto soft cushion" : "Swing along pitch (X) axis..."

        motion.requestRate(100.0, ownerID: id)
        motion.subscribeDeviceMotion(ownerID: id) { [weak self] data in
            guard let self, self.isArmed else { return }
            let gx = data.gravity.x + data.userAcceleration.x
            let gy = data.gravity.y + data.userAcceleration.y
            let gz = data.gravity.z + data.userAcceleration.z
            let totalG = sqrt(gx * gx + gy * gy + gz * gz)
            let rotX = data.rotationRate.x
            let ts = data.timestamp // hardware sample timestamp (no dispatch jitter)
            self.liveG = totalG
            if self.mode == .freeFall {
                self.processFreeFall(g: totalG, time: ts)
            } else {
                self.processPendulum(rateX: rotX, time: ts)
            }
        }
    }

    private func processFreeFall(g: Double, time: TimeInterval) {
        if !inFreeFall && g < 0.28 {
            inFreeFall = true
            fallStartTime = time
            statusText = "Free-fall detected!"
        } else if inFreeFall {
            let dt = time - fallStartTime
            if dt > 3.5 {
                inFreeFall = false
                statusText = "Drop timed out — re-armed"
                return
            }
            if g > 2.0 {
                inFreeFall = false
                if dt > 0.05 {
                    freeFallTimeSec = dt
                    estimatedHeightM = 0.5 * 9.80665 * dt * dt
                    let msg = String(format: "Impact! dt=%.3fs -> h=%.2f m", dt, estimatedHeightM ?? 0)
                    pause()
                    statusText = msg
                }
            }
        }
    }

    private func processPendulum(rateX: Double, time: TimeInterval) {
        // Hysteresis deadband prevents gyro noise around 0 rad/s from double-triggering.
        guard abs(rateX) > 0.05 else { return }
        if (prevGyroX < 0 && rateX > 0) || (prevGyroX > 0 && rateX < 0) {
            if lastZeroCrossTime > 0 {
                let halfT = time - lastZeroCrossTime
                if halfT > 0.25 && halfT < 4.0 {
                    halfPeriods.append(halfT)
                    if halfPeriods.count > 8 { halfPeriods.removeFirst() }
                    if halfPeriods.count >= 2 {
                        let meanHalf = halfPeriods.reduce(0, +) / Double(halfPeriods.count)
                        let periodT = meanHalf * 2.0
                        pendulumPeriodSec = periodT
                        estimatedGravityG = (4.0 * Double.pi * Double.pi * pendulumLengthM) / (periodT * periodT)
                        statusText = String(format: "T=%.3f s -> g=%.2f m/s²", periodT, estimatedGravityG ?? 9.81)
                    }
                }
            }
            lastZeroCrossTime = time
        }
        prevGyroX = rateX
    }

    func pause() {
        boundContext?.motion?.unsubscribeDeviceMotion(ownerID: id)
        boundContext?.motion?.releaseRate(ownerID: id)
        isArmed = false
        inFreeFall = false
        if statusText.contains("Armed") || statusText.contains("Swing") || statusText.contains("Free-fall") {
            statusText = "Physics Lab Standby"
        }
        boundContext?.setPluginActive(id, isActive: false)
    }

    func resume() {}

    func makeBody(compact: Bool, context: SharedSensorContext) -> AnyView {
        boundContext = context
        return AnyView(PhysicsLabView(plugin: self, context: context, compact: compact))
    }
}

private struct PhysicsLabView: View {
    @ObservedObject var plugin: PhysicsLabPlugin
    @ObservedObject var context: SharedSensorContext
    let compact: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(plugin.mode == .freeFall
                         ? (plugin.estimatedHeightM.map { String(format: "Drop: %.2f m", $0) } ?? String(format: "Live %.2f g", plugin.liveG))
                         : (plugin.estimatedGravityG.map { String(format: "g = %.3f m/s²", $0) } ?? "Pendulum Ready"))
                        .font(.system(size: 17, weight: .bold, design: .monospaced))
                        .monospacedDigit()
                        .foregroundStyle(LabTheme.primaryText)
                    Text(plugin.statusText)
                        .font(.system(size: 11))
                        .foregroundStyle(LabTheme.secondaryText)
                        .lineLimit(1)
                }
                Spacer()
                Button(plugin.isArmed ? "Stop" : "Arm") { plugin.toggleArm(context: context) }
                    .buttonStyle(LabActionButtonStyle(color: plugin.isArmed ? LabTheme.crimson : LabTheme.amber, isActive: plugin.isArmed))
            }

            if !compact {
                LabSegmentBar(items: PhysicsExperimentMode.allCases, selection: $plugin.mode, title: \.rawValue, accent: LabTheme.amber)

                if plugin.mode == .freeFall {
                    HStack(spacing: 8) {
                        MetricCell(label: "FALL TIME", value: plugin.freeFallTimeSec.map { String(format: "%.3f s", $0) } ?? "--")
                        MetricCell(label: "DROP HEIGHT", value: plugin.estimatedHeightM.map { String(format: "%.2f m", $0) } ?? "--")
                        MetricCell(label: "LIVE ACCEL", value: String(format: "%.2f g", plugin.liveG))
                    }
                } else {
                    HStack {
                        Text(String(format: "String L: %.2f m", plugin.pendulumLengthM))
                            .font(.system(size: 11, design: .monospaced))
                        Slider(value: $plugin.pendulumLengthM, in: 0.15...2.0, step: 0.05)
                    }
                    HStack(spacing: 8) {
                        MetricCell(label: "PERIOD T", value: plugin.pendulumPeriodSec.map { String(format: "%.3f s", $0) } ?? "--")
                        MetricCell(label: "EST GRAVITY", value: plugin.estimatedGravityG.map { String(format: "%.3f m/s²", $0) } ?? "--")
                    }
                }
            }
        }
    }
}
