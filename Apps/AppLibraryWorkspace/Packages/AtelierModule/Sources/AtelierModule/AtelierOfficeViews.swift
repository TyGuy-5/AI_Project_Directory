import SwiftUI

// MARK: - 1. Atelier Docs

struct AtelierDocsView: View {
    @EnvironmentObject var store: AtelierStore
    @State private var selectedDocId: UUID?

    var body: some View {
        List {
            ForEach($store.docs) { $doc in
                NavigationLink {
                    DocEditorView(doc: $doc)
                } label: {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(doc.title.isEmpty ? "Untitled Document" : doc.title)
                            .font(.headline)
                        Text("\(wordCount(doc.body)) words • \(doc.updatedAt.formatted(date: .abbreviated, time: .shortened))")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 4)
                }
            }
            .onDelete { offsets in
                store.docs.remove(atOffsets: offsets)
            }
        }
        .navigationTitle("Atelier Docs")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Menu {
                    Button("Blank Document") {
                        store.docs.insert(AtelierDoc(title: "Untitled Document", body: ""), at: 0)
                    }
                    Button("Meeting Notes Template") {
                        store.docs.insert(AtelierDoc(
                            title: "Meeting Notes",
                            body: "# Meeting Notes\nDate: \(Date().formatted(date: .abbreviated, time: .omitted))\n\n## Agenda\n- \n\n## Action Items\n- "
                        ), at: 0)
                    }
                    Button("Project Proposal Template") {
                        store.docs.insert(AtelierDoc(
                            title: "Project Proposal",
                            body: "# Project Proposal\n\n## Summary\n\n## Goals\n1. \n2. \n\n## Timeline\n"
                        ), at: 0)
                    }
                } label: {
                    Label("New", systemImage: "plus")
                }
            }
        }
    }

    private func wordCount(_ text: String) -> Int {
        text.split { $0.isWhitespace || $0.isNewline }.count
    }
}

private struct DocEditorView: View {
    @Binding var doc: AtelierDoc

    private var words: Int {
        doc.body.split { $0.isWhitespace || $0.isNewline }.count
    }

    var body: some View {
        VStack(spacing: 0) {
            TextField("Document Title", text: $doc.title)
                .font(.title2.bold())
                .padding()
                .background(Color(.secondarySystemBackground))

            TextEditor(text: $doc.body)
                .font(.body)
                .padding(.horizontal, 12)
                .padding(.top, 8)

            HStack {
                Text("\(words) words • \(doc.body.count) chars • ~\(max(1, words / 200)) min read")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
                Spacer()
                ShareLink(item: "# \(doc.title)\n\n\(doc.body)") {
                    Label("Export", systemImage: "square.and.arrow.up")
                        .font(.caption.weight(.semibold))
                }
            }
            .padding(.horizontal)
            .padding(.vertical, 10)
            .background(Color(.secondarySystemBackground))
        }
        .navigationBarTitleDisplayMode(.inline)
        .onChange(of: doc.body) { _, _ in doc.updatedAt = Date() }
        .onChange(of: doc.title) { _, _ in doc.updatedAt = Date() }
    }
}

// MARK: - 2. Atelier Sheets

struct AtelierSheetsView: View {
    @EnvironmentObject var store: AtelierStore
    @State private var selectedCell: String = "A1"
    @State private var formulaInput: String = ""

    private let cols = 6
    private let rows = 14

