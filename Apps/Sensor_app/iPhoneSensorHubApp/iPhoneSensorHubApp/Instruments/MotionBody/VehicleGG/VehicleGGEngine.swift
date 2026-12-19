import Combine
import Foundation
import CoreMotion
import CoreLocation
import QuartzCore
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
    private var zeroLat: Double = 0
    private var zeroLon: Double = 0
    private var launchStartMono: TimeInterval? = nil
    private var launchStartLoc: CLLocation? = nil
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
        if context.location?.isActive == false { context.location?.start() }

        maxTotalG = 0
        trailPoints.removeAll()
        isActive = true
        statusText = "Tracking G-G Friction Circle (50 Hz shared)"
        context.setPluginActive(id, isActive: true)

        motion.requestRate(50.0, ownerID: id)
        motion.subscribeDeviceMotion(ownerID: id) { [weak self] data in
            guard let self, self.isActive else { return }
            let rawLat = data.userAcceleration.x
            let rawLon = (self.invertLongitudinal ? -1.0 : 1.0) * data.userAcceleration.z
            let gx = rawLat - self.zeroLat
            let gz = rawLon - self.zeroLon
            self.lateralG = gx
            self.longitudinalG = gz
            let tot = sqrt(gx * gx + gz * gz)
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

    func zeroMount() {
        zeroLat += lateralG
        zeroLon += longitudinalG
        maxTotalG = 0
        trailPoints.removeAll()
        statusText = isActive ? "Mount bias zeroed" : "Zero stored"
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
        // Ignore stale (> 4s) or very poor accuracy GPS fixes so launch never false-triggers.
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
        timer?.invalidate(); timer = nil
        isActive = false
        isLaunchArmed = false
        statusText = "G-G Meter Standby"
        boundContext?.setPluginActive(id, isActive: false)
    }

    func resume() {}

}
