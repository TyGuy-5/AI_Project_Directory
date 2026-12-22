import Foundation
import UIKit

// MARK: - Persistence Helpers

private enum VorssaintStore {
    static func dir(root: URL) -> URL {
        let d = root.appendingPathComponent("Vorssaint", isDirectory: true)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }

    static func loadJSON<T: Decodable>(_ type: T.Type, from url: URL, fallback: T) -> T {
        guard let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode(type, from: data) else {
            return fallback
        }
        return decoded
    }

    static func saveJSON<T: Encodable>(_ value: T, to url: URL) {
        if let data = try? JSONEncoder().encode(value) {
            try? data.write(to: url, options: .atomic)
        }
    }
}

private struct ClipEntry: Codable {
    let text: String
    var pinned: Bool
    let timestamp: Date
}

private struct ShelfItem: Codable {
    let item: String
    let kind: String
    let timestamp: Date
}

// MARK: - 1. Clipboard History & Auto-Clear (/cliphist)

@MainActor
struct VorssaintClipHistoryTool: JarvisTool {
    let name = "cliphist"
    let description = "Local clipboard history: save, search, pin, paste, or auto-clear"
    let usage = "/cliphist [list|save|search <q>|pin <idx>|paste <idx>|clear|autoclear <sec>]"
    let workspaceRoot: URL

    private static var clearTask: Task<Void, Never>?

    private var fileURL: URL {
        VorssaintStore.dir(root: workspaceRoot).appendingPathComponent("clipboard_history.json")
    }

    func execute(args: String) async -> ToolResult {
        let parts = args.trimmingCharacters(in: .whitespacesAndNewlines)
            .split(separator: " ", maxSplits: 1, omittingEmptySubsequences: true)
        let sub = parts.first.map { String($0).lowercased() } ?? "list"
        let rest = parts.count > 1 ? String(parts[1]).trimmingCharacters(in: .whitespacesAndNewlines) : ""

        var entries = VorssaintStore.loadJSON([ClipEntry].self, from: fileURL, fallback: [])

        switch sub {
        case "save":
            let text = rest.isEmpty ? (UIPasteboard.general.string ?? "") : rest
            guard !text.isEmpty else {
                return ToolResult(success: false, output: "", error: "Clipboard is empty.")
            }
            entries.removeAll { $0.text == text }
            entries.insert(ClipEntry(text: text, pinned: false, timestamp: Date()), at: 0)
            if entries.count > 100 { entries = Array(entries.prefix(100)) }
            VorssaintStore.saveJSON(entries, to: fileURL)
            return ToolResult(success: true, output: "Saved to clipboard history (\(text.count) chars).")

        case "search":
            guard !rest.isEmpty else {
                return ToolResult(success: false, output: "", error: "Usage: /cliphist search <query>")
            }
            let matches = entries.enumerated().filter { $0.element.text.localizedCaseInsensitiveContains(rest) }
            if matches.isEmpty {
                return ToolResult(success: true, output: "No clipboard entries matching '\(rest)'.")
            }
            let lines = matches.prefix(15).map { idx, e in
                let pin = e.pinned ? "📌 " : ""
                let preview = e.text.replacingOccurrences(of: "\n", with: " ").prefix(75)
                return "  [\(idx + 1)] \(pin)\(preview)"
            }
            return ToolResult(success: true, output: "Clipboard matches:\n" + lines.joined(separator: "\n"))

        case "pin":
            guard let idx = Int(rest), idx >= 1, idx <= entries.count else {
                return ToolResult(success: false, output: "", error: "Invalid entry index.")
            }
            entries[idx - 1].pinned.toggle()
            VorssaintStore.saveJSON(entries, to: fileURL)
            return ToolResult(success: true, output: "Entry [\(idx)] \(entries[idx - 1].pinned ? "pinned" : "unpinned").")

        case "paste":
            guard let idx = Int(rest), idx >= 1, idx <= entries.count else {
                return ToolResult(success: false, output: "", error: "Invalid entry index.")
            }
            let text = entries[idx - 1].text
            UIPasteboard.general.string = text
            return ToolResult(success: true, output: "Copied entry [\(idx)] to clipboard:\n\(String(text.prefix(200)))")

        case "clear":
            let pinned = entries.filter { $0.pinned }
            VorssaintStore.saveJSON(pinned, to: fileURL)
            UIPasteboard.general.string = ""
            return ToolResult(success: true, output: "Cleared system clipboard and unpinned history (\(pinned.count) pinned kept).")

        case "autoclear":
            guard let sec = Int(rest), sec > 0 else {
                return ToolResult(success: false, output: "", error: "Usage: /cliphist autoclear <seconds>")
            }
            Self.clearTask?.cancel()
            Self.clearTask = Task { @MainActor in
                try? await Task.sleep(nanoseconds: UInt64(sec) * 1_000_000_000)
                guard !Task.isCancelled else { return }
                UIPasteboard.general.string = ""
            }
            return ToolResult(success: true, output: "System clipboard will auto-clear in \(sec)s (saved history preserved).")

        default:
            if entries.isEmpty {
                return ToolResult(success: true, output: "Clipboard history is empty. Use `/cliphist save` to capture current clipboard.")
            }
            let lines = entries.prefix(15).enumerated().map { idx, e in
                let pin = e.pinned ? "📌 " : ""
                let preview = e.text.replacingOccurrences(of: "\n", with: " ").prefix(75)
                return "  [\(idx + 1)] \(pin)\(preview)"
            }
            return ToolResult(success: true, output: "Clipboard History (\(entries.count) entries):\n" + lines.joined(separator: "\n"))
        }
    }
}

