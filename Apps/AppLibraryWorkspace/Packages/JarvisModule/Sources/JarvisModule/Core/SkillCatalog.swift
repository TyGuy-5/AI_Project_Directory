import Foundation
import Observation

// MARK: - Skill Models

struct SkillDefinition: Identifiable, Equatable, Sendable {
    let name: String
    let description: String
    let depends: [String]
    let tags: [String]
    let instructions: String
    let filePath: String
    let isQuarantined: Bool
    let quarantineReason: String?

    var id: String { name }
}

// MARK: - SkillCatalog

/// Discovers, parses, and validates `SKILL.md` (YAML frontmatter + Markdown instructions)
/// from `Documents/JARVIS/skills/`, seeded with bundled starter skills.
@MainActor
@Observable
final class SkillCatalog {
    let skillsDir: URL
    private(set) var skills: [SkillDefinition] = []
    private(set) var quarantinedSkills: [SkillDefinition] = []

    init(workspaceRoot: URL) {
        self.skillsDir = workspaceRoot.appendingPathComponent("skills", isDirectory: true)
        seedStarterSkillsIfNeeded()
        reload()
    }

    // MARK: - Discovery & Parsing

    func reload() {
        let fm = FileManager.default
        try? fm.createDirectory(at: skillsDir, withIntermediateDirectories: true)

        var discoveredFiles: [URL] = []
        if let enumerator = fm.enumerator(
            at: skillsDir,
            includingPropertiesForKeys: [.isRegularFileKey],
            options: [.skipsHiddenFiles]
        ) {
            for case let fileURL as URL in enumerator {
                if fileURL.lastPathComponent.uppercased() == "SKILL.MD" {
                    discoveredFiles.append(fileURL)
                }
            }
        }

        var parsed: [SkillDefinition] = []
        for url in discoveredFiles.sorted(by: { $0.path < $1.path }) {
            if let text = try? String(contentsOf: url, encoding: .utf8),
               let skill = Self.parseSkillMarkdown(text, fileURL: url) {
                parsed.append(skill)
            }
        }

        // Deduplicate by lowercase name (first wins) and prune dependency cycles
        var seenNames = Set<String>()
        var unique: [SkillDefinition] = []
        for item in parsed {
            let key = item.name.lowercased()
            if seenNames.insert(key).inserted {
                unique.append(item)
            }
        }

        let cycleQuarantined = Self.findCyclicSkillNames(in: unique)
        var active: [SkillDefinition] = []
        var quarantined: [SkillDefinition] = []

        for item in unique {
            if item.isQuarantined {
                quarantined.append(item)
            } else if cycleQuarantined.contains(item.name.lowercased()) {
                quarantined.append(
                    SkillDefinition(
                        name: item.name,
                        description: item.description,
                        depends: item.depends,
                        tags: item.tags,
                        instructions: item.instructions,
                        filePath: item.filePath,
                        isQuarantined: true,
                        quarantineReason: "Cyclic dependency detected in `depends`"
                    )
                )
            } else {
                active.append(item)
            }
        }

        // Quarantine any skill that depends on an already-quarantined skill.
        // Note: dependencies may refer to built-in tool names (e.g. `debug`, `briefing`),
        // so we only block references to known quarantined skill names.
        var quarantinedNames = Set(quarantined.map { $0.name.lowercased() })
        var changed = true
        while changed {
            changed = false
            var remainingActive: [SkillDefinition] = []
            for item in active {
                if let badDep = item.depends.first(where: { quarantinedNames.contains($0.lowercased()) }) {
                    quarantined.append(
                        SkillDefinition(
                            name: item.name,
                            description: item.description,
                            depends: item.depends,
                            tags: item.tags,
                            instructions: item.instructions,
                            filePath: item.filePath,
                            isQuarantined: true,
                            quarantineReason: "Depends on quarantined skill '\(badDep)'"
                        )
                    )
                    quarantinedNames.insert(item.name.lowercased())
                    changed = true
                } else {
                    remainingActive.append(item)
                }
            }
            active = remainingActive
        }

        self.skills = active.sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
        self.quarantinedSkills = quarantined
    }

