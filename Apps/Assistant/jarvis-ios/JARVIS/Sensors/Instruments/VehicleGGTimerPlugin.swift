import SwiftUI
import Combine
import Foundation
import CoreMotion
import CoreLocation
import QuartzCore
import Darwin

@MainActor
final class VehicleGGTimerPlugin: InstrumentPlugin, ObservableObject {
    let id = "plugin.vehicleGG"
    let title = "G-G Friction Circle & Accel Timer"
    let subtitle = "Lateral/longitudinal G polar plot, 0–60 mph, 0–100 km/h & 1/4-mile"
    let icon = "gauge.with.dots.needle.67percent"
    let accent = LabTheme.crimson
    let category = InstrumentCategory.motionPhysics

    let infoOverview = "Tracks real-time longitudinal (acceleration/braking) and lateral (cornering) G-forces on a motorsport G-G friction circle polar plot with peak-G telemetry, fused with GPS speed for 0–60 mph, 0–100 km/h, and quarter-mile split timers."
    let hardwareSource = "CoreMotion 50 Hz UserAcceleration | CoreLocation Dual-Frequency GPS Speed"
    let usageTips = "Mount the phone securely in the vehicle, tap Zero Mount to calibrate orientation, then tap Arm Launch Timer before accelerating from a standstill."

    @Published var isActive: Bool = false
    @Published var lateralG: Double = 0
    @Published var longitudinalG: Double = 0
    @Published var maxTotalG: Double = 0
    @Published var trailPoints: [(lat: Double, lon: Double)] = []

    @Published var isLaunchArmed: Bool = false
    @Published var zeroTo60Sec: Double? = nil
    @Published var zeroTo100KmhSec: Double? = nil
    @Published var quarterMileSec: Double? = nil
    @Published var liveSpeedMPH: Double = 0
    @Published var statusText: String = "G-G Meter Standby"

    private let motionManager = CMMotionManager()
    private let queue = OperationQueue()
    private var timer: Timer?
    private var zeroLat: Double = 0
    private var zeroLon: Double = 0
    private var launchStartMono: TimeInterval? = nil
    private var launchStartLoc: CLLocation? = nil
    private weak var boundContext: SharedSensorContext?

    init() {
        queue.maxConcurrentOperationCount = 1
    }

    func toggle(context: SharedSensorContext) {
        boundContext = context
        if isActive { pause() } else { start(context: context) }
    }

    func start(context: SharedSensorContext) {
        boundContext = context
        guard motionManager.isDeviceMotionAvailable else {
            statusText = "DeviceMotion unavailable"
            return
        }
        motionManager.deviceMotionUpdateInterval = 0.02
        motionManager.startDeviceMotionUpdates(to: queue) { [weak self] data, _ in
            guard let data else { return }
            let rawLat = data.userAcceleration.x
            let rawLon = data.userAcceleration.z
            Task { @MainActor [weak self] in
                guard let self else { return }
                let gx = rawLat - self.zeroLat
                let gz = rawLon - self.zeroLon
                self.lateralG = gx
                self.longitudinalG = gz
                let tot = sqrt(gx * gx + gz * gz)
                if tot > self.maxTotalG { self.maxTotalG = tot }
                self.trailPoints.append((gx, gz))
                if self.trailPoints.count > 80 { self.trailPoints.removeFirst() }
            }
        }
        isActive = true
        statusText = "Tracking G-G Friction Circle"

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
    }

    func armLaunchTimer() {
        zeroTo60Sec = nil
        zeroTo100KmhSec = nil
        quarterMileSec = nil
        launchStartMono = nil
        launchStartLoc = nil
        isLaunchArmed = true
        statusText = "Armed — launch when ready"
    }

    private func updateSpeedSplits() {
        guard let loc = boundContext?.location?.lastLocation else { return }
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
        if zeroTo60Sec == nil && mps >= 26.8224 {
            zeroTo60Sec = elapsed
        }
        if zeroTo100KmhSec == nil && mps >= 27.7778 {
            zeroTo100KmhSec = elapsed
        }
        if quarterMileSec == nil, let startLoc = launchStartLoc, loc.distance(from: startLoc) >= 402.336 {
            quarterMileSec = elapsed
            isLaunchArmed = false
            statusText = "1/4-Mile Split Complete"
        }
    }