// MARK: - 2. Text Snippets (/snippet)

@MainActor
struct VorssaintSnippetTool: JarvisTool {
    let name = "snippet"
    let description = "Text snippets with {{date}}, {{time}}, and {{clipboard}} expansion"
    let usage = "/snippet [list|add <trigger>=<text>|del <trigger>|expand <trigger>]"
    let workspaceRoot: URL

    private var fileURL: URL {
        VorssaintStore.dir(root: workspaceRoot).appendingPathComponent("snippets.json")
    }

    private func expandVars(_ text: String) -> String {
        let now = Date()
        let df = DateFormatter()
        df.dateFormat = "yyyy-MM-dd"
        let tf = DateFormatter()
        tf.dateFormat = "HH:mm:ss"
        let dtf = DateFormatter()
        dtf.dateFormat = "yyyy-MM-dd HH:mm:ss"
        return text
            .replacingOccurrences(of: "{{date}}", with: df.string(from: now))
            .replacingOccurrences(of: "{{time}}", with: tf.string(from: now))
            .replacingOccurrences(of: "{{datetime}}", with: dtf.string(from: now))
            .replacingOccurrences(of: "{{clipboard}}", with: UIPasteboard.general.string ?? "")
    }

    func execute(args: String) async -> ToolResult {
        let parts = args.trimmingCharacters(in: .whitespacesAndNewlines)
            .split(separator: " ", maxSplits: 1, omittingEmptySubsequences: true)
        let sub = parts.first.map { String($0).lowercased() } ?? "list"
        let rest = parts.count > 1 ? String(parts[1]).trimmingCharacters(in: .whitespacesAndNewlines) : ""

        var snippets = VorssaintStore.loadJSON([String: String].self, from: fileURL, fallback: [:])

        switch sub {
        case "add":
            guard let eq = rest.firstIndex(of: "=") else {
                return ToolResult(success: false, output: "", error: "Usage: /snippet add <trigger>=<text>")
            }
            let trig = String(rest[..<eq]).trimmingCharacters(in: .whitespaces)
            let val = String(rest[rest.index(after: eq)...]).trimmingCharacters(in: .whitespaces)
            snippets[trig] = val
            VorssaintStore.saveJSON(snippets, to: fileURL)
            return ToolResult(success: true, output: "Snippet '\(trig)' saved.")

        case "del":
            guard snippets.removeValue(forKey: rest) != nil else {
                return ToolResult(success: false, output: "", error: "Snippet '\(rest)' not found.")
            }
            VorssaintStore.saveJSON(snippets, to: fileURL)
            return ToolResult(success: true, output: "Snippet '\(rest)' deleted.")

        case "expand":
            guard let raw = snippets[rest] else {
                return ToolResult(success: false, output: "", error: "Snippet '\(rest)' not found.")
            }
            let expanded = expandVars(raw)
            UIPasteboard.general.string = expanded
            return ToolResult(success: true, output: "Expanded '\(rest)' (copied to clipboard):\n\(expanded)")

        default:
            if snippets.isEmpty {
                return ToolResult(success: true, output: "No snippets saved. Add one with `/snippet add sig=Best, Tyler ({{date}})`.")
            }
            let lines = snippets.keys.sorted().map { "• \($0) → \(snippets[$0] ?? "")" }
            return ToolResult(success: true, output: "Saved Snippets:\n" + lines.joined(separator: "\n"))
        }
    }
}

