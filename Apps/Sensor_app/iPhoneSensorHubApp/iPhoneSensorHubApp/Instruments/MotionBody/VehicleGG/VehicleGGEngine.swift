import Combine
import Foundation
import CoreMotion
import CoreLocation
import QuartzCore
import simd
import Darwin

@MainActor
final class VehicleGGTimerPlugin: ObservableObject {
    let id = "plugin.vehicleGG"

    var isRunning: Bool { isActive }

    @Published var isActive: Bool = false
    @Published var lateralG: Double = 0
    @Published var longitudinalG: Double = 0
    @Published var maxTotalG: Double = 0
    @Published var trailPoints: [(lat: Double, lon: Double)] = []
    @Published var invertLongitudinal: Bool = false

    @Published var isLaunchArmed: Bool = false
    @Published var zeroTo60Sec: Double? = nil
    @Published var zeroTo100KmhSec: Double? = nil
    @Published var quarterMileSec: Double? = nil
    @Published var liveSpeedMPH: Double = 0
    @Published var statusText: String = "G-G Meter Standby"

    private var timer: Timer?
    private var launchStartMono: TimeInterval? = nil
    private var launchStartLoc: CLLocation? = nil

    // Gravity-aligned orthonormal vehicle frame in device coordinates
    private var hasMountBasis: Bool = false
    private var latestGravity: SIMD3<Double> = SIMD3(0, -1, 0)
    private var latestUserAccel: SIMD3<Double> = .zero
    private var basisRight: SIMD3<Double> = SIMD3(1, 0, 0)
    private var basisForward: SIMD3<Double> = SIMD3(0, 0, -1)
    private var biasLat: Double = 0
    private var biasLon: Double = 0
    weak var boundContext: SharedSensorContext?

    func toggle(context: SharedSensorContext) {
        boundContext = context
        if isActive { pause() } else { start(context: context) }
    }

