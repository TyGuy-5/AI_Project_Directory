import SwiftUI
import Combine
import Foundation
import UniformTypeIdentifiers
import UIKit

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
final class ScriptWorkbenchPlugin: ObservableObject, InstrumentPlugin {
    let id = "plugin.scriptWorkbench"
    let title = "Script Workbench (Python / C / R)"
    let subtitle = "Run, edit, save & debug scripts on SensorLogs"
    let icon = "chevron.left.forwardslash.chevron.right"
    let accent = LabTheme.navy
    let category: InstrumentCategory = .siliconSystem
    let infoOverview = "On-device sandboxed script IDE supporting Python, C, and vectorized R subsets with real line-by-line debugging (breakpoints, Step Into/Over/Out, locals, watch expressions, call stack), inline line/histogram plotting, and full read/edit/save access to Documents/Scripts and Documents/SensorLogs."
    let hardwareSource = "Pure-Swift AST Interpreters (Python / C / R) | Dedicated Debug Thread | Sandbox File I/O"
    let usageTips = "iOS blocks spawning external python3/clang/Rscript binaries on-device, so this workbench runs built-in pure-Swift interpreters covering core syntax, math, JSON/CSV I/O, statistics, and OLS lm(). Use Breakpoints mode to tap line numbers and step through code."
    var shouldResumeAfterMasterPause: Bool { false }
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
    private weak var boundContext: SharedSensorContext? = nil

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
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.isExecuting = false
                self.isPaused = false
                self.pausedLine = nil
                self.activeController = nil
                self.lastElapsedMs = elapsedMs
                self.boundContext?.setPluginActive(self.id, isActive: false)
                self.refreshFiles()

                if let err = runError {
                    if err.message == "Execution stopped by user" {
                        self.appendConsole("[stopped]\n", isError: false)
                        self.statusText = "Stopped"
                    } else {
                        self.lastErrorLine = err.line
                        self.appendConsole("ERROR: \(err.description)\n", isError: true)
                        self.statusText = "Error: \(err.description)"
                        self.drawerTab = .console
                    }
                } else if let unexpectedError {
                    self.appendConsole("ERROR: \(unexpectedError)\n", isError: true)
                    self.statusText = "Error: \(unexpectedError)"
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

    func makeBody(compact: Bool, context: SharedSensorContext) -> AnyView {
        boundContext = context
        return AnyView(ScriptWorkbenchCardView(plugin: self, compact: compact))
    }
}

// MARK: - Dashboard Card View

private struct ScriptWorkbenchCardView: View {
    @ObservedObject var plugin: ScriptWorkbenchPlugin
    let compact: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                Text(plugin.language.shortBadge)
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .foregroundColor(.white)
                    .padding(.horizontal, 7)
                    .padding(.vertical, 3)
                    .background(plugin.accent, in: Capsule())

                Text(plugin.currentFileName + (plugin.isDirty ? " •" : ""))
                    .font(.system(size: 12, weight: .semibold, design: .monospaced))
                    .foregroundColor(LabTheme.primaryText)
                    .lineLimit(1)

                Spacer()

                Button {
                    plugin.showFullWorkbench = true
                } label: {
                    Label("Open IDE", systemImage: "arrow.up.left.and.arrow.down.right")
                        .font(.system(size: 11, weight: .semibold))
                }
                .buttonStyle(LabActionButtonStyle(color: plugin.accent, filledWhenInactive: true))
            }

