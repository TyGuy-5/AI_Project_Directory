import SwiftUI
import SwiftData
import QuickLook
import VisionKit
import UniformTypeIdentifiers

// MARK: - Root 4-Tab Layout

struct ContentView: View {
    var body: some View {
        TabView {
            LibraryRootView()
                .tabItem { Label("Library", systemImage: "wrench.and.screwdriver.fill") }

            TagsBrowserView()
                .tabItem { Label("Tags", systemImage: "tag.fill") }

            ScannerHubView()
                .tabItem { Label("Scan & Import", systemImage: "cube.transparent.fill") }

            MaintenanceView()
                .tabItem { Label("Maintenance", systemImage: "calendar.badge.clock") }
        }
    }
}

// MARK: - 1. Library & Nested Folders

struct LibraryRootView: View {
    var body: some View {
        NavigationStack {
            FolderContentsView(folder: nil)
        }
    }
}

struct FolderContentsView: View {
    let folder: ToolFolder?

    @Environment(\.modelContext) private var modelContext
    @Query(sort: \ToolFolder.name) private var allFolders: [ToolFolder]
    @Query(sort: \ToolItem.name) private var allTools: [ToolItem]

    @State private var searchText = ""
    @State private var smartFilter: SmartFilter = .all
    @State private var showAddTool = false
    @State private var showAddFolder = false
    @State private var newFolderName = ""
    @State private var nfcManager = NFCManager()
    @State private var nfcStatusMessage: String?

    enum SmartFilter: String, CaseIterable {
        case all = "All"
        case has3D = "3D Models"
        case hasManual = "Manuals"
        case favorites = "Favorites"
    }

    private var childFolders: [ToolFolder] {
        allFolders.filter { $0.parent?.id == folder?.id }
    }

    private var filteredTools: [ToolItem] {
        let base: [ToolItem]
        if !searchText.isEmpty {
            let q = searchText.lowercased()
            base = allTools.filter { tool in
                tool.name.lowercased().contains(q) ||
                tool.brand.lowercased().contains(q) ||
                tool.serialNumber.lowercased().contains(q) ||
                tool.tags.contains { $0.name.lowercased().contains(q) }
            }
        } else if let folder {
            base = allTools.filter { $0.folder?.id == folder.id }
        } else {
            base = allTools
        }

        switch smartFilter {
        case .all: return base
        case .has3D: return base.filter { $0.model3DFilename != nil }
        case .hasManual: return base.filter { $0.manualPDFFilename != nil }
        case .favorites: return base.filter(\.isFavorite)
        }
    }

