import Foundation
import SwiftUI
import CoreText
import CoreGraphics
import UIKit

// MARK: - Lightweight Native LaTeX Parser & CoreText/CoreGraphics Typesetter
// Supports offline compiled rendering of both inline ($...$) and display ($$...$$) LaTeX equations
// with zero WebView overhead and full SwiftUI ScrollView compatibility.

enum LaTeXTextStyle: Equatable, Sendable {
    case italic
    case roman
    case bold
    case symbol
}

enum LaTeXAccentKind: Equatable, Sendable {
    case hat
    case dot
    case ddot
    case bar
    case vec
    case tilde
}

indirect enum LaTeXNode: Equatable, Sendable {
    case row([LaTeXNode])
    case text(String, style: LaTeXTextStyle)
    case fraction(numerator: LaTeXNode, denominator: LaTeXNode)
    case sqrt(index: LaTeXNode?, radicand: LaTeXNode)
    case script(base: LaTeXNode, sub: LaTeXNode?, sup: LaTeXNode?)
    case bigOp(symbol: String, sub: LaTeXNode?, sup: LaTeXNode?)
    case accent(kind: LaTeXAccentKind, base: LaTeXNode)
    case delimited(left: String, right: String, inner: LaTeXNode)
    case matrix([[LaTeXNode]])
    case space(CGFloat)
}

enum LaTeXParser {
    private static let greekAndSymbols: [String: (String, LaTeXTextStyle)] = [
        // Lowercase Greek
        "alpha": ("α", .italic), "beta": ("β", .italic), "gamma": ("γ", .italic),
        "delta": ("δ", .italic), "epsilon": ("ε", .italic), "varepsilon": ("ε", .italic),
        "zeta": ("ζ", .italic), "eta": ("η", .italic), "theta": ("θ", .italic),
        "iota": ("ι", .italic), "kappa": ("κ", .italic), "lambda": ("λ", .italic),
        "mu": ("μ", .italic), "nu": ("ν", .italic), "xi": ("ξ", .italic),
        "pi": ("π", .italic), "rho": ("ρ", .italic), "sigma": ("σ", .italic),
        "tau": ("τ", .italic), "upsilon": ("υ", .italic), "phi": ("φ", .italic),
        "varphi": ("φ", .italic), "chi": ("χ", .italic), "psi": ("ψ", .italic),
        "omega": ("ω", .italic),
        // Uppercase Greek
        "Gamma": ("Γ", .roman), "Delta": ("Δ", .roman), "Theta": ("Θ", .roman),
        "Lambda": ("Λ", .roman), "Xi": ("Ξ", .roman), "Pi": ("Π", .roman),
        "Sigma": ("Σ", .roman), "Upsilon": ("Υ", .roman), "Phi": ("Φ", .roman),
        "Psi": ("Ψ", .roman), "Omega": ("Ω", .roman),
        // Operators & relations
        "cdot": ("·", .symbol), "times": ("×", .symbol), "div": ("÷", .symbol),
        "pm": ("±", .symbol), "mp": ("∓", .symbol), "approx": ("≈", .symbol),
        "equiv": ("≡", .symbol), "neq": ("≠", .symbol), "ne": ("≠", .symbol),
        "le": ("≤", .symbol), "leq": ("≤", .symbol), "ge": ("≥", .symbol), "geq": ("≥", .symbol),
        "ll": ("≪", .symbol), "gg": ("≫", .symbol), "propto": ("∝", .symbol),
        "otimes": ("⊗", .symbol), "oplus": ("⊕", .symbol), "infty": ("∞", .symbol),
        "partial": ("∂", .symbol), "nabla": ("∇", .symbol),
        "to": ("→", .symbol), "rightarrow": ("→", .symbol), "leftarrow": ("←", .symbol),
        "Rightarrow": ("⇒", .symbol), "leftrightarrow": ("↔", .symbol),
        "in": ("∈", .symbol), "notin": ("∉", .symbol), "sim": ("∼", .symbol),
        "prime": ("′", .symbol), "circ": ("°", .symbol), "degree": ("°", .symbol),
        "angle": ("∠", .symbol), "perp": ("⊥", .symbol), "parallel": ("∥", .symbol),
        "ell": ("ℓ", .italic), "hbar": ("ℏ", .italic),
        "ldots": ("…", .symbol), "cdots": ("⋯", .symbol), "dots": ("…", .symbol),
        "top": ("T", .roman),
        // Escaped punctuation
        "%": ("%", .roman), "_": ("_", .roman), "{": ("{", .roman), "}": ("}", .roman),
        "&": ("&", .roman), "$": ("$", .roman)
    ]

    private static let romanFunctions: Set<String> = [
        "sin", "cos", "tan", "cot", "sec", "csc",
        "asin", "arcsin", "acos", "arccos", "atan", "arctan", "atan2",
        "sinh", "cosh", "tanh", "log", "ln", "exp", "max", "min", "mod",
        "trace", "det", "mean", "RMS", "SNR", "DR", "EV", "PI", "SDNN", "RMSSD"
    ]

    static func parse(_ source: String) -> LaTeXNode {
        var cursor = Cursor(source)
        let nodes = parseSequence(&cursor, stopAt: nil)
        return nodes.count == 1 ? nodes[0] : .row(nodes)
    }

    /// Converts a simple inline LaTeX expression into an attributed SwiftUI `Text` with real italic
    /// variables, roman operators, Greek Unicode symbols, and true `baselineOffset` sub/superscripts.
    static func renderInlineText(_ latex: String, fontSize: CGFloat, color: Color) -> Text {
        let node = parse(latex)
        return inlineAttributedText(for: node, baseSize: fontSize, currentSize: fontSize, baseline: 0, color: color)
    }