// MARK: - 3. Clean URL (/cleanurl)

@MainActor
struct VorssaintCleanURLTool: JarvisTool {
    let name = "cleanurl"
    let description = "Strip tracking parameters (utm_*, fbclid, gclid, si, etc.) from URLs"
    let usage = "/cleanurl [url]"

    private static let trackingKeys: Set<String> = [
        "fbclid", "gclid", "dclid", "msclkid", "mc_cid", "mc_eid", "igshid",
        "igsh", "si", "ref", "ref_src", "ref_url", "yclid", "_hsenc", "_hsmi",
        "mkt_tok", "vero_id", "oly_anon_id", "oly_enc_id", "spm", "wickedid"
    ]

    func execute(args: String) async -> ToolResult {
        let raw = args.trimmingCharacters(in: .whitespacesAndNewlines)
        let target = raw.isEmpty ? (UIPasteboard.general.string ?? "").trimmingCharacters(in: .whitespacesAndNewlines) : raw
        guard var comps = URLComponents(string: target), comps.scheme == "http" || comps.scheme == "https" else {
            return ToolResult(success: false, output: "", error: "Provide a valid http/https URL or copy one to clipboard.")
        }
        let original = comps.queryItems ?? []
        let kept = original.filter { item in
            let k = item.name.lowercased()
            return !k.hasPrefix("utm_") && !Self.trackingKeys.contains(k)
        }
        comps.queryItems = kept.isEmpty ? nil : kept
        guard let cleaned = comps.string else {
            return ToolResult(success: false, output: "", error: "Failed to reconstruct URL.")
        }
        UIPasteboard.general.string = cleaned
        return ToolResult(success: true, output: "Cleaned URL (removed \(original.count - kept.count) tracking params, copied to clipboard):\n\(cleaned)")
    }
}

// MARK: - 4. Staging Shelf (/shelf)

@MainActor
struct VorssaintShelfTool: JarvisTool {
    let name = "shelf"
    let description = "Park text, links, and file paths on a persistent staging shelf"
    let usage = "/shelf [list|add <item>|remove <idx>|clear]"
    let workspaceRoot: URL

    private var fileURL: URL {
        VorssaintStore.dir(root: workspaceRoot).appendingPathComponent("shelf.json")
    }

    func execute(args: String) async -> ToolResult {
        let parts = args.trimmingCharacters(in: .whitespacesAndNewlines)
            .split(separator: " ", maxSplits: 1, omittingEmptySubsequences: true)
        let sub = parts.first.map { String($0).lowercased() } ?? "list"
        let rest = parts.count > 1 ? String(parts[1]).trimmingCharacters(in: .whitespacesAndNewlines) : ""
        var items = VorssaintStore.loadJSON([ShelfItem].self, from: fileURL, fallback: [])

        switch sub {
        case "add":
            guard !rest.isEmpty else {
                return ToolResult(success: false, output: "", error: "Usage: /shelf add <text|url|path>")
            }
            let kind = rest.hasPrefix("http://") || rest.hasPrefix("https://") ? "link" : "note"
            items.append(ShelfItem(item: rest, kind: kind, timestamp: Date()))
            VorssaintStore.saveJSON(items, to: fileURL)
            return ToolResult(success: true, output: "Parked \(kind) on shelf (#\(items.count)).")

        case "remove":
            guard let idx = Int(rest), idx >= 1, idx <= items.count else {
                return ToolResult(success: false, output: "", error: "Invalid shelf index.")
            }
            let removed = items.remove(at: idx - 1)
            VorssaintStore.saveJSON(items, to: fileURL)
            return ToolResult(success: true, output: "Removed from shelf: \(removed.item)")

        case "clear":
            VorssaintStore.saveJSON([ShelfItem](), to: fileURL)
            return ToolResult(success: true, output: "Shelf cleared.")

        default:
            if items.isEmpty {
                return ToolResult(success: true, output: "Shelf is empty. Add items with `/shelf add <text|url>`.")
            }
            let lines = items.enumerated().map { "  [\($0.offset + 1)] (\($0.element.kind)) \($0.element.item)" }
            return ToolResult(success: true, output: "Staging Shelf (\(items.count) items):\n" + lines.joined(separator: "\n"))
        }
    }
}

// MARK: - 5. Scratchpad (/scratch)

