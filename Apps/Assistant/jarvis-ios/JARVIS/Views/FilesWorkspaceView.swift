import SwiftUI
import UniformTypeIdentifiers

enum FileBrowserScope: String, CaseIterable {
    case workspace = "WORKSPACE"
    case sensorLogs = "SENSOR LOGS"
}

private struct WorkspaceEntry: Identifiable {
    let url: URL
    let name: String
    let isDirectory: Bool
    let sizeBytes: Int
    let modifiedDate: Date

    var id: String { url.path }
}

private struct EditableFileTarget: Identifiable {
    let id = UUID()
    let url: URL
}

struct FilesWorkspaceView: View {
    @Bindable var engine: JarvisEngine
    var onOpenInTerminal: ((String) -> Void)? = nil

    @State private var scope: FileBrowserScope = .workspace
    @State private var currentRelativePath: String = ""
    @State private var entries: [WorkspaceEntry] = []
    @State private var searchText: String = ""

    @State private var showNewFileSheet: Bool = false
    @State private var newFileName: String = ""
    @State private var newFileContent: String = ""

    @State private var showNewFolderAlert: Bool = false
    @State private var newFolderName: String = ""

    @State private var renameTarget: WorkspaceEntry? = nil
    @State private var renameText: String = ""

    @State private var editingFile: EditableFileTarget? = nil
    @State private var showImporter: Bool = false
    @State private var statusBanner: String? = nil

    private var workspaceBaseURL: URL {
        let url = engine.workspaceRoot.appendingPathComponent("workspace", isDirectory: true)
        try? FileManager.default.createDirectory(at: url, withIntermediateDirectories: true)
        return url
    }

    private var currentDirectoryURL: URL {
        switch scope {
        case .workspace:
            if currentRelativePath.isEmpty {
                return workspaceBaseURL
            }
            return workspaceBaseURL.appendingPathComponent(currentRelativePath, isDirectory: true)
        case .sensorLogs:
            return LocalLogLibraryManager.logsDirectoryURL()
        }
    }

