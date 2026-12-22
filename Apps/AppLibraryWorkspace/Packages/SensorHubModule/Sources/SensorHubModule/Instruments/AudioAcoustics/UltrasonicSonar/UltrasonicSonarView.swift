import SwiftUI
import Combine
import Foundation
@preconcurrency import AVFoundation
import Accelerate
import Darwin

struct UltrasonicSonarView: View {
    @ObservedObject var plugin: UltrasonicSonarPlugin
    @ObservedObject var context: SharedSensorContext
    let compact: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(plugin.estimatedDistanceM.map { String(format: "%.2f m", $0) } ?? "-- m")
                        .font(.system(size: 20, weight: .bold, design: .monospaced))
                        .monospacedDigit()
                        .foregroundStyle(LabTheme.primaryText)
                    Text(plugin.statusText)
                        .font(.system(size: 11))
                        .foregroundStyle(LabTheme.secondaryText)
                        .lineLimit(1)
                }
                Spacer()
                Button(plugin.isContinuous ? "Stop" : "Continuous") {
                    plugin.toggleContinuous(context: context)
                }
                .buttonStyle(LabActionButtonStyle(color: plugin.isContinuous ? LabTheme.crimson : LabTheme.navy, isActive: plugin.isContinuous))
            }

            if !compact {
                HStack(spacing: 8) {
                    Button("Single Ping") { plugin.singlePing(context: context) }
                        .buttonStyle(LabActionButtonStyle(color: LabTheme.cobalt))
                        .frame(maxWidth: .infinity)
                    MetricCell(label: "CORR PEAK", value: String(format: "%.2f", plugin.correlationPeak))
                }
                HStack {
                    Text(String(format: "Speed of Sound: %.1f m/s", plugin.speedOfSoundMps))
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(LabTheme.secondaryText)
                    Slider(value: $plugin.speedOfSoundMps, in: 325...360, step: 0.2)
                }
                SparklineChartView(values: plugin.echoProfile, color: LabTheme.navy, title: "MATCHED FILTER ECHO ENVELOPE", unit: "")
            }
        }
    }
}