            if !compact {
                LabSegmentBar(
                    items: ScriptLanguage.allCases,
                    selection: Binding(
                        get: { plugin.language },
                        set: { plugin.switchLanguage($0, loadStarter: true) }
                    ),
                    title: { $0.rawValue },
                    accent: plugin.accent
                )

                HStack(spacing: 8) {
                    MetricCell(label: "SCRIPTS", value: "\(plugin.scriptFiles.count)", accent: plugin.accent)
                    MetricCell(label: "DATA FILES", value: "\(plugin.dataFiles.count)", accent: LabTheme.teal)
                    MetricCell(label: "BREAKPTS", value: "\(plugin.breakpoints.count)", accent: LabTheme.crimson)
                }

                HStack(spacing: 8) {
                    Button {
                        plugin.run(debugMode: false)
                    } label: {
                        Label("Run", systemImage: "play.fill")
                    }
                    .buttonStyle(LabActionButtonStyle(color: LabTheme.emerald, filledWhenInactive: true))
                    .disabled(plugin.isExecuting)

                    Button {
                        plugin.run(debugMode: true)
                        plugin.showFullWorkbench = true
                    } label: {
                        Label("Debug", systemImage: "ladybug.fill")
                    }
                    .buttonStyle(LabActionButtonStyle(color: LabTheme.amber))

                    if plugin.isExecuting {
                        Button {
                            plugin.stopExecution()
                        } label: {
                            Label("Stop", systemImage: "stop.fill")
                        }
                        .buttonStyle(LabActionButtonStyle(color: LabTheme.crimson, filledWhenInactive: true))
                    }
                }
            }

            Text(plugin.statusText)
                .font(.system(size: 11, design: .monospaced))
                .foregroundColor(plugin.lastErrorLine != nil ? LabTheme.crimson : LabTheme.secondaryText)
                .lineLimit(2)

            if !compact && !plugin.consoleEntries.isEmpty {
                let tail = plugin.consolePlainText.split(separator: "\n").suffix(4).joined(separator: "\n")
                Text(tail)
                    .font(.system(size: 10.5, design: .monospaced))
                    .foregroundColor(LabTheme.primaryText)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(8)
                    .background(LabTheme.wellSurface, in: RoundedRectangle(cornerRadius: 8))
            }

            Text("Sandboxed pure-Swift interpreters (no external binaries on iOS). Reads & writes Documents/SensorLogs.")
                .font(.system(size: 9.5))
                .foregroundColor(LabTheme.secondaryText)
        }
        .sheet(isPresented: $plugin.showFullWorkbench) {
            ScriptWorkbenchFullView(plugin: plugin)
        }
    }
}

// MARK: - Fullscreen Script Workbench IDE

