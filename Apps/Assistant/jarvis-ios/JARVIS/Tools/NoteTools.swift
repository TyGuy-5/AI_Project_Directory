import Foundation

@MainActor
struct AddNoteTool: JarvisTool {
    let name = "note"
    let description = "Save a note with optional #tags (/note Review Swift code #dev)"
    let usage = "/note <text> [#tag]"

    let memoryStore: MemoryStore

    func execute(args: String) async -> ToolResult {
        let trimmed = args.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return ToolResult(success: false, output: "", error: "Usage: /note <text> [#tag]")
        }
        let tags = trimmed.split(separator: " ")
            .filter { $0.hasPrefix("#") && $0.count > 1 }
            .map { String($0.dropFirst()) }
        let note = memoryStore.addNote(text: trimmed, tags: tags)
        return ToolResult(success: true, output: "Note #\(note.id) archived offline: \"\(note.text)\"")
    }
}

@MainActor
struct ListNotesTool: JarvisTool {
    let name = "notes"
    let description = "List or semantically search saved offline notes (/notes [query])"
    let usage = "/notes [query]"

    let memoryStore: MemoryStore

    func execute(args: String) async -> ToolResult {
        let items = memoryStore.searchNotes(query: args)
        if items.isEmpty {
            return ToolResult(success: true, output: "No matching notes in offline archive.")
        }
        let lines = items.map { item -> String in
            let tagStr = item.tags.isEmpty ? "" : " [\(item.tags.map { "#\($0)" }.joined(separator: " "))]"
            return "  [#\(item.id)] \(item.text)\(tagStr)"
        }
        return ToolResult(success: true, output: "── Offline Notes Archive (\(items.count)) ──\n" + lines.joined(separator: "\n"))
    }
}

@MainActor
struct DeleteNoteTool: JarvisTool {
    let name = "delnote"
    let description = "Delete a note by numeric ID with safety confirmation (/delnote 1)"
    let usage = "/delnote <id>"

    let memoryStore: MemoryStore
    var safetyGuard: SafetyGuard? = nil

    func execute(args: String) async -> ToolResult {
        guard let id = Int(args.trimmingCharacters(in: .whitespacesAndNewlines)) else {
            return ToolResult(success: false, output: "", error: "Usage: /delnote <numeric id>")
        }
        guard let target = memoryStore.notes.first(where: { $0.id == id }) else {
            return ToolResult(success: false, output: "", error: "Note #\(id) not found.")
        }

        if let safetyGuard {
            let preview = String(target.text.prefix(80))
            let store = memoryStore
            let pending = safetyGuard.requestConfirmation(
                actionType: "delete_note",
                summary: "Delete note #\(id): \"\(preview)\"",
                toolName: "delnote",
                args: "\(id)"
            ) { @MainActor in
                if store.deleteNote(id: id) {
                    return "Note #\(id) purged from offline archive."
                }
                return "Note #\(id) was already removed."
            }
            return ToolResult(
                success: true,
                output: "⚠ Confirmation required [\(pending.tokenID)]: Delete note #\(id) (\"\(preview)\"). Reply `yes` or `/confirm` within 120s to proceed, or `no` / `/cancel` to abort."
            )
        }

        if memoryStore.deleteNote(id: id) {
            return ToolResult(success: true, output: "Note #\(id) purged from offline archive.")
        }
        return ToolResult(success: false, output: "", error: "Note #\(id) not found.")
    }
}

@MainActor
struct RememberTool: JarvisTool {
    let name = "remember"
    let description = "Store a persistent fact (/remember key = value)"
    let usage = "/remember <key> = <value>"

    let memoryStore: MemoryStore

    func execute(args: String) async -> ToolResult {
        let trimmed = args.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return ToolResult(success: false, output: "", error: "Usage: /remember <key> = <value>")
        }
        if let eq = trimmed.firstIndex(of: "=") {
            let key = String(trimmed[..<eq]).trimmingCharacters(in: .whitespaces)
            let val = String(trimmed[trimmed.index(after: eq)...]).trimmingCharacters(in: .whitespaces)
            guard !key.isEmpty && !val.isEmpty else {
                return ToolResult(success: false, output: "", error: "Both key and value are required.")
            }
            memoryStore.setFact(key: key, value: val)
            return ToolResult(success: true, output: "Fact committed to offline memory: **\(key)** = `\(val)`")
        } else {
            let key = "fact_\(memoryStore.facts.count + 1)"
            memoryStore.setFact(key: key, value: trimmed)
            return ToolResult(success: true, output: "Committed to offline memory under `\(key)`: \"\(trimmed)\"")
        }
    }
}

@MainActor
struct RecallTool: JarvisTool {
    let name = "recall"
    let description = "Recall stored facts using exact or semantic search (/recall [key])"
    let usage = "/recall [key]"

    let memoryStore: MemoryStore

    func execute(args: String) async -> ToolResult {
        let q = args.trimmingCharacters(in: .whitespacesAndNewlines)
        if q.isEmpty {
            if memoryStore.facts.isEmpty {
                return ToolResult(success: true, output: "Long-term fact store is currently empty.")
            }
            let lines = memoryStore.facts.keys.sorted().map { "  • \($0): \(memoryStore.facts[$0] ?? "")" }
            return ToolResult(success: true, output: "── Stored Facts (\(lines.count)) ──\n" + lines.joined(separator: "\n"))
        }
        if let match = memoryStore.recallFact(key: q) {
            return ToolResult(success: true, output: "\(match.key): \(match.value)")
        }
        return ToolResult(success: true, output: "No stored fact matched '\(q)'.")
    }
}
