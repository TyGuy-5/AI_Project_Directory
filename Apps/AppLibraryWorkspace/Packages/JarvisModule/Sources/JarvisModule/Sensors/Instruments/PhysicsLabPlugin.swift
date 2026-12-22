import SwiftUI
import Combine
import Foundation
import CoreMotion
import QuartzCore
import Darwin

enum PhysicsExperimentMode: String, CaseIterable, Identifiable {
    case freeFall = "Free-Fall Drop"
    case pendulum = "Pendulum g"
    var id: String { rawValue }
}

@MainActor
final class PhysicsLabPlugin: InstrumentPlugin, ObservableObject {
    let id = "plugin.physicsLab"
    let title = "Physics Lab (Drop Timer & Gravity g)"
    let subtitle = "Free-fall height calculator & pendulum period local gravity estimator"
    let icon = "atom"
    let accent = LabTheme.amber
    let category = InstrumentCategory.motionPhysics

    let infoOverview = "Two classic mechanics experiments driven by the 100 Hz IMU: (1) Free-Fall Drop Height Timer detects microgravity launch (<0.25 g) and impact (>2.2 g) to compute h = 1/2 g t^2; (2) Pendulum Period & Local Gravity Estimator times gyro zero-crossings to solve g = 4π²L / T²."
    let hardwareSource = "CoreMotion CMMotionManager (100 Hz Accel & Gyro) | Kinematics Solver"
    let usageTips = "For Free-Fall, drop the phone gently onto a thick pillow or mattress. For Pendulum g, enter string length L (meters) and swing the phone gently like a pendulum bob."

    @Published var mode: PhysicsExperimentMode = .freeFall
    @Published var isArmed: Bool = false
    @Published var freeFallTimeSec: Double? = nil
    @Published var estimatedHeightM: Double? = nil

    @Published var pendulumLengthM: Double = 0.50
    @Published var pendulumPeriodSec: Double? = nil
    @Published var estimatedGravityG: Double? = nil
    @Published var liveG: Double = 1.0
    @Published var statusText: String = "Physics Lab Standby"

    private let motionManager = CMMotionManager()
    private let queue = OperationQueue()
    private var inFreeFall: Bool = false
    private var fallStartTime: TimeInterval = 0
    private var lastZeroCrossTime: TimeInterval = 0
    private var prevGyroZ: Double = 0
    private var halfPeriods: [Double] = []

    init() {
        queue.maxConcurrentOperationCount = 1
    }

    func toggleArm() {
        if isArmed { pause() } else { startExperiment() }
    }

    func startExperiment() {
        guard motionManager.isDeviceMotionAvailable else {
            statusText = "IMU unavailable"
            return
        }
        inFreeFall = false
        fallStartTime = 0
        lastZeroCrossTime = 0
        prevGyroZ = 0
        halfPeriods.removeAll()
        freeFallTimeSec = nil
        estimatedHeightM = nil
        pendulumPeriodSec = nil
        estimatedGravityG = nil

        motionManager.deviceMotionUpdateInterval = 0.01 // 100 Hz
        motionManager.startDeviceMotionUpdates(to: queue) { [weak self] data, _ in
            guard let data else { return }
            let gx = data.gravity.x + data.userAcceleration.x
            let gy = data.gravity.y + data.userAcceleration.y
            let gz = data.gravity.z + data.userAcceleration.z
            let totalG = sqrt(gx * gx + gy * gy + gz * gz)
            let rotRate = data.rotationRate.x
            let now = CACurrentMediaTime()

            Task { @MainActor [weak self] in
                guard let self, self.isArmed else { return }
                self.liveG = totalG
                if self.mode == .freeFall {
                    self.processFreeFall(g: totalG, time: now)
                } else {
                    self.processPendulum(rate: rotRate, time: now)
                }
            }
        }
        isArmed = true
        statusText = mode == .freeFall ? "Armed — drop onto soft cushion" : "Swing gently as pendulum..."
    }

    private func processFreeFall(g: Double, time: TimeInterval) {
        if !inFreeFall && g < 0.28 {
            inFreeFall = true
            fallStartTime = time
            statusText = "Free-fall detected!"
        } else if inFreeFall && g > 2.0 {
            let dt = time - fallStartTime
            inFreeFall = false
            if dt > 0.05 && dt < 3.0 {
                freeFallTimeSec = dt
                estimatedHeightM = 0.5 * 9.80665 * dt * dt
                statusText = String(format: "Impact! Δt=%.3fs -> h=%.2f m", dt, estimatedHeightM ?? 0)
                pause()
            }
        }
    }

    private func processPendulum(rate: Double, time: TimeInterval) {
        if (prevGyroZ < 0 && rate >= 0) || (prevGyroZ > 0 && rate <= 0) {
            if lastZeroCrossTime > 0 {
                let halfT = time - lastZeroCrossTime
                if halfT > 0.2 && halfT < 4.0 {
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
        prevGyroZ = rate
    }

    func pause() {
        motionManager.stopDeviceMotionUpdates()
        isArmed = false
    }

    func resume() {}

    func makeBody(compact: Bool, context: SharedSensorContext) -> AnyView {
        AnyView(PhysicsLabView(plugin: self, compact: compact))
    }
}

private struct PhysicsLabView: View {
    @ObservedObject var plugin: PhysicsLabPlugin
    let compact: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(plugin.mode == .freeFall
                         ? (plugin.estimatedHeightM.map { String(format: "Drop: %.2f m", $0) } ?? String(format: "Live %.2f g", plugin.liveG))
                         : (plugin.estimatedGravityG.map { String(format: "g = %.3f m/s²", $0) } ?? "Pendulum Ready"))
                        .font(.system(size: 17, weight: .bold, design: .monospaced))
                        .foregroundStyle(LabTheme.primaryText)
                    Text(plugin.statusText)
                        .font(.system(size: 11))
                        .foregroundStyle(LabTheme.secondaryText)
                        .lineLimit(1)
                }
                Spacer()
                Button(plugin.isArmed ? "Stop" : "Arm") { plugin.toggleArm() }
                    .font(.system(size: 12, weight: .bold))
                    .padding(.horizontal, 12)
                    .frame(minHeight: 38)
                    .background(plugin.isArmed ? LabTheme.crimson.opacity(0.14) : LabTheme.amber.opacity(0.14))
                    .foregroundStyle(plugin.isArmed ? LabTheme.crimson : LabTheme.amber)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
            }

            if !compact {
                Picker("Experiment", selection: $plugin.mode) {
                    ForEach(PhysicsExperimentMode.allCases) { m in
                        Text(m.rawValue).tag(m)
                    }
                }
                .pickerStyle(.segmented)

                if plugin.mode == .freeFall {
                    HStack(spacing: 10) {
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
                    HStack(spacing: 10) {
                        MetricCell(label: "PERIOD T", value: plugin.pendulumPeriodSec.map { String(format: "%.3f s", $0) } ?? "--")
                        MetricCell(label: "EST GRAVITY", value: plugin.estimatedGravityG.map { String(format: "%.3f m/s²", $0) } ?? "--")
                    }
                }
            }
        }
    }
}