    var body: some View {
        List {
            if folder == nil && searchText.isEmpty {
                Section {
                    Picker("Filter", selection: $smartFilter) {
                        ForEach(SmartFilter.allCases, id: \.self) { filter in
                            Text(filter.rawValue).tag(filter)
                        }
                    }
                    .pickerStyle(.segmented)
                    .listRowBackground(Color.clear)
                    .listRowInsets(EdgeInsets())
                }
            }

            if !childFolders.isEmpty && searchText.isEmpty {
                Section("Folders") {
                    ForEach(childFolders) { sub in
                        NavigationLink {
                            FolderContentsView(folder: sub)
                        } label: {
                            HStack {
                                Image(systemName: sub.iconName)
                                    .foregroundStyle(Color(hex: sub.colorHex))
                                    .font(.title3)
                                Text(sub.name)
                                Spacer()
                                Text("\(sub.tools.count)")
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                    .onDelete { offsets in
                        for index in offsets { modelContext.delete(childFolders[index]) }
                    }
                }
            }

            Section(folder == nil && smartFilter == .all ? "All Equipment" : "Tools") {
                if filteredTools.isEmpty {
                    ContentUnavailableView("No Tools", systemImage: "hammer", description: Text("Tap + to add equipment or import a 3D scan."))
                } else {
                    ForEach(filteredTools) { tool in
                        NavigationLink {
                            ToolDetailView(tool: tool)
                        } label: {
                            ToolRowView(tool: tool)
                        }
                    }
                    .onDelete { offsets in
                        for index in offsets {
                            let item = filteredTools[index]
                            VaultFileManager.shared.deleteFile(named: item.photoFilename, in: .photos)
                            VaultFileManager.shared.deleteFile(named: item.model3DFilename, in: .models)
                            VaultFileManager.shared.deleteFile(named: item.manualPDFFilename, in: .manuals)
                            modelContext.delete(item)
                        }
                    }
                }
            }
        }
        .navigationTitle(folder?.name ?? "ToolVault")
        .searchable(text: $searchText, prompt: "Search tools, serials, or tags")
        .toolbar {
            ToolbarItem(placement: .primaryAction) {
                Menu {
                    Button { showAddTool = true } label: {
                        Label("New Tool", systemImage: "wrench.and.screwdriver")
                    }
                    Button { showAddFolder = true } label: {
                        Label("New Folder", systemImage: "folder.badge.plus")
                    }
                    if let folder, NFCManager.isSupported {
                        Divider()
                        Button {
                            nfcManager.startWriting(
                                target: .folder(folder.id),
                                prompt: "Hold your iPhone near a bin sticker for \(folder.name)."
                            ) { result in
                                switch result {
                                case .success:
                                    nfcStatusMessage = "NFC bin tag written for \"\(folder.name)\"."
                                case .failure(let error):
                                    nfcStatusMessage = error.localizedDescription
                                }
                            }
                        } label: {
                            Label("Write Folder NFC Tag", systemImage: "wave.3.right.circle")
                        }
                    }
                } label: {
                    Image(systemName: "plus")
                }
            }
        }
        .sheet(isPresented: $showAddTool) {
            ToolFormView(preselectedFolder: folder)
        }
        .alert("New Folder", isPresented: $showAddFolder) {
            TextField("Folder Name (e.g., Garage Drawer 2)", text: $newFolderName)
            Button("Create") {
                let trimmed = newFolderName.trimmingCharacters(in: .whitespaces)
                if !trimmed.isEmpty {
                    modelContext.insert(ToolFolder(name: trimmed, parent: folder))
                }
                newFolderName = ""
            }
            Button("Cancel", role: .cancel) { newFolderName = "" }
        }
        .alert("NFC Tag", isPresented: .constant(nfcStatusMessage != nil)) {
            Button("OK") { nfcStatusMessage = nil }
        } message: {
            Text(nfcStatusMessage ?? "")
        }
    }
}

struct ToolRowView: View {
    let tool: ToolItem

    var body: some View {
        HStack(spacing: 12) {
            if let url = tool.photoURL, let image = UIImage(contentsOfFile: url.path) {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFill()
                    .frame(width: 52, height: 52)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
            } else {
                RoundedRectangle(cornerRadius: 10)
                    .fill(Color(.tertiarySystemFill))
                    .frame(width: 52, height: 52)
                    .overlay {
                        Image(systemName: tool.model3DFilename != nil ? "cube.fill" : "wrench.adjustable")
                            .foregroundStyle(.secondary)
                    }
            }

            VStack(alignment: .leading, spacing: 3) {
                Text(tool.name).font(.headline)
                HStack(spacing: 6) {
                    if !tool.brand.isEmpty {
                        Text(tool.brand).font(.caption).foregroundStyle(.secondary)
                    }
                    if tool.model3DFilename != nil {
                        Label("3D", systemImage: "cube").font(.caption2).foregroundStyle(.blue)
                    }
                    if tool.manualPDFFilename != nil {
                        Label("PDF", systemImage: "doc.text").font(.caption2).foregroundStyle(.red)
                    }
                }
            }
        }
    }
}

// MARK: - 2. Tool Detail View (Photo / 3D Switcher + Manual QuickLook + NFC Write)

struct ToolDetailView: View {
    @Bindable var tool: ToolItem
    @State private var heroMode: HeroMode = .photo
    @State private var showEditSheet = false
    @State private var quickLookURL: URL?
    @State private var nfcManager = NFCManager()
    @State private var nfcStatusMessage: String?

    enum HeroMode: String, CaseIterable {
        case photo = "Photo"
        case model3D = "3D Model"
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                if tool.photoURL != nil && tool.model3DURL != nil {
                    Picker("Media", selection: $heroMode) {
                        ForEach(HeroMode.allCases, id: \.self) { Text($0.rawValue).tag($0) }
                    }
                    .pickerStyle(.segmented)
                }

                // Hero Media Area
                Group {
                    if heroMode == .model3D, let modelURL = tool.model3DURL {
                        Tool3DViewer(modelURL: modelURL)
                            .frame(height: 300)
                    } else if let photoURL = tool.photoURL, let image = UIImage(contentsOfFile: photoURL.path) {
                        Image(uiImage: image)
                            .resizable()
                            .scaledToFill()
                            .frame(height: 260)
                            .clipShape(RoundedRectangle(cornerRadius: 16))
                    } else if let modelURL = tool.model3DURL {
                        Tool3DViewer(modelURL: modelURL)
                            .frame(height: 300)
                    } else {
                        RoundedRectangle(cornerRadius: 16)
                            .fill(Color(.secondarySystemBackground))
                            .frame(height: 180)
                            .overlay {
                                VStack(spacing: 8) {
                                    Image(systemName: "photo.badge.plus").font(.largeTitle).foregroundStyle(.secondary)
                                    Text("Tap Edit to import a photo or 3D scan").font(.caption).foregroundStyle(.secondary)
                                }
                            }
                    }
                }

                // Location & Tags
                if let folder = tool.folder {
                    Label(folder.breadcrumbPath, systemImage: "folder.fill")
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.secondary)
                }

                if !tool.tags.isEmpty {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(tool.tags) { tag in
                                Text("#\(tag.name)")
                                    .font(.caption.weight(.semibold))
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 5)
                                    .background(Color(hex: tag.colorHex).opacity(0.18), in: Capsule())
                                    .foregroundStyle(Color(hex: tag.colorHex))
                            }
                        }
                    }
                }

