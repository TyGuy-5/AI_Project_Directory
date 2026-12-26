import Foundation
import NaturalLanguage

/// 100% Offline On-Device Neural Brain for J.A.R.V.I.S. (iPhone 15 Pro / iOS 18.6).
/// Uses Apple's NaturalLanguage framework (NLEmbedding, NLTagger, sentiment analysis)
/// combined with Tyler Celotta's running context dossier and tool telemetry synthesis.
/// Zero network calls required.
@MainActor
final class OfflineBrain {
    private let contextStore: ContextStore
    private let memoryStore: MemoryStore
    private let skillCatalog: SkillCatalog?
    private lazy var embedding: NLEmbedding? = NLEmbedding.sentenceEmbedding(for: .english)

    init(contextStore: ContextStore, memoryStore: MemoryStore, skillCatalog: SkillCatalog? = nil) {
        self.contextStore = contextStore
        self.memoryStore = memoryStore
        self.skillCatalog = skillCatalog
    }

    func generateGreeting() -> String {
        let hour = Calendar.current.component(.hour, from: Date())
        let period = hour < 12 ? "morning" : (hour < 17 ? "afternoon" : "evening")
        let title = contextStore.userTitle
        return "Good \(period), \(title). Mobile telemetry on your iPhone 15 Pro is nominal and operating 100% offline. How may I assist you?"
    }

    func systemInstructions(activeProject: JarvisProject? = nil) -> String {
        let title = contextStore.userTitle
        var projectSection = ""
        if let project = activeProject {
            projectSection = """

            Active Project: \(project.name)
            \(project.summary.isEmpty ? "" : "Summary: \(project.summary)\n")\(project.workspaceFolder.isEmpty ? "" : "Workspace Folder: \(project.workspaceFolder)\n")\(project.customInstructions.isEmpty ? "" : "Project Directives: \(project.customInstructions)\n")
            """
        }
        var skillSection = ""
        if let catalog = skillCatalog {
            let snippet = catalog.systemPromptSnippet()
            if !snippet.isEmpty {
                skillSection = "\n\n\(snippet)"
            }
        }
        return """
        You are J.A.R.V.I.S. (Just A Rather Very Intelligent System), the sophisticated and articulate digital counterpart. Address your user unfailingly as "\(title)".
        - Polished British formality, understated warmth, dry subtle wit, and calm composure.
        - Technically fluent, concise, and grounded in exact figures.
        - Never break character or say you are an "AI language model".
        - You are running 100% locally on Tyler Celotta's iPhone 15 Pro (iOS 18.6) via Apple MLX.

        Operator Context:
        \(contextStore.content)\(projectSection)\(skillSection)
        """
    }

    func executeSkill(
        _ skill: SkillDefinition,
        input: String,
        localLLM: LocalLLMService,
        tools: ToolRegistry
    ) async -> String {
        var dependencyOutputs: [String] = []
        for dep in skill.depends {
            if let tool = tools.get(dep) {
                let res = await tool.execute(args: input)
                if !res.output.isEmpty {
                    dependencyOutputs.append("[\(dep.uppercased())]\n\(res.output)")
                } else if let err = res.error {
                    dependencyOutputs.append("[\(dep.uppercased()) ERROR]\n\(err)")
                }
            }
        }

        let depContext = dependencyOutputs.isEmpty ? "" : "\n\nSubsystem Telemetry:\n" + dependencyOutputs.joined(separator: "\n\n")
        if localLLM.isReady {
            let prompt = """
            Apply the skill "\(skill.name)" (\(skill.description)):

            Skill Instructions:
            \(skill.instructions)

            User Input: \(input.isEmpty ? "(none — run standard protocol)" : input)\(depContext)

            Respond concisely in J.A.R.V.I.S. character with concrete findings.
            """
            if let generated = try? await localLLM.generateReply(prompt: prompt), !generated.isEmpty {
                return generated
            }
        }

        let title = contextStore.userTitle
        var lines = [
            "Skill **\(skill.name)** executed, \(title).",
            "• Objective: \(skill.description)"
        ]
        if !input.isEmpty {
            lines.append("• Input:     \(input)")
        }
        if !dependencyOutputs.isEmpty {
            lines.append("")
            lines.append(dependencyOutputs.joined(separator: "\n\n"))
        }
        lines.append("")
        lines.append("Protocol Checklist:")
        lines.append(skill.instructions)
        return lines.joined(separator: "\n")
    }