@MainActor
struct VorssaintScratchpadTool: JarvisTool {
    let name = "scratch"
    let description = "Multi-tab autosaved Markdown scratchpad"
    let usage = "/scratch [list|read <tab>|write <tab> <text>|del <tab>]"
    let workspaceRoot: URL

    private var scratchDir: URL {
        let d = VorssaintStore.dir(root: workspaceRoot).appendingPathComponent("Scratchpad", isDirectory: true)
        try? FileManager.default.createDirectory(at: d, withIntermediateDirectories: true)
        return d
    }

    func execute(args: String) async -> ToolResult {
        let parts = args.trimmingCharacters(in: .whitespacesAndNewlines)
            .split(separator: " ", maxSplits: 2, omittingEmptySubsequences: true)
        let sub = parts.first.map { String($0).lowercased() } ?? "list"

        if sub == "list" {
            let files = (try? FileManager.default.contentsOfDirectory(at: scratchDir, includingPropertiesForKeys: nil)) ?? []
            let tabs = files.filter { $0.pathExtension == "md" }.map { $0.deletingPathExtension().lastPathComponent }.sorted()
            if tabs.isEmpty {
                return ToolResult(success: true, output: "No scratchpad tabs yet. Create one with `/scratch write main Hello`.")
            }
            return ToolResult(success: true, output: "Scratchpad Tabs:\n" + tabs.map { "• \($0)" }.joined(separator: "\n"))
        }

        guard parts.count >= 2 else {
            return ToolResult(success: false, output: "", error: "Usage: \(usage)")
        }
        let safeTab = String(parts[1]).replacingOccurrences(of: "/", with: "_")
        let file = scratchDir.appendingPathComponent("\(safeTab).md")

        switch sub {
        case "read":
            guard let text = try? String(contentsOf: file, encoding: .utf8) else {
                return ToolResult(success: false, output: "", error: "Tab '\(safeTab)' not found.")
            }
            return ToolResult(success: true, output: "── Scratchpad: \(safeTab) ──\n\(text)")

        case "write":
            guard parts.count >= 3 else {
                return ToolResult(success: false, output: "", error: "Usage: /scratch write <tab> <text>")
            }
            let existing = (try? String(contentsOf: file, encoding: .utf8)) ?? ""
            let updated = existing.isEmpty ? String(parts[2]) : "\(existing)\n\(parts[2])"
            try? updated.write(to: file, atomically: true, encoding: .utf8)
            return ToolResult(success: true, output: "Saved to scratchpad tab '\(safeTab)'.")

        case "del":
            if FileManager.default.fileExists(atPath: file.path) {
                try? FileManager.default.removeItem(at: file)
                return ToolResult(success: true, output: "Deleted scratchpad tab '\(safeTab)'.")
            }
            return ToolResult(success: false, output: "", error: "Tab '\(safeTab)' not found.")

        default:
            return ToolResult(success: false, output: "", error: "Usage: \(usage)")
        }
    }
}

// MARK: - 6. Unit Converter (/convert)

@MainActor
struct VorssaintUnitConvertTool: JarvisTool {
    let name = "convert"
    let description = "Convert units (length, mass, temperature, data, time)"
    let usage = "/convert <value> <from> to <to>"

    private static let factors: [String: (cat: String, factor: Double)] = [
        "m": ("len", 1.0), "km": ("len", 1000.0), "cm": ("len", 0.01), "mm": ("len", 0.001),
        "mi": ("len", 1609.344), "yd": ("len", 0.9144), "ft": ("len", 0.3048), "in": ("len", 0.0254),
        "kg": ("mass", 1.0), "g": ("mass", 0.001), "mg": ("mass", 1e-6),
        "lb": ("mass", 0.45359237), "oz": ("mass", 0.0283495231),
        "b": ("data", 1.0), "kb": ("data", 1024.0), "mb": ("data", pow(1024.0, 2)),
        "gb": ("data", pow(1024.0, 3)), "tb": ("data", pow(1024.0, 4)),
        "s": ("time", 1.0), "ms": ("time", 0.001), "min": ("time", 60.0),
        "h": ("time", 3600.0), "hr": ("time", 3600.0), "d": ("time", 86400.0)
    ]

