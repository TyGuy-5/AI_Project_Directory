import Foundation

struct ToolResult: Sendable {
    let success: Bool
    let output: String
    let error: String?

    init(success: Bool, output: String, error: String? = nil) {
        self.success = success
        self.output = output
        self.error = error
    }
}

@MainActor
protocol JarvisTool {
    var name: String { get }
    var description: String { get }
    var usage: String { get }
    func execute(args: String) async -> ToolResult
}

@MainActor
final class ToolRegistry {
    private var tools: [String: any JarvisTool] = [:]
    private var orderedNames: [String] = []

    func register(_ tool: any JarvisTool) {
        if tools[tool.name] == nil {
            orderedNames.append(tool.name)
        }
        tools[tool.name] = tool
    }

    func get(_ name: String) -> (any JarvisTool)? {
        tools[name.lowercased()]
    }

    func listTools() -> [any JarvisTool] {
        orderedNames.compactMap { tools[$0] }
    }

    func helpText() -> String {
        var lines = ["Available offline subsystems and directives:"]
        for tool in listTools() {
            lines.append("  /\(tool.name) — \(tool.description)")
        }
        lines.append("  /help — Show this command directory")
        lines.append("  /clear — Clear active conversation buffer")
        return lines.joined(separator: "\n")
    }
}
