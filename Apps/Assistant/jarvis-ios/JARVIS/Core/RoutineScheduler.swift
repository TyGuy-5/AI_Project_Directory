import Foundation
import Observation

// MARK: - Routine Models

enum RoutineKind: String, Codable, CaseIterable, Sendable {
    case interval
    case daily
    case once

    var displayLabel: String {
        switch self {
        case .interval: return "INTERVAL"
        case .daily: return "DAILY"
        case .once: return "ONE-SHOT"
        }
    }
}

struct RoutineItem: Identifiable, Codable, Equatable, Sendable {
    let id: UUID
    var slug: String
    var name: String
    var kind: RoutineKind
    var scheduleSpec: String
    var intervalSeconds: Int?
    var command: String
    var isEnabled: Bool
    let createdAt: Date
    var lastRunAt: Date?
    var nextRunAt: Date?
    var lastResult: String?

    init(
        id: UUID = UUID(),
        slug: String? = nil,
        name: String,
        kind: RoutineKind,
        scheduleSpec: String,
        intervalSeconds: Int? = nil,
        command: String,
        isEnabled: Bool = true,
        createdAt: Date = Date(),
        lastRunAt: Date? = nil,
        nextRunAt: Date? = nil,
        lastResult: String? = nil
    ) {
        self.id = id
        self.slug = slug ?? Self.makeSlug(from: name)
        self.name = name
        self.kind = kind
        self.scheduleSpec = scheduleSpec
        self.intervalSeconds = intervalSeconds
        self.command = command
        self.isEnabled = isEnabled
        self.createdAt = createdAt
        self.lastRunAt = lastRunAt
        self.nextRunAt = nextRunAt
        self.lastResult = lastResult
    }

    static func makeSlug(from name: String) -> String {
        let lower = name.lowercased()
        let allowed = lower.map { ch -> Character in
            if ch.isLetter || ch.isNumber { return ch }
            return "-"
        }
        let collapsed = String(allowed)
            .split(separator: "-", omittingEmptySubsequences: true)
            .joined(separator: "-")
        return collapsed.isEmpty ? "routine" : collapsed
    }
}

// MARK: - RoutineScheduler

/// Offline recurring (`interval` / `daily`) and one-shot routine scheduler
/// persisted to `Documents/JARVIS/routines.json`.
@MainActor
@Observable
final class RoutineScheduler {
    let routinesURL: URL
    private(set) var routines: [RoutineItem] = []

    @ObservationIgnored
    var onExecuteRoutine: (@MainActor (RoutineItem) async -> String)?

    @ObservationIgnored
    private var monitorTask: Task<Void, Never>?

    init(workspaceRoot: URL) {
        self.routinesURL = workspaceRoot.appendingPathComponent("routines.json")
        loadOrSeedDefaults()
    }

