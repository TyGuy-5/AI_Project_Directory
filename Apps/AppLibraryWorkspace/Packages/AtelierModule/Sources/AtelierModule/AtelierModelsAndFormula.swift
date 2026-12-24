import SwiftUI
import Foundation

// MARK: - Tool Registry

enum AtelierTool: String, CaseIterable, Identifiable {
    case docs = "Atelier Docs"
    case sheets = "Atelier Sheets"
    case slides = "Atelier Slides"
    case notes = "Atelier Notes"
    case photo = "Atelier Photo"
    case vector = "Atelier Vector"
    case pdf = "Atelier PDF"
    case audio = "Atelier Audio"

    var id: String { rawValue }

    var isOffice: Bool {
        switch self {
        case .docs, .sheets, .slides, .notes: return true
        case .photo, .vector, .pdf, .audio: return false
        }
    }

    var subtitle: String {
        switch self {
        case .docs: return "Documents, templates & export"
        case .sheets: return "Formulas, grids & CSV"
        case .slides: return "Decks & presenter mode"
        case .notes: return "Quick notes & checklists"
        case .photo: return "CoreImage filters & adjustments"
        case .vector: return "Shapes, paths & PNG export"
        case .pdf: return "Inspect, trim & share PDFs"
        case .audio: return "Voice recorder & studio"
        }
    }

    var icon: String {
        switch self {
        case .docs: return "doc.richtext.fill"
        case .sheets: return "tablecells.fill"
        case .slides: return "play.rectangle.fill"
        case .notes: return "note.text"
        case .photo: return "photo.artframe"
        case .vector: return "scribble.variable"
        case .pdf: return "doc.viewfinder.fill"
        case .audio: return "waveform.circle.fill"
        }
    }

    var accent: Color {
        switch self {
        case .docs: return .blue
        case .sheets: return .green
        case .slides: return .cyan
        case .notes: return .purple
        case .photo: return .indigo
        case .vector: return .orange
        case .pdf: return .red
        case .audio: return .mint
        }
    }
}

// MARK: - Persistent Store

struct AtelierDoc: Codable, Identifiable {
    var id = UUID()
    var title: String
    var body: String
    var updatedAt = Date()
}

struct AtelierNote: Codable, Identifiable {
    var id = UUID()
    var title: String
    var body: String
    var pinned = false
    var updatedAt = Date()
}

struct AtelierSlide: Codable, Identifiable {
    var id = UUID()
    var title: String
    var body: String
    var themeIndex: Int = 0
}

private struct AtelierSavedState: Codable {
    var docs: [AtelierDoc]
    var notes: [AtelierNote]
    var slides: [AtelierSlide]
    var sheetCells: [String: String]
}

@MainActor
final class AtelierStore: ObservableObject {
    @Published var docs: [AtelierDoc] = [] { didSet { save() } }
    @Published var notes: [AtelierNote] = [] { didSet { save() } }
    @Published var slides: [AtelierSlide] = [] { didSet { save() } }
    @Published var sheetCells: [String: String] = [:] { didSet { save() } }

    private let fileURL: URL
    private var isHydrating = true

    init() {
        let docsDir = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        self.fileURL = docsDir.appendingPathComponent("atelier_studio_v1.json")
        load()
        isHydrating = false
    }

    private func load() {
        if let data = try? Data(contentsOf: fileURL),
           let saved = try? JSONDecoder().decode(AtelierSavedState.self, from: data) {
            self.docs = saved.docs
            self.notes = saved.notes
            self.slides = saved.slides
            self.sheetCells = saved.sheetCells
            return
        }

        // Seed clean starter content
        self.docs = [
            AtelierDoc(
                title: "Project Brief",
                body: "# Atelier Studio\n\nWelcome to Atelier Docs. Write, edit, and export clean documents offline.\n\n- Native iOS performance\n- Instant word & reading-time stats\n- One-tap share & export"
            )
        ]
        self.notes = [
            AtelierNote(title: "Quick Checklist", body: "- Review budget sheet\n- Export vector logo\n- Record voiceover", pinned: true)
        ]
        self.slides = [
            AtelierSlide(title: "Atelier Studio", body: "Native Office & Creative Suite for iOS", themeIndex: 0),
            AtelierSlide(title: "Key Highlights", body: "• Offline-first documents & sheets\n• Real-time CoreImage photo lab\n• Vector canvas & PDF inspector", themeIndex: 1)
        ]
        self.sheetCells = [
            "A1": "Item", "B1": "Qty", "C1": "Price", "D1": "Total",
            "A2": "Sensors", "B2": "4", "C2": "25", "D2": "=B2*C2",
            "A3": "Batteries", "B3": "6", "C3": "15", "D3": "=B3*C3",
            "A4": "Grand Total", "D4": "=SUM(D2:D3)"
        ]
    }

    private func save() {
        guard !isHydrating else { return }
        let state = AtelierSavedState(docs: docs, notes: notes, slides: slides, sheetCells: sheetCells)
        if let data = try? JSONEncoder().encode(state) {
            try? data.write(to: fileURL, options: .atomic)
        }
    }
}

// MARK: - Safe Spreadsheet Formula Engine (with Cycle & Div-by-Zero Protection)

enum SheetFormulaEngine {
    static func colLetter(_ index: Int) -> String {
        String(UnicodeScalar(65 + max(0, min(25, index)))!)
    }