    /// Returns true if the expression contains structural constructs that benefit from full 2D box layout.
    static func isStructural(_ latex: String) -> Bool {
        latex.contains("\\frac")
            || latex.contains("\\sqrt")
            || latex.contains("\\sum")
            || latex.contains("\\int")
            || latex.contains("\\prod")
            || latex.contains("\\begin{")
            || latex.contains("\\hat")
            || latex.contains("\\dot")
            || latex.contains("\\ddot")
            || latex.contains("\\bar")
            || latex.contains("\\vec")
            || latex.contains("\\tilde")
    }

    private static func inlineAttributedText(
        for node: LaTeXNode,
        baseSize: CGFloat,
        currentSize: CGFloat,
        baseline: CGFloat,
        color: Color
    ) -> Text {
        switch node {
        case .row(let items):
            return items.reduce(Text("")) { acc, item in
                acc + inlineAttributedText(for: item, baseSize: baseSize, currentSize: currentSize, baseline: baseline, color: color)
            }
        case .text(let s, let style):
            let font: Font
            switch style {
            case .italic: font = .system(size: currentSize, weight: .regular, design: .serif).italic()
            case .roman:  font = .system(size: currentSize, weight: .regular, design: .serif)
            case .bold:   font = .system(size: currentSize, weight: .bold, design: .serif)
            case .symbol: font = .system(size: currentSize, weight: .regular, design: .default)
            }
            return Text(s).font(font).baselineOffset(baseline).foregroundColor(color)
        case .script(let base, let sub, let sup):
            var result = inlineAttributedText(for: base, baseSize: baseSize, currentSize: currentSize, baseline: baseline, color: color)
            let scriptSize = max(9.0, currentSize * 0.72)
            if let sub {
                result = result + inlineAttributedText(for: sub, baseSize: baseSize, currentSize: scriptSize, baseline: baseline - currentSize * 0.22, color: color)
            }
            if let sup {
                result = result + inlineAttributedText(for: sup, baseSize: baseSize, currentSize: scriptSize, baseline: baseline + currentSize * 0.34, color: color)
            }
            return result
        case .space(let pts):
            let count = pts >= 8 ? 2 : 1
            return Text(String(repeating: " ", count: count))
                .font(.system(size: currentSize))
                .baselineOffset(baseline)
                .foregroundColor(color)
        case .delimited(let left, let right, let inner):
            let l = left.isEmpty ? Text("") : Text(left).font(.system(size: currentSize, design: .serif)).baselineOffset(baseline).foregroundColor(color)
            let r = right.isEmpty ? Text("") : Text(right).font(.system(size: currentSize, design: .serif)).baselineOffset(baseline).foregroundColor(color)
            return l + inlineAttributedText(for: inner, baseSize: baseSize, currentSize: currentSize, baseline: baseline, color: color) + r
        case .accent(let kind, let base):
            let combiner: String
            switch kind {
            case .hat:   combiner = "\u{0302}"
            case .dot:   combiner = "\u{0307}"
            case .ddot:  combiner = "\u{0308}"
            case .bar:   combiner = "\u{0304}"
            case .vec:   combiner = "\u{20D7}"
            case .tilde: combiner = "\u{0303}"
            }
            if case .text(let s, let style) = base, let last = s.last {
                let updated = String(s.dropLast()) + String(last) + combiner
                return inlineAttributedText(for: .text(updated, style: style), baseSize: baseSize, currentSize: currentSize, baseline: baseline, color: color)
            }
            return inlineAttributedText(for: base, baseSize: baseSize, currentSize: currentSize, baseline: baseline, color: color)
        case .fraction(let num, let den):
            let l = Text("(").font(.system(size: currentSize, design: .serif)).baselineOffset(baseline).foregroundColor(color)
            let slash = Text(" / ").font(.system(size: currentSize, design: .serif)).baselineOffset(baseline).foregroundColor(color)
            let r = Text(")").font(.system(size: currentSize, design: .serif)).baselineOffset(baseline).foregroundColor(color)
            return l
                + inlineAttributedText(for: num, baseSize: baseSize, currentSize: currentSize, baseline: baseline, color: color)
                + slash
                + inlineAttributedText(for: den, baseSize: baseSize, currentSize: currentSize, baseline: baseline, color: color)
                + r
        case .sqrt(_, let rad):
            return Text("√(").font(.system(size: currentSize)).baselineOffset(baseline).foregroundColor(color)
                + inlineAttributedText(for: rad, baseSize: baseSize, currentSize: currentSize, baseline: baseline, color: color)
                + Text(")").font(.system(size: currentSize)).baselineOffset(baseline).foregroundColor(color)
        case .bigOp(let symbol, let sub, let sup):
            var result = Text(symbol).font(.system(size: currentSize * 1.05)).baselineOffset(baseline).foregroundColor(color)
            let sSize = max(9.0, currentSize * 0.7)
            if let sub {
                result = result + inlineAttributedText(for: sub, baseSize: baseSize, currentSize: sSize, baseline: baseline - currentSize * 0.2, color: color)
            }
            if let sup {
                result = result + inlineAttributedText(for: sup, baseSize: baseSize, currentSize: sSize, baseline: baseline + currentSize * 0.3, color: color)
            }
            return result
        case .matrix(let rows):
            let joined = rows.map { row in
                row.reduce(Text("")) { acc, cell in
                    acc + inlineAttributedText(for: cell, baseSize: baseSize, currentSize: currentSize, baseline: baseline, color: color)
                }
            }
            var out = Text("[").foregroundColor(color)
            for (i, r) in joined.enumerated() {
                if i > 0 { out = out + Text("; ").foregroundColor(color) }
                out = out + r
            }
            return out + Text("]").foregroundColor(color)
        }
    }

