import Foundation

// MARK: - Core Types for On-Device Python / C / R Script Workbench

public nonisolated enum ScriptLanguage: String, CaseIterable, Identifiable, Codable, Sendable {
    case python = "Python"
    case c = "C"
    case r = "R"

    public var id: String { rawValue }

    public var fileExtension: String {
        switch self {
        case .python: return "py"
        case .c:      return "c"
        case .r:      return "r"
        }
    }

    public var shortBadge: String {
        switch self {
        case .python: return "PY"
        case .c:      return "C"
        case .r:      return "R"
        }
    }

    public static func detect(from filename: String) -> ScriptLanguage? {
        switch (filename as NSString).pathExtension.lowercased() {
        case "py": return .python
        case "c", "h": return .c
        case "r": return .r
        default: return nil
        }
    }
}

public nonisolated struct ScriptRuntimeError: Error, Sendable, CustomStringConvertible {
    public let line: Int?
    public let message: String

    public init(_ message: String, line: Int? = nil) {
        self.message = message
        self.line = line
    }

    public var description: String {
        if let line, line > 0 {
            return "Line \(line): \(message)"
        }
        return message
    }
}

public nonisolated enum ScriptValue: @unchecked Sendable {
    case none
    case bool(Bool)
    case int(Int)
    case double(Double)
    case string(String)
    case array([ScriptValue])
    case dict([String: ScriptValue])
    case fileHandle(ScriptFileHandle)
    case custom(String, Any)

    public var isTruthy: Bool {
        switch self {
        case .none: return false
        case .bool(let b): return b
        case .int(let i): return i != 0
        case .double(let d): return d != 0 && !d.isNaN
        case .string(let s): return !s.isEmpty
        case .array(let a): return !a.isEmpty
        case .dict(let d): return !d.isEmpty
        case .fileHandle: return true
        case .custom: return true
        }
    }

    public var typeName: String {
        switch self {
        case .none: return "null"
        case .bool: return "bool"
        case .int: return "int"
        case .double: return "double"
        case .string: return "str"
        case .array(let a): return "array[\(a.count)]"
        case .dict(let d): return "dict{\(d.count)}"
        case .fileHandle: return "file"
        case .custom(let tag, _): return tag
        }
    }

    public var asDouble: Double? {
        switch self {
        case .int(let i): return Double(i)
        case .double(let d): return d
        case .bool(let b): return b ? 1.0 : 0.0
        case .string(let s): return Double(s.trimmingCharacters(in: .whitespacesAndNewlines))
        default: return nil
        }
    }

    public var asInt: Int? {
        switch self {
        case .int(let i): return i
        case .double(let d): return d.isFinite ? Int(d) : nil
        case .bool(let b): return b ? 1 : 0
        case .string(let s): return Int(s.trimmingCharacters(in: .whitespacesAndNewlines))
        default: return nil
        }
    }

    public var displayString: String {
        switch self {
        case .none: return "None"
        case .bool(let b): return b ? "True" : "False"
        case .int(let i): return String(i)
        case .double(let d):
            if d.isNaN { return "NaN" }
            if d.isInfinite { return d > 0 ? "Inf" : "-Inf" }
            if d.rounded() == d && Swift.abs(d) < 1e12 {
                return String(format: "%.1f", d)
            }
            return String(format: "%.6g", d)
        case .string(let s): return s
        case .array(let a):
            if a.count > 24 {
                let head = a.prefix(12).map(\.shortString).joined(separator: ", ")
                return "[\(head), ... (\(a.count) items)]"
            }
            return "[" + a.map(\.shortString).joined(separator: ", ") + "]"
        case .dict(let d):
            let pairs = d.keys.sorted().prefix(12).map { k in
                "\(k): \(d[k]?.shortString ?? "None")"
            }
            let suffix = d.count > 12 ? ", ... (\(d.count) keys)" : ""
            return "{" + pairs.joined(separator: ", ") + suffix + "}"
        case .fileHandle(let fh): return "<file \(fh.name)>"
        case .custom(let tag, _): return "<\(tag)>"
        }
    }

    var shortString: String {
        switch self {
        case .string(let s):
            let trimmed = s.count > 28 ? String(s.prefix(25)) + "..." : s
            return "\"\(trimmed)\""
        default:
            return displayString
        }
    }

    var rDisplayString: String {
        switch self {
        case .none: return "NULL"
        case .bool(let b): return b ? "TRUE" : "FALSE"
        case .double(let d):
            if d.isNaN { return "NA" }
            if d.isInfinite { return d > 0 ? "Inf" : "-Inf" }
            return String(format: "%.6g", d)
        case .array(let a):
            if a.isEmpty { return "numeric(0)" }
            let vals = a.prefix(20).map { item -> String in
                switch item {
                case .string(let s): return "\"\(s)\""
                default: return item.rDisplayString
                }
            }
            let extra = a.count > 20 ? " ... [\(a.count)]" : ""
            return "[1] " + vals.joined(separator: " ") + extra
        case .dict(let d):
            return d.keys.sorted().prefix(12).map { k in
                "$\(k)\n" + (d[k]?.rDisplayString ?? "NULL")
            }.joined(separator: "\n")
        default: return displayString
        }
    }

    func equals(_ other: ScriptValue) -> Bool {
        switch (self, other) {
        case (.none, .none): return true
        case (.bool(let a), .bool(let b)): return a == b
        case (.int(let a), .int(let b)): return a == b
        case (.double(let a), .double(let b)): return a == b
        case (.int(let a), .double(let b)): return Double(a) == b
        case (.double(let a), .int(let b)): return a == Double(b)
        case (.string(let a), .string(let b)): return a == b
        case (.array(let a), .array(let b)):
            guard a.count == b.count else { return false }
            return zip(a, b).allSatisfy { $0.equals($1) }
        default: return false
        }
    }
}

