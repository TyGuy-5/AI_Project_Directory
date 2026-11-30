import Foundation
import NaturalLanguage

struct DispatchedExecution: Sendable {
    let toolName: String
    let arguments: String
    let result: ToolResult
}

/// Evaluates natural language utterances offline using regex heuristics paired with
/// Apple NaturalLanguage semantic embeddings to autonomously invoke J.A.R.V.I.S. tools.
@MainActor
final class DirectiveDispatcher {
    private let registry: ToolRegistry
    private lazy var embedding: NLEmbedding? = NLEmbedding.sentenceEmbedding(for: .english)

    init(registry: ToolRegistry) {
        self.registry = registry
    }

    func analyzeAndDispatch(_ input: String) async -> [DispatchedExecution] {
        let trimmed = input.trimmingCharacters(in: .whitespacesAndNewlines)
        let lower = trimmed.lowercased()
        var results: [DispatchedExecution] = []

        func run(_ name: String, args: String = "") async {
            guard let tool = registry.get(name) else { return }
            let res = await tool.execute(args: args)
            results.append(DispatchedExecution(toolName: name, arguments: args, result: res))
        }

        // 1. Daily Briefing / Morning Protocol
        if containsAny(lower, ["daily briefing", "morning briefing", "morning protocol", "brief me", "give me a briefing", "daily report"]) {
            await run("briefing")
        }

        // 2. Diagnostics
        if containsAny(lower, ["run diagnostic", "run diagnostics", "diagnostics scan", "check subsystems", "system health"]) {
            await run("diag")
        }

        // 3. System Telemetry / Hardware Info
        if containsAny(lower, ["system data", "system info", "system status", "system telemetry", "battery", "thermal", "storage", "iphone status", "hardware"]) {
            await run("sysinfo")
        }

        // 4. Time / Date
        if containsAny(lower, ["what time is it", "current time", "what's the time", "what date is it", "today's date"]) {
            await run("time")
        }

        // 5. CoreMotion / Motion Tracking
        if containsAny(lower, ["motion tracking", "check motion", "motion scan", "accelerometer", "gyroscope", "detect motion"]) {
            await run("motion")
        }

        // 6. Biometric Face ID / Facial Recognition
        if containsAny(lower, ["facial recognition", "face id", "verify my face", "biometric scan", "authenticate me", "scan face"]) {
            await run("face", args: "verify")
        }

        // 7. Object Recognition & OCR
        if containsAny(lower, ["object recognition", "detect objects", "what objects", "scan sector", "identify objects"]) {
            await run("objects")
        }
        if containsAny(lower, ["read text", "scan text", "ocr"]) {
            await run("ocr")
        }

        // 8. Clipboard
        if containsAny(lower, ["what's on my clipboard", "read clipboard", "check clipboard", "pasteboard"]) {
            await run("clip")
        } else if let copyArg = extractAfter(lower: lower, original: trimmed, prefixes: ["copy to clipboard ", "put on clipboard "]) {
            await run("clip", args: copyArg)
        }

        // 9. Memory: Remember / Recall / Notes
        if let rem = extractAfter(lower: lower, original: trimmed, prefixes: ["remember that ", "remember "]) {
            await run("remember", args: rem)
        } else if containsAny(lower, ["what do you remember", "recall everything", "list facts"]) {
            await run("recall")
        }

        if let noteText = extractAfter(lower: lower, original: trimmed, prefixes: ["take a note ", "add note ", "make a note "]) {
            await run("note", args: noteText)
        } else if containsAny(lower, ["list notes", "show notes", "my notes", "check notes"]) {
            await run("notes")
        }

        // 10. Timers
        if let timerMatch = firstRegexMatch(in: lower, pattern: #"(?:set\s+(?:a\s+)?)?timer\s+(?:for\s+)?(\d+\s*(?:s|sec|seconds|m|min|minutes|h|hr|hours)?)(?:\s+(?:for|to|called)?\s*(.+))?"#) {
            let dur = timerMatch[1]
                .replacingOccurrences(of: "seconds", with: "s")
                .replacingOccurrences(of: "sec", with: "s")
                .replacingOccurrences(of: "minutes", with: "m")
                .replacingOccurrences(of: "min", with: "m")
                .replacingOccurrences(of: "hours", with: "h")
                .replacingOccurrences(of: "hr", with: "h")
                .replacingOccurrences(of: " ", with: "")
            let label = timerMatch.count > 2 && !timerMatch[2].isEmpty ? timerMatch[2] : "Scheduled Alert"
            await run("timer", args: "\(dur) \(label)")
        }

        // 11. Calculator
        if let calcExpr = extractAfter(lower: lower, original: trimmed, prefixes: ["calculate ", "compute ", "what is ", "evaluate "]) {
            if calcExpr.rangeOfCharacter(from: .decimalDigits) != nil &&
               calcExpr.rangeOfCharacter(from: CharacterSet(charactersIn: "+-*/^()%")) != nil {
                await run("calc", args: calcExpr)
            }
        }

        // 12. File operations (natural language)
        if let pathArg = extractAfter(lower: lower, original: trimmed, prefixes: ["list files in ", "list directory "]) {
            await run("ls", args: pathArg)
        } else if containsAny(lower, ["list files", "show workspace files", "my files"]) {
            await run("ls")
        }

        // 13. Semantic fallback via Apple NaturalLanguage when no explicit rule matched
        if results.isEmpty, let emb = embedding {
            let semanticIntents: [(tool: String, anchor: String)] = [
                ("briefing", "give me my morning status report weather battery schedule"),
                ("diag", "run a full health diagnostic check on all device subsystems"),
                ("sysinfo", "show iphone hardware memory cpu thermal battery storage"),
                ("motion", "check accelerometer gyroscope physical movement telemetry"),
                ("face", "authenticate biometric operator identity face recognition"),
                ("objects", "identify objects in camera view vision scan"),
            ]
            var bestTool: String?
            var bestDist = Double.greatestFiniteMagnitude
            for candidate in semanticIntents {
                let d = emb.distance(between: lower, and: candidate.anchor)
                if d < bestDist {
                    bestDist = d
                    bestTool = candidate.tool
                }
            }
            if let tool = bestTool, bestDist < 0.72 {
                await run(tool)
            }
        }

        return results
    }

    private func containsAny(_ text: String, _ phrases: [String]) -> Bool {
        phrases.contains { text.contains($0) }
    }

    private func extractAfter(lower: String, original: String, prefixes: [String]) -> String? {
        for p in prefixes {
            if let range = lower.range(of: p) {
                let offset = lower.distance(from: lower.startIndex, to: range.upperBound)
                let startIdx = original.index(original.startIndex, offsetBy: offset)
                let tail = String(original[startIdx...]).trimmingCharacters(in: .whitespacesAndNewlines)
                if !tail.isEmpty { return tail }
            }
        }
        return nil
    }

    private func firstRegexMatch(in text: String, pattern: String) -> [String]? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive]) else {
            return nil
        }
        let nsRange = NSRange(text.startIndex..<text.endIndex, in: text)
        guard let match = regex.firstMatch(in: text, options: [], range: nsRange) else {
            return nil
        }
        var groups: [String] = []
        for i in 0..<match.numberOfRanges {
            let r = match.range(at: i)
            if r.location != NSNotFound, let swiftRange = Range(r, in: text) {
                groups.append(String(text[swiftRange]))
            } else {
                groups.append("")
            }
        }
        return groups
    }
}
