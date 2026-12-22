import SwiftUI
import Combine
import Foundation
import UIKit

struct AnomalyLoggerView: View {
    @ObservedObject var plugin: AnomalyLoggerPlugin
    @ObservedObject var context: SharedSensorContext
    let compact: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(plugin.events.count) Anomaly Events")
                        .font(.system(size: 16, weight: .bold, design: .monospaced))
                        .monospacedDigit()
                        .foregroundStyle(LabTheme.primaryText)
                    Text(plugin.statusText)
                        .font(.system(size: 11))
                        .foregroundStyle(LabTheme.secondaryText)
                        .lineLimit(1)
                }
                Spacer()
                Button(plugin.isArmed ? "Disarm" : "Arm Rules") { plugin.toggle(context: context) }
                    .buttonStyle(LabActionButtonStyle(color: LabTheme.crimson, isActive: plugin.isArmed))
            }

            if !compact {
                HStack(spacing: 6) {
                    sensorBadge("IMU", active: context.motion?.isActive == true)
                    sensorBadge("MIC / SPL", active: plugin.isMicTapActive || context.audioSPLProvider?().isActive == true)
                }

                Toggle("Shared Mic SPL Tap (coexists w/ FFT)", isOn: $plugin.monitorMicSPL)
                    .font(.system(size: 11.5, weight: .medium))
                    .tint(LabTheme.crimson)

                VStack(spacing: 6) {
                    HStack {
                        Text(String(format: "Vib > %.2f g", plugin.vibThresholdG))
                            .font(.system(size: 11, design: .monospaced))
                        Slider(value: $plugin.vibThresholdG, in: 0.05...2.0, step: 0.05)
                    }
                    HStack {
                        Text(String(format: "EMF > %.0f µT", plugin.emfThresholdUT))
                            .font(.system(size: 11, design: .monospaced))
                        Slider(value: $plugin.emfThresholdUT, in: 60...500, step: 10)
                    }
                    HStack {
                        Text(String(format: "SPL > %.0f dB", plugin.splThresholdDB))
                            .font(.system(size: 11, design: .monospaced))
                        Slider(value: $plugin.splThresholdDB, in: 55...115, step: 5)
                    }
                }

                if !plugin.events.isEmpty {
                    ScrollView {
                        LazyVStack(spacing: 4) {
                            ForEach(plugin.events) { ev in
                                HStack(spacing: 6) {
                                    Text("\(ev.timestamp) | \(ev.ruleName)")
                                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                                        .lineLimit(1)
                                    Spacer()
                                    Text(ev.reading)
                                        .font(.system(size: 10, design: .monospaced))
                                        .foregroundStyle(LabTheme.crimson)
                                    if let url = ev.fileURL {
                                        ShareLink(item: url) {
                                            Image(systemName: "square.and.arrow.up")
                                                .font(.system(size: 11))
                                                .foregroundStyle(LabTheme.cobalt)
                                        }
                                    }
                                }
                                .padding(7)
                                .background(LabTheme.wellSurface)
                                .clipShape(RoundedRectangle(cornerRadius: 6))
                            }
                        }
                    }
                    .frame(maxHeight: 115)
                }
            }
        }
    }

    private func sensorBadge(_ label: String, active: Bool) -> some View {
        HStack(spacing: 4) {
            Circle().fill(active ? LabTheme.emerald : LabTheme.secondaryText.opacity(0.4)).frame(width: 6, height: 6)
            Text(active ? "\(label) ON" : "\(label) OFF")
                .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                .foregroundStyle(active ? LabTheme.emerald : LabTheme.secondaryText)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 3)
        .background(LabTheme.wellSurface)
        .clipShape(Capsule())
    }
}
