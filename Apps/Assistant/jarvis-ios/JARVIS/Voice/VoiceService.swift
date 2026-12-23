import Foundation
import AVFoundation
import Speech
import Observation

struct BritishVoiceOption: Identifiable, Hashable {
    let identifier: String
    let name: String
    let language: String
    let qualityLabel: String
    let qualityRank: Int
    let isMalePreferred: Bool

    var id: String { identifier }
}

/// Handles 100% offline Speech Recognition (on-device dictation)
/// and refined British English vocal synthesis via AVSpeechSynthesizer.
@MainActor
@Observable
final class VoiceService: NSObject {
    var isListening: Bool = false
    var isSpeaking: Bool = false
    var liveTranscript: String = ""
    var permissionError: String?

    var selectedVoiceIdentifier: String {
        didSet { UserDefaults.standard.set(selectedVoiceIdentifier, forKey: Self.voiceIDKey) }
    }
    var speechRateMultiplier: Float {
        didSet { UserDefaults.standard.set(speechRateMultiplier, forKey: Self.rateKey) }
    }
    var speechPitch: Float {
        didSet { UserDefaults.standard.set(speechPitch, forKey: Self.pitchKey) }
    }

    var onFinalUtterance: ((String) -> Void)?
    var onSpeakingChanged: ((Bool) -> Void)?

    private let synthesizer = AVSpeechSynthesizer()
    private let speechRecognizer = SFSpeechRecognizer(locale: Locale(identifier: "en-US"))
    private let audioEngine = AVAudioEngine()
    private var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
    private var recognitionTask: SFSpeechRecognitionTask?
    private var silenceTimer: Task<Void, Never>?
    private var continuousMode: Bool = false

    private static let voiceIDKey = "jarvis.voice.selectedIdentifier"
    private static let rateKey = "jarvis.voice.rateMultiplier"
    private static let pitchKey = "jarvis.voice.pitchMultiplier"

    // Refined British male voice priority (Paul Bettany / classic butler cadence).
    private static let preferredMaleNames = ["jamie", "oliver", "arthur", "malcolm", "daniel", "gordon", "lee", "aaron"]
    private static let noveltyVoiceNames: Set<String> = [
        "albert", "bad news", "bahh", "bells", "boing", "bubbles", "cellos",
        "eddy", "flo", "fred", "good news", "grandma", "grandpa", "jester",
        "organ", "ralph", "reed", "rocko", "sandy", "shelley", "superstar",
        "trinoids", "whisper", "wobble", "zarvox"
    ]

    override init() {
        let defaults = UserDefaults.standard
        self.selectedVoiceIdentifier = defaults.string(forKey: Self.voiceIDKey) ?? ""
        let savedRate = defaults.float(forKey: Self.rateKey)
        self.speechRateMultiplier = savedRate > 0.5 ? savedRate : 0.94
        let savedPitch = defaults.float(forKey: Self.pitchKey)
        self.speechPitch = savedPitch > 0.5 ? savedPitch : 0.95
        super.init()
        synthesizer.delegate = self
    }

    // MARK: - Voice Discovery & Ranking

    var availableBritishVoices: [BritishVoiceOption] {
        rankedBritishAVVoices().map { v in
            let qRank = Self.qualityRank(v.quality)
            let qLabel = qRank == 3 ? "PREMIUM" : (qRank == 2 ? "ENHANCED" : "COMPACT")
            return BritishVoiceOption(
                identifier: v.identifier,
                name: v.name,
                language: v.language,
                qualityLabel: qLabel,
                qualityRank: qRank,
                isMalePreferred: Self.isMaleBritish(v)
            )
        }
    }

    var activeVoice: AVSpeechSynthesisVoice? {
        preferredBritishVoice()
    }

    var activeVoiceDisplayName: String {
        activeVoice?.name ?? "Default (en-GB)"
    }

    var activeVoiceQualityLabel: String {
        guard let v = activeVoice else { return "COMPACT" }
        switch Self.qualityRank(v.quality) {
        case 3: return "PREMIUM"
        case 2: return "ENHANCED"
        default: return "COMPACT"
        }
    }

    var needsEnhancedVoiceUpgrade: Bool {
        guard let v = activeVoice else { return true }
        return Self.qualityRank(v.quality) < 2
    }

    func selectVoice(identifier: String) {
        selectedVoiceIdentifier = identifier
    }