public nonisolated final class ScriptFileHandle {
    let url: URL
    let name: String
    let mode: String
    var lines: [String] = []
    var cursor: Int = 0
    var writeBuffer: String = ""
    var isClosed: Bool = false

    public init(url: URL, mode: String) throws {
        self.url = url
        self.name = url.lastPathComponent
        self.mode = mode.lowercased()
        if self.mode.contains("r") {
            let text = try String(contentsOf: url, encoding: .utf8)
            self.lines = text.components(separatedBy: .newlines)
        } else if self.mode.contains("a") {
            if let existing = try? String(contentsOf: url, encoding: .utf8) {
                self.writeBuffer = existing
            }
        }
    }

    func readAll() -> String {
        guard !isClosed, mode.contains("r") else { return "" }
        let rem = lines[cursor...].joined(separator: "\n")
        cursor = lines.count
        return rem
    }

    func readLine() -> String? {
        guard !isClosed, mode.contains("r"), cursor < lines.count else { return nil }
        let line = lines[cursor]
        cursor += 1
        return line + (cursor < lines.count ? "\n" : "")
    }

    func write(_ text: String) {
        guard !isClosed else { return }
        writeBuffer += text
    }

    func flushAndClose() throws {
        guard !isClosed else { return }
        isClosed = true
        if mode.contains("w") || mode.contains("a") {
            try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
            try writeBuffer.write(to: url, atomically: true, encoding: .utf8)
        }
    }
}

// MARK: - Inline Plots Produced by Scripts

public nonisolated struct ScriptPlotSeries: Identifiable, Sendable {
    public enum Kind: String, Sendable {
        case line
        case scatter
        case histogram
    }

    public let id: UUID
    public let title: String
    public let kind: Kind
    public let xValues: [Double]
    public let yValues: [Double]
    public let binLabels: [String]

    public init(title: String, kind: Kind, xValues: [Double], yValues: [Double], binLabels: [String] = []) {
        self.id = UUID()
        self.title = title
        self.kind = kind
        self.xValues = xValues
        self.yValues = yValues
        self.binLabels = binLabels
    }
}

// MARK: - Debugger State & Synchronization (runs on dedicated Thread, never blocks Swift pool)

public nonisolated enum ScriptDebugAction: Sendable {
    case resume
    case stepOver
    case stepInto
    case stepOut
    case stop
}

public nonisolated struct ScriptVariableSnapshot: Identifiable, Sendable {
    public var id: String { name }
    public let name: String
    public let typeName: String
    public let valueText: String
}

public nonisolated struct ScriptStackFrameSnapshot: Identifiable, Sendable {
    public let id: Int
    public let name: String
    public let line: Int
}