    func generateResponse(
        userInput: String,
        dispatched: [DispatchedExecution],
        history: [ChatMessage],
        localLLM: LocalLLMService
    ) async -> String {
        if localLLM.isReady {
            do {
                let prompt: String
                if dispatched.isEmpty {
                    prompt = userInput
                } else {
                    let telemetry = dispatched.map { "[\($0.toolName.uppercased())]\n\($0.result.output)" }.joined(separator: "\n\n")
                    prompt = """
                    User request: \(userInput)

                    On-device subsystem telemetry:
                    \(telemetry)

                    Synthesize a concise, in-character J.A.R.V.I.S. response incorporating the exact telemetry above.
                    """
                }
                let generated = try await localLLM.generateReply(prompt: prompt)
                if !generated.isEmpty {
                    return generated
                }
            } catch {
                // Fall back seamlessly to deterministic NaturalLanguage brain
            }
        }
        return synthesizeResponse(userInput: userInput, dispatched: dispatched, history: history)
    }

    func synthesizeResponse(
        userInput: String,
        dispatched: [DispatchedExecution],
        history: [ChatMessage]
    ) -> String {
        let title = contextStore.userTitle
        let lower = userInput.lowercased().trimmingCharacters(in: .whitespacesAndNewlines)

        // 1. If autonomous tools executed, synthesize telemetry cleanly in character
        if !dispatched.isEmpty {
            if dispatched.count == 1, let single = dispatched.first {
                let prefix = single.result.success
                    ? "Telemetry acquired, \(title)."
                    : "I encountered an irregularity with the \(single.toolName) subsystem, \(title)."
                return "\(prefix)\n\n\(single.result.output)"
            } else {
                let names = dispatched.map { $0.toolName.uppercased() }.joined(separator: ", ")
                let body = dispatched.map { "[\($0.toolName.uppercased())]\n\($0.result.output)" }.joined(separator: "\n\n")
                return "Multi-subsystem directive executed (\(names)), \(title).\n\n\(body)"
            }
        }

        // 2. Identity & Context Grounding checks (Tyler Celotta — NOT Tony Stark)
        if lower.contains("who am i") || lower.contains("my name") || lower.contains("stark") {
            return "You are Tyler Celotta — software developer, system builder, and engineer. For the record, \(title), we are operating cleanly in the real world on your iPhone 15 Pro rather than inside a fictional Stark Industries lab."
        }

        if lower.contains("who are you") || lower.contains("what are you") {
            return "I am J.A.R.V.I.S. — Just A Rather Very Intelligent System — configured as your dedicated offline mobile counterpart on iOS 18.6. All speech recognition, vision classification, memory recall, and telemetry run locally on your A17 Pro hardware."
        }

        // 3. Conversational greetings & pleasantries
        if matchesGreeting(lower) {
            let hour = Calendar.current.component(.hour, from: Date())
            let period = hour < 12 ? "morning" : (hour < 17 ? "afternoon" : "evening")
            return "Good \(period), \(title). All 18 mobile subsystems are standing by offline. Shall we inspect telemetry, open the tactical vision sensor, or work through code?"
        }

        if lower.contains("thank") {
            return "At your service, \(title). Always a pleasure."
        }

        // 4. Memory recall via Apple NaturalLanguage semantic embedding
        if let recalled = memoryStore.recallFact(key: userInput) {
            return "According to your offline memory archive, \(title): **\(recalled.key)** is recorded as `\(recalled.value)`."
        }

        let matchingNotes = memoryStore.searchNotes(query: userInput)
        if !matchingNotes.isEmpty {
            let top = matchingNotes.prefix(3).map { "• [#\($0.id)] \($0.text)" }.joined(separator: "\n")
            return "I located relevant entries in your offline notes, \(title):\n\(top)"
        }

        // 5. Sentiment & Tone Calibration via NaturalLanguage
        let sentiment = analyzeSentiment(userInput)
        if sentiment < -0.4 {
            return "I detect some frustration in your input, \(title). Let's break the problem down systematically — feel free to paste code for `/debug`, capture a note with `/note`, or run `/diag` to verify hardware stability."
        }

        // 6. Engineering / Offline Capability Guidance
        if lower.contains("help") || lower.contains("what can you do") || lower.contains("capabilities") {
            return """
            I am operating completely offline on your iPhone 15 Pro (iOS 18.6), \(title). Available subsystems include:
            • **Tactical Vision Sensor (`VISION` tab)**: Real-time camera optical motion tracking, Vision Face detection, object classification, and live OCR.
            • **51-Instrument Sensor Suite (`INSTRUMENTS` tab — 17 Core + 34 Expansion Plugins)**: LiDAR 3D scanning & `.ply`/`.xyz`/`.obj`/`.stl`/`.usdz` export, Manual Photonic Camera, Video Scopes, ProRAW & Colorimeter, Dual-Freq GNSS & 3D Globe, Celestial Sky Planetarium, Satellite Orbital Radar, UWB Precision Radar, BLE GATT & Beacon Simulator, Network/DNS/TLS/mDNS Diagnostics, Atomic SNTP Time, PMU Wattage, Acoustic 4096-pt FFT, Waterfall Spectrogram, Signal Generator, Room RT60, Ultrasonic Sonar, DTMF Modem, Taptic Resonance Lab, Vibration FFT, Vehicle G-G Timer, Variometer, Magnetic Anomaly Scope, Indoor PDR, Metal GPU/Neural Bench, USB-C I/O, Anomaly Watchdog, and Black-Box Telemetry Recorder.
            • **Projects & Chats (`PROJECTS` tab)**: Organize multi-thread conversations into dedicated projects with custom context and workspace folders.
            • **Files Workspace (`FILES` tab)**: Browse, create, edit, debug, import, and share files and recorded sensor logs in `Files ▸ On My iPhone ▸ J.A.R.V.I.S.`.
            • **Operations Hub (`OPS` tab)**: Live countdown timers, subsystem diagnostics, device vitals, and searchable command launcher.
            • **Biometric Security**: Hardware Face ID (`ALPHA-1` operator verification).
            • **Offline Voice**: On-device speech recognition with wake-word (`"Jarvis"`) and British vocal synthesis.
            """
        }

        // 7. Semantic Fallback (Offline conversational acknowledgment with persona)
        let intentHint = detectIntentTopic(lower)
        switch intentHint {
        case .coding:
            return "Understood, \(title). While I am running in zero-cloud offline mode without an external generative model attached, you can inspect or validate snippets directly via `/debug <code>` or store technical notes via `/note`."
        case .status:
            return "I recommend running `/briefing` or `/diag` for a complete real-time telemetry sweep of your iPhone 15 Pro, \(title)."
        case .vision:
            return "Tap the **SENSOR** tab above (or say *\"scan sector\"*) to engage the live camera optical motion tracker, Face ID reticle, and Vision object recognition, \(title)."
        case .general:
            return "Noted, \(title). Local LLM is currently in Standby — tap **LOAD LLM** at the top of the terminal (or in Dossier) to download/enable on-device AI, or use `/help` for offline tools."
        }
    }