    var body: some View {
        VStack(spacing: 0) {
            // Formula bar
            HStack(spacing: 8) {
                Text(selectedCell)
                    .font(.caption.monospaced().bold())
                    .padding(.horizontal, 10)
                    .padding(.vertical, 6)
                    .background(Color.green.opacity(0.18), in: RoundedRectangle(cornerRadius: 8))

                TextField("Value or =SUM(A1:A5)", text: $formulaInput)
                    .font(.subheadline.monospaced())
                    .textInputAutocapitalization(.never)
                    .autocorrectionDisabled()
                    .submitLabel(.done)
                    .onSubmit { commitInput() }

                Button("Apply") { commitInput() }
                    .buttonStyle(.borderedProminent)
                    .tint(.green)
                    .controlSize(.small)
            }
            .padding(10)
            .background(Color(.secondarySystemBackground))

            ScrollView([.horizontal, .vertical]) {
                VStack(spacing: 1) {
                    // Column headers
                    HStack(spacing: 1) {
                        Text("")
                            .frame(width: 36, height: 30)
                            .background(Color(.tertiarySystemBackground))
                        ForEach(0..<cols, id: \.self) { c in
                            Text(SheetFormulaEngine.colLetter(c))
                                .font(.caption.monospaced().bold())
                                .frame(width: 96, height: 30)
                                .background(Color(.tertiarySystemBackground))
                        }
                    }

                    ForEach(1...rows, id: \.self) { r in
                        HStack(spacing: 1) {
                            Text("\(r)")
                                .font(.caption.monospaced().bold())
                                .frame(width: 36, height: 36)
                                .background(Color(.tertiarySystemBackground))

                            ForEach(0..<cols, id: \.self) { c in
                                let cellId = "\(SheetFormulaEngine.colLetter(c))\(r)"
                                let display = SheetFormulaEngine.evaluateCell(cellId, cells: store.sheetCells)
                                let isSelected = selectedCell == cellId
                                Button {
                                    selectedCell = cellId
                                    formulaInput = store.sheetCells[cellId] ?? ""
                                } label: {
                                    Text(display)
                                        .font(.caption.monospaced())
                                        .foregroundStyle(display.hasPrefix("#") ? .red : .primary)
                                        .lineLimit(1)
                                        .frame(width: 96, height: 36, alignment: .leading)
                                        .padding(.horizontal, 6)
                                        .background(isSelected ? Color.green.opacity(0.18) : Color(.systemBackground))
                                        .overlay(
                                            Rectangle().stroke(isSelected ? Color.green : Color.secondary.opacity(0.2), lineWidth: isSelected ? 1.5 : 0.5)
                                        )
                                }
                                .buttonStyle(.plain)
                            }
                        }
                    }
                }
                .padding(4)
            }
        }
        .navigationTitle("Atelier Sheets")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                ShareLink(item: exportCSV()) {
                    Image(systemName: "square.and.arrow.up")
                }
                Button("Clear") {
                    store.sheetCells.removeAll()
                    formulaInput = ""
                }
            }
        }
        .onAppear {
            formulaInput = store.sheetCells[selectedCell] ?? ""
        }
    }

    private func commitInput() {
        let trimmed = formulaInput.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmed.isEmpty {
            store.sheetCells.removeValue(forKey: selectedCell)
        } else {
            store.sheetCells[selectedCell] = trimmed
        }
    }

    private func exportCSV() -> String {
        (1...rows).map { r in
            (0..<cols).map { c in
                let id = "\(SheetFormulaEngine.colLetter(c))\(r)"
                let val = SheetFormulaEngine.evaluateCell(id, cells: store.sheetCells)
                return val.contains(",") ? "\"\(val)\"" : val
            }.joined(separator: ",")
        }.joined(separator: "\n")
    }
}

// MARK: - 3. Atelier Slides

struct AtelierSlidesView: View {
    @EnvironmentObject var store: AtelierStore
    @State private var currentIndex = 0
    @State private var isPresenting = false

    private let themes: [[Color]] = [
        [Color(red: 0.08, green: 0.11, blue: 0.22), Color(red: 0.03, green: 0.04, blue: 0.09)],
        [Color(red: 0.05, green: 0.28, blue: 0.45), Color(red: 0.04, green: 0.10, blue: 0.22)],
        [Color(red: 0.06, green: 0.34, blue: 0.25), Color(red: 0.03, green: 0.12, blue: 0.10)],
        [Color(red: 0.42, green: 0.14, blue: 0.22), Color(red: 0.15, green: 0.05, blue: 0.12)]
    ]

    var body: some View {
        VStack(spacing: 14) {
            if store.slides.indices.contains(currentIndex) {
                let slideBinding = $store.slides[currentIndex]
                let colors = themes[slideBinding.wrappedValue.themeIndex % themes.count]

                // Live slide preview
                VStack(alignment: .leading, spacing: 12) {
                    Text(slideBinding.wrappedValue.title.isEmpty ? "Slide Title" : slideBinding.wrappedValue.title)
                        .font(.title2.bold())
                        .foregroundStyle(.white)
                    Text(slideBinding.wrappedValue.body)
                        .font(.subheadline)
                        .foregroundStyle(.white.opacity(0.9))
                    Spacer()
                    HStack {
                        Spacer()
                        Text("\(currentIndex + 1) / \(store.slides.count)")
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(.white.opacity(0.6))
                    }
                }
                .padding(20)
                .frame(maxWidth: .infinity)
                .frame(height: 200)
                .background(LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing), in: RoundedRectangle(cornerRadius: 18))
                .padding(.horizontal)

                // Slide editor
                Form {
                    Section("Edit Slide \(currentIndex + 1)") {
                        TextField("Title", text: slideBinding.title)
                        TextEditor(text: slideBinding.body)
                            .frame(minHeight: 110)
                        Picker("Theme", selection: slideBinding.themeIndex) {
                            Text("Midnight").tag(0)
                            Text("Cobalt").tag(1)
                            Text("Emerald").tag(2)
                            Text("Sunset").tag(3)
                        }
                        .pickerStyle(.segmented)
                    }
                }
            }

            // Slide strip
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 10) {
                    ForEach(Array(store.slides.enumerated()), id: \.element.id) { idx, slide in
                        Button {
                            currentIndex = idx
                        } label: {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("\(idx + 1). \(slide.title.isEmpty ? "Slide" : slide.title)")
                                    .font(.caption.bold())
                                    .lineLimit(1)
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(idx == currentIndex ? Color.cyan.opacity(0.25) : Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 10))
                            .overlay(RoundedRectangle(cornerRadius: 10).stroke(idx == currentIndex ? Color.cyan : Color.clear, lineWidth: 1.5))
                        }
                        .buttonStyle(.plain)
                    }