    func start(context: SharedSensorContext) {
        boundContext = context
        guard let motion = context.motion else {
            statusText = "Motion manager unavailable"
            return
        }
        if !motion.isActive { motion.start() }
        context.location?.requestLocation(ownerID: id, needsHeading: false)

        maxTotalG = 0
        lateralG = 0
        longitudinalG = 0
        hasMountBasis = false
        biasLat = 0
        biasLon = 0
        trailPoints.removeAll()
        isActive = true
        statusText = "Tracking G-G Circle (50 Hz, gravity-aligned)"
        context.setPluginActive(id, isActive: true)

        motion.requestRate(50.0, ownerID: id)
        motion.subscribeDeviceMotion(ownerID: id) { [weak self] data in
            guard let self, self.isActive else { return }
            let g = SIMD3<Double>(data.gravity.x, data.gravity.y, data.gravity.z)
            let ua = SIMD3<Double>(data.userAcceleration.x, data.userAcceleration.y, data.userAcceleration.z)
            self.latestGravity = g
            self.latestUserAccel = ua

            if !self.hasMountBasis {
                self.calibrateBasis(fromGravity: g, userAccel: .zero)
            }

            // CoreMotion userAcceleration points opposite inertial acceleration:
            // accelerating forward along +basisForward yields userAcceleration along -basisForward.
            let lonSign = self.invertLongitudinal ? 1.0 : -1.0
            let rawLat = simd_dot(ua, self.basisRight) - self.biasLat
            let rawLon = lonSign * simd_dot(ua, self.basisForward) - self.biasLon

            // Mild low-pass (alpha=0.30 @ 50 Hz, ~3 Hz corner) rejects cabin buzz while preserving braking/shifts
            let gx = self.lateralG * 0.70 + rawLat * 0.30
            let gz = self.longitudinalG * 0.70 + rawLon * 0.30
            self.lateralG = gx
            self.longitudinalG = gz

            let tot = Darwin.sqrt(gx * gx + gz * gz)
            if tot > self.maxTotalG { self.maxTotalG = tot }
            self.trailPoints.append((gx, gz))
            if self.trailPoints.count > 80 { self.trailPoints.removeFirst() }
        }

        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.updateSpeedSplits()
            }
        }
    }

    /// Locks the current mount pitch/roll angle into an orthonormal horizontal vehicle basis
    /// so vertical bumps never bleed into longitudinal/lateral G.
    func zeroMount() {
        calibrateBasis(fromGravity: latestGravity, userAccel: latestUserAccel)
        maxTotalG = 0
        lateralG = 0
        longitudinalG = 0
        trailPoints.removeAll()
        statusText = isActive ? "Mount tilt & bias calibrated" : "Mount calibration stored"
    }

    private func calibrateBasis(fromGravity g: SIMD3<Double>, userAccel ua: SIMD3<Double>) {
        let gLen = simd_length(g)
        guard gLen > 0.2 else { return }

        // Vehicle "Up" points opposite gravity
        let up = -g / gLen

        // Choose reference forward axis depending on whether phone is mounted upright/tilted or lying flat
        let refForward: SIMD3<Double> = abs(up.z) < 0.85
            ? SIMD3<Double>(0, 0, -1) // Screen facing driver -> rear of phone points toward hood
            : SIMD3<Double>(0, 1, 0)  // Flat on console -> top edge of phone points toward hood

        // Project refForward onto horizontal plane perpendicular to gravity
        var fwd = refForward - simd_dot(refForward, up) * up
        if simd_length(fwd) < 1e-4 {
            fwd = SIMD3<Double>(0, 1, 0) - simd_dot(SIMD3<Double>(0, 1, 0), up) * up
        }
        fwd = simd_normalize(fwd)

        // Right-handed horizontal lateral axis (Right = Forward x Up)
        let right = simd_normalize(simd_cross(fwd, up))

        basisForward = fwd
        basisRight = right
        hasMountBasis = true

        let lonSign = invertLongitudinal ? 1.0 : -1.0
        biasLat = simd_dot(ua, right)
        biasLon = lonSign * simd_dot(ua, fwd)
    }

    func armLaunchTimer() {
        guard isActive else {
            statusText = "Tap Start first to arm launch timer"
            return
        }
        zeroTo60Sec = nil
        zeroTo100KmhSec = nil
        quarterMileSec = nil
        launchStartMono = nil
        launchStartLoc = nil
        isLaunchArmed = true
        statusText = "Armed — launch when ready"
    }

    private func updateSpeedSplits() {
        guard isActive, let loc = boundContext?.location?.lastLocation else { return }
        guard abs(loc.timestamp.timeIntervalSinceNow) < 4.0, loc.horizontalAccuracy >= 0, loc.horizontalAccuracy <= 40.0 else {
            return
        }
        let mps = max(0, loc.speed)
        liveSpeedMPH = mps * 2.23694

        guard isLaunchArmed else { return }
        if launchStartMono == nil && mps > 1.0 {
            launchStartMono = CACurrentMediaTime()
            launchStartLoc = loc
            statusText = "Run in progress..."
        }
        guard let t0 = launchStartMono else { return }
        let elapsed = CACurrentMediaTime() - t0
        if zeroTo60Sec == nil && mps >= 26.8224 { zeroTo60Sec = elapsed }
        if zeroTo100KmhSec == nil && mps >= 27.7778 { zeroTo100KmhSec = elapsed }
        if quarterMileSec == nil, let startLoc = launchStartLoc, loc.distance(from: startLoc) >= 402.336 {
            quarterMileSec = elapsed
            isLaunchArmed = false
            statusText = "1/4-Mile Split Complete"
        }
    }

    func pause() {
        boundContext?.motion?.unsubscribeDeviceMotion(ownerID: id)
        boundContext?.motion?.releaseRate(ownerID: id)
        boundContext?.location?.releaseLocation(ownerID: id)
        timer?.invalidate(); timer = nil
        isActive = false
        isLaunchArmed = false
        statusText = "G-G Meter Standby"
        boundContext?.setPluginActive(id, isActive: false)
    }

    func resume() {}
}