private struct ScriptWorkbenchFullView: View {
    @ObservedObject var plugin: ScriptWorkbenchPlugin
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                // Language + Editor Mode + Actions strip
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 8) {
                        Picker("Language", selection: Binding(
                            get: { plugin.language },
                            set: { plugin.switchLanguage($0, loadStarter: true) }
                        )) {
                            ForEach(ScriptLanguage.allCases) { lang in
                                Text(lang.rawValue).tag(lang)
                            }
                        }
                        .pickerStyle(.segmented)
                        .frame(width: 190)

                        Picker("Mode", selection: $plugin.editorMode) {
                            ForEach(WorkbenchEditorMode.allCases) { m in
                                Text(m.rawValue).tag(m)
                            }
                        }
                        .pickerStyle(.segmented)
                        .frame(width: 155)

                        Button {
                            plugin.saveCurrentFile()
                        } label: {
                            Label(plugin.isDirty ? "Save*" : "Saved", systemImage: "square.and.arrow.down")
                                .font(.system(size: 11, weight: .semibold))
                        }
                        .buttonStyle(LabActionButtonStyle(color: plugin.isDirty ? LabTheme.cobalt : LabTheme.slate, filledWhenInactive: plugin.isDirty))

                        Button {
                            plugin.newFileNameDraft = "new_script.\(plugin.language.fileExtension)"
                            plugin.showNewFileAlert = true
                        } label: {
                            Label("New", systemImage: "doc.badge.plus")
                                .font(.system(size: 11, weight: .semibold))
                        }
                        .buttonStyle(LabActionButtonStyle(color: LabTheme.teal))
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 8)
                }
                .background(LabTheme.cardSurface)

                Divider()

                // Execution & Debugger toolbar
                HStack(spacing: 6) {
                    if !plugin.isExecuting {
                        Button {
                            plugin.run(debugMode: false)
                        } label: {
                            Label("Run", systemImage: "play.fill")
                        }
                        .buttonStyle(LabActionButtonStyle(color: LabTheme.emerald, filledWhenInactive: true))

                        Button {
                            plugin.run(debugMode: true)
                        } label: {
                            Label("Debug", systemImage: "ladybug.fill")
                        }
                        .buttonStyle(LabActionButtonStyle(color: LabTheme.amber, filledWhenInactive: true))
                    } else {
                        Button {
                            plugin.debugAction(.resume)
                        } label: {
                            Image(systemName: "play.fill")
                        }
                        .buttonStyle(LabActionButtonStyle(color: LabTheme.emerald, filledWhenInactive: true))
                        .disabled(!plugin.isPaused)

                        Button {
                            plugin.debugAction(.stepOver)
                        } label: {
                            Image(systemName: "arrow.uturn.right")
                        }
                        .buttonStyle(LabActionButtonStyle(color: LabTheme.cobalt))
                        .disabled(!plugin.isPaused)

                        Button {
                            plugin.debugAction(.stepInto)
                        } label: {
                            Image(systemName: "arrow.down.to.line")
                        }
                        .buttonStyle(LabActionButtonStyle(color: LabTheme.cobalt))
                        .disabled(!plugin.isPaused)

                        Button {
                            plugin.debugAction(.stepOut)
                        } label: {
                            Image(systemName: "arrow.up.to.line")
                        }
                        .buttonStyle(LabActionButtonStyle(color: LabTheme.cobalt))
                        .disabled(!plugin.isPaused)

                        Button {
                            plugin.debugAction(.stop)
                        } label: {
                            Image(systemName: "stop.fill")
                        }
                        .buttonStyle(LabActionButtonStyle(color: LabTheme.crimson, filledWhenInactive: true))
                    }

                    Spacer()

                    Text(plugin.statusText)
                        .font(.system(size: 10.5, weight: .medium, design: .monospaced))
                        .foregroundColor(plugin.isPaused ? LabTheme.amber : (plugin.lastErrorLine != nil ? LabTheme.crimson : LabTheme.secondaryText))
                        .lineLimit(1)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(LabTheme.wellSurface)

                Divider()

                // Editor Area
                Group {
                    if plugin.editorMode == .edit {
                        TextEditor(text: $plugin.codeText)
                            .font(.system(size: 12.5, design: .monospaced))
                            .autocorrectionDisabled()
                            .textInputAutocapitalization(.never)
                            .padding(.horizontal, 6)
                            .scrollContentBackground(.hidden)
                            .background(Color.white)
                    } else {
                        BreakpointGutterView(
                            code: plugin.codeText,
                            breakpoints: plugin.breakpoints,
                            pausedLine: plugin.pausedLine,
                            errorLine: plugin.lastErrorLine,
                            onToggleBreakpoint: { plugin.toggleBreakpoint(line: $0) }
                        )
                    }
                }
                .frame(maxHeight: .infinity)

                Divider()

                // Drawer Tabs
                HStack(spacing: 6) {
                    ForEach(WorkbenchDrawerTab.allCases) { tab in
                        Button {
                            plugin.drawerTab = tab
                        } label: {
                            HStack(spacing: 4) {
                                Text(tab.rawValue)
                                if tab == .plots && !plugin.plots.isEmpty {
                                    Text("\(plugin.plots.count)")
                                        .font(.system(size: 9, weight: .bold))
                                        .padding(.horizontal, 4)
                                        .padding(.vertical, 1)
                                        .background(plugin.accent, in: Capsule())
                                        .foregroundColor(.white)
                                }
                            }
                            .font(.system(size: 11.5, weight: plugin.drawerTab == tab ? .bold : .medium))
                            .foregroundColor(plugin.drawerTab == tab ? plugin.accent : LabTheme.secondaryText)
                            .padding(.horizontal, 10)
                            .padding(.vertical, 5)
                            .background(
                                plugin.drawerTab == tab ? plugin.accent.opacity(0.12) : Color.clear,
                                in: Capsule()
                            )
                        }
                    }
                    Spacer()
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(LabTheme.cardSurface)

                Divider()

                // Drawer Content
                Group {
                    switch plugin.drawerTab {
                    case .console:
                        ConsoleDrawerView(plugin: plugin)
                    case .debug:
                        DebugDrawerView(plugin: plugin)
                    case .plots:
                        PlotsDrawerView(plots: plugin.plots)
                    case .files:
                        FilesDrawerView(plugin: plugin)
                    }
                }
                .frame(height: 230)
                .background(LabTheme.canvas)
            }
            .navigationTitle("\(plugin.currentFileName)\(plugin.isDirty ? " •" : "")")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Done") { dismiss() }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    if let url = plugin.currentFileURL, FileManager.default.fileExists(atPath: url.path) {
                        ShareLink(item: url) {
                            Image(systemName: "square.and.arrow.up")
                        }
                    }
                }
            }
            .alert("Create File", isPresented: $plugin.showNewFileAlert) {
                TextField("Filename (e.g. test.py or data.csv)", text: $plugin.newFileNameDraft)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                Button("In Scripts") {
                    plugin.createNewFile(named: plugin.newFileNameDraft, in: .scripts)
                }
                Button("In SensorLogs") {
                    plugin.createNewFile(named: plugin.newFileNameDraft, in: .data)
                }
                Button("Cancel", role: .cancel) {}
            } message: {
                Text("Use .py, .c, .r for scripts, or .csv, .json, .txt for editable data files.")
            }
            .fileImporter(
                isPresented: $plugin.showImportPicker,
                allowedContentTypes: [.sourceCode, .pythonScript, .cSource, .plainText, .commaSeparatedText, .json, .data],
                allowsMultipleSelection: false
            ) { result in
                if case .success(let urls) = result, let url = urls.first {
                    Task { @MainActor in
                        plugin.importExternalFile(from: url)
                    }
                }
            }
        }
    }
}