    func startMonitoring() {
        monitorTask?.cancel()
        monitorTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                guard let self else { return }
                await self.checkDueRoutines()
                try? await Task.sleep(for: .seconds(15))
            }
        }
    }

    func stopMonitoring() {
        monitorTask?.cancel()
        monitorTask = nil
    }

    // MARK: - Persistence & Defaults

    private func loadOrSeedDefaults() {
        let fm = FileManager.default
        if fm.fileExists(atPath: routinesURL.path),
           let data = try? Data(contentsOf: routinesURL) {
            let decoder = JSONDecoder()
            decoder.dateDecodingStrategy = .iso8601
            if let decoded = try? decoder.decode([RoutineItem].self, from: data) {
                self.routines = decoded
                return
            }
        }

        let now = Date()
        let defaults: [RoutineItem] = [
            RoutineItem(
                slug: "morning-protocol",
                name: "Morning Protocol",
                kind: .daily,
                scheduleSpec: "08:00",
                command: "/briefing",
                isEnabled: true,
                nextRunAt: computeNextRun(kind: .daily, spec: "08:00", intervalSeconds: nil, from: now)
            ),
            RoutineItem(
                slug: "sensor-sweep",
                name: "Sensor Sweep",
                kind: .interval,
                scheduleSpec: "60m",
                intervalSeconds: 3600,
                command: "/diag",
                isEnabled: false,
                nextRunAt: nil
            ),
            RoutineItem(
                slug: "study-timer",
                name: "Study Timer",
                kind: .once,
                scheduleSpec: "25m",
                intervalSeconds: 1500,
                command: "/timer 25m Study Session",
                isEnabled: false,
                nextRunAt: nil
            )
        ]
        self.routines = defaults
        saveRoutines()
    }

    private func saveRoutines() {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        if let data = try? encoder.encode(routines) {
            try? data.write(to: routinesURL, options: .atomic)
        }
    }

    // MARK: - CRUD & Scheduling

    @discardableResult
    func addRoutine(
        name: String,
        kind: RoutineKind,
        scheduleSpec: String,
        command: String,
        enabled: Bool = true
    ) -> Result<RoutineItem, NSError> {
        let cleanName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanSpec = scheduleSpec.trimmingCharacters(in: .whitespacesAndNewlines)
        let cleanCmd = command.trimmingCharacters(in: .whitespacesAndNewlines)

        guard !cleanName.isEmpty else {
            return .failure(NSError(domain: "RoutineScheduler", code: 1, userInfo: [NSLocalizedDescriptionKey: "Routine name is required."]))
        }
        guard !cleanCmd.isEmpty else {
            return .failure(NSError(domain: "RoutineScheduler", code: 2, userInfo: [NSLocalizedDescriptionKey: "Routine command or prompt is required."]))
        }

        var intervalSecs: Int?
        switch kind {
        case .interval:
            guard let secs = Self.parseDurationSeconds(cleanSpec), secs >= 10 else {
                return .failure(NSError(domain: "RoutineScheduler", code: 3, userInfo: [NSLocalizedDescriptionKey: "Interval must be at least 10s (e.g. 30s, 15m, 1h)."]))
            }
            intervalSecs = secs
        case .daily:
            guard Self.parseDailyTime(cleanSpec) != nil else {
                return .failure(NSError(domain: "RoutineScheduler", code: 4, userInfo: [NSLocalizedDescriptionKey: "Daily time must use 24-hour HH:mm format (e.g. 08:00, 19:30)."]))
            }
        case .once:
            if let secs = Self.parseDurationSeconds(cleanSpec), secs >= 5 {
                intervalSecs = secs
            } else if Self.parseISO8601(cleanSpec) == nil {
                return .failure(NSError(domain: "RoutineScheduler", code: 5, userInfo: [NSLocalizedDescriptionKey: "One-shot schedule must be a duration (e.g. 10m) or ISO-8601 timestamp."]))
            }
        }

        let now = Date()
        let next = enabled ? computeNextRun(kind: kind, spec: cleanSpec, intervalSeconds: intervalSecs, from: now) : nil
        let item = RoutineItem(
            name: cleanName,
            kind: kind,
            scheduleSpec: cleanSpec,
            intervalSeconds: intervalSecs,
            command: cleanCmd,
            isEnabled: enabled,
            createdAt: now,
            nextRunAt: next
        )
        routines.append(item)
        saveRoutines()
        return .success(item)
    }

    func removeRoutine(matching query: String) -> RoutineItem? {
        guard let idx = index(matching: query) else { return nil }
        let removed = routines.remove(at: idx)
        saveRoutines()
        return removed
    }

    func toggleRoutine(matching query: String) -> RoutineItem? {
        guard let idx = index(matching: query) else { return nil }
        routines[idx].isEnabled.toggle()
        if routines[idx].isEnabled {
            routines[idx].nextRunAt = computeNextRun(
                kind: routines[idx].kind,
                spec: routines[idx].scheduleSpec,
                intervalSeconds: routines[idx].intervalSeconds,
                from: Date()
            )
        } else {
            routines[idx].nextRunAt = nil
        }
        saveRoutines()
        return routines[idx]
    }

    func toggleRoutine(id: UUID) {
        guard let idx = routines.firstIndex(where: { $0.id == id }) else { return }
        _ = toggleRoutine(matching: routines[idx].id.uuidString)
    }

    func removeRoutine(id: UUID) {
        routines.removeAll { $0.id == id }
        saveRoutines()
    }

    @discardableResult
    func runRoutine(matching query: String) async -> (found: Bool, item: RoutineItem?, output: String) {
        guard let idx = index(matching: query) else {
            return (false, nil, "No routine matching '\(query)' found.")
        }
        let item = routines[idx]
        let output = await executeRoutine(at: idx, manual: true)
        return (true, routines.indices.contains(idx) ? routines[idx] : item, output)
    }

    func runRoutine(id: UUID) async {
        guard let idx = routines.firstIndex(where: { $0.id == id }) else { return }
        _ = await executeRoutine(at: idx, manual: true)
    }

    func checkDueRoutines() async {
        let now = Date()
        let dueIndices = routines.indices.filter { idx in
            let r = routines[idx]
            guard r.isEnabled, let next = r.nextRunAt else { return false }
            return next <= now
        }
        for idx in dueIndices {
            _ = await executeRoutine(at: idx, manual: false)
        }
    }

    private func executeRoutine(at idx: Int, manual: Bool) async -> String {
        guard routines.indices.contains(idx) else { return "" }
        let routine = routines[idx]
        let output: String
        if let executor = onExecuteRoutine {
            output = await executor(routine)
        } else {
            output = "Executed \(routine.command)"
        }

        guard routines.indices.contains(idx) else { return output }
        let now = Date()
        routines[idx].lastRunAt = now
        routines[idx].lastResult = String(output.prefix(240))

        if routine.kind == .once {
            if !manual || routines[idx].isEnabled {
                routines[idx].isEnabled = false
                routines[idx].nextRunAt = nil
            }
        } else if routines[idx].isEnabled {
            routines[idx].nextRunAt = computeNextRun(
                kind: routines[idx].kind,
                spec: routines[idx].scheduleSpec,
                intervalSeconds: routines[idx].intervalSeconds,
                from: now
            )
        }
        saveRoutines()
        return output
    }

    private func index(matching query: String) -> Int? {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !q.isEmpty else { return nil }
        let lower = q.lowercased()

        if let num = Int(lower), num >= 1, num <= routines.count {
            return num - 1
        }
        if let exactID = routines.firstIndex(where: { $0.id.uuidString.lowercased() == lower || $0.id.uuidString.lowercased().hasPrefix(lower) }) {
            return exactID
        }
        if let exactSlug = routines.firstIndex(where: { $0.slug.lowercased() == lower }) {
            return exactSlug
        }
        if let exactName = routines.firstIndex(where: { $0.name.lowercased() == lower }) {
            return exactName
        }
        return routines.firstIndex(where: { $0.name.lowercased().contains(lower) || $0.slug.lowercased().contains(lower) })
    }

    // MARK: - Schedule Math

    private func computeNextRun(kind: RoutineKind, spec: String, intervalSeconds: Int?, from reference: Date) -> Date? {
        switch kind {
        case .interval:
            let secs = intervalSeconds ?? Self.parseDurationSeconds(spec) ?? 3600
            return reference.addingTimeInterval(TimeInterval(max(10, secs)))
        case .daily:
            guard let (hour, minute) = Self.parseDailyTime(spec) else { return nil }
            let cal = Calendar.current
            var comps = cal.dateComponents([.year, .month, .day], from: reference)
            comps.hour = hour
            comps.minute = minute
            comps.second = 0
            if let todayTarget = cal.date(from: comps), todayTarget > reference {
                return todayTarget
            }
            if let base = cal.date(from: comps) {
                return cal.date(byAdding: .day, value: 1, to: base)
            }
            return nil
        case .once:
            if let secs = intervalSeconds ?? Self.parseDurationSeconds(spec) {
                return reference.addingTimeInterval(TimeInterval(max(5, secs)))
            }
            return Self.parseISO8601(spec)
        }
    }

    static func parseDurationSeconds(_ raw: String) -> Int? {
        let s = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if s.hasSuffix("s"), let n = Int(s.dropLast()) { return n }
        if s.hasSuffix("m"), let n = Int(s.dropLast()) { return n * 60 }
        if s.hasSuffix("h"), let n = Int(s.dropLast()) { return n * 3600 }
        if s.hasSuffix("d"), let n = Int(s.dropLast()) { return n * 86400 }
        return Int(s)
    }

    static func parseDailyTime(_ raw: String) -> (Int, Int)? {
        let parts = raw.trimmingCharacters(in: .whitespacesAndNewlines).split(separator: ":")
        guard parts.count == 2,
              let h = Int(parts[0]),
              let m = Int(parts[1]),
              (0...23).contains(h),
              (0...59).contains(m) else {
            return nil
        }
        return (h, m)
    }

    static func parseISO8601(_ raw: String) -> Date? {
        let f = ISO8601DateFormatter()
        return f.date(from: raw.trimmingCharacters(in: .whitespacesAndNewlines))
    }

    func catalogSummary() -> String {
        if routines.isEmpty {
            return "No offline routines configured. Use `/routine add <interval|daily|once> <spec> <name> | <command>`."
        }
        let df = DateFormatter()
        df.dateStyle = .none
        df.timeStyle = .short
        var lines = ["── Offline Routine Scheduler (\(routines.count)) ──"]
        for (idx, r) in routines.enumerated() {
            let state = r.isEnabled ? "ACTIVE" : "PAUSED"
            let nextText = r.nextRunAt.map { "next \(df.string(from: $0))" } ?? "unscheduled"
            lines.append("  [\(idx + 1)] \(r.name) (`\(r.slug)`) — \(r.kind.displayLabel) \(r.scheduleSpec) [\(state) • \(nextText)]")
            lines.append("      ↳ `\(r.command)`")
        }
        lines.append("Commands: /routine list | /routine add <interval|daily|once> <spec> <name> | <cmd> | /routine toggle <id> | /routine run <id> | /routine remove <id>")
        return lines.joined(separator: "\n")
    }
}

