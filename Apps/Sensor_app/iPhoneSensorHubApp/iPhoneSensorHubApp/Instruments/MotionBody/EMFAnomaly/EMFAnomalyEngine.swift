import Foundation
import Combine
import CoreMotion
import UIKit
import QuartzCore
import Darwin

enum EMFScopeMode: String, CaseIterable, Identifiable {
    case scalar = "Scalar |B|"
    case vector = "Vector ΔXYZ"
    var id: String { rawValue }
}

@MainActor
final class EMFAnomalyEngine: ObservableObject {
    @Published var isMagScopeActive: Bool = false
    @Published var scopeMode: EMFScopeMode = .scalar
    @Published var magBaseScalarUT: Double = 0
    @Published var magBaseX: Double = 0
    @Published var magBaseY: Double = 0
    @Published var magBaseZ: Double = 0
    @Published var magDeltaX: Double = 0
    @Published var magDeltaY: Double = 0
    @Published var magDeltaZ: Double = 0
    @Published var magSignedDeltaUT: Double = 0
    @Published var magAnomalyUT: Double = 0
    @Published var magHistory: [Double] = Array(repeating: 0, count: 60)
    @Published var magStatusText: String = "EMF Baseline Scope Standby"

    private var hasMagBaseline: Bool = false
    private var baselineSamples: [(x: Double, y: Double, z: Double, mag: Double)] = []
    private let baselineWarmupCount = 10
    private var lastMagHapticTime: TimeInterval = 0
    private let magHaptic = UIImpactFeedbackGenerator(style: .light)
    weak var sharedContext: SharedSensorContext?

    func toggleMagScope() {
        if isMagScopeActive { stopMagScope() } else { startMagScope() }
    }

    func startMagScope() {
        guard let motion = sharedContext?.motion else { return }
        if !motion.isActive { motion.start() }
        hasMagBaseline = false
        baselineSamples.removeAll()
        isMagScopeActive = true
        magStatusText = "Averaging ambient baseline..."
        magHaptic.prepare()

        motion.subscribeDeviceMotion(ownerID: "instrument.emfAnomaly") { [weak self] data in
            guard let self, self.isMagScopeActive else { return }
            let raw = data.magneticField.field
            // Rotate device-frame magnetic vector into the world frame via R^T
            // (CoreMotion's rotationMatrix maps world/reference -> device), so rotating
            // the phone in Earth's uniform field does not trigger false Vector ΔXYZ anomalies.
            let m = data.attitude.rotationMatrix
            let x = m.m11 * raw.x + m.m21 * raw.y + m.m31 * raw.z
            let y = m.m12 * raw.x + m.m22 * raw.y + m.m32 * raw.z
            let z = m.m13 * raw.x + m.m23 * raw.y + m.m33 * raw.z
            let totalMag = Darwin.sqrt(x * x + y * y + z * z)

            if !self.hasMagBaseline {
                self.baselineSamples.append((x, y, z, totalMag))
                if self.baselineSamples.count < self.baselineWarmupCount { return }
                let invN = 1.0 / Double(self.baselineSamples.count)
                self.magBaseX = self.baselineSamples.reduce(0) { $0 + $1.x } * invN
                self.magBaseY = self.baselineSamples.reduce(0) { $0 + $1.y } * invN
                self.magBaseZ = self.baselineSamples.reduce(0) { $0 + $1.z } * invN
                self.magBaseScalarUT = self.baselineSamples.reduce(0) { $0 + $1.mag } * invN
                self.hasMagBaseline = true
                self.magStatusText = String(format: "Baseline locked (%.1f µT) — scan freely", self.magBaseScalarUT)
            }

            let dx = x - self.magBaseX
            let dy = y - self.magBaseY
            let dz = z - self.magBaseZ
            self.magDeltaX = dx
            self.magDeltaY = dy
            self.magDeltaZ = dz

            let signedScalar = totalMag - self.magBaseScalarUT
            self.magSignedDeltaUT = signedScalar

            let metric: Double
            switch self.scopeMode {
            case .scalar:
                // Orientation-independent: rotating in Earth's uniform field leaves |B| unchanged
                metric = abs(signedScalar)
            case .vector:
                // World-frame directional vector difference (orientation-compensated)
                metric = Darwin.sqrt(dx * dx + dy * dy + dz * dz)
            }

            self.magAnomalyUT = metric
            self.magHistory.append(metric)
            if self.magHistory.count > 60 { self.magHistory.removeFirst() }

            if metric > 80.0 {
                self.magStatusText = String(format: "Strong Anomaly (%.1f µT)", metric)
                let now = CACurrentMediaTime()
                if now - self.lastMagHapticTime >= 0.45 {
                    self.lastMagHapticTime = now
                    self.magHaptic.impactOccurred()
                }
            } else if metric > 25.0 {
                self.magStatusText = String(format: "Elevated Field (%.1f µT)", metric)
            } else {
                self.magStatusText = String(format: "Nominal (Base %.1f µT)", self.magBaseScalarUT)
            }
        }
    }

    func zeroMagBaseline() {
        guard let m = sharedContext?.motion else { return }
        if let rm = m.attitudeMatrix {
            magBaseX = rm.m11 * m.magX + rm.m21 * m.magY + rm.m31 * m.magZ
            magBaseY = rm.m12 * m.magX + rm.m22 * m.magY + rm.m32 * m.magZ
            magBaseZ = rm.m13 * m.magX + rm.m23 * m.magY + rm.m33 * m.magZ
        } else {
            magBaseX = m.magX
            magBaseY = m.magY
            magBaseZ = m.magZ
        }
        magBaseScalarUT = Darwin.sqrt(magBaseX * magBaseX + magBaseY * magBaseY + magBaseZ * magBaseZ)
        hasMagBaseline = true
        baselineSamples.removeAll()
        magDeltaX = 0; magDeltaY = 0; magDeltaZ = 0
        magSignedDeltaUT = 0; magAnomalyUT = 0
        magHistory = Array(repeating: 0, count: 60)
        magStatusText = String(format: "Baseline Re-Zeroed (%.1f µT)", magBaseScalarUT)
    }

    func stopMagScope() {
        isMagScopeActive = false
        sharedContext?.motion?.unsubscribeDeviceMotion(ownerID: "instrument.emfAnomaly")
        magStatusText = "EMF Baseline Scope Standby"
    }
}
