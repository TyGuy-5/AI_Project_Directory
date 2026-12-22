import Foundation
import CoreGraphics

enum MessageRole: String, Codable, Sendable {
    case user
    case assistant
    case command
    case system
}

struct ChatMessage: Identifiable, Codable, Equatable, Sendable {
    let id: UUID
    let role: MessageRole
    let content: String
    let timestamp: Date
    let subsystemTag: String?

    init(
        id: UUID = UUID(),
        role: MessageRole,
        content: String,
        timestamp: Date = Date(),
        subsystemTag: String? = nil
    ) {
        self.id = id
        self.role = role
        self.content = content
        self.timestamp = timestamp
        self.subsystemTag = subsystemTag
    }
}

struct NoteItem: Identifiable, Codable, Equatable, Sendable {
    let id: Int
    var text: String
    var tags: [String]
    let createdAt: Date
}

enum DiagnosticStatus: String, Sendable {
    case pass = "PASS"
    case warn = "WARN"
    case fail = "FAIL"
}

struct DiagnosticEntry: Identifiable, Sendable {
    let id = UUID()
    let name: String
    let status: DiagnosticStatus
    let detail: String
    let latencyMs: Double
}

enum DetectionKind: String, Sendable {
    case face
    case motion
    case object
    case text
}

struct VisionDetection: Identifiable, Sendable {
    let id = UUID()
    let kind: DetectionKind
    let label: String
    let confidence: Double
    /// Normalized coordinates (0...1, top-left origin for UI overlay)
    let normalizedRect: CGRect
}

struct ActiveTimerItem: Identifiable, Sendable {
    let id = UUID()
    let label: String
    let totalSeconds: Int
    let fireDate: Date
}

enum ReactorState: String, Sendable {
    case standby = "STANDBY"
    case listening = "LISTENING"
    case analyzing = "ANALYSING"
    case speaking = "VOCALIZING"
    case scanning = "OPTICAL SCAN"
}

struct JarvisProject: Identifiable, Codable, Equatable, Sendable {
    let id: UUID
    var name: String
    var summary: String
    var customInstructions: String
    var workspaceFolder: String
    var iconName: String
    var accentHex: String
    var isPinned: Bool
    let createdAt: Date
    var updatedAt: Date

    init(
        id: UUID = UUID(),
        name: String,
        summary: String = "",
        customInstructions: String = "",
        workspaceFolder: String = "",
        iconName: String = "folder.badge.gearshape",
        accentHex: String = "#00F7FF",
        isPinned: Bool = false,
        createdAt: Date = Date(),
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.name = name
        self.summary = summary
        self.customInstructions = customInstructions
        self.workspaceFolder = workspaceFolder
        self.iconName = iconName
        self.accentHex = accentHex
        self.isPinned = isPinned
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
}

struct ChatThread: Identifiable, Codable, Equatable, Sendable {
    let id: UUID
    var projectID: UUID?
    var title: String
    var messages: [ChatMessage]
    var isPinned: Bool
    let createdAt: Date
    var updatedAt: Date

    init(
        id: UUID = UUID(),
        projectID: UUID? = nil,
        title: String = "New Session",
        messages: [ChatMessage] = [],
        isPinned: Bool = false,
        createdAt: Date = Date(),
        updatedAt: Date = Date()
    ) {
        self.id = id
        self.projectID = projectID
        self.title = title
        self.messages = messages
        self.isPinned = isPinned
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }
}
