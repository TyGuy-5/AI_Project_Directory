import Combine
import Foundation
import UniformTypeIdentifiers
import UIKit
import ScriptKit

// MARK: - Python, C & R Script Workbench Plugin (On-Device Interpreters + Debugger + Data File IDE)

enum WorkbenchDrawerTab: String, CaseIterable, Identifiable {
    case console = "Console"
    case debug = "Debug"
    case plots = "Plots"
    case files = "Files"
    var id: String { rawValue }
}

enum WorkbenchEditorMode: String, CaseIterable, Identifiable {
    case edit = "Edit"
    case breakpoints = "Breakpoints"
    var id: String { rawValue }
}

struct ConsoleEntry: Identifiable, Sendable {
    let id = UUID()
    let text: String
    let isError: Bool
}

@MainActor
final class ScriptWorkbenchPlugin: ObservableObject {
    let id = "plugin.scriptWorkbench"
    var isRunning: Bool { isExecuting }

    // Active buffer state
    @Published var language: ScriptLanguage = .python
    @Published var currentFileURL: URL? = nil
    @Published var currentFileName: String = "analyze_imu.py"
    @Published var currentLocation: ScriptFileLocation = .scripts
    @Published var codeText: String = ScriptTemplates.python {
        didSet {
            if !suppressDirtyTracking && oldValue != codeText {
                isDirty = true
            }
        }
    }
    @Published var isDirty: Bool = false

    // UI state
    @Published var showFullWorkbench: Bool = false
    @Published var editorMode: WorkbenchEditorMode = .edit
    @Published var drawerTab: WorkbenchDrawerTab = .console
    @Published var fileBrowserLocation: ScriptFileLocation = .data
    @Published var showNewFileAlert: Bool = false
    @Published var newFileNameDraft: String = "script.py"
    @Published var showImportPicker: Bool = false

    // File listings
    @Published var scriptFiles: [WorkspaceFileItem] = []
    @Published var dataFiles: [WorkspaceFileItem] = []

    // Execution & Debugger state
    @Published var isExecuting: Bool = false
    @Published var isPaused: Bool = false
    @Published var pausedLine: Int? = nil
    @Published var pausedReason: String = ""
    @Published var statusText: String = "Ready — pure-Swift sandboxed runtime"
    @Published var lastElapsedMs: Double? = nil
    @Published var breakpoints: Set<Int> = [] {
        didSet { activeController?.updateBreakpoints(breakpoints) }
    }
    @Published var consoleEntries: [ConsoleEntry] = []
    @Published var variables: [ScriptVariableSnapshot] = []
    @Published var callStack: [ScriptStackFrameSnapshot] = []
    @Published var watchInput: String = ""
    @Published var watchExpressions: [String] = []
    @Published var watchResults: [String: String] = [:]
    @Published var plots: [ScriptPlotSeries] = []
    @Published var lastErrorLine: Int? = nil

    private var suppressDirtyTracking: Bool = false
    private var activeController: ScriptDebugController? = nil
    private var lastRawLocals: [String: ScriptValue] = [:]
    weak var boundContext: SharedSensorContext? = nil

    init() {
        ScriptFileStore.ensureSampleDataFileIfNeeded()
        ScriptFileStore.seedStarterScriptsIfNeeded()
        refreshFiles()
        // Load seeded Python starter into editor
        let pyURL = ScriptFileStore.scriptsDirectoryURL().appendingPathComponent("analyze_imu.py")
        if let content = try? String(contentsOf: pyURL, encoding: .utf8) {
            suppressDirtyTracking = true
            currentFileURL = pyURL
            currentFileName = pyURL.lastPathComponent
            currentLocation = .scripts
            codeText = content
            isDirty = false
            suppressDirtyTracking = false
        }
    }

    var consolePlainText: String {
        consoleEntries.map(\.text).joined()
    }

    var currentFileIsScript: Bool {
        ScriptLanguage.detect(from: currentFileName) != nil
    }

