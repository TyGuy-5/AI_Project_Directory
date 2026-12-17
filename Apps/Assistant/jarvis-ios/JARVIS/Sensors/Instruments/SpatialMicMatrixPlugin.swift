import SwiftUI
import Combine
import Foundation
@preconcurrency import AVFoundation
import Darwin

struct MicCapsuleOption: Identifiable {
    let id: String
    let name: String
    let orientation: String
}

@MainActor
final class SpatialMicMatrixPlugin: InstrumentPlugin, ObservableObject {
    let id = "plugin.spatialMicMatrix"
    let title = "Spatial & Voice-Isolation Mic Matrix"
    let subtitle = "Switch stereo mic capsules, L/R phase correlation & Wide vs Voice Isolation"
    let icon = "mic.and.signal.meter"
    let accent = LabTheme.teal
    let category = InstrumentCategory.acousticsDSP

    let infoOverview = "Enumerates the iPhone's physical microphone capsules (Bottom, Front, Back) via AVAudioSession preferredInput/dataSources, compares Measurement vs. Voice Chat / Voice Isolation processing, and measures real-time stereo L/R phase correlation (-1.0 to +1.0)."
    let hardwareSource = "AVAudioSession DataSources | AVAudioEngine Stereo Tap | L/R Pearson Correlation"
    let usageTips = "Tap Refresh Capsules to view available mic orientations, select a capsule, and monitor L/R phase correlation and channel balance."

    @Published var isActive: Bool = false
    @Published var capsules: [MicCapsuleOption] = []
    @Published var selectedCapsuleID: String = ""
    @Published var voiceIsolationMode: Bool = false
    @Published var leftRMSdB: Double = -80
    @Published var rightRMSdB: Double = -80
    @Published var phaseCorrelation: Double = 0
    @Published var activeModeLabel: String = "Wide Spectrum"
    @Published var statusText: String = "Mic Matrix Standby"

    private var engine: AVAudioEngine?
    private var dataSourceLookup: [String: AVAudioSessionDataSourceDescription] = [:]

    func refreshCapsules() {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playAndRecord, mode: voiceIsolationMode ? .voiceChat : .measurement, options: [.defaultToSpeaker, .allowBluetoothHFP])
        let sources = session.preferredInput?.dataSources ?? session.inputDataSources ?? []
        var list: [MicCapsuleOption] = []
        dataSourceLookup.removeAll()
        for src in sources {
            let sid = "\(src.dataSourceID.intValue)"
            dataSourceLookup[sid] = src
            let orient = src.orientation?.rawValue ?? "Omni"
            list.append(MicCapsuleOption(id: sid, name: src.dataSourceName, orientation: orient))
        }
        capsules = list
        if selectedCapsuleID.isEmpty, let first = list.first {
            selectedCapsuleID = first.id
        }
        activeModeLabel = voiceIsolationMode ? "Voice Processing" : "Wide Spectrum"
    }

    func selectCapsule(_ id: String) {
        selectedCapsuleID = id
        let session = AVAudioSession.sharedInstance()
        if let ds = dataSourceLookup[id] {
            try? session.setInputDataSource(ds)
            statusText = "Active Capsule: \(ds.dataSourceName)"
        }
    }

    func toggle(context: SharedSensorContext) {
        if isActive { pause() } else { start(context: context) }
    }

    func start(context: SharedSensorContext) {
        context.pauseConflictingAudio()
        AVAudioApplication.requestRecordPermission { granted in
            Task { @MainActor [weak self] in
                guard let self, granted else { return }
                self.launchEngine()
            }
        }
    }

    private func launchEngine() {
        pause()
        refreshCapsules()
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playAndRecord, mode: voiceIsolationMode ? .voiceChat : .measurement, options: [.defaultToSpeaker])
            try session.setPreferredInputNumberOfChannels(2)
            try session.setActive(true)
            if let ds = dataSourceLookup[selectedCapsuleID] {
                try? session.setInputDataSource(ds)
            }

            let eng = AVAudioEngine()
            let input = eng.inputNode
            let fmt = input.outputFormat(forBus: 0)
            input.installTap(onBus: 0, bufferSize: 1024, format: fmt) { [weak self] buffer, _ in
                let chCount = Int(buffer.format.channelCount)
                let n = Int(buffer.frameLength)
                guard chCount >= 1, n > 0, let data = buffer.floatChannelData else { return }
                let lPtr = data[0]
                let rPtr = chCount >= 2 ? data[1] : data[0]

                var sumL2 = 0.0, sumR2 = 0.0, sumLR = 0.0
                for i in 0..<n {
                    let l = Double(lPtr[i])
                    let r = Double(rPtr[i])
                    sumL2 += l * l
                    sumR2 += r * r
                    sumLR += l * r
                }
                let rmsL = sqrt(sumL2 / Double(n))
                let rmsR = sqrt(sumR2 / Double(n))
                let dbL = 20.0 * log10(max(rmsL, 1e-5))
                let dbR = 20.0 * log10(max(rmsR, 1e-5))
                let denom = sqrt(sumL2 * sumR2)
                let corr = denom > 1e-9 ? max(-1.0, min(1.0, sumLR / denom)) : 0.0

                Task { @MainActor [weak self] in
                    guard let self else { return }
                    self.leftRMSdB = dbL
                    self.rightRMSdB = dbR
                    self.phaseCorrelation = corr
                }
            }
            try eng.start()
            engine = eng
            isActive = true
            statusText = "Monitoring \(Int(fmt.channelCount))ch @ \(Int(fmt.sampleRate)) Hz"
        } catch {
            statusText = "Mic Matrix Error: \(error.localizedDescription)"
            isActive = false
        }
    }

    func pause() {
        engine?.inputNode.removeTap(onBus: 0)
        engine?.stop()
        engine = nil
        isActive = false
        statusText = "Mic Matrix Standby"
    }

    func resume() {}

    func makeBody(compact: Bool, context: SharedSensorContext) -> AnyView {
        AnyView(SpatialMicMatrixView(plugin: self, context: context, compact: compact))
    }
}