                // PDF Manual Card
                if let manualURL = tool.manualPDFURL {
                    Button {
                        quickLookURL = manualURL
                    } label: {
                        HStack {
                            Image(systemName: "doc.richtext.fill")
                                .font(.title2)
                                .foregroundStyle(.red)
                            VStack(alignment: .leading) {
                                Text(tool.manualDisplayName ?? "Owner's Manual.pdf")
                                    .font(.subheadline.weight(.semibold))
                                Text("Tap to view PDF manual")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            Image(systemName: "chevron.right").foregroundStyle(.secondary)
                        }
                        .padding()
                        .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 14))
                    }
                    .buttonStyle(.plain)
                }

                // Write NFC Tag
                if NFCManager.isSupported {
                    Button {
                        nfcManager.startWriting(
                            target: .tool(tool.id),
                            prompt: "Hold your iPhone near a blank NFC sticker for \(tool.name)."
                        ) { result in
                            switch result {
                            case .success:
                                nfcStatusMessage = "NFC tag written for \(tool.name)."
                            case .failure(let error):
                                nfcStatusMessage = error.localizedDescription
                            }
                        }
                    } label: {
                        Label("Write NFC Tag for This Tool", systemImage: "wave.3.right.circle")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                }

                // Specifications
                VStack(alignment: .leading, spacing: 10) {
                    Text("Specifications").font(.headline)
                    specRow("Brand", tool.brand)
                    specRow("Model #", tool.modelNumber)
                    specRow("Serial #", tool.serialNumber)
                    if let dims = tool.dimensionsText { specRow("Dimensions", dims) }
                    if let price = tool.purchasePrice { specRow("Price", String(format: "$%.2f", price)) }
                    if let qr = tool.qrCode { specRow("Label ID", qr) }
                }
                .padding()
                .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 14))

                if !tool.notes.isEmpty {
                    VStack(alignment: .leading, spacing: 6) {
                        Text("Notes").font(.headline)
                        Text(tool.notes).font(.body)
                    }
                    .padding()
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(Color(.secondarySystemBackground), in: RoundedRectangle(cornerRadius: 14))
                }
            }
            .padding()
        }
        .navigationTitle(tool.name)
        .toolbar {
            ToolbarItemGroup(placement: .primaryAction) {
                Button { tool.isFavorite.toggle() } label: {
                    Image(systemName: tool.isFavorite ? "star.fill" : "star")
                        .foregroundStyle(tool.isFavorite ? .yellow : .primary)
                }
                Button("Edit") { showEditSheet = true }
            }
        }
        .sheet(isPresented: $showEditSheet) {
            ToolFormView(existingTool: tool)
        }
        .alert("NFC Tag", isPresented: .constant(nfcStatusMessage != nil)) {
            Button("OK") { nfcStatusMessage = nil }
        } message: {
            Text(nfcStatusMessage ?? "")
        }
        .quickLookPreview($quickLookURL)
    }

    @ViewBuilder
    private func specRow(_ label: String, _ value: String) -> some View {
        if !value.isEmpty {
            HStack {
                Text(label).foregroundStyle(.secondary)
                Spacer()
                Text(value).fontWeight(.medium)
            }
            .font(.subheadline)
        }
    }
}

