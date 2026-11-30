import Foundation
import NaturalLanguage

/// Persistent 100% offline long-term memory store (notes, key-value facts, conversation logs)
/// enhanced with Apple NaturalLanguage on-device semantic similarity search.
@MainActor
final class MemoryStore {
    let memoryDir: URL
    private let notesURL: URL
    private let factsURL: URL
    private let historyURL: URL

    private(set) var notes: [NoteItem] = []
    private(set) var facts: [String: String] = [:]

    private lazy var embedding: NLEmbedding? = NLEmbedding.sentenceEmbedding(for: .english)

    init(workspaceRoot: URL) {
        self.memoryDir = workspaceRoot.appendingPathComponent("memory", isDirectory: true)
        try? FileManager.default.createDirectory(at: memoryDir, withIntermediateDirectories: true)
        self.notesURL = memoryDir.appendingPathComponent("notes.json")
        self.factsURL = memoryDir.appendingPathComponent("facts.json")
        self.historyURL = memoryDir.appendingPathComponent("chat_history.json")
        loadAll()
    }

    // MARK: - Persistence

    private func loadAll() {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601

        if let data = try? Data(contentsOf: notesURL),
           let decoded = try? decoder.decode([NoteItem].self, from: data) {
            self.notes = decoded
        }

        if let data = try? Data(contentsOf: factsURL),
           let decoded = try? decoder.decode([String: String].self, from: data) {
            self.facts = decoded
        }
    }

    private func saveNotes() {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        if let data = try? encoder.encode(notes) {
            try? data.write(to: notesURL, options: .atomic)
        }
    }

    private func saveFacts() {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? encoder.encode(facts) {
            try? data.write(to: factsURL, options: .atomic)
        }
    }

    func saveChatHistory(_ messages: [ChatMessage]) {
        let encoder = JSONEncoder()
        encoder.outputFormatting = .prettyPrinted
        encoder.dateEncodingStrategy = .iso8601
        let trimmed = Array(messages.suffix(100))
        if let data = try? encoder.encode(trimmed) {
            try? data.write(to: historyURL, options: .atomic)
        }
    }

    func loadChatHistory() -> [ChatMessage] {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        guard let data = try? Data(contentsOf: historyURL),
              let decoded = try? decoder.decode([ChatMessage].self, from: data) else {
            return []
        }
        return decoded
    }

    // MARK: - Notes CRUD

    func addNote(text: String, tags: [String] = []) -> NoteItem {
        let nextID = (notes.map(\.id).max() ?? 0) + 1
        let item = NoteItem(id: nextID, text: text, tags: tags, createdAt: Date())
        notes.append(item)
        saveNotes()
        return item
    }

    func deleteNote(id: Int) -> Bool {
        let initial = notes.count
        notes.removeAll { $0.id == id }
        if notes.count != initial {
            saveNotes()
            return true
        }
        return false
    }

    func searchNotes(query: String) -> [NoteItem] {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return notes }

        // Direct substring + tag match first
        let direct = notes.filter {
            $0.text.lowercased().contains(q) ||
            $0.tags.contains(where: { $0.lowercased().contains(q) })
        }
        if !direct.isEmpty { return direct }

        // Fallback: Apple NaturalLanguage semantic vector distance
        if let emb = embedding {
            return notes.compactMap { note -> (NoteItem, Double)? in
                let dist = emb.distance(between: q, and: note.text.lowercased())
                return dist < 1.1 ? (note, dist) : nil
            }
            .sorted { $0.1 < $1.1 }
            .map(\.0)
        }
        return []
    }

    // MARK: - Facts CRUD

    func setFact(key: String, value: String) {
        facts[key.trimmingCharacters(in: .whitespacesAndNewlines)] =
            value.trimmingCharacters(in: .whitespacesAndNewlines)
        saveFacts()
    }

    func recallFact(key: String) -> (key: String, value: String)? {
        let q = key.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        if let exact = facts.first(where: { $0.key.lowercased() == q }) {
            return (exact.key, exact.value)
        }
        if let partial = facts.first(where: { $0.key.lowercased().contains(q) || $0.value.lowercased().contains(q) }) {
            return (partial.key, partial.value)
        }
        // Semantic embedding fallback
        if let emb = embedding {
            let best = facts.map { entry -> (String, String, Double) in
                let d = emb.distance(between: q, and: "\(entry.key) \(entry.value)".lowercased())
                return (entry.key, entry.value, d)
            }.min(by: { $0.2 < $1.2 })
            if let best, best.2 < 1.05 {
                return (best.0, best.1)
            }
        }
        return nil
    }
}