    func selectVoice(matching name: String) -> AVSpeechSynthesisVoice? {
        let q = name.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return nil }
        if q == "auto" || q == "best" {
            selectedVoiceIdentifier = ""
            return preferredBritishVoice()
        }
        guard let match = rankedBritishAVVoices().first(where: { $0.name.lowercased().contains(q) }) else {
            return nil
        }
        selectedVoiceIdentifier = match.identifier
        return match
    }

    func speakSample() {
        speak("Good evening, Tyler. All subsystems are online and operating within nominal parameters. At your service, sir.")
    }

    func voiceCatalogSummary() -> String {
        let options = availableBritishVoices
        guard !options.isEmpty else {
            return "No British English (en-GB) voices found on this device."
        }
        let activeID = activeVoice?.identifier ?? ""
        var lines = ["British Voice Catalog (\(options.count) installed):"]
        for opt in options.prefix(12) {
            let mark = opt.identifier == activeID ? "▸" : " "
            let genderTag = opt.isMalePreferred ? "UK Male" : "UK"
            lines.append("\(mark) \(opt.name) [\(opt.qualityLabel) • \(genderTag)]")
        }
        if needsEnhancedVoiceUpgrade {
            lines.append("")
            lines.append("Tip: Only Compact voices are installed — they sound robotic.")
            lines.append("Download Jamie (Premium), Arthur (Enhanced), Oliver (Enhanced), or Daniel (Enhanced) in:")
            lines.append("iOS Settings → Accessibility → Read & Speak → Voices → English → English (UK)")
        }
        lines.append("Commands: /voice list | /voice test | /voice auto | /voice <name>")
        return lines.joined(separator: "\n")
    }

    private static func qualityRank(_ quality: AVSpeechSynthesisVoiceQuality) -> Int {
        switch quality {
        case .premium: return 3
        case .enhanced: return 2
        default: return 1
        }
    }

    private static func isNoveltyVoice(_ v: AVSpeechSynthesisVoice) -> Bool {
        if v.voiceTraits.contains(.isNoveltyVoice) { return true }
        return noveltyVoiceNames.contains(v.name.lowercased())
    }

    private static func isMaleBritish(_ v: AVSpeechSynthesisVoice) -> Bool {
        if v.gender == .male { return true }
        let lower = v.name.lowercased()
        return preferredMaleNames.contains(where: { lower.contains($0) })
    }

    private func rankedBritishAVVoices() -> [AVSpeechSynthesisVoice] {
        let all = AVSpeechSynthesisVoice.speechVoices()
        let ukVoices = all.filter {
            $0.language.lowercased().hasPrefix("en-gb") && !Self.isNoveltyVoice($0)
        }
        let pool = ukVoices.isEmpty ? all.filter { $0.language.lowercased().hasPrefix("en-ie") || $0.language.lowercased().hasPrefix("en-au") } : ukVoices

        return pool.sorted { a, b in
            // 1. Always prefer Premium > Enhanced > Compact (fixes robotic Daniel Compact bug)
            let qa = Self.qualityRank(a.quality)
            let qb = Self.qualityRank(b.quality)
            if qa != qb { return qa > qb }

            // 2. Prefer British male voices
            let ma = Self.isMaleBritish(a)
            let mb = Self.isMaleBritish(b)
            if ma != mb { return ma }

            // 3. Rank preferred refined UK male names (Jamie > Oliver > Arthur > Malcolm > Daniel ...)
            let ia = Self.preferredMaleNames.firstIndex(where: { a.name.lowercased().contains($0) }) ?? 99
            let ib = Self.preferredMaleNames.firstIndex(where: { b.name.lowercased().contains($0) }) ?? 99
            if ia != ib { return ia < ib }

            return a.name.localizedCaseInsensitiveCompare(b.name) == .orderedAscending
        }
    }

    private func preferredBritishVoice() -> AVSpeechSynthesisVoice? {
        if !selectedVoiceIdentifier.isEmpty,
           let explicit = AVSpeechSynthesisVoice(identifier: selectedVoiceIdentifier) {
            return explicit
        }
        return rankedBritishAVVoices().first
            ?? AVSpeechSynthesisVoice(language: "en-GB")
            ?? AVSpeechSynthesisVoice(language: "en-US")
    }

    // MARK: - British Text-to-Speech

    func speak(_ text: String) {
        let clean = sanitizeForSpeech(text)
        guard !clean.isEmpty else { return }

        // Keep spoken mobile alerts concise if output is long telemetry
        let spokenSlice = clean.count > 420 ? String(clean.prefix(420)) + "." : clean

        configureAudioSession(playbackOnly: !isListening)
        if synthesizer.isSpeaking {
            synthesizer.stopSpeaking(at: .immediate)
        }

        let utterance = AVSpeechUtterance(string: spokenSlice)
        let chosen = preferredBritishVoice()
        utterance.voice = chosen

        // Slightly crisper, measured delivery; avoid overly heavy pitch shift on compact voices
        let isHighQuality = chosen.map { Self.qualityRank($0.quality) >= 2 } ?? false
        let baseRate = AVSpeechUtteranceDefaultSpeechRate * speechRateMultiplier
        utterance.rate = max(AVSpeechUtteranceMinimumSpeechRate, min(AVSpeechUtteranceMaximumSpeechRate, baseRate))
        utterance.pitchMultiplier = isHighQuality ? speechPitch : max(0.96, speechPitch)
        utterance.preUtteranceDelay = 0.04
        utterance.postUtteranceDelay = 0.08
        synthesizer.speak(utterance)
    }

    private func sanitizeForSpeech(_ text: String) -> String {
        text
            .replacingOccurrences(of: #"https?://\S+"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: #"[\*_#`▸]"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: #"──.*?──"#, with: "", options: .regularExpression)
            .replacingOccurrences(of: "•", with: ". ")
            .replacingOccurrences(of: "|", with: ", ")
            .replacingOccurrences(of: "═", with: "")
            .replacingOccurrences(of: "─", with: "")
            .replacingOccurrences(of: "⚠", with: "Warning: ")
            .replacingOccurrences(of: "⏰", with: "")
            .replacingOccurrences(of: #"\s+"#, with: " ", options: .regularExpression)
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }

    func stopSpeaking() {
        if synthesizer.isSpeaking {
            synthesizer.stopSpeaking(at: .immediate)
        }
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