    private var filteredEntries: [WorkspaceEntry] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return entries }
        return entries.filter { $0.name.lowercased().contains(q) }
    }

    var body: some View {
        VStack(spacing: 0) {
            scopeAndActionsBar
            breadcrumbAndSearchBar

            if let pending = engine.safetyGuard.pendingConfirmation, !pending.isExpired {
                HStack(spacing: 8) {
                    Image(systemName: "exclamationmark.shield.fill")
                        .foregroundStyle(HUDTheme.amber)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("CONFIRMATION REQUIRED [\(pending.tokenID)]")
                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                            .foregroundStyle(HUDTheme.amber)
                        Text(pending.summary)
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(.white)
                            .lineLimit(2)
                    }
                    Spacer()
                    Button("CANCEL") {
                        let res = engine.safetyGuard.cancelPending(channel: "files_ui")
                        statusBanner = res.message
                    }
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(Color.black.opacity(0.45))
                    .foregroundStyle(HUDTheme.dimText)
                    .clipShape(RoundedRectangle(cornerRadius: 6))

                    Button("CONFIRM") {
                        Task {
                            let res = await engine.safetyGuard.confirmPending(channel: "files_ui")
                            statusBanner = res.message
                            reloadEntries()
                            if scope == .sensorLogs {
                                engine.sensorSuite.logLibrary.refreshFiles()
                            }
                        }
                    }
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 5)
                    .background(HUDTheme.crimson.opacity(0.28))
                    .foregroundStyle(HUDTheme.crimson)
                    .clipShape(RoundedRectangle(cornerRadius: 6))
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 9)
                .background(HUDTheme.amber.opacity(0.14))
            }

            if let banner = statusBanner {
                HStack(spacing: 8) {
                    Image(systemName: "info.circle.fill")
                        .foregroundStyle(HUDTheme.cyan)
                    Text(banner)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(.white)
                    Spacer()
                    Button {
                        statusBanner = nil
                    } label: {
                        Image(systemName: "xmark")
                            .font(.caption2)
                            .foregroundStyle(HUDTheme.dimText)
                    }
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 8)
                .background(HUDTheme.panel)
            }

            if filteredEntries.isEmpty {
                emptyState
            } else {
                List {
                    ForEach(filteredEntries) { entry in
                        fileRow(entry)
                            .listRowBackground(HUDTheme.panel.opacity(0.75))
                            .listRowSeparatorTint(HUDTheme.cyan.opacity(0.15))
                    }
                }
                .listStyle(.plain)
                .scrollContentBackground(.hidden)
            }
        }
        .background(HUDTheme.obsidian)
        .onAppear {
            if let projFolder = engine.activeProject?.workspaceFolder,
               !projFolder.isEmpty,
               currentRelativePath.isEmpty {
                let target = workspaceBaseURL.appendingPathComponent(projFolder, isDirectory: true)
                if FileManager.default.fileExists(atPath: target.path) {
                    currentRelativePath = projFolder
                }
            }
            reloadEntries()
        }
        .onChange(of: scope) { _, _ in
            reloadEntries()
        }
        .sheet(isPresented: $showNewFileSheet) {
            newFileSheet
        }
        .sheet(item: $editingFile) { target in
            FileInspectorEditorSheet(
                fileURL: target.url,
                onSaved: { reloadEntries() },
                onRunDebug: { codeOrPath in
                    editingFile = nil
                    Task {
                        await engine.submitInput("/debug \(codeOrPath)")
                    }
                    onOpenInTerminal?("Debugged \(target.url.lastPathComponent)")
                },
                onSendToChat: { summary in
                    editingFile = nil
                    onOpenInTerminal?(summary)
                }
            )
        }
        .alert("New Folder", isPresented: $showNewFolderAlert) {
            TextField("Folder name (e.g. scripts)", text: $newFolderName)
            Button("Cancel", role: .cancel) { newFolderName = "" }
            Button("Create") { createFolder() }
        }
        .alert("Rename Item", isPresented: Binding(
            get: { renameTarget != nil },
            set: { if !$0 { renameTarget = nil } }
        )) {
            TextField("New name", text: $renameText)
            Button("Cancel", role: .cancel) { renameTarget = nil }
            Button("Rename") { performRename() }
        }
        .fileImporter(
            isPresented: $showImporter,
            allowedContentTypes: [.item],
            allowsMultipleSelection: true
        ) { result in
            importExternalFiles(result)
        }
    }

    // MARK: - Top Controls

    private var scopeAndActionsBar: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                ForEach(FileBrowserScope.allCases, id: \.self) { item in
                    Button {
                        scope = item
                        engine.triggerHaptic(.light)
                    } label: {
                        Text(item.rawValue)
                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 7)
                            .background(scope == item ? HUDTheme.cyan.opacity(0.18) : Color.black.opacity(0.3))
                            .overlay(
                                RoundedRectangle(cornerRadius: 7)
                                    .stroke(scope == item ? HUDTheme.cyan : HUDTheme.cyan.opacity(0.2), lineWidth: 1)
                            )
                            .foregroundStyle(scope == item ? HUDTheme.cyan : HUDTheme.dimText)
                            .clipShape(RoundedRectangle(cornerRadius: 7))
                    }
                }
            }

            HStack(spacing: 8) {
                if scope == .workspace {
                    actionPill(title: "NEW FILE", icon: "doc.badge.plus", color: HUDTheme.cyan) {
                        newFileName = ""
                        newFileContent = ""
                        showNewFileSheet = true
                    }
                    actionPill(title: "FOLDER", icon: "folder.badge.plus", color: HUDTheme.starkBlue) {
                        newFolderName = ""
                        showNewFolderAlert = true
                    }
                } else {
                    actionPill(title: "SNAPSHOT", icon: "camera.metering.spot", color: HUDTheme.emerald) {
                        if let url = engine.sensorSuite.sharedContext.captureInstantSnapshot(tag: "files_snap") {
                            engine.sensorSuite.logLibrary.refreshFiles()
                            reloadEntries()
                            statusBanner = "Captured \(url.lastPathComponent)"
                        }
                    }
                }

                actionPill(title: "IMPORT", icon: "square.and.arrow.down", color: HUDTheme.amber) {
                    showImporter = true
                }

                Button {
                    if scope == .sensorLogs {
                        engine.sensorSuite.logLibrary.refreshFiles()
                    }
                    reloadEntries()
                    engine.triggerHaptic(.light)
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.system(size: 13, weight: .bold))
                        .frame(width: 34, height: 30)
                        .background(Color.black.opacity(0.35))
                        .overlay(RoundedRectangle(cornerRadius: 7).stroke(HUDTheme.cyan.opacity(0.25), lineWidth: 1))
                        .foregroundStyle(HUDTheme.cyan)
                        .clipShape(RoundedRectangle(cornerRadius: 7))
                }
            }
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 10)
        .background(HUDTheme.panel.opacity(0.85))
    }

    private func actionPill(title: String, icon: String, color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: icon)
                .font(.system(size: 10, weight: .bold, design: .monospaced))
                .frame(maxWidth: .infinity)
                .frame(height: 30)
                .background(color.opacity(0.16))
                .overlay(RoundedRectangle(cornerRadius: 7).stroke(color.opacity(0.45), lineWidth: 1))
                .foregroundStyle(color)
                .clipShape(RoundedRectangle(cornerRadius: 7))
        }
    }

    private var breadcrumbAndSearchBar: some View {
        VStack(spacing: 6) {
            HStack(spacing: 6) {
                if scope == .workspace && !currentRelativePath.isEmpty {
                    Button {
                        navigateUp()
                    } label: {
                        Label("UP", systemImage: "chevron.left")
                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(HUDTheme.cyan.opacity(0.15))
                            .foregroundStyle(HUDTheme.cyan)
                            .clipShape(Capsule())
                    }
                }

                Text(scope == .workspace ? "Files/JARVIS/workspace/\(currentRelativePath)" : "Files/Logs (\(entries.count))")
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(HUDTheme.dimText)
                    .lineLimit(1)
                    .truncationMode(.head)

                Spacer()

                if scope == .workspace,
                   let proj = engine.activeProject,
                   !proj.workspaceFolder.isEmpty,
                   currentRelativePath != proj.workspaceFolder {
                    Button {
                        let target = workspaceBaseURL.appendingPathComponent(proj.workspaceFolder, isDirectory: true)
                        try? FileManager.default.createDirectory(at: target, withIntermediateDirectories: true)
                        currentRelativePath = proj.workspaceFolder
                        reloadEntries()
                    } label: {
                        Text("PROJECT DIR")
                            .font(.system(size: 9, weight: .bold, design: .monospaced))
                            .padding(.horizontal, 7)
                            .padding(.vertical, 3)
                            .background(HUDTheme.emerald.opacity(0.18))
                            .foregroundStyle(HUDTheme.emerald)
                            .clipShape(Capsule())
                    }
                }
            }

            HStack(spacing: 6) {
                Image(systemName: "magnifyingglass")
                    .font(.caption)
                    .foregroundStyle(HUDTheme.dimText)
                TextField("Filter files or extensions...", text: $searchText)
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundStyle(.white)
                if !searchText.isEmpty {
                    Button {
                        searchText = ""
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.caption)
                            .foregroundStyle(HUDTheme.dimText)
                    }
                }
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(Color.black.opacity(0.45))
            .overlay(RoundedRectangle(cornerRadius: 8).stroke(HUDTheme.cyan.opacity(0.22), lineWidth: 1))
            .clipShape(RoundedRectangle(cornerRadius: 8))
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 8)
        .background(Color.black.opacity(0.25))
    }

    private func fileRow(_ entry: WorkspaceEntry) -> some View {
        Button {
            if entry.isDirectory {
                currentRelativePath = currentRelativePath.isEmpty ? entry.name : "\(currentRelativePath)/\(entry.name)"
                reloadEntries()
            } else {
                editingFile = EditableFileTarget(url: entry.url)
            }
        } label: {
            HStack(spacing: 12) {
                Image(systemName: iconFor(entry))
                    .font(.system(size: 18))
                    .foregroundStyle(colorFor(entry))
                    .frame(width: 30)

                VStack(alignment: .leading, spacing: 3) {
                    Text(entry.name)
                        .font(.system(size: 13, weight: .semibold, design: .monospaced))
                        .foregroundStyle(.white)
                        .lineLimit(1)

                    HStack(spacing: 8) {
                        Text(entry.isDirectory ? "FOLDER" : formatBytes(entry.sizeBytes))
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundStyle(HUDTheme.cyan.opacity(0.85))
                        Text("•")
                            .foregroundStyle(HUDTheme.dimText)
                        Text(entry.modifiedDate, style: .relative)
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundStyle(HUDTheme.dimText)
                    }
                }

                Spacer()

                if !entry.isDirectory {
                    ShareLink(item: entry.url) {
                        Image(systemName: "square.and.arrow.up")
                            .font(.system(size: 13))
                            .foregroundStyle(HUDTheme.cyan)
                            .padding(6)
                    }
                    .buttonStyle(.plain)
                }

                Image(systemName: "chevron.right")
                    .font(.caption2)
                    .foregroundStyle(HUDTheme.dimText)
            }
            .padding(.vertical, 4)
        }
        .contextMenu {
            if !entry.isDirectory {
                Button {
                    editingFile = EditableFileTarget(url: entry.url)
                } label: {
                    Label("Inspect / Edit", systemImage: "doc.text.magnifyingglass")
                }

                Button {
                    let rel = relativePath(for: entry.url)
                    Task { await engine.submitInput("/debug \(rel)") }
                    onOpenInTerminal?("/debug \(rel)")
                } label: {
                    Label("Run /debug Check", systemImage: "ladybug")
                }

                ShareLink(item: entry.url) {
                    Label("Share / Export", systemImage: "square.and.arrow.up")
                }
            }

            Button {
                renameTarget = entry
                renameText = entry.name
            } label: {
                Label("Rename", systemImage: "pencil")
            }

            Button(role: .destructive) {
                deleteEntry(entry)
            } label: {
                Label("Delete", systemImage: "trash")
            }
        }
    }

    private var emptyState: some View {
        VStack(spacing: 12) {
            Spacer()
            Image(systemName: scope == .workspace ? "folder" : "waveform.path.ecg")
                .font(.system(size: 36))
                .foregroundStyle(HUDTheme.cyan.opacity(0.6))
            Text(scope == .workspace ? "Workspace Folder Empty" : "No Sensor Logs Recorded Yet")
                .font(.system(size: 14, weight: .bold, design: .monospaced))
                .foregroundStyle(.white)
            Text(scope == .workspace
                 ? "Create scripts, notes, or import files from the iPhone Files app under On My iPhone ▸ J.A.R.V.I.S."
                 : "Capture a Snapshot here or record 10 Hz IMU/Audio/3D LiDAR logs in the SENSORS tab.")
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(HUDTheme.dimText)
                .multilineTextAlignment(.center)
                .padding(.horizontal, 28)
            Spacer()
        }
        .frame(maxWidth: .infinity)
    }

    private var newFileSheet: some View {
        NavigationStack {
            VStack(spacing: 12) {
                TextField("Filename (e.g. notes.md, script.py, config.json)", text: $newFileName)
                    .font(.system(size: 13, design: .monospaced))
                    .padding(10)
                    .background(Color.black.opacity(0.45))
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(HUDTheme.cyan.opacity(0.35), lineWidth: 1))
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)

                TextEditor(text: $newFileContent)
                    .font(.system(size: 12, design: .monospaced))
                    .scrollContentBackground(.hidden)
                    .padding(8)
                    .background(Color.black.opacity(0.45))
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(HUDTheme.cyan.opacity(0.25), lineWidth: 1))
                    .clipShape(RoundedRectangle(cornerRadius: 8))
            }
            .padding()
            .background(HUDTheme.obsidian.ignoresSafeArea())
            .navigationTitle("New Workspace File")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { showNewFileSheet = false }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { createNewFile() }
                        .disabled(newFileName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }

    // MARK: - File Operations

    private func reloadEntries() {
        let dir = currentDirectoryURL
        try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        let keys: [URLResourceKey] = [.isDirectoryKey, .fileSizeKey, .contentModificationDateKey]
        guard let urls = try? FileManager.default.contentsOfDirectory(at: dir, includingPropertiesForKeys: keys, options: [.skipsHiddenFiles]) else {
            entries = []
            return
        }
        entries = urls.map { url in
            let vals = try? url.resourceValues(forKeys: Set(keys))
            return WorkspaceEntry(
                url: url,
                name: url.lastPathComponent,
                isDirectory: vals?.isDirectory ?? false,
                sizeBytes: vals?.fileSize ?? 0,
                modifiedDate: vals?.contentModificationDate ?? Date()
            )
        }.sorted { lhs, rhs in
            if lhs.isDirectory != rhs.isDirectory { return lhs.isDirectory }
            return lhs.modifiedDate > rhs.modifiedDate
        }
    }

    private func navigateUp() {
        guard !currentRelativePath.isEmpty else { return }
        var comps = currentRelativePath.split(separator: "/").map(String.init)
        comps.removeLast()
        currentRelativePath = comps.joined(separator: "/")
        reloadEntries()
    }

    private func createNewFile() {
        let safe = newFileName.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "/", with: "_")
        guard !safe.isEmpty else { return }
        let target = currentDirectoryURL.appendingPathComponent(safe)
        do {
            try newFileContent.write(to: target, atomically: true, encoding: .utf8)
            showNewFileSheet = false
            reloadEntries()
            statusBanner = "Saved \(safe)"
        } catch {
            statusBanner = "Error: \(error.localizedDescription)"
        }
    }

    private func createFolder() {
        let safe = newFolderName.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "/", with: "_")
        guard !safe.isEmpty else { return }
        let target = currentDirectoryURL.appendingPathComponent(safe, isDirectory: true)
        try? FileManager.default.createDirectory(at: target, withIntermediateDirectories: true)
        newFolderName = ""
        reloadEntries()
    }

    private func performRename() {
        guard let target = renameTarget else { return }
        let safe = renameText.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "/", with: "_")
        guard !safe.isEmpty else { return }
        let dst = target.url.deletingLastPathComponent().appendingPathComponent(safe)
        do {
            try FileManager.default.moveItem(at: target.url, to: dst)
            renameTarget = nil
            reloadEntries()
        } catch {
            statusBanner = "Rename error: \(error.localizedDescription)"
        }
    }

    private func deleteEntry(_ entry: WorkspaceEntry) {
        let targetURL = entry.url
        let entryName = entry.name
        let kindLabel = entry.isDirectory ? "folder" : "file"
        let currentScope = scope
        let suite = engine.sensorSuite
        let pending = engine.safetyGuard.requestConfirmation(
            actionType: "delete_file",
            summary: "Delete \(kindLabel) \"\(entryName)\" from \(currentScope.rawValue)",
            toolName: "files_delete",
            args: targetURL.lastPathComponent
        ) { @MainActor in
            do {
                try FileManager.default.removeItem(at: targetURL)
                if currentScope == .sensorLogs {
                    suite.logLibrary.refreshFiles()
                }
                return "Deleted \(kindLabel) \"\(entryName)\"."
            } catch {
                return "Delete failed for \"\(entryName)\": \(error.localizedDescription)"
            }
        }
        statusBanner = "Confirm deletion of \"\(entryName)\" [\(pending.tokenID)] above or in OPS/Terminal."
        engine.triggerHaptic(.medium)
    }

    private func importExternalFiles(_ result: Result<[URL], Error>) {
        guard case .success(let urls) = result else { return }
        var count = 0
        for src in urls {
            let accessed = src.startAccessingSecurityScopedResource()
            defer { if accessed { src.stopAccessingSecurityScopedResource() } }
            let dst = currentDirectoryURL.appendingPathComponent(src.lastPathComponent)
            try? FileManager.default.removeItem(at: dst)
            if (try? FileManager.default.copyItem(at: src, to: dst)) != nil {
                count += 1
            }
        }
        reloadEntries()
        statusBanner = "Imported \(count) file(s) into \(scope.rawValue)"
    }

    private func relativePath(for url: URL) -> String {
        let base = workspaceBaseURL.standardizedFileURL.path
        let full = url.standardizedFileURL.path
        if full.hasPrefix(base + "/") {
            return String(full.dropFirst(base.count + 1))
        }
        return url.lastPathComponent
    }

    private func iconFor(_ entry: WorkspaceEntry) -> String {
        if entry.isDirectory { return "folder.fill" }
        switch entry.url.pathExtension.lowercased() {
        case "swift", "py", "js", "ts", "c", "cpp", "h": return "chevron.left.forwardslash.chevron.right"
        case "json": return "curlybraces"
        case "csv": return "tablecells"
        case "md", "txt": return "doc.text"
        case "ply", "xyz", "asc", "pts", "obj", "stl", "usdz": return "cube.transparent"
        case "gpx": return "map"
        default: return "doc"
        }
    }

    private func colorFor(_ entry: WorkspaceEntry) -> Color {
        if entry.isDirectory { return HUDTheme.amber }
        switch entry.url.pathExtension.lowercased() {
        case "swift", "py", "js", "ts": return HUDTheme.cyan
        case "json", "csv": return HUDTheme.emerald
        case "ply", "xyz", "asc", "pts", "obj", "stl", "usdz": return HUDTheme.starkBlue
        default: return .white.opacity(0.85)
        }
    }

    private func formatBytes(_ bytes: Int) -> String {
        if bytes < 1024 { return "\(bytes) B" }
        if bytes < 1024 * 1024 { return String(format: "%.1f KB", Double(bytes) / 1024.0) }
        return String(format: "%.2f MB", Double(bytes) / (1024.0 * 1024.0))
    }
}

