import Foundation
import AVFoundation
import Speech
import Observation

/// Handles 100% offline Speech Recognition (iOS 18.6 on-device dictation)
/// and British English vocal synthesis via AVSpeechSynthesizer.
@MainActor
@Observable
final class VoiceService: NSObject {
    var isListening: Bool = false
    var isSpeaking: Bool = false
    var liveTranscript: String = ""
    var permissionError: String?

    var onFinalUtterance: ((String) -> Void)?
    var onSpeakingChanged: ((Bool) -> Void)?

    private let synthesizer = AVSpeechSynthesizer()
    private let speechRecognizer = SFSpeechRecognizer(locale: Locale(identifier: "en-US"))
    private let audioEngine = AVAudioEngine()
    private var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
    private var recognitionTask: SFSpeechRecognitionTask?
    private var silenceTimer: Task<Void, Never>?
    private var continuousMode: Bool = false

    override init() {
        super.init()
        synthesizer.delegate = self
    }

    // MARK: - British Text-to-Speech

    func speak(_ text: String) {
        let clean = text
            .replacingOccurrences(of: #"[\*_#`]"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: #"──.*?──"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: "═", with: "")
            .replacingOccurrences(of: "─", with: "")
            .trimmingCharacters(in: .whitespacesAndNewlines)

        guard !clean.isEmpty else { return }

        // Keep spoken mobile alerts concise if output is long telemetry
        let spokenSlice = clean.count > 420 ? String(clean.prefix(420)) + "." : clean

        configureAudioSession(playbackOnly: !isListening)
        if synthesizer.isSpeaking {
            synthesizer.stopSpeaking(at: .immediate)
        }

        let utterance = AVSpeechUtterance(string: spokenSlice)
        utterance.voice = preferredBritishVoice()
        utterance.rate = AVSpeechUtteranceDefaultSpeechRate * 0.98
        utterance.pitchMultiplier = 0.94
        synthesizer.speak(utterance)
    }

    func stopSpeaking() {
        if synthesizer.isSpeaking {
            synthesizer.stopSpeaking(at: .immediate)
        }
    }

    private func preferredBritishVoice() -> AVSpeechSynthesisVoice? {
        let voices = AVSpeechSynthesisVoice.speechVoices()
        if let daniel = voices.first(where: { $0.language == "en-GB" && $0.name.localizedCaseInsensitiveContains("Daniel") }) {
            return daniel
        }
        if let enhancedGB = voices.first(where: { $0.language == "en-GB" && $0.quality == .enhanced }) {
            return enhancedGB
        }
        return AVSpeechSynthesisVoice(language: "en-GB") ?? AVSpeechSynthesisVoice(language: "en-US")
    }

    // MARK: - On-Device Speech Recognition

    func startListening(continuous: Bool = false) {
        self.continuousMode = continuous
        Task { @MainActor in
            let authorized = await requestPermissions()
            guard authorized else { return }
            beginRecognitionSession()
        }
    }

    func stopListening() {
        continuousMode = false
        silenceTimer?.cancel()
        silenceTimer = nil
        tearDownAudioEngine()
        isListening = false
    }

    private func requestPermissions() async -> Bool {
        let speechStatus = await withCheckedContinuation { cont in
            SFSpeechRecognizer.requestAuthorization { status in
                cont.resume(returning: status)
            }
        }
        guard speechStatus == .authorized else {
            permissionError = "Speech recognition permission denied."
            return false
        }

        let micGranted = await AVAudioApplication.requestRecordPermission()
        guard micGranted else {
            permissionError = "Microphone access denied."
            return false
        }
        permissionError = nil
        return true
    }

    private func beginRecognitionSession() {
        tearDownAudioEngine()

        guard let recognizer = speechRecognizer, recognizer.isAvailable else {
            permissionError = "On-device speech recognizer unavailable."
            return
        }

        configureAudioSession(playbackOnly: false)

        let request = SFSpeechAudioBufferRecognitionRequest()
        request.shouldReportPartialResults = true
        if recognizer.supportsOnDeviceRecognition {
            request.requiresOnDeviceRecognition = true
        }
        self.recognitionRequest = request

        let inputNode = audioEngine.inputNode
        let recordingFormat = inputNode.outputFormat(forBus: 0)
        inputNode.removeTap(onBus: 0)
        inputNode.installTap(onBus: 0, bufferSize: 1024, format: recordingFormat) { buffer, _ in
            request.append(buffer)
        }

        audioEngine.prepare()
        do {
            try audioEngine.start()
            isListening = true
            liveTranscript = ""
        } catch {
            permissionError = "Audio capture fault: \(error.localizedDescription)"
            return
        }

        recognitionTask = recognizer.recognitionTask(with: request) { [weak self] result, error in
            guard let self else { return }
            Task { @MainActor in
                if let result {
                    let text = result.bestTranscription.formattedString
                    self.liveTranscript = text
                    self.resetSilenceCommitTimer(currentText: text)
                    if result.isFinal {
                        self.commitTranscript(text)
                    }
                }
                if error != nil {
                    self.tearDownAudioEngine()
                    self.isListening = false
                }
            }
        }
    }

    private func resetSilenceCommitTimer(currentText: String) {
        silenceTimer?.cancel()
        silenceTimer = Task { @MainActor [weak self] in
            try? await Task.sleep(for: .seconds(1.5))
            guard let self, !Task.isCancelled else { return }
            let trimmed = currentText.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                self.commitTranscript(trimmed)
            }
        }
    }

