import SwiftUI
import Combine
import Foundation
@preconcurrency import AVFoundation
import SoundAnalysis
import Speech
#if SHAZAMKIT_ENABLED
import ShazamKit
#endif

struct AudioIntelligenceView: View {
    @ObservedObject var plugin: AudioIntelligencePlugin
    @ObservedObject var context: SharedSensorContext
    let compact: Bool

    private let locales = ["en-US", "en-GB", "es-ES", "fr-FR", "de-DE", "ja-JP"]

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(plugin.statusText)
                        .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                        .foregroundStyle(LabTheme.primaryText)
                        .lineLimit(2)
                }
                Spacer()
                Button(plugin.isActive ? "Stop" : "Start") {
                    plugin.toggle(context: context)
                }
                .buttonStyle(LabActionButtonStyle(color: plugin.isActive ? LabTheme.crimson : LabTheme.crimson, isActive: plugin.isActive))
            }

            if !compact {
                LabSegmentBar(items: AudioIntelTab.allCases, selection: $plugin.activeTab, title: \.rawValue, accent: plugin.accent)

                switch plugin.activeTab {
                case .soundAI:
                    if plugin.topSounds.isEmpty {
                        Text("Tap Start to classify 300+ sounds on-device via SoundAnalysis.")
                            .font(.system(size: 11))
                            .foregroundStyle(LabTheme.secondaryText)
                    } else {
                        VStack(spacing: 6) {
                            ForEach(plugin.topSounds) { row in
                                VStack(alignment: .leading, spacing: 3) {
                                    HStack {
                                        Text(row.displayName)
                                            .font(.system(size: 11.5, weight: .semibold))
                                            .foregroundStyle(LabTheme.primaryText)
                                        Spacer()
                                        Text(String(format: "%.0f%%", row.confidence * 100.0))
                                            .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                                            .foregroundStyle(row.confidence > 0.5 ? LabTheme.emerald : LabTheme.secondaryText)
                                    }
                                    GeometryReader { geo in
                                        ZStack(alignment: .leading) {
                                            RoundedRectangle(cornerRadius: 3).fill(LabTheme.wellSurface)
                                            RoundedRectangle(cornerRadius: 3)
                                                .fill(row.confidence > 0.5 ? LabTheme.emerald : LabTheme.cobalt)
                                                .frame(width: max(2, geo.size.width * CGFloat(row.confidence)))
                                        }
                                    }
                                    .frame(height: 6)
                                }
                            }
                        }
                    }

                case .speech:
                    HStack {
                        Text("Locale:")
                            .font(.system(size: 11, weight: .semibold))
                            .foregroundStyle(LabTheme.secondaryText)
                        Picker("Locale", selection: $plugin.selectedLocaleID) {
                            ForEach(locales, id: \.self) { id in
                                Text(id).tag(id)
                            }
                        }
                        .pickerStyle(.menu)
                        Spacer()
                        Button("Save .txt") { plugin.saveTranscript() }
                            .font(.system(size: 11, weight: .bold))
                            .padding(.horizontal, 10)
                            .frame(minHeight: 30)
                            .background(LabTheme.cobalt.opacity(0.12))
                            .foregroundStyle(LabTheme.cobalt)
                            .clipShape(RoundedRectangle(cornerRadius: 6))
                            .disabled(plugin.transcriptText.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                    Text(plugin.transcriptText.isEmpty ? "Live transcript will appear here..." : plugin.transcriptText)
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundStyle(plugin.transcriptText.isEmpty ? LabTheme.secondaryText : LabTheme.primaryText)
                        .textSelection(.enabled)
                        .frame(maxWidth: .infinity, minHeight: 72, alignment: .topLeading)
                        .padding(8)
                        .background(LabTheme.wellSurface, in: RoundedRectangle(cornerRadius: 8))
                    if let note = plugin.savedTranscriptNote {
                        Text(note).font(.system(size: 10, design: .monospaced)).foregroundStyle(LabTheme.emerald)
                    }

                case .shazam:
                    HStack(spacing: 8) {
                        MetricCell(label: "TITLE", value: plugin.shazamTitle, accent: LabTheme.cobalt)
                        MetricCell(label: "ARTIST", value: plugin.shazamArtist)
                    }
                    if !plugin.shazamSubtitle.isEmpty && plugin.shazamSubtitle != "--" {
                        MetricCell(label: "SUBTITLE / ALBUM", value: plugin.shazamSubtitle)
                    }
                    #if SHAZAMKIT_ENABLED
                    Text("Requires ShazamKit app service enabled for your Bundle ID in Apple Developer portal on signed devices.")
                        .font(.system(size: 9.5))
                        .foregroundStyle(LabTheme.secondaryText)
                    #else
                    Text("ShazamKit is compiled out of this build (SHAZAMKIT_ENABLED is off for Personal Team signing).")
                        .font(.system(size: 9.5))
                        .foregroundStyle(LabTheme.amber)
                    #endif
                }
            }
        }
    }
}
