import SwiftUI
import Combine
import Foundation
@preconcurrency import AVFoundation
import Darwin

struct SignalGeneratorView: View {
    @ObservedObject var plugin: SignalGeneratorPlugin
    @ObservedObject var context: SharedSensorContext
    let compact: Bool

    private var headerText: String {
        switch plugin.waveform {
        case .chirp: return "40–16k Hz Sweep"
        case .whiteNoise, .pinkNoise, .brownNoise: return "\(plugin.waveform.rawValue) Noise"
        default: return String(format: "%.0f Hz | %.0f%%", plugin.leftFreqHz, plugin.gain * 100)
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(headerText)
                        .font(.system(size: 16, weight: .bold, design: .monospaced))
                        .monospacedDigit()
                        .foregroundStyle(LabTheme.primaryText)
                    Text(plugin.statusText)
                        .font(.system(size: 11))
                        .foregroundStyle(LabTheme.secondaryText)
                        .lineLimit(1)
                }
                Spacer()
                Button(plugin.isPlaying ? "Mute" : "Generate") { plugin.toggle(context: context) }
                    .buttonStyle(LabActionButtonStyle(color: plugin.isPlaying ? LabTheme.crimson : LabTheme.cobalt, isActive: plugin.isPlaying))
            }

            if !compact {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(SignalWaveform.allCases) { wf in
                            Button(wf.rawValue) { plugin.waveform = wf }
                                .font(.system(size: 11, weight: .bold))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(plugin.waveform == wf ? LabTheme.cobalt : LabTheme.wellSurface)
                                .foregroundStyle(plugin.waveform == wf ? .white : LabTheme.primaryText)
                                .clipShape(RoundedRectangle(cornerRadius: 7))
                        }
                    }
                }

                VStack(spacing: 6) {
                    let isTone = ![SignalWaveform.chirp, .whiteNoise, .pinkNoise, .brownNoise].contains(plugin.waveform)
                    if isTone {
                        HStack {
                            Text(String(format: "L Freq: %.0f Hz", plugin.leftFreqHz))
                                .font(.system(size: 11, weight: .bold, design: .monospaced))
                            Spacer()
                            Toggle("Link L/R", isOn: $plugin.linkStereoFreq)
                                .font(.system(size: 11))
                                .fixedSize()
                        }
                        Slider(value: $plugin.leftFreqLog, in: log10(20.0)...log10(18000.0))

                        if !plugin.linkStereoFreq {
                            HStack {
                                Text(String(format: "R Freq: %.0f Hz", plugin.rightFreqHz))
                                    .font(.system(size: 11, design: .monospaced))
                                Slider(value: $plugin.rightFreqLog, in: log10(20.0)...log10(18000.0))
                            }
                        }
                        HStack {
                            Text(String(format: "R Phase: %.0f°", plugin.rightPhaseDeg))
                                .font(.system(size: 11, design: .monospaced))
                            Slider(value: $plugin.rightPhaseDeg, in: 0...360, step: 5)
                        }
                    }
                    HStack {
                        Text(String(format: "Gain: %.0f%%", plugin.gain * 100))
                            .font(.system(size: 11, design: .monospaced))
                        Slider(value: $plugin.gain, in: 0.01...0.95)
                    }
                }
            }
        }
    }
}