    // MARK: File Management

    func refreshFiles() {
        scriptFiles = ScriptFileStore.listFiles(in: .scripts)
        dataFiles = ScriptFileStore.listFiles(in: .data)
        boundContext?.logLibrary?.refreshFiles()
    }

    func switchLanguage(_ newLang: ScriptLanguage, loadStarter: Bool = true) {
        if isExecuting { stopExecution() }
        language = newLang
        if loadStarter {
            let seededName: String
            switch newLang {
            case .python: seededName = "analyze_imu.py"
            case .c:      seededName = "filter_accel.c"
            case .r:      seededName = "fit_pressure.r"
            }
            let url = ScriptFileStore.scriptsDirectoryURL().appendingPathComponent(seededName)
            suppressDirtyTracking = true
            if let existing = try? String(contentsOf: url, encoding: .utf8) {
                codeText = existing
                currentFileURL = url
            } else {
                codeText = ScriptTemplates.template(for: newLang)
                currentFileURL = url
            }
            currentFileName = seededName
            currentLocation = .scripts
            isDirty = false
            breakpoints.removeAll()
            pausedLine = nil
            lastErrorLine = nil
            suppressDirtyTracking = false
            statusText = "Loaded \(seededName)"
        }
    }

    func openFile(_ item: WorkspaceFileItem) {
        if isExecuting { stopExecution() }
        guard let text = try? String(contentsOf: item.url, encoding: .utf8) else {
            appendConsole("Cannot open \(item.name) as UTF-8 text.\n", isError: true)
            return
        }
        suppressDirtyTracking = true
        currentFileURL = item.url
        currentFileName = item.name
        currentLocation = item.location
        if let detected = ScriptLanguage.detect(from: item.name) {
            language = detected
        }
        codeText = text
        isDirty = false
        breakpoints.removeAll()
        pausedLine = nil
        lastErrorLine = nil
        suppressDirtyTracking = false
        statusText = "Opened \(item.location.rawValue)/\(item.name)"
    }

    func saveCurrentFile() {
        let dir = ScriptFileStore.directoryURL(for: currentLocation)
        let targetURL = currentFileURL ?? dir.appendingPathComponent(currentFileName)
        do {
            try FileManager.default.createDirectory(at: targetURL.deletingLastPathComponent(), withIntermediateDirectories: true)
            try codeText.write(to: targetURL, atomically: true, encoding: .utf8)
            currentFileURL = targetURL
            currentFileName = targetURL.lastPathComponent
            isDirty = false
            refreshFiles()
            statusText = "Saved \(currentFileName) (\(codeText.utf8.count) B)"
        } catch {
            statusText = "Save error: \(error.localizedDescription)"
            appendConsole("Save failed: \(error.localizedDescription)\n", isError: true)
        }
    }

    func createNewFile(named rawName: String, in location: ScriptFileLocation) {
        var name = rawName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !name.isEmpty else { return }
        name = (name as NSString).lastPathComponent
        if location == .scripts && ScriptLanguage.detect(from: name) == nil {
            name += ".\(language.fileExtension)"
        }
        let url = ScriptFileStore.directoryURL(for: location).appendingPathComponent(name)
        let initial: String
        if let detected = ScriptLanguage.detect(from: name) {
            language = detected
            initial = ScriptTemplates.template(for: detected)
        } else if name.lowercased().hasSuffix(".csv") {
            initial = "col1,col2\n0,0.0\n1,1.0\n"
        } else if name.lowercased().hasSuffix(".json") {
            initial = "{\n  \"notes\": \"Sensor Hub data\"\n}\n"
        } else {
            initial = ""
        }
        try? initial.write(to: url, atomically: true, encoding: .utf8)
        refreshFiles()
        suppressDirtyTracking = true
        currentFileURL = url
        currentFileName = name
        currentLocation = location
        codeText = initial
        isDirty = false
        breakpoints.removeAll()
        suppressDirtyTracking = false
        statusText = "Created \(name)"
    }

