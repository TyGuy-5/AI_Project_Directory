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

        // 13. Full Sensor Suite Natural Language Directives
        if containsAny(lower, [
            "check on my sensors", "check my sensors", "sensor status",
            "all sensors", "my sensors", "check sensors", "read sensors"
        ]) {
            await run("sensors")
        }
        if containsAny(lower, ["atomic time", "atomic clock", "solar position", "sun position", "moon phase", "lunar phase", "ephemeris"]) {
            await run("atomic")
        }
        if containsAny(lower, ["wattage", "pmu", "power draw", "battery watts", "charging power"]) {
            await run("power")
        }
        if containsAny(lower, ["weather", "ambient temp", "outside temp", "air temperature", "humidity", "dew point"]) {
            await run("weather")
        }
        if containsAny(lower, ["gps", "gnss", "coordinates", "my location", "where am i", "compass heading", "altitude"]) {
            await run("gps")
        }
        if containsAny(lower, ["satellite", "orbital radar", "leo relay", "starlink", "globalstar"]) {
            await run("sat")
        }
        if containsAny(lower, ["spirit level", "bubble level", "inclinometer", "is it level"]) {
            await run("level")
        } else if containsAny(lower, ["calibrate level", "zero level"]) {
            await run("level", args: "zero")
        }
        if containsAny(lower, ["barometer", "barometric", "air pressure", "magnetometer", "emf", "magnetic field", "pedometer", "step count"]) {
            await run("baro")
        }
        if containsAny(lower, ["airpods", "headphone imu", "head tracking"]) {
            await run("airpods")
        }
        if containsAny(lower, ["sound level", "decibels", "spl", "fft", "audio spectrum", "tuner", "pitch", "frequency"]) {
            await run("audio")
        }
        if containsAny(lower, ["taptic", "resonance sweep", "haptic sweep", "vibrate"]) {
            await run("taptic", args: lower.contains("sweep") ? "sweep" : (lower.contains("sos") ? "sos" : "pulse"))
        }
        if containsAny(lower, ["speed test", "internet speed", "bandwidth", "latency test"]) {
            await run("net", args: "speedtest")
        } else if containsAny(lower, ["cpu load", "promotion", "refresh rate", "ip address", "network status"]) {
            await run("net")
        }
        if containsAny(lower, ["bluetooth", "ble scan", "nearby devices", "rssi"]) {
            await run("ble")
        }
        if containsAny(lower, ["lan radar", "bonjour", "local network", "mdns", "matter devices"]) {
            await run("lan")
        }
        if containsAny(lower, ["local radio", "radio stations", "fm radio", "broadcast"]) {
            await run("radio")
        }
        if containsAny(lower, ["turn off flashlight", "flashlight off", "torch off", "light off"]) {
            await run("torch", args: "off")
        } else if containsAny(lower, ["morse code", "transmit morse"]) {
            let msg = extractAfter(lower: lower, original: trimmed, prefixes: ["morse code ", "transmit morse "]) ?? "SOS"
            await run("torch", args: "morse \(msg)")
        } else if containsAny(lower, ["strobe", "strobe light"]) {
            await run("torch", args: "strobe 8")
        } else if containsAny(lower, ["flashlight", "turn on torch", "torch on", "led torch"]) {
            await run("torch", args: "on")
        }
        if containsAny(lower, ["lidar", "depth scan", "distance", "lux", "light meter", "kelvin", "ev100"]) {
            await run("lidar", args: lower.contains("lux") || lower.contains("light meter") ? "lux" : "start")
        }
        if containsAny(lower, ["scan nfc", "read nfc", "rfid", "nfc tag"]) {
            await run("nfc")
        }
        if containsAny(lower, ["sensor snapshot", "black box snapshot", "capture telemetry"]) {
            await run("snapshot")
        }
        if containsAny(lower, ["list instruments", "all instruments", "sensor plugins", "sensor suite", "show instruments"]) {
            await run("instruments")
        }
        if containsAny(lower, ["metal benchmark", "gpu benchmark", "neural bench", "gflops"]) {
            await run("plugin", args: "metal start")
        }
        if containsAny(lower, ["usb drive", "external drive", "external display", "displayport", "usb io"]) {
            await run("plugin", args: "usb")
        }
        if containsAny(lower, ["anomaly watchdog", "arm watchdog", "anomaly logger"]) {
            await run("plugin", args: lower.contains("stop") || lower.contains("disarm") ? "anomaly stop" : "anomaly start")
        }
        if containsAny(lower, ["uwb radar", "ultra wideband", "uwb distance"]) {
            await run("plugin", args: lower.contains("stop") ? "uwb stop" : "uwb start")
        }
        if containsAny(lower, ["dns probe", "tls cert", "network probe", "subnet sweep"]) {
            await run("plugin", args: "netdiag start")
        }
        if containsAny(lower, ["magnetic anomaly", "stud finder", "metal detector"]) {
            await run("plugin", args: lower.contains("stop") ? "magnetic stop" : "magnetic start")
        }
        if containsAny(lower, ["variometer", "qnh altimeter", "climb rate"]) {
            await run("plugin", args: lower.contains("stop") ? "vario stop" : "vario start")
        }
        if containsAny(lower, ["dead reckoning", "indoor pdr", "indoor path"]) {
            await run("plugin", args: lower.contains("stop") ? "pdr stop" : "pdr start")
        }

        // 13b. Vorssaint Utility Suite Directives
        if containsAny(lower, ["clipboard history", "recent clips", "pinned clips"]) {
            await run("cliphist", args: "list")
        } else if containsAny(lower, ["save clipboard", "pin clipboard"]) {
            await run("cliphist", args: "save")
        }
        if containsAny(lower, ["clean url", "strip tracking", "clean link"]) {
            await run("cleanurl")
        }
        if containsAny(lower, ["keep awake", "keep screen awake", "prevent sleep"]) {
            await run("awake", args: "on")
        } else if containsAny(lower, ["allow sleep", "stop keeping awake"]) {
            await run("awake", args: "off")
        }
        if containsAny(lower, ["system alerts", "hardware alerts", "check alerts"]) {
            await run("alerts")
        }
        if containsAny(lower, ["vorssaint", "utility suite"]) {
            await run("vorssaint")
        }

        // 13c. Routines, Skills, Safety Audit & Companion Link
        if let routineTarget = extractAfter(lower: lower, original: trimmed, prefixes: ["run routine ", "execute routine "]) {
            await run("routine", args: "run \(routineTarget)")
        } else if let toggleTarget = extractAfter(lower: lower, original: trimmed, prefixes: ["toggle routine "]) {
            await run("routine", args: "toggle \(toggleTarget)")
        } else if containsAny(lower, ["list routines", "show routines", "my routines", "scheduled routines"]) {
            await run("routine", args: "list")
        }

        if let skillTarget = extractAfter(lower: lower, original: trimmed, prefixes: ["run skill ", "use skill "]) {
            await run("skill", args: "run \(skillTarget)")
        } else if let showSkill = extractAfter(lower: lower, original: trimmed, prefixes: ["show skill ", "inspect skill "]) {
            await run("skill", args: "show \(showSkill)")
        } else if containsAny(lower, ["list skills", "show skills", "available skills", "skill catalog"]) {
            await run("skill", args: "list")
        }

        if containsAny(lower, ["safety audit", "audit log", "security log"]) {
            await run("audit")
        }
        if containsAny(lower, ["companion status", "mac companion", "companion link"]) {
            await run("companion", args: "status")
        }

        // 14. Semantic fallback via Apple NaturalLanguage when no explicit rule matched
        if results.isEmpty, let emb = embedding {
            let semanticIntents: [(tool: String, anchor: String)] = [
                ("briefing", "give me my morning status report weather battery schedule"),
                ("diag", "run a full health diagnostic check on all device subsystems"),
                ("sysinfo", "show iphone hardware memory cpu thermal battery storage"),
                ("motion", "check accelerometer gyroscope physical movement telemetry"),
                ("face", "authenticate biometric operator identity face recognition"),
                ("objects", "identify objects in camera view vision scan"),
                ("gps", "current gps latitude longitude coordinates altitude compass"),
                ("weather", "local ambient air temperature weather humidity pressure"),
                ("power", "battery wattage pmu power draw charging rate"),
                ("lidar", "lidar depth distance light meter lux kelvin"),
                ("audio", "microphone sound decibels frequency spectrum fft"),
                ("net", "cpu load ram promotion refresh rate network ip"),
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
            if let tool = bestTool, bestDist < 0.35 {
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
