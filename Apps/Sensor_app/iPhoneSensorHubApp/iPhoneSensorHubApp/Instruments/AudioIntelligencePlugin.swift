import SwiftUI
import Combine
import Foundation
@preconcurrency import AVFoundation
import SoundAnalysis
import Speech
import ShazamKit

// MARK: - Audio Intelligence Lab: SoundAnalysis, Speech Recognition & ShazamKit

enum AudioIntelTab: String, CaseIterable, Identifiable {
    case soundAI = "Sound AI"
    case speech = "Speech"
    case shazam = "ShazamKit"
    var id: String { rawValue }
}

struct SoundClassRow: Identifiable, Sendable {
    var id: String { identifier }
    let identifier: String
    let displayName: String
    let confidence: Double
}

@MainActor
final class AudioIntelligencePlugin: NSObject, ObservableObject, InstrumentPlugin, SNResultsObserving, SHSessionDelegate {
    let id = "plugin.audioIntel"
    let title = "Audio AI: Sound, Speech & Shazam"
    let subtitle = "SoundAnalysis (300+ classes), Speech-to-Text & ShazamKit"
    let icon = "waveform.badge.magnifyingglass"
    let accent = LabTheme.crimson
    let category: InstrumentCategory = .acousticsDSP
    let infoOverview = "Combines three on-device/Apple audio intelligence pipelines sharing one AVAudioEngine and exclusive microphone lease: SoundAnalysis acoustic event classification, Speech live transcription (with SensorLogs export), and ShazamKit track matching."
    let hardwareSource = "AVAudioEngine | SoundAnalysis (.version1) | Speech | ShazamKit"
    let usageTips = "SoundAnalysis runs fully on-device. Speech may prompt for Speech Recognition access. ShazamKit requires enabling the ShazamKit app service in Apple Developer portal for signed builds."
    var shouldResumeAfterMasterPause: Bool { false }
    var isRunning: Bool { isActive }

    @Published var activeTab: AudioIntelTab = .soundAI {
        didSet {
            if isActive && oldValue != activeTab {
                pause()
            }
        }
    }
    @Published var isActive: Bool = false
    @Published var statusText: String = "Audio AI Standby"

    // SoundAnalysis
    @Published var topSounds: [SoundClassRow] = []

    // Speech
    @Published var selectedLocaleID: String = Locale.current.identifier
    @Published var transcriptText: String = ""
    @Published var savedTranscriptNote: String? = nil

    // ShazamKit
    @Published var shazamTitle: String = "--"
    @Published var shazamArtist: String = "--"
    @Published var shazamSubtitle: String = "--"
    @Published var shazamMatchCount: Int = 0

    private var audioEngine: AVAudioEngine?
    private let analysisQueue = DispatchQueue(label: "com.sensorhub.soundanalysis", qos: .userInitiated)
    private var streamAnalyzer: SNAudioStreamAnalyzer?
    private var speechRecognizer: SFSpeechRecognizer?
    private var speechRequest: SFSpeechAudioBufferRecognitionRequest?
    private var speechTask: SFSpeechRecognitionTask?
    private var shazamSession: SHSession?
    private var sessionGeneration: Int = 0
    private weak var boundContext: SharedSensorContext?

    func toggle(context: SharedSensorContext) {
        boundContext = context
        if isActive {
            pause()
        } else {
            start(tab: activeTab, context: context)
        }
    }

    func start(tab: AudioIntelTab, context: SharedSensorContext) {
        boundContext = context
        sessionGeneration &+= 1
        let gen = sessionGeneration

        context.acquireResources([.audioInput], ownerID: id, label: "Audio AI (\(tab.rawValue))") { [weak self] in
            self?.pause()
        }

        AVAudioApplication.requestRecordPermission { granted in
            Task { @MainActor [weak self] in
                guard let self, self.sessionGeneration == gen else { return }
                guard granted else {
                    self.statusText = "Microphone permission denied"
                    self.boundContext?.releaseResources(ownerID: self.id)
                    return
                }
                switch tab {
                case .soundAI:
                    self.launchSoundAnalysis(generation: gen)
                case .speech:
                    self.requestSpeechAndLaunch(generation: gen)
                case .shazam:
                    self.launchShazam(generation: gen)
                }
            }
        }
    }