    func execute(args: String) async -> ToolResult {
        let pattern = #"^\s*(-?\d+(?:\.\d+)?)\s*([a-zA-Z]+)\s+(?:to|in)\s+([a-zA-Z]+)\s*$"#
        guard let regex = try? NSRegularExpression(pattern: pattern),
              let match = regex.firstMatch(in: args, range: NSRange(args.startIndex..., in: args)),
              let r1 = Range(match.range(at: 1), in: args),
              let r2 = Range(match.range(at: 2), in: args),
              let r3 = Range(match.range(at: 3), in: args),
              let val = Double(args[r1]) else {
            return ToolResult(success: false, output: "", error: "Usage: \(usage)")
        }

        let src = String(args[r2]).lowercased()
        let dst = String(args[r3]).lowercased()

        if ["c", "f", "k"].contains(src) && ["c", "f", "k"].contains(dst) {
            let c = src == "c" ? val : (src == "f" ? (val - 32) * 5 / 9 : val - 273.15)
            let out = dst == "c" ? c : (dst == "f" ? c * 9 / 5 + 32 : c + 273.15)
            return ToolResult(success: true, output: String(format: "%g °%@ = %.4g °%@", val, src.uppercased(), out, dst.uppercased()))
        }

        guard let s = Self.factors[src], let d = Self.factors[dst] else {
            return ToolResult(success: false, output: "", error: "Unsupported units: \(src) → \(dst)")
        }
        guard s.cat == d.cat else {
            return ToolResult(success: false, output: "", error: "Cannot convert \(s.cat) (\(src)) to \(d.cat) (\(dst)).")
        }
        let out = val * s.factor / d.factor
        return ToolResult(success: true, output: String(format: "%g %@ = %.6g %@", val, src, out, dst))
    }
}

// MARK: - 7. Color Converter (/color)

@MainActor
struct VorssaintColorTool: JarvisTool {
    let name = "color"
    let description = "Convert colors between HEX, RGB, HSL, and SwiftUI Color"
    let usage = "/color <#RRGGBB | r,g,b>"

    func execute(args: String) async -> ToolResult {
        let raw = args.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !raw.isEmpty else {
            return ToolResult(success: false, output: "", error: "Usage: \(usage)")
        }

        let r: Int, g: Int, b: Int
        let hexClean = raw.hasPrefix("#") ? String(raw.dropFirst()) : raw
        if hexClean.count == 6, let val = Int(hexClean, radix: 16) {
            r = (val >> 16) & 0xFF
            g = (val >> 8) & 0xFF
            b = val & 0xFF
        } else {
            let comps = raw.split(separator: ",").compactMap { Int($0.trimmingCharacters(in: .whitespaces)) }
            guard comps.count == 3 else {
                return ToolResult(success: false, output: "", error: "Usage: \(usage)")
            }
            r = max(0, min(255, comps[0]))
            g = max(0, min(255, comps[1]))
            b = max(0, min(255, comps[2]))
        }

        let rf = Double(r) / 255.0, gf = Double(g) / 255.0, bf = Double(b) / 255.0
        let mx = max(rf, gf, bf), mn = min(rf, gf, bf)
        let l = (mx + mn) / 2.0
        var h = 0.0, s = 0.0
        if mx != mn {
            let d = mx - mn
            s = l > 0.5 ? d / (2.0 - mx - mn) : d / (mx + mn)
            if mx == rf { h = (gf - bf) / d + (gf < bf ? 6 : 0) }
            else if mx == gf { h = (bf - rf) / d + 2 }
            else { h = (rf - gf) / d + 4 }
            h /= 6.0
        }

        let hexStr = String(format: "#%02X%02X%02X", r, g, b)
        let out = [
            "── Color: \(hexStr) ──",
            "• HEX:     \(hexStr)",
            "• RGB:     rgb(\(r), \(g), \(b))",
            "• HSL:     hsl(\(Int(round(h * 360))), \(Int(round(s * 100)))%, \(Int(round(l * 100)))%)",
            String(format: "• SwiftUI: Color(red: %.3f, green: %.3f, blue: %.3f)", rf, gf, bf)
        ].joined(separator: "\n")
        return ToolResult(success: true, output: out)
    }
}

// MARK: - 8. Keep Awake (/awake)

@MainActor
struct VorssaintKeepAwakeTool: JarvisTool {
    let name = "awake"
    let description = "Prevent iPhone screen sleep via idle timer (on [minutes], off, status)"
    let usage = "/awake [on [minutes]|off|status]"

    private static var timerTask: Task<Void, Never>?