public nonisolated struct ScriptDebugPauseSnapshot: @unchecked Sendable {
    public let line: Int
    public let reason: String
    public let variables: [ScriptVariableSnapshot]
    public let callStack: [ScriptStackFrameSnapshot]
    public let rawLocals: [String: ScriptValue]
}

public nonisolated final class ScriptDebugController: @unchecked Sendable {
    private let condition = NSCondition()
    private var cancelled: Bool = false
    private var debugEnabled: Bool = false
    private var breakpoints: Set<Int> = []
    private var pendingAction: ScriptDebugAction? = nil
    private var stepMode: StepMode = .none
    private var targetDepth: Int = 0
    private var lastPausedLine: Int = -1
    private var executedStatements: Int = 0
    private let maxStatements: Int = 250_000

    private var onPause: ((ScriptDebugPauseSnapshot) -> Void)?
    private var onOutput: ((String, Bool) -> Void)?
    private var onPlot: ((ScriptPlotSeries) -> Void)?
    private var onFileMutated: (() -> Void)?

    private enum StepMode {
        case none
        case into
        case over
        case out
    }

    public init(
        debugEnabled: Bool,
        breakpoints: Set<Int>,
        onPause: @escaping (ScriptDebugPauseSnapshot) -> Void,
        onOutput: @escaping (String, Bool) -> Void,
        onPlot: @escaping (ScriptPlotSeries) -> Void,
        onFileMutated: @escaping () -> Void
    ) {
        self.debugEnabled = debugEnabled
        self.breakpoints = breakpoints
        self.stepMode = debugEnabled ? .into : .none
        self.onPause = onPause
        self.onOutput = onOutput
        self.onPlot = onPlot
        self.onFileMutated = onFileMutated
    }

    public func updateBreakpoints(_ newSet: Set<Int>) {
        condition.lock()
        breakpoints = newSet
        condition.unlock()
    }

    public func send(_ action: ScriptDebugAction) {
        condition.lock()
        if action == .stop {
            cancelled = true
        }
        pendingAction = action
        condition.broadcast()
        condition.unlock()
    }

    public func emitStdout(_ text: String) {
        onOutput?(text, false)
    }

    public func emitStderr(_ text: String) {
        onOutput?(text, true)
    }

    public func emitPlot(_ plot: ScriptPlotSeries) {
        onPlot?(plot)
    }

    public func notifyFileMutated() {
        onFileMutated?()
    }

    public func checkCancelled() throws {
        condition.lock()
        let isStop = cancelled
        condition.unlock()
        if isStop {
            throw ScriptRuntimeError("Execution stopped by user")
        }
    }

    func beforeStatement(
        line: Int,
        depth: Int,
        callStack: [(String, Int)],
        locals: [String: ScriptValue]
    ) throws {
        guard line > 0 else { return }
        condition.lock()
        executedStatements += 1
        let overLimit = executedStatements > maxStatements
        let isStop = cancelled
        let shouldPause: Bool
        let reason: String

        if isStop || overLimit {
            condition.unlock()
            if overLimit {
                throw ScriptRuntimeError("Execution halted: exceeded \(maxStatements) statement safety limit", line: line)
            }
            throw ScriptRuntimeError("Execution stopped by user")
        }

        if line == lastPausedLine && (stepMode == .into || stepMode == .over) {
            condition.unlock()
            return
        }

        if breakpoints.contains(line) && line != lastPausedLine {
            shouldPause = true
            reason = "Breakpoint"
        } else if debugEnabled {
            switch stepMode {
            case .into:
                shouldPause = true
                reason = "Step"
            case .over:
                shouldPause = depth <= targetDepth
                reason = "Step Over"
            case .out:
                shouldPause = depth < targetDepth
                reason = "Step Out"
            case .none:
                shouldPause = false
                reason = ""
            }
        } else {
            shouldPause = false
            reason = ""
        }

        guard shouldPause else {
            if line != lastPausedLine { lastPausedLine = -1 }
            condition.unlock()
            return
        }

        lastPausedLine = line
        pendingAction = nil

        let varSnaps = locals.keys.sorted().prefix(48).map { key -> ScriptVariableSnapshot in
            let v = locals[key] ?? .none
            return ScriptVariableSnapshot(name: key, typeName: v.typeName, valueText: v.displayString)
        }
        let stackSnaps = callStack.enumerated().reversed().map { idx, item in
            ScriptStackFrameSnapshot(id: idx, name: item.0, line: item.1)
        }
        let snapshot = ScriptDebugPauseSnapshot(
            line: line,
            reason: reason,
            variables: varSnaps,
            callStack: stackSnaps,
            rawLocals: locals
        )
        condition.unlock()

        onPause?(snapshot)

        condition.lock()
        while !cancelled && pendingAction == nil {
            condition.wait()
        }
        let action = cancelled ? .stop : (pendingAction ?? .resume)
        pendingAction = nil
        switch action {
        case .resume:
            stepMode = .none
            lastPausedLine = line
        case .stepInto:
            stepMode = .into
            targetDepth = depth
            lastPausedLine = line
        case .stepOver:
            stepMode = .over
            targetDepth = depth
            lastPausedLine = line
        case .stepOut:
            stepMode = .out
            targetDepth = depth
            lastPausedLine = line
        case .stop:
            cancelled = true
            condition.unlock()
            throw ScriptRuntimeError("Execution stopped by user")
        }
        condition.unlock()
    }
}

