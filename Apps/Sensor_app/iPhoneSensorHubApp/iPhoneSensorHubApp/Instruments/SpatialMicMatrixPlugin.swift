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
    let title = "Spatial Mic Capsule Matrix"
    let subtitle = "Switch mic capsules, L/R phase correlation & DSP mode"
    let icon = "mic.and.signal.meter"
    let accent = LabTheme.teal
    let category = InstrumentCategory.acousticsDSP

    let infoOverview = "Enumerates the iPhone's physical microphone capsules via AVAudioSession dataSources, compares Measurement vs. Voice Chat processing (with optional Bluetooth HFP), and measures L/R RMS dBFS and stereo Pearson phase correlation."
    let hardwareSource = "AVAudioSession DataSources | AVAudioEngine Stereo Tap | L/R Correlation"
    let usageTips = "Start monitoring first to activate input capsules on iOS. If only 1 mono channel is available from the current route, a Mono badge appears."
    var shouldResumeAfterMasterPause: Bool { false }
    var isRunning: Bool { isActive }

    @Published var isActive: Bool = false
    @Published var isMonoFallback: Bool = true
    @Published var capsules: [MicCapsuleOption] = []
    @Published var selectedCapsuleID: String = ""
    @Published var voiceChatMode: Bool = false
    @Published var leftRMSdBFS: Double = -80
    @Published var rightRMSdBFS: Double = -80
    @Published var phaseCorrelation: Double = 0
    @Published var activeModeLabel: String = "Measurement"
    @Published var statusText: String = "Mic Matrix Standby"

    private var engine: AVAudioEngine?
    private var dataSourceLookup: [String: AVAudioSessionDataSourceDescription] = [:]
    private var runGeneration: Int = 0
    private var isWantingActive: Bool = false
    private weak var boundContext: SharedSensorContext?

    /// Inspects already-available input data sources without mutating the global AVAudioSession when stopped.
    func refreshCapsules() {
        let session = AVAudioSession.sharedInstance()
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
        activeModeLabel = voiceChatMode ? "Voice Chat DSP" : "Measurement"
    }

    func selectCapsule(_ capID: String) {
        selectedCapsuleID = capID
        guard let ds = dataSourceLookup[capID] else { return }
        do {
            try AVAudioSession.sharedInstance().setInputDataSource(ds)
            statusText = "Active Capsule: \(ds.dataSourceName)"
        } catch {
            statusText = "Capsule switch failed: \(error.localizedDescription)"
        }
    }

    func toggle(context: SharedSensorContext) {
        if isActive { pause() } else { start(context: context) }
    }

    func start(context: SharedSensorContext) {
        boundContext = context
        pause()
        runGeneration &+= 1
        let gen = runGeneration
        isWantingActive = true
        context.acquireResources([.audioInput], ownerID: id, label: "Mic Matrix") { [weak self] in
            self?.pause()
        }
        AVAudioApplication.requestRecordPermission { granted in
            Task { @MainActor [weak self] in
                guard let self, self.runGeneration == gen, self.isWantingActive else { return }
                if granted {
                    self.launchEngine(generation: gen)
                } else {
                    self.statusText = "Microphone permission denied"
                    self.isWantingActive = false
                    self.boundContext?.releaseResources(ownerID: self.id)
                }
            }
        }
    }

    private func launchEngine(generation gen: Int) {
        do {
            try SharedAudioSessionHelper.configure(
                category: .playAndRecord,
                mode: voiceChatMode ? .voiceChat : .measurement,
                options: [.defaultToSpeaker, .allowBluetoothHFP]
            )
            let session = AVAudioSession.sharedInstance()
            try? session.setPreferredInputNumberOfChannels(2)
            refreshCapsules()
            if let ds = dataSourceLookup[selectedCapsuleID] {
                try? session.setInputDataSource(ds)
            }

            let eng = AVAudioEngine()
            let input = eng.inputNode
            let fmt = input.outputFormat(forBus: 0)
            guard fmt.sampleRate > 0, fmt.channelCount > 0 else {
                statusText = "Audio input unavailable"
                pause()
                return
            }
            let mono = fmt.channelCount < 2
            isMonoFallback = mono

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
                    sumL2 += l * l; sumR2 += r * r; sumLR += l * r
                }
                let dbL = 20.0 * log10(max(sqrt(sumL2 / Double(n)), 1e-5))
                let dbR = 20.0 * log10(max(sqrt(sumR2 / Double(n)), 1e-5))
                let denom = sqrt(sumL2 * sumR2)
                let corr = denom > 1e-9 ? max(-1.0, min(1.0, sumLR / denom)) : 0.0

                Task { @MainActor [weak self] in
                    guard let self, self.runGeneration == gen, self.isActive else { return }
                    self.leftRMSdBFS = dbL
                    self.rightRMSdBFS = dbR
                    self.phaseCorrelation = corr
                }
            }
            try eng.start()
            engine = eng
            isActive = true
            boundContext?.setPluginActive(id, isActive: true)
            statusText = mono
                ? "Mono 1ch @ \(Int(fmt.sampleRate)) Hz"
                : "Stereo \(Int(fmt.channelCount))ch @ \(Int(fmt.sampleRate)) Hz"
        } catch {
            statusText = "Mic Matrix Error: \(error.localizedDescription)"
            pause()
        }
    }

    func pause() {
        runGeneration &+= 1
        isWantingActive = false
        engine?.inputNode.removeTap(onBus: 0)
        engine?.stop()
        engine = nil
        isActive = false
        // Reset preferred input channels so other audio plugins get default layout.
        if boundContext?.owner(of: .audioInput)?.ownerID == id {
            try? AVAudioSession.sharedInstance().setPreferredInputNumberOfChannels(1)
            try? AVAudioSession.sharedInstance().setInputDataSource(nil)
        }
        statusText = "Mic Matrix Standby"
        boundContext?.setPluginActive(id, isActive: false)
        boundContext?.releaseResources(ownerID: id)
    }

    func resume() {}

    func makeBody(compact: Bool, context: SharedSensorContext) -> AnyView {
        boundContext = context
        return AnyView(SpatialMicMatrixView(plugin: self, context: context, compact: compact))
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