    private func commitTranscript(_ raw: String) {
        silenceTimer?.cancel()
        silenceTimer = nil
        tearDownAudioEngine()
        isListening = false
        liveTranscript = ""

        var cleaned = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        if cleaned.isEmpty { return }

        // Strip wake word if spoken
        let lower = cleaned.lowercased()
        if lower.hasPrefix("hey jarvis") {
            cleaned = String(cleaned.dropFirst(10)).trimmingCharacters(in: CharacterSet(charactersIn: " ,.;:"))
        } else if lower.hasPrefix("jarvis") {
            cleaned = String(cleaned.dropFirst(6)).trimmingCharacters(in: CharacterSet(charactersIn: " ,.;:"))
        }

        if !cleaned.isEmpty {
            onFinalUtterance?(cleaned)
        }

        if continuousMode {
            Task { @MainActor [weak self] in
                try? await Task.sleep(for: .milliseconds(500))
                if let self, self.continuousMode, !self.isSpeaking {
                    self.beginRecognitionSession()
                }
            }
        }
    }

    private func tearDownAudioEngine() {
        if audioEngine.isRunning {
            audioEngine.stop()
        }
        audioEngine.inputNode.removeTap(onBus: 0)
        recognitionRequest?.endAudio()
        recognitionRequest = nil
        recognitionTask?.cancel()
        recognitionTask = nil
    }

    private func configureAudioSession(playbackOnly: Bool) {
        let session = AVAudioSession.sharedInstance()
        do {
            if playbackOnly {
                try session.setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
            } else {
                try session.setCategory(.playAndRecord, mode: .measurement, options: [.defaultToSpeaker, .allowBluetoothA2DP])
            }
            try session.setActive(true, options: .notifyOthersOnDeactivation)
        } catch {
            // Non-fatal on simulator
        }
    }
}

extension VoiceService: AVSpeechSynthesizerDelegate {
    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didStart utterance: AVSpeechUtterance) {
        Task { @MainActor in
            self.isSpeaking = true
            self.onSpeakingChanged?(true)
        }
    }

    nonisolated func speechSynthesizer(_ synthesizer: AVSpeechSynthesizer, didFinish utterance: AVSpeechUtterance) {
        Task { @MainActor in
            self.isSpeaking = false
            self.onSpeakingChanged?(false)
            if self.continuousMode && !self.isListening {
                self.beginRecognitionSession()
            }
        }
    }
}