// MARK: - Sandbox File Store (Scripts + SensorLogs data files)

public nonisolated enum ScriptFileLocation: String, CaseIterable, Identifiable, Sendable {
    case scripts = "Scripts"
    case data = "SensorLogs"
    public var id: String { rawValue }
}

public nonisolated struct WorkspaceFileItem: Identifiable, Hashable, Sendable {
    public var id: URL { url }
    public let url: URL
    public let name: String
    public let ext: String
    public let location: ScriptFileLocation
    public let byteSize: Int64
    public let modifiedAt: Date
}

public nonisolated enum ScriptFileStore {
    private static let providerLock = NSLock()
    private static var _dataDirectoryURLProvider: @Sendable () -> URL = {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let dir = docs.appendingPathComponent("SensorLogs", isDirectory: true)
        if !FileManager.default.fileExists(atPath: dir.path) {
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return dir
    }

    public static func configureDataDirectory(provider: @escaping @Sendable () -> URL) {
        providerLock.lock()
        _dataDirectoryURLProvider = provider
        providerLock.unlock()
    }

    private static var _liveSensorProvider: @Sendable () -> [String: Double] = { [:] }
    private static var _torchHandler: @Sendable (Double) -> Bool = { _ in false }
    private static var _hapticHandler: @Sendable (String) -> Bool = { _ in false }

    public static func configureLiveSensorProvider(_ provider: @escaping @Sendable () -> [String: Double]) {
        providerLock.lock()
        _liveSensorProvider = provider
        providerLock.unlock()
    }

    public static func configureTorchHandler(_ handler: @escaping @Sendable (Double) -> Bool) {
        providerLock.lock()
        _torchHandler = handler
        providerLock.unlock()
    }

    public static func configureHapticHandler(_ handler: @escaping @Sendable (String) -> Bool) {
        providerLock.lock()
        _hapticHandler = handler
        providerLock.unlock()
    }

    public static func readLiveSensors() -> [String: Double] {
        providerLock.lock()
        let provider = _liveSensorProvider
        providerLock.unlock()
        return provider()
    }

    @discardableResult
    public static func setTorch(level: Double) -> Bool {
        providerLock.lock()
        let handler = _torchHandler
        providerLock.unlock()
        return handler(Swift.max(0.0, Swift.min(1.0, level)))
    }

    @discardableResult
    public static func triggerHaptic(style: String) -> Bool {
        providerLock.lock()
        let handler = _hapticHandler
        providerLock.unlock()
        return handler(style)
    }

    public static func scriptsDirectoryURL() -> URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let dir = docs.appendingPathComponent("Scripts", isDirectory: true)
        if !FileManager.default.fileExists(atPath: dir.path) {
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return dir
    }

    public static func dataDirectoryURL() -> URL {
        providerLock.lock()
        let provider = _dataDirectoryURLProvider
        providerLock.unlock()
        return provider()
    }

    public static func directoryURL(for location: ScriptFileLocation) -> URL {
        switch location {
        case .scripts: return scriptsDirectoryURL()
        case .data:    return dataDirectoryURL()
        }
    }

    public static func listFiles(in location: ScriptFileLocation) -> [WorkspaceFileItem] {
        let dir = directoryURL(for: location)
        guard let urls = try? FileManager.default.contentsOfDirectory(
            at: dir,
            includingPropertiesForKeys: [.contentModificationDateKey, .fileSizeKey, .isRegularFileKey],
            options: [.skipsHiddenFiles]
        ) else { return [] }
        return urls.compactMap { url -> WorkspaceFileItem? in
            let vals = try? url.resourceValues(forKeys: [.contentModificationDateKey, .fileSizeKey, .isRegularFileKey])
            guard vals?.isRegularFile != false else { return nil }
            return WorkspaceFileItem(
                url: url,
                name: url.lastPathComponent,
                ext: url.pathExtension.uppercased(),
                location: location,
                byteSize: Int64(vals?.fileSize ?? 0),
                modifiedAt: vals?.contentModificationDate ?? Date()
            )
        }.sorted { $0.modifiedAt > $1.modifiedAt }
    }

    /// Resolves relative file paths safely inside SensorLogs/ (or Scripts/ if present).
    /// Prevents path traversal outside the app sandbox directories.
    public static func resolveSafeURL(_ rawPath: String, forWriting: Bool) throws -> URL {
        let trimmed = rawPath.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            throw ScriptRuntimeError("Empty file path")
        }
        if trimmed.contains("..") {
            throw ScriptRuntimeError("Relative parent traversal ('..') is blocked for sandbox safety")
        }
        let cleaned = trimmed.hasPrefix("/") ? String(trimmed.dropFirst()) : trimmed
        let dataDir = dataDirectoryURL()
        let scriptDir = scriptsDirectoryURL()

        if cleaned.hasPrefix("Scripts/") {
            let sub = String(cleaned.dropFirst("Scripts/".count))
            return scriptDir.appendingPathComponent((sub as NSString).lastPathComponent)
        }
        if cleaned.hasPrefix("SensorLogs/") {
            let sub = String(cleaned.dropFirst("SensorLogs/".count))
            return dataDir.appendingPathComponent((sub as NSString).lastPathComponent)
        }

        let fileName = (cleaned as NSString).lastPathComponent
        let dataCandidate = dataDir.appendingPathComponent(fileName)
        let scriptCandidate = scriptDir.appendingPathComponent(fileName)
        if !forWriting {
            if FileManager.default.fileExists(atPath: dataCandidate.path) { return dataCandidate }
            if FileManager.default.fileExists(atPath: scriptCandidate.path) { return scriptCandidate }
        }
        if forWriting && ScriptLanguage.detect(from: fileName) != nil {
            return scriptCandidate
        }
        return dataCandidate
    }

    public static func parseCSVText(_ text: String) -> (headers: [String], rows: [[String]]) {
        let rawLines = text.components(separatedBy: .newlines).filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
        guard let first = rawLines.first else { return ([], []) }
        let headers = splitCSVRow(first)
        let rows = rawLines.dropFirst().map { splitCSVRow($0) }
        return (headers, rows)
    }

    static func splitCSVRow(_ line: String) -> [String] {
        var result: [String] = []
        var field = ""
        var inQuotes = false
        var idx = line.startIndex
        while idx < line.endIndex {
            let ch = line[idx]
            if ch == "\"" {
                let next = line.index(after: idx)
                if inQuotes && next < line.endIndex && line[next] == "\"" {
                    field.append("\"")
                    idx = line.index(after: next)
                    continue
                }
                inQuotes.toggle()
            } else if ch == "," && !inQuotes {
                result.append(field.trimmingCharacters(in: .whitespaces))
                field = ""
            } else {
                field.append(ch)
            }
            idx = line.index(after: idx)
        }
        result.append(field.trimmingCharacters(in: .whitespaces))
        return result
    }

    static func csvEscape(_ value: String) -> String {
        if value.contains(",") || value.contains("\"") || value.contains("\n") {
            return "\"" + value.replacingOccurrences(of: "\"", with: "\"\"") + "\""
        }
        return value
    }

    public static func ensureSampleDataFileIfNeeded() {
        let sampleURL = dataDirectoryURL().appendingPathComponent("sample_imu.csv")
        if FileManager.default.fileExists(atPath: sampleURL.path) { return }
        var lines = ["t,ax,ay,az,pressure_hpa"]
        for i in 0..<40 {
            let t = Double(i) * 0.1
            let ax = 0.12 * sin(t * 2.4) + 0.02 * cos(t * 7.1)
            let ay = 0.08 * cos(t * 1.8) - 0.03 * sin(t * 5.0)
            let az = 1.00 + 0.05 * sin(t * 3.1)
            let p = 1013.25 - 0.08 * t + 0.02 * sin(t * 0.9)
            lines.append(String(format: "%.1f,%.4f,%.4f,%.4f,%.2f", t, ax, ay, az, p))
        }
        try? lines.joined(separator: "\n").write(to: sampleURL, atomically: true, encoding: .utf8)
    }

    public static func seedStarterScriptsIfNeeded() {
        let dir = scriptsDirectoryURL()
        let pyURL = dir.appendingPathComponent("analyze_imu.py")
        if !FileManager.default.fileExists(atPath: pyURL.path) {
            try? ScriptTemplates.python.write(to: pyURL, atomically: true, encoding: .utf8)
        }
        let cURL = dir.appendingPathComponent("filter_accel.c")
        if !FileManager.default.fileExists(atPath: cURL.path) {
            try? ScriptTemplates.c.write(to: cURL, atomically: true, encoding: .utf8)
        }
        let rURL = dir.appendingPathComponent("fit_pressure.r")
        if !FileManager.default.fileExists(atPath: rURL.path) {
            try? ScriptTemplates.r.write(to: rURL, atomically: true, encoding: .utf8)
        }
    }
}

