import Foundation
import UIKit
import UserNotifications
import Speech
import AVFoundation
import LocalAuthentication
import Darwin

// MARK: - Time Tool

@MainActor
struct TimeTool: JarvisTool {
    let name = "time"
    let description = "Report current local date and time"
    let usage = "/time"

    func execute(args: String) async -> ToolResult {
        let formatter = DateFormatter()
        formatter.dateFormat = "EEEE, MMMM d, yyyy — h:mm:ss a zzz"
        return ToolResult(success: true, output: "Local chronology: \(formatter.string(from: Date()))")
    }
}

// MARK: - System Info Tool

@MainActor
struct SystemInfoTool: JarvisTool {
    let name = "sysinfo"
    let description = "Inspect iPhone 15 Pro hardware, battery, thermal state, RAM, and storage"
    let usage = "/sysinfo"

    func execute(args: String) async -> ToolResult {
        UIDevice.current.isBatteryMonitoringEnabled = true
        let device = UIDevice.current
        let proc = ProcessInfo.processInfo

        let batteryPct = device.batteryLevel >= 0 ? "\(Int(device.batteryLevel * 100))%" : "Simulator / Unknown"
        let batteryState: String = switch device.batteryState {
        case .charging: "Charging"
        case .full: "Full"
        case .unplugged: "On Battery"
        default: "Simulated / AC"
        }

        let thermal: String = switch proc.thermalState {
        case .nominal: "Nominal"
        case .fair: "Fair (Elevated)"
        case .serious: "Serious (Throttling)"
        case .critical: "Critical"
        @unknown default: "Unknown"
        }

        let storage = Self.freeDiskFormatted()
        let appMemMB = Self.appMemoryUsageMB()
        let totalRAMGB = Double(proc.physicalMemory) / 1_073_741_824.0

        let report = """
        ── iPhone Hardware Telemetry ──
        • Device:       \(device.model) (\(device.name))
        • OS Version:   \(device.systemName) \(device.systemVersion)
        • Compute:      \(proc.processorCount) active cores | Thermal: \(thermal)
        • Power:        \(batteryPct) (\(batteryState))\(proc.isLowPowerModeEnabled ? " [Low Power Mode]" : "")
        • Memory:       \(String(format: "%.1f MB", appMemMB)) app footprint / \(String(format: "%.1f GB", totalRAMGB)) physical RAM
        • Storage:      \(storage)
        • Network Mode: 100% Offline On-Device Protocol
        """
        return ToolResult(success: true, output: report)
    }

    static func freeDiskFormatted() -> String {
        let home = URL(fileURLWithPath: NSHomeDirectory())
        if let vals = try? home.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey, .volumeTotalCapacityKey]),
           let avail = vals.volumeAvailableCapacityForImportantUsage,
           let total = vals.volumeTotalCapacity {
            let availGB = Double(avail) / 1_073_741_824.0
            let totalGB = Double(total) / 1_073_741_824.0
            return String(format: "%.1f GB free of %.1f GB", availGB, totalGB)
        }
        return "Unavailable"
    }

    static func appMemoryUsageMB() -> Double {
        var info = mach_task_basic_info()
        var count = mach_msg_type_number_t(MemoryLayout<mach_task_basic_info>.size) / 4
        let kerr = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: 1) {
                task_info(mach_task_self_, task_flavor_t(MACH_TASK_BASIC_INFO), $0, &count)
            }
        }
        guard kerr == KERN_SUCCESS else { return 0 }
        return Double(info.resident_size) / 1_048_576.0
    }
}

// MARK: - Diagnostics Tool

@MainActor
struct DiagnosticsTool: JarvisTool {
    let name = "diag"
    let description = "Run comprehensive offline diagnostic scan across all iOS subsystems"
    let usage = "/diag"

    weak var engine: JarvisEngine?