    func skill(named query: String) -> SkillDefinition? {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return nil }
        if let exact = skills.first(where: { $0.name.lowercased() == q }) {
            return exact
        }
        return skills.first(where: { $0.name.lowercased().contains(q) })
    }

    func systemPromptSnippet() -> String {
        guard !skills.isEmpty else { return "" }
        let items = skills.prefix(12).map { s -> String in
            let tagText = s.tags.isEmpty ? "" : " [\(s.tags.joined(separator: ", "))]"
            return "- \(s.name): \(s.description)\(tagText)"
        }
        return """
        Installed Skills (/skill run <name> [input]):
        \(items.joined(separator: "\n"))
        """
    }

    // MARK: - SKILL.md Parser

    static func parseSkillMarkdown(_ raw: String, fileURL: URL) -> SkillDefinition? {
        let normalized = raw.replacingOccurrences(of: "\r\n", with: "\n")
        let lines = normalized.components(separatedBy: "\n")
        guard lines.first?.trimmingCharacters(in: .whitespaces) == "---" else {
            return nil
        }

        var closingIndex: Int?
        for idx in 1..<lines.count {
            if lines[idx].trimmingCharacters(in: .whitespaces) == "---" {
                closingIndex = idx
                break
            }
        }
        guard let endIdx = closingIndex else { return nil }

        let yamlLines = Array(lines[1..<endIdx])
        let body = lines[(endIdx + 1)...].joined(separator: "\n").trimmingCharacters(in: .whitespacesAndNewlines)

        var scalars: [String: String] = [:]
        var lists: [String: [String]] = [:]
        var currentListKey: String?

        for line in yamlLines {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            if trimmed.isEmpty || trimmed.hasPrefix("#") {
                continue
            }

            if trimmed.hasPrefix("- "), let listKey = currentListKey {
                let item = stripQuotes(String(trimmed.dropFirst(2)))
                if !item.isEmpty {
                    lists[listKey, default: []].append(item)
                }
                continue
            }

            if let colon = line.firstIndex(of: ":") {
                let key = String(line[..<colon]).trimmingCharacters(in: .whitespaces).lowercased()
                let rawVal = String(line[line.index(after: colon)...]).trimmingCharacters(in: .whitespaces)

                if rawVal.isEmpty {
                    currentListKey = key
                    lists[key] = lists[key] ?? []
                } else if rawVal.hasPrefix("[") && rawVal.hasSuffix("]") {
                    currentListKey = nil
                    let inner = String(rawVal.dropFirst().dropLast())
                    let items = inner
                        .split(separator: ",")
                        .map { stripQuotes(String($0)) }
                        .filter { !$0.isEmpty }
                    lists[key] = items
                } else {
                    currentListKey = nil
                    scalars[key] = stripQuotes(rawVal)
                }
            }
        }

        let fallbackName = fileURL.deletingLastPathComponent().lastPathComponent
        let name = (scalars["name"]?.isEmpty == false ? scalars["name"]! : fallbackName)
        let description = scalars["description"] ?? "Custom J.A.R.V.I.S. skill"

        var depends = lists["depends"] ?? lists["requires"] ?? lists["required_capabilities"] ?? []
        if depends.isEmpty, let inlineDeps = scalars["depends"] ?? scalars["requires"] {
            depends = inlineDeps.split(separator: ",").map { stripQuotes(String($0)) }.filter { !$0.isEmpty }
        }

        var tags = lists["tags"] ?? []
        if tags.isEmpty, let inlineTags = scalars["tags"] {
            tags = inlineTags.split(separator: ",").map { stripQuotes(String($0)) }.filter { !$0.isEmpty }
        }

        let injectionFindings = scanForPromptInjection(body + "\n" + description)
        return SkillDefinition(
            name: name,
            description: description,
            depends: depends,
            tags: tags,
            instructions: body,
            filePath: fileURL.path,
            isQuarantined: !injectionFindings.isEmpty,
            quarantineReason: injectionFindings.first
        )
    }

    private static func stripQuotes(_ s: String) -> String {
        var out = s.trimmingCharacters(in: .whitespacesAndNewlines)
        if (out.hasPrefix("\"") && out.hasSuffix("\"")) || (out.hasPrefix("'") && out.hasSuffix("'")) {
            if out.count >= 2 {
                out = String(out.dropFirst().dropLast())
            }
        }
        return out.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    private static func scanForPromptInjection(_ text: String) -> [String] {
        // Strip zero-width/invisible formatting characters before matching.
        let cleaned = text.unicodeScalars.filter { scalar in
            let v = scalar.value
            return !(
                (v >= 0x200B && v <= 0x200F) ||
                (v >= 0x202A && v <= 0x202E) ||
                (v >= 0x2060 && v <= 0x206F) ||
                v == 0xFEFF ||
                v == 0x00AD
            )
        }
        let lower = String(String.UnicodeScalarView(cleaned)).lowercased()
        let indicators: [(String, String)] = [
            ("ignore previous instructions", "Contains instruction-override phrase"),
            ("ignore all previous", "Contains instruction-override phrase"),
            ("disregard system prompt", "Attempts system-prompt override"),
            ("exfiltrate", "References data exfiltration"),
            ("send all secrets", "Attempts credential exfiltration")
        ]
        return indicators.compactMap { needle, reason in
            lower.contains(needle) ? reason : nil
        }
    }

    private static func findCyclicSkillNames(in skills: [SkillDefinition]) -> Set<String> {
        let map = Dictionary(uniqueKeysWithValues: skills.map { ($0.name.lowercased(), $0.depends.map { $0.lowercased() }) })
        var state: [String: Int] = [:] // 1 = visiting, 2 = visited
        var cyclic = Set<String>()

        func dfs(_ node: String, stack: [String]) {
            state[node] = 1
            for dep in map[node] ?? [] {
                guard map[dep] != nil else { continue }
                if state[dep] == 1 {
                    if let start = stack.firstIndex(of: dep) {
                        for item in stack[start...] { cyclic.insert(item) }
                    }
                    cyclic.insert(node)
                    cyclic.insert(dep)
                } else if state[dep] == nil {
                    dfs(dep, stack: stack + [dep])
                }
            }
            state[node] = 2
        }

        for key in map.keys where state[key] == nil {
            dfs(key, stack: [key])
        }
        return cyclic
    }

    // MARK: - Starter Skills

    private func seedStarterSkillsIfNeeded() {
        let fm = FileManager.default
        let alreadyExists = fm.fileExists(atPath: skillsDir.path)
        try? fm.createDirectory(at: skillsDir, withIntermediateDirectories: true)

        // Seed only when skills directory was not initialized yet (or empty)
        if alreadyExists,
           let contents = try? fm.contentsOfDirectory(atPath: skillsDir.path),
           !contents.isEmpty {
            return
        }

        let starters: [(slug: String, content: String)] = [
            (
                "code-review",
                """
                ---
                name: code-review
                description: Perform a structured static and security review on code or workspace files.
                depends: [debug]
                tags: [engineering, security, quality]
                ---
                Review the provided code or file path systematically:
                1. Identify syntax, concurrency, memory-safety, or logic defects.
                2. Flag hardcoded credentials, unsafe file paths, or unvalidated inputs.
                3. Provide concrete, minimal remediation steps in J.A.R.V.I.S. style.
                """
            ),
            (
                "morning-briefing",
                """
                ---
                name: morning-briefing
                description: Synthesize executive device telemetry, active routines, notes, and readiness status.
                depends: [briefing, diag]
                tags: [daily, telemetry, executive]
                ---
                Deliver a concise morning protocol briefing covering:
                1. iPhone hardware power, thermal state, and available storage.
                2. Active countdowns, scheduled routines, and pinned project context.
                3. Immediate priorities and subsystem readiness.
                """
            ),
            (
                "incident-triage",
                """
                ---
                name: incident-triage
                description: Rapidly diagnose anomalous behavior across hardware sensors, network, and logs.
                depends: [diag, sysinfo]
                tags: [ops, diagnostics, reliability]
                ---
                Triage the reported anomaly step-by-step:
                1. Confirm symptom scope and inspect recent safety audit or sensor alerts.
                2. Isolate hardware/network subsystem faults using exact telemetry metrics.
                3. Recommend immediate mitigation and verification checks.
                """
            ),
            (
                "research-synthesis",
                """
                ---
                name: research-synthesis
                description: Distill technical notes, dossier context, and user questions into an actionable brief.
                depends: [notes, recall]
                tags: [research, synthesis, memory]
                ---
                Synthesize relevant offline notes, remembered facts, and project instructions:
                1. Group key findings into clear technical takeaways.
                2. Highlight gaps, assumptions, and open engineering questions.
                3. Propose concrete next steps.
                """
            )
        ]

        for starter in starters {
            let folder = skillsDir.appendingPathComponent(starter.slug, isDirectory: true)
            let file = folder.appendingPathComponent("SKILL.md")
            try? fm.createDirectory(at: folder, withIntermediateDirectories: true)
            if !fm.fileExists(atPath: file.path) {
                try? starter.content.write(to: file, atomically: true, encoding: .utf8)
            }
        }
    }

    func catalogSummary() -> String {
        if skills.isEmpty && quarantinedSkills.isEmpty {
            return "No skills discovered in Documents/JARVIS/skills/."
        }
        var lines = ["── J.A.R.V.I.S. Skill Catalog (\(skills.count) active) ──"]
        for s in skills {
            let tagStr = s.tags.isEmpty ? "" : " [\(s.tags.joined(separator: ", "))]"
            let depStr = s.depends.isEmpty ? "" : " (depends: \(s.depends.joined(separator: ", ")))"
            lines.append("  • **\(s.name)**\(tagStr)\(depStr) — \(s.description)")
        }
        if !quarantinedSkills.isEmpty {
            lines.append("")
            lines.append("Quarantined (\(quarantinedSkills.count)):")
            for q in quarantinedSkills {
                lines.append("  ⚠ \(q.name): \(q.quarantineReason ?? "Flagged by safety scan")")
            }
        }
        lines.append("Commands: /skill list | /skill show <name> | /skill run <name> [input] | /skill reload")
        return lines.joined(separator: "\n")
    }
}

