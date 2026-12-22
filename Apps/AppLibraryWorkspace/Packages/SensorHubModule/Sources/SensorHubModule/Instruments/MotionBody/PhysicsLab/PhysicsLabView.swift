import SwiftUI
import Combine
import Foundation
import CoreMotion
import Darwin

struct PhysicsLabView: View {
    @ObservedObject var plugin: PhysicsLabPlugin
    @ObservedObject var context: SharedSensorContext
    let compact: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(plugin.mode == .freeFall
                         ? (plugin.estimatedHeightM.map { String(format: "Drop: %.2f m", $0) } ?? String(format: "Live %.2f g", plugin.liveG))
                         : (plugin.estimatedGravityG.map { String(format: "g = %.3f m/s²", $0) } ?? "Pendulum Ready"))
                        .font(.system(size: 17, weight: .bold, design: .monospaced))
                        .monospacedDigit()
                        .foregroundStyle(LabTheme.primaryText)
                    Text(plugin.statusText)
                        .font(.system(size: 11))
                        .foregroundStyle(LabTheme.secondaryText)
                        .lineLimit(1)
                }
                Spacer()
                Button(plugin.isArmed ? "Stop" : "Arm") { plugin.toggleArm(context: context) }
                    .buttonStyle(LabActionButtonStyle(color: plugin.isArmed ? LabTheme.crimson : LabTheme.amber, isActive: plugin.isArmed))
            }

            if !compact {
                LabSegmentBar(items: PhysicsExperimentMode.allCases, selection: $plugin.mode, title: \.rawValue, accent: LabTheme.amber)

                if plugin.mode == .freeFall {
                    HStack(spacing: 8) {
                        MetricCell(label: "FALL TIME", value: plugin.freeFallTimeSec.map { String(format: "%.3f s", $0) } ?? "--")
                        MetricCell(label: "DROP HEIGHT", value: plugin.estimatedHeightM.map { String(format: "%.2f m", $0) } ?? "--")
                        MetricCell(label: "LIVE ACCEL", value: String(format: "%.2f g", plugin.liveG))
                    }
                } else {
                    HStack {
                        Text(String(format: "String L: %.2f m", plugin.pendulumLengthM))
                            .font(.system(size: 11, design: .monospaced))
                        Slider(value: $plugin.pendulumLengthM, in: 0.15...2.0, step: 0.05)
                    }
                    HStack(spacing: 8) {
                        MetricCell(label: "PERIOD T", value: plugin.pendulumPeriodSec.map { String(format: "%.3f s", $0) } ?? "--")
                        MetricCell(label: "EST GRAVITY", value: plugin.estimatedGravityG.map { String(format: "%.3f m/s²", $0) } ?? "--")
                    }
                }
            }
        }
    }
}