// MARK: - 3. Tags Browser (AND / OR Multi-Tag Filtering)

struct TagsBrowserView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \ToolTag.name) private var tags: [ToolTag]
    @Query(sort: \ToolItem.name) private var tools: [ToolItem]

    @State private var selectedTagIDs: Set<UUID> = []
    @State private var matchAll = true
    @State private var showNewTagAlert = false
    @State private var newTagName = ""

    private var matchingTools: [ToolItem] {
        guard !selectedTagIDs.isEmpty else { return [] }
        return tools.filter { tool in
            let ids = Set(tool.tags.map(\.id))
            return matchAll ? selectedTagIDs.isSubset(of: ids) : !selectedTagIDs.isDisjoint(with: ids)
        }
    }

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Picker("Logic", selection: $matchAll) {
                        Text("Match ALL (AND)").tag(true)
                        Text("Match ANY (OR)").tag(false)
                    }
                    .pickerStyle(.segmented)
                }

                Section("Select Tags") {
                    ForEach(tags) { tag in
                        let selected = selectedTagIDs.contains(tag.id)
                        Button {
                            if selected { selectedTagIDs.remove(tag.id) }
                            else { selectedTagIDs.insert(tag.id) }
                        } label: {
                            HStack {
                                Circle().fill(Color(hex: tag.colorHex)).frame(width: 12, height: 12)
                                Text("#\(tag.name)").foregroundStyle(.primary)
                                Spacer()
                                Text("\(tag.tools.count)").foregroundStyle(.secondary)
                                if selected {
                                    Image(systemName: "checkmark.circle.fill").foregroundStyle(.blue)
                                }
                            }
                        }
                    }
                    .onDelete { offsets in
                        for index in offsets { modelContext.delete(tags[index]) }
                    }
                }

                if !selectedTagIDs.isEmpty {
                    Section("Matching Tools (\(matchingTools.count))") {
                        ForEach(matchingTools) { tool in
                            NavigationLink { ToolDetailView(tool: tool) } label: {
                                ToolRowView(tool: tool)
                            }
                        }
                    }
                }
            }
            .navigationTitle("Tags")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button { showNewTagAlert = true } label: { Image(systemName: "plus") }
                }
            }
            .alert("New Tag", isPresented: $showNewTagAlert) {
                TextField("Tag Name (e.g., 18V, Metric)", text: $newTagName)
                Button("Add") {
                    let palette = ["#007AFF", "#34C759", "#FF9500", "#AF52DE", "#FF3B30", "#5AC8FA"]
                    let cleaned = newTagName.trimmingCharacters(in: .whitespaces).replacingOccurrences(of: "#", with: "")
                    if !cleaned.isEmpty {
                        modelContext.insert(ToolTag(name: cleaned, colorHex: palette.randomElement()!))
                    }
                    newTagName = ""
                }
                Button("Cancel", role: .cancel) { newTagName = "" }
            }
        }
    }
}

