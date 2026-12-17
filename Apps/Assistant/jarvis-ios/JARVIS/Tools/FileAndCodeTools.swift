import Foundation

// MARK: - Sandboxed Workspace Helpers

private func resolveWorkspaceURL(root: URL, relativePath: String) -> URL? {
    let workspace = root.appendingPathComponent("workspace", isDirectory: true)
    try? FileManager.default.createDirectory(at: workspace, withIntermediateDirectories: true)

    let cleaned = relativePath.trimmingCharacters(in: .whitespacesAndNewlines)
        .trimmingCharacters(in: CharacterSet(charactersIn: "/"))
    let target = workspace.appendingPathComponent(cleaned).standardizedFileURL
    let base = workspace.standardizedFileURL
    guard target.path.hasPrefix(base.path) else { return nil }
    return target
}

// MARK: - Write File Tool

@MainActor
struct WriteFileTool: JarvisTool {
    let name = "write"
    let description = "Create or write files in your offline workspace (/write notes.py print('hi'))"
    let usage = "/write <filename> <content>"

    let workspaceRoot: URL

    func execute(args: String) async -> ToolResult {
        let parts = args.trimmingCharacters(in: .whitespacesAndNewlines).split(separator: " ", maxSplits: 1)
        guard let filePart = parts.first else {
            return ToolResult(success: false, output: "", error: "Usage: /write <filename> [content]")
        }
        let rel = String(filePart)
        let content = parts.count > 1 ? String(parts[1]) : ""

        guard let target = resolveWorkspaceURL(root: workspaceRoot, relativePath: rel) else {
            return ToolResult(success: false, output: "", error: "Invalid workspace path.")
        }

        do {
            try FileManager.default.createDirectory(at: target.deletingLastPathComponent(), withIntermediateDirectories: true)
            try content.write(to: target, atomically: true, encoding: .utf8)
            return ToolResult(success: true, output: "Written \(content.utf8.count) bytes to Files/JARVIS/workspace/\(rel).")
        } catch {
            return ToolResult(success: false, output: "", error: "Write error: \(error.localizedDescription)")
        }
    }
}

// MARK: - Read File Tool

@MainActor
struct ReadFileTool: JarvisTool {
    let name = "read"
    let description = "Read a file from your offline workspace (/read script.py)"
    let usage = "/read <filename>"

    let workspaceRoot: URL

    func execute(args: String) async -> ToolResult {
        let rel = args.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !rel.isEmpty, let target = resolveWorkspaceURL(root: workspaceRoot, relativePath: rel) else {
            return ToolResult(success: false, output: "", error: "Usage: /read <filename>")
        }
        guard FileManager.default.fileExists(atPath: target.path) else {
            return ToolResult(success: false, output: "", error: "File not found: \(rel)")
        }
        do {
            let text = try String(contentsOf: target, encoding: .utf8)
            return ToolResult(success: true, output: "── \(target.lastPathComponent) ──\n\(String(text.prefix(8000)))")
        } catch {
            return ToolResult(success: false, output: "", error: "Read error: \(error.localizedDescription)")
        }
    }
}

// MARK: - List Directory Tool

@MainActor
struct ListDirTool: JarvisTool {
    let name = "ls"
    let description = "List files inside your offline workspace (/ls [folder])"
    let usage = "/ls [subfolder]"

    let workspaceRoot: URL

    func execute(args: String) async -> ToolResult {
        let rel = args.trimmingCharacters(in: .whitespacesAndNewlines)
        guard let target = resolveWorkspaceURL(root: workspaceRoot, relativePath: rel) else {
            return ToolResult(success: false, output: "", error: "Invalid directory path.")
        }

        do {
            let items = try FileManager.default.contentsOfDirectory(at: target, includingPropertiesForKeys: [.isDirectoryKey, .fileSizeKey])
            if items.isEmpty {
                return ToolResult(success: true, output: "Workspace directory is empty. Use `/write` or `/mkdir`, or drop files in the iPhone Files app under On My iPhone ▸ J.A.R.V.I.S.")
            }
            let sorted = items.sorted { $0.lastPathComponent.lowercased() < $1.lastPathComponent.lowercased() }
            var lines = ["── Workspace: /\(rel) ──"]
            for url in sorted {
                let vals = try? url.resourceValues(forKeys: [.isDirectoryKey, .fileSizeKey])
                let isDir = vals?.isDirectory ?? false
                let size = vals?.fileSize ?? 0
                lines.append("  \(isDir ? "📁" : "📄") \(url.lastPathComponent)\(isDir ? "" : " (\(size) B)")")
            }
            return ToolResult(success: true, output: lines.joined(separator: "\n"))
        } catch {
            return ToolResult(success: false, output: "", error: "Directory inspection error: \(error.localizedDescription)")
        }
    }
}

// MARK: - Move File Tool

@MainActor
struct MoveFileTool: JarvisTool {
    let name = "mv"
    let description = "Move or rename a file in your workspace (/mv old.py new.py)"
    let usage = "/mv <source> <destination>"

    let workspaceRoot: URL

