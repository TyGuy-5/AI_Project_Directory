import Combine
import Foundation
@preconcurrency import AVFoundation
import SoundAnalysis
import Speech
#if SHAZAMKIT_ENABLED
import ShazamKit
#endif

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
final class AudioIntelligencePlugin: NSObject, ObservableObject, SNResultsObserving {
    let id = "plugin.audioIntel"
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
    #if SHAZAMKIT_ENABLED
    private var shazamSession: SHSession?
    #endif
    private var sessionGeneration: Int = 0
    weak var boundContext: SharedSensorContext?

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

        context.acquireResources([.audioPlayAndRecord], ownerID: id, label: "Audio AI (\(tab.rawValue))") { [weak self] in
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
                    #if SHAZAMKIT_ENABLED
                    self.launchShazam(generation: gen)
                    #else
                    self.statusText = "ShazamKit disabled in this build configuration"
                    self.boundContext?.releaseResources(ownerID: self.id)
                    #endif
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

    #if SHAZAMKIT_ENABLED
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
    #endif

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
        #if SHAZAMKIT_ENABLED
        shazamSession = nil
        #endif
        if isActive {
            isActive = false
            statusText = "Audio AI Standby"
        }
        topSounds.removeAll()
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

}

#if SHAZAMKIT_ENABLED
extension AudioIntelligencePlugin: SHSessionDelegate {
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
}
#endif