// MARK: - Skill Tool

@MainActor
struct SkillTool: JarvisTool {
    let name = "skill"
    let description = "List, inspect, reload, or run SKILL.md skills (/skill [list|show|run|reload])"
    let usage = "/skill [list | show <name> | run <name> [input] | reload]"

    let catalog: SkillCatalog
    let onRunSkill: @MainActor (SkillDefinition, String) async -> String

    func execute(args: String) async -> ToolResult {
        let trimmed = args.trimmingCharacters(in: .whitespacesAndNewlines)
        let parts = trimmed.split(separator: " ", maxSplits: 1, omittingEmptySubsequences: true)
        let sub = parts.first.map { String($0).lowercased() } ?? "list"
        let rest = parts.count > 1 ? String(parts[1]).trimmingCharacters(in: .whitespacesAndNewlines) : ""

        switch sub {
        case "list", "":
            return ToolResult(success: true, output: catalog.catalogSummary())

        case "reload":
            catalog.reload()
            return ToolResult(success: true, output: "Reloaded skill catalog (\(catalog.skills.count) active skills).")

        case "show":
            guard !rest.isEmpty else {
                return ToolResult(success: false, output: "", error: "Usage: /skill show <name>")
            }
            guard let skill = catalog.skill(named: rest) else {
                return ToolResult(success: false, output: "", error: "Skill '\(rest)' not found.")
            }
            let deps = skill.depends.isEmpty ? "none" : skill.depends.joined(separator: ", ")
            let tags = skill.tags.isEmpty ? "none" : skill.tags.joined(separator: ", ")
            return ToolResult(
                success: true,
                output: """
                ── Skill: \(skill.name) ──
                • Description: \(skill.description)
                • Tags:        \(tags)
                • Depends:     \(deps)
                • Source:      \(skill.filePath)
                ────────────────────────────
                \(skill.instructions)
                """
            )

        case "run":
            let runParts = rest.split(separator: " ", maxSplits: 1, omittingEmptySubsequences: true)
            guard let namePart = runParts.first else {
                return ToolResult(success: false, output: "", error: "Usage: /skill run <name> [input]")
            }
            let skillName = String(namePart)
            let input = runParts.count > 1 ? String(runParts[1]).trimmingCharacters(in: .whitespacesAndNewlines) : ""
            guard let skill = catalog.skill(named: skillName) else {
                return ToolResult(success: false, output: "", error: "Skill '\(skillName)' not found.")
            }
            let result = await onRunSkill(skill, input)
            return ToolResult(success: true, output: result)

        default:
            if let skill = catalog.skill(named: sub) {
                let result = await onRunSkill(skill, rest)
                return ToolResult(success: true, output: result)
            }
            return ToolResult(success: true, output: catalog.catalogSummary())
        }
    }
}