// MARK: - 4. Scanner & External Import Hub (NFC + LiDAR 3D + QR/Barcode)

struct ScannerHubView: View {
    @Query private var tools: [ToolItem]
    @Query private var folders: [ToolFolder]

    @State private var nfcManager = NFCManager()
    @State private var show3DScanner = false
    @State private var showExternalModelImporter = false
    @State private var showQRScanner = false

    @State private var importedModelFilename: String?
    @State private var importedDimensions: ModelDimensions?
    @State private var showCreateToolFromScan = false

    @State private var matchedTool: ToolItem?
    @State private var matchedFolder: ToolFolder?
    @State private var scanMessage: String?

    var body: some View {
        NavigationStack {
            List {
                Section("NFC Stickers") {
                    Button {
                        scanNFCTag()
                    } label: {
                        Label("Scan NFC Tag (Tool or Bin)", systemImage: "wave.3.right.circle.fill")
                    }
                    .disabled(!NFCManager.isSupported)
                }

                Section("3D Equipment Models") {
                    Button { show3DScanner = true } label: {
                        Label("Built-In LiDAR 3D Scanner", systemImage: "viewfinder")
                    }
                    Button { showExternalModelImporter = true } label: {
                        Label("Import External 3D Scan (.usdz, .obj, .reality)", systemImage: "square.and.arrow.down")
                    }
                }

                Section("QR / Barcode Lookup") {
                    Button { showQRScanner = true } label: {
                        Label("Scan QR / Barcode Label", systemImage: "qrcode.viewfinder")
                    }
                    .disabled(!(DataScannerViewController.isSupported && DataScannerViewController.isAvailable))
                }
            }
            .navigationTitle("Scan & Import")
            .fullScreenCover(isPresented: $show3DScanner) {
                ObjectCaptureScannerView { filename, dims in
                    importedModelFilename = filename
                    importedDimensions = dims
                    showCreateToolFromScan = true
                }
            }
            .fileImporter(
                isPresented: $showExternalModelImporter,
                allowedContentTypes: UTType.supported3DModelTypes,
                allowsMultipleSelection: false
            ) { result in
                if case .success(let urls) = result, let url = urls.first,
                   let saved = try? VaultFileManager.shared.importExternalFile(from: url, kind: .models) {
                    Task {
                        let local = VaultFileManager.shared.url(for: saved, in: .models)
                        importedDimensions = await VaultFileManager.shared.extractDimensions(from: local)
                        importedModelFilename = saved
                        showCreateToolFromScan = true
                    }
                }
            }
            .sheet(isPresented: $showCreateToolFromScan) {
                ToolFormView(
                    preloadedModelFilename: importedModelFilename,
                    preloadedDimensions: importedDimensions
                )
            }
            .sheet(isPresented: $showQRScanner) {
                QRCodeScannerView { code in
                    if let found = tools.first(where: { $0.qrCode == code }) {
                        matchedTool = found
                    } else if let foundFolder = folders.first(where: { $0.qrCode == code }) {
                        matchedFolder = foundFolder
                    } else {
                        scanMessage = "No tool or folder matched code \"\(code)\"."
                    }
                }
            }
            .navigationDestination(item: $matchedTool) { tool in
                ToolDetailView(tool: tool)
            }
            .navigationDestination(item: $matchedFolder) { folder in
                FolderContentsView(folder: folder)
            }
            .alert("Scan Result", isPresented: .constant(scanMessage != nil)) {
                Button("OK") { scanMessage = nil }
            } message: {
                Text(scanMessage ?? "")
            }
        }
    }