    private func launchSoundAnalysis(generation gen: Int) {
        do {
            try SharedAudioSessionHelper.configure(category: .playAndRecord, mode: .measurement, options: [.defaultToSpeaker, .allowBluetoothHFP])
        } catch {
            statusText = "Audio session failed: \(error.localizedDescription)"
            boundContext?.releaseResources(ownerID: id)
            return
        }
        let engine = AVAudioEngine()
        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        guard format.channelCount > 0, format.sampleRate > 0 else {
            statusText = "No active microphone format"
            boundContext?.releaseResources(ownerID: id)
            return
        }

        let analyzer = SNAudioStreamAnalyzer(format: format)
        do {
            let req = try SNClassifySoundRequest(classifierIdentifier: .version1)
            try analyzer.add(req, withObserver: self)
        } catch {
            statusText = "SoundAnalysis error: \(error.localizedDescription)"
            boundContext?.releaseResources(ownerID: id)
            return
        }

        input.installTap(onBus: 0, bufferSize: 8192, format: format) { [weak self] buf, when in
            guard let self else { return }
            self.analysisQueue.async {
                analyzer.analyze(buf, atAudioFramePosition: when.sampleTime)
            }
        }

        do {
            engine.prepare()
            try engine.start()
            guard sessionGeneration == gen else {
                input.removeTap(onBus: 0)
                engine.stop()
                return
            }
            audioEngine = engine
            streamAnalyzer = analyzer
            isActive = true
            statusText = "Classifying ambient sounds (on-device)..."
            boundContext?.setPluginActive(id, isActive: true)
        } catch {
            input.removeTap(onBus: 0)
            statusText = "Engine start error: \(error.localizedDescription)"
            boundContext?.releaseResources(ownerID: id)
        }
    }

    private func requestSpeechAndLaunch(generation gen: Int) {
        SFSpeechRecognizer.requestAuthorization { auth in
            Task { @MainActor [weak self] in
                guard let self, self.sessionGeneration == gen else { return }
                guard auth == .authorized else {
                    self.statusText = "Speech permission denied"
                    self.boundContext?.releaseResources(ownerID: self.id)
                    return
                }
                self.launchSpeech(generation: gen)
            }
        }
    }

    private func launchSpeech(generation gen: Int) {
        guard let recognizer = SFSpeechRecognizer(locale: Locale(identifier: selectedLocaleID)), recognizer.isAvailable else {
            statusText = "Speech recognizer unavailable for \(selectedLocaleID)"
            boundContext?.releaseResources(ownerID: id)
            return
        }
        do {
            try SharedAudioSessionHelper.configure(category: .playAndRecord, mode: .measurement, options: [.defaultToSpeaker, .allowBluetoothHFP])
        } catch {
            statusText = "Audio session failed: \(error.localizedDescription)"
            boundContext?.releaseResources(ownerID: id)
            return
        }

        let req = SFSpeechAudioBufferRecognitionRequest()
        req.shouldReportPartialResults = true
        req.requiresOnDeviceRecognition = recognizer.supportsOnDeviceRecognition

        let engine = AVAudioEngine()
        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        guard format.channelCount > 0, format.sampleRate > 0 else {
            statusText = "No active microphone format"
            boundContext?.releaseResources(ownerID: id)
            return
        }

        input.installTap(onBus: 0, bufferSize: 2048, format: format) { buf, _ in
            req.append(buf)
        }

        speechRecognizer = recognizer
        speechRequest = req
        speechTask = recognizer.recognitionTask(with: req) { [weak self] result, error in
            let text = result?.bestTranscription.formattedString
            let errText = error?.localizedDescription
            let isFinal = result?.isFinal ?? false
            Task { @MainActor [weak self] in
                guard let self, self.sessionGeneration == gen else { return }
                if let text { self.transcriptText = text }
                if isFinal {
                    self.statusText = "Finalized transcript"
                } else if let errText, self.isActive {
                    self.statusText = "Speech stopped: \(errText)"
                    self.pause()
                }
            }
        }

        do {
            engine.prepare()
            try engine.start()
            audioEngine = engine
            isActive = true
            statusText = recognizer.supportsOnDeviceRecognition ? "Listening (on-device)..." : "Listening..."
            boundContext?.setPluginActive(id, isActive: true)
        } catch {
            input.removeTap(onBus: 0)
            req.endAudio()
            speechTask?.cancel()
            statusText = "Speech engine error: \(error.localizedDescription)"
            boundContext?.releaseResources(ownerID: id)
        }
    }

    func saveTranscript() {
        let trimmed = transcriptText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let stamp = Int(Date().timeIntervalSince1970 * 1000)
        let url = LocalLogLibraryManager.logsDirectoryURL().appendingPathComponent("transcript_\(stamp).txt")
        do {
            try trimmed.write(to: url, atomically: true, encoding: .utf8)
            savedTranscriptNote = "Saved \(url.lastPathComponent)"
            boundContext?.logLibrary?.refreshFiles()
        } catch {
            savedTranscriptNote = "Save failed: \(error.localizedDescription)"
        }
    }

