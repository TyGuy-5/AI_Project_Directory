import SwiftUI

struct TwoPhonePhysicsSyncView: View {
    @ObservedObject var plugin: TwoPhonePhysicsSyncPlugin
    @ObservedObject var context: SharedSensorContext
    let compact: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(plugin.statusText)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(LabTheme.secondaryText)
                        .lineLimit(2)
                    Text("Samples: \(plugin.syncSampleCount) · Peers: \(plugin.peerNames.count)")
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(LabTheme.secondaryText)
                }
                Spacer()
                Button(plugin.isActive ? "Disconnect" : "Link Peers") {
                    plugin.toggle(context: context)
                }
                .buttonStyle(LabActionButtonStyle(color: plugin.isActive ? LabTheme.crimson : LabTheme.cobalt, isActive: plugin.isActive))
            }

            HStack(spacing: 8) {
                MetricCell(label: "OFFSET", value: String(format: "%+.2f ms", plugin.offsetMs), accent: LabTheme.cobalt)
                MetricCell(label: "RTT", value: String(format: "%.2f ms", plugin.rttMs))
                MetricCell(label: "JITTER", value: String(format: "±%.2f ms", plugin.jitterMs), accent: plugin.jitterMs < 2.0 ? LabTheme.emerald : LabTheme.amber)
            }

            if !compact {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(String(format: "Baseline distance: %.1f m", plugin.baselineDistanceM))
                            .font(.caption.weight(.semibold))
                        Spacer()
                        if let c = plugin.measuredSpeedMps {
                            Text(String(format: "c ≈ %.1f m/s (ref 343.2)", c))
                                .font(.caption.monospacedDigit().weight(.bold))
                                .foregroundStyle(abs(c - 343.2) < 35 ? LabTheme.emerald : LabTheme.amber)
                        }
                    }
                    Slider(value: $plugin.baselineDistanceM, in: 1...50, step: 0.5)
                }
                .padding(10)
                .background(LabTheme.wellSurface)
                .clipShape(RoundedRectangle(cornerRadius: 10))

                HStack(spacing: 8) {
                    Button("Mark Event Now") {
                        plugin.markAcousticEvent()
                    }
                    .buttonStyle(LabActionButtonStyle(color: LabTheme.emerald, isActive: true))
                    Button("Sync Ping") {
                        plugin.sendPing()
                    }
                    .buttonStyle(LabActionButtonStyle(color: LabTheme.cobalt))
                    Button("Reset") {
                        plugin.resetMeasurements()
                    }
                    .buttonStyle(LabActionButtonStyle(color: LabTheme.slate))
                }
            }
        }
    }
}