// MARK: - Breakpoint Gutter View

private struct BreakpointGutterView: View {
    let code: String
    let breakpoints: Set<Int>
    let pausedLine: Int?
    let errorLine: Int?
    let onToggleBreakpoint: (Int) -> Void

    var body: some View {
        let lines = code.replacingOccurrences(of: "\r\n", with: "\n")
            .split(separator: "\n", omittingEmptySubsequences: false)
            .map(String.init)
        ScrollView([.vertical, .horizontal]) {
            LazyVStack(alignment: .leading, spacing: 0) {
                ForEach(Array(lines.enumerated()), id: \.offset) { idx, text in
                    let lineNo = idx + 1
                    let hasBP = breakpoints.contains(lineNo)
                    let isPausedHere = pausedLine == lineNo
                    let isErrorHere = errorLine == lineNo

                    HStack(alignment: .top, spacing: 8) {
                        Button {
                            onToggleBreakpoint(lineNo)
                        } label: {
                            HStack(spacing: 4) {
                                Circle()
                                    .fill(hasBP ? LabTheme.crimson : Color.clear)
                                    .overlay(Circle().stroke(hasBP ? LabTheme.crimson : LabTheme.hairline, lineWidth: 1))
                                    .frame(width: 9, height: 9)
                                Text(String(format: "%3d", lineNo))
                                    .font(.system(size: 11, design: .monospaced))
                                    .foregroundColor(isPausedHere ? LabTheme.amber : LabTheme.secondaryText)
                            }
                            .frame(width: 44, alignment: .trailing)
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)

                        Text(text.isEmpty ? " " : text)
                            .font(.system(size: 12, design: .monospaced))
                            .foregroundColor(isErrorHere ? LabTheme.crimson : LabTheme.primaryText)
                            .fixedSize(horizontal: true, vertical: false)

                        Spacer(minLength: 16)
                    }
                    .padding(.vertical, 2)
                    .padding(.horizontal, 6)
                    .background(
                        isPausedHere ? LabTheme.amber.opacity(0.22)
                            : (isErrorHere ? LabTheme.crimson.opacity(0.12) : Color.clear)
                    )
                }
            }
            .padding(.vertical, 6)
        }
        .background(Color.white)
    }
}

// MARK: - Drawer Subviews

private struct ConsoleDrawerView: View {
    @ObservedObject var plugin: ScriptWorkbenchPlugin