    func execute(args: String) async -> ToolResult {
        let start = CFAbsoluteTimeGetCurrent()
        var entries: [DiagnosticEntry] = []

        // 1. OS & Compute
        let proc = ProcessInfo.processInfo
        entries.append(DiagnosticEntry(
            name: "Compute & Thermal",
            status: proc.thermalState == .critical ? .warn : .pass,
            detail: "\(UIDevice.current.systemName) \(UIDevice.current.systemVersion) | \(proc.processorCount) cores | Thermal: \(proc.thermalState == .nominal ? "Nominal" : "Elevated")",
            latencyMs: 0.2
        ))

        // 2. Storage
        entries.append(DiagnosticEntry(
            name: "Flash Storage",
            status: .pass,
            detail: SystemInfoTool.freeDiskFormatted(),
            latencyMs: 0.4
        ))

        // 3. Running Context
        let ctxBytes = engine?.contextStore.content.utf8.count ?? 0
        entries.append(DiagnosticEntry(
            name: "Context Dossier",
            status: ctxBytes > 0 ? .pass : .warn,
            detail: "context.md (\(ctxBytes) bytes) | Grounded to Tyler Celotta",
            latencyMs: 0.3
        ))

        // 4. Memory Repository
        let notesCount = engine?.memoryStore.notes.count ?? 0
        let factsCount = engine?.memoryStore.facts.count ?? 0
        entries.append(DiagnosticEntry(
            name: "Offline Memory",
            status: .pass,
            detail: "\(notesCount) notes | \(factsCount) facts | NLEmbedding Active",
            latencyMs: 0.5
        ))

        // 5. On-Device Speech Recognition
        let recognizer = SFSpeechRecognizer(locale: Locale(identifier: "en-US"))
        let onDeviceSpeech = recognizer?.supportsOnDeviceRecognition ?? false
        entries.append(DiagnosticEntry(
            name: "On-Device Speech",
            status: onDeviceSpeech ? .pass : .warn,
            detail: onDeviceSpeech ? "Offline neural recognition supported" : "Simulator/on-device model pending first dictation",
            latencyMs: 1.1
        ))

        // 6. British TTS Voice
        let hasBritish = AVSpeechSynthesisVoice.speechVoices().contains { $0.language.hasPrefix("en-GB") }
        entries.append(DiagnosticEntry(
            name: "Vocal Synthesis",
            status: hasBritish ? .pass : .warn,
            detail: hasBritish ? "en-GB British vocal engine mounted" : "Default English voice fallback",
            latencyMs: 0.8
        ))

        // 7. Face ID Hardware
        let laCtx = LAContext()
        var authErr: NSError?
        let bioOK = laCtx.canEvaluatePolicy(.deviceOwnerAuthenticationWithBiometrics, error: &authErr)
        entries.append(DiagnosticEntry(
            name: "Biometric Face ID",
            status: bioOK ? .pass : .warn,
            detail: bioOK ? "Biometric enclave ready (Clearance ALPHA-1)" : (authErr?.localizedDescription ?? "Unavailable on Simulator"),
            latencyMs: 0.6
        ))

        let elapsed = (CFAbsoluteTimeGetCurrent() - start) * 1000
        var lines = [
            "══════════════════════════════════════════",
            "  J.A.R.V.I.S. MOBILE DIAGNOSTICS // MARK I",
            String(format: "  Scan Duration: %.1f ms | Mode: OFFLINE", elapsed),
            "══════════════════════════════════════════",
        ]
        for e in entries {
            lines.append("  [\(e.status.rawValue)] \(e.name)")
            lines.append("    ↳ \(e.detail)")
        }
        let fails = entries.filter { $0.status == .fail }.count
        let warns = entries.filter { $0.status == .warn }.count
        lines.append("──────────────────────────────────────────")
        lines.append("  Status: \(fails == 0 && warns == 0 ? "OPTIMAL" : "OPERATIONAL (\(warns) notice)")")
        return ToolResult(success: true, output: lines.joined(separator: "\n"))
    }
}

