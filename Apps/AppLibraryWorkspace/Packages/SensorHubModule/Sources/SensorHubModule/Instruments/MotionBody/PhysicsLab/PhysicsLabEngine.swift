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
final class PhysicsLabPlugin: ObservableObject {
    let id = "plugin.physicsLab"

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
    weak var boundContext: SharedSensorContext?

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

}
