import SwiftUI

struct ProjectsChatsView: View {
    @Bindable var engine: JarvisEngine
    var onOpenTerminal: () -> Void
    var onOpenFiles: () -> Void

    @State private var selectedFilterProjectID: UUID? = nil
    @State private var searchText: String = ""

    @State private var showProjectEditor: Bool = false
    @State private var editingProject: JarvisProject? = nil

    @State private var renameThreadTarget: ChatThread? = nil
    @State private var renameThreadText: String = ""

    private var sortedProjects: [JarvisProject] {
        engine.memoryStore.projects.sorted { lhs, rhs in
            if lhs.isPinned != rhs.isPinned { return lhs.isPinned }
            return lhs.updatedAt > rhs.updatedAt
        }
    }

    private var filteredThreads: [ChatThread] {
        let q = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return engine.memoryStore.threads
            .filter { thread in
                if let pid = selectedFilterProjectID, thread.projectID != pid {
                    return false
                }
                if !q.isEmpty {
                    let titleHit = thread.title.lowercased().contains(q)
                    let msgHit = thread.messages.contains { $0.content.lowercased().contains(q) }
                    return titleHit || msgHit
                }
                return true
            }
            .sorted { lhs, rhs in
                if lhs.isPinned != rhs.isPinned { return lhs.isPinned }
                return lhs.updatedAt > rhs.updatedAt
            }
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 16) {
                topActionBar
                searchBar
                projectsSection
                threadsSection
            }
            .padding(14)
        }
        .background(HUDTheme.obsidian)
        .sheet(isPresented: $showProjectEditor) {
            ProjectEditorSheet(
                existingProject: editingProject,
                onSave: { name, summary, instructions, folder, iconName in
                    if var existing = editingProject {
                        existing.name = name
                        existing.summary = summary
                        existing.customInstructions = instructions
                        existing.workspaceFolder = folder
                        existing.iconName = iconName
                        engine.memoryStore.updateProject(existing)
                        if engine.activeProjectID == existing.id {
                            engine.selectProject(existing.id)
                        }
                    } else {
                        let created = engine.memoryStore.createProject(
                            name: name,
                            summary: summary,
                            customInstructions: instructions,
                            workspaceFolder: folder,
                            iconName: iconName
                        )
                        engine.selectProject(created.id)
                        selectedFilterProjectID = created.id
                    }
                    showProjectEditor = false
                }
            )
        }
        .alert("Rename Chat Thread", isPresented: Binding(
            get: { renameThreadTarget != nil },
            set: { if !$0 { renameThreadTarget = nil } }
        )) {
            TextField("Thread title", text: $renameThreadText)
            Button("Cancel", role: .cancel) { renameThreadTarget = nil }
            Button("Save") {
                if let t = renameThreadTarget {
                    engine.memoryStore.renameThread(id: t.id, title: renameThreadText)
                }
                renameThreadTarget = nil
            }
        }
    }

    // MARK: - Top Controls

    private var topActionBar: some View {
        HStack(spacing: 10) {
            Button {
                editingProject = nil
                showProjectEditor = true
            } label: {
                Label("NEW PROJECT", systemImage: "folder.badge.plus")
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(HUDTheme.starkBlue.opacity(0.24))
                    .overlay(RoundedRectangle(cornerRadius: 9).stroke(HUDTheme.starkBlue.opacity(0.6), lineWidth: 1))
                    .foregroundStyle(HUDTheme.cyan)
                    .clipShape(RoundedRectangle(cornerRadius: 9))
            }

            Button {
                _ = engine.startNewChat(in: selectedFilterProjectID ?? engine.activeProjectID)
                onOpenTerminal()
            } label: {
                Label("NEW CHAT", systemImage: "plus.bubble.fill")
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 10)
                    .background(HUDTheme.cyan.opacity(0.2))
                    .overlay(RoundedRectangle(cornerRadius: 9).stroke(HUDTheme.cyan.opacity(0.6), lineWidth: 1))
                    .foregroundStyle(HUDTheme.cyan)
                    .clipShape(RoundedRectangle(cornerRadius: 9))
            }
        }
    }

    private var searchBar: some View {
        HStack(spacing: 8) {
            Image(systemName: "magnifyingglass")
                .font(.caption)
                .foregroundStyle(HUDTheme.dimText)
            TextField("Search projects or conversation transcripts...", text: $searchText)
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
        .padding(.vertical, 8)
        .background(Color.black.opacity(0.45))
        .overlay(RoundedRectangle(cornerRadius: 8).stroke(HUDTheme.cyan.opacity(0.25), lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 8))
    }

    // MARK: - Projects Section

    private var projectsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("PROJECTS (\(sortedProjects.count))", systemImage: "square.stack.3d.up.fill")
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .foregroundStyle(HUDTheme.cyan)
                Spacer()
                if selectedFilterProjectID != nil {
                    Button("SHOW ALL") {
                        selectedFilterProjectID = nil
                    }
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .foregroundStyle(HUDTheme.amber)
                }
            }

            if sortedProjects.isEmpty {
                VStack(alignment: .leading, spacing: 6) {
                    Text("No projects configured yet.")
                        .font(.system(size: 12, weight: .semibold, design: .monospaced))
                        .foregroundStyle(.white)
                    Text("Create a project to group chats, link a workspace folder, and give J.A.R.V.I.S. project-specific directives.")
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(HUDTheme.dimText)
                }
                .padding(12)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(HUDTheme.panel)
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(HUDTheme.cyan.opacity(0.2), lineWidth: 1))
                .clipShape(RoundedRectangle(cornerRadius: 10))
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(sortedProjects) { project in
                            projectCard(project)
                        }
                    }
                }
            }
        }
    }

    private func projectCard(_ project: JarvisProject) -> some View {
        let isFiltered = selectedFilterProjectID == project.id
        let isActive = engine.activeProjectID == project.id
        let threadCount = engine.memoryStore.threads.filter { $0.projectID == project.id }.count

        return VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 6) {
                Image(systemName: project.iconName)
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(HUDTheme.cyan)
                Spacer()
                if project.isPinned {
                    Image(systemName: "pin.fill")
                        .font(.caption2)
                        .foregroundStyle(HUDTheme.amber)
                }
                if isActive {
                    Text("ACTIVE")
                        .font(.system(size: 8, weight: .black, design: .monospaced))
                        .padding(.horizontal, 5)
                        .padding(.vertical, 2)
                        .background(HUDTheme.emerald.opacity(0.22))
                        .foregroundStyle(HUDTheme.emerald)
                        .clipShape(Capsule())
                }
                Menu {
                    Button {
                        _ = engine.startNewChat(in: project.id)
                        onOpenTerminal()
                    } label: {
                        Label("New Chat in Project", systemImage: "plus.bubble")
                    }
                    Button {
                        engine.selectProject(project.id)
                        onOpenFiles()
                    } label: {
                        Label("Open Project Files", systemImage: "folder")
                    }
                    Button {
                        editingProject = project
                        showProjectEditor = true
                    } label: {
                        Label("Edit Project", systemImage: "pencil")
                    }
                    Button {
                        engine.memoryStore.toggleProjectPin(id: project.id)
                    } label: {
                        Label(project.isPinned ? "Unpin" : "Pin", systemImage: "pin")
                    }
                    Divider()
                    Button(role: .destructive) {
                        if selectedFilterProjectID == project.id { selectedFilterProjectID = nil }
                        if engine.activeProjectID == project.id { engine.selectProject(nil) }
                        engine.memoryStore.deleteProject(id: project.id, deleteThreads: false)
                    } label: {
                        Label("Delete Project", systemImage: "trash")
                    }
                } label: {
                    Image(systemName: "ellipsis.circle")
                        .font(.caption)
                        .foregroundStyle(HUDTheme.dimText)
                }
            }

            Text(project.name)
                .font(.system(size: 13, weight: .bold, design: .monospaced))
                .foregroundStyle(.white)
                .lineLimit(1)

            Text(project.summary.isEmpty ? "No description" : project.summary)
                .font(.system(size: 10, design: .monospaced))
                .foregroundStyle(HUDTheme.dimText)
                .lineLimit(2)

            HStack {
                Text("\(threadCount) chat(s)")
                    .font(.system(size: 9, weight: .semibold, design: .monospaced))
                    .foregroundStyle(HUDTheme.cyan)
                Spacer()
                if !project.workspaceFolder.isEmpty {
                    Text("/\(project.workspaceFolder)")
                        .font(.system(size: 9, design: .monospaced))
                        .foregroundStyle(HUDTheme.amber)
                        .lineLimit(1)
                }
            }
        }
        .padding(12)
        .frame(width: 205, alignment: .leading)
        .background(isFiltered ? HUDTheme.cyan.opacity(0.14) : HUDTheme.panel)
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(isFiltered ? HUDTheme.cyan : HUDTheme.cyan.opacity(0.25), lineWidth: isFiltered ? 1.5 : 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .onTapGesture {
            if selectedFilterProjectID == project.id {
                selectedFilterProjectID = nil
            } else {
                selectedFilterProjectID = project.id
                engine.selectProject(project.id)
            }
            engine.triggerHaptic(.light)
        }
    }

    // MARK: - Chat Threads Section

    private var threadsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Label("CHATS (\(filteredThreads.count))", systemImage: "bubble.left.and.bubble.right.fill")
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .foregroundStyle(HUDTheme.cyan)
                Spacer()
                if let pid = selectedFilterProjectID,
                   let p = engine.memoryStore.projects.first(where: { $0.id == pid }) {
                    Text(p.name.uppercased())
                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(HUDTheme.cyan.opacity(0.15))
                        .foregroundStyle(HUDTheme.cyan)
                        .clipShape(Capsule())
                }
            }

            if filteredThreads.isEmpty {
                Text("No matching conversations. Tap NEW CHAT above to begin a thread.")
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(HUDTheme.dimText)
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(HUDTheme.panel)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
            } else {
                ForEach(filteredThreads) { thread in
                    threadRow(thread)
                }
            }
        }
    }

    private func threadRow(_ thread: ChatThread) -> some View {
        let isCurrent = engine.activeThreadID == thread.id
        let projectName = thread.projectID.flatMap { pid in
            engine.memoryStore.projects.first(where: { $0.id == pid })?.name
        }
        let preview = thread.messages.last?.content
            .replacingOccurrences(of: "\n", with: " ") ?? "Empty session"

        return HStack(spacing: 10) {
            VStack(alignment: .leading, spacing: 5) {
                HStack(spacing: 6) {
                    if thread.isPinned {
                        Image(systemName: "pin.fill")
                            .font(.caption2)
                            .foregroundStyle(HUDTheme.amber)
                    }
                    Text(thread.title)
                        .font(.system(size: 13, weight: .bold, design: .monospaced))
                        .foregroundStyle(.white)
                        .lineLimit(1)

                    Spacer()

                    if isCurrent {
                        Text("OPEN")
                            .font(.system(size: 8, weight: .black, design: .monospaced))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(HUDTheme.emerald.opacity(0.22))
                            .foregroundStyle(HUDTheme.emerald)
                            .clipShape(Capsule())
                    }
                }

                Text(preview)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(HUDTheme.dimText)
                    .lineLimit(2)

                HStack(spacing: 8) {
                    if let projectName {
                        Text(projectName)
                            .font(.system(size: 9, weight: .bold, design: .monospaced))
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(HUDTheme.starkBlue.opacity(0.22))
                            .foregroundStyle(HUDTheme.cyan)
                            .clipShape(Capsule())
                    }
                    Text("\(thread.messages.count) msgs")
                        .font(.system(size: 9, design: .monospaced))
                        .foregroundStyle(HUDTheme.dimText)
                    Text("•")
                        .foregroundStyle(HUDTheme.dimText)
                    Text(thread.updatedAt, style: .relative)
                        .font(.system(size: 9, design: .monospaced))
                        .foregroundStyle(HUDTheme.dimText)
                }
            }

            Menu {
                Button {
                    engine.selectThread(thread.id)
                    onOpenTerminal()
                } label: {
                    Label("Open in Terminal", systemImage: "terminal")
                }
                Button {
                    renameThreadTarget = thread
                    renameThreadText = thread.title
                } label: {
                    Label("Rename", systemImage: "pencil")
                }
                Button {
                    engine.memoryStore.toggleThreadPin(id: thread.id)
                } label: {
                    Label(thread.isPinned ? "Unpin" : "Pin", systemImage: "pin")
                }
                Menu("Move to Project") {
                    Button("Unassigned (General)") {
                        engine.memoryStore.moveThread(id: thread.id, toProject: nil)
                    }
                    ForEach(sortedProjects) { proj in
                        Button(proj.name) {
                            engine.memoryStore.moveThread(id: thread.id, toProject: proj.id)
                        }
                    }
                }
                ShareLink(item: exportTranscript(thread)) {
                    Label("Share Markdown Transcript", systemImage: "square.and.arrow.up")
                }
                if engine.memoryStore.threads.count > 1 {
                    Divider()
                    Button(role: .destructive) {
                        let deletingCurrent = engine.activeThreadID == thread.id
                        engine.memoryStore.deleteThread(id: thread.id)
                        if deletingCurrent, let fallback = engine.memoryStore.threads.first {
                            engine.selectThread(fallback.id)
                        }
                    } label: {
                        Label("Delete Chat", systemImage: "trash")
                    }
                }
            } label: {
                Image(systemName: "ellipsis")
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(HUDTheme.dimText)
                    .frame(width: 30, height: 34)
            }
        }
        .padding(12)
        .background(isCurrent ? HUDTheme.cyan.opacity(0.1) : HUDTheme.panel)
        .overlay(
            RoundedRectangle(cornerRadius: 12)
                .stroke(isCurrent ? HUDTheme.cyan.opacity(0.65) : HUDTheme.cyan.opacity(0.22), lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 12))
        .contentShape(Rectangle())
        .onTapGesture {
            engine.selectThread(thread.id)
            onOpenTerminal()
        }
    }

    private func exportTranscript(_ thread: ChatThread) -> String {
        var lines = ["# \(thread.title)", ""]
        for msg in thread.messages {
            lines.append("**[\(msg.role.rawValue.uppercased())]** (\(msg.timestamp.formatted()))")
            lines.append(msg.content)
            lines.append("")
        }
        return lines.joined(separator: "\n")
    }
}