// MARK: - Routine Tool

@MainActor
struct RoutineTool: JarvisTool {
    let name = "routine"
    let description = "Manage offline recurring and one-shot routines (/routine [list|add|remove|run|toggle])"
    let usage = "/routine [list | add <interval|daily|once> <spec> <name> | <command> | toggle <name|idx> | run <name|idx> | remove <name|idx>]"

    let scheduler: RoutineScheduler

    func execute(args: String) async -> ToolResult {
        let trimmed = args.trimmingCharacters(in: .whitespacesAndNewlines)
        let parts = trimmed.split(separator: " ", maxSplits: 1, omittingEmptySubsequences: true)
        let sub = parts.first.map { String($0).lowercased() } ?? "list"
        let rest = parts.count > 1 ? String(parts[1]).trimmingCharacters(in: .whitespacesAndNewlines) : ""

        switch sub {
        case "list", "":
            return ToolResult(success: true, output: scheduler.catalogSummary())

        case "add":
            guard let parsed = parseAddArguments(rest) else {
                return ToolResult(
                    success: false,
                    output: "",
                    error: "Usage: /routine add <interval|daily|once> <spec> <name> | <command>"
                )
            }
            switch scheduler.addRoutine(
                name: parsed.name,
                kind: parsed.kind,
                scheduleSpec: parsed.spec,
                command: parsed.command
            ) {
            case .success(let item):
                return ToolResult(
                    success: true,
                    output: "Routine armed: **\(item.name)** (`\(item.slug)`) — \(item.kind.displayLabel) \(item.scheduleSpec) ➔ `\(item.command)`"
                )
            case .failure(let err):
                return ToolResult(success: false, output: "", error: err.localizedDescription)
            }

        case "remove", "rm", "del":
            guard !rest.isEmpty else {
                return ToolResult(success: false, output: "", error: "Usage: /routine remove <name|slug|index>")
            }
            if let removed = scheduler.removeRoutine(matching: rest) {
                return ToolResult(success: true, output: "Removed routine **\(removed.name)** (`\(removed.slug)`).")
            }
            return ToolResult(success: false, output: "", error: "No routine matching '\(rest)' found.")

        case "toggle":
            guard !rest.isEmpty else {
                return ToolResult(success: false, output: "", error: "Usage: /routine toggle <name|slug|index>")
            }
            if let toggled = scheduler.toggleRoutine(matching: rest) {
                return ToolResult(
                    success: true,
                    output: "Routine **\(toggled.name)** is now \(toggled.isEnabled ? "ACTIVE" : "PAUSED")."
                )
            }
            return ToolResult(success: false, output: "", error: "No routine matching '\(rest)' found.")

        case "run":
            guard !rest.isEmpty else {
                return ToolResult(success: false, output: "", error: "Usage: /routine run <name|slug|index>")
            }
            let res = await scheduler.runRoutine(matching: rest)
            if !res.found {
                return ToolResult(success: false, output: "", error: res.output)
            }
            return ToolResult(success: true, output: "Routine **\(res.item?.name ?? rest)** executed:\n\n\(res.output)")

        default:
            return ToolResult(success: true, output: scheduler.catalogSummary())
        }
    }