    var body: some View {
        VStack(spacing: 0) {
            HStack {
                Text("STDOUT / STDERR")
                    .font(.system(size: 10, weight: .bold))
                    .foregroundColor(LabTheme.secondaryText)
                Spacer()
                Button("Copy") {
                    UIPasteboard.general.string = plugin.consolePlainText
                }
                .font(.system(size: 11, weight: .semibold))
                .disabled(plugin.consoleEntries.isEmpty)
                Button("Clear") {
                    plugin.clearConsole()
                }
                .font(.system(size: 11, weight: .semibold))
                .foregroundColor(LabTheme.crimson)
                .disabled(plugin.consoleEntries.isEmpty)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 6)

            ScrollView {
                if plugin.consoleEntries.isEmpty {
                    Text("Tap Run or Debug to execute \(plugin.currentFileName).")
                        .font(.system(size: 11.5, design: .monospaced))
                        .foregroundColor(LabTheme.secondaryText)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(12)
                } else {
                    LazyVStack(alignment: .leading, spacing: 2) {
                        ForEach(plugin.consoleEntries) { entry in
                            Text(entry.text.trimmingCharacters(in: .newlines))
                                .font(.system(size: 11.5, design: .monospaced))
                                .foregroundColor(entry.isError ? LabTheme.crimson : LabTheme.primaryText)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .textSelection(.enabled)
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.bottom, 10)
                }
            }
        }
    }
}

private struct DebugDrawerView: View {
    @ObservedObject var plugin: ScriptWorkbenchPlugin

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 10) {
                // Watch Expression Input
                HStack(spacing: 6) {
                    TextField("Add watch expression (e.g. mean(mags))", text: $plugin.watchInput)
                        .font(.system(size: 11.5, design: .monospaced))
                        .textFieldStyle(.roundedBorder)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                        .onSubmit { plugin.addWatchExpression() }
                    Button("Watch") { plugin.addWatchExpression() }
                        .buttonStyle(LabActionButtonStyle(color: LabTheme.navy, filledWhenInactive: true))
                }

                if !plugin.watchExpressions.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("WATCHES")
                            .font(.system(size: 9.5, weight: .bold))
                            .foregroundColor(LabTheme.secondaryText)
                        ForEach(plugin.watchExpressions, id: \.self) { expr in
                            HStack {
                                Text(expr)
                                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                                    .foregroundColor(plugin.accent)
                                Spacer()
                                Text(plugin.watchResults[expr] ?? (plugin.isPaused ? "--" : "pause to eval"))
                                    .font(.system(size: 11, design: .monospaced))
                                    .foregroundColor(LabTheme.primaryText)
                                Button {
                                    plugin.removeWatchExpression(expr)
                                } label: {
                                    Image(systemName: "xmark.circle.fill")
                                        .font(.system(size: 12))
                                        .foregroundColor(LabTheme.secondaryText)
                                }
                            }
                            .padding(.vertical, 2)
                        }
                    }
                    .padding(8)
                    .background(LabTheme.cardSurface, in: RoundedRectangle(cornerRadius: 8))
                }

                // Locals
                VStack(alignment: .leading, spacing: 4) {
                    Text(plugin.isPaused ? "LOCALS · \(plugin.pausedReason) at L\(plugin.pausedLine ?? 0)" : "LOCALS (Start Debug or hit a Breakpoint)")
                        .font(.system(size: 9.5, weight: .bold))
                        .foregroundColor(plugin.isPaused ? LabTheme.amber : LabTheme.secondaryText)

                    if plugin.variables.isEmpty {
                        Text("No active variables captured yet.")
                            .font(.system(size: 11))
                            .foregroundColor(LabTheme.secondaryText)
                    } else {
                        ForEach(plugin.variables) { v in
                            HStack(alignment: .top, spacing: 8) {
                                Text(v.name)
                                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                                    .foregroundColor(LabTheme.cobalt)
                                Text(v.typeName)
                                    .font(.system(size: 9.5, design: .monospaced))
                                    .foregroundColor(LabTheme.secondaryText)
                                Spacer()
                                Text(v.valueText)
                                    .font(.system(size: 11, design: .monospaced))
                                    .foregroundColor(LabTheme.primaryText)
                                    .lineLimit(2)
                            }
                            Divider()
                        }
                    }
                }
                .padding(8)
                .background(LabTheme.cardSurface, in: RoundedRectangle(cornerRadius: 8))

                // Call Stack
                if !plugin.callStack.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        Text("CALL STACK")
                            .font(.system(size: 9.5, weight: .bold))
                            .foregroundColor(LabTheme.secondaryText)
                        ForEach(plugin.callStack) { frame in
                            HStack {
                                Text(frame.name)
                                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                                Spacer()
                                Text("Line \(frame.line)")
                                    .font(.system(size: 10.5, design: .monospaced))
                                    .foregroundColor(LabTheme.secondaryText)
                            }
                        }
                    }
                    .padding(8)
                    .background(LabTheme.cardSurface, in: RoundedRectangle(cornerRadius: 8))
                }
            }
            .padding(10)
        }
    }
}