    // MARK: Recursive Descent Parser

    private struct Cursor {
        let chars: [Character]
        var index: Int = 0
        init(_ s: String) { self.chars = Array(s) }
        var isAtEnd: Bool { index >= chars.count }
        var peek: Character? { isAtEnd ? nil : chars[index] }
        @discardableResult mutating func advance() -> Character {
            let c = chars[index]
            index += 1
            return c
        }
        mutating func skipWhitespace() {
            while let c = peek, c.isWhitespace { index += 1 }
        }
        func startsWith(_ s: String) -> Bool {
            let target = Array(s)
            guard index + target.count <= chars.count else { return false }
            for i in 0..<target.count {
                if chars[index + i] != target[i] { return false }
            }
            return true
        }
    }

    private static func parseSequence(_ c: inout Cursor, stopAt: Character?) -> [LaTeXNode] {
        var items: [LaTeXNode] = []
        while !c.isAtEnd {
            if let stopAt, c.peek == stopAt {
                c.advance()
                break
            }
            if stopAt == nil && (c.startsWith("\\right") || c.startsWith("\\end{")) {
                break
            }
            guard let ch = c.peek else { break }
            if ch.isWhitespace {
                c.skipWhitespace()
                continue
            }
            if ch == "{" {
                c.advance()
                let inner = parseSequence(&c, stopAt: "}")
                let node: LaTeXNode = inner.count == 1 ? inner[0] : .row(inner)
                items.append(attachScripts(base: node, cursor: &c))
                continue
            }
            if ch == "}" {
                c.advance()
                break
            }
            if ch == "_" || ch == "^" {
                let prev = items.isEmpty ? .text("", style: .roman) : items.removeLast()
                items.append(attachScripts(base: prev, cursor: &c))
                continue
            }
            if ch == "\\" {
                let node = parseCommand(&c)
                items.append(attachScripts(base: node, cursor: &c))
                continue
            }
            // Regular character
            c.advance()
            let node: LaTeXNode
            if ch.isNumber {
                var num = String(ch)
                while let next = c.peek, next.isNumber || next == "." {
                    num.append(c.advance())
                }
                node = .text(num, style: .roman)
            } else if ch.isLetter {
                node = .text(String(ch), style: .italic)
            } else if ch == "-" {
                node = .text("−", style: .symbol)
            } else if ch == "+" || ch == "=" || ch == "<" || ch == ">" || ch == "/" || ch == "," || ch == ";" || ch == ":" || ch == "(" || ch == ")" || ch == "[" || ch == "]" || ch == "|" {
                node = .text(String(ch), style: .symbol)
            } else {
                node = .text(String(ch), style: .roman)
            }
            items.append(attachScripts(base: node, cursor: &c))
        }
        return items
    }

    private static func attachScripts(base: LaTeXNode, cursor c: inout Cursor) -> LaTeXNode {
        var sub: LaTeXNode? = nil
        var sup: LaTeXNode? = nil
        while true {
            c.skipWhitespace()
            if c.peek == "_" {
                c.advance()
                sub = parseRequiredArg(&c)
            } else if c.peek == "^" {
                c.advance()
                sup = parseRequiredArg(&c)
            } else {
                break
            }
        }
        if sub == nil && sup == nil { return base }
        if case .bigOp(let sym, let oldSub, let oldSup) = base {
            return .bigOp(symbol: sym, sub: sub ?? oldSub, sup: sup ?? oldSup)
        }
        return .script(base: base, sub: sub, sup: sup)
    }

    private static func parseRequiredArg(_ c: inout Cursor) -> LaTeXNode {
        c.skipWhitespace()
        guard let ch = c.peek else { return .text("", style: .roman) }
        if ch == "{" {
            c.advance()
            let seq = parseSequence(&c, stopAt: "}")
            return seq.count == 1 ? seq[0] : .row(seq)
        }
        if ch == "\\" {
            return parseCommand(&c)
        }
        c.advance()
        if ch.isLetter { return .text(String(ch), style: .italic) }
        if ch == "-" { return .text("−", style: .symbol) }
        return .text(String(ch), style: .roman)
    }

    private static func parseRawBracedString(_ c: inout Cursor) -> String {
        c.skipWhitespace()
        guard c.peek == "{" else { return "" }
        c.advance()
        var depth = 1
        var out = ""
        while !c.isAtEnd && depth > 0 {
            let ch = c.advance()
            if ch == "{" {
                depth += 1
                out.append(ch)
            } else if ch == "}" {
                depth -= 1
                if depth > 0 { out.append(ch) }
            } else {
                out.append(ch)
            }
        }
        return out
    }