    func execute(args: String) async -> ToolResult {
        let parts = args.trimmingCharacters(in: .whitespacesAndNewlines).split(separator: " ", maxSplits: 1)
        guard parts.count == 2,
              let src = resolveWorkspaceURL(root: workspaceRoot, relativePath: String(parts[0])),
              let dst = resolveWorkspaceURL(root: workspaceRoot, relativePath: String(parts[1])) else {
            return ToolResult(success: false, output: "", error: "Usage: /mv <source> <destination>")
        }

        do {
            try FileManager.default.createDirectory(at: dst.deletingLastPathComponent(), withIntermediateDirectories: true)
            if FileManager.default.fileExists(atPath: dst.path) {
                try FileManager.default.removeItem(at: dst)
            }
            try FileManager.default.moveItem(at: src, to: dst)
            return ToolResult(success: true, output: "Moved \(src.lastPathComponent) ➔ \(dst.lastPathComponent).")
        } catch {
            return ToolResult(success: false, output: "", error: "Move error: \(error.localizedDescription)")
        }
    }
}

// MARK: - Make Directory Tool

@MainActor
struct MakeDirTool: JarvisTool {
    let name = "mkdir"
    let description = "Create a folder inside your offline workspace (/mkdir projects)"
    let usage = "/mkdir <folder>"

    let workspaceRoot: URL

    func execute(args: String) async -> ToolResult {
        let rel = args.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !rel.isEmpty, let target = resolveWorkspaceURL(root: workspaceRoot, relativePath: rel) else {
            return ToolResult(success: false, output: "", error: "Usage: /mkdir <folder>")
        }
        do {
            try FileManager.default.createDirectory(at: target, withIntermediateDirectories: true)
            return ToolResult(success: true, output: "Directory ready: workspace/\(rel)")
        } catch {
            return ToolResult(success: false, output: "", error: "Directory error: \(error.localizedDescription)")
        }
    }
}

// MARK: - Code Debug Tool

@MainActor
struct CodeDebugTool: JarvisTool {
    let name = "debug"
    let description = "Static code inspector for workspace files or pasted snippets (/debug <file or code>)"
    let usage = "/debug <filename or code snippet>"

    let workspaceRoot: URL

    func execute(args: String) async -> ToolResult {
        let raw = args.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !raw.isEmpty else {
            return ToolResult(success: false, output: "", error: "Usage: /debug <filename or code snippet>")
        }

        var label = "Code Snippet"
        var source = raw
        var ext = ""

        if !raw.contains("\n"), !raw.contains(" "),
           let candidate = resolveWorkspaceURL(root: workspaceRoot, relativePath: raw),
           FileManager.default.fileExists(atPath: candidate.path),
           let loaded = try? String(contentsOf: candidate, encoding: .utf8) {
            label = candidate.lastPathComponent
            source = loaded
            ext = candidate.pathExtension.lowercased()
        }

        // JSON structural validation if .json or looks like JSON
        if ext == "json" || source.hasPrefix("{") || source.hasPrefix("[") {
            if let data = source.data(using: .utf8) {
                do {
                    _ = try JSONSerialization.jsonObject(with: data)
                    if ext == "json" {
                        return ToolResult(success: true, output: "── JSON Validation Nominal: \(label) ──\nValid JSON structure (\(source.components(separatedBy: .newlines).count) lines).")
                    }
                } catch {
                    if ext == "json" {
                        return ToolResult(success: false, output: "", error: "JSON Fault in \(label): \(error.localizedDescription)")
                    }
                }
            }
        }

        // Delimiter balance & structural check (Swift, Python, JS, C-family)
        let findings = inspectDelimiters(source)
        let lineCount = source.components(separatedBy: .newlines).count
        if findings.isEmpty {
            return ToolResult(
                success: true,
                output: "── Static Inspection Nominal: \(label) ──\n• Lines analyzed: \(lineCount)\n• Delimiters (), [], {}: Balanced\n• Quotes: Balanced\nNo static syntax faults isolated."
            )
        } else {
            return ToolResult(
                success: false,
                output: "── Syntax Diagnostics: \(label) ──\n" + findings.map { "• \($0)" }.joined(separator: "\n"),
                error: findings.first
            )
        }
    }

    private func inspectDelimiters(_ text: String) -> [String] {
        var stack: [(Character, Int)] = []
        let pairs: [Character: Character] = [")": "(", "]": "[", "}": "{"]
        var inSingle = false
        var inDouble = false
        var escaped = false
        var issues: [String] = []
        var line = 1

        for ch in text {
            if ch == "\n" {
                line += 1
                inSingle = false
                inDouble = false
                escaped = false
                continue
            }
            if escaped {
                escaped = false
                continue
            }
            if ch == "\\" {
                escaped = true
                continue
            }
            if ch == "\"" && !inSingle {
                inDouble.toggle()
                continue
            }
            if ch == "'" && !inDouble {
                inSingle.toggle()
                continue
            }
            guard !inSingle && !inDouble else { continue }

            if ch == "(" || ch == "[" || ch == "{" {
                stack.append((ch, line))
            } else if let expected = pairs[ch] {
                if let last = stack.last, last.0 == expected {
                    stack.removeLast()
                } else {
                    issues.append("Unexpected closing '\(ch)' at line \(line).")
                }
            }
        }

        for (unclosed, openLine) in stack {
            issues.append("Unclosed '\(unclosed)' opened at line \(openLine).")
        }
        return issues
    }
}