// MARK: - Shared Statistics Helpers

public nonisolated enum ScriptStats {
    static func mean(_ xs: [Double]) -> Double {
        guard !xs.isEmpty else { return .nan }
        return xs.reduce(0, +) / Double(xs.count)
    }

    static func variance(_ xs: [Double]) -> Double {
        guard xs.count >= 2 else { return .nan }
        let m = mean(xs)
        let ss = xs.reduce(0.0) { $0 + ($1 - m) * ($1 - m) }
        return ss / Double(xs.count - 1)
    }

    static func sd(_ xs: [Double]) -> Double {
        let v = variance(xs)
        return v.isNaN ? .nan : sqrt(v)
    }

    static func median(_ xs: [Double]) -> Double {
        guard !xs.isEmpty else { return .nan }
        let s = xs.sorted()
        let n = s.count
        if n % 2 == 1 { return s[n / 2] }
        return 0.5 * (s[n / 2 - 1] + s[n / 2])
    }

    static func quantile(_ xs: [Double], q: Double) -> Double {
        guard !xs.isEmpty else { return .nan }
        let s = xs.sorted()
        let pos = Swift.max(0.0, Swift.min(1.0, q)) * Double(s.count - 1)
        let lo = Int(floor(pos))
        let hi = Int(ceil(pos))
        if lo == hi { return s[lo] }
        let frac = pos - Double(lo)
        return s[lo] * (1.0 - frac) + s[hi] * frac
    }

    static func correlation(_ x: [Double], _ y: [Double]) -> Double {
        let n = Swift.min(x.count, y.count)
        guard n >= 2 else { return .nan }
        let xs = Array(x.prefix(n)), ys = Array(y.prefix(n))
        let mx = mean(xs), my = mean(ys)
        var num = 0.0, dx2 = 0.0, dy2 = 0.0
        for i in 0..<n {
            let dx = xs[i] - mx
            let dy = ys[i] - my
            num += dx * dy
            dx2 += dx * dx
            dy2 += dy * dy
        }
        let den = sqrt(dx2 * dy2)
        return den > 0 ? num / den : .nan
    }

    static func covariance(_ x: [Double], _ y: [Double]) -> Double {
        let n = Swift.min(x.count, y.count)
        guard n >= 2 else { return .nan }
        let xs = Array(x.prefix(n)), ys = Array(y.prefix(n))
        let mx = mean(xs), my = mean(ys)
        var num = 0.0
        for i in 0..<n { num += (xs[i] - mx) * (ys[i] - my) }
        return num / Double(n - 1)
    }

    static func ols(x: [Double], y: [Double]) -> (intercept: Double, slope: Double, r2: Double, fitted: [Double], residuals: [Double]) {
        let n = Swift.min(x.count, y.count)
        guard n >= 2 else { return (.nan, .nan, .nan, [], []) }
        let xs = Array(x.prefix(n)), ys = Array(y.prefix(n))
        let mx = mean(xs), my = mean(ys)
        var sxx = 0.0, sxy = 0.0
        for i in 0..<n {
            let dx = xs[i] - mx
            sxx += dx * dx
            sxy += dx * (ys[i] - my)
        }
        let slope = sxx > 0 ? sxy / sxx : 0
        let intercept = my - slope * mx
        let fitted = xs.map { intercept + slope * $0 }
        let residuals = zip(ys, fitted).map { $0 - $1 }
        let ssRes = residuals.reduce(0.0) { $0 + $1 * $1 }
        let ssTot = ys.reduce(0.0) { $0 + ($1 - my) * ($1 - my) }
        let r2 = ssTot > 0 ? 1.0 - (ssRes / ssTot) : 1.0
        return (intercept, slope, r2, fitted, residuals)
    }
}