    private func scanNFCTag() {
        nfcManager.startReading { result in
            switch result {
            case .success(let target):
                switch target {
                case .tool(let id):
                    if let found = tools.first(where: { $0.id == id }) {
                        matchedTool = found
                    } else {
                        scanMessage = "This NFC tag points to a tool that is no longer in your library."
                    }
                case .folder(let id):
                    if let found = folders.first(where: { $0.id == id }) {
                        matchedFolder = found
                    } else {
                        scanMessage = "This NFC tag points to a folder that is no longer in your library."
                    }
                case .rawCode(let code):
                    if let found = tools.first(where: { $0.qrCode == code }) {
                        matchedTool = found
                    } else if let foundFolder = folders.first(where: { $0.qrCode == code }) {
                        matchedFolder = foundFolder
                    } else {
                        scanMessage = "Scanned tag \"\(code)\", but no tool or folder is linked to it."
                    }
                }
            case .failure(let error):
                scanMessage = error.localizedDescription
            }
        }
    }
}

// MARK: - 5. Maintenance Tracker

struct MaintenanceView: View {
    @Environment(\.modelContext) private var modelContext
    @Query(sort: \MaintenanceEntry.nextDueDate) private var entries: [MaintenanceEntry]
    @Query(sort: \ToolItem.name) private var tools: [ToolItem]

    @State private var showAddMaintenance = false
    @State private var title = ""
    @State private var selectedTool: ToolItem?
    @State private var intervalDays = 90
    @State private var nextDueDate = Calendar.current.date(byAdding: .day, value: 30, to: Date()) ?? Date()

    var body: some View {
        NavigationStack {
            List {
                if entries.isEmpty {
                    ContentUnavailableView("No Maintenance Scheduled", systemImage: "checkmark.seal", description: Text("Track oil changes, blade swaps, and calibration dates."))
                } else {
                    ForEach(entries) { entry in
                        HStack {
                            VStack(alignment: .leading, spacing: 4) {
                                Text(entry.title).font(.headline)
                                if let toolName = entry.tool?.name {
                                    Text(toolName).font(.caption).foregroundStyle(.secondary)
                                }
                                Text("Due \(entry.nextDueDate, style: .date)")
                                    .font(.caption)
                                    .foregroundStyle(entry.isOverdue ? .red : .secondary)
                            }
                            Spacer()
                            Button("Done") {
                                entry.performedDate = Date()
                                entry.nextDueDate = Calendar.current.date(byAdding: .day, value: entry.intervalDays, to: Date()) ?? Date()
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(.green)
                        }
                    }
                    .onDelete { offsets in
                        for index in offsets { modelContext.delete(entries[index]) }
                    }
                }
            }
            .navigationTitle("Maintenance")
            .toolbar {
                ToolbarItem(placement: .primaryAction) {
                    Button { showAddMaintenance = true } label: { Image(systemName: "plus") }
                }
            }
            .sheet(isPresented: $showAddMaintenance) {
                NavigationStack {
                    Form {
                        TextField("Task (e.g., Replace 60T Blade)", text: $title)
                        Picker("Tool", selection: $selectedTool) {
                            Text("None").tag(ToolItem?.none)
                            ForEach(tools) { Text($0.name).tag(ToolItem?.some($0)) }
                        }
                        DatePicker("Next Due", selection: $nextDueDate, displayedComponents: .date)
                        Stepper("Repeat every \(intervalDays) days", value: $intervalDays, in: 7...730, step: 7)
                    }
                    .navigationTitle("New Maintenance")
                    .toolbar {
                        ToolbarItem(placement: .cancellationAction) { Button("Cancel") { showAddMaintenance = false } }
                        ToolbarItem(placement: .confirmationAction) {
                            Button("Save") {
                                modelContext.insert(MaintenanceEntry(title: title, nextDueDate: nextDueDate, intervalDays: intervalDays, tool: selectedTool))
                                title = ""
                                showAddMaintenance = false
                            }
                            .disabled(title.trimmingCharacters(in: .whitespaces).isEmpty)
                        }
                    }
                }
            }
        }
    }
}