private struct SpatialMicMatrixView: View {
    @ObservedObject var plugin: SpatialMicMatrixPlugin
    @ObservedObject var context: SharedSensorContext
    let compact: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(String(format: "Phase r = %+.2f", plugin.phaseCorrelation))
                        .font(.system(size: 16, weight: .bold, design: .monospaced))
                        .foregroundStyle(LabTheme.primaryText)
                    Text(plugin.statusText)
                        .font(.system(size: 11))
                        .foregroundStyle(LabTheme.secondaryText)
                        .lineLimit(1)
                }
                Spacer()
                Button(plugin.isActive ? "Stop" : "Start") { plugin.toggle(context: context) }
                    .font(.system(size: 12, weight: .bold))
                    .padding(.horizontal, 12)
                    .frame(minHeight: 38)
                    .background(plugin.isActive ? LabTheme.crimson.opacity(0.14) : LabTheme.teal.opacity(0.14))
                    .foregroundStyle(plugin.isActive ? LabTheme.crimson : LabTheme.teal)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
            }

            HStack(spacing: 10) {
                MetricCell(label: "L CHANNEL", value: String(format: "%.1f dB", plugin.leftRMSdB))
                MetricCell(label: "R CHANNEL", value: String(format: "%.1f dB", plugin.rightRMSdB))
                MetricCell(label: "MODE", value: plugin.activeModeLabel)
            }

            if !compact {
                Toggle("Voice Isolation DSP Mode", isOn: $plugin.voiceIsolationMode)
                    .font(.system(size: 12, weight: .semibold))
                    .onChange(of: plugin.voiceIsolationMode) { _, _ in
                        if plugin.isActive { plugin.start(context: context) }
                        else { plugin.refreshCapsules() }
                    }

                HStack {
                    Button("Refresh Capsules") { plugin.refreshCapsules() }
                        .font(.system(size: 11, weight: .bold))
                        .padding(.horizontal, 10)
                        .frame(minHeight: 34)
                        .background(LabTheme.wellSurface)
                        .clipShape(RoundedRectangle(cornerRadius: 8))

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