                    Button {
                        store.slides.append(AtelierSlide(title: "New Slide", body: "• Key point", themeIndex: currentIndex % themes.count))
                        currentIndex = store.slides.count - 1
                    } label: {
                        Label("Add", systemImage: "plus")
                            .font(.caption.bold())
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(Color.cyan.opacity(0.15), in: RoundedRectangle(cornerRadius: 10))
                    }
                }
                .padding(.horizontal)
            }
            .padding(.bottom, 8)
        }
        .navigationTitle("Atelier Slides")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItemGroup(placement: .topBarTrailing) {
                if store.slides.count > 1 {
                    Button(role: .destructive) {
                        store.slides.remove(at: currentIndex)
                        currentIndex = max(0, min(currentIndex, store.slides.count - 1))
                    } label: {
                        Image(systemName: "trash")
                    }
                }
                Button {
                    isPresenting = true
                } label: {
                    Label("Present", systemImage: "play.fill")
                }
            }
        }
        .fullScreenCover(isPresented: $isPresenting) {
            SlidePresenterView(slides: store.slides, themes: themes, startIndex: currentIndex) {
                isPresenting = false
            }
        }
    }
}

private struct SlidePresenterView: View {
    let slides: [AtelierSlide]
    let themes: [[Color]]
    let startIndex: Int
    let onClose: () -> Void

    @State private var index: Int = 0

    var body: some View {
        let safeIdx = min(max(0, index), max(0, slides.count - 1))
        let slide = slides[safeIdx]
        let colors = themes[slide.themeIndex % themes.count]

        ZStack {
            LinearGradient(colors: colors, startPoint: .topLeading, endPoint: .bottomTrailing)
                .ignoresSafeArea()

            VStack(alignment: .leading, spacing: 20) {
                HStack {
                    Spacer()
                    Button("Exit", action: onClose)
                        .buttonStyle(.bordered)
                        .tint(.white)
                }
                Spacer()
                Text(slide.title)
                    .font(.largeTitle.bold())
                    .foregroundStyle(.white)
                Text(slide.body)
                    .font(.title3)
                    .foregroundStyle(.white.opacity(0.9))
                Spacer()
                HStack {
                    Button("Previous") { index = max(0, index - 1) }
                        .disabled(index == 0)
                    Spacer()
                    Text("\(safeIdx + 1) / \(slides.count)")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.white.opacity(0.75))
                    Spacer()
                    Button("Next") { index = min(slides.count - 1, index + 1) }
                        .disabled(index >= slides.count - 1)
                }
                .buttonStyle(.borderedProminent)
            }
            .padding(28)
        }
        .onAppear { index = startIndex }
    }
}

// MARK: - 4. Atelier Notes

struct AtelierNotesView: View {
    @EnvironmentObject var store: AtelierStore
    @State private var search = ""

    private var sortedIndices: [Int] {
        store.notes.indices
            .filter {
                search.isEmpty ||
                store.notes[$0].title.localizedCaseInsensitiveContains(search) ||
                store.notes[$0].body.localizedCaseInsensitiveContains(search)
            }
            .sorted {
                if store.notes[$0].pinned != store.notes[$1].pinned {
                    return store.notes[$0].pinned
                }
                return store.notes[$0].updatedAt > store.notes[$1].updatedAt
            }
    }

    var body: some View {
        List {
            ForEach(sortedIndices, id: \.self) { idx in
                NavigationLink {
                    Form {
                        Section {
                            TextField("Title", text: $store.notes[idx].title)
                                .font(.headline)
                            Toggle("Pin to Top", isOn: $store.notes[idx].pinned)
                        }
                        Section("Note") {
                            TextEditor(text: $store.notes[idx].body)
                                .frame(minHeight: 220)
                        }
                    }
                    .navigationTitle("Edit Note")
                    .onChange(of: store.notes[idx].body) { _, _ in store.notes[idx].updatedAt = Date() }
                } label: {
                    HStack {
                        VStack(alignment: .leading, spacing: 3) {
                            Text(store.notes[idx].title.isEmpty ? "Untitled Note" : store.notes[idx].title)
                                .font(.headline)
                            Text(store.notes[idx].body)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(2)
                        }
                        Spacer()
                        if store.notes[idx].pinned {
                            Image(systemName: "pin.fill")
                                .font(.caption)
                                .foregroundStyle(.purple)
                        }
                    }
                    .padding(.vertical, 3)
                }
            }
            .onDelete { offsets in
                let toDelete = offsets.map { sortedIndices[$0] }.sorted(by: >)
                for idx in toDelete {
                    store.notes.remove(at: idx)
                }
            }
        }
        .searchable(text: $search)
        .navigationTitle("Atelier Notes")
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    store.notes.insert(AtelierNote(title: "New Note", body: ""), at: 0)
                } label: {
                    Label("New Note", systemImage: "plus")
                }
            }
        }
    }
}