private struct PlotsDrawerView: View {
    let plots: [ScriptPlotSeries]

    var body: some View {
        ScrollView {
            if plots.isEmpty {
                VStack(spacing: 6) {
                    Image(systemName: "chart.xyaxis.line")
                        .font(.system(size: 26))
                        .foregroundColor(LabTheme.secondaryText)
                    Text("Call plot() / hist() / plot_series() in a script to render inline charts.")
                        .font(.system(size: 11.5))
                        .foregroundColor(LabTheme.secondaryText)
                        .multilineTextAlignment(.center)
                }
                .frame(maxWidth: .infinity)
                .padding(28)
            } else {
                VStack(spacing: 12) {
                    ForEach(plots) { series in
                        VStack(alignment: .leading, spacing: 6) {
                            HStack {
                                Text(series.title)
                                    .font(.system(size: 12, weight: .semibold))
                                    .foregroundColor(LabTheme.primaryText)
                                Spacer()
                                if let lo = series.yValues.min(), let hi = series.yValues.max() {
                                    Text(String(format: "%.3g … %.3g (%d pts)", lo, hi, series.yValues.count))
                                        .font(.system(size: 10, design: .monospaced))
                                        .foregroundColor(LabTheme.secondaryText)
                                }
                            }
                            ScriptPlotCanvas(series: series)
                                .frame(height: 135)
                        }
                        .padding(10)
                        .background(LabTheme.cardSurface, in: RoundedRectangle(cornerRadius: 10))
                        .overlay(RoundedRectangle(cornerRadius: 10).stroke(LabTheme.hairline, lineWidth: 1))
                    }
                }
                .padding(10)
            }
        }
    }
}

private struct ScriptPlotCanvas: View {
    let series: ScriptPlotSeries

    var body: some View {
        Canvas { ctx, size in
            guard !series.yValues.isEmpty else { return }
            let pad: CGFloat = 10
            let w = max(1, size.width - pad * 2)
            let h = max(1, size.height - pad * 2)

            // Subtle grid
            for frac in [0.0, 0.25, 0.5, 0.75, 1.0] {
                let y = pad + h * CGFloat(frac)
                var gp = Path()
                gp.move(to: CGPoint(x: pad, y: y))
                gp.addLine(to: CGPoint(x: pad + w, y: y))
                ctx.stroke(gp, with: .color(LabTheme.hairline.opacity(0.6)), lineWidth: 0.6)
            }

            if series.kind == .histogram {
                let maxY = max(1e-9, series.yValues.max() ?? 1)
                let count = series.yValues.count
                let barW = w / CGFloat(max(1, count))
                for (i, val) in series.yValues.enumerated() {
                    let bh = CGFloat(val / maxY) * h
                    let rect = CGRect(
                        x: pad + CGFloat(i) * barW + 2,
                        y: pad + h - bh,
                        width: max(2, barW - 4),
                        height: max(1, bh)
                    )
                    ctx.fill(Path(rect), with: .color(LabTheme.navy.opacity(0.8)))
                }
            } else {
                let ys = series.yValues
                let xs = series.xValues.count == ys.count ? series.xValues : (0..<ys.count).map(Double.init)
                let minX = xs.min() ?? 0, maxX = max(minX + 1e-9, xs.max() ?? 1)
                let minY = ys.min() ?? 0, maxY = max(minY + 1e-9, ys.max() ?? 1)
                var path = Path()
                for i in 0..<ys.count {
                    let px = pad + CGFloat((xs[i] - minX) / (maxX - minX)) * w
                    let py = pad + h - CGFloat((ys[i] - minY) / (maxY - minY)) * h
                    if i == 0 { path.move(to: CGPoint(x: px, y: py)) }
                    else { path.addLine(to: CGPoint(x: px, y: py)) }
                }
                ctx.stroke(path, with: .color(LabTheme.cobalt), lineWidth: 2.0)
            }
        }
        .background(Color.white, in: RoundedRectangle(cornerRadius: 8))
    }
}

