import Foundation

// MARK: - Pure-Swift C-Subset Interpreter with Line-by-Line Debugger

public nonisolated final class CInterpreter {
    private enum TokKind: Equatable {
        case ident(String)
        case int(Int)
        case double(Double)
        case string(String)
        case char(Int)
        case op(String)
        case eof
    }

    private struct Token {
        let kind: TokKind
        let line: Int
    }

    private indirect enum Expr {
        case lit(ScriptValue, Int)
        case ident(String, Int)
        case index(Expr, Expr, Int)
        case call(String, [Expr], Int)
        case unary(String, Expr, Int)
        case post(Expr, String, Int)
        case cast(String, Expr, Int)
        case binary(Expr, String, Expr, Int)
        case ternary(Expr, Expr, Expr, Int)
        case assign(Expr, String, Expr, Int)
        case initList([Expr], Int)
    }

    private indirect enum Stmt {
        case block([Stmt], Int)
        case varDecl(String, String, Expr?, Expr?, Int) // type, name, arraySize, init
        case expr(Expr, Int)
        case ifStmt(Expr, Stmt, Stmt?, Int)
        case whileStmt(Expr, Stmt, Int)
        case doWhileStmt(Stmt, Expr, Int)
        case forStmt(Stmt?, Expr?, Expr?, Stmt, Int)
        case returnStmt(Expr?, Int)
        case breakStmt(Int)
        case continueStmt(Int)
        case empty(Int)
    }

    private struct FuncDef {
        let returnType: String
        let name: String
        let params: [(type: String, name: String, isArray: Bool)]
        let body: Stmt
    }

    private enum Flow {
        case none, brk, cont
        case ret(ScriptValue)
    }

    private static let typeKeywords: Set<String> = [
        "int", "long", "short", "float", "double", "char", "void", "bool", "_Bool",
        "unsigned", "signed", "const", "static"
    ]

    private let debug: ScriptDebugController
    private var functions: [String: FuncDef] = [:]
    private var globals: [String: ScriptValue] = [:]
    private var scopes: [[String: ScriptValue]] = []
    private var callStack: [(String, Int)] = []

    public init(debug: ScriptDebugController) {
        self.debug = debug
    }

    public func execute(source: String) throws {
        let preprocessed = Self.preprocess(source)
        let tokens = try Self.tokenize(preprocessed)
        var parser = Parser(tokens: tokens)
        let (defs, globalDecls) = try parser.parseTranslationUnit()
        for d in defs { functions[d.name] = d }
        for g in globalDecls { _ = try execStmt(g) }

        guard let mainFn = functions["main"] else {
            throw ScriptRuntimeError("Missing entry point: int main() { ... }")
        }
        let result = try callFunction(mainFn, args: [], callLine: 1)
        if case .int(let code) = result, code != 0 {
            debug.emitStderr("[program exited with code \(code)]\n")
        }
    }

    public static func evalQuick(_ exprText: String, locals: [String: ScriptValue]) -> String {
        let trimmed = exprText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "--" }
        let dummy = ScriptDebugController(
            debugEnabled: false, breakpoints: [],
            onPause: { _ in }, onOutput: { _, _ in }, onPlot: { _ in }, onFileMutated: {}
        )
        let interp = CInterpreter(debug: dummy)
        interp.globals = locals
        do {
            let tokens = try tokenize(trimmed)
            var p = Parser(tokens: tokens)
            let expr = try p.parseExpr()
            return try interp.eval(expr).shortString
        } catch {
            return "Err: \(error.localizedDescription)"
        }
    }

    // MARK: Preprocessor (#include skipped, simple #define NAME value macros expanded)

    private static func preprocess(_ source: String) -> String {
        var macros: [String: String] = ["M_PI": String(Double.pi), "M_E": String(M_E), "NULL": "0", "EOF": "-1", "true": "1", "false": "0"]
        let norm = source.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n")
        var outLines: [String] = []
        for raw in norm.split(separator: "\n", omittingEmptySubsequences: false) {
            let trimmed = raw.trimmingCharacters(in: .whitespaces)
            if trimmed.hasPrefix("#include") || trimmed.hasPrefix("#pragma") {
                outLines.append("") // preserve line numbers
                continue
            }
            if trimmed.hasPrefix("#define") {
                let parts = trimmed.dropFirst("#define".count).trimmingCharacters(in: .whitespaces)
                    .split(maxSplits: 1, whereSeparator: { $0.isWhitespace })
                if parts.count == 2 && !parts[0].contains("(") {
                    macros[String(parts[0])] = String(parts[1]).trimmingCharacters(in: .whitespaces)
                }
                outLines.append("")
                continue
            }
            var line = String(raw)
            // Replace macro identifiers outside string literals and // comments
            if !macros.isEmpty {
                line = expandMacrosOutsideStrings(line, macros: macros)
            }
            outLines.append(line)
        }
        return outLines.joined(separator: "\n")
    }

    private static func expandMacrosOutsideStrings(_ line: String, macros: [String: String]) -> String {
        let chars = Array(line)
        var out = ""
        var i = 0
        while i < chars.count {
            let c = chars[i]
            if c == "/" && i + 1 < chars.count && chars[i + 1] == "/" {
                out.append(contentsOf: chars[i...])
                break
            }
            if c == "\"" || c == "'" {
                let quote = c
                out.append(c); i += 1
                while i < chars.count {
                    out.append(chars[i])
                    if chars[i] == "\\" && i + 1 < chars.count {
                        i += 1
                        out.append(chars[i])
                    } else if chars[i] == quote {
                        i += 1
                        break
                    }
                    i += 1
                }
                continue
            }
            if c.isLetter || c == "_" {
                var ident = ""
                while i < chars.count && (chars[i].isLetter || chars[i].isNumber || chars[i] == "_") {
                    ident.append(chars[i]); i += 1
                }
                if let replacement = macros[ident] {
                    out.append(replacement)
                } else {
                    out.append(ident)
                }
                continue
            }
            out.append(c); i += 1
        }
        return out
    }

    // MARK: Tokenizer

    private static func tokenize(_ source: String) throws -> [Token] {
        var tokens: [Token] = []
        let chars = Array(source)
        var i = 0
        var line = 1

        while i < chars.count {
            let c = chars[i]
            if c == "\n" { line += 1; i += 1; continue }
            if c.isWhitespace { i += 1; continue }

            // Line comment
            if c == "/" && i + 1 < chars.count && chars[i + 1] == "/" {
                while i < chars.count && chars[i] != "\n" { i += 1 }
                continue
            }
            // Block comment
            if c == "/" && i + 1 < chars.count && chars[i + 1] == "*" {
                i += 2
                while i + 1 < chars.count && !(chars[i] == "*" && chars[i + 1] == "/") {
                    if chars[i] == "\n" { line += 1 }
                    i += 1
                }
                i += 2
                continue
            }
            // String literal
            if c == "\"" {
                i += 1
                var s = ""
                while i < chars.count && chars[i] != "\"" {
                    if chars[i] == "\\" && i + 1 < chars.count {
                        let n = chars[i + 1]
                        switch n {
                        case "n": s.append("\n")
                        case "t": s.append("\t")
                        case "r": s.append("\r")
                        case "\\": s.append("\\")
                        case "\"": s.append("\"")
                        default: s.append(n)
                        }
                        i += 2; continue
                    }
                    s.append(chars[i]); i += 1
                }
                guard i < chars.count else { throw ScriptRuntimeError("Unterminated string", line: line) }
                i += 1
                tokens.append(Token(kind: .string(s), line: line))
                continue
            }
            // Char literal
            if c == "'" {
                i += 1
                var ch: Character = "\0"
                if i < chars.count && chars[i] == "\\" && i + 1 < chars.count {
                    let n = chars[i + 1]
                    ch = n == "n" ? "\n" : (n == "t" ? "\t" : (n == "0" ? "\0" : n))
                    i += 2
                } else if i < chars.count {
                    ch = chars[i]; i += 1
                }
                if i < chars.count && chars[i] == "'" { i += 1 }
                tokens.append(Token(kind: .char(Int(ch.asciiValue ?? 0)), line: line))
                continue
            }
            // Numbers
            if c.isNumber {
                var num = ""
                var isFloat = false
                while i < chars.count && (chars[i].isNumber || chars[i] == ".") {
                    if chars[i] == "." { isFloat = true }
                    num.append(chars[i]); i += 1
                }
                if i < chars.count && (chars[i] == "e" || chars[i] == "E") {
                    isFloat = true
                    num.append(chars[i]); i += 1
                    if i < chars.count && (chars[i] == "+" || chars[i] == "-") { num.append(chars[i]); i += 1 }
                    while i < chars.count && chars[i].isNumber { num.append(chars[i]); i += 1 }
                }
                if i < chars.count && (chars[i] == "f" || chars[i] == "F" || chars[i] == "l" || chars[i] == "L" || chars[i] == "u" || chars[i] == "U") {
                    if chars[i] == "f" || chars[i] == "F" { isFloat = true }
                    i += 1
                }
                if isFloat {
                    tokens.append(Token(kind: .double(Double(num) ?? 0), line: line))
                } else {
                    tokens.append(Token(kind: .int(Int(num) ?? 0), line: line))
                }
                continue
            }
            // Identifier
            if c.isLetter || c == "_" {
                var id = ""
                while i < chars.count && (chars[i].isLetter || chars[i].isNumber || chars[i] == "_") {
                    id.append(chars[i]); i += 1
                }
                tokens.append(Token(kind: .ident(id), line: line))
                continue
            }
            // 2-char operators
            if i + 1 < chars.count {
                let two = String([c, chars[i + 1]])
                if ["==", "!=", "<=", ">=", "&&", "||", "++", "--", "+=", "-=", "*=", "/=", "%="].contains(two) {
                    tokens.append(Token(kind: .op(two), line: line))
                    i += 2; continue
                }
            }
            tokens.append(Token(kind: .op(String(c)), line: line))
            i += 1
        }
        tokens.append(Token(kind: .eof, line: line))
        return tokens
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
        func peek(_ offset: Int = 1) -> Token {
            let idx = pos + offset
            return idx < tokens.count ? tokens[idx] : Token(kind: .eof, line: 0)
        }
        func isOp(_ s: String) -> Bool {
            if case .op(let v) = current.kind { return v == s }
            return false
        }
        func isIdent(_ s: String) -> Bool {
            if case .ident(let v) = current.kind { return v == s }
            return false
        }
        mutating func matchOp(_ s: String) -> Bool {
            if isOp(s) { _ = advance(); return true }
            return false
        }
        mutating func matchIdent(_ s: String) -> Bool {
            if isIdent(s) { _ = advance(); return true }
            return false
        }
        mutating func expectOp(_ s: String) throws {
            guard matchOp(s) else { throw ScriptRuntimeError("Expected '\(s)'", line: current.line) }
        }
        func startsWithType() -> Bool {
            if case .ident(let n) = current.kind { return CInterpreter.typeKeywords.contains(n) }
            return false
        }

        mutating func parseTypeName() -> String {
            var base = "int"
            while case .ident(let n) = current.kind, CInterpreter.typeKeywords.contains(n) {
                base = n
                _ = advance()
            }
            while matchOp("*") { base += "*" }
            return base
        }

        mutating func parseTranslationUnit() throws -> ([FuncDef], [Stmt]) {
            var funcs: [FuncDef] = []
            var globals: [Stmt] = []
            while current.kind != .eof {
                let line = current.line
                let tName = parseTypeName()
                guard case .ident(let name) = advance().kind else {
                    throw ScriptRuntimeError("Expected function or variable name", line: line)
                }
                if matchOp("(") {
                    var params: [(String, String, Bool)] = []
                    if !(isIdent("void") && peek().kind == .op(")")) {
                        while !isOp(")") && current.kind != .eof {
                            let pt = parseTypeName()
                            guard case .ident(let pn) = advance().kind else {
                                throw ScriptRuntimeError("Expected parameter name", line: line)
                            }
                            var isArr = false
                            if matchOp("[") { _ = matchOp("]"); isArr = true }
                            params.append((pt, pn, isArr || pt.contains("*")))
                            if !matchOp(",") { break }
                        }
                    } else {
                        _ = advance()
                    }
                    try expectOp(")")
                    if matchOp(";") { continue } // prototype
                    let body = try parseBlock()
                    funcs.append(FuncDef(returnType: tName, name: name, params: params, body: body))
                } else {
                    globals.append(try finishVarDecl(typeName: tName, name: name, line: line))
                }
            }
            return (funcs, globals)
        }

        mutating func finishVarDecl(typeName: String, name: String, line: Int) throws -> Stmt {
            var arrSize: Expr? = nil
            if matchOp("[") {
                if !isOp("]") { arrSize = try parseExpr() }
                try expectOp("]")
            }
            var initE: Expr? = nil
            if matchOp("=") {
                if matchOp("{") {
                    var elems: [Expr] = []
                    while !isOp("}") && current.kind != .eof {
                        elems.append(try parseExpr())
                        if !matchOp(",") { break }
                    }
                    try expectOp("}")
                    initE = .initList(elems, line)
                } else {
                    initE = try parseExpr()
                }
            }
            _ = matchOp(";")
            return .varDecl(typeName, name, arrSize, initE, line)
        }

        mutating func parseBlock() throws -> Stmt {
            let line = current.line
            try expectOp("{")
            var stmts: [Stmt] = []
            while !isOp("}") && current.kind != .eof {
                stmts.append(try parseStmt())
            }
            try expectOp("}")
            return .block(stmts, line)
        }

        mutating func parseStmt() throws -> Stmt {
            let line = current.line
            if isOp("{") { return try parseBlock() }
            if matchOp(";") { return .empty(line) }
            if matchIdent("if") {
                try expectOp("(")
                let cond = try parseExpr()
                try expectOp(")")
                let thenS = try parseStmt()
                var elseS: Stmt? = nil
                if matchIdent("else") { elseS = try parseStmt() }
                return .ifStmt(cond, thenS, elseS, line)
            }
            if matchIdent("while") {
                try expectOp("(")
                let cond = try parseExpr()
                try expectOp(")")
                return .whileStmt(cond, try parseStmt(), line)
            }
            if matchIdent("do") {
                let body = try parseStmt()
                guard matchIdent("while") else { throw ScriptRuntimeError("Expected 'while'", line: current.line) }
                try expectOp("(")
                let cond = try parseExpr()
                try expectOp(")")
                _ = matchOp(";")
                return .doWhileStmt(body, cond, line)
            }
            if matchIdent("for") {
                try expectOp("(")
                var initS: Stmt? = nil
                if !matchOp(";") {
                    if startsWithType() {
                        let t = parseTypeName()
                        guard case .ident(let n) = advance().kind else { throw ScriptRuntimeError("Expected variable name", line: line) }
                        initS = try finishVarDecl(typeName: t, name: n, line: line)
                    } else {
                        initS = .expr(try parseExpr(), line)
                        try expectOp(";")
                    }
                }
                var condE: Expr? = nil
                if !isOp(";") { condE = try parseExpr() }
                try expectOp(";")
                var stepE: Expr? = nil
                if !isOp(")") { stepE = try parseExpr() }
                try expectOp(")")
                return .forStmt(initS, condE, stepE, try parseStmt(), line)
            }
            if matchIdent("return") {
                if matchOp(";") { return .returnStmt(nil, line) }
                let e = try parseExpr()
                _ = matchOp(";")
                return .returnStmt(e, line)
            }
            if matchIdent("break") { _ = matchOp(";"); return .breakStmt(line) }
            if matchIdent("continue") { _ = matchOp(";"); return .continueStmt(line) }
            if startsWithType() {
                let t = parseTypeName()
                guard case .ident(let n) = advance().kind else { throw ScriptRuntimeError("Expected variable name", line: line) }
                return try finishVarDecl(typeName: t, name: n, line: line)
            }
            let e = try parseExpr()
            _ = matchOp(";")
            return .expr(e, line)
        }

        mutating func parseExpr() throws -> Expr {
            try parseAssign()
        }

        mutating func parseAssign() throws -> Expr {
            let lhs = try parseTernary()
            for op in ["=", "+=", "-=", "*=", "/=", "%="] {
                if matchOp(op) {
                    return .assign(lhs, op, try parseAssign(), current.line)
                }
            }
            return lhs
        }

        mutating func parseTernary() throws -> Expr {
            let cond = try parseOr()
            if matchOp("?") {
                let y = try parseExpr()
                try expectOp(":")
                let n = try parseTernary()
                return .ternary(cond, y, n, current.line)
            }
            return cond
        }

        mutating func parseOr() throws -> Expr {
            var e = try parseAnd()
            while matchOp("||") { e = .binary(e, "||", try parseAnd(), current.line) }
            return e
        }

        mutating func parseAnd() throws -> Expr {
            var e = try parseEq()
            while matchOp("&&") { e = .binary(e, "&&", try parseEq(), current.line) }
            return e
        }

        mutating func parseEq() throws -> Expr {
            var e = try parseRel()
            while true {
                if matchOp("==") { e = .binary(e, "==", try parseRel(), current.line) }
                else if matchOp("!=") { e = .binary(e, "!=", try parseRel(), current.line) }
                else { break }
            }
            return e
        }

        mutating func parseRel() throws -> Expr {
            var e = try parseAdd()
            while true {
                if matchOp("<") { e = .binary(e, "<", try parseAdd(), current.line) }
                else if matchOp("<=") { e = .binary(e, "<=", try parseAdd(), current.line) }
                else if matchOp(">") { e = .binary(e, ">", try parseAdd(), current.line) }
                else if matchOp(">=") { e = .binary(e, ">=", try parseAdd(), current.line) }
                else { break }
            }
            return e
        }

        mutating func parseAdd() throws -> Expr {
            var e = try parseMul()
            while true {
                if matchOp("+") { e = .binary(e, "+", try parseMul(), current.line) }
                else if matchOp("-") { e = .binary(e, "-", try parseMul(), current.line) }
                else { break }
            }
            return e
        }

        mutating func parseMul() throws -> Expr {
            var e = try parseUnary()
            while true {
                if matchOp("*") { e = .binary(e, "*", try parseUnary(), current.line) }
                else if matchOp("/") { e = .binary(e, "/", try parseUnary(), current.line) }
                else if matchOp("%") { e = .binary(e, "%", try parseUnary(), current.line) }
                else { break }
            }
            return e
        }

        mutating func parseUnary() throws -> Expr {
            let line = current.line
            if isOp("("), case .ident(let t) = peek().kind, CInterpreter.typeKeywords.contains(t) {
                let saved = pos
                _ = advance()
                let castT = parseTypeName()
                if matchOp(")") {
                    return .cast(castT, try parseUnary(), line)
                }
                pos = saved
            }
            if matchOp("-") { return .unary("-", try parseUnary(), line) }
            if matchOp("!") { return .unary("!", try parseUnary(), line) }
            if matchOp("++") { return .unary("++", try parseUnary(), line) }
            if matchOp("--") { return .unary("--", try parseUnary(), line) }
            return try parsePostfix()
        }

        mutating func parsePostfix() throws -> Expr {
            var e = try parsePrimary()
            while true {
                let line = current.line
                if matchOp("[") {
                    let idx = try parseExpr()
                    try expectOp("]")
                    e = .index(e, idx, line)
                } else if matchOp("++") {
                    e = .post(e, "++", line)
                } else if matchOp("--") {
                    e = .post(e, "--", line)
                } else {
                    break
                }
            }
            return e
        }

        mutating func parsePrimary() throws -> Expr {
            let tok = current
            switch tok.kind {
            case .int(let v): _ = advance(); return .lit(.int(v), tok.line)
            case .double(let v): _ = advance(); return .lit(.double(v), tok.line)
            case .string(let s): _ = advance(); return .lit(.string(s), tok.line)
            case .char(let c): _ = advance(); return .lit(.int(c), tok.line)
            case .ident(let n):
                _ = advance()
                if matchOp("(") {
                    var args: [Expr] = []
                    while !isOp(")") && current.kind != .eof {
                        args.append(try parseExpr())
                        if !matchOp(",") { break }
                    }
                    try expectOp(")")
                    return .call(n, args, tok.line)
                }
                return .ident(n, tok.line)
            case .op("("):
                _ = advance()
                let inner = try parseExpr()
                try expectOp(")")
                return inner
            default:
                throw ScriptRuntimeError("Unexpected token in C expression", line: tok.line)
            }
        }
    }

    // MARK: Evaluation

    private func getVar(_ name: String) -> ScriptValue? {
        for i in stride(from: scopes.count - 1, through: 0, by: -1) {
            if let v = scopes[i][name] { return v }
        }
        return globals[name]
    }

    private func setVar(_ name: String, value: ScriptValue, declareLocal: Bool = false) {
        if declareLocal && !scopes.isEmpty {
            scopes[scopes.count - 1][name] = value
            return
        }
        for i in stride(from: scopes.count - 1, through: 0, by: -1) {
            if scopes[i][name] != nil {
                scopes[i][name] = value
                return
            }
        }
        if !scopes.isEmpty { scopes[scopes.count - 1][name] = value }
        else { globals[name] = value }
    }

    private func mergedLocals() -> [String: ScriptValue] {
        var out = globals
        for sc in scopes { for (k, v) in sc { out[k] = v } }
        return out
    }

    private func pause(_ line: Int) throws {
        if !callStack.isEmpty {
            callStack[callStack.count - 1] = (callStack.last!.0, line)
        }
        try debug.beforeStatement(line: line, depth: scopes.count, callStack: callStack, locals: mergedLocals())
    }

    private func callFunction(_ fn: FuncDef, args: [ScriptValue], callLine: Int) throws -> ScriptValue {
        guard scopes.count < 128 else { throw ScriptRuntimeError("Stack overflow", line: callLine) }
        var frame: [String: ScriptValue] = [:]
        for (idx, p) in fn.params.enumerated() {
            frame[p.name] = idx < args.count ? args[idx] : .int(0)
        }
        scopes.append(frame)
        callStack.append((fn.name, callLine))
        defer { scopes.removeLast(); callStack.removeLast() }
        let flow = try execStmt(fn.body)
        if case .ret(let val) = flow { return val }
        return .int(0)
    }

    private func execStmt(_ stmt: Stmt) throws -> Flow {
        switch stmt {
        case .empty: return .none
        case .block(let stmts, _):
            for s in stmts {
                let f = try execStmt(s)
                if case .none = f { continue }
                return f
            }
            return .none
        case .varDecl(let t, let name, let sizeE, let initE, let l):
            try pause(l)
            if sizeE != nil {
                let sz = Swift.max(0, Swift.min(50_000, try eval(sizeE!).asInt ?? 0))
                let def: ScriptValue = (t == "double" || t == "float") ? .double(0) : .int(0)
                setVar(name, value: .array([ScriptValue](repeating: def, count: sz)), declareLocal: true)
            } else if let initE {
                let val = try eval(initE)
                setVar(name, value: coerce(val, to: t), declareLocal: true)
            } else {
                let def: ScriptValue = (t == "double" || t == "float") ? .double(0) : (t.contains("*") ? .string("") : .int(0))
                setVar(name, value: def, declareLocal: true)
            }
            return .none
        case .expr(let e, let l):
            try pause(l); _ = try eval(e); return .none
        case .ifStmt(let cond, let thenS, let elseS, let l):
            try pause(l)
            if try eval(cond).isTruthy { return try execStmt(thenS) }
            if let elseS { return try execStmt(elseS) }
            return .none
        case .whileStmt(let cond, let body, let l):
            try pause(l)
            while try eval(cond).isTruthy {
                try debug.checkCancelled()
                let f = try execStmt(body)
                if case .brk = f { break }
                if case .ret = f { return f }
            }
            return .none
        case .doWhileStmt(let body, let cond, let l):
            repeat {
                try pause(l)
                try debug.checkCancelled()
                let f = try execStmt(body)
                if case .brk = f { break }
                if case .ret = f { return f }
            } while try eval(cond).isTruthy
            return .none
        case .forStmt(let initS, let condE, let stepE, let body, let l):
            try pause(l)
            if let initS { _ = try execStmt(initS) }
            while true {
                if let condE, !(try eval(condE).isTruthy) { break }
                try debug.checkCancelled()
                let f = try execStmt(body)
                if case .brk = f { break }
                if case .ret = f { return f }
                if let stepE { _ = try eval(stepE) }
            }
            return .none
        case .returnStmt(let e, let l):
            try pause(l)
            return .ret(try e.map { try eval($0) } ?? .int(0))
        case .breakStmt(let l): try pause(l); return .brk
        case .continueStmt(let l): try pause(l); return .cont
        }
    }

    private func coerce(_ v: ScriptValue, to typeName: String) -> ScriptValue {
        if case .array = v { return v }
        if typeName == "int" || typeName == "long" || typeName == "short" || typeName == "char" {
            return .int(v.asInt ?? 0)
        }
        if typeName == "double" || typeName == "float" {
            return .double(v.asDouble ?? 0)
        }
        if typeName == "bool" || typeName == "_Bool" {
            return .bool(v.isTruthy)
        }
        return v
    }

    private func eval(_ expr: Expr) throws -> ScriptValue {
        switch expr {
        case .lit(let v, _): return v
        case .initList(let elems, _): return .array(try elems.map { try eval($0) })
        case .ident(let n, let l):
            if let v = getVar(n) { return v }
            throw ScriptRuntimeError("Undeclared identifier '\(n)'", line: l)
        case .index(let arrE, let idxE, let l):
            let arr = try eval(arrE)
            let idx = try eval(idxE).asInt ?? 0
            switch arr {
            case .array(let a):
                guard idx >= 0 && idx < a.count else { throw ScriptRuntimeError("Array index \(idx) out of bounds", line: l) }
                return a[idx]
            case .string(let s):
                let chars = Array(s)
                guard idx >= 0 && idx < chars.count else { return .int(0) }
                return .int(Int(chars[idx].asciiValue ?? 0))
            default: throw ScriptRuntimeError("Subscript on non-array", line: l)
            }
        case .cast(let t, let e, _): return coerce(try eval(e), to: t)
        case .unary(let op, let e, let l):
            if op == "++" || op == "--" {
                let delta = op == "++" ? 1 : -1
                let cur = try eval(e)
                let next: ScriptValue = cur.asDouble.map {
                    if case .int(let i) = cur { return .int(i + delta) }
                    return .double($0 + Double(delta))
                } ?? .int(delta)
                try assignLValue(e, value: next, line: l)
                return next
            }
            let v = try eval(e)
            if op == "!" { return .int(v.isTruthy ? 0 : 1) }
            if op == "-" {
                if case .int(let i) = v { return .int(-i) }
                return .double(-(v.asDouble ?? 0))
            }
            return v
        case .post(let e, let op, let l):
            let old = try eval(e)
            let delta = op == "++" ? 1 : -1
            let next: ScriptValue = {
                if case .int(let i) = old { return .int(i + delta) }
                return .double((old.asDouble ?? 0) + Double(delta))
            }()
            try assignLValue(e, value: next, line: l)
            return old
        case .assign(let lhs, let op, let rhs, let l):
            let rv = try eval(rhs)
            let val: ScriptValue
            if op == "=" {
                val = rv
            } else {
                let cur = try eval(lhs)
                let bin = String(op.dropLast())
                val = try applyBinary(cur, bin, rv, line: l)
            }
            try assignLValue(lhs, value: val, line: l)
            return val
        case .ternary(let c, let y, let n, _):
            return try eval(c).isTruthy ? try eval(y) : try eval(n)
        case .binary(let lE, let op, let rE, let l):
            if op == "&&" { return .int((try eval(lE).isTruthy && (try eval(rE).isTruthy)) ? 1 : 0) }
            if op == "||" { return .int((try eval(lE).isTruthy || (try eval(rE).isTruthy)) ? 1 : 0) }
            return try applyBinary(try eval(lE), op, try eval(rE), line: l)
        case .call(let name, let argEs, let l):
            // Special write-back array helpers for C CSV loading
            if name == "read_csv_col", argEs.count >= 4, case .ident(let outName, _) = argEs[2] {
                let fname = try eval(argEs[0]).displayString
                let colName = try eval(argEs[1]).displayString
                let maxN = Swift.max(0, try eval(argEs[3]).asInt ?? 0)
                let url = try ScriptFileStore.resolveSafeURL(fname, forWriting: false)
                let text = try String(contentsOf: url, encoding: .utf8)
                let parsed = ScriptFileStore.parseCSVText(text)
                guard let colIdx = parsed.headers.firstIndex(of: colName) else { return .int(-1) }
                var arr: [ScriptValue] = []
                for row in parsed.rows.prefix(maxN) {
                    let v = colIdx < row.count ? (Double(row[colIdx]) ?? .nan) : .nan
                    arr.append(.double(v))
                }
                while arr.count < maxN { arr.append(.double(0)) }
                let actual = Swift.min(maxN, parsed.rows.count)
                setVar(outName, value: .array(arr))
                return .int(actual)
            }
            let args = try argEs.map { try eval($0) }
            if let fn = functions[name] { return try callFunction(fn, args: args, callLine: l) }
            return try callStdlib(name, args: args, line: l)
        }
    }

    private func assignLValue(_ lhs: Expr, value: ScriptValue, line: Int) throws {
        switch lhs {
        case .ident(let name, _):
            setVar(name, value: value)
        case .index(let arrE, let idxE, _):
            guard case .ident(let name, _) = arrE, var arrVal = getVar(name), case .array(var a) = arrVal else {
                throw ScriptRuntimeError("Invalid array assignment target", line: line)
            }
            let idx = try eval(idxE).asInt ?? 0
            guard idx >= 0 && idx < a.count else { throw ScriptRuntimeError("Array index \(idx) out of bounds", line: line) }
            a[idx] = value
            arrVal = .array(a)
            setVar(name, value: arrVal)
        default:
            throw ScriptRuntimeError("Invalid lvalue", line: line)
        }
    }

    private func applyBinary(_ l: ScriptValue, _ op: String, _ r: ScriptValue, line: Int) throws -> ScriptValue {
        let bothInt: Bool = {
            if case .int = l, case .int = r { return true }
            return false
        }()
        if bothInt, case .int(let a) = l, case .int(let b) = r {
            switch op {
            case "+": return .int(a + b)
            case "-": return .int(a - b)
            case "*": return .int(a * b)
            case "/":
                guard b != 0 else { throw ScriptRuntimeError("Division by zero", line: line) }
                return .int(a / b)
            case "%":
                guard b != 0 else { throw ScriptRuntimeError("Modulo by zero", line: line) }
                return .int(a % b)
            case "==": return .int(a == b ? 1 : 0)
            case "!=": return .int(a != b ? 1 : 0)
            case "<": return .int(a < b ? 1 : 0)
            case "<=": return .int(a <= b ? 1 : 0)
            case ">": return .int(a > b ? 1 : 0)
            case ">=": return .int(a >= b ? 1 : 0)
            default: break
            }
        }
        let a = l.asDouble ?? 0, b = r.asDouble ?? 0
        switch op {
        case "+": return .double(a + b)
        case "-": return .double(a - b)
        case "*": return .double(a * b)
        case "/":
            guard b != 0 else { throw ScriptRuntimeError("Division by zero", line: line) }
            return .double(a / b)
        case "%": return .double(a.truncatingRemainder(dividingBy: b))
        case "==": return .int(a == b ? 1 : 0)
        case "!=": return .int(a != b ? 1 : 0)
        case "<": return .int(a < b ? 1 : 0)
        case "<=": return .int(a <= b ? 1 : 0)
        case ">": return .int(a > b ? 1 : 0)
        case ">=": return .int(a >= b ? 1 : 0)
        default: throw ScriptRuntimeError("Unsupported C operator '\(op)'", line: line)
        }
    }

    private func formatC(_ fmt: String, args: [ScriptValue]) -> String {
        var out = ""
        let chars = Array(fmt)
        var i = 0
        var argIdx = 0
        while i < chars.count {
            if chars[i] == "%", i + 1 < chars.count {
                i += 1
                if chars[i] == "%" { out.append("%"); i += 1; continue }
                var spec = ""
                while i < chars.count && (chars[i].isNumber || chars[i] == "." || chars[i] == "-" || chars[i] == "+" || chars[i] == "l") {
                    spec.append(chars[i]); i += 1
                }
                guard i < chars.count else { break }
                let code = chars[i]; i += 1
                let val = argIdx < args.count ? args[argIdx] : .int(0)
                argIdx += 1
                let precDigits = spec.split(separator: ".", omittingEmptySubsequences: false).dropFirst().first?.filter(\.isNumber) ?? ""
                let prec = Int(precDigits)
                switch code {
                case "d", "i", "u": out += String(val.asInt ?? 0)
                case "f": out += String(format: "%.\(prec ?? 6)f", val.asDouble ?? 0)
                case "g": out += String(format: "%.\(prec ?? 6)g", val.asDouble ?? 0)
                case "e": out += String(format: "%.\(prec ?? 6)e", val.asDouble ?? 0)
                case "s": out += val.displayString
                case "c":
                    if let c = val.asInt, let s = UnicodeScalar(c) { out.append(Character(s)) }
                    else { out += val.displayString.prefix(1) }
                default: out += val.displayString
                }
                continue
            }
            out.append(chars[i]); i += 1
        }
        return out
    }

    private func callStdlib(_ name: String, args: [ScriptValue], line: Int) throws -> ScriptValue {
        switch name {
        case "printf":
            guard let fmt = args.first?.displayString else { return .int(0) }
            let formatted = formatC(fmt, args: Array(args.dropFirst()))
            debug.emitStdout(formatted)
            return .int(formatted.count)
        case "puts":
            let s = (args.first?.displayString ?? "") + "\n"
            debug.emitStdout(s)
            return .int(s.count)
        case "sin": return .double(sin(args.first?.asDouble ?? 0))
        case "cos": return .double(cos(args.first?.asDouble ?? 0))
        case "tan": return .double(tan(args.first?.asDouble ?? 0))
        case "asin": return .double(asin(args.first?.asDouble ?? 0))
        case "acos": return .double(acos(args.first?.asDouble ?? 0))
        case "atan": return .double(atan(args.first?.asDouble ?? 0))
        case "atan2": return .double(atan2(args.first?.asDouble ?? 0, args.dropFirst().first?.asDouble ?? 0))
        case "sqrt": return .double(sqrt(args.first?.asDouble ?? 0))
        case "pow": return .double(pow(args.first?.asDouble ?? 0, args.dropFirst().first?.asDouble ?? 0))
        case "log": return .double(log(args.first?.asDouble ?? 0))
        case "log10": return .double(log10(args.first?.asDouble ?? 0))
        case "exp": return .double(exp(args.first?.asDouble ?? 0))
        case "fabs": return .double(Swift.abs(args.first?.asDouble ?? 0))
        case "abs": return .int(Swift.abs(args.first?.asInt ?? 0))
        case "floor": return .double(floor(args.first?.asDouble ?? 0))
        case "ceil": return .double(ceil(args.first?.asDouble ?? 0))
        case "strlen": return .int((args.first?.displayString ?? "").count)
        case "strcmp":
            let a = args.first?.displayString ?? ""
            let b = args.dropFirst().first?.displayString ?? ""
            return .int(a == b ? 0 : (a < b ? -1 : 1))
        case "fopen":
            guard args.count >= 2 else { throw ScriptRuntimeError("fopen(path, mode)", line: line) }
            let mode = args[1].displayString
            let url = try ScriptFileStore.resolveSafeURL(args[0].displayString, forWriting: mode.contains("w") || mode.contains("a"))
            return .fileHandle(try ScriptFileHandle(url: url, mode: mode))
        case "fprintf":
            guard args.count >= 2, case .fileHandle(let fh) = args[0] else {
                throw ScriptRuntimeError("fprintf(file, fmt, ...)", line: line)
            }
            let text = formatC(args[1].displayString, args: Array(args.dropFirst(2)))
            fh.write(text)
            return .int(text.count)
        case "fputs":
            guard args.count >= 2, case .fileHandle(let fh) = args[1] else { return .int(-1) }
            fh.write(args[0].displayString)
            return .int(args[0].displayString.count)
        case "fclose":
            guard case .fileHandle(let fh) = args.first else { return .int(-1) }
            try fh.flushAndClose()
            debug.notifyFileMutated()
            return .int(0)
        case "mean_arr":
            guard case .array(let a) = args.first else { return .double(.nan) }
            let n = args.count > 1 ? Swift.min(a.count, args[1].asInt ?? a.count) : a.count
            return .double(ScriptStats.mean(a.prefix(n).compactMap(\.asDouble)))
        case "stddev_arr":
            guard case .array(let a) = args.first else { return .double(.nan) }
            let n = args.count > 1 ? Swift.min(a.count, args[1].asInt ?? a.count) : a.count
            return .double(ScriptStats.sd(a.prefix(n).compactMap(\.asDouble)))
        case "write_csv_pair":
            guard args.count >= 6, case .array(let xs) = args[3], case .array(let ys) = args[4] else {
                throw ScriptRuntimeError("write_csv_pair(file, h1, h2, x, y, n)", line: line)
            }
            let url = try ScriptFileStore.resolveSafeURL(args[0].displayString, forWriting: true)
            let h1 = args[1].displayString, h2 = args[2].displayString
            let n = Swift.min(args[5].asInt ?? 0, Swift.min(xs.count, ys.count))
            var lines = ["\(ScriptFileStore.csvEscape(h1)),\(ScriptFileStore.csvEscape(h2))"]
            for i in 0..<n {
                lines.append("\(xs[i].displayString),\(ys[i].displayString)")
            }
            try lines.joined(separator: "\n").write(to: url, atomically: true, encoding: .utf8)
            debug.notifyFileMutated()
            return .int(n)
        case "plot_series":
            guard args.count >= 2, case .array(let ys) = args[0] else {
                throw ScriptRuntimeError("plot_series(y_arr, n, label)", line: line)
            }
            let n = Swift.min(ys.count, args[1].asInt ?? ys.count)
            let yVals = ys.prefix(n).compactMap(\.asDouble)
            let label = args.count >= 3 ? args[2].displayString : "C Series"
            debug.emitPlot(ScriptPlotSeries(title: label, kind: .line, xValues: (0..<yVals.count).map(Double.init), yValues: yVals))
            return .int(yVals.count)
        case "list_files":
            for f in ScriptFileStore.listFiles(in: .data) {
                debug.emitStdout(f.name + "\n")
            }
            return .int(ScriptFileStore.listFiles(in: .data).count)
        case "sensor_read":
            let snap = ScriptFileStore.readLiveSensors()
            if let key = args.first?.displayString, !key.isEmpty {
                return .double(snap[key] ?? .nan)
            }
            return .double(snap["total_g"] ?? snap.values.first ?? .nan)
        case "torch":
            let lvl = args.first?.asDouble ?? 1.0
            return .int(ScriptFileStore.setTorch(level: lvl) ? 1 : 0)
        case "haptic":
            let style = args.first?.displayString ?? "medium"
            return .int(ScriptFileStore.triggerHaptic(style: style) ? 1 : 0)
        default:
            throw ScriptRuntimeError("Undefined C function '\(name)'", line: line)
        }
    }
}
