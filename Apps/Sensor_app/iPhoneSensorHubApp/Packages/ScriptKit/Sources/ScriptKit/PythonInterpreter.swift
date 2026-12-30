import Foundation

// MARK: - Pure-Swift Python-Subset Interpreter with Line-by-Line Debugger

public nonisolated final class PythonInterpreter {
    private enum TokKind: Equatable {
        case indent, dedent, newline, eof
        case ident(String)
        case int(Int)
        case double(Double)
        case string(String)
        case fstring(String)
        case op(String)
    }

    private struct Token {
        let kind: TokKind
        let line: Int
    }

    private indirect enum Expr {
        case lit(ScriptValue, Int)
        case fstring(String, Int)
        case ident(String, Int)
        case list([Expr], Int)
        case dict([(Expr, Expr)], Int)
        case listComp(Expr, String, Expr, Expr?, Int)
        case unary(String, Expr, Int)
        case binary(Expr, String, Expr, Int)
        case index(Expr, Expr?, Expr?, Expr?, Bool, Int) // isSlice
        case attr(Expr, String, Int)
        case call(Expr, [Expr], [(String, Expr)], Int)
        case ternary(Expr, Expr, Expr, Int)
    }

    private indirect enum Stmt {
        case expr(Expr, Int)
        case assign(Expr, Expr, Int)
        case tupleAssign([String], Expr, Int)
        case augAssign(Expr, String, Expr, Int)
        case ifStmt([(Expr, [Stmt])], [Stmt], Int)
        case forStmt([String], Expr, [Stmt], Int)
        case whileStmt(Expr, [Stmt], Int)
        case defStmt(String, [(String, Expr?)], [Stmt], Int)
        case returnStmt(Expr?, Int)
        case breakStmt(Int)
        case continueStmt(Int)
        case passStmt(Int)
        case importStmt(String, String?, Int)
        case withStmt(Expr, String?, [Stmt], Int)
        case tryStmt([Stmt], String?, [Stmt], Int)
    }

    private struct UserFunc {
        let name: String
        let params: [(String, Expr?)]
        let body: [Stmt]
    }

    private enum FlowSignal {
        case none
        case brk
        case cont
        case ret(ScriptValue)
    }

    private let debug: ScriptDebugController
    private var globals: [String: ScriptValue] = [:]
    private var functions: [String: UserFunc] = [:]
    private var scopes: [[String: ScriptValue]] = []
    private var callStack: [(String, Int)] = [("<module>", 1)]
    private var currentLine: Int = 1

    public init(debug: ScriptDebugController) {
        self.debug = debug
    }

    public func execute(source: String) throws {
        let tokens = try Self.tokenize(source)
        var parser = Parser(tokens: tokens)
        let stmts = try parser.parseProgram()
        let flow = try execBlock(stmts)
        if case .ret = flow { return }
    }

    /// Evaluates a watch expression safely without mutating debugger pause state.
    public static func evalQuick(_ exprText: String, locals: [String: ScriptValue]) -> String {
        let trimmed = exprText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "--" }
        let dummy = ScriptDebugController(
            debugEnabled: false, breakpoints: [],
            onPause: { _ in }, onOutput: { _, _ in }, onPlot: { _ in }, onFileMutated: {}
        )
        let interp = PythonInterpreter(debug: dummy)
        interp.globals = locals
        do {
            let tokens = try tokenize(trimmed)
            var p = Parser(tokens: tokens)
            let expr = try p.parseExpr()
            let val = try interp.eval(expr)
            return val.shortString
        } catch {
            return "Err: \(error.localizedDescription)"
        }
    }

    // MARK: Tokenizer

    private static let keywords: Set<String> = [
        "def", "return", "if", "elif", "else", "for", "in", "while", "break", "continue",
        "pass", "and", "or", "not", "True", "False", "None", "import", "from", "as",
        "with", "try", "except"
    ]

    private static func tokenize(_ source: String) throws -> [Token] {
        var tokens: [Token] = []
        var indentStack: [Int] = [0]
        var parenDepth = 0
        let normalized = source.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
        let lines = normalized.split(separator: "\n", omittingEmptySubsequences: false).map(String.init)

        for (zeroLine, rawLine) in lines.enumerated() {
            let lineNo = zeroLine + 1
            let chars = Array(rawLine)
            var idx = 0

            // Count leading indentation only when not inside ()/[]/{}
            var indent = 0
            while idx < chars.count && (chars[idx] == " " || chars[idx] == "\t") {
                indent += chars[idx] == "\t" ? 4 : 1
                idx += 1
            }
            if idx >= chars.count || chars[idx] == "#" { continue }

            if parenDepth == 0 {
                if indent > (indentStack.last ?? 0) {
                    indentStack.append(indent)
                    tokens.append(Token(kind: .indent, line: lineNo))
                } else {
                    while indent < (indentStack.last ?? 0) {
                        indentStack.removeLast()
                        tokens.append(Token(kind: .dedent, line: lineNo))
                    }
                    if indent != (indentStack.last ?? 0) {
                        throw ScriptRuntimeError("Inconsistent indentation", line: lineNo)
                    }
                }
            }

            while idx < chars.count {
                let c = chars[idx]
                if c == " " || c == "\t" { idx += 1; continue }
                if c == "#" { break }

                // f-string or regular string
                if (c == "f" || c == "F" || c == "r" || c == "R"),
                   idx + 1 < chars.count, (chars[idx + 1] == "\"" || chars[idx + 1] == "'") {
                    let isF = (c == "f" || c == "F")
                    let quote = chars[idx + 1]
                    idx += 2
                    let (str, nextIdx) = try readString(chars: chars, start: idx, quote: quote, line: lineNo, raw: !isF)
                    idx = nextIdx
                    tokens.append(Token(kind: isF ? .fstring(str) : .string(str), line: lineNo))
                    continue
                }
                if c == "\"" || c == "'" {
                    idx += 1
                    let (str, nextIdx) = try readString(chars: chars, start: idx, quote: c, line: lineNo, raw: false)
                    idx = nextIdx
                    tokens.append(Token(kind: .string(str), line: lineNo))
                    continue
                }

                // Numbers
                if c.isNumber || (c == "." && idx + 1 < chars.count && chars[idx + 1].isNumber) {
                    var numStr = ""
                    var isFloat = false
                    while idx < chars.count && (chars[idx].isNumber || chars[idx] == "." || chars[idx] == "_") {
                        if chars[idx] == "." { isFloat = true }
                        if chars[idx] != "_" { numStr.append(chars[idx]) }
                        idx += 1
                    }
                    if idx < chars.count && (chars[idx] == "e" || chars[idx] == "E") {
                        isFloat = true
                        numStr.append(chars[idx]); idx += 1
                        if idx < chars.count && (chars[idx] == "+" || chars[idx] == "-") {
                            numStr.append(chars[idx]); idx += 1
                        }
                        while idx < chars.count && chars[idx].isNumber {
                            numStr.append(chars[idx]); idx += 1
                        }
                    }
                    if isFloat {
                        tokens.append(Token(kind: .double(Double(numStr) ?? 0), line: lineNo))
                    } else {
                        tokens.append(Token(kind: .int(Int(numStr) ?? 0), line: lineNo))
                    }
                    continue
                }

                // Identifiers / keywords
                if c.isLetter || c == "_" {
                    var id = ""
                    while idx < chars.count && (chars[idx].isLetter || chars[idx].isNumber || chars[idx] == "_") {
                        id.append(chars[idx]); idx += 1
                    }
                    if keywords.contains(id) {
                        tokens.append(Token(kind: .op(id), line: lineNo))
                    } else {
                        tokens.append(Token(kind: .ident(id), line: lineNo))
                    }
                    continue
                }

                // Multi-char operators
                if idx + 1 < chars.count {
                    let two = String([c, chars[idx + 1]])
                    if ["==", "!=", "<=", ">=", "**", "//", "+=", "-=", "*=", "/=", "%="].contains(two) {
                        tokens.append(Token(kind: .op(two), line: lineNo))
                        idx += 2
                        continue
                    }
                }

                let one = String(c)
                if one == "(" || one == "[" || one == "{" { parenDepth += 1 }
                if one == ")" || one == "]" || one == "}" { parenDepth = Swift.max(0, parenDepth - 1) }
                tokens.append(Token(kind: .op(one), line: lineNo))
                idx += 1
            }

            if parenDepth == 0 {
                tokens.append(Token(kind: .newline, line: lineNo))
            }
        }

        while indentStack.count > 1 {
            indentStack.removeLast()
            tokens.append(Token(kind: .dedent, line: lines.count))
        }
        tokens.append(Token(kind: .eof, line: lines.count))
        return tokens
    }

    private static func readString(chars: [Character], start: Int, quote: Character, line: Int, raw: Bool) throws -> (String, Int) {
        var i = start
        var out = ""
        while i < chars.count {
            let ch = chars[i]
            if !raw && ch == "\\" && i + 1 < chars.count {
                let n = chars[i + 1]
                switch n {
                case "n": out.append("\n")
                case "t": out.append("\t")
                case "r": out.append("\r")
                case "\\": out.append("\\")
                case "\"": out.append("\"")
                case "'": out.append("'")
                default: out.append(n)
                }
                i += 2
                continue
            }
            if ch == quote {
                return (out, i + 1)
            }
            out.append(ch)
            i += 1
        }
        throw ScriptRuntimeError("Unterminated string literal", line: line)
    }

    // MARK: Parser

    private struct Parser {
        let tokens: [Token]
        var pos: Int = 0

        var current: Token { pos < tokens.count ? tokens[pos] : Token(kind: .eof, line: 0) }
        mutating func advance() -> Token {
            let t = current
            if pos < tokens.count { pos += 1 }
            return t
        }
        func isOp(_ s: String) -> Bool {
            if case .op(let v) = current.kind { return v == s }
            return false
        }
        mutating func matchOp(_ s: String) -> Bool {
            if isOp(s) { _ = advance(); return true }
            return false
        }
        mutating func expectOp(_ s: String) throws {
            guard matchOp(s) else {
                throw ScriptRuntimeError("Expected '\(s)'", line: current.line)
            }
        }
        mutating func skipNewlines() {
            while current.kind == .newline { _ = advance() }
        }

        mutating func parseProgram() throws -> [Stmt] {
            var stmts: [Stmt] = []
            skipNewlines()
            while current.kind != .eof {
                stmts.append(try parseStmt())
                skipNewlines()
            }
            return stmts
        }

        mutating func parseSuite() throws -> [Stmt] {
            try expectOp(":")
            if current.kind == .newline {
                skipNewlines()
                guard current.kind == .indent else {
                    throw ScriptRuntimeError("Expected indented block", line: current.line)
                }
                _ = advance()
                var stmts: [Stmt] = []
                skipNewlines()
                while current.kind != .dedent && current.kind != .eof {
                    stmts.append(try parseStmt())
                    skipNewlines()
                }
                if current.kind == .dedent { _ = advance() }
                return stmts
            } else {
                let s = try parseSimpleStmt()
                if current.kind == .newline { _ = advance() }
                return [s]
            }
        }

        mutating func parseStmt() throws -> Stmt {
            let line = current.line
            if matchOp("if") {
                var branches: [(Expr, [Stmt])] = []
                let cond = try parseExpr()
                branches.append((cond, try parseSuite()))
                while matchOp("elif") {
                    let c = try parseExpr()
                    branches.append((c, try parseSuite()))
                }
                var elseBody: [Stmt] = []
                if matchOp("else") { elseBody = try parseSuite() }
                return .ifStmt(branches, elseBody, line)
            }
            if matchOp("for") {
                var vars: [String] = []
                repeat {
                    guard case .ident(let name) = advance().kind else {
                        throw ScriptRuntimeError("Expected loop variable", line: line)
                    }
                    vars.append(name)
                } while matchOp(",")
                try expectOp("in")
                let iterExpr = try parseExpr()
                let body = try parseSuite()
                return .forStmt(vars, iterExpr, body, line)
            }
            if matchOp("while") {
                let cond = try parseExpr()
                let body = try parseSuite()
                return .whileStmt(cond, body, line)
            }
            if matchOp("def") {
                guard case .ident(let name) = advance().kind else {
                    throw ScriptRuntimeError("Expected function name", line: line)
                }
                try expectOp("(")
                var params: [(String, Expr?)] = []
                while !isOp(")") && current.kind != .eof {
                    guard case .ident(let pname) = advance().kind else {
                        throw ScriptRuntimeError("Expected parameter name", line: line)
                    }
                    var defVal: Expr? = nil
                    if matchOp("=") { defVal = try parseExpr() }
                    params.append((pname, defVal))
                    if !matchOp(",") { break }
                }
                try expectOp(")")
                let body = try parseSuite()
                return .defStmt(name, params, body, line)
            }
            if matchOp("with") {
                let ctx = try parseExpr()
                var alias: String? = nil
                if matchOp("as"), case .ident(let a) = advance().kind { alias = a }
                let body = try parseSuite()
                return .withStmt(ctx, alias, body, line)
            }
            if matchOp("try") {
                let tryBody = try parseSuite()
                guard matchOp("except") else {
                    throw ScriptRuntimeError("Expected 'except' block", line: current.line)
                }
                var errName: String? = nil
                if !isOp(":") {
                    _ = advance() // exception type
                    if matchOp("as"), case .ident(let en) = advance().kind { errName = en }
                }
                let exceptBody = try parseSuite()
                return .tryStmt(tryBody, errName, exceptBody, line)
            }

            let stmt = try parseSimpleStmt()
            while matchOp(";") {
                if current.kind == .newline || current.kind == .eof { break }
                _ = try parseSimpleStmt()
            }
            if current.kind == .newline { _ = advance() }
            return stmt
        }

        mutating func parseSimpleStmt() throws -> Stmt {
            let line = current.line
            if matchOp("pass") { return .passStmt(line) }
            if matchOp("break") { return .breakStmt(line) }
            if matchOp("continue") { return .continueStmt(line) }
            if matchOp("return") {
                if current.kind == .newline || current.kind == .eof || isOp(";") {
                    return .returnStmt(nil, line)
                }
                return .returnStmt(try parseExpr(), line)
            }
            if matchOp("import") {
                guard case .ident(let mod) = advance().kind else {
                    throw ScriptRuntimeError("Expected module name", line: line)
                }
                var alias: String? = nil
                if matchOp("as"), case .ident(let a) = advance().kind { alias = a }
                return .importStmt(mod, alias, line)
            }
            if matchOp("from") {
                guard case .ident(let mod) = advance().kind else {
                    throw ScriptRuntimeError("Expected module name", line: line)
                }
                try expectOp("import")
                guard case .ident(let sym) = advance().kind else {
                    throw ScriptRuntimeError("Expected imported symbol", line: line)
                }
                var alias: String? = nil
                if matchOp("as"), case .ident(let a) = advance().kind { alias = a }
                return .importStmt("\(mod).\(sym)", alias ?? sym, line)
            }

            let first = try parseExpr()
            if matchOp(",") {
                // Tuple assignment a, b = expr
                guard case .ident(let firstName, _) = first else {
                    throw ScriptRuntimeError("Unsupported tuple assignment target", line: line)
                }
                var names = [firstName]
                repeat {
                    guard case .ident(let n) = advance().kind else {
                        throw ScriptRuntimeError("Expected identifier in unpacking", line: line)
                    }
                    names.append(n)
                } while matchOp(",")
                try expectOp("=")
                let rhs = try parseExprListOrSingle()
                return .tupleAssign(names, rhs, line)
            }
            for aug in ["+=", "-=", "*=", "/=", "%="] {
                if matchOp(aug) {
                    return .augAssign(first, aug, try parseExpr(), line)
                }
            }
            if matchOp("=") {
                return .assign(first, try parseExprListOrSingle(), line)
            }
            return .expr(first, line)
        }

        mutating func parseExprListOrSingle() throws -> Expr {
            let line = current.line
            let first = try parseExpr()
            if matchOp(",") {
                var items = [first]
                while current.kind != .newline && current.kind != .eof && !isOp(";") {
                    items.append(try parseExpr())
                    if !matchOp(",") { break }
                }
                return .list(items, line)
            }
            return first
        }

        mutating func parseExpr() throws -> Expr {
            let line = current.line
            let e = try parseOr()
            if matchOp("if") {
                let cond = try parseOr()
                try expectOp("else")
                let alt = try parseExpr()
                return .ternary(cond, e, alt, line)
            }
            return e
        }

        mutating func parseOr() throws -> Expr {
            var left = try parseAnd()
            while matchOp("or") {
                left = .binary(left, "or", try parseAnd(), current.line)
            }
            return left
        }

        mutating func parseAnd() throws -> Expr {
            var left = try parseNot()
            while matchOp("and") {
                left = .binary(left, "and", try parseNot(), current.line)
            }
            return left
        }

        mutating func parseNot() throws -> Expr {
            if matchOp("not") {
                return .unary("not", try parseNot(), current.line)
            }
            return try parseCompare()
        }

        mutating func parseCompare() throws -> Expr {
            var left = try parseAdd()
            let ops = ["==", "!=", "<", "<=", ">", ">=", "in"]
            while true {
                if isOp("not"), pos + 1 < tokens.count, case .op("in") = tokens[pos + 1].kind {
                    _ = advance(); _ = advance()
                    left = .binary(left, "not in", try parseAdd(), current.line)
                    continue
                }
                var matched = false
                for op in ops where matchOp(op) {
                    left = .binary(left, op, try parseAdd(), current.line)
                    matched = true
                    break
                }
                if !matched { break }
            }
            return left
        }

        mutating func parseAdd() throws -> Expr {
            var left = try parseMul()
            while true {
                if matchOp("+") { left = .binary(left, "+", try parseMul(), current.line) }
                else if matchOp("-") { left = .binary(left, "-", try parseMul(), current.line) }
                else { break }
            }
            return left
        }

        mutating func parseMul() throws -> Expr {
            var left = try parseUnary()
            while true {
                if matchOp("*") { left = .binary(left, "*", try parseUnary(), current.line) }
                else if matchOp("/") { left = .binary(left, "/", try parseUnary(), current.line) }
                else if matchOp("//") { left = .binary(left, "//", try parseUnary(), current.line) }
                else if matchOp("%") { left = .binary(left, "%", try parseUnary(), current.line) }
                else { break }
            }
            return left
        }

        mutating func parseUnary() throws -> Expr {
            if matchOp("-") { return .unary("-", try parseUnary(), current.line) }
            if matchOp("+") { return try parseUnary() }
            return try parsePow()
        }

        mutating func parsePow() throws -> Expr {
            let base = try parsePostfix()
            if matchOp("**") {
                return .binary(base, "**", try parseUnary(), current.line)
            }
            return base
        }

        mutating func parsePostfix() throws -> Expr {
            var expr = try parsePrimary()
            while true {
                let line = current.line
                if matchOp("(") {
                    var args: [Expr] = []
                    var kwargs: [(String, Expr)] = []
                    while !isOp(")") && current.kind != .eof {
                        if case .ident(let k) = current.kind,
                           pos + 1 < tokens.count, case .op("=") = tokens[pos + 1].kind {
                            _ = advance(); _ = advance()
                            kwargs.append((k, try parseExpr()))
                        } else {
                            args.append(try parseExpr())
                        }
                        if !matchOp(",") { break }
                    }
                    try expectOp(")")
                    expr = .call(expr, args, kwargs, line)
                } else if matchOp("[") {
                    var startE: Expr? = nil
                    var endE: Expr? = nil
                    var stepE: Expr? = nil
                    var isSlice = false
                    if !isOp(":") && !isOp("]") { startE = try parseExpr() }
                    if matchOp(":") {
                        isSlice = true
                        if !isOp(":") && !isOp("]") { endE = try parseExpr() }
                        if matchOp(":") {
                            if !isOp("]") { stepE = try parseExpr() }
                        }
                    }
                    try expectOp("]")
                    expr = .index(expr, startE, endE, stepE, isSlice, line)
                } else if matchOp(".") {
                    guard case .ident(let name) = advance().kind else {
                        throw ScriptRuntimeError("Expected attribute name", line: line)
                    }
                    expr = .attr(expr, name, line)
                } else {
                    break
                }
            }
            return expr
        }

        mutating func parsePrimary() throws -> Expr {
            let tok = current
            switch tok.kind {
            case .int(let v): _ = advance(); return .lit(.int(v), tok.line)
            case .double(let v): _ = advance(); return .lit(.double(v), tok.line)
            case .string(let s): _ = advance(); return .lit(.string(s), tok.line)
            case .fstring(let s): _ = advance(); return .fstring(s, tok.line)
            case .ident(let n): _ = advance(); return .ident(n, tok.line)
            case .op("True"): _ = advance(); return .lit(.bool(true), tok.line)
            case .op("False"): _ = advance(); return .lit(.bool(false), tok.line)
            case .op("None"): _ = advance(); return .lit(.none, tok.line)
            case .op("("):
                _ = advance()
                if matchOp(")") { return .list([], tok.line) }
                let first = try parseExpr()
                if matchOp(",") {
                    var elems = [first]
                    while !isOp(")") && current.kind != .eof {
                        elems.append(try parseExpr())
                        if !matchOp(",") { break }
                    }
                    try expectOp(")")
                    return .list(elems, tok.line)
                }
                try expectOp(")")
                return first
            case .op("["):
                _ = advance()
                if matchOp("]") { return .list([], tok.line) }
                let first = try parseExpr()
                if matchOp("for") {
                    guard case .ident(let vname) = advance().kind else {
                        throw ScriptRuntimeError("Expected comprehension variable", line: tok.line)
                    }
                    try expectOp("in")
                    let iterE = try parseExpr()
                    var filterE: Expr? = nil
                    if matchOp("if") { filterE = try parseExpr() }
                    try expectOp("]")
                    return .listComp(first, vname, iterE, filterE, tok.line)
                }
                var elems = [first]
                while matchOp(",") {
                    if isOp("]") { break }
                    elems.append(try parseExpr())
                }
                try expectOp("]")
                return .list(elems, tok.line)
            case .op("{"):
                _ = advance()
                var pairs: [(Expr, Expr)] = []
                while !isOp("}") && current.kind != .eof {
                    let k = try parseExpr()
                    try expectOp(":")
                    let v = try parseExpr()
                    pairs.append((k, v))
                    if !matchOp(",") { break }
                }
                try expectOp("}")
                return .dict(pairs, tok.line)
            default:
                throw ScriptRuntimeError("Unexpected token at line \(tok.line)", line: tok.line)
            }
        }
    }

    // MARK: Scope Helpers

    private func getVar(_ name: String) -> ScriptValue? {
        for i in stride(from: scopes.count - 1, through: 0, by: -1) {
            if let v = scopes[i][name] { return v }
        }
        return globals[name]
    }

    private func setVar(_ name: String, value: ScriptValue) {
        if !scopes.isEmpty {
            scopes[scopes.count - 1][name] = value
        } else {
            globals[name] = value
        }
    }

    private func mergedLocals() -> [String: ScriptValue] {
        var out = globals
        for sc in scopes {
            for (k, v) in sc { out[k] = v }
        }
        return out
    }

    private func execBlock(_ stmts: [Stmt]) throws -> FlowSignal {
        for stmt in stmts {
            let sig = try execStmt(stmt)
            if case .none = sig { continue }
            return sig
        }
        return .none
    }

    private func execStmt(_ stmt: Stmt) throws -> FlowSignal {
        switch stmt {
        case .passStmt(let l):
            try pauseCheck(l); return .none
        case .breakStmt(let l):
            try pauseCheck(l); return .brk
        case .continueStmt(let l):
            try pauseCheck(l); return .cont
        case .returnStmt(let expr, let l):
            try pauseCheck(l)
            let v = try expr.map { try eval($0) } ?? .none
            return .ret(v)
        case .importStmt(let mod, let alias, let l):
            try pauseCheck(l)
            if mod == "math" || mod == "statistics" || mod == "json" || mod == "csv" {
                setVar(alias ?? mod, value: .custom("module", mod))
            } else if mod.contains(".") {
                let parts = mod.split(separator: ".").map(String.init)
                if parts.count == 2 {
                    setVar(alias ?? parts[1], value: .custom("modfunc", mod))
                }
            } else {
                setVar(alias ?? mod, value: .custom("module", mod))
            }
            return .none
        case .expr(let e, let l):
            try pauseCheck(l)
            _ = try eval(e)
            return .none
        case .assign(let target, let rhs, let l):
            try pauseCheck(l)
            let val = try eval(rhs)
            try assignTarget(target, value: val, line: l)
            return .none
        case .tupleAssign(let names, let rhs, let l):
            try pauseCheck(l)
            let val = try eval(rhs)
            guard case .array(let arr) = val, arr.count >= names.count else {
                throw ScriptRuntimeError("Cannot unpack into \(names.count) variables", line: l)
            }
            for (i, n) in names.enumerated() { setVar(n, value: arr[i]) }
            return .none
        case .augAssign(let target, let op, let rhs, let l):
            try pauseCheck(l)
            let cur = try eval(target)
            let r = try eval(rhs)
            let bin = String(op.dropLast())
            let res = try applyBinary(cur, bin, r, line: l)
            try assignTarget(target, value: res, line: l)
            return .none
        case .ifStmt(let branches, let elseBody, let l):
            try pauseCheck(l)
            for (cond, body) in branches {
                if try eval(cond).isTruthy {
                    return try execBlock(body)
                }
            }
            return try execBlock(elseBody)
        case .forStmt(let vars, let iterExpr, let body, let l):
            try pauseCheck(l)
            let iterVal = try eval(iterExpr)
            let items = try iterableItems(iterVal, line: l)
            for item in items {
                try debug.checkCancelled()
                if vars.count == 1 {
                    setVar(vars[0], value: item)
                } else if case .array(let arr) = item, arr.count >= vars.count {
                    for (i, n) in vars.enumerated() { setVar(n, value: arr[i]) }
                } else {
                    throw ScriptRuntimeError("Loop unpacking mismatch", line: l)
                }
                let sig = try execBlock(body)
                if case .brk = sig { break }
                if case .ret = sig { return sig }
            }
            return .none
        case .whileStmt(let cond, let body, let l):
            try pauseCheck(l)
            while try eval(cond).isTruthy {
                try debug.checkCancelled()
                let sig = try execBlock(body)
                if case .brk = sig { break }
                if case .ret = sig { return sig }
            }
            return .none
        case .defStmt(let name, let params, let body, let l):
            try pauseCheck(l)
            functions[name] = UserFunc(name: name, params: params, body: body)
            return .none
        case .withStmt(let ctxExpr, let alias, let body, let l):
            try pauseCheck(l)
            let handle = try eval(ctxExpr)
            if let alias { setVar(alias, value: handle) }
            let sig = try execBlock(body)
            if case .fileHandle(let fh) = handle {
                try fh.flushAndClose()
                debug.notifyFileMutated()
            }
            return sig
        case .tryStmt(let tryBody, let errName, let exceptBody, let l):
            try pauseCheck(l)
            do {
                return try execBlock(tryBody)
            } catch let err as ScriptRuntimeError {
                if err.message.contains("stopped by user") || err.message.contains("safety limit") {
                    throw err
                }
                if let errName { setVar(errName, value: .string(err.message)) }
                return try execBlock(exceptBody)
            }
        }
    }

    private func pauseCheck(_ line: Int) throws {
        currentLine = line
        callStack[callStack.count - 1] = (callStack.last?.0 ?? "<module>", line)
        try debug.beforeStatement(
            line: line,
            depth: scopes.count,
            callStack: callStack,
            locals: mergedLocals()
        )
    }

    private func assignTarget(_ target: Expr, value: ScriptValue, line: Int) throws {
        switch target {
        case .ident(let name, _):
            setVar(name, value: value)
        case .index(let objExpr, let keyExpr, _, _, false, _):
            guard let keyExpr else { throw ScriptRuntimeError("Invalid assignment index", line: line) }
            let key = try eval(keyExpr)
            if case .ident(let name, _) = objExpr, var container = getVar(name) {
                switch container {
                case .array(var arr):
                    guard let rawIdx = key.asInt else { throw ScriptRuntimeError("List index must be int", line: line) }
                    let idx = rawIdx < 0 ? arr.count + rawIdx : rawIdx
                    guard idx >= 0 && idx < arr.count else { throw ScriptRuntimeError("Index out of range", line: line) }
                    arr[idx] = value
                    container = .array(arr)
                case .dict(var d):
                    d[key.displayString] = value
                    container = .dict(d)
                default:
                    throw ScriptRuntimeError("Object does not support item assignment", line: line)
                }
                setVar(name, value: container)
            } else {
                throw ScriptRuntimeError("Complex item assignment target not supported", line: line)
            }
        default:
            throw ScriptRuntimeError("Invalid assignment target", line: line)
        }
    }

    private func iterableItems(_ v: ScriptValue, line: Int) throws -> [ScriptValue] {
        switch v {
        case .array(let a): return a
        case .dict(let d): return d.keys.sorted().map { .string($0) }
        case .string(let s): return s.map { .string(String($0)) }
        case .fileHandle(let fh):
            var out: [ScriptValue] = []
            while let l = fh.readLine() { out.append(.string(l)) }
            return out
        default:
            throw ScriptRuntimeError("Value of type \(v.typeName) is not iterable", line: line)
        }
    }

    // MARK: Expression Evaluation

    private func eval(_ expr: Expr) throws -> ScriptValue {
        switch expr {
        case .lit(let v, _): return v
        case .fstring(let template, let l): return try evalFString(template, line: l)
        case .ident(let name, let l):
            if let v = getVar(name) { return v }
            if functions[name] != nil { return .custom("func", name) }
            throw ScriptRuntimeError("Name '\(name)' is not defined", line: l)
        case .list(let items, _):
            return .array(try items.map { try eval($0) })
        case .dict(let pairs, _):
            var d: [String: ScriptValue] = [:]
            for (kE, vE) in pairs {
                let k = try eval(kE).displayString
                d[k] = try eval(vE)
            }
            return .dict(d)
        case .listComp(let bodyE, let vname, let iterE, let filtE, let l):
            let items = try iterableItems(try eval(iterE), line: l)
            var out: [ScriptValue] = []
            scopes.append([:])
            defer { scopes.removeLast() }
            for item in items {
                setVar(vname, value: item)
                if let filtE, !(try eval(filtE).isTruthy) { continue }
                out.append(try eval(bodyE))
            }
            return .array(out)
        case .unary(let op, let e, let l):
            let v = try eval(e)
            if op == "not" { return .bool(!v.isTruthy) }
            if op == "-" {
                if case .int(let i) = v { return .int(-i) }
                if let d = v.asDouble { return .double(-d) }
            }
            throw ScriptRuntimeError("Invalid unary operand for '\(op)'", line: l)
        case .binary(let lExpr, let op, let rExpr, let l):
            if op == "and" {
                let lv = try eval(lExpr)
                return lv.isTruthy ? try eval(rExpr) : lv
            }
            if op == "or" {
                let lv = try eval(lExpr)
                return lv.isTruthy ? lv : try eval(rExpr)
            }
            let lv = try eval(lExpr)
            let rv = try eval(rExpr)
            return try applyBinary(lv, op, rv, line: l)
        case .ternary(let cond, let yes, let no, _):
            return try eval(cond).isTruthy ? try eval(yes) : try eval(no)
        case .index(let objE, let sE, let eE, let stE, let isSlice, let l):
            let obj = try eval(objE)
            if isSlice {
                let step = try stE.map { try eval($0).asInt ?? 1 } ?? 1
                guard step != 0 else { throw ScriptRuntimeError("Slice step cannot be zero", line: l) }
                switch obj {
                case .array(let arr):
                    return .array(sliceArray(arr, start: try sE.map { try eval($0).asInt ?? 0 }, end: try eE.map { try eval($0).asInt ?? arr.count }, step: step))
                case .string(let s):
                    let chars = Array(s)
                    let sliced = sliceArray(chars, start: try sE.map { try eval($0).asInt ?? 0 }, end: try eE.map { try eval($0).asInt ?? chars.count }, step: step)
                    return .string(String(sliced))
                default:
                    throw ScriptRuntimeError("Type \(obj.typeName) is not sliceable", line: l)
                }
            }
            guard let sE else { throw ScriptRuntimeError("Missing index expression", line: l) }
            let key = try eval(sE)
            switch obj {
            case .array(let arr):
                guard let raw = key.asInt else { throw ScriptRuntimeError("Index must be int", line: l) }
                let idx = raw < 0 ? arr.count + raw : raw
                guard idx >= 0 && idx < arr.count else { throw ScriptRuntimeError("Index out of range", line: l) }
                return arr[idx]
            case .dict(let d):
                guard let v = d[key.displayString] else {
                    throw ScriptRuntimeError("KeyError: '\(key.displayString)'", line: l)
                }
                return v
            case .string(let s):
                let chars = Array(s)
                guard let raw = key.asInt else { throw ScriptRuntimeError("String index must be int", line: l) }
                let idx = raw < 0 ? chars.count + raw : raw
                guard idx >= 0 && idx < chars.count else { throw ScriptRuntimeError("String index out of range", line: l) }
                return .string(String(chars[idx]))
            default:
                throw ScriptRuntimeError("Type \(obj.typeName) is not subscriptable", line: l)
            }
        case .attr(let objE, let name, let l):
            let obj = try eval(objE)
            if case .custom("module", let modAny) = obj, let mod = modAny as? String {
                if mod == "math" {
                    if name == "pi" { return .double(.pi) }
                    if name == "e" { return .double(M_E) }
                }
                return .custom("modfunc", "\(mod).\(name)")
            }
            throw ScriptRuntimeError("Unknown attribute '\(name)' on \(obj.typeName)", line: l)
        case .call(let callee, let argEs, let kwargEs, let l):
            let args = try argEs.map { try eval($0) }
            var kwargs: [String: ScriptValue] = [:]
            for (k, ve) in kwargEs { kwargs[k] = try eval(ve) }
            return try invoke(callee: callee, args: args, kwargs: kwargs, line: l)
        }
    }

    private func sliceArray<T>(_ arr: [T], start: Int?, end: Int?, step: Int) -> [T] {
        let n = arr.count
        var result: [T] = []
        if step > 0 {
            var s = start ?? 0
            var e = end ?? n
            if s < 0 { s += n }
            if e < 0 { e += n }
            s = Swift.max(0, Swift.min(n, s))
            e = Swift.max(0, Swift.min(n, e))
            var i = s
            while i < e { result.append(arr[i]); i += step }
        } else {
            var s = start ?? (n - 1)
            var e = end ?? -1
            if s < 0 { s += n }
            if end != nil && e < 0 { e += n }
            s = Swift.max(-1, Swift.min(n - 1, s))
            e = Swift.max(-1, Swift.min(n - 1, e))
            var i = s
            while i > e { result.append(arr[i]); i += step }
        }
        return result
    }

    private func applyBinary(_ l: ScriptValue, _ op: String, _ r: ScriptValue, line: Int) throws -> ScriptValue {
        switch op {
        case "+":
            if case .string(let a) = l, case .string(let b) = r { return .string(a + b) }
            if case .array(let a) = l, case .array(let b) = r { return .array(a + b) }
            if case .int(let a) = l, case .int(let b) = r { return .int(a + b) }
            if let a = l.asDouble, let b = r.asDouble { return .double(a + b) }
        case "-":
            if case .int(let a) = l, case .int(let b) = r { return .int(a - b) }
            if let a = l.asDouble, let b = r.asDouble { return .double(a - b) }
        case "*":
            if case .string(let s) = l, let n = r.asInt { return .string(String(repeating: s, count: Swift.max(0, n))) }
            if case .int(let a) = l, case .int(let b) = r { return .int(a * b) }
            if let a = l.asDouble, let b = r.asDouble { return .double(a * b) }
        case "/":
            if let a = l.asDouble, let b = r.asDouble {
                guard b != 0 else { throw ScriptRuntimeError("ZeroDivisionError", line: line) }
                return .double(a / b)
            }
        case "//":
            if let a = l.asDouble, let b = r.asDouble {
                guard b != 0 else { throw ScriptRuntimeError("ZeroDivisionError", line: line) }
                return .int(Int(floor(a / b)))
            }
        case "%":
            if case .int(let a) = l, case .int(let b) = r {
                guard b != 0 else { throw ScriptRuntimeError("ZeroDivisionError", line: line) }
                return .int(a % b)
            }
            if let a = l.asDouble, let b = r.asDouble {
                guard b != 0 else { throw ScriptRuntimeError("ZeroDivisionError", line: line) }
                return .double(a.truncatingRemainder(dividingBy: b))
            }
        case "**":
            if let a = l.asDouble, let b = r.asDouble { return .double(pow(a, b)) }
        case "==": return .bool(l.equals(r))
        case "!=": return .bool(!l.equals(r))
        case "<", "<=", ">", ">=":
            if case .string(let a) = l, case .string(let b) = r {
                if op == "<" { return .bool(a < b) }
                if op == "<=" { return .bool(a <= b) }
                if op == ">" { return .bool(a > b) }
                return .bool(a >= b)
            }
            if let a = l.asDouble, let b = r.asDouble {
                if op == "<" { return .bool(a < b) }
                if op == "<=" { return .bool(a <= b) }
                if op == ">" { return .bool(a > b) }
                return .bool(a >= b)
            }
        case "in", "not in":
            let present: Bool
            switch r {
            case .array(let arr): present = arr.contains(where: { $0.equals(l) })
            case .dict(let d): present = d[l.displayString] != nil
            case .string(let s): present = s.contains(l.displayString)
            default: throw ScriptRuntimeError("Right side of 'in' must be iterable", line: line)
            }
            return .bool(op == "in" ? present : !present)
        default: break
        }
        throw ScriptRuntimeError("Unsupported operand types for '\(op)': \(l.typeName) and \(r.typeName)", line: line)
    }

    private func evalFString(_ template: String, line: Int) throws -> ScriptValue {
        let chars = Array(template)
        var i = 0
        var out = ""
        while i < chars.count {
            if chars[i] == "{" {
                if i + 1 < chars.count && chars[i + 1] == "{" {
                    out.append("{"); i += 2; continue
                }
                i += 1
                var depth = 1
                var inner = ""
                while i < chars.count && depth > 0 {
                    if chars[i] == "{" { depth += 1 }
                    else if chars[i] == "}" { depth -= 1; if depth == 0 { break } }
                    inner.append(chars[i])
                    i += 1
                }
                if i < chars.count && chars[i] == "}" { i += 1 }
                // Support optional format spec like {val:.4f}
                var exprStr = inner
                var spec = ""
                if let colonIdx = inner.lastIndex(of: ":") {
                    let candidate = String(inner[inner.index(after: colonIdx)...])
                    if candidate.hasPrefix(".") || candidate.hasSuffix("f") || candidate.hasSuffix("d") || candidate.hasSuffix("g") {
                        exprStr = String(inner[..<colonIdx])
                        spec = candidate
                    }
                }
                let tokens = try Self.tokenize(exprStr)
                var p = Parser(tokens: tokens)
                let val = try eval(try p.parseExpr())
                if !spec.isEmpty, let d = val.asDouble {
                    if spec.hasSuffix("d") {
                        out += String(Int(d))
                    } else {
                        let digits = spec.filter(\.isNumber)
                        let prec = Int(digits) ?? 2
                        out += String(format: "%.\(prec)f", d)
                    }
                } else {
                    out += val.displayString
                }
                continue
            }
            if chars[i] == "}" && i + 1 < chars.count && chars[i + 1] == "}" {
                out.append("}"); i += 2; continue
            }
            out.append(chars[i]); i += 1
        }
        return .string(out)
    }

    // MARK: Invocation & Built-ins

    private func invoke(callee: Expr, args: [ScriptValue], kwargs: [String: ScriptValue], line: Int) throws -> ScriptValue {
        if case .ident(let name, _) = callee {
            if let fn = functions[name] {
                return try callUserFunc(fn, args: args, kwargs: kwargs, line: line)
            }
            if let val = getVar(name), case .custom("modfunc", let fAny) = val, let fq = fAny as? String {
                return try callModuleFunc(fq, args: args, line: line)
            }
            return try callBuiltin(name, args: args, kwargs: kwargs, line: line)
        }
        if case .attr(let objE, let method, _) = callee {
            let obj = try eval(objE)
            if case .custom("module", let mAny) = obj, let mod = mAny as? String {
                return try callModuleFunc("\(mod).\(method)", args: args, line: line)
            }
            return try callMethod(obj: obj, objExpr: objE, method: method, args: args, line: line)
        }
        throw ScriptRuntimeError("Object is not callable", line: line)
    }

    private func callUserFunc(_ fn: UserFunc, args: [ScriptValue], kwargs: [String: ScriptValue], line: Int) throws -> ScriptValue {
        guard scopes.count < 128 else { throw ScriptRuntimeError("RecursionError: maximum depth exceeded", line: line) }
        var frame: [String: ScriptValue] = [:]
        for (idx, (pname, defExpr)) in fn.params.enumerated() {
            if idx < args.count {
                frame[pname] = args[idx]
            } else if let kw = kwargs[pname] {
                frame[pname] = kw
            } else if let defExpr {
                frame[pname] = try eval(defExpr)
            } else {
                throw ScriptRuntimeError("Missing required argument '\(pname)' for \(fn.name)", line: line)
            }
        }
        scopes.append(frame)
        callStack.append((fn.name, line))
        defer {
            scopes.removeLast()
            callStack.removeLast()
        }
        let sig = try execBlock(fn.body)
        if case .ret(let val) = sig { return val }
        return .none
    }

    private func callModuleFunc(_ fq: String, args: [ScriptValue], line: Int) throws -> ScriptValue {
        let nums = args.compactMap(\.asDouble)
        switch fq {
        case "math.sqrt": return .double(sqrt(nums.first ?? 0))
        case "math.sin": return .double(sin(nums.first ?? 0))
        case "math.cos": return .double(cos(nums.first ?? 0))
        case "math.tan": return .double(tan(nums.first ?? 0))
        case "math.asin": return .double(asin(nums.first ?? 0))
        case "math.acos": return .double(acos(nums.first ?? 0))
        case "math.atan": return .double(atan(nums.first ?? 0))
        case "math.atan2": return .double(atan2(nums.first ?? 0, nums.dropFirst().first ?? 0))
        case "math.pow": return .double(pow(nums.first ?? 0, nums.dropFirst().first ?? 0))
        case "math.log": return .double(nums.count >= 2 ? log(nums[0]) / log(nums[1]) : log(nums.first ?? 0))
        case "math.log10": return .double(log10(nums.first ?? 0))
        case "math.exp": return .double(exp(nums.first ?? 0))
        case "math.floor": return .int(Int(floor(nums.first ?? 0)))
        case "math.ceil": return .int(Int(ceil(nums.first ?? 0)))
        case "math.fabs": return .double(Swift.abs(nums.first ?? 0))
        case "math.isnan": return .bool((nums.first ?? 0).isNaN)
        case "math.isinf": return .bool((nums.first ?? 0).isInfinite)
        case "statistics.mean":
            guard let first = args.first, case .array(let a) = first else { return .double(.nan) }
            return .double(ScriptStats.mean(a.compactMap(\.asDouble)))
        case "statistics.median":
            guard let first = args.first, case .array(let a) = first else { return .double(.nan) }
            return .double(ScriptStats.median(a.compactMap(\.asDouble)))
        case "statistics.stdev":
            guard let first = args.first, case .array(let a) = first else { return .double(.nan) }
            return .double(ScriptStats.sd(a.compactMap(\.asDouble)))
        case "statistics.variance":
            guard let first = args.first, case .array(let a) = first else { return .double(.nan) }
            return .double(ScriptStats.variance(a.compactMap(\.asDouble)))
        case "json.loads":
            guard let raw = args.first?.displayString.data(using: .utf8),
                  let obj = try? JSONSerialization.jsonObject(with: raw) else {
                throw ScriptRuntimeError("Invalid JSON string", line: line)
            }
            return fromJSON(obj)
        case "json.dumps":
            guard let obj = args.first.map(toJSON),
                  JSONSerialization.isValidJSONObject(obj),
                  let data = try? JSONSerialization.data(withJSONObject: obj, options: [.prettyPrinted, .sortedKeys]),
                  let str = String(data: data, encoding: .utf8) else {
                return .string(args.first?.displayString ?? "null")
            }
            return .string(str)
        case "csv.reader":
            if let first = args.first, case .fileHandle(let fh) = first {
                var rows: [ScriptValue] = []
                while let l = fh.readLine() {
                    let trimmed = l.trimmingCharacters(in: .newlines)
                    if trimmed.isEmpty { continue }
                    rows.append(.array(ScriptFileStore.splitCSVRow(trimmed).map { .string($0) }))
                }
                return .array(rows)
            }
            return .array([])
        case "csv.DictReader":
            if let first = args.first, case .fileHandle(let fh) = first {
                let text = fh.readAll()
                let parsed = ScriptFileStore.parseCSVText(text)
                return .array(parsed.rows.map { row in
                    var d: [String: ScriptValue] = [:]
                    for (i, h) in parsed.headers.enumerated() {
                        d[h] = .string(i < row.count ? row[i] : "")
                    }
                    return .dict(d)
                })
            }
            return .array([])
        default:
            throw ScriptRuntimeError("Unsupported function '\(fq)'", line: line)
        }
    }

    private func fromJSON(_ obj: Any) -> ScriptValue {
        if obj is NSNull { return .none }
        if let num = obj as? NSNumber {
            if CFGetTypeID(num) == CFBooleanGetTypeID() { return .bool(num.boolValue) }
            let d = num.doubleValue
            return d.rounded() == d && Swift.abs(d) < 1e15 ? .int(num.intValue) : .double(d)
        }
        if let s = obj as? String { return .string(s) }
        if let a = obj as? [Any] { return .array(a.map(fromJSON)) }
        if let d = obj as? [String: Any] {
            var out: [String: ScriptValue] = [:]
            for (k, v) in d { out[k] = fromJSON(v) }
            return .dict(out)
        }
        return .string(String(describing: obj))
    }

    private func toJSON(_ v: ScriptValue) -> Any {
        switch v {
        case .none: return NSNull()
        case .bool(let b): return b
        case .int(let i): return i
        case .double(let d): return d.isFinite ? d : NSNull()
        case .string(let s): return s
        case .array(let a): return a.map(toJSON)
        case .dict(let d):
            var out: [String: Any] = [:]
            for (k, item) in d { out[k] = toJSON(item) }
            return out
        default: return v.displayString
        }
    }

    private func callMethod(obj: ScriptValue, objExpr: Expr, method: String, args: [ScriptValue], line: Int) throws -> ScriptValue {
        switch obj {
        case .array(var arr):
            switch method {
            case "append":
                if let item = args.first { arr.append(item) }
                if case .ident(let name, _) = objExpr { setVar(name, value: .array(arr)) }
                return .none
            case "pop":
                guard !arr.isEmpty else { throw ScriptRuntimeError("pop from empty list", line: line) }
                let idx = args.first?.asInt ?? (arr.count - 1)
                let rem = arr.remove(at: Swift.max(0, Swift.min(arr.count - 1, idx)))
                if case .ident(let name, _) = objExpr { setVar(name, value: .array(arr)) }
                return rem
            case "clear":
                arr.removeAll()
                if case .ident(let name, _) = objExpr { setVar(name, value: .array(arr)) }
                return .none
            default:
                throw ScriptRuntimeError("Unknown list method '.\(method)'", line: line)
            }
        case .dict(let d):
            switch method {
            case "keys": return .array(d.keys.sorted().map { .string($0) })
            case "values": return .array(d.keys.sorted().compactMap { d[$0] })
            case "items": return .array(d.keys.sorted().compactMap { k in d[k].map { .array([.string(k), $0]) } })
            case "get":
                let key = args.first?.displayString ?? ""
                return d[key] ?? (args.count > 1 ? args[1] : .none)
            default:
                throw ScriptRuntimeError("Unknown dict method '.\(method)'", line: line)
            }
        case .string(let s):
            switch method {
            case "strip": return .string(s.trimmingCharacters(in: .whitespacesAndNewlines))
            case "lower": return .string(s.lowercased())
            case "upper": return .string(s.uppercased())
            case "split":
                if let sep = args.first?.displayString, !sep.isEmpty {
                    return .array(s.components(separatedBy: sep).map { .string($0) })
                }
                return .array(s.split(whereSeparator: { $0.isWhitespace }).map { .string(String($0)) })
            case "join":
                guard let first = args.first, case .array(let items) = first else { return .string("") }
                return .string(items.map(\.displayString).joined(separator: s))
            case "replace":
                guard args.count >= 2 else { return .string(s) }
                return .string(s.replacingOccurrences(of: args[0].displayString, with: args[1].displayString))
            case "startswith": return .bool(s.hasPrefix(args.first?.displayString ?? ""))
            case "endswith": return .bool(s.hasSuffix(args.first?.displayString ?? ""))
            case "find":
                let sub = args.first?.displayString ?? ""
                guard let range = s.range(of: sub) else { return .int(-1) }
                return .int(s.distance(from: s.startIndex, to: range.lowerBound))
            default:
                throw ScriptRuntimeError("Unknown str method '.\(method)'", line: line)
            }
        case .fileHandle(let fh):
            switch method {
            case "read": return .string(fh.readAll())
            case "readline": return .string(fh.readLine() ?? "")
            case "readlines":
                var out: [ScriptValue] = []
                while let l = fh.readLine() { out.append(.string(l)) }
                return .array(out)
            case "write":
                let text = args.first?.displayString ?? ""
                fh.write(text)
                return .int(text.count)
            case "close":
                try fh.flushAndClose()
                debug.notifyFileMutated()
                return .none
            default:
                throw ScriptRuntimeError("Unknown file method '.\(method)'", line: line)
            }
        default:
            throw ScriptRuntimeError("Method '.\(method)' not available on \(obj.typeName)", line: line)
        }
    }

    private func callBuiltin(_ name: String, args: [ScriptValue], kwargs: [String: ScriptValue], line: Int) throws -> ScriptValue {
        switch name {
        case "print":
            let sep = kwargs["sep"]?.displayString ?? " "
            let end = kwargs["end"]?.displayString ?? "\n"
            debug.emitStdout(args.map(\.displayString).joined(separator: sep) + end)
            return .none
        case "len":
            guard let v = args.first else { return .int(0) }
            switch v {
            case .array(let a): return .int(a.count)
            case .dict(let d): return .int(d.count)
            case .string(let s): return .int(s.count)
            default: throw ScriptRuntimeError("Object of type \(v.typeName) has no len()", line: line)
            }
        case "range":
            let start = args.count >= 2 ? (args[0].asInt ?? 0) : 0
            let stop = args.count == 1 ? (args[0].asInt ?? 0) : (args.count >= 2 ? (args[1].asInt ?? 0) : 0)
            let step = args.count >= 3 ? (args[2].asInt ?? 1) : 1
            guard step != 0 else { throw ScriptRuntimeError("range() step cannot be zero", line: line) }
            var out: [ScriptValue] = []
            var i = start
            if step > 0 { while i < stop && out.count < 50_000 { out.append(.int(i)); i += step } }
            else { while i > stop && out.count < 50_000 { out.append(.int(i)); i += step } }
            return .array(out)
        case "sum":
            guard let first = args.first, case .array(let a) = first else { return .int(0) }
            return .double(a.compactMap(\.asDouble).reduce(0, +))
        case "min":
            let seq: [ScriptValue] = (args.count == 1 && { if case .array = args[0] { return true }; return false }())
                ? { if case .array(let a) = args[0] { return a }; return [] }() : args
            let nums = seq.compactMap(\.asDouble)
            return nums.min().map { .double($0) } ?? .none
        case "max":
            let seq: [ScriptValue] = (args.count == 1 && { if case .array = args[0] { return true }; return false }())
                ? { if case .array(let a) = args[0] { return a }; return [] }() : args
            let nums = seq.compactMap(\.asDouble)
            return nums.max().map { .double($0) } ?? .none
        case "abs":
            guard let d = args.first?.asDouble else { return .int(0) }
            return .double(Swift.abs(d))
        case "round":
            guard let d = args.first?.asDouble else { return .int(0) }
            let nd = args.count > 1 ? (args[1].asInt ?? 0) : 0
            if nd <= 0 { return .int(Int(d.rounded())) }
            let f = pow(10.0, Double(nd))
            return .double((d * f).rounded() / f)
        case "int": return .int(args.first?.asInt ?? 0)
        case "float": return .double(args.first?.asDouble ?? 0)
        case "str": return .string(args.first?.displayString ?? "")
        case "bool": return .bool(args.first?.isTruthy ?? false)
        case "list":
            guard let v = args.first else { return .array([]) }
            return .array(try iterableItems(v, line: line))
        case "type": return .string(args.first?.typeName ?? "null")
        case "sorted":
            guard let first = args.first, case .array(let a) = first else { return .array([]) }
            let rev = kwargs["reverse"]?.isTruthy ?? false
            let sorted = a.sorted { l, r in
                if let ld = l.asDouble, let rd = r.asDouble { return rev ? ld > rd : ld < rd }
                return rev ? l.displayString > r.displayString : l.displayString < r.displayString
            }
            return .array(sorted)
        case "reversed":
            guard let first = args.first, case .array(let a) = first else { return .array([]) }
            return .array(Array(a.reversed()))
        case "enumerate":
            guard let first = args.first else { return .array([]) }
            let items = try iterableItems(first, line: line)
            let start = args.count > 1 ? (args[1].asInt ?? 0) : 0
            return .array(items.enumerated().map { .array([.int(start + $0.offset), $0.element]) })
        case "zip":
            let lists = try args.map { try iterableItems($0, line: line) }
            let count = lists.map(\.count).min() ?? 0
            return .array((0..<count).map { i in .array(lists.map { $0[i] }) })
        case "open":
            guard let rawPath = args.first?.displayString else {
                throw ScriptRuntimeError("open() requires a path", line: line)
            }
            let mode = args.count > 1 ? args[1].displayString : "r"
            let url = try ScriptFileStore.resolveSafeURL(rawPath, forWriting: mode.contains("w") || mode.contains("a"))
            return .fileHandle(try ScriptFileHandle(url: url, mode: mode))
        case "list_files":
            let loc: ScriptFileLocation = (args.first?.displayString.lowercased() == "scripts") ? .scripts : .data
            return .array(ScriptFileStore.listFiles(in: loc).map { .string($0.name) })
        case "sensor_read":
            let snap = ScriptFileStore.readLiveSensors()
            var dict: [String: ScriptValue] = [:]
            for (k, v) in snap { dict[k] = .double(v) }
            return .dict(dict)
        case "torch":
            let lvl = args.first?.asDouble ?? (args.first?.isTruthy == true ? 1.0 : 0.0)
            return .bool(ScriptFileStore.setTorch(level: lvl))
        case "haptic":
            let style = args.first?.displayString ?? "medium"
            return .bool(ScriptFileStore.triggerHaptic(style: style))
        case "sleep_ms":
            let ms = Swift.max(1, Swift.min(5000, Int(args.first?.asDouble ?? 10)))
            Thread.sleep(forTimeInterval: Double(ms) / 1000.0)
            return .none
        case "read_csv":
            guard let path = args.first?.displayString else { throw ScriptRuntimeError("read_csv() requires filename", line: line) }
            let url = try ScriptFileStore.resolveSafeURL(path, forWriting: false)
            let text = try String(contentsOf: url, encoding: .utf8)
            let parsed = ScriptFileStore.parseCSVText(text)
            return .array(parsed.rows.map { row in
                var d: [String: ScriptValue] = [:]
                for (i, h) in parsed.headers.enumerated() {
                    d[h] = .string(i < row.count ? row[i] : "")
                }
                return .dict(d)
            })
        case "write_csv":
            guard args.count >= 2, case .array(let rows) = args[1] else {
                throw ScriptRuntimeError("write_csv(filename, list_of_dicts)", line: line)
            }
            let url = try ScriptFileStore.resolveSafeURL(args[0].displayString, forWriting: true)
            var outLines: [String] = []
            if let first = rows.first, case .dict(let d) = first {
                let headers = d.keys.sorted()
                outLines.append(headers.map(ScriptFileStore.csvEscape).joined(separator: ","))
                for item in rows {
                    if case .dict(let rd) = item {
                        outLines.append(headers.map { ScriptFileStore.csvEscape(rd[$0]?.displayString ?? "") }.joined(separator: ","))
                    }
                }
            }
            try outLines.joined(separator: "\n").write(to: url, atomically: true, encoding: .utf8)
            debug.notifyFileMutated()
            return .string(url.lastPathComponent)
        case "plot":
            guard let first = args.first, case .array(let yArr) = first else {
                throw ScriptRuntimeError("plot(y_list, x=..., label=...)", line: line)
            }
            let ys = yArr.compactMap(\.asDouble)
            let xs: [Double]
            if let xVal = kwargs["x"], case .array(let xArr) = xVal {
                xs = xArr.compactMap(\.asDouble)
            } else {
                xs = (0..<ys.count).map(Double.init)
            }
            let label = kwargs["label"]?.displayString ?? "Python Series"
            debug.emitPlot(ScriptPlotSeries(title: label, kind: .line, xValues: xs, yValues: ys))
            return .none
        case "hist":
            guard let first = args.first, case .array(let vArr) = first else {
                throw ScriptRuntimeError("hist(values, bins=8, label=...)", line: line)
            }
            let vals = vArr.compactMap(\.asDouble)
            let bins = Swift.max(3, Swift.min(30, kwargs["bins"]?.asInt ?? 8))
            if let minV = vals.min(), let maxV = vals.max(), maxV > minV {
                var counts = [Double](repeating: 0, count: bins)
                let width = (maxV - minV) / Double(bins)
                for v in vals {
                    let b = Swift.min(bins - 1, Swift.max(0, Int((v - minV) / width)))
                    counts[b] += 1
                }
                let labels = (0..<bins).map { String(format: "%.2f", minV + (Double($0) + 0.5) * width) }
                debug.emitPlot(ScriptPlotSeries(
                    title: kwargs["label"]?.displayString ?? "Histogram",
                    kind: .histogram,
                    xValues: (0..<bins).map(Double.init),
                    yValues: counts,
                    binLabels: labels
                ))
            }
            return .none
        default:
            throw ScriptRuntimeError("NameError: '\(name)' is not defined", line: line)
        }
    }
}