    private static func parseCommand(_ c: inout Cursor) -> LaTeXNode {
        c.advance() // consume '\'
        guard let first = c.peek else { return .text("", style: .roman) }
        if !first.isLetter {
            let sym = c.advance()
            switch sym {
            case ",": return .space(3)
            case ";": return .space(5)
            case ":": return .space(4)
            case " ": return .space(5)
            case "!": return .space(0)
            case "%", "_", "{", "}", "&", "$":
                return .text(String(sym), style: .roman)
            case "\\":
                return .space(6)
            default:
                return .text(String(sym), style: .symbol)
            }
        }
        var cmd = ""
        while let ch = c.peek, ch.isLetter {
            cmd.append(c.advance())
        }

        switch cmd {
        case "frac", "dfrac", "tfrac":
            let num = parseRequiredArg(&c)
            let den = parseRequiredArg(&c)
            return .fraction(numerator: num, denominator: den)
        case "sqrt":
            c.skipWhitespace()
            var indexNode: LaTeXNode? = nil
            if c.peek == "[" {
                c.advance()
                let idxSeq = parseSequence(&c, stopAt: "]")
                indexNode = idxSeq.count == 1 ? idxSeq[0] : .row(idxSeq)
            }
            let rad = parseRequiredArg(&c)
            return .sqrt(index: indexNode, radicand: rad)
        case "sum":
            return .bigOp(symbol: "∑", sub: nil, sup: nil)
        case "int":
            return .bigOp(symbol: "∫", sub: nil, sup: nil)
        case "prod":
            return .bigOp(symbol: "∏", sub: nil, sup: nil)
        case "hat", "widehat":
            return .accent(kind: .hat, base: parseRequiredArg(&c))
        case "dot":
            return .accent(kind: .dot, base: parseRequiredArg(&c))
        case "ddot":
            return .accent(kind: .ddot, base: parseRequiredArg(&c))
        case "bar", "overline":
            return .accent(kind: .bar, base: parseRequiredArg(&c))
        case "vec":
            return .accent(kind: .vec, base: parseRequiredArg(&c))
        case "tilde", "widetilde":
            return .accent(kind: .tilde, base: parseRequiredArg(&c))
        case "text", "textrm", "mathrm", "operatorname", "mathit":
            let raw = parseRawBracedString(&c)
                .replacingOccurrences(of: "\\_", with: "_")
                .replacingOccurrences(of: "\\cdot", with: "·")
                .replacingOccurrences(of: "\\,", with: " ")
                .replacingOccurrences(of: "\\%", with: "%")
            return .text(raw, style: cmd == "mathit" ? .italic : .roman)
        case "mathbf", "boldsymbol":
            let raw = parseRawBracedString(&c)
            return .text(raw, style: .bold)
        case "quad":
            return .space(10)
        case "qquad":
            return .space(18)
        case "left":
            c.skipWhitespace()
            let leftDelim = readDelimiter(&c)
            let innerNodes = parseSequence(&c, stopAt: nil)
            var rightDelim = ""
            if c.startsWith("\\right") {
                for _ in 0..<6 { c.advance() }
                c.skipWhitespace()
                rightDelim = readDelimiter(&c)
            }
            let inner: LaTeXNode = innerNodes.count == 1 ? innerNodes[0] : .row(innerNodes)
            return .delimited(left: leftDelim, right: rightDelim, inner: inner)
        case "begin":
            let env = parseRawBracedString(&c)
            if env == "bmatrix" || env == "pmatrix" || env == "matrix" {
                let endToken = "\\end{\(env)}"
                var body = ""
                while !c.isAtEnd && !c.startsWith(endToken) {
                    body.append(c.advance())
                }
                if c.startsWith(endToken) {
                    for _ in 0..<endToken.count { c.advance() }
                }
                let rowStrings = body.components(separatedBy: "\\\\")
                let parsedRows: [[LaTeXNode]] = rowStrings.map { rs in
                    rs.components(separatedBy: "&").map { cell in
                        parse(cell.trimmingCharacters(in: .whitespacesAndNewlines))
                    }
                }.filter { !$0.isEmpty }
                let m = LaTeXNode.matrix(parsedRows)
                if env == "bmatrix" { return .delimited(left: "[", right: "]", inner: m) }
                if env == "pmatrix" { return .delimited(left: "(", right: ")", inner: m) }
                return m
            }
            return .text("", style: .roman)
        default:
            if let (sym, style) = greekAndSymbols[cmd] {
                return .text(sym, style: style)
            }
            if romanFunctions.contains(cmd) {
                return .text(cmd, style: .roman)
            }
            return .text(cmd, style: .roman)
        }
    }

    private static func readDelimiter(_ c: inout Cursor) -> String {
        guard let ch = c.peek else { return "" }
        if ch == "." {
            c.advance()
            return ""
        }
        if ch == "\\" {
            c.advance()
            if let next = c.peek {
                if next == "{" || next == "}" || next == "|" {
                    c.advance()
                    return next == "|" ? "‖" : String(next)
                }
            }
            return ""
        }
        c.advance()
        return String(ch)
    }
}

// MARK: - CoreText/CoreGraphics 2D Box Typesetter

struct LaTeXEquationView: View {
    let latex: String
    var fontSize: CGFloat = 17
    var color: UIColor = UIColor(red: 0.08, green: 0.11, blue: 0.16, alpha: 1.0)
    var isDisplay: Bool = true

    var body: some View {
        let node = LaTeXParser.parse(latex)
        let box = LaTeXTypesetter.layout(node: node, fontSize: fontSize, color: color, isDisplay: isDisplay)
        let padX: CGFloat = isDisplay ? 6 : 2
        let padY: CGFloat = isDisplay ? 6 : 2
        let width = ceil(box.width + padX * 2)
        let height = ceil(box.ascent + box.descent + padY * 2)

        LaTeXCanvasView(box: box, origin: CGPoint(x: padX, y: padY + box.ascent))
            .frame(width: max(8, width), height: max(12, height))
            .accessibilityLabel(latex)
    }
}

private struct LaTeXCanvasView: View {
    let box: LaTeXLayoutBox
    let origin: CGPoint

    var body: some View {
        Canvas { ctx, _ in
            ctx.withCGContext { cg in
                cg.saveGState()
                cg.translateBy(x: origin.x, y: origin.y)
                box.draw(in: cg)
                cg.restoreGState()
            }
        }
    }
}

private final class LaTeXLayoutBox: @unchecked Sendable {
    let width: CGFloat
    let ascent: CGFloat
    let descent: CGFloat
    private let drawClosure: (CGContext) -> Void