// MARK: - Starter Templates (Real SensorLogs I/O + Plotting)

public nonisolated enum ScriptTemplates {
    public static func template(for language: ScriptLanguage) -> String {
        switch language {
        case .python: return python
        case .c:      return c
        case .r:      return r
        }
    }

    public static let python = """
# Python Workbench — reads SensorLogs/sample_imu.csv, computes G-magnitude & saves output
import math
import statistics

print("Files in SensorLogs:", list_files())
rows = read_csv("sample_imu.csv")
print(f"Loaded {len(rows)} rows")

ts = []
mags = []
for row in rows:
    t = float(row["t"])
    ax = float(row["ax"])
    ay = float(row["ay"])
    az = float(row["az"])
    g = math.sqrt(ax*ax + ay*ay + az*az)
    ts.append(t)
    mags.append(round(g, 5))

print(f"Mean |G| = {statistics.mean(mags):.4f} g | SD = {statistics.stdev(mags):.4f} g")
print(f"Peak |G| = {max(mags):.4f} g | Min = {min(mags):.4f} g")

out = []
for i in range(len(ts)):
    out.append({"t": ts[i], "g_mag": mags[i]})
write_csv("imu_gmag_py.csv", out)
print("Saved imu_gmag_py.csv to SensorLogs!")

plot(mags, x=ts, label="|G| Acceleration (g)")
"""

    public static let c = """
// C Workbench — reads sample_imu.csv, smooths acceleration & exports filtered CSV
#include <stdio.h>
#include <math.h>

#define MAX_ROWS 64

int main() {
    double t[MAX_ROWS];
    double az[MAX_ROWS];
    double smooth[MAX_ROWS];

    int n = read_csv_col("sample_imu.csv", "t", t, MAX_ROWS);
    int m = read_csv_col("sample_imu.csv", "az", az, MAX_ROWS);
    if (m < n) n = m;

    printf("Read %d samples from sample_imu.csv\\n", n);
    if (n <= 0) return 1;

    for (int i = 0; i < n; i++) {
        if (i == 0) {
            smooth[i] = az[i];
        } else {
            smooth[i] = 0.25 * az[i] + 0.75 * smooth[i - 1];
        }
    }

    printf("Raw mean=%.4f sd=%.4f\\n", mean_arr(az, n), stddev_arr(az, n));
    printf("EMA mean=%.4f sd=%.4f\\n", mean_arr(smooth, n), stddev_arr(smooth, n));

    write_csv_pair("imu_ema_c.csv", "t", "az_ema", t, smooth, n);
    printf("Saved imu_ema_c.csv to SensorLogs!\\n");

    plot_series(smooth, n, "Smoothed az (EMA)");
    return 0;
}
"""

    public static let r = """
# R Workbench — vectorized stats, OLS regression & histogram on sample_imu.csv
df <- read.csv("sample_imu.csv")
cat("Loaded", nrow(df), "rows x", ncol(df), "cols\\n")
print(names(df))

p <- df$pressure_hpa
t <- df$t

cat(sprintf("Pressure mean=%.2f hPa, sd=%.3f hPa, cor(t,p)=%.3f\\n",
            mean(p), sd(p), cor(t, p)))

fit <- lm(p ~ t)
print(fit$coefficients)
cat(sprintf("R^2 = %.4f\\n", fit$r.squared))

out <- data.frame(t = t, pressure_hpa = p, fitted = fit$fitted.values, residual = fit$residuals)
write.csv(out, "pressure_fit_r.csv")
cat("Saved pressure_fit_r.csv to SensorLogs!\\n")

plot(t, p, main = "Barometric Pressure (hPa)")
hist(fit$residuals, breaks = 8, main = "OLS Residuals")
"""
}
