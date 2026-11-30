import SwiftUI
import Combine
import Foundation
import CoreMotion
import Darwin

@MainActor
final class IndoorPDRPlugin: InstrumentPlugin, ObservableObject {
    let id = "plugin.indoorPDR"
    let title = "Indoor PDR Dead Reckoning Plotter"
    let subtitle = "Pedometer steps + compass/gyro heading indoor 2D path map"
    let icon = "figure.walk.motion"
    let accent = LabTheme.emerald
    let category = InstrumentCategory.motionPhysics

    let infoOverview = "Fuses CMPedometer step detection and distance with compass/IMU heading to plot a live 2D walking breadcrumb trail indoors where GPS signals cannot penetrate."
    let hardwareSource = "CMPedometer Step Stream | CoreLocation/CoreMotion Heading | Dead Reckoning"
    let usageTips = "Hold the iPhone pointing forward, tap Start PDR, and walk normally. Adjust stride length if needed for custom calibration."

    @Published var isActive: Bool = false
    @Published var stepCount: Int = 0
    @Published var strideLengthM: Double = 0.72
    @Published var totalDistanceM: Double = 0
    @Published var displacementM: Double = 0
    @Published var pathPoints: [CGPoint] = [.zero]
    @Published var statusText: String = "PDR Standby"

    private let pedometer = CMPedometer()
    private var lastReportedSteps: Int = 0
    private weak var boundContext: SharedSensorContext?

    func toggle(context: SharedSensorContext) {
        boundContext = context
        if isActive { pause() } else { start(context: context) }
    }

    func start(context: SharedSensorContext) {
        boundContext = context
        guard CMPedometer.isStepCountingAvailable() else {
            statusText = "Pedometer unavailable"
            return
        }
        resetPath()
        pedometer.startUpdates(from: Date()) { [weak self] data, _ in
            guard let data else { return }
            let steps = data.numberOfSteps.intValue
            Task { @MainActor [weak self] in
                guard let self, self.isActive else { return }
                let deltaSteps = max(0, steps - self.lastReportedSteps)
                self.lastReportedSteps = steps
                self.stepCount = steps
                if deltaSteps > 0 {
                    let headingDeg = self.boundContext?.location?.trueHeadingDeg
                        ?? self.boundContext?.location?.magneticHeadingDeg
                        ?? -(self.boundContext?.motion?.yawDeg ?? 0)
                    let rad = headingDeg * .pi / 180.0
                    let stepDist = Double(deltaSteps) * self.strideLengthM
                    self.totalDistanceM += stepDist
                    let last = self.pathPoints.last ?? .zero
                    let next = CGPoint(
                        x: last.x + CGFloat(sin(rad) * stepDist),
                        y: last.y + CGFloat(cos(rad) * stepDist)
                    )
                    self.pathPoints.append(next)
                    self.displacementM = sqrt(Double(next.x * next.x + next.y * next.y))
                }
            }
        }
        isActive = true
        statusText = "Tracking indoor path..."
    }

    func resetPath() {
        lastReportedSteps = 0
        stepCount = 0
        totalDistanceM = 0
        displacementM = 0
        pathPoints = [.zero]
    }

    func pause() {
        pedometer.stopUpdates()
        isActive = false
        statusText = "PDR Standby"
    }

    func resume() {}

    func makeBody(compact: Bool, context: SharedSensorContext) -> AnyView {
        AnyView(IndoorPDRView(plugin: self, context: context, compact: compact))
    }
}

private struct IndoorPDRView: View {
    @ObservedObject var plugin: IndoorPDRPlugin
    @ObservedObject var context: SharedSensorContext
    let compact: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(String(format: "%d Steps | %.1f m", plugin.stepCount, plugin.totalDistanceM))
                        .font(.system(size: 16, weight: .bold, design: .monospaced))
                        .foregroundStyle(LabTheme.primaryText)
                    Text(plugin.statusText)
                        .font(.system(size: 11))
                        .foregroundStyle(LabTheme.secondaryText)
                }
                Spacer()
                Button(plugin.isActive ? "Stop" : "Start PDR") { plugin.toggle(context: context) }
                    .font(.system(size: 12, weight: .bold))
                    .padding(.horizontal, 12)
                    .frame(minHeight: 38)
                    .background(plugin.isActive ? LabTheme.crimson.opacity(0.14) : LabTheme.emerald.opacity(0.14))
                    .foregroundStyle(plugin.isActive ? LabTheme.crimson : LabTheme.emerald)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
            }

            HStack(spacing: 10) {
                MetricCell(label: "PATH LEN", value: String(format: "%.1f m", plugin.totalDistanceM))
                MetricCell(label: "ORIGIN DIST", value: String(format: "%.1f m", plugin.displacementM))
                MetricCell(label: "STRIDE", value: String(format: "%.2f m", plugin.strideLengthM))
            }

            if !compact {
                Canvas { ctx, size in
                    let xs = plugin.pathPoints.map(\.x)
                    let ys = plugin.pathPoints.map(\.y)
                    let minX = min(-2, xs.min() ?? -2), maxX = max(2, xs.max() ?? 2)
                    let minY = min(-2, ys.min() ?? -2), maxY = max(2, ys.max() ?? 2)
                    let span = max(maxX - minX, maxY - minY, 4)
                    let pad: CGFloat = 14
                    let scale = min(size.width - pad * 2, size.height - pad * 2) / span
                    let cx = size.width / 2 - ((minX + maxX) / 2) * scale
                    let cy = size.height / 2 + ((minY + maxY) / 2) * scale

                    var path = Path()
                    for (i, pt) in plugin.pathPoints.enumerated() {
                        let p = CGPoint(x: cx + pt.x * scale, y: cy - pt.y * scale)
                        if i == 0 { path.move(to: p) } else { path.addLine(to: p) }
                    }
                    ctx.stroke(path, with: .color(LabTheme.emerald), lineWidth: 2.2)

                    if let last = plugin.pathPoints.last {
                        let p = CGPoint(x: cx + last.x * scale, y: cy - last.y * scale)
                        ctx.fill(Path(ellipseIn: CGRect(x: p.x - 4, y: p.y - 4, width: 8, height: 8)), with: .color(LabTheme.cobalt))
                    }
                }
                .frame(height: 130)
                .background(LabTheme.wellSurface)
                .clipShape(RoundedRectangle(cornerRadius: 10))

                HStack {
                    Text(String(format: "Stride: %.2f m", plugin.strideLengthM))
                        .font(.system(size: 11, design: .monospaced))
                    Slider(value: $plugin.strideLengthM, in: 0.4...1.2, step: 0.02)
                    Button("Reset") { plugin.resetPath() }
                        .font(.system(size: 11, weight: .bold))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 5)
                        .background(LabTheme.wellSurface)
                        .clipShape(RoundedRectangle(cornerRadius: 7))
                }
            }
        }
    }
}