    func deleteFile(_ item: WorkspaceFileItem) {
        try? FileManager.default.removeItem(at: item.url)
        if currentFileURL == item.url {
            currentFileURL = nil
            isDirty = true
        }
        refreshFiles()
        statusText = "Deleted \(item.name)"
    }

    func importExternalFile(from sourceURL: URL) {
        let accessed = sourceURL.startAccessingSecurityScopedResource()
        defer { if accessed { sourceURL.stopAccessingSecurityScopedResource() } }
        let destLoc: ScriptFileLocation = ScriptLanguage.detect(from: sourceURL.lastPathComponent) != nil ? .scripts : .data
        let dest = ScriptFileStore.directoryURL(for: destLoc).appendingPathComponent(sourceURL.lastPathComponent)
        try? FileManager.default.removeItem(at: dest)
        do {
            try FileManager.default.copyItem(at: sourceURL, to: dest)
            refreshFiles()
            statusText = "Imported \(dest.lastPathComponent) → \(destLoc.rawValue)"
            if let item = (destLoc == .scripts ? scriptFiles : dataFiles).first(where: { $0.url == dest }) {
                openFile(item)
            }
        } catch {
            appendConsole("Import error: \(error.localizedDescription)\n", isError: true)
        }
    }

    func seedSampleData() {
        let sampleURL = ScriptFileStore.dataDirectoryURL().appendingPathComponent("sample_imu.csv")
        try? FileManager.default.removeItem(at: sampleURL)
        ScriptFileStore.ensureSampleDataFileIfNeeded()
        refreshFiles()
        statusText = "Regenerated SensorLogs/sample_imu.csv"
    }

    // MARK: Breakpoints & Watches

    func toggleBreakpoint(line: Int) {
        if breakpoints.contains(line) { breakpoints.remove(line) }
        else { breakpoints.insert(line) }
    }

    func addWatchExpression() {
        let trimmed = watchInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, !watchExpressions.contains(trimmed) else { return }
        watchExpressions.append(trimmed)
        watchInput = ""
        refreshWatchResults()
    }

    func removeWatchExpression(_ expr: String) {
        watchExpressions.removeAll { $0 == expr }
        watchResults.removeValue(forKey: expr)
    }

    private func refreshWatchResults() {
        guard !lastRawLocals.isEmpty else { return }
        var updated: [String: String] = [:]
        for w in watchExpressions {
            switch language {
            case .python: updated[w] = PythonInterpreter.evalQuick(w, locals: lastRawLocals)
            case .c:      updated[w] = CInterpreter.evalQuick(w, locals: lastRawLocals)
            case .r:      updated[w] = RInterpreter.evalQuick(w, locals: lastRawLocals)
            }
        }
        watchResults = updated
    }

    // MARK: Execution & Stepping Debugger

    func run(debugMode: Bool) {
        if isExecuting { stopExecution() }
        // Auto-save edited script before running
        if isDirty && currentFileURL != nil {
            saveCurrentFile()
        }

        let source = codeText
        let activeLang = ScriptLanguage.detect(from: currentFileName) ?? language
        language = activeLang

        consoleEntries.removeAll()
        plots.removeAll()
        variables.removeAll()
        callStack.removeAll()
        watchResults.removeAll()
        lastRawLocals.removeAll()
        pausedLine = nil
        lastErrorLine = nil
        isPaused = false
        isExecuting = true
        lastElapsedMs = nil
        editorMode = debugMode ? .breakpoints : editorMode
        drawerTab = debugMode ? .debug : .console
        statusText = debugMode ? "Debugging \(currentFileName)..." : "Running \(currentFileName)..."
        boundContext?.setPluginActive(id, isActive: true)

        let controller = ScriptDebugController(
            debugEnabled: debugMode,
            breakpoints: breakpoints,
            onPause: { [weak self] snap in
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    self.isPaused = true
                    self.pausedLine = snap.line
                    self.pausedReason = snap.reason
                    self.variables = snap.variables
                    self.callStack = snap.callStack
                    self.lastRawLocals = snap.rawLocals
                    self.refreshWatchResults()
                    self.drawerTab = .debug
                    self.editorMode = .breakpoints
                    self.statusText = "Paused L\(snap.line) (\(snap.reason))"
                }
            },
            onOutput: { [weak self] chunk, isErr in
                Task { @MainActor [weak self] in
                    self?.appendConsole(chunk, isError: isErr)
                }
            },
            onPlot: { [weak self] series in
                Task { @MainActor [weak self] in
                    self?.plots.append(series)
                }
            },
            onFileMutated: { [weak self] in
                Task { @MainActor [weak self] in
                    self?.refreshFiles()
                }
            }
        )
        activeController = controller