    init(width: CGFloat, ascent: CGFloat, descent: CGFloat, draw: @escaping (CGContext) -> Void) {
        self.width = width
        self.ascent = ascent
        self.descent = descent
        self.drawClosure = draw
    }

    func draw(in cg: CGContext) {
        drawClosure(cg)
    }
}

private enum LaTeXTypesetter {
    static func font(size: CGFloat, style: LaTeXTextStyle) -> CTFont {
        let descriptor: CTFontDescriptor
        switch style {
        case .italic:
            let base = UIFont(name: "TimesNewRomanPS-ItalicMT", size: size) ?? UIFont.italicSystemFont(ofSize: size)
            return base as CTFont
        case .roman:
            let base = UIFont(name: "TimesNewRomanPSMT", size: size) ?? UIFont.systemFont(ofSize: size)
            return base as CTFont
        case .bold:
            let base = UIFont(name: "TimesNewRomanPS-BoldMT", size: size) ?? UIFont.boldSystemFont(ofSize: size)
            return base as CTFont
        case .symbol:
            descriptor = UIFont.systemFont(ofSize: size, weight: .regular).fontDescriptor
            return CTFontCreateWithFontDescriptor(descriptor, size, nil)
        }
    }

    static func layout(node: LaTeXNode, fontSize: CGFloat, color: UIColor, isDisplay: Bool) -> LaTeXLayoutBox {
        switch node {
        case .text(let s, let style):
            let displayString = padOperatorIfNeeded(s, style: style)
            let ctFont = font(size: fontSize, style: style)
            let attr = NSAttributedString(string: displayString, attributes: [
                .font: ctFont,
                .foregroundColor: color
            ])
            let line = CTLineCreateWithAttributedString(attr)
            var asc: CGFloat = 0
            var desc: CGFloat = 0
            var lead: CGFloat = 0
            let w = CGFloat(CTLineGetTypographicBounds(line, &asc, &desc, &lead))
            return LaTeXLayoutBox(width: w, ascent: max(asc, fontSize * 0.72), descent: max(desc, fontSize * 0.18)) { cg in
                cg.saveGState()
                cg.scaleBy(x: 1, y: -1)
                cg.textMatrix = .identity
                cg.textPosition = .zero
                CTLineDraw(line, cg)
                cg.restoreGState()
            }

        case .space(let pts):
            let scaled = pts * (fontSize / 16.0)
            return LaTeXLayoutBox(width: scaled, ascent: 0, descent: 0) { _ in }

        case .row(let children):
            let boxes = children.map { layout(node: $0, fontSize: fontSize, color: color, isDisplay: isDisplay) }
            let totalW = boxes.reduce(0) { $0 + $1.width }
            let maxAsc = boxes.map(\.ascent).max() ?? fontSize * 0.72
            let maxDesc = boxes.map(\.descent).max() ?? fontSize * 0.18
            return LaTeXLayoutBox(width: totalW, ascent: maxAsc, descent: maxDesc) { cg in
                var x: CGFloat = 0
                for b in boxes {
                    cg.saveGState()
                    cg.translateBy(x: x, y: 0)
                    b.draw(in: cg)
                    cg.restoreGState()
                    x += b.width
                }
            }

        case .fraction(let numNode, let denNode):
            let childSize = max(10.0, fontSize * (isDisplay ? 0.86 : 0.76))
            let num = layout(node: numNode, fontSize: childSize, color: color, isDisplay: false)
            let den = layout(node: denNode, fontSize: childSize, color: color, isDisplay: false)
            let padH: CGFloat = fontSize * 0.18
            let gap: CGFloat = fontSize * 0.14
            let ruleThick: CGFloat = max(0.9, fontSize * 0.055)
            let axis = fontSize * 0.27
            let w = max(num.width, den.width) + padH * 2
            let asc = axis + gap + num.descent + num.ascent
            let desc = max(0, (den.ascent + den.descent + gap) - axis)
            return LaTeXLayoutBox(width: w, ascent: asc, descent: desc) { cg in
                cg.setFillColor(color.cgColor)
                cg.fill(CGRect(x: 1, y: -axis - ruleThick * 0.5, width: w - 2, height: ruleThick))
                cg.saveGState()
                cg.translateBy(x: (w - num.width) * 0.5, y: -(axis + gap + num.descent))
                num.draw(in: cg)
                cg.restoreGState()
                cg.saveGState()
                cg.translateBy(x: (w - den.width) * 0.5, y: -axis + gap + den.ascent)
                den.draw(in: cg)
                cg.restoreGState()
            }

        case .sqrt(let indexNode, let radNode):
            let rad = layout(node: radNode, fontSize: fontSize, color: color, isDisplay: isDisplay)
            let idxBox = indexNode.map { layout(node: $0, fontSize: max(9.0, fontSize * 0.58), color: color, isDisplay: false) }
            let ruleThick: CGFloat = max(0.9, fontSize * 0.055)
            let topGap: CGFloat = fontSize * 0.14
            let radLead: CGFloat = fontSize * 0.62
            let idxExtra: CGFloat = (idxBox?.width ?? 0) * 0.5
            let totalW = idxExtra + radLead + rad.width + fontSize * 0.14
            let totalAsc = rad.ascent + topGap + ruleThick
            let totalDesc = rad.descent + fontSize * 0.06
            return LaTeXLayoutBox(width: totalW, ascent: totalAsc, descent: totalDesc) { cg in
                let x0 = idxExtra
                let topY = -(rad.ascent + topGap)
                let botY = rad.descent
                let midY = -rad.ascent * 0.12
                cg.setStrokeColor(color.cgColor)
                cg.setLineWidth(ruleThick * 1.1)
                cg.setLineCap(.round)
                cg.setLineJoin(.round)
                cg.beginPath()
                cg.move(to: CGPoint(x: x0 + radLead * 0.08, y: midY))
                cg.addLine(to: CGPoint(x: x0 + radLead * 0.30, y: midY - fontSize * 0.08))
                cg.addLine(to: CGPoint(x: x0 + radLead * 0.56, y: botY))
                cg.addLine(to: CGPoint(x: x0 + radLead * 0.96, y: topY))
                cg.addLine(to: CGPoint(x: totalW - 1, y: topY))
                cg.strokePath()
                if let idxBox {
                    cg.saveGState()
                    cg.translateBy(x: 0, y: midY - idxBox.descent - fontSize * 0.12)
                    idxBox.draw(in: cg)
                    cg.restoreGState()
                }
                cg.saveGState()
                cg.translateBy(x: x0 + radLead, y: 0)
                rad.draw(in: cg)
                cg.restoreGState()
            }

        case .script(let baseNode, let subNode, let supNode):
            let base = layout(node: baseNode, fontSize: fontSize, color: color, isDisplay: isDisplay)
            let sSize = max(9.5, fontSize * 0.68)
            let sub = subNode.map { layout(node: $0, fontSize: sSize, color: color, isDisplay: false) }
            let sup = supNode.map { layout(node: $0, fontSize: sSize, color: color, isDisplay: false) }
            let extraW = max(sub?.width ?? 0, sup?.width ?? 0) + fontSize * 0.05
            let supShift = base.ascent * 0.58 + (sup?.descent ?? 0)
            let subShift = base.descent * 0.55 + (sub?.ascent ?? 0) * 0.55
            let asc = max(base.ascent, sup.map { supShift + $0.ascent } ?? 0)
            let desc = max(base.descent, sub.map { subShift + $0.descent } ?? 0)
            return LaTeXLayoutBox(width: base.width + extraW, ascent: asc, descent: desc) { cg in
                base.draw(in: cg)
                if let sup {
                    cg.saveGState()
                    cg.translateBy(x: base.width + fontSize * 0.03, y: -supShift)
                    sup.draw(in: cg)
                    cg.restoreGState()
                }
                if let sub {
                    cg.saveGState()
                    cg.translateBy(x: base.width + fontSize * 0.03, y: subShift)
                    sub.draw(in: cg)
                    cg.restoreGState()
                }
            }

        case .bigOp(let symbol, let subNode, let supNode):
            let opFontSize = fontSize * (isDisplay ? 1.55 : 1.15)
            let opBox = layout(node: .text(symbol, style: .symbol), fontSize: opFontSize, color: color, isDisplay: isDisplay)
            let limitSize = max(9.0, fontSize * 0.62)
            let sub = subNode.map { layout(node: $0, fontSize: limitSize, color: color, isDisplay: false) }
            let sup = supNode.map { layout(node: $0, fontSize: limitSize, color: color, isDisplay: false) }
            if isDisplay {
                let w = max(opBox.width, sub?.width ?? 0, sup?.width ?? 0) + fontSize * 0.16
                let gap = fontSize * 0.10
                let asc = opBox.ascent + (sup.map { gap + $0.descent + $0.ascent } ?? 0)
                let desc = opBox.descent + (sub.map { gap + $0.ascent + $0.descent } ?? 0)
                return LaTeXLayoutBox(width: w, ascent: asc, descent: desc) { cg in
                    cg.saveGState()
                    cg.translateBy(x: (w - opBox.width) * 0.5, y: 0)
                    opBox.draw(in: cg)
                    cg.restoreGState()
                    if let sup {
                        cg.saveGState()
                        cg.translateBy(x: (w - sup.width) * 0.5, y: -(opBox.ascent + gap + sup.descent))
                        sup.draw(in: cg)
                        cg.restoreGState()
                    }
                    if let sub {
                        cg.saveGState()
                        cg.translateBy(x: (w - sub.width) * 0.5, y: opBox.descent + gap + sub.ascent)
                        sub.draw(in: cg)
                        cg.restoreGState()
                    }
                }
            } else {
                let sExtra = max(sub?.width ?? 0, sup?.width ?? 0) + fontSize * 0.05
                return LaTeXLayoutBox(width: opBox.width + sExtra, ascent: opBox.ascent, descent: opBox.descent) { cg in
                    opBox.draw(in: cg)
                    if let sup {
                        cg.saveGState()
                        cg.translateBy(x: opBox.width + 2, y: -opBox.ascent * 0.55)
                        sup.draw(in: cg)
                        cg.restoreGState()
                    }
                    if let sub {
                        cg.saveGState()
                        cg.translateBy(x: opBox.width + 2, y: opBox.descent * 0.65)
                        sub.draw(in: cg)
                        cg.restoreGState()
                    }
                }
            }

        case .accent(let kind, let baseNode):
            let base = layout(node: baseNode, fontSize: fontSize, color: color, isDisplay: isDisplay)
            let extraAsc = fontSize * 0.24
            let lw = max(0.9, fontSize * 0.055)
            return LaTeXLayoutBox(width: base.width, ascent: base.ascent + extraAsc, descent: base.descent) { cg in
                base.draw(in: cg)
                let cx = base.width * 0.52
                let yTop = -base.ascent - fontSize * 0.04
                cg.setStrokeColor(color.cgColor)
                cg.setFillColor(color.cgColor)
                cg.setLineWidth(lw)
                cg.setLineCap(.round)
                switch kind {
                case .hat:
                    let hw = max(fontSize * 0.2, min(base.width * 0.42, fontSize * 0.3))
                    cg.beginPath()
                    cg.move(to: CGPoint(x: cx - hw, y: yTop))
                    cg.addLine(to: CGPoint(x: cx, y: yTop - fontSize * 0.14))
                    cg.addLine(to: CGPoint(x: cx + hw, y: yTop))
                    cg.strokePath()
                case .dot:
                    let r = max(1.1, fontSize * 0.075)
                    cg.fillEllipse(in: CGRect(x: cx - r, y: yTop - r * 2, width: r * 2, height: r * 2))
                case .ddot:
                    let r = max(1.0, fontSize * 0.068)
                    cg.fillEllipse(in: CGRect(x: cx - r * 2.4, y: yTop - r * 2, width: r * 2, height: r * 2))
                    cg.fillEllipse(in: CGRect(x: cx + r * 0.4, y: yTop - r * 2, width: r * 2, height: r * 2))
                case .bar:
                    let hw = max(fontSize * 0.18, base.width * 0.42)
                    cg.beginPath()
                    cg.move(to: CGPoint(x: cx - hw, y: yTop - fontSize * 0.06))
                    cg.addLine(to: CGPoint(x: cx + hw, y: yTop - fontSize * 0.06))
                    cg.strokePath()
                case .vec:
                    let hw = max(fontSize * 0.2, base.width * 0.42)
                    let y = yTop - fontSize * 0.07
                    cg.beginPath()
                    cg.move(to: CGPoint(x: cx - hw, y: y))
                    cg.addLine(to: CGPoint(x: cx + hw, y: y))
                    cg.move(to: CGPoint(x: cx + hw - fontSize * 0.11, y: y - fontSize * 0.08))
                    cg.addLine(to: CGPoint(x: cx + hw, y: y))
                    cg.addLine(to: CGPoint(x: cx + hw - fontSize * 0.11, y: y + fontSize * 0.08))
                    cg.strokePath()
                case .tilde:
                    let hw = max(fontSize * 0.2, base.width * 0.42)
                    let y = yTop - fontSize * 0.07
                    cg.beginPath()
                    cg.move(to: CGPoint(x: cx - hw, y: y + 1))
                    cg.addCurve(
                        to: CGPoint(x: cx + hw, y: y - 1),
                        control1: CGPoint(x: cx - hw * 0.3, y: y - 4),
                        control2: CGPoint(x: cx + hw * 0.3, y: y + 4)
                    )
                    cg.strokePath()
                }
            }

        case .delimited(let left, let right, let innerNode):
            let inner = layout(node: innerNode, fontSize: fontSize, color: color, isDisplay: isDisplay)
            let dWidthLeft: CGFloat = left.isEmpty ? 0 : fontSize * 0.38
            let dWidthRight: CGFloat = right.isEmpty ? 0 : fontSize * 0.38
            let totalW = dWidthLeft + inner.width + dWidthRight
            let asc = inner.ascent + fontSize * 0.06
            let desc = inner.descent + fontSize * 0.06
            let lw = max(0.95, fontSize * 0.06)
            return LaTeXLayoutBox(width: totalW, ascent: asc, descent: desc) { cg in
                cg.setStrokeColor(color.cgColor)
                cg.setLineWidth(lw)
                if !left.isEmpty {
                    drawDelimiter(left, in: cg, x: 0, width: dWidthLeft, top: -asc, bottom: desc, isLeft: true)
                }
                cg.saveGState()
                cg.translateBy(x: dWidthLeft, y: 0)
                inner.draw(in: cg)
                cg.restoreGState()
                if !right.isEmpty {
                    drawDelimiter(right, in: cg, x: dWidthLeft + inner.width, width: dWidthRight, top: -asc, bottom: desc, isLeft: false)
                }
            }

        case .matrix(let rows):
            let cellBoxes = rows.map { row in
                row.map { layout(node: $0, fontSize: max(11.0, fontSize * 0.9), color: color, isDisplay: false) }
            }
            let numCols = cellBoxes.map(\.count).max() ?? 0
            var colWidths = Array(repeating: CGFloat(0), count: numCols)
            for row in cellBoxes {
                for (cIdx, box) in row.enumerated() {
                    colWidths[cIdx] = max(colWidths[cIdx], box.width)
                }
            }
            let colGap = fontSize * 0.7
            let rowGap = fontSize * 0.35
            let rowHeights = cellBoxes.map { row -> (asc: CGFloat, desc: CGFloat) in
                (row.map(\.ascent).max() ?? fontSize * 0.7, row.map(\.descent).max() ?? fontSize * 0.2)
            }
            let totalH = rowHeights.reduce(0) { $0 + $1.asc + $1.desc } + CGFloat(max(0, rows.count - 1)) * rowGap
            let totalW = colWidths.reduce(0, +) + CGFloat(max(0, numCols - 1)) * colGap + fontSize * 0.3
            let halfH = totalH * 0.5
            let axis = fontSize * 0.27
            return LaTeXLayoutBox(width: totalW, ascent: halfH + axis, descent: halfH - axis) { cg in
                var y = -(halfH + axis)
                for (rIdx, row) in cellBoxes.enumerated() {
                    let rh = rowHeights[rIdx]
                    var x = fontSize * 0.15
                    for (cIdx, box) in row.enumerated() {
                        cg.saveGState()
                        cg.translateBy(x: x + (colWidths[cIdx] - box.width) * 0.5, y: y + rh.asc)
                        box.draw(in: cg)
                        cg.restoreGState()
                        x += colWidths[cIdx] + colGap
                    }
                    y += rh.asc + rh.desc + rowGap
                }
            }
        }
    }