    private func parseAddArguments(_ raw: String) -> (kind: RoutineKind, spec: String, name: String, command: String)? {
        let tokens = raw.split(separator: " ", maxSplits: 2, omittingEmptySubsequences: true)
        guard tokens.count == 3,
              let kind = RoutineKind(rawValue: String(tokens[0]).lowercased()) else {
            return nil
        }
        let spec = String(tokens[1])
        let remainder = String(tokens[2]).trimmingCharacters(in: .whitespacesAndNewlines)

        if let pipeIdx = remainder.firstIndex(of: "|") {
            let name = String(remainder[..<pipeIdx]).trimmingCharacters(in: .whitespacesAndNewlines)
            let cmd = String(remainder[remainder.index(after: pipeIdx)...]).trimmingCharacters(in: .whitespacesAndNewlines)
            guard !name.isEmpty, !cmd.isEmpty else { return nil }
            return (kind, spec, name, cmd)
        }

        if let slashIdx = remainder.firstIndex(of: "/") {
            let name = String(remainder[..<slashIdx]).trimmingCharacters(in: .whitespacesAndNewlines)
            let cmd = String(remainder[slashIdx...]).trimmingCharacters(in: .whitespacesAndNewlines)
            return (kind, spec, name.isEmpty ? "Custom Routine" : name, cmd)
        }

        return nil
    }
}
