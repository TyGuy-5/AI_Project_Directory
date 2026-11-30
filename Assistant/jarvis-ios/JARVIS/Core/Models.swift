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