    func pause() {
        motionManager.stopDeviceMotionUpdates()
        timer?.invalidate(); timer = nil
        isActive = false
        isLaunchArmed = false
        statusText = "G-G Meter Standby"
    }

    func resume() {}

    func makeBody(compact: Bool, context: SharedSensorContext) -> AnyView {
        AnyView(VehicleGGTimerView(plugin: self, context: context, compact: compact))
    }
}

private struct VehicleGGTimerView: View {
    @ObservedObject var plugin: VehicleGGTimerPlugin
    @ObservedObject var context: SharedSensorContext
    let compact: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(String(format: "%.1f mph | Peak %.2f g", plugin.liveSpeedMPH, plugin.maxTotalG))
                        .font(.system(size: 16, weight: .bold, design: .monospaced))
                        .foregroundStyle(LabTheme.primaryText)
                    Text(plugin.statusText)
                        .font(.system(size: 11))
                        .foregroundStyle(LabTheme.secondaryText)
                }
                Spacer()
                Button(plugin.isActive ? "Stop" : "Start") { plugin.toggle(context: context) }
                    .font(.system(size: 12, weight: .bold))
                    .padding(.horizontal, 12)
                    .frame(minHeight: 38)
                    .background(plugin.isActive ? LabTheme.crimson.opacity(0.14) : LabTheme.crimson.opacity(0.10))
                    .foregroundStyle(LabTheme.crimson)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
            }

            HStack(spacing: 10) {
                MetricCell(label: "0-60 MPH", value: plugin.zeroTo60Sec.map { String(format: "%.2f s", $0) } ?? "--")
                MetricCell(label: "0-100 KMH", value: plugin.zeroTo100KmhSec.map { String(format: "%.2f s", $0) } ?? "--")
                MetricCell(label: "1/4 MILE", value: plugin.quarterMileSec.map { String(format: "%.2f s", $0) } ?? "--")
            }

            if !compact {
                Canvas { ctx, size in
                    let center = CGPoint(x: size.width / 2, y: size.height / 2)
                    let r = min(size.width, size.height) * 0.42
                    for ring in [0.33, 0.66, 1.0] {
                        let rr = r * ring
                        ctx.stroke(Path(ellipseIn: CGRect(x: center.x - rr, y: center.y - rr, width: rr * 2, height: rr * 2)), with: .color(LabTheme.hairline), lineWidth: 1)
                    }
                    for pt in plugin.trailPoints {
                        let px = center.x + CGFloat(max(-1.5, min(1.5, pt.lat)) / 1.5) * r
                        let py = center.y - CGFloat(max(-1.5, min(1.5, pt.lon)) / 1.5) * r
                        ctx.fill(Path(ellipseIn: CGRect(x: px - 2, y: py - 2, width: 4, height: 4)), with: .color(LabTheme.crimson.opacity(0.35)))
                    }
                    let px = center.x + CGFloat(max(-1.5, min(1.5, plugin.lateralG)) / 1.5) * r
                    let py = center.y - CGFloat(max(-1.5, min(1.5, plugin.longitudinalG)) / 1.5) * r
                    ctx.fill(Path(ellipseIn: CGRect(x: px - 5, y: py - 5, width: 10, height: 10)), with: .color(LabTheme.crimson))
                }
                .frame(height: 130)
                .background(LabTheme.wellSurface)
                .clipShape(RoundedRectangle(cornerRadius: 10))

                HStack(spacing: 8) {
                    Button("Zero Mount") { plugin.zeroMount() }
                        .font(.system(size: 11, weight: .bold))
                        .frame(maxWidth: .infinity, minHeight: 34)
                        .background(LabTheme.wellSurface)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                    Button(plugin.isLaunchArmed ? "Armed..." : "Arm Launch Timer") { plugin.armLaunchTimer() }
                        .font(.system(size: 11, weight: .bold))
                        .frame(maxWidth: .infinity, minHeight: 34)
                        .background(LabTheme.cobalt.opacity(0.14))
                        .foregroundStyle(LabTheme.cobalt)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                }
            }
        }
    }
}
