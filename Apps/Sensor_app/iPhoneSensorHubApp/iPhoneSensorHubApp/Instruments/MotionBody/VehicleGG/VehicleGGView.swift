import SwiftUI
import Combine
import Foundation
import CoreMotion
import CoreLocation
import QuartzCore
import Darwin

struct VehicleGGTimerView: View {
    @ObservedObject var plugin: VehicleGGTimerPlugin
    @ObservedObject var context: SharedSensorContext
    let compact: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(String(format: "%.1f mph | Peak %.2f g", plugin.liveSpeedMPH, plugin.maxTotalG))
                        .font(.system(size: 16, weight: .bold, design: .monospaced))
                        .monospacedDigit()
                        .foregroundStyle(LabTheme.primaryText)
                    Text(plugin.statusText)
                        .font(.system(size: 11))
                        .foregroundStyle(LabTheme.secondaryText)
                }
                Spacer()
                Button(plugin.isActive ? "Stop" : "Start") { plugin.toggle(context: context) }
                    .buttonStyle(LabActionButtonStyle(color: LabTheme.crimson, isActive: plugin.isActive))
            }

            HStack(spacing: 8) {
                MetricCell(label: "0–60 MPH", value: plugin.zeroTo60Sec.map { String(format: "%.2f s", $0) } ?? "--")
                MetricCell(label: "0–100 KMH", value: plugin.zeroTo100KmhSec.map { String(format: "%.2f s", $0) } ?? "--")
                MetricCell(label: "1/4 MILE", value: plugin.quarterMileSec.map { String(format: "%.2f s", $0) } ?? "--")
            }

            if !compact {
                HStack(spacing: 8) {
                    MetricCell(label: "LATERAL", value: String(format: "%+.2f g", plugin.lateralG))
                    MetricCell(label: "LONGITUD.", value: String(format: "%+.2f g", plugin.longitudinalG))
                }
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
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(LabTheme.hairline, lineWidth: 1))
                .clipShape(RoundedRectangle(cornerRadius: 10))

                Toggle("Invert Longitudinal Axis (Dash Flip)", isOn: $plugin.invertLongitudinal)
                    .font(.system(size: 11.5, weight: .semibold))

                HStack(spacing: 8) {
                    Button("Zero Mount") { plugin.zeroMount() }
                        .buttonStyle(LabActionButtonStyle(color: LabTheme.slate))
                        .frame(maxWidth: .infinity)
                    Button(plugin.isLaunchArmed ? "Armed..." : "Arm Launch Timer") { plugin.armLaunchTimer() }
                        .buttonStyle(LabActionButtonStyle(color: LabTheme.cobalt, isActive: plugin.isLaunchArmed))
                        .frame(maxWidth: .infinity)
                        .disabled(!plugin.isActive)
                }
            }
        }
    }
}