        // Run interpreter on a dedicated Thread (never blocks Swift's cooperative pool during debug waits!)
        let thread = Thread { [weak self] in
            let t0 = CACurrentMediaTime()
            var runError: ScriptRuntimeError? = nil
            var unexpectedError: String? = nil

            do {
                switch activeLang {
                case .python:
                    try PythonInterpreter(debug: controller).execute(source: source)
                case .c:
                    try CInterpreter(debug: controller).execute(source: source)
                case .r:
                    try RInterpreter(debug: controller).execute(source: source)
                }
            } catch let err as ScriptRuntimeError {
                runError = err
            } catch {
                unexpectedError = error.localizedDescription
            }

            let elapsedMs = (CACurrentMediaTime() - t0) * 1000.0
            let finalRunError = runError
            let finalUnexpectedError = unexpectedError
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.isExecuting = false
                self.isPaused = false
                self.pausedLine = nil
                self.activeController = nil
                self.lastElapsedMs = elapsedMs
                self.boundContext?.setPluginActive(self.id, isActive: false)
                self.refreshFiles()

                if let err = finalRunError {
                    if err.message == "Execution stopped by user" {
                        self.appendConsole("[stopped]\n", isError: false)
                        self.statusText = "Stopped"
                    } else {
                        self.lastErrorLine = err.line
                        self.appendConsole("ERROR: \(err.description)\n", isError: true)
                        self.statusText = "Error: \(err.description)"
                        self.drawerTab = .console
                    }
                } else if let finalUnexpectedError {
                    self.appendConsole("ERROR: \(finalUnexpectedError)\n", isError: true)
                    self.statusText = "Error: \(finalUnexpectedError)"
                    self.drawerTab = .console
                } else {
                    self.statusText = String(format: "Finished in %.1f ms%@", elapsedMs, self.plots.isEmpty ? "" : " · \(self.plots.count) plot(s)")
                    if !self.plots.isEmpty && !debugMode {
                        self.drawerTab = .plots
                    }
                }
            }
        }
        thread.name = "com.sensorhub.scriptrunner"
        thread.qualityOfService = .userInitiated
        thread.start()
    }

    func debugAction(_ action: ScriptDebugAction) {
        if action == .stop {
            stopExecution()
            return
        }
        isPaused = false
        statusText = "Stepping..."
        activeController?.send(action)
    }

    func stopExecution() {
        activeController?.send(.stop)
        activeController = nil
        isExecuting = false
        isPaused = false
        pausedLine = nil
        boundContext?.setPluginActive(id, isActive: false)
        statusText = "Stopped"
    }

    func clearConsole() {
        consoleEntries.removeAll()
        lastErrorLine = nil
    }

    private func appendConsole(_ text: String, isError: Bool) {
        consoleEntries.append(ConsoleEntry(text: text, isError: isError))
        if consoleEntries.count > 400 {
            consoleEntries.removeFirst(consoleEntries.count - 400)
        }
    }

    func pause() {
        stopExecution()
    }

    func resume() {
        // Explicit user-triggered execution only.
    }

}

// MARK: - Dashboard Card View