    func execute(args: String) async -> ToolResult {
        let parts = args.trimmingCharacters(in: .whitespacesAndNewlines)
            .lowercased()
            .split(separator: " ", omittingEmptySubsequences: true)
            .map(String.init)
        let sub = parts.first ?? "status"

        switch sub {
        case "off":
            Self.timerTask?.cancel()
            UIApplication.shared.isIdleTimerDisabled = false
            return ToolResult(success: true, output: "Keep-awake disabled (auto-lock restored).")

        case "on":
            Self.timerTask?.cancel()
            UIApplication.shared.isIdleTimerDisabled = true
            if parts.count > 1, let mins = Int(parts[1]), mins > 0 {
                Self.timerTask = Task { @MainActor in
                    try? await Task.sleep(nanoseconds: UInt64(mins) * 60 * 1_000_000_000)
                    guard !Task.isCancelled else { return }
                    UIApplication.shared.isIdleTimerDisabled = false
                }
                return ToolResult(success: true, output: "Keep-awake enabled for \(mins) minutes.")
            }
            return ToolResult(success: true, output: "Keep-awake enabled indefinitely while J.A.R.V.I.S. is in foreground.")

        default:
            let active = UIApplication.shared.isIdleTimerDisabled
            return ToolResult(success: true, output: "Keep-awake status: \(active ? "ACTIVE" : "INACTIVE")")
        }
    }
}

// MARK: - 9. System Threshold Alerts (/alerts)

@MainActor
struct VorssaintAlertsTool: JarvisTool {
    let name = "alerts"
    let description = "Check battery, thermal state, CPU, RAM, and free disk space against alert thresholds"
    let usage = "/alerts"
    let suite: SensorSuiteCoordinator

    func execute(args: String) async -> ToolResult {
        var alerts: [String] = []
        let p = suite.power
        let r = suite.sysRadio

        if p.batteryPercent > 0 && p.batteryPercent <= 20 && !p.isChargingOrFull {
            alerts.append("⚠ Low Battery: \(p.batteryPercent)%")
        }
        if p.thermalLevelIndex >= 2 {
            alerts.append("⚠ Elevated Thermal State: \(p.thermalStateText)")
        }
        if r.totalCPUPct >= 85.0 {
            alerts.append(String(format: "⚠ Sustained High CPU: %.1f%%", r.totalCPUPct))
        }
        if r.freeStorageGB > 0 && r.freeStorageGB < 10.0 {
            alerts.append(String(format: "⚠ Low Storage Space: %.1f GB free", r.freeStorageGB))
        }

        var lines = ["── iPhone Hardware Alerts ──"]
        lines.append(contentsOf: alerts.isEmpty ? ["✓ All thresholds nominal (Battery, Thermal, CPU, Storage)."] : alerts)
        lines.append(String(format: "• Battery: %d%% (%@) | Thermal: %@", p.batteryPercent, p.batteryStateText, p.thermalStateText))
        lines.append(String(format: "• CPU: %.1f%% | RAM: %.2f/%.2f GB | Free Disk: %.1f GB", r.totalCPUPct, r.ramUsedGB, r.ramTotalGB, r.freeStorageGB))
        return ToolResult(success: true, output: lines.joined(separator: "\n"))
    }
}

// MARK: - 10. Vorssaint Platform Parity Overview (/vorssaint)

@MainActor
struct VorssaintOverviewTool: JarvisTool {
    let name = "vorssaint"
    let description = "Show active Vorssaint utilities on iOS and macOS counterpart capabilities"
    let usage = "/vorssaint"

    func execute(args: String) async -> ToolResult {
        let text = """
        ── Vorssaint Utility Suite (iOS) ──
        Active on iOS:
        • /cliphist  — Clipboard history, pinning, search & auto-clear
        • /snippet   — Text snippets with {{date}}, {{time}}, {{clipboard}}
        • /cleanurl  — Strip tracking query parameters from URLs
        • /shelf     — Persistent staging shelf for links & notes
        • /scratch   — Multi-tab Markdown scratchpad
        • /convert   — Unit converter (length, mass, temp, data, time)
        • /color     — Color converter (HEX, RGB, HSL, SwiftUI)
        • /awake     — Keep screen awake toggle & timer
        • /alerts    — Battery, thermal, CPU & storage threshold alerts
        • /sensors   — Grounded iPhone 15 Pro hardware telemetry

        macOS-only (available in Assistant/jarvis CLI & Web HUD; blocked by iOS sandbox):
        • /mic, /output, /ports, /brew, /clean, /uninstall, /toggle, /quitapps, /media, /agents
        """
        return ToolResult(success: true, output: text)
    }
}