    private func launchShazam(generation gen: Int) {
        do {
            try SharedAudioSessionHelper.configure(category: .playAndRecord, mode: .measurement, options: [.defaultToSpeaker, .allowBluetoothHFP])
        } catch {
            statusText = "Audio session failed: \(error.localizedDescription)"
            boundContext?.releaseResources(ownerID: id)
            return
        }
        let session = SHSession()
        session.delegate = self
        let engine = AVAudioEngine()
        let input = engine.inputNode
        let format = input.outputFormat(forBus: 0)
        guard format.channelCount > 0, format.sampleRate > 0 else {
            statusText = "No active microphone format"
            boundContext?.releaseResources(ownerID: id)
            return
        }

        input.installTap(onBus: 0, bufferSize: 2048, format: format) { buf, when in
            session.matchStreamingBuffer(buf, at: when)
        }

        do {
            engine.prepare()
            try engine.start()
            guard sessionGeneration == gen else {
                input.removeTap(onBus: 0)
                engine.stop()
                return
            }
            audioEngine = engine
            shazamSession = session
            isActive = true
            statusText = "Listening for ShazamKit match..."
            boundContext?.setPluginActive(id, isActive: true)
        } catch {
            input.removeTap(onBus: 0)
            statusText = "Shazam engine error: \(error.localizedDescription)"
            boundContext?.releaseResources(ownerID: id)
        }
    }

    func pause() {
        sessionGeneration &+= 1
        if let engine = audioEngine {
            engine.inputNode.removeTap(onBus: 0)
            engine.stop()
            audioEngine = nil
        }
        streamAnalyzer?.completeAnalysis()
        streamAnalyzer = nil
        speechRequest?.endAudio()
        speechRequest = nil
        speechTask?.cancel()
        speechTask = nil
        shazamSession = nil
        if isActive {
            isActive = false
            statusText = "Audio AI Standby"
        }
        boundContext?.releaseResources(ownerID: id)
        boundContext?.setPluginActive(id, isActive: false)
        SharedAudioSessionHelper.deactivateIfIdle()
    }

    func resume() {}

    // MARK: SNResultsObserving

    nonisolated func request(_ request: SNRequest, didProduce result: SNResult) {
        guard let cr = result as? SNClassificationResult else { return }
        let rows: [SoundClassRow] = cr.classifications.prefix(5).map { c in
            let nice = c.identifier.replacingOccurrences(of: "_", with: " ").capitalized
            return SoundClassRow(identifier: c.identifier, displayName: nice, confidence: c.confidence)
        }
        Task { @MainActor [weak self] in
            guard let self, self.isActive, self.activeTab == .soundAI else { return }
            self.topSounds = rows
            if let best = rows.first {
                self.statusText = String(format: "%@ (%.0f%%)", best.displayName, best.confidence * 100.0)
            }
        }
    }

    nonisolated func request(_ request: SNRequest, didFailWithError error: Error) {
        let msg = error.localizedDescription
        Task { @MainActor [weak self] in
            self?.statusText = "Classifier error: \(msg)"
        }
    }

    // MARK: SHSessionDelegate

    nonisolated func session(_ session: SHSession, didFind match: SHMatch) {
        guard let item = match.mediaItems.first else { return }
        let title = item.title ?? "Unknown"
        let artist = item.artist ?? "Unknown"
        let sub = item.subtitle ?? ""
        Task { @MainActor [weak self] in
            guard let self, self.isActive else { return }
            self.shazamTitle = title
            self.shazamArtist = artist
            self.shazamSubtitle = sub
            self.shazamMatchCount += 1
            self.statusText = "Matched: \(title)"
        }
    }

    nonisolated func session(_ session: SHSession, didNotFindMatchFor signature: SHSignature, error: Error?) {
        let msg = error?.localizedDescription
        Task { @MainActor [weak self] in
            guard let self, self.isActive else { return }
            if let msg {
                self.statusText = "Shazam error: \(msg)"
            } else {
                self.statusText = "No match yet — still listening..."
            }
        }
    }

    func makeBody(compact: Bool, context: SharedSensorContext) -> AnyView {
        boundContext = context
        return AnyView(AudioIntelligenceView(plugin: self, context: context, compact: compact))
    }
}

private struct AudioIntelligenceView: View {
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
                    Text("Requires ShazamKit app service enabled for your Bundle ID in Apple Developer portal on signed devices.")
                        .font(.system(size: 9.5))
                        .foregroundStyle(LabTheme.secondaryText)
                }
            }
        }
    }
}