    private static func drawDelimiter(_ d: String, in cg: CGContext, x: CGFloat, width: CGFloat, top: CGFloat, bottom: CGFloat, isLeft: Bool) {
        let midY = (top + bottom) * 0.5
        let edgeX = isLeft ? x + width * 0.25 : x + width * 0.75
        let innerX = isLeft ? x + width * 0.8 : x + width * 0.2
        cg.beginPath()
        switch d {
        case "(", ")":
            cg.move(to: CGPoint(x: innerX, y: top))
            cg.addQuadCurve(to: CGPoint(x: innerX, y: bottom), control: CGPoint(x: edgeX - (isLeft ? width * 0.18 : -width * 0.18), y: midY))
        case "[", "]":
            cg.move(to: CGPoint(x: innerX, y: top))
            cg.addLine(to: CGPoint(x: edgeX, y: top))
            cg.addLine(to: CGPoint(x: edgeX, y: bottom))
            cg.addLine(to: CGPoint(x: innerX, y: bottom))
        case "|":
            let cx = x + width * 0.5
            cg.move(to: CGPoint(x: cx, y: top))
            cg.addLine(to: CGPoint(x: cx, y: bottom))
        case "‖":
            let c1 = x + width * 0.35
            let c2 = x + width * 0.65
            cg.move(to: CGPoint(x: c1, y: top)); cg.addLine(to: CGPoint(x: c1, y: bottom))
            cg.move(to: CGPoint(x: c2, y: top)); cg.addLine(to: CGPoint(x: c2, y: bottom))
        default:
            cg.move(to: CGPoint(x: innerX, y: top))
            cg.addQuadCurve(to: CGPoint(x: innerX, y: bottom), control: CGPoint(x: edgeX, y: midY))
        }
        cg.strokePath()
    }