// MARK: - Project Create / Edit Sheet

private struct ProjectEditorSheet: View {
    let existingProject: JarvisProject?
    var onSave: (String, String, String, String, String) -> Void

    @Environment(\.dismiss) private var dismiss
    @State private var name: String = ""
    @State private var summary: String = ""
    @State private var instructions: String = ""
    @State private var folder: String = ""
    @State private var iconName: String = "folder.badge.gearshape"

    private let iconOptions = [
        "folder.badge.gearshape",
        "cpu",
        "antenna.radiowaves.left.and.right",
        "wrench.and.screwdriver",
        "waveform.path.ecg",
        "terminal",
        "camera.aperture",
        "shield.checkered"
    ]

    var body: some View {
        NavigationStack {
            Form {
                Section("PROJECT IDENTITY") {
                    TextField("Project Name (e.g. Mark II Telemetry)", text: $name)
                        .font(.system(size: 14, design: .monospaced))
                    TextField("Short Summary", text: $summary)
                        .font(.system(size: 13, design: .monospaced))
                    TextField("Workspace Subfolder (e.g. projects/mark2)", text: $folder)
                        .font(.system(size: 12, design: .monospaced))
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                }

                Section("ICON") {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 12) {
                            ForEach(iconOptions, id: \.self) { icon in
                                Button {
                                    iconName = icon
                                } label: {
                                    Image(systemName: icon)
                                        .font(.title3)
                                        .frame(width: 40, height: 40)
                                        .background(iconName == icon ? HUDTheme.cyan.opacity(0.25) : Color.black.opacity(0.3))
                                        .foregroundStyle(iconName == icon ? HUDTheme.cyan : HUDTheme.dimText)
                                        .clipShape(RoundedRectangle(cornerRadius: 8))
                                }
                            }
                        }
                        .padding(.vertical, 4)
                    }
                }

                Section("PROJECT DIRECTIVES (INJECTED INTO J.A.R.V.I.S.)") {
                    TextEditor(text: $instructions)
                        .font(.system(size: 12, design: .monospaced))
                        .frame(minHeight: 110)
                }
            }
            .scrollContentBackground(.hidden)
            .background(HUDTheme.obsidian.ignoresSafeArea())
            .navigationTitle(existingProject == nil ? "New Project" : "Edit Project")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") {
                        onSave(name, summary, instructions, folder, iconName)
                    }
                    .disabled(name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
            .onAppear {
                if let p = existingProject {
                    name = p.name
                    summary = p.summary
                    instructions = p.customInstructions
                    folder = p.workspaceFolder
                    iconName = p.iconName
                }
            }
        }
    }
}