    static func evaluateCell(_ ref: String, cells: [String: String], visited: Set<String> = []) -> String {
        let key = ref.uppercased()
        if visited.contains(key) { return "#CYCLE!" }
        guard let raw = cells[key], !raw.isEmpty else { return "" }
        guard raw.hasPrefix("=") else { return raw }

        var nextVisited = visited
        nextVisited.insert(key)
        return evaluateFormula(raw, cells: cells, visited: nextVisited)
    }

    static func evaluateFormula(_ formula: String, cells: [String: String], visited: Set<String> = []) -> String {
        let expr = String(formula.dropFirst()).trimmingCharacters(in: .whitespacesAndNewlines)
        guard !expr.isEmpty else { return "" }

        if let openIdx = expr.firstIndex(of: "("), expr.hasSuffix(")") {
            let fn = String(expr[..<openIdx]).trimmingCharacters(in: .whitespaces).uppercased()
            let argsStr = String(expr[expr.index(after: openIdx)..<expr.index(before: expr.endIndex)])

            switch fn {
            case "SUM", "AVG", "AVERAGE", "MIN", "MAX", "COUNT":
                guard let nums = extractNumbers(argsStr: argsStr, cells: cells, visited: visited) else {
                    return "#CYCLE!"
                }
                switch fn {
                case "SUM":
                    return formatNumber(nums.reduce(0, +))
                case "AVG", "AVERAGE":
                    return nums.isEmpty ? "0" : formatNumber(nums.reduce(0, +) / Double(nums.count))
                case "MIN":
                    return nums.isEmpty ? "0" : formatNumber(nums.min() ?? 0)
                case "MAX":
                    return nums.isEmpty ? "0" : formatNumber(nums.max() ?? 0)
                case "COUNT":
                    return "\(nums.count)"
                default:
                    break
                }
            default:
                break
            }
        }

        // Arithmetic expression with cell references (e.g., =B2*C2 + 10)
        var hasCycle = false
        let nsExpr = expr as NSString
        let regex = try? NSRegularExpression(pattern: "\\b([A-Z]+[0-9]+)\\b")
        let matches = regex?.matches(in: expr, range: NSRange(location: 0, length: nsExpr.length)) ?? []
        var replaced = ""
        var cursorLoc = 0
        for match in matches {
            let fullRange = match.range
            if fullRange.location > cursorLoc {
                replaced += nsExpr.substring(with: NSRange(location: cursorLoc, length: fullRange.location - cursorLoc))
            }
            let cellRef = nsExpr.substring(with: match.range(at: 1)).uppercased()
            let val = evaluateCell(cellRef, cells: cells, visited: visited)
            if val == "#CYCLE!" {
                hasCycle = true
                break
            }
            let num = Double(val) ?? 0
            replaced += String(num)
            cursorLoc = fullRange.location + fullRange.length
        }
        if hasCycle { return "#CYCLE!" }
        if cursorLoc < nsExpr.length {
            replaced += nsExpr.substring(from: cursorLoc)
        }

        if let result = evalArithmetic(replaced) {
            if !result.isFinite { return "#DIV/0!" }
            return formatNumber(result)
        }
        return "#VALUE!"
    }

    private static func extractNumbers(argsStr: String, cells: [String: String], visited: Set<String>) -> [Double]? {
        var nums: [Double] = []
        let tokens = argsStr.split(separator: ",").map { $0.trimmingCharacters(in: .whitespaces) }
        for token in tokens {
            if token.contains(":") {
                let parts = token.split(separator: ":").map { String($0).uppercased() }
                guard parts.count == 2,
                      let c0 = parseCoord(parts[0]),
                      let c1 = parseCoord(parts[1]) else { continue }
                for r in min(c0.row, c1.row)...max(c0.row, c1.row) {
                    for c in min(c0.col, c1.col)...max(c0.col, c1.col) {
                        let id = "\(colLetter(c))\(r)"
                        let val = evaluateCell(id, cells: cells, visited: visited)
                        if val == "#CYCLE!" { return nil }
                        if let n = Double(val) { nums.append(n) }
                    }
                }
            } else if parseCoord(token.uppercased()) != nil {
                let val = evaluateCell(token.uppercased(), cells: cells, visited: visited)
                if val == "#CYCLE!" { return nil }
                if let n = Double(val) { nums.append(n) }
            } else if let n = Double(token) {
                nums.append(n)
            }
        }
        return nums
    }

    private static func parseCoord(_ ref: String) -> (col: Int, row: Int)? {
        guard let first = ref.first, first.isASCII, first.isLetter,
              let colScalar = first.asciiValue,
              let row = Int(ref.dropFirst()), row > 0 else { return nil }
        return (Int(colScalar) - 65, row)
    }

    private static func evalArithmetic(_ s: String) -> Double? {
        let allowed = CharacterSet(charactersIn: "0123456789.+-*/() ")
        guard s.unicodeScalars.allSatisfy({ allowed.contains($0) }) else { return nil }
        let cleaned = s.replacingOccurrences(of: " ", with: "")
        guard !cleaned.isEmpty else { return nil }
        let nsExpr = NSExpression(format: cleaned)
        if let num = nsExpr.expressionValue(with: nil, context: nil) as? NSNumber {
            return num.doubleValue
        }
        return nil
    }

    private static func formatNumber(_ value: Double) -> String {
        let rounded = (value * 10000).rounded() / 10000
        if rounded.truncatingRemainder(dividingBy: 1) == 0 {
            return String(Int(rounded))
        }
        return String(rounded)
    }
}