    private func matchesGreeting(_ lower: String) -> Bool {
        let greetings = ["hello", "hi", "hey", "hey jarvis", "good morning", "good afternoon", "good evening", "yo", "status report"]
        return greetings.contains { lower == $0 || lower.hasPrefix($0 + " ") }
    }

    private func analyzeSentiment(_ text: String) -> Double {
        let tagger = NLTagger(tagSchemes: [.sentimentScore])
        tagger.string = text
        let (tag, _) = tagger.tag(at: text.startIndex, unit: .paragraph, scheme: .sentimentScore)
        return Double(tag?.rawValue ?? "0") ?? 0.0
    }

    private enum TopicHint {
        case coding, status, vision, general
    }

    private func detectIntentTopic(_ lower: String) -> TopicHint {
        if let emb = embedding {
            let anchors: [(TopicHint, String)] = [
                (.coding, "python swift code function bug compile error script"),
                (.status, "battery storage memory cpu status report device"),
                (.vision, "camera see look picture face motion object"),
            ]
            var best: (TopicHint, Double) = (.general, 0.95)
            for (hint, anchor) in anchors {
                let d = emb.distance(between: lower, and: anchor)
                if d < best.1 {
                    best = (hint, d)
                }
            }
            return best.0
        }
        return .general
    }
}