private struct FilesDrawerView: View {
    @ObservedObject var plugin: ScriptWorkbenchPlugin

    private var activeList: [WorkspaceFileItem] {
        plugin.fileBrowserLocation == .scripts ? plugin.scriptFiles : plugin.dataFiles
    }

    var body: some View {
        VStack(spacing: 6) {
            HStack(spacing: 6) {
                Picker("Folder", selection: $plugin.fileBrowserLocation) {
                    Text("SensorLogs (\(plugin.dataFiles.count))").tag(ScriptFileLocation.data)
                    Text("Scripts (\(plugin.scriptFiles.count))").tag(ScriptFileLocation.scripts)
                }
                .pickerStyle(.segmented)

                Button {
                    plugin.showImportPicker = true
                } label: {
                    Image(systemName: "square.and.arrow.down.on.square")
                        .font(.system(size: 13))
                }
                .buttonStyle(LabActionButtonStyle(color: LabTheme.cobalt))

                Button {
                    plugin.seedSampleData()
                } label: {
                    Image(systemName: "sparkles")
                        .font(.system(size: 13))
                }
                .buttonStyle(LabActionButtonStyle(color: LabTheme.teal))
                .accessibilityLabel("Seed sample_imu.csv")
            }
            .padding(.horizontal, 10)
            .padding(.top, 8)

            ScrollView {
                LazyVStack(spacing: 5) {
                    if activeList.isEmpty {
                        Text("No files in \(plugin.fileBrowserLocation.rawValue) yet.")
                            .font(.system(size: 11.5))
                            .foregroundColor(LabTheme.secondaryText)
                            .padding(20)
                    } else {
                        ForEach(activeList) { item in
                            HStack(spacing: 8) {
                                Button {
                                    plugin.openFile(item)
                                } label: {
                                    HStack(spacing: 8) {
                                        Text(item.ext.isEmpty ? "FILE" : item.ext)
                                            .font(.system(size: 9, weight: .bold, design: .monospaced))
                                            .foregroundColor(LabTheme.cobalt)
                                            .frame(width: 40)
                                            .padding(.vertical, 3)
                                            .background(LabTheme.cobalt.opacity(0.1), in: RoundedRectangle(cornerRadius: 4))
                                        VStack(alignment: .leading, spacing: 1) {
                                            Text(item.name)
                                                .font(.system(size: 11.5, weight: .semibold, design: .monospaced))
                                                .foregroundColor(LabTheme.primaryText)
                                                .lineLimit(1)
                                            Text("\(item.byteSize) B")
                                                .font(.system(size: 9.5, design: .monospaced))
                                                .foregroundColor(LabTheme.secondaryText)
                                        }
                                        Spacer()
                                    }
                                }
                                .buttonStyle(.plain)

                                ShareLink(item: item.url) {
                                    Image(systemName: "square.and.arrow.up")
                                        .font(.system(size: 12))
                                        .foregroundColor(LabTheme.cobalt)
                                }

                                Button(role: .destructive) {
                                    plugin.deleteFile(item)
                                } label: {
                                    Image(systemName: "trash")
                                        .font(.system(size: 12))
                                        .foregroundColor(LabTheme.crimson)
                                }
                            }
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(LabTheme.cardSurface, in: RoundedRectangle(cornerRadius: 8))
                        }
                    }
                }
                .padding(.horizontal, 10)
                .padding(.bottom, 10)
            }
        }
    }
}