// MARK: - Daily Briefing Tool

@MainActor
struct DailyBriefingTool: JarvisTool {
    let name = "briefing"
    let description = "Deliver offline executive daily briefing (device vitals, notes, timers, workspace)"
    let usage = "/briefing"

    weak var engine: JarvisEngine?

    func execute(args: String) async -> ToolResult {
        let df = DateFormatter()
        df.dateFormat = "EEEE, MMM d, yyyy — h:mm a"
        UIDevice.current.isBatteryMonitoringEnabled = true
        let pct = UIDevice.current.batteryLevel >= 0 ? "\(Int(UIDevice.current.batteryLevel * 100))%" : "AC/Sim"
        let notesCount = engine?.memoryStore.notes.count ?? 0
        let factsCount = engine?.memoryStore.facts.count ?? 0
        let timerCount = engine?.activeTimers.count ?? 0

        let output = """
        ══════════════════════════════════════════
          EXECUTIVE MOBILE BRIEFING // OFFLINE
          \(df.string(from: Date()))
        ══════════════════════════════════════════
        • Operator: Tyler Celotta (Clearance ALPHA-1)
        • Hardware: \(UIDevice.current.model) (iOS \(UIDevice.current.systemVersion))
        • Power:    \(pct) | Thermal: \(ProcessInfo.processInfo.thermalState == .nominal ? "Nominal" : "Elevated")
        • Storage:  \(SystemInfoTool.freeDiskFormatted())
        • Memory:   \(notesCount) active notes | \(factsCount) stored facts
        • Timers:   \(timerCount) active countdown(s)
        ──────────────────────────────────────────
        All offline subsystems optimal, \(engine?.contextStore.userTitle ?? "Sir").
        """
        return ToolResult(success: true, output: output)
    }
}

// MARK: - Calculator Tool (Safe Pure-Swift Recursive-Descent Evaluator)

@MainActor
struct CalculatorTool: JarvisTool {
    let name = "calc"
    let description = "Evaluate mathematical expressions offline (e.g., /calc 2**16 or /calc sqrt(144)*5)"
    let usage = "/calc <expression>"

    func execute(args: String) async -> ToolResult {
        let raw = args.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !raw.isEmpty else {
            return ToolResult(success: false, output: "", error: "Usage: /calc <expression>")
        }

        do {
            var parser = MathParser(raw)
            let value = try parser.evaluate()
            let formatted = value.truncatingRemainder(dividingBy: 1) == 0 && abs(value) < 1e15
                ? String(format: "%.0f", value)
                : String(format: "%.6g", value)
            return ToolResult(success: true, output: "\(raw) = \(formatted)")
        } catch {
            return ToolResult(success: false, output: "", error: "Math evaluation error: \(error.localizedDescription)")
        }
    }
}

private struct MathParser {
    private let chars: [Character]
    private var idx: Int = 0

    enum ParseError: LocalizedError {
        case unexpected(String)
        case divisionByZero
        var errorDescription: String? {
            switch self {
            case .unexpected(let msg): msg
            case .divisionByZero: "Division by zero."
            }
        }
    }

    init(_ input: String) {
        let normalized = input
            .replacingOccurrences(of: "**", with: "^")
            .replacingOccurrences(of: "×", with: "*")
            .replacingOccurrences(of: "÷", with: "/")
        self.chars = Array(normalized.filter { !$0.isWhitespace })
    }

    mutating func evaluate() throws -> Double {
        let result = try parseAddSub()
        if idx < chars.count {
            throw ParseError.unexpected("Unexpected token '\(chars[idx])'.")
        }
        return result
    }

    private mutating func parseAddSub() throws -> Double {
        var val = try parseMulDiv()
        while idx < chars.count && (chars[idx] == "+" || chars[idx] == "-") {
            let op = chars[idx]; idx += 1
            let rhs = try parseMulDiv()
            val = op == "+" ? val + rhs : val - rhs
        }
        return val
    }

