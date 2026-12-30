import Foundation

// MARK: - Pure-Swift Vectorized R-Subset Interpreter with Line-by-Line Debugger

public nonisolated final class RInterpreter {
    private enum TokKind: Equatable {
        case ident(String)
        case double(Double)
        case string(String)
        case op(String)
        case newline
        case eof
    }

    private struct Token {
        let kind: TokKind
        let line: Int
    }

    private indirect enum Expr {
        case lit(ScriptValue, Int)
        case ident(String, Int)
        case unary(String, Expr, Int)
        case binary(Expr, String, Expr, Int)
        case assign(String, Expr, Int)
        case index(Expr, Expr, Int)
        case dollar(Expr, String, Int)
        case call(Expr, [(String?, Expr)], Int)
        case funcDef([(String, Expr?)], Expr, Int)
        case block([Expr], Int)
        case ifExpr(Expr, Expr, Expr?, Int)
        case forExpr(String, Expr, Expr, Int)
        case whileExpr(Expr, Expr, Int)
        case formula(String, String, Int) // y ~ x
        case brk(Int), cont(Int)
    }

    private struct UserFunc {
        let params: [(String, Expr?)]
        let body: Expr
    }

    private enum Flow {
        case none, brk, cont
        case ret(ScriptValue)
    }

    private let debug: ScriptDebugController
    private var envStack: [[String: ScriptValue]] = [[:]]
    private var callStack: [(String, Int)] = [("<global>", 1)]
    private var activeFlow: Flow = .none

    public init(debug: ScriptDebugController) {
        self.debug = debug
    }

    public func execute(source: String) throws {
        let tokens = try Self.tokenize(source)
        var parser = Parser(tokens: tokens)
        let exprs = try parser.parseProgram()
        for e in exprs {
            try debug.checkCancelled()
            _ = try eval(e)
            if case .ret = activeFlow { break }
        }
    }

    public static func evalQuick(_ exprText: String, locals: [String: ScriptValue]) -> String {
        let trimmed = exprText.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "--" }
        let dummy = ScriptDebugController(
            debugEnabled: false, breakpoints: [],
            onPause: { _ in }, onOutput: { _, _ in }, onPlot: { _ in }, onFileMutated: {}
        )
        let interp = RInterpreter(debug: dummy)
        interp.envStack = [locals]
        do {
            let tokens = try tokenize(trimmed)
            var p = Parser(tokens: tokens)
            let exprs = try p.parseProgram()
            guard let first = exprs.first else { return "--" }
            return try interp.eval(first).rDisplayString
        } catch {
            return "Err: \(error.localizedDescription)"
        }
    }

    // MARK: Tokenizer

    private static func tokenize(_ source: String) throws -> [Token] {
        var tokens: [Token] = []
        let chars = Array(source.replacingOccurrences(of: "\r\n", with: "\n").replacingOccurrences(of: "\r", with: "\n"))
        var i = 0
        var line = 1

        while i < chars.count {
            let c = chars[i]
            if c == "\n" { tokens.append(Token(kind: .newline, line: line)); line += 1; i += 1; continue }
            if c == ";" { tokens.append(Token(kind: .newline, line: line)); i += 1; continue }
            if c == " " || c == "\t" { i += 1; continue }
            if c == "#" { while i < chars.count && chars[i] != "\n" { i += 1 }; continue }

            if c == "\"" || c == "'" {
                let q = c; i += 1
                var s = ""
                while i < chars.count && chars[i] != q {
                    if chars[i] == "\\" && i + 1 < chars.count {
                        let n = chars[i + 1]
                        s.append(n == "n" ? "\n" : (n == "t" ? "\t" : (n == "r" ? "\r" : n)))
                        i += 2; continue
                    }
                    s.append(chars[i]); i += 1
                }
                guard i < chars.count else { throw ScriptRuntimeError("Unterminated string", line: line) }
                i += 1
                tokens.append(Token(kind: .string(s), line: line))
                continue
            }

            if c.isNumber || (c == "." && i + 1 < chars.count && chars[i + 1].isNumber) {
                var num = ""
                while i < chars.count && (chars[i].isNumber || chars[i] == ".") {
                    num.append(chars[i]); i += 1
                }
                if i < chars.count && (chars[i] == "e" || chars[i] == "E") {
                    num.append(chars[i]); i += 1
                    if i < chars.count && (chars[i] == "+" || chars[i] == "-") { num.append(chars[i]); i += 1 }
                    while i < chars.count && chars[i].isNumber { num.append(chars[i]); i += 1 }
                }
                tokens.append(Token(kind: .double(Double(num) ?? 0), line: line))
                continue
            }

            // R identifiers may contain dots (read.csv, r.squared, is.na)
            if c.isLetter || c == "." || c == "_" {
                var id = ""
                while i < chars.count && (chars[i].isLetter || chars[i].isNumber || chars[i] == "." || chars[i] == "_") {
                    id.append(chars[i]); i += 1
                }
                tokens.append(Token(kind: .ident(id), line: line))
                continue
            }

            // 3-char operators
            if i + 2 < chars.count {
                let three = String([c, chars[i + 1], chars[i + 2]])
                if three == "%/%" { tokens.append(Token(kind: .op(three), line: line)); i += 3; continue }
            }
            // 2-char operators
            if i + 1 < chars.count {
                let two = String([c, chars[i + 1]])
                if ["<-", "->", "==", "!=", "<=", ">=", "%%", "&&", "||", "[["].contains(two) {
                    tokens.append(Token(kind: .op(two), line: line)); i += 2; continue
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
        mutating func skipNewlines() {
            while current.kind == .newline { _ = advance() }
        }

        mutating func parseProgram() throws -> [Expr] {
            var out: [Expr] = []
            skipNewlines()
            while current.kind != .eof {
                out.append(try parseExpr())
                skipNewlines()
            }
            return out
        }

        mutating func parseExpr() throws -> Expr {
            let line = current.line
            if isOp("{") {
                _ = advance(); skipNewlines()
                var stmts: [Expr] = []
                while !isOp("}") && current.kind != .eof {
                    stmts.append(try parseExpr()); skipNewlines()
                }
                try expectOp("}")
                return .block(stmts, line)
            }
            if matchIdent("if") {
                try expectOp("(")
                let cond = try parseExpr()
                try expectOp(")")
                skipNewlines()
                let thenE = try parseExpr()
                var elseE: Expr? = nil
                let saved = pos
                skipNewlines()
                if matchIdent("else") { skipNewlines(); elseE = try parseExpr() }
                else { pos = saved }
                return .ifExpr(cond, thenE, elseE, line)
            }
            if matchIdent("for") {
                try expectOp("(")
                guard case .ident(let v) = advance().kind else { throw ScriptRuntimeError("Expected loop variable", line: line) }
                guard matchIdent("in") else { throw ScriptRuntimeError("Expected 'in'", line: line) }
                let seq = try parseExpr()
                try expectOp(")")
                skipNewlines()
                return .forExpr(v, seq, try parseExpr(), line)
            }
            if matchIdent("while") {
                try expectOp("(")
                let c = try parseExpr()
                try expectOp(")")
                skipNewlines()
                return .whileExpr(c, try parseExpr(), line)
            }
            if matchIdent("break") { return .brk(line) }
            if matchIdent("next") { return .cont(line) }
            if matchIdent("function") {
                try expectOp("(")
                var params: [(String, Expr?)] = []
                while !isOp(")") && current.kind != .eof {
                    guard case .ident(let pn) = advance().kind else { throw ScriptRuntimeError("Expected parameter", line: line) }
                    var defE: Expr? = nil
                    if matchOp("=") { defE = try parseExpr() }
                    params.append((pn, defE))
                    if !matchOp(",") { break }
                }
                try expectOp(")")
                skipNewlines()
                return .funcDef(params, try parseExpr(), line)
            }

            let lhs = try parseFormulaOrOr()
            if matchOp("<-") || matchOp("=") {
                if case .ident(let name, _) = lhs {
                    return .assign(name, try parseExpr(), line)
                }
                throw ScriptRuntimeError("Invalid assignment target", line: line)
            }
            return lhs
        }

        mutating func parseFormulaOrOr() throws -> Expr {
            let line = current.line
            let left = try parseOr()
            if matchOp("~") {
                let right = try parseOr()
                if case .ident(let y, _) = left, case .ident(let x, _) = right {
                    return .formula(y, x, line)
                }
                throw ScriptRuntimeError("Formula must be y ~ x", line: line)
            }
            return left
        }

        mutating func parseOr() throws -> Expr {
            var e = try parseAnd()
            while matchOp("|") || matchOp("||") { e = .binary(e, "|", try parseAnd(), current.line) }
            return e
        }

        mutating func parseAnd() throws -> Expr {
            var e = try parseCompare()
            while matchOp("&") || matchOp("&&") { e = .binary(e, "&", try parseCompare(), current.line) }
            return e
        }

        mutating func parseCompare() throws -> Expr {
            var e = try parseSeq()
            for op in ["==", "!=", "<", "<=", ">", ">="] {
                if matchOp(op) { e = .binary(e, op, try parseSeq(), current.line); break }
            }
            return e
        }

        mutating func parseSeq() throws -> Expr {
            var e = try parseAdd()
            while matchOp(":") { e = .binary(e, ":", try parseAdd(), current.line) }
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
            var e = try parsePow()
            while true {
                if matchOp("*") { e = .binary(e, "*", try parsePow(), current.line) }
                else if matchOp("/") { e = .binary(e, "/", try parsePow(), current.line) }
                else if matchOp("%%") { e = .binary(e, "%%", try parsePow(), current.line) }
                else if matchOp("%/%") { e = .binary(e, "%/%", try parsePow(), current.line) }
                else { break }
            }
            return e
        }

        mutating func parsePow() throws -> Expr {
            let e = try parseUnary()
            if matchOp("^") { return .binary(e, "^", try parsePow(), current.line) }
            return e
        }

        mutating func parseUnary() throws -> Expr {
            if matchOp("-") { return .unary("-", try parseUnary(), current.line) }
            if matchOp("!") { return .unary("!", try parseUnary(), current.line) }
            return try parsePostfix()
        }

        mutating func parsePostfix() throws -> Expr {
            var e = try parsePrimary()
            while true {
                let line = current.line
                if matchOp("(") {
                    var args: [(String?, Expr)] = []
                    skipNewlines()
                    while !isOp(")") && current.kind != .eof {
                        if case .ident(let k) = current.kind,
                           pos + 1 < tokens.count, case .op("=") = tokens[pos + 1].kind {
                            _ = advance(); _ = advance()
                            args.append((k, try parseExpr()))
                        } else {
                            args.append((nil, try parseExpr()))
                        }
                        skipNewlines()
                        if !matchOp(",") { break }
                        skipNewlines()
                    }
                    try expectOp(")")
                    e = .call(e, args, line)
                } else if matchOp("[[") {
                    let idx = try parseExpr()
                    try expectOp("]"); try expectOp("]")
                    e = .index(e, idx, line)
                } else if matchOp("[") {
                    let idx = try parseExpr()
                    try expectOp("]")
                    e = .index(e, idx, line)
                } else if matchOp("$") {
                    guard case .ident(let col) = advance().kind else {
                        throw ScriptRuntimeError("Expected column/field name after '$'", line: line)
                    }
                    e = .dollar(e, col, line)
                } else {
                    break
                }
            }
            return e
        }

        mutating func parsePrimary() throws -> Expr {
            let tok = current
            switch tok.kind {
            case .double(let d): _ = advance(); return .lit(.double(d), tok.line)
            case .string(let s): _ = advance(); return .lit(.string(s), tok.line)
            case .ident("TRUE"), .ident("T"): _ = advance(); return .lit(.bool(true), tok.line)
            case .ident("FALSE"), .ident("F"): _ = advance(); return .lit(.bool(false), tok.line)
            case .ident("NULL"): _ = advance(); return .lit(.none, tok.line)
            case .ident("NA"): _ = advance(); return .lit(.double(.nan), tok.line)
            case .ident(let n): _ = advance(); return .ident(n, tok.line)
            case .op("("):
                _ = advance()
                let inner = try parseExpr()
                try expectOp(")")
                return inner
            default:
                throw ScriptRuntimeError("Unexpected token in R expression", line: tok.line)
            }
        }
    }

    // MARK: Environment & Evaluation

    private func getVar(_ name: String) -> ScriptValue? {
        for i in stride(from: envStack.count - 1, through: 0, by: -1) {
            if let v = envStack[i][name] { return v }
        }
        return nil
    }

    private func setVar(_ name: String, value: ScriptValue) {
        envStack[envStack.count - 1][name] = value
    }

    private func mergedLocals() -> [String: ScriptValue] {
        var out: [String: ScriptValue] = [:]
        for sc in envStack { for (k, v) in sc { out[k] = v } }
        return out
    }

    private func pause(_ line: Int) throws {
        callStack[callStack.count - 1] = (callStack.last?.0 ?? "<global>", line)
        try debug.beforeStatement(line: line, depth: envStack.count - 1, callStack: callStack, locals: mergedLocals())
    }

    private func toVector(_ v: ScriptValue) -> [ScriptValue] {
        switch v {
        case .array(let a): return a
        case .none: return []
        default: return [v]
        }
    }

    private func toDoubles(_ v: ScriptValue) -> [Double] {
        toVector(v).compactMap(\.asDouble)
    }

    private func eval(_ expr: Expr) throws -> ScriptValue {
        switch expr {
        case .lit(let v, _): return v
        case .formula(let y, let x, _): return .custom("formula", (y, x))
        case .brk(let l): try pause(l); activeFlow = .brk; return .none
        case .cont(let l): try pause(l); activeFlow = .cont; return .none
        case .funcDef(let params, let body, _): return .custom("rfunc", UserFunc(params: params, body: body))
        case .ident(let name, let l):
            if let v = getVar(name) { return v }
            throw ScriptRuntimeError("Object '\(name)' not found", line: l)
        case .assign(let name, let rhs, let l):
            try pause(l)
            let val = try eval(rhs)
            setVar(name, value: val)
            return val
        case .block(let stmts, _):
            var last: ScriptValue = .none
            for s in stmts {
                try debug.checkCancelled()
                last = try eval(s)
                if case .none = activeFlow { continue }
                break
            }
            return last
        case .ifExpr(let c, let t, let e, let l):
            try pause(l)
            if try eval(c).isTruthy { return try eval(t) }
            if let e { return try eval(e) }
            return .none
        case .forExpr(let v, let seqE, let body, let l):
            try pause(l)
            let seq = toVector(try eval(seqE))
            for item in seq {
                try debug.checkCancelled()
                setVar(v, value: item)
                _ = try eval(body)
                if case .brk = activeFlow { activeFlow = .none; break }
                if case .cont = activeFlow { activeFlow = .none; continue }
                if case .ret = activeFlow { break }
            }
            return .none
        case .whileExpr(let c, let body, let l):
            try pause(l)
            while try eval(c).isTruthy {
                try debug.checkCancelled()
                _ = try eval(body)
                if case .brk = activeFlow { activeFlow = .none; break }
                if case .cont = activeFlow { activeFlow = .none; continue }
                if case .ret = activeFlow { break }
            }
            return .none
        case .dollar(let objE, let field, let l):
            let obj = try eval(objE)
            guard case .dict(let d) = obj else {
                throw ScriptRuntimeError("'$' operator requires list or data.frame", line: l)
            }
            return d[field] ?? .none
        case .index(let objE, let idxE, _):
            let obj = try eval(objE)
            let idx = try eval(idxE)
            if case .dict(let d) = obj {
                return d[idx.displayString] ?? .none
            }
            let vec = toVector(obj)
            let idxVec = toVector(idx)
            if let first = idxVec.first, case .bool = first {
                var out: [ScriptValue] = []
                for (i, item) in vec.enumerated() where i < idxVec.count && idxVec[i].isTruthy {
                    out.append(item)
                }
                return .array(out)
            }
            let nums = idxVec.compactMap(\.asInt)
            if let first = nums.first, first < 0 {
                let drop = Set(nums.map { Swift.abs($0) - 1 })
                return .array(vec.enumerated().filter { !drop.contains($0.offset) }.map(\.element))
            }
            let picked = nums.compactMap { n -> ScriptValue? in
                let i = n - 1 // R is 1-based!
                guard i >= 0 && i < vec.count else { return nil }
                return vec[i]
            }
            return picked.count == 1 ? picked[0] : .array(picked)
        case .unary(let op, let e, _):
            let v = try eval(e)
            if op == "-" {
                let vec = toVector(v)
                return vec.count == 1 ? .double(-(vec[0].asDouble ?? .nan)) : .array(vec.map { .double(-($0.asDouble ?? .nan)) })
            }
            if op == "!" {
                let vec = toVector(v)
                return vec.count == 1 ? .bool(!vec[0].isTruthy) : .array(vec.map { .bool(!$0.isTruthy) })
            }
            return v
        case .binary(let lE, let op, let rE, let l):
            let lv = try eval(lE), rv = try eval(rE)
            if op == ":" {
                let a = lv.asDouble ?? 1, b = rv.asDouble ?? 1
                var out: [ScriptValue] = []
                var cur = a
                let step: Double = a <= b ? 1.0 : -1.0
                while (step > 0 ? cur <= b + 1e-9 : cur >= b - 1e-9) && out.count < 50_000 {
                    out.append(.double(cur)); cur += step
                }
                return .array(out)
            }
            return try applyVecBinary(lv, op, rv, line: l)
        case .call(let callee, let rawArgs, let l):
            try pause(l)
            if case .ident(let fname, _) = callee {
                if fname == "return" {
                    let v = try rawArgs.first.map { try eval($0.1) } ?? .none
                    activeFlow = .ret(v)
                    return v
                }
                if let existing = getVar(fname), case .custom("rfunc", let uAny) = existing, let fn = uAny as? UserFunc {
                    var argVals: [ScriptValue] = []
                    var kwMap: [String: ScriptValue] = [:]
                    for (k, e) in rawArgs {
                        let v = try eval(e)
                        if let k { kwMap[k] = v } else { argVals.append(v) }
                    }
                    return try invokeUser(fn, name: fname, args: argVals, kwargs: kwMap, line: l)
                }
                return try callBuiltin(fname, rawArgs: rawArgs, line: l)
            }
            throw ScriptRuntimeError("Unsupported callable in R", line: l)
        }
    }

    private func invokeUser(_ fn: UserFunc, name: String, args: [ScriptValue], kwargs: [String: ScriptValue], line: Int) throws -> ScriptValue {
        guard envStack.count < 128 else { throw ScriptRuntimeError("Recursion depth exceeded", line: line) }
        var frame: [String: ScriptValue] = [:]
        for (i, (pn, defE)) in fn.params.enumerated() {
            if i < args.count { frame[pn] = args[i] }
            else if let kw = kwargs[pn] { frame[pn] = kw }
            else if let defE { frame[pn] = try eval(defE) }
        }
        envStack.append(frame)
        callStack.append((name, line))
        let prevFlow = activeFlow
        activeFlow = .none
        defer {
            envStack.removeLast()
            callStack.removeLast()
            activeFlow = prevFlow
        }
        let val = try eval(fn.body)
        if case .ret(let retV) = activeFlow { return retV }
        return val
    }

    private func applyVecBinary(_ lv: ScriptValue, _ op: String, _ rv: ScriptValue, line: Int) throws -> ScriptValue {
        let a = toVector(lv), b = toVector(rv)
        let n = Swift.max(a.count, b.count)
        guard n > 0 else { return .array([]) }
        var out: [ScriptValue] = []
        out.reserveCapacity(n)
        for i in 0..<n {
            let x = a[i % a.count]
            let y = b[i % b.count]
            switch op {
            case "+", "-", "*", "/", "^", "%%", "%/%":
                let xd = x.asDouble ?? .nan, yd = y.asDouble ?? .nan
                let res: Double
                switch op {
                case "+": res = xd + yd
                case "-": res = xd - yd
                case "*": res = xd * yd
                case "/": res = xd / yd
                case "^": res = pow(xd, yd)
                case "%%": res = xd.truncatingRemainder(dividingBy: yd)
                default: res = floor(xd / yd)
                }
                out.append(.double(res))
            case "==": out.append(.bool(x.equals(y)))
            case "!=": out.append(.bool(!x.equals(y)))
            case "<": out.append(.bool((x.asDouble ?? 0) < (y.asDouble ?? 0)))
            case "<=": out.append(.bool((x.asDouble ?? 0) <= (y.asDouble ?? 0)))
            case ">": out.append(.bool((x.asDouble ?? 0) > (y.asDouble ?? 0)))
            case ">=": out.append(.bool((x.asDouble ?? 0) >= (y.asDouble ?? 0)))
            case "&": out.append(.bool(x.isTruthy && y.isTruthy))
            case "|": out.append(.bool(x.isTruthy || y.isTruthy))
            default: throw ScriptRuntimeError("Unsupported R op '\(op)'", line: line)
            }
        }
        return n == 1 ? out[0] : .array(out)
    }

    private func formatR(_ fmt: String, args: [ScriptValue]) -> String {
        var out = ""
        let chars = Array(fmt)
        var i = 0, idx = 0
        while i < chars.count {
            if chars[i] == "%", i + 1 < chars.count {
                i += 1
                if chars[i] == "%" { out.append("%"); i += 1; continue }
                var spec = ""
                while i < chars.count && (chars[i].isNumber || chars[i] == "." || chars[i] == "-") {
                    spec.append(chars[i]); i += 1
                }
                guard i < chars.count else { break }
                let code = chars[i]; i += 1
                let val = idx < args.count ? args[idx] : .none
                idx += 1
                let precDigits = spec.split(separator: ".", omittingEmptySubsequences: false).dropFirst().first?.filter(\.isNumber) ?? ""
                let prec = Int(precDigits)
                switch code {
                case "d", "i": out += String(val.asInt ?? 0)
                case "f": out += String(format: "%.\(prec ?? 6)f", val.asDouble ?? .nan)
                case "g": out += String(format: "%.\(prec ?? 6)g", val.asDouble ?? .nan)
                case "s": out += val.displayString
                default: out += val.rDisplayString
                }
                continue
            }
            out.append(chars[i]); i += 1
        }
        return out
    }

    private func callBuiltin(_ name: String, rawArgs: [(String?, Expr)], line: Int) throws -> ScriptValue {
        var args: [ScriptValue] = []
        var kwargs: [String: ScriptValue] = [:]
        var orderedArgs: [(String?, ScriptValue)] = []
        for (k, e) in rawArgs {
            let v = try eval(e)
            orderedArgs.append((k, v))
            if let k { kwargs[k] = v } else { args.append(v) }
        }

        switch name {
        case "c":
            var flat: [ScriptValue] = []
            for a in args { flat.append(contentsOf: toVector(a)) }
            return .array(flat)
        case "seq":
            let from = (kwargs["from"] ?? args.first)?.asDouble ?? 1
            let to = (kwargs["to"] ?? args.dropFirst().first)?.asDouble ?? 10
            let lenOut = kwargs["length.out"]?.asInt
            var out: [ScriptValue] = []
            if let lenOut, lenOut >= 2 {
                let step = (to - from) / Double(lenOut - 1)
                for i in 0..<lenOut { out.append(.double(from + Double(i) * step)) }
            } else {
                let step = kwargs["by"]?.asDouble ?? (from <= to ? 1.0 : -1.0)
                guard step != 0 else { return .array([]) }
                var cur = from
                while (step > 0 ? cur <= to + 1e-9 : cur >= to - 1e-9) && out.count < 50_000 {
                    out.append(.double(cur)); cur += step
                }
            }
            return .array(out)
        case "rep":
            let vec = args.first.map(toVector) ?? []
            let times = Swift.max(0, Swift.min(5000, (kwargs["times"] ?? args.dropFirst().first)?.asInt ?? 1))
            var out: [ScriptValue] = []
            for _ in 0..<times { out.append(contentsOf: vec) }
            return .array(out)
        case "print":
            let text = (args.first ?? .none).rDisplayString + "\n"
            debug.emitStdout(text)
            return args.first ?? .none
        case "cat":
            let sep = kwargs["sep"]?.displayString ?? " "
            debug.emitStdout(args.map(\.displayString).joined(separator: sep))
            return .none
        case "paste", "paste0":
            let sep = name == "paste0" ? "" : (kwargs["sep"]?.displayString ?? " ")
            return .string(args.map(\.displayString).joined(separator: sep))
        case "sprintf":
            guard let fmt = args.first?.displayString else { return .string("") }
            return .string(formatR(fmt, args: Array(args.dropFirst())))
        case "length":
            guard let v = args.first else { return .double(0) }
            if case .dict(let d) = v { return .double(Double(d.count)) }
            return .double(Double(toVector(v).count))
        case "nrow":
            guard case .dict(let d) = args.first, let firstCol = d.values.first else { return .double(0) }
            return .double(Double(toVector(firstCol).count))
        case "ncol":
            guard case .dict(let d) = args.first else { return .double(0) }
            return .double(Double(d.count))
        case "names", "colnames":
            guard case .dict(let d) = args.first else { return .none }
            return .array(d.keys.sorted().map { .string($0) })
        case "head":
            let n = args.count > 1 ? (args[1].asInt ?? 6) : 6
            return .array(Array(toVector(args.first ?? .none).prefix(n)))
        case "tail":
            let n = args.count > 1 ? (args[1].asInt ?? 6) : 6
            return .array(Array(toVector(args.first ?? .none).suffix(n)))
        case "sum": return .double(toDoubles(args.first ?? .none).filter { !$0.isNaN }.reduce(0, +))
        case "mean": return .double(ScriptStats.mean(toDoubles(args.first ?? .none).filter { !$0.isNaN }))
        case "sd": return .double(ScriptStats.sd(toDoubles(args.first ?? .none).filter { !$0.isNaN }))
        case "var": return .double(ScriptStats.variance(toDoubles(args.first ?? .none).filter { !$0.isNaN }))
        case "median": return .double(ScriptStats.median(toDoubles(args.first ?? .none).filter { !$0.isNaN }))
        case "min": return .double(toDoubles(args.first ?? .none).filter { !$0.isNaN }.min() ?? .nan)
        case "max": return .double(toDoubles(args.first ?? .none).filter { !$0.isNaN }.max() ?? .nan)
        case "range":
            let ds = toDoubles(args.first ?? .none).filter { !$0.isNaN }
            return .array([.double(ds.min() ?? .nan), .double(ds.max() ?? .nan)])
        case "quantile":
            let ds = toDoubles(args.first ?? .none).filter { !$0.isNaN }
            let probs = kwargs["probs"].map(toDoubles) ?? [0.0, 0.25, 0.5, 0.75, 1.0]
            return .array(probs.map { .double(ScriptStats.quantile(ds, q: $0)) })
        case "cor":
            return .double(ScriptStats.correlation(toDoubles(args.first ?? .none), toDoubles(args.dropFirst().first ?? .none)))
        case "cov":
            return .double(ScriptStats.covariance(toDoubles(args.first ?? .none), toDoubles(args.dropFirst().first ?? .none)))
        case "diff":
            let ds = toDoubles(args.first ?? .none)
            guard ds.count >= 2 else { return .array([]) }
            return .array((1..<ds.count).map { .double(ds[$0] - ds[$0 - 1]) })
        case "cumsum":
            var run = 0.0
            return .array(toDoubles(args.first ?? .none).map { run += $0; return .double(run) })
        case "abs": return applyVecMath(args.first ?? .none) { Swift.abs($0) }
        case "sqrt": return applyVecMath(args.first ?? .none) { sqrt($0) }
        case "log": return applyVecMath(args.first ?? .none) { log($0) }
        case "log10": return applyVecMath(args.first ?? .none) { log10($0) }
        case "exp": return applyVecMath(args.first ?? .none) { exp($0) }
        case "sin": return applyVecMath(args.first ?? .none) { sin($0) }
        case "cos": return applyVecMath(args.first ?? .none) { cos($0) }
        case "tan": return applyVecMath(args.first ?? .none) { tan($0) }
        case "floor": return applyVecMath(args.first ?? .none) { floor($0) }
        case "ceiling": return applyVecMath(args.first ?? .none) { ceil($0) }
        case "round":
            let digits = args.count > 1 ? (args[1].asInt ?? 0) : 0
            let f = pow(10.0, Double(Swift.max(0, digits)))
            return applyVecMath(args.first ?? .none) { ($0 * f).rounded() / f }
        case "sort":
            let dec = kwargs["decreasing"]?.isTruthy ?? false
            let ds = toDoubles(args.first ?? .none).sorted { dec ? $0 > $1 : $0 < $1 }
            return .array(ds.map { .double($0) })
        case "rev": return .array(Array(toVector(args.first ?? .none).reversed()))
        case "which":
            let v = toVector(args.first ?? .none)
            return .array(v.enumerated().compactMap { $0.element.isTruthy ? .double(Double($0.offset + 1)) : nil })
        case "is.na":
            return .array(toVector(args.first ?? .none).map { .bool($0.asDouble?.isNaN ?? false) })
        case "na.omit":
            return .array(toVector(args.first ?? .none).filter { !($0.asDouble?.isNaN ?? false) })
        case "summary":
            let ds = toDoubles(args.first ?? .none).filter { !$0.isNaN }
            let d: [String: ScriptValue] = [
                "Min": .double(ds.min() ?? .nan),
                "Q1": .double(ScriptStats.quantile(ds, q: 0.25)),
                "Median": .double(ScriptStats.median(ds)),
                "Mean": .double(ScriptStats.mean(ds)),
                "Q3": .double(ScriptStats.quantile(ds, q: 0.75)),
                "Max": .double(ds.max() ?? .nan)
            ]
            return .dict(d)
        case "list":
            var d: [String: ScriptValue] = [:]
            for (i, (k, val)) in orderedArgs.enumerated() {
                d[k ?? "V\(i + 1)"] = val
            }
            return .dict(d)
        case "data.frame":
            var d: [String: ScriptValue] = [:]
            for (i, (k, val)) in orderedArgs.enumerated() {
                d[k ?? "col\(i + 1)"] = .array(toVector(val))
            }
            return .dict(d)
        case "lm":
            guard let f = args.first, case .custom("formula", let pairAny) = f, let (yName, xName) = pairAny as? (String, String) else {
                throw ScriptRuntimeError("lm() expects formula y ~ x", line: line)
            }
            let ys = toDoubles(getVar(yName) ?? .none)
            let xs = toDoubles(getVar(xName) ?? .none)
            let res = ScriptStats.ols(x: xs, y: ys)
            return .dict([
                "coefficients": .dict(["Intercept": .double(res.intercept), xName: .double(res.slope)]),
                "r.squared": .double(res.r2),
                "fitted.values": .array(res.fitted.map { .double($0) }),
                "residuals": .array(res.residuals.map { .double($0) })
            ])
        case "read.csv":
            guard let path = args.first?.displayString else { throw ScriptRuntimeError("read.csv(filename)", line: line) }
            let url = try ScriptFileStore.resolveSafeURL(path, forWriting: false)
            let text = try String(contentsOf: url, encoding: .utf8)
            let parsed = ScriptFileStore.parseCSVText(text)
            var cols: [String: ScriptValue] = [:]
            for (ci, h) in parsed.headers.enumerated() {
                let values: [ScriptValue] = parsed.rows.map { r in
                    let raw = ci < r.count ? r[ci] : ""
                    if let d = Double(raw) { return .double(d) }
                    return .string(raw)
                }
                cols[h] = .array(values)
            }
            return .dict(cols)
        case "write.csv":
            guard args.count >= 2, case .dict(let df) = args[0] else {
                throw ScriptRuntimeError("write.csv(data_frame, filename)", line: line)
            }
            let url = try ScriptFileStore.resolveSafeURL(args[1].displayString, forWriting: true)
            let headers = df.keys.sorted()
            let rowCount = df.values.map { toVector($0).count }.max() ?? 0
            var lines = [headers.map(ScriptFileStore.csvEscape).joined(separator: ",")]
            for r in 0..<rowCount {
                lines.append(headers.map { h in
                    let col = toVector(df[h] ?? .none)
                    let cell = r < col.count ? col[r].displayString : ""
                    return ScriptFileStore.csvEscape(cell)
                }.joined(separator: ","))
            }
            try lines.joined(separator: "\n").write(to: url, atomically: true, encoding: .utf8)
            debug.notifyFileMutated()
            return .string(url.lastPathComponent)
        case "readLines":
            guard let path = args.first?.displayString else { return .array([]) }
            let url = try ScriptFileStore.resolveSafeURL(path, forWriting: false)
            let text = try String(contentsOf: url, encoding: .utf8)
            return .array(text.components(separatedBy: .newlines).map { .string($0) })
        case "writeLines":
            guard args.count >= 2 else { return .none }
            let url = try ScriptFileStore.resolveSafeURL(args[1].displayString, forWriting: true)
            let lines = toVector(args[0]).map(\.displayString).joined(separator: "\n")
            try lines.write(to: url, atomically: true, encoding: .utf8)
            debug.notifyFileMutated()
            return .none
        case "list.files":
            return .array(ScriptFileStore.listFiles(in: .data).map { .string($0.name) })
        case "sensor_read":
            let snap = ScriptFileStore.readLiveSensors()
            if let key = args.first?.displayString, !key.isEmpty {
                return .double(snap[key] ?? .nan)
            }
            var d: [String: ScriptValue] = [:]
            for (k, v) in snap { d[k] = .double(v) }
            return .dict(d)
        case "torch":
            let lvl = args.first?.asDouble ?? 1.0
            return .bool(ScriptFileStore.setTorch(level: lvl))
        case "haptic":
            let style = args.first?.displayString ?? "medium"
            return .bool(ScriptFileStore.triggerHaptic(style: style))
        case "plot":
            let ys = toDoubles(args.count >= 2 ? args[1] : (args.first ?? .none))
            let xs = args.count >= 2 ? toDoubles(args[0]) : (0..<ys.count).map(Double.init)
            let main = kwargs["main"]?.displayString ?? "R Plot"
            debug.emitPlot(ScriptPlotSeries(title: main, kind: .line, xValues: xs, yValues: ys))
            return .none
        case "hist":
            let vals = toDoubles(args.first ?? .none).filter { !$0.isNaN }
            let bins = Swift.max(3, Swift.min(30, kwargs["breaks"]?.asInt ?? 8))
            if let minV = vals.min(), let maxV = vals.max(), maxV > minV {
                var counts = [Double](repeating: 0, count: bins)
                let width = (maxV - minV) / Double(bins)
                for v in vals {
                    let b = Swift.min(bins - 1, Swift.max(0, Int((v - minV) / width)))
                    counts[b] += 1
                }
                let labels = (0..<bins).map { String(format: "%.2f", minV + (Double($0) + 0.5) * width) }
                debug.emitPlot(ScriptPlotSeries(
                    title: kwargs["main"]?.displayString ?? "R Histogram",
                    kind: .histogram,
                    xValues: (0..<bins).map(Double.init),
                    yValues: counts,
                    binLabels: labels
                ))
            }
            return .none
        default:
            throw ScriptRuntimeError("Could not find function \"\(name)\"", line: line)
        }
    }

    private func applyVecMath(_ v: ScriptValue, _ fn: (Double) -> Double) -> ScriptValue {
        let vec = toVector(v)
        if vec.count == 1 { return .double(fn(vec[0].asDouble ?? .nan)) }
        return .array(vec.map { .double(fn($0.asDouble ?? .nan)) })
    }
}
