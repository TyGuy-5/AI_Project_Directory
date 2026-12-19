import SwiftUI
import Combine
import Foundation
import Network

struct TelemetryStreamerView: View {
    @ObservedObject var plugin: TelemetryStreamerPlugin
    @ObservedObject var context: SharedSensorContext
    let compact: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(plugin.packetsSent) Packets Sent")
                        .font(.system(size: 16, weight: .bold, design: .monospaced))
                        .monospacedDigit()
                        .foregroundStyle(LabTheme.primaryText)
                    Text(plugin.statusText)
                        .font(.system(size: 11))
                        .foregroundStyle(LabTheme.secondaryText)
                        .lineLimit(1)
                }
                Spacer()
                Button(plugin.isStreaming ? "Stop" : "Stream") { plugin.toggle(context: context) }
                    .buttonStyle(LabActionButtonStyle(color: plugin.isStreaming ? LabTheme.crimson : LabTheme.cobalt, isActive: plugin.isStreaming))
            }

            if !compact {
                LabSegmentBar(items: StreamProtocolMode.allCases, selection: $plugin.mode, title: \.rawValue, accent: LabTheme.cobalt)

                HStack(spacing: 8) {
                    TextField("Target IP", text: $plugin.targetIP)
                        .textFieldStyle(.roundedBorder)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                        .disabled(plugin.isStreaming)
                        .font(.system(size: 12, design: .monospaced))
                    TextField("Port", text: $plugin.targetPortText)
                        .textFieldStyle(.roundedBorder)
                        .keyboardType(.numberPad)
                        .disabled(plugin.isStreaming)
                        .font(.system(size: 12, design: .monospaced))
                        .frame(width: 72)
                }

                HStack {
                    Text(String(format: "Rate: %.0f Hz", plugin.rateHz))
                        .font(.system(size: 11, design: .monospaced))
                    Slider(value: $plugin.rateHz, in: 1...20, step: 1)
                }
            }
        }
    }
}