    private static func padOperatorIfNeeded(_ s: String, style: LaTeXTextStyle) -> String {
        guard style == .symbol else { return s }
        switch s {
        case "=", "+", "−", "≈", "≡", "≠", "≤", "≥", "≪", "≫", "∝", "→", "←", "⇒", "↔", "∈", "∉", "∼", "×":
            return " \(s) "
        default:
            return s
        }
    }
}

// MARK: - Rich Prose View with Inline ($...$) and Display ($$...$$) LaTeX Equations

private enum LaTeXProseBlock: Identifiable {
    case textLine([InlineSegment])
    case displayEquation(String)

    var id: String {
        switch self {
        case .displayEquation(let eq): return "eq:\(eq)"
        case .textLine(let segs):
            return "txt:" + segs.map {
                switch $0 {
                case .plain(let s): return s
                case .math(let m):  return "$\(m)$"
                }
            }.joined()
        }
    }
}

private enum InlineSegment {
    case plain(String)
    case math(String)
}

struct LaTeXRichTextView: View {
    let text: String
    var fontSize: CGFloat = 17
    var color: Color = LabTheme.primaryText.opacity(0.92)
    var equationColor: UIColor = UIColor(red: 0.08, green: 0.11, blue: 0.16, alpha: 1.0)

    var body: some View {
        let blocks = Self.parseBlocks(text)
        VStack(alignment: .leading, spacing: 10) {
            ForEach(Array(blocks.enumerated()), id: \.offset) { _, block in
                switch block {
                case .textLine(let segments):
                    combinedText(segments)
                        .font(.body)
                        .foregroundStyle(color)
                        .lineSpacing(6)
                        .fixedSize(horizontal: false, vertical: true)
                        .textSelection(.enabled)
                case .displayEquation(let eq):
                    ScrollView(.horizontal, showsIndicators: false) {
                        LaTeXEquationView(latex: eq, fontSize: max(16, fontSize + 1), color: equationColor, isDisplay: true)
                            .frame(minWidth: 0)
                            .padding(.vertical, 6)
                            .padding(.horizontal, 4)
                    }
                    .frame(maxWidth: .infinity, alignment: .center)
                    .padding(.vertical, 4)
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func combinedText(_ segments: [InlineSegment]) -> Text {
        segments.reduce(Text("")) { acc, seg in
            switch seg {
            case .plain(let s):
                return acc + Text(s).font(.body).foregroundColor(color)
            case .math(let m):
                return acc + LaTeXParser.renderInlineText(m, fontSize: fontSize, color: color)
            }
        }
    }

    private static func parseBlocks(_ source: String) -> [LaTeXProseBlock] {
        var blocks: [LaTeXProseBlock] = []
        let displayParts = source.components(separatedBy: "$$")
        for (idx, part) in displayParts.enumerated() {
            if idx % 2 == 1 {
                let eq = part.trimmingCharacters(in: .whitespacesAndNewlines)
                if !eq.isEmpty {
                    blocks.append(.displayEquation(eq))
                }
            } else {
                let trimmed = part.trimmingCharacters(in: .whitespacesAndNewlines)
                if !trimmed.isEmpty {
                    let segs = parseInlineSegments(trimmed)
                    blocks.append(.textLine(segs))
                }
            }
        }
        return blocks
    }

    private static func parseInlineSegments(_ text: String) -> [InlineSegment] {
        var segments: [InlineSegment] = []
        var buffer = ""
        var inMath = false
        let chars = Array(text)
        var i = 0
        while i < chars.count {
            if chars[i] == "\\" && i + 1 < chars.count && chars[i + 1] == "$" {
                buffer.append("$")
                i += 2
                continue
            }
            if chars[i] == "$" {
                if !buffer.isEmpty {
                    segments.append(inMath ? .math(buffer) : .plain(buffer))
                    buffer = ""
                }
                inMath.toggle()
                i += 1
                continue
            }
            buffer.append(chars[i])
            i += 1
        }
        if !buffer.isEmpty {
            segments.append(inMath ? .plain("$" + buffer) : .plain(buffer))
        }
        return segments
    }
}