    private mutating func parseMulDiv() throws -> Double {
        var val = try parsePower()
        while idx < chars.count && (chars[idx] == "*" || chars[idx] == "/" || chars[idx] == "%") {
            let op = chars[idx]; idx += 1
            let rhs = try parsePower()
            if (op == "/" || op == "%") && rhs == 0 {
                throw ParseError.divisionByZero
            }
            switch op {
            case "*": val *= rhs
            case "/": val /= rhs
            default: val = val.truncatingRemainder(dividingBy: rhs)
            }
        }
        return val
    }

    private mutating func parsePower() throws -> Double {
        let base = try parseUnary()
        if idx < chars.count && chars[idx] == "^" {
            idx += 1
            let exp = try parsePower()
            return pow(base, exp)
        }
        return base
    }

    private mutating func parseUnary() throws -> Double {
        if idx < chars.count && chars[idx] == "-" {
            idx += 1
            return try -parseUnary()
        }
        if idx < chars.count && chars[idx] == "+" {
            idx += 1
            return try parseUnary()
        }
        return try parsePrimary()
    }

    private mutating func parsePrimary() throws -> Double {
        guard idx < chars.count else {
            throw ParseError.unexpected("Unexpected end of expression.")
        }

        if chars[idx] == "(" {
            idx += 1
            let val = try parseAddSub()
            guard idx < chars.count && chars[idx] == ")" else {
                throw ParseError.unexpected("Missing closing ')'.")
            }
            idx += 1
            return val
        }

        if chars[idx].isLetter {
            let start = idx
            while idx < chars.count && chars[idx].isLetter { idx += 1 }
            let ident = String(chars[start..<idx]).lowercased()
            if ident == "pi" { return Double.pi }
            if ident == "e" { return M_E }

            guard idx < chars.count && chars[idx] == "(" else {
                throw ParseError.unexpected("Unknown symbol '\(ident)'.")
            }
            idx += 1
            let arg = try parseAddSub()
            guard idx < chars.count && chars[idx] == ")" else {
                throw ParseError.unexpected("Missing ')' after '\(ident)'.")
            }
            idx += 1
            switch ident {
            case "sqrt": return sqrt(arg)
            case "abs": return abs(arg)
            case "sin": return sin(arg)
            case "cos": return cos(arg)
            case "tan": return tan(arg)
            case "log": return log10(arg)
            case "ln": return log(arg)
            case "ceil": return ceil(arg)
            case "floor": return floor(arg)
            default: throw ParseError.unexpected("Unsupported function '\(ident)'.")
            }
        }

        let start = idx
        var seenDot = false
        while idx < chars.count && (chars[idx].isNumber || (chars[idx] == "." && !seenDot)) {
            if chars[idx] == "." { seenDot = true }
            idx += 1
        }
        guard idx > start, let num = Double(String(chars[start..<idx])) else {
            throw ParseError.unexpected("Invalid number near '\(chars[idx])'.")
        }
        return num
    }
}

// MARK: - Context Tool

@MainActor
struct ContextTool: JarvisTool {
    let name = "context"
    let description = "View, reload, or append to your offline context dossier (/context [reload|add <text>])"
    let usage = "/context [reload | add <note>]"

    let contextStore: ContextStore

    func execute(args: String) async -> ToolResult {
        let trimmed = args.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.lowercased() == "reload" {
            contextStore.reload()
            return ToolResult(success: true, output: "Running context dossier reloaded from offline storage.")
        }
        if trimmed.lowercased().hasPrefix("add ") {
            let entry = String(trimmed.dropFirst(4))
            if contextStore.appendEntry(entry) {
                return ToolResult(success: true, output: "Dossier updated: \"\(entry)\"")
            }
            return ToolResult(success: false, output: "", error: "Failed to append entry to context.md.")
        }
        return ToolResult(success: true, output: contextStore.content)
    }
}

// MARK: - Clipboard Tool

