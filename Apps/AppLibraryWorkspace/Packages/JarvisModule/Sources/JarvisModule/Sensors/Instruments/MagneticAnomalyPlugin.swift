import SwiftUI
import Combine
import Foundation
import CoreMotion
import UIKit
import Darwin

@MainActor
final class MagneticAnomalyPlugin: InstrumentPlugin, ObservableObject {
    let id = "plugin.magneticAnomaly"
    let title = "Magnetic Anomaly 3D Scope"
    let subtitle = "Zero-calibrated EMF stud, magnet & ferromagnetic metal detector"
    let icon = "shield.lefthalf.filled.badge.checkmark"
    let accent = LabTheme.navy
    let category = InstrumentCategory.motionPhysics

    let infoOverview = "Reads the 3-axis magnetometer, captures Earth's ambient vector during Zero-Cal, and subtracts it in real time to isolate ferromagnetic studs, nails, wiring, or magnets with a 3D anomaly vector projection and proximity strength gauge."
    let hardwareSource = "CoreMotion CMMotionManager Magnetometer | 3D Baseline Vector Subtraction"
    let usageTips = "Hold the iPhone flat against an empty patch of drywall, tap Zero Baseline, then slide slowly along the wall to detect nails, steel studs, or concealed magnets."

    @Published var isActive: Bool = false
    @Published var deltaX: Double = 0
    @Published var deltaY: Double = 0
    @Published var deltaZ: Double = 0
    @Published var anomalyMagnitudeUT: Double = 0
    @Published var history: [Double] = Array(repeating: 0, count: 48)
    @Published var statusText: String = "Magnetic Scope Standby"

    private var baseX: Double = 0
    private var baseY: Double = 0
    private var baseZ: Double = 0
    private var rawX: Double = 0
    private var rawY: Double = 0
    private var rawZ: Double = 0
    private var hasBaseline: Bool = false
    private let motionManager = CMMotionManager()
    private let queue = OperationQueue()

    init() {
        queue.maxConcurrentOperationCount = 1
    }

    func toggle() {
        if isActive { pause() } else { start() }
    }

    func start() {
        guard motionManager.isMagnetometerAvailable else {
            statusText = "Magnetometer unavailable"
            return
        }
        hasBaseline = false
        motionManager.magnetometerUpdateInterval = 0.05
        motionManager.startMagnetometerUpdates(to: queue) { [weak self] data, _ in
            guard let data else { return }
            let mx = data.magneticField.x
            let my = data.magneticField.y
            let mz = data.magneticField.z
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.rawX = mx; self.rawY = my; self.rawZ = mz
                if !self.hasBaseline {
                    self.baseX = mx; self.baseY = my; self.baseZ = mz
                    self.hasBaseline = true
                }
                self.deltaX = mx - self.baseX
                self.deltaY = my - self.baseY
                self.deltaZ = mz - self.baseZ
                let mag = sqrt(self.deltaX * self.deltaX + self.deltaY * self.deltaY + self.deltaZ * self.deltaZ)
                self.anomalyMagnitudeUT = mag
                self.history.append(mag)
                if self.history.count > 48 { self.history.removeFirst() }
                if mag > 80 {
                    self.statusText = "Strong Ferromagnetic Target!"
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                } else if mag > 25 {
                    self.statusText = "Anomaly Detected"
                } else {
                    self.statusText = "Baseline Clear"
                }
            }
        }
        isActive = true
        statusText = "Calibrating baseline..."
    }

    func zeroBaseline() {
        baseX = rawX; baseY = rawY; baseZ = rawZ
        hasBaseline = true
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    }

    func pause() {
        motionManager.stopMagnetometerUpdates()
        isActive = false
        statusText = "Magnetic Scope Standby"
    }

    func resume() {}

    func makeBody(compact: Bool, context: SharedSensorContext) -> AnyView {
        AnyView(MagneticAnomalyView(plugin: self, compact: compact))
    }
}

private struct MagneticAnomalyView: View {
    @ObservedObject var plugin: MagneticAnomalyPlugin
    let compact: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(String(format: "ΔB %.1f µT", plugin.anomalyMagnitudeUT))
                        .font(.system(size: 18, weight: .bold, design: .monospaced))
                        .foregroundStyle(plugin.anomalyMagnitudeUT > 60 ? LabTheme.crimson : LabTheme.primaryText)
                    Text(plugin.statusText)
                        .font(.system(size: 11))
                        .foregroundStyle(LabTheme.secondaryText)
                }
                Spacer()
                Button(plugin.isActive ? "Stop" : "Detect") { plugin.toggle() }
                    .font(.system(size: 12, weight: .bold))
                    .padding(.horizontal, 12)
                    .frame(minHeight: 38)
                    .background(plugin.isActive ? LabTheme.crimson.opacity(0.14) : LabTheme.navy.opacity(0.14))
                    .foregroundStyle(plugin.isActive ? LabTheme.crimson : LabTheme.navy)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
            }

            HStack(spacing: 10) {
                MetricCell(label: "ΔX (µT)", value: String(format: "%+.1f", plugin.deltaX))
                MetricCell(label: "ΔY (µT)", value: String(format: "%+.1f", plugin.deltaY))
                MetricCell(label: "ΔZ (µT)", value: String(format: "%+.1f", plugin.deltaZ))
            }

            if !compact {
                HStack(spacing: 10) {
                    Canvas { ctx, size in
                        let c = CGPoint(x: size.width / 2, y: size.height / 2)
                        let r = min(size.width, size.height) * 0.42
                        ctx.stroke(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)), with: .color(LabTheme.hairline), lineWidth: 1)
                        let nx = max(-1.0, min(1.0, plugin.deltaX / 120.0))
                        let ny = max(-1.0, min(1.0, plugin.deltaY / 120.0))
                        let tip = CGPoint(x: c.x + CGFloat(nx) * r, y: c.y - CGFloat(ny) * r)
                        var vec = Path()
                        vec.move(to: c)
                        vec.addLine(to: tip)
                        ctx.stroke(vec, with: .color(LabTheme.navy), lineWidth: 2.5)
                        ctx.fill(Path(ellipseIn: CGRect(x: tip.x - 4, y: tip.y - 4, width: 8, height: 8)), with: .color(LabTheme.crimson))
                    }
                    .frame(width: 110, height: 110)
                    .background(LabTheme.wellSurface)
                    .clipShape(RoundedRectangle(cornerRadius: 10))

                    VStack(spacing: 8) {
                        Button("Zero Baseline") { plugin.zeroBaseline() }
                            .font(.system(size: 12, weight: .bold))
                            .frame(maxWidth: .infinity, minHeight: 36)
                            .background(LabTheme.cobalt.opacity(0.14))
                            .foregroundStyle(LabTheme.cobalt)
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                        SparklineChartView(values: plugin.history, color: LabTheme.navy, title: "ANOMALY |ΔB|", unit: "µT")
                    }
                }
            }
        }
    }
}
