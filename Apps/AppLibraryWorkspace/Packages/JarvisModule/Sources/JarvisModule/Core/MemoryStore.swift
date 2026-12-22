import Foundation
import NaturalLanguage
import Observation

/// Persistent 100% offline long-term memory store (notes, key-value facts, projects, chat threads)
/// enhanced with Apple NaturalLanguage on-device semantic similarity search.
@MainActor
@Observable
final class MemoryStore {
    let memoryDir: URL
    private let notesURL: URL
    private let factsURL: URL
    private let historyURL: URL
    private let projectsURL: URL
    private let threadsURL: URL

    private(set) var notes: [NoteItem] = []
    private(set) var facts: [String: String] = [:]
    private(set) var projects: [JarvisProject] = []
    private(set) var threads: [ChatThread] = []

    @ObservationIgnored
    private lazy var embedding: NLEmbedding? = NLEmbedding.sentenceEmbedding(for: .english)

    init(workspaceRoot: URL) {
        self.memoryDir = workspaceRoot.appendingPathComponent("memory", isDirectory: true)
        try? FileManager.default.createDirectory(at: memoryDir, withIntermediateDirectories: true)
        self.notesURL = memoryDir.appendingPathComponent("notes.json")
        self.factsURL = memoryDir.appendingPathComponent("facts.json")
        self.historyURL = memoryDir.appendingPathComponent("chat_history.json")
        self.projectsURL = memoryDir.appendingPathComponent("projects.json")
        self.threadsURL = memoryDir.appendingPathComponent("threads.json")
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

        if let data = try? Data(contentsOf: projectsURL),
           let decoded = try? decoder.decode([JarvisProject].self, from: data) {
            self.projects = decoded
        }

        if let data = try? Data(contentsOf: threadsURL),
           let decoded = try? decoder.decode([ChatThread].self, from: data) {
            self.threads = decoded
        } else {
            // Migrate legacy flat chat_history.json into an initial thread if present
            let legacy = loadChatHistory()
            if !legacy.isEmpty {
                let migrated = ChatThread(
                    projectID: nil,
                    title: "Imported Session",
                    messages: legacy,
                    isPinned: false,
                    createdAt: legacy.first?.timestamp ?? Date(),
                    updatedAt: legacy.last?.timestamp ?? Date()
                )
                self.threads = [migrated]
                saveThreads()
            }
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

    private func saveProjects() {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        encoder.dateEncodingStrategy = .iso8601
        if let data = try? encoder.encode(projects) {
            try? data.write(to: projectsURL, options: .atomic)
        }
    }

    private func saveThreads() {
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted]
        encoder.dateEncodingStrategy = .iso8601
        if let data = try? encoder.encode(threads) {
            try? data.write(to: threadsURL, options: .atomic)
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

    // MARK: - Projects CRUD

    @discardableResult
    func createProject(
        name: String,
        summary: String = "",
        customInstructions: String = "",
        workspaceFolder: String = "",
        iconName: String = "folder.badge.gearshape",
        accentHex: String = "#00F7FF"
    ) -> JarvisProject {
        let cleanName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let folder = workspaceFolder.trimmingCharacters(in: .whitespacesAndNewlines)
        let project = JarvisProject(
            name: cleanName.isEmpty ? "Untitled Project" : cleanName,
            summary: summary.trimmingCharacters(in: .whitespacesAndNewlines),
            customInstructions: customInstructions.trimmingCharacters(in: .whitespacesAndNewlines),
            workspaceFolder: folder,
            iconName: iconName,
            accentHex: accentHex
        )
        projects.insert(project, at: 0)
        saveProjects()
        return project
    }

    func updateProject(_ project: JarvisProject) {
        guard let idx = projects.firstIndex(where: { $0.id == project.id }) else { return }
        var updated = project
        updated.updatedAt = Date()
        projects[idx] = updated
        saveProjects()
    }

    func toggleProjectPin(id: UUID) {
        guard let idx = projects.firstIndex(where: { $0.id == id }) else { return }
        projects[idx].isPinned.toggle()
        projects[idx].updatedAt = Date()
        saveProjects()
    }

    func deleteProject(id: UUID, deleteThreads: Bool = false) {
        projects.removeAll { $0.id == id }
        saveProjects()
        if deleteThreads {
            threads.removeAll { $0.projectID == id }
        } else {
            for idx in threads.indices where threads[idx].projectID == id {
                threads[idx].projectID = nil
            }
        }
        saveThreads()
    }

    // MARK: - Chat Threads CRUD

    @discardableResult
    func createThread(
        title: String = "New Session",
        projectID: UUID? = nil,
        initialMessages: [ChatMessage] = []
    ) -> ChatThread {
        let cleanTitle = title.trimmingCharacters(in: .whitespacesAndNewlines)
        let thread = ChatThread(
            projectID: projectID,
            title: cleanTitle.isEmpty ? "New Session" : cleanTitle,
            messages: Array(initialMessages.suffix(150))
        )
        threads.insert(thread, at: 0)
        saveThreads()
        return thread
    }

    func updateThreadMessages(threadID: UUID, messages: [ChatMessage]) {
        let trimmed = Array(messages.suffix(150))
        if let idx = threads.firstIndex(where: { $0.id == threadID }) {
            threads[idx].messages = trimmed
            threads[idx].updatedAt = Date()
            if threads[idx].title == "New Session" || threads[idx].title == "Primary Command Session",
               let firstUser = trimmed.first(where: { $0.role == .user }) {
                let raw = firstUser.content.trimmingCharacters(in: .whitespacesAndNewlines)
                if !raw.isEmpty {
                    let snippet = raw.replacingOccurrences(of: "\n", with: " ")
                    threads[idx].title = snippet.count > 40 ? String(snippet.prefix(37)) + "..." : snippet
                }
            }
            saveThreads()
        }
        saveChatHistory(trimmed)
    }

    func renameThread(id: UUID, title: String) {
        let clean = title.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty, let idx = threads.firstIndex(where: { $0.id == id }) else { return }
        threads[idx].title = clean
        threads[idx].updatedAt = Date()
        saveThreads()
    }

    func toggleThreadPin(id: UUID) {
        guard let idx = threads.firstIndex(where: { $0.id == id }) else { return }
        threads[idx].isPinned.toggle()
        threads[idx].updatedAt = Date()
        saveThreads()
    }

    func moveThread(id: UUID, toProject projectID: UUID?) {
        guard let idx = threads.firstIndex(where: { $0.id == id }) else { return }
        threads[idx].projectID = projectID
        threads[idx].updatedAt = Date()
        saveThreads()
    }

    func deleteThread(id: UUID) {
        threads.removeAll { $0.id == id }
        saveThreads()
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
