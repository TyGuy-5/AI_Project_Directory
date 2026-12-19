import Foundation
import Combine
import CoreMotion

@MainActor
final class HeadphoneMotionSensorManager: ObservableObject {
    @Published var isAvailable: Bool = false
    @Published var isActive: Bool = false
    @Published var statusText: String = "Tap Start while wearing AirPods Pro/Max"
    @Published var headPitchDeg: Double = 0
    @Published var headRollDeg: Double = 0
    @Published var headYawDeg: Double = 0
    @Published var headAccelG: Double = 0

    private let manager = CMHeadphoneMotionManager()
    private let queue = OperationQueue()
    private var generation: Int = 0

    init() {
        queue.maxConcurrentOperationCount = 1
        isAvailable = manager.isDeviceMotionAvailable
    }

    func toggle() {
        if isActive { stop() } else { start() }
    }

    func start() {
        isAvailable = manager.isDeviceMotionAvailable
        guard isAvailable else {
            statusText = "No compatible AirPods / Beats IMU detected"
            return
        }
        generation &+= 1
        let gen = generation
        isActive = true
        statusText = "Streaming Headphone 9-Axis IMU..."
        manager.startDeviceMotionUpdates(to: queue) { [weak self] data, err in
            if let err {
                let msg = err.localizedDescription
                Task { @MainActor [weak self] in
                    guard let self, self.generation == gen else { return }
                    self.statusText = "Headphone Error: \(msg)"
                    self.isActive = false
                }
                return
            }
            guard let data else { return }
            let p = data.attitude.pitch * 180.0 / .pi
            let r = data.attitude.roll * 180.0 / .pi
            let y = data.attitude.yaw * 180.0 / .pi
            let g = Darwin.sqrt((data.userAcceleration.x * data.userAcceleration.x) + (data.userAcceleration.y * data.userAcceleration.y) + (data.userAcceleration.z * data.userAcceleration.z))
            Task { @MainActor [weak self] in
                guard let self, self.generation == gen, self.isActive else { return }
                self.headPitchDeg = p
                self.headRollDeg = r
                self.headYawDeg = y
                self.headAccelG = g
                self.statusText = "AirPods Connected | Live"
            }
        }
    }

    func stop() {
        generation &+= 1
        manager.stopDeviceMotionUpdates()
        isActive = false
        statusText = "Paused"
    }
}
