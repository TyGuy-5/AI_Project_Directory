import SwiftUI
import Combine
import Foundation
import NearbyInteraction
import MultipeerConnectivity
import UIKit
import simd

struct UWBRadarView: View {
    @ObservedObject var plugin: UWBRadarPlugin
    let compact: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(plugin.distanceMeters.map { String(format: "%.2f m (%.0f cm)", $0, $0 * 100) } ?? (plugin.isSupported ? "Waiting UWB..." : "No UWB Chip"))
                        .font(.system(size: 18, weight: .bold, design: .monospaced))
                        .monospacedDigit()
                        .foregroundStyle(LabTheme.primaryText)
                    Text(plugin.statusText)
                        .font(.system(size: 11))
                        .foregroundStyle(LabTheme.secondaryText)
                        .lineLimit(1)
                }
                Spacer()
                Button(plugin.isActive ? "Stop" : "Start UWB") { plugin.toggle() }
                    .buttonStyle(LabActionButtonStyle(color: plugin.isActive ? LabTheme.crimson : LabTheme.cobalt, isActive: plugin.isActive))
                    .disabled(!plugin.isSupported)
            }

            HStack(spacing: 8) {
                MetricCell(label: "PEER", value: plugin.peerName)
                MetricCell(label: "AZ / HORIZ", value: plugin.azimuthDeg.map { String(format: "%+.1f°", $0) } ?? (plugin.horizontalAngleDeg.map { String(format: "%+.1f°", $0) } ?? "--"))
                MetricCell(label: "ELEVATION", value: plugin.elevationDeg.map { String(format: "%+.1f°", $0) } ?? "--")
            }

            if !compact {
                Canvas { ctx, size in
                    let center = CGPoint(x: size.width / 2, y: size.height / 2)
                    let radius = min(size.width, size.height) * 0.40
                    for (frac, lbl) in [(0.33, "3.3m"), (0.66, "6.6m"), (1.0, "10m")] {
                        let r = radius * frac
                        let rect = CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2)
                        ctx.stroke(Path(ellipseIn: rect), with: .color(LabTheme.hairline), lineWidth: 1)
                        ctx.draw(Text(lbl).font(.system(size: 8, design: .monospaced)).foregroundStyle(LabTheme.secondaryText), at: CGPoint(x: center.x + r - 10, y: center.y - 6))
                    }
                    var cross = Path()
                    cross.move(to: CGPoint(x: center.x - radius, y: center.y))
                    cross.addLine(to: CGPoint(x: center.x + radius, y: center.y))
                    cross.move(to: CGPoint(x: center.x, y: center.y - radius))
                    cross.addLine(to: CGPoint(x: center.x, y: center.y + radius))
                    ctx.stroke(cross, with: .color(LabTheme.hairline), lineWidth: 1)

                    if let dist = plugin.distanceMeters {
                        let azRad = (plugin.azimuthDeg ?? plugin.horizontalAngleDeg ?? 0) * .pi / 180.0
                        let normDist = min(1.0, Double(dist) / 10.0)
                        let px = center.x + CGFloat(sin(azRad) * normDist) * radius
                        let py = center.y - CGFloat(cos(azRad) * normDist) * radius
                        ctx.fill(Path(ellipseIn: CGRect(x: px - 6, y: py - 6, width: 12, height: 12)), with: .color(LabTheme.cobalt))
                    }
                }
                .frame(height: 124)
                .background(LabTheme.wellSurface)
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(LabTheme.hairline, lineWidth: 1))
                .clipShape(RoundedRectangle(cornerRadius: 10))

                if plugin.distanceMeters != nil {
                    SparklineChartView(values: plugin.rangeHistory, color: LabTheme.cobalt, title: "RANGE HISTORY (m)", unit: "m")
                }
            }
        }
    }
}