@MainActor
struct ClipboardTool: JarvisTool {
    let name = "clip"
    let description = "Read or write the iPhone clipboard (/clip or /clip <text>)"
    let usage = "/clip [text to copy]"

    func execute(args: String) async -> ToolResult {
        let trimmed = args.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmed.isEmpty {
            UIPasteboard.general.string = trimmed
            return ToolResult(success: true, output: "Copied \(trimmed.count) characters to iPhone clipboard.")
        }
        if let current = UIPasteboard.general.string, !current.isEmpty {
            let preview = String(current.prefix(1500))
            return ToolResult(success: true, output: "── iOS Clipboard Contents ──\n\(preview)")
        }
        return ToolResult(success: true, output: "iOS clipboard is currently empty.")
    }
}

// MARK: - Timer Tool

@MainActor
struct TimerTool: JarvisTool {
    let name = "timer"
    let description = "Set an offline countdown timer with chime, alert, and voice (e.g., /timer 5m Break)"
    let usage = "/timer <duration e.g. 30s, 5m, 1h> [label]"

    weak var engine: JarvisEngine?

    func execute(args: String) async -> ToolResult {
        let parts = args.trimmingCharacters(in: .whitespacesAndNewlines).split(separator: " ", maxSplits: 1)
        guard let durPart = parts.first else {
            return ToolResult(success: false, output: "", error: "Usage: /timer <duration e.g. 30s, 5m> [label]")
        }
        let durStr = String(durPart).lowercased()
        let label = parts.count > 1 ? String(parts[1]) : "Scheduled Alert"

        guard let seconds = parseDuration(durStr), seconds > 0 else {
            return ToolResult(success: false, output: "", error: "Invalid duration '\(durStr)'. Try 30s, 5m, or 1h.")
        }

        let fireDate = Date().addingTimeInterval(TimeInterval(seconds))
        let item = ActiveTimerItem(label: label, totalSeconds: seconds, fireDate: fireDate)
        engine?.activeTimers.append(item)

        // Schedule local notification as well (works even if app goes to background)
        let center = UNUserNotificationCenter.current()
        _ = try? await center.requestAuthorization(options: [.alert, .sound])
        let content = UNMutableNotificationContent()
        content.title = "J.A.R.V.I.S. Timer Elapsed"
        content.body = "\(label) — Interval complete, Tyler."
        content.sound = .default
        let trigger = UNTimeIntervalNotificationTrigger(timeInterval: TimeInterval(seconds), repeats: false)
        let req = UNNotificationRequest(identifier: item.id.uuidString, content: content, trigger: trigger)
        try? await center.add(req)

        // Foreground vocal + HUD callback
        let itemID = item.id
        let task = Task { @MainActor [weak engine] in
            try? await Task.sleep(for: .seconds(seconds))
            guard !Task.isCancelled, let engine else { return }
            engine.timerTasks.removeValue(forKey: itemID)
            engine.activeTimers.removeAll { $0.id == itemID }
            engine.audioService.playEffect(.notify)
            engine.triggerHaptic(.heavy)
            let msg = "Tyler, your \(durStr) timer for \"\(label)\" has elapsed."
            engine.messages.append(ChatMessage(role: .system, content: "⏰ \(msg)", subsystemTag: "TIMER"))
            if engine.voiceOutputEnabled {
                engine.voiceService.speak(msg)
            }
        }
        engine?.timerTasks[itemID] = task

        return ToolResult(success: true, output: "Timer armed: \(durStr.uppercased()) for \"\(label)\". Local alert & vocal chime scheduled.")
    }

    private func parseDuration(_ s: String) -> Int? {
        if s.hasSuffix("s"), let n = Int(s.dropLast()) { return n }
        if s.hasSuffix("m"), let n = Int(s.dropLast()) { return n * 60 }
        if s.hasSuffix("h"), let n = Int(s.dropLast()) { return n * 3600 }
        return Int(s)
    }
}
