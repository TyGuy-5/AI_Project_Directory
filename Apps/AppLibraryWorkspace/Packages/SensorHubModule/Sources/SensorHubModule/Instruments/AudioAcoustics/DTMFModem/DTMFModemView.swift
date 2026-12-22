import SwiftUI
import Combine
import Foundation
@preconcurrency import AVFoundation
import Darwin

struct DTMFModemView: View {
    @ObservedObject var plugin: DTMFModemPlugin
    @ObservedObject var context: SharedSensorContext
    let compact: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(plugin.decodedText.isEmpty ? "RX: --" : "RX: \(plugin.decodedText)")
                        .font(.system(size: 15, weight: .bold, design: .monospaced))
                        .foregroundStyle(LabTheme.primaryText)
                        .lineLimit(1)
                    Text("\(plugin.statusText) · Last: \(plugin.lastDetectedSymbol)")
                        .font(.system(size: 11))
                        .foregroundStyle(LabTheme.secondaryText)
                }
                Spacer()
                Button(plugin.isListening ? "Stop" : "Listen") {
                    plugin.toggleListen(context: context)
                }
                .buttonStyle(LabActionButtonStyle(color: plugin.isListening ? LabTheme.crimson : LabTheme.amber, isActive: plugin.isListening))
            }

            if !compact {
                LabSegmentBar(items: AudioModemMode.allCases, selection: $plugin.mode, title: \.rawValue, accent: LabTheme.amber)

                HStack(spacing: 8) {
                    TextField("TX Payload", text: $plugin.txText)
                        .textFieldStyle(.roundedBorder)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.characters)
                        .font(.system(size: 12, design: .monospaced))
                    Button(plugin.isTransmitting ? "Stop TX" : "Transmit") {
                        if plugin.isTransmitting { plugin.pause() } else { plugin.transmitSequence(context: context) }
                    }
                    .buttonStyle(LabActionButtonStyle(color: plugin.isTransmitting ? LabTheme.crimson : LabTheme.cobalt, isActive: plugin.isTransmitting))
                    Button("Clear") { plugin.decodedText = ""; plugin.lastDetectedSymbol = "--" }
                        .buttonStyle(LabActionButtonStyle(color: LabTheme.slate))
                }
            }
        }
    }
}
