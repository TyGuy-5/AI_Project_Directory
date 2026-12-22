import SwiftUI
import Combine
import Foundation
@preconcurrency import AVFoundation
import Darwin

struct SpatialMicMatrixView: View {
    @ObservedObject var plugin: SpatialMicMatrixPlugin
    @ObservedObject var context: SharedSensorContext
    let compact: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(plugin.isMonoFallback && plugin.isActive ? "Mono Input (r = +1.00)" : String(format: "Phase r = %+.2f", plugin.phaseCorrelation))
                        .font(.system(size: 15, weight: .bold, design: .monospaced))
                        .monospacedDigit()
                        .foregroundStyle(LabTheme.primaryText)
                    Text(plugin.statusText)
                        .font(.system(size: 11))
                        .foregroundStyle(LabTheme.secondaryText)
                        .lineLimit(1)
                }
                Spacer()
                Button(plugin.isActive ? "Stop" : "Start") { plugin.toggle(context: context) }
                    .buttonStyle(LabActionButtonStyle(color: plugin.isActive ? LabTheme.crimson : LabTheme.teal, isActive: plugin.isActive))
            }

            HStack(spacing: 8) {
                MetricCell(label: "L dBFS", value: String(format: "%.1f dB", plugin.leftRMSdBFS))
                MetricCell(label: "R dBFS", value: String(format: "%.1f dB", plugin.rightRMSdBFS))
                MetricCell(label: "DSP MODE", value: plugin.activeModeLabel)
            }

            if !compact {
                Toggle("Voice Chat DSP Mode", isOn: $plugin.voiceChatMode)
                    .font(.system(size: 12, weight: .semibold))
                    .onChange(of: plugin.voiceChatMode) { _, _ in
                        plugin.activeModeLabel = plugin.voiceChatMode ? "Voice Chat DSP" : "Measurement"
                        if plugin.isActive { plugin.start(context: context) }
                    }

                HStack {
                    Button("Refresh Capsules") { plugin.refreshCapsules() }
                        .buttonStyle(LabActionButtonStyle(color: LabTheme.slate))

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 6) {
                            ForEach(plugin.capsules) { cap in
                                Button("\(cap.name) (\(cap.orientation))") {
                                    plugin.selectCapsule(cap.id)
                                }
                                .font(.system(size: 10, weight: .bold))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 6)
                                .background(plugin.selectedCapsuleID == cap.id ? LabTheme.teal : LabTheme.wellSurface)
                                .foregroundStyle(plugin.selectedCapsuleID == cap.id ? .white : LabTheme.primaryText)
                                .clipShape(RoundedRectangle(cornerRadius: 6))
                            }
                        }
                    }
                }
            }
        }
    }
}
