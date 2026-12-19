import Foundation
import Combine
import CoreMotion
import UIKit
import QuartzCore
import Darwin

@MainActor
final class EMFAnomalyEngine: ObservableObject {
    @Published var isMagScopeActive: Bool = false
    @Published var magBaseX: Double = 0
    @Published var magBaseY: Double = 0
    @Published var magBaseZ: Double = 0
    @Published var magDeltaX: Double = 0
    @Published var magDeltaY: Double = 0
    @Published var magDeltaZ: Double = 0
    @Published var magAnomalyUT: Double = 0
    @Published var magHistory: [Double] = Array(repeating: 0, count: 60)
    @Published var magStatusText: String = "EMF Baseline Scope Standby"
    private var hasMagBaseline: Bool = false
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
        isMagScopeActive = true
        magStatusText = "Locking baseline field..."
        magHaptic.prepare()
        motion.subscribeDeviceMotion(ownerID: "instrument.emfAnomaly") { [weak self] data in
            guard let self, self.isMagScopeActive else { return }
            let x = data.magneticField.field.x
            let y = data.magneticField.field.y
            let z = data.magneticField.field.z
            if !self.hasMagBaseline {
                self.magBaseX = x; self.magBaseY = y; self.magBaseZ = z
                self.hasMagBaseline = true
                self.magStatusText = "Baseline locked — scan for anomalies"
            }
            let dx = x - self.magBaseX
            let dy = y - self.magBaseY
            let dz = z - self.magBaseZ
            let mag = Darwin.sqrt(dx * dx + dy * dy + dz * dz)
            self.magDeltaX = dx; self.magDeltaY = dy; self.magDeltaZ = dz
            self.magAnomalyUT = mag
            self.magHistory.append(mag)
            if self.magHistory.count > 60 { self.magHistory.removeFirst() }

            if mag > 80.0 {
                self.magStatusText = String(format: "Strong Anomaly (%.1f uT)", mag)
                let now = CACurrentMediaTime()
                if now - self.lastMagHapticTime >= 0.45 {
                    self.lastMagHapticTime = now
                    self.magHaptic.impactOccurred()
                }
            } else if mag > 25.0 {
                self.magStatusText = String(format: "Elevated Field (%.1f uT)", mag)
            } else {
                self.magStatusText = "Nominal Baseline"
            }
        }
    }

    func zeroMagBaseline() {
        guard let m = sharedContext?.motion else { return }
        magBaseX = m.magX; magBaseY = m.magY; magBaseZ = m.magZ
        hasMagBaseline = true
        magDeltaX = 0; magDeltaY = 0; magDeltaZ = 0; magAnomalyUT = 0
        magHistory = Array(repeating: 0, count: 60)
        magStatusText = "Baseline Re-Zeroed"
    }

    func stopMagScope() {
        isMagScopeActive = false
        sharedContext?.motion?.unsubscribeDeviceMotion(ownerID: "instrument.emfAnomaly")
        magStatusText = "EMF Baseline Scope Standby"
    }
}
