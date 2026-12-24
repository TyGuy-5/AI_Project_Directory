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

struct VoiceboxVoiceOption: Identifiable, Hashable, Decodable {
    let id: String
    let name: String
    let language: String?
    let engine: String?
    let kind: String?
    let source: String?

    var displayLabel: String {
        let eng = (engine ?? "").isEmpty ? "" : " • \(engine!.uppercased())"
        let kindTag = (kind ?? "").isEmpty ? "" : " [\(kind!.uppercased())]"
        return "\(name)\(eng)\(kindTag)"
    }
}

private struct VoiceboxVoicesListResponse: Decodable {
    let data: [VoiceboxVoiceOption]
}

/// Handles 100% offline Speech Recognition (on-device dictation)
/// and low-latency British TTS via a local Voicebox server (OpenAI-compatible LAN API)
/// with automatic zero-stall fallback to AVSpeechSynthesizer.
@MainActor
@Observable
final class VoiceService: NSObject {
    var isListening: Bool = false
    var isSpeaking: Bool = false
    var liveTranscript: String = ""
    var permissionError: String?

    // Voicebox (https://github.com/jamiepine/voicebox) LAN settings
    var voiceboxEnabled: Bool {
        didSet { UserDefaults.standard.set(voiceboxEnabled, forKey: Self.vbEnabledKey) }
    }
    var voiceboxHost: String {
        didSet {
            UserDefaults.standard.set(voiceboxHost, forKey: Self.vbHostKey)
            voiceboxCooldownUntil = .distantPast
            if voiceboxHost.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                voiceboxStatus = "Set Mac IP:17493"
            }
        }
    }
    var voiceboxVoice: String {
        didSet { UserDefaults.standard.set(voiceboxVoice, forKey: Self.vbVoiceKey) }
    }
    var voiceboxModel: String {
        didSet { UserDefaults.standard.set(voiceboxModel, forKey: Self.vbModelKey) }
    }
    var voiceboxInstructions: String {
        didSet { UserDefaults.standard.set(voiceboxInstructions, forKey: Self.vbInstructionsKey) }
    }
    var voiceboxStatus: String = "Set Mac IP:17493"
    var voiceboxVoices: [VoiceboxVoiceOption] = []
    var lastEngineUsed: String = "IOS"

    // On-device AVSpeechSynthesizer fallback settings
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
    private var audioPlayer: AVAudioPlayer?
    private var playbackContinuation: CheckedContinuation<Void, Never>?
    private var voiceboxTask: Task<Void, Never>?
    private var speechGeneration: Int = 0
    private var voiceboxCooldownUntil: Date = .distantPast
    private var activeSessionIsPlaybackOnly: Bool?

    private let speechRecognizer = SFSpeechRecognizer(locale: Locale(identifier: "en-US"))
    private let audioEngine = AVAudioEngine()
    private var recognitionRequest: SFSpeechAudioBufferRecognitionRequest?
    private var recognitionTask: SFSpeechRecognitionTask?
    private var silenceTimer: Task<Void, Never>?
    private var continuousMode: Bool = false

    private static let voiceIDKey = "jarvis.voice.selectedIdentifier"
    private static let rateKey = "jarvis.voice.rateMultiplier"
    private static let pitchKey = "jarvis.voice.pitchMultiplier"
    private static let vbEnabledKey = "jarvis.voicebox.enabled"
    private static let vbHostKey = "jarvis.voicebox.host"
    private static let vbVoiceKey = "jarvis.voicebox.voice"
    private static let vbModelKey = "jarvis.voicebox.model"
    private static let vbInstructionsKey = "jarvis.voicebox.instructions"

    static let builtInVoiceboxPresets: [String] = [
        "kokoro:bm_george",
        "kokoro:bm_daniel",
        "kokoro:bm_lewis",
        "kokoro:bm_fable"
    ]

    // Refined British male voice priority (Paul Bettany / classic butler cadence).
    private static let preferredMaleNames = ["jamie", "oliver", "arthur", "malcolm", "daniel", "gordon", "lee", "aaron"]
    private static let noveltyVoiceNames: Set<String> = [
        "albert", "bad news", "bahh", "bells", "boing", "bubbles", "cellos",
        "eddy", "flo", "fred", "good news", "grandma", "grandpa", "jester",
        "organ", "ralph", "reed", "rocko", "sandy", "shelley", "superstar",
        "trinoids", "whisper", "wobble", "zarvox"
    ]

    private let urlSession: URLSession = {
        let cfg = URLSessionConfiguration.ephemeral
        cfg.timeoutIntervalForRequest = 12
        cfg.timeoutIntervalForResource = 20
        cfg.waitsForConnectivity = false
        return URLSession(configuration: cfg)
    }()

    override init() {
        let defaults = UserDefaults.standard
        if defaults.object(forKey: Self.vbEnabledKey) == nil {
            self.voiceboxEnabled = true
        } else {
            self.voiceboxEnabled = defaults.bool(forKey: Self.vbEnabledKey)
        }
        let savedHost = defaults.string(forKey: Self.vbHostKey) ?? ""
        self.voiceboxHost = savedHost
        self.voiceboxVoice = defaults.string(forKey: Self.vbVoiceKey).flatMap { $0.isEmpty ? nil : $0 } ?? "kokoro:bm_george"
        self.voiceboxModel = defaults.string(forKey: Self.vbModelKey).flatMap { $0.isEmpty ? nil : $0 } ?? "tts-1"
        self.voiceboxInstructions = defaults.string(forKey: Self.vbInstructionsKey) ?? ""
        self.selectedVoiceIdentifier = defaults.string(forKey: Self.voiceIDKey) ?? ""
        let savedRate = defaults.float(forKey: Self.rateKey)
        // Default 1.06x gives crisp butler cadence (previous 0.94x felt sluggish).
        self.speechRateMultiplier = savedRate > 0.5 ? savedRate : 1.06
        let savedPitch = defaults.float(forKey: Self.pitchKey)
        self.speechPitch = savedPitch > 0.5 ? savedPitch : 0.97
        super.init()
        synthesizer.delegate = self
        if !savedHost.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            self.voiceboxStatus = "Ready (\(savedHost))"
        }
    }

    // MARK: - Voicebox LAN Client

    var normalizedVoiceboxBaseURL: URL? {
        var raw = voiceboxHost.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !raw.isEmpty else { return nil }
        while raw.hasSuffix("/") { raw.removeLast() }
        if !raw.lowercased().hasPrefix("http://") && !raw.lowercased().hasPrefix("https://") {
            raw = "http://\(raw)"
        }
        return URL(string: raw)
    }

    var isVoiceboxConfigured: Bool {
        voiceboxEnabled && normalizedVoiceboxBaseURL != nil
    }

    var activeEngineLabel: String {
        if lastEngineUsed == "VOICEBOX" && isVoiceboxConfigured {
            return "VOICEBOX"
        }
        return isVoiceboxConfigured ? "VOICEBOX (STANDBY)" : "IOS FALLBACK"
    }

    func testVoiceboxConnection(speakPreview: Bool = true) async -> String {
        voiceboxCooldownUntil = .distantPast
        guard let baseURL = normalizedVoiceboxBaseURL else {
            voiceboxStatus = "Set Mac IP:17493"
            return "No Voicebox host configured. Set it in Ops Hub or run `/voice box <mac-ip>:17493`."
        }
        voiceboxStatus = "Connecting..."
        do {
            var healthReq = URLRequest(url: baseURL.appendingPathComponent("health"))
            healthReq.timeoutInterval = 3.0
            let (_, healthResp) = try await urlSession.data(for: healthReq)
            guard let http = healthResp as? HTTPURLResponse, (200..<300).contains(http.statusCode) else {
                voiceboxStatus = "Server rejected /health"
                return "Voicebox at \(baseURL.absoluteString) did not return HTTP 200 on /health."
            }
            let voices = await fetchVoiceboxVoices()
            voiceboxStatus = voices.isEmpty ? "Online" : "Online • \(voices.count) voices"
            if speakPreview {
                voiceboxEnabled = true
                speakSample()
            }
            return "Voicebox online at \(baseURL.absoluteString) (\(voices.count) voices). Active voice: \(voiceboxVoice)."
        } catch {
            voiceboxCooldownUntil = Date().addingTimeInterval(20)
            voiceboxStatus = "Unreachable — using iOS voice"
            lastEngineUsed = "IOS"
            return "Voicebox unreachable at \(baseURL.absoluteString): \(error.localizedDescription). Using iOS voice fallback."
        }
    }

    @discardableResult
    func fetchVoiceboxVoices() async -> [VoiceboxVoiceOption] {
        guard let baseURL = normalizedVoiceboxBaseURL else { return [] }
        do {
            var req = URLRequest(url: baseURL.appendingPathComponent("v1/audio/voices"))
            req.timeoutInterval = 4.0
            req.setValue("Bearer voicebox", forHTTPHeaderField: "Authorization")
            let (data, resp) = try await urlSession.data(for: req)
            guard let http = resp as? HTTPURLResponse, (200..<300).contains(http.statusCode) else { return [] }
            let decoded = try JSONDecoder().decode(VoiceboxVoicesListResponse.self, from: data)
            let sorted = decoded.data.sorted { a, b in
                let ap = (a.source == "profile") ? 0 : 1
                let bp = (b.source == "profile") ? 0 : 1
                if ap != bp { return ap < bp }
                return a.name.localizedCaseInsensitiveCompare(b.name) == .orderedAscending
            }
            voiceboxVoices = sorted
            return sorted
        } catch {
            return []
        }
    }

    func voiceboxCatalogSummary() -> String {
        var lines: [String] = []
        let hostText = normalizedVoiceboxBaseURL?.absoluteString ?? "(not set)"
        lines.append("Voicebox Status: \(voiceboxStatus)")
        lines.append("Server: \(hostText) | Enabled: \(voiceboxEnabled ? "ON" : "OFF")")
        lines.append("Voice: \(voiceboxVoice) | Model: \(voiceboxModel) | Speed: \(String(format: "%.2fx", speechRateMultiplier))")
        if !voiceboxVoices.isEmpty {
            lines.append("")
            lines.append("Synced Voices (\(voiceboxVoices.count)):")
            for v in voiceboxVoices.prefix(16) {
                let mark = (v.id == voiceboxVoice || v.name.lowercased() == voiceboxVoice.lowercased()) ? "▸" : " "
                lines.append("\(mark) \(v.id) — \(v.displayLabel)")
            }
        } else {
            lines.append("Preset UK Male IDs: \(Self.builtInVoiceboxPresets.joined(separator: ", "))")
        }
        lines.append("Commands: /voice box <ip:17493> | /voice box voice <id> | /voice box model <name> | /voice box test | /voice box on|off | /voice speed <0.8-1.45>")
        return lines.joined(separator: "\n")
    }

    private func synthesizeVoiceboxWAV(text: String, baseURL: URL) async throws -> Data {
        var req = URLRequest(url: baseURL.appendingPathComponent("v1/audio/speech"))
        req.httpMethod = "POST"
        req.timeoutInterval = 14.0
        req.setValue("application/json", forHTTPHeaderField: "Content-Type")
        req.setValue("Bearer voicebox", forHTTPHeaderField: "Authorization")

        var payload: [String: Any] = [
            "model": voiceboxModel.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "tts-1" : voiceboxModel,
            "voice": voiceboxVoice.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? "kokoro:bm_george" : voiceboxVoice,
            "input": text,
            "response_format": "wav",
            "speed": max(0.5, min(2.0, Double(speechRateMultiplier)))
        ]
        let inst = voiceboxInstructions.trimmingCharacters(in: .whitespacesAndNewlines)
        if !inst.isEmpty {
            payload["instructions"] = inst
        }
        req.httpBody = try JSONSerialization.data(withJSONObject: payload)

        let (data, resp) = try await urlSession.data(for: req)
        guard let http = resp as? HTTPURLResponse, (200..<300).contains(http.statusCode), !data.isEmpty else {
            let code = (resp as? HTTPURLResponse)?.statusCode ?? -1
            throw URLError(.badServerResponse, userInfo: [NSLocalizedDescriptionKey: "HTTP \(code)"])
        }
        return data
    }

    private static func splitIntoSpeechChunks(_ text: String) -> [String] {
        if text.count <= 130 { return [text] }
        let pattern = #"(?<=[.!?])\s+"#
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [text] }
        let range = NSRange(text.startIndex..., in: text)
        var raw: [String] = []
        var lastEnd = text.startIndex
        for match in regex.matches(in: text, range: range) {
            if let r = Range(match.range, in: text) {
                let piece = text[lastEnd..<r.lowerBound].trimmingCharacters(in: .whitespacesAndNewlines)
                if !piece.isEmpty { raw.append(piece) }
                lastEnd = r.upperBound
            }
        }
        let tail = text[lastEnd...].trimmingCharacters(in: .whitespacesAndNewlines)
        if !tail.isEmpty { raw.append(tail) }
        guard !raw.isEmpty else { return [text] }

        // Merge tiny fragments so chunk 1 starts fast without choppy micro-calls.
        var merged: [String] = []
        for s in raw {
            if let last = merged.last, last.count < 16 {
                merged[merged.count - 1] = "\(last) \(s)"
            } else {
                merged.append(s)
            }
        }
        return merged
    }

    private func playWAVData(_ data: Data) async {
        do {
            let player = try AVAudioPlayer(data: data)
            player.delegate = self
            player.prepareToPlay()
            self.audioPlayer = player
            await withCheckedContinuation { (cont: CheckedContinuation<Void, Never>) in
                self.playbackContinuation = cont
                if !player.play() {
                    self.playbackContinuation = nil
                    cont.resume()
                }
            }
        } catch {
            // Skip undecodable chunk cleanly
        }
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

    // MARK: - Text-to-Speech (Voicebox LAN Streaming + Fast iOS Fallback)

    func speak(_ text: String) {
        let clean = sanitizeForSpeech(text)
        guard !clean.isEmpty else { return }

        // Keep spoken mobile alerts concise if output is long telemetry
        let spokenSlice = clean.count > 480 ? String(clean.prefix(480)) + "." : clean

        stopSpeaking()
        speechGeneration += 1
        let gen = speechGeneration

        configureAudioSession(playbackOnly: !isListening)

        if isVoiceboxConfigured, Date() >= voiceboxCooldownUntil, let baseURL = normalizedVoiceboxBaseURL {
            let chunks = Self.splitIntoSpeechChunks(spokenSlice)
            voiceboxTask = Task { @MainActor [weak self] in
                guard let self else { return }
                // Prefetch next chunk in parallel while current chunk plays for minimal latency.
                var nextFetch: Task<Data?, Never>? = Task { [weak self] in
                    guard let self else { return nil }
                    return try? await self.synthesizeVoiceboxWAV(text: chunks[0], baseURL: baseURL)
                }

                for i in chunks.indices {
                    guard !Task.isCancelled, gen == self.speechGeneration else {
                        nextFetch?.cancel()
                        return
                    }
                    let wavData = await nextFetch?.value
                    guard !Task.isCancelled, gen == self.speechGeneration else { return }

                    guard let wavData else {
                        if i == 0 {
                            self.voiceboxCooldownUntil = Date().addingTimeInterval(20)
                            self.voiceboxStatus = "Unreachable — using iOS voice"
                            self.lastEngineUsed = "IOS"
                            self.speakWithSystemSynthesizer(spokenSlice)
                        } else {
                            self.finishVoiceboxPlayback()
                        }
                        return
                    }

                    if i == 0 {
                        self.lastEngineUsed = "VOICEBOX"
                        self.voiceboxStatus = "Streaming (\(self.voiceboxVoice))"
                        self.isSpeaking = true
                        self.onSpeakingChanged?(true)
                    }

                    if i + 1 < chunks.count {
                        let nextText = chunks[i + 1]
                        nextFetch = Task { [weak self] in
                            guard let self else { return nil }
                            return try? await self.synthesizeVoiceboxWAV(text: nextText, baseURL: baseURL)
                        }
                    } else {
                        nextFetch = nil
                    }

                    await self.playWAVData(wavData)
                }

                if gen == self.speechGeneration {
                    self.finishVoiceboxPlayback()
                }
            }
            return
        }

        lastEngineUsed = "IOS"
        speakWithSystemSynthesizer(spokenSlice)
    }

    private func speakWithSystemSynthesizer(_ spokenSlice: String) {
        let utterance = AVSpeechUtterance(string: spokenSlice)
        let chosen = preferredBritishVoice()
        utterance.voice = chosen

        // Crisp delivery without sluggish pre/post utterance pauses.
        let isHighQuality = chosen.map { Self.qualityRank($0.quality) >= 2 } ?? false
        let baseRate = AVSpeechUtteranceDefaultSpeechRate * speechRateMultiplier
        utterance.rate = max(AVSpeechUtteranceMinimumSpeechRate, min(AVSpeechUtteranceMaximumSpeechRate, baseRate))
        utterance.pitchMultiplier = isHighQuality ? speechPitch : max(0.96, speechPitch)
        utterance.preUtteranceDelay = 0.0
        utterance.postUtteranceDelay = 0.0
        synthesizer.speak(utterance)
    }

    private func finishVoiceboxPlayback() {
        audioPlayer = nil
        isSpeaking = false
        onSpeakingChanged?(false)
        if continuousMode && !isListening {
            beginRecognitionSession()
        }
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
        speechGeneration += 1
        voiceboxTask?.cancel()
        voiceboxTask = nil
        if let player = audioPlayer {
            player.stop()
            audioPlayer = nil
        }
        if let cont = playbackContinuation {
            playbackContinuation = nil
            cont.resume()
        }
        if synthesizer.isSpeaking {
            synthesizer.stopSpeaking(at: .immediate)
        }
        if isSpeaking {
            isSpeaking = false
            onSpeakingChanged?(false)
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
        if activeSessionIsPlaybackOnly == playbackOnly { return }
        let session = AVAudioSession.sharedInstance()
        do {
            if playbackOnly {
                try session.setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
            } else {
                try session.setCategory(.playAndRecord, mode: .measurement, options: [.defaultToSpeaker, .allowBluetoothA2DP])
            }
            try session.setActive(true, options: .notifyOthersOnDeactivation)
            activeSessionIsPlaybackOnly = playbackOnly
        } catch {
            // Non-fatal on simulator
        }
    }
}

extension VoiceService: AVAudioPlayerDelegate {
    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor in
            if let cont = self.playbackContinuation {
                self.playbackContinuation = nil
                cont.resume()
            }
        }
    }

    nonisolated func audioPlayerDecodeErrorDidOccur(_ player: AVAudioPlayer, error: Error?) {
        Task { @MainActor in
            if let cont = self.playbackContinuation {
                self.playbackContinuation = nil
                cont.resume()
            }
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