// MARK: - Inline File Inspector & Code Editor Sheet

private struct FileInspectorEditorSheet: View {
    let fileURL: URL
    var onSaved: () -> Void
    var onRunDebug: (String) -> Void
    var onSendToChat: (String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var textContent: String = ""
    @State private var isEditableText: Bool = true
    @State private var byteCount: Int = 0
    @State private var saveStatus: String? = nil

    var body: some View {
        NavigationStack {
            VStack(spacing: 10) {
                HStack(spacing: 8) {
                    Text(fileURL.pathExtension.isEmpty ? "FILE" : fileURL.pathExtension.uppercased())
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(HUDTheme.cyan.opacity(0.18))
                        .foregroundStyle(HUDTheme.cyan)
                        .clipShape(Capsule())
                    Text("\(byteCount) bytes")
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(HUDTheme.dimText)
                    Spacer()
                    if let status = saveStatus {
                        Text(status)
                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                            .foregroundStyle(HUDTheme.emerald)
                    }
                }
                .padding(.horizontal)

                if isEditableText {
                    TextEditor(text: $textContent)
                        .font(.system(size: 12, design: .monospaced))
                        .scrollContentBackground(.hidden)
                        .padding(10)
                        .background(Color.black.opacity(0.5))
                        .overlay(RoundedRectangle(cornerRadius: 10).stroke(HUDTheme.cyan.opacity(0.25), lineWidth: 1))
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                        .padding(.horizontal)
                } else {
                    VStack(spacing: 12) {
                        Spacer()
                        Image(systemName: "doc.zipper")
                            .font(.system(size: 40))
                            .foregroundStyle(HUDTheme.cyan)
                        Text("Binary / 3D Asset (\(byteCount) bytes)")
                            .font(.system(size: 14, weight: .bold, design: .monospaced))
                            .foregroundStyle(.white)
                        ShareLink(item: fileURL) {
                            Label("Export / Open in Quick Look", systemImage: "square.and.arrow.up")
                                .font(.system(size: 12, weight: .bold, design: .monospaced))
                                .padding(.horizontal, 16)
                                .padding(.vertical, 10)
                                .background(HUDTheme.cyan.opacity(0.2))
                                .foregroundStyle(HUDTheme.cyan)
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                        }
                        Spacer()
                    }
                }

                if isEditableText {
                    HStack(spacing: 10) {
                        Button {
                            onRunDebug(fileURL.lastPathComponent)
                        } label: {
                            Label("DEBUG", systemImage: "ladybug")
                                .font(.system(size: 11, weight: .bold, design: .monospaced))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 9)
                                .background(HUDTheme.amber.opacity(0.18))
                                .foregroundStyle(HUDTheme.amber)
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                        }

                        Button {
                            let excerpt = String(textContent.prefix(1500))
                            onSendToChat("Review this file (`\(fileURL.lastPathComponent)`):\n```\n\(excerpt)\n```")
                        } label: {
                            Label("SEND TO CHAT", systemImage: "paperplane.fill")
                                .font(.system(size: 11, weight: .bold, design: .monospaced))
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 9)
                                .background(HUDTheme.starkBlue.opacity(0.25))
                                .foregroundStyle(HUDTheme.cyan)
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                        }

                        ShareLink(item: fileURL) {
                            Image(systemName: "square.and.arrow.up")
                                .font(.system(size: 14, weight: .bold))
                                .frame(width: 42, height: 36)
                                .background(HUDTheme.cyan.opacity(0.18))
                                .foregroundStyle(HUDTheme.cyan)
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                        }
                    }
                    .padding(.horizontal)
                }
            }
            .padding(.vertical, 10)
            .background(HUDTheme.obsidian.ignoresSafeArea())
            .navigationTitle(fileURL.lastPathComponent)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Close") { dismiss() }
                }
                if isEditableText {
                    ToolbarItem(placement: .confirmationAction) {
                        Button("Save") {
                            do {
                                try textContent.write(to: fileURL, atomically: true, encoding: .utf8)
                                byteCount = textContent.utf8.count
                                saveStatus = "SAVED"
                                onSaved()
                            } catch {
                                saveStatus = "ERR"
                            }
                        }
                    }
                }
            }
            .onAppear {
                if let data = try? Data(contentsOf: fileURL) {
                    byteCount = data.count
                    if let str = String(data: data, encoding: .utf8) {
                        textContent = str
                        isEditableText = true
                    } else {
                        isEditableText = false
                    }
                }
            }
        }
    }
}
