import SwiftUI
import SwiftData
import PhotosUI
import UniformTypeIdentifiers
import VisionKit

struct ToolFormView: View {
    @Environment(\.modelContext) private var modelContext
    @Environment(\.dismiss) private var dismiss

    @Query(sort: \ToolFolder.name) private var folders: [ToolFolder]
    @Query(sort: \ToolTag.name) private var allTags: [ToolTag]

    var existingTool: ToolItem?
    var preselectedFolder: ToolFolder?
    var preloadedModelFilename: String?
    var preloadedDimensions: ModelDimensions?

    // Core Fields
    @State private var name = ""
    @State private var brand = ""
    @State private var modelNumber = ""
    @State private var serialNumber = ""
    @State private var qrCode = ""
    @State private var purchasePriceText = ""
    @State private var notes = ""
    @State private var selectedFolder: ToolFolder?
    @State private var selectedTagIDs: Set<UUID> = []

    // Imported / Scanned Assets
    @State private var photoFilename: String?
    @State private var model3DFilename: String?
    @State private var manualPDFFilename: String?
    @State private var manualDisplayName: String?
    @State private var widthCM: Double?
    @State private var heightCM: Double?
    @State private var depthCM: Double?

    // Pickers & Modals
    @State private var selectedPhotoItem: PhotosPickerItem?
    @State private var activeImporter: ActiveFileImporter?
    @State private var show3DScanner = false
    @State private var showQRScanner = false
    @State private var importError: String?

    enum ActiveFileImporter: Identifiable {
        case photo, model3D, manualPDF
        var id: Int { hashValue }

        var allowedTypes: [UTType] {
            switch self {
            case .photo: return [.image]
            case .model3D: return UTType.supported3DModelTypes
            case .manualPDF: return [.pdf]
            }
        }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("Equipment Details") {
                    TextField("Tool Name (e.g., DeWalt 20V Drill)", text: $name)
                    TextField("Brand", text: $brand)
                    TextField("Model Number", text: $modelNumber)
                    TextField("Serial Number", text: $serialNumber)
                    TextField("Purchase Price ($)", text: $purchasePriceText)
                        .keyboardType(.decimalPad)
                }

                // MARK: Photo Section (Photos Library OR Files)
                Section("Object Photo") {
                    if let photoFilename,
                       let uiImage = UIImage(contentsOfFile: VaultFileManager.shared.url(for: photoFilename, in: .photos).path) {
                        Image(uiImage: uiImage)
                            .resizable()
                            .scaledToFill()
                            .frame(height: 180)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                    }

                    PhotosPicker(selection: $selectedPhotoItem, matching: .images) {
                        Label(photoFilename == nil ? "Import from Photo Library" : "Replace from Photo Library", systemImage: "photo.on.rectangle")
                    }

                    Button {
                        activeImporter = .photo
                    } label: {
                        Label("Import Image from Files", systemImage: "folder.badge.plus")
                    }

                    if photoFilename != nil {
                        Button("Remove Photo", role: .destructive) {
                            photoFilename = nil
                        }
                    }
                }

                // MARK: 3D Model Section (Outside Import OR Built-in Scanner)
                Section("3D Scan (.usdz, .obj, .reality)") {
                    if let model3DFilename {
                        HStack {
                            Label(model3DFilename, systemImage: "cube.fill")
                                .lineLimit(1)
                                .foregroundStyle(.primary)
                            Spacer()
                            if let w = widthCM, let h = heightCM, let d = depthCM {
                                Text(String(format: "%.0f×%.0f×%.0f cm", w, h, d))
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }

                    Button {
                        activeImporter = .model3D
                    } label: {
                        Label("Import External 3D Scan (Files)", systemImage: "square.and.arrow.down")
                    }

                    Button {
                        show3DScanner = true
                    } label: {
                        Label("Scan Now with LiDAR Scanner", systemImage: "viewfinder")
                    }

                    if model3DFilename != nil {
                        Button("Remove 3D Model", role: .destructive) {
                            model3DFilename = nil
                            widthCM = nil; heightCM = nil; depthCM = nil
                        }
                    }
                }

                // MARK: PDF Manual Section (Outside Import)
                Section("Owner's Manual (PDF)") {
                    if let manualDisplayName {
                        Label(manualDisplayName, systemImage: "doc.richtext.fill")
                            .foregroundStyle(.red)
                    }

                    Button {
                        activeImporter = .manualPDF
                    } label: {
                        Label(manualPDFFilename == nil ? "Import PDF Manual" : "Replace PDF Manual", systemImage: "doc.badge.plus")
                    }

                    if manualPDFFilename != nil {
                        Button("Remove Manual", role: .destructive) {
                            manualPDFFilename = nil
                            manualDisplayName = nil
                        }
                    }
                }

                // MARK: Organization (Folder, Tags, QR)
                Section("Folder & Tags") {
                    Picker("Folder", selection: $selectedFolder) {
                        Text("Unfiled").tag(ToolFolder?.none)
                        ForEach(folders) { folder in
                            Text(folder.breadcrumbPath).tag(ToolFolder?.some(folder))
                        }
                    }

                    if !allTags.isEmpty {
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 8) {
                                ForEach(allTags) { tag in
                                    let isSelected = selectedTagIDs.contains(tag.id)
                                    Button {
                                        if isSelected { selectedTagIDs.remove(tag.id) }
                                        else { selectedTagIDs.insert(tag.id) }
                                    } label: {
                                        Text("#\(tag.name)")
                                            .font(.caption.weight(.semibold))
                                            .padding(.horizontal, 10)
                                            .padding(.vertical, 6)
                                            .background(isSelected ? Color(hex: tag.colorHex) : Color(.tertiarySystemFill), in: Capsule())
                                            .foregroundStyle(isSelected ? .white : .primary)
                                    }
                                    .buttonStyle(.plain)
                                }
                            }
                            .padding(.vertical, 4)
                        }
                    }

                    HStack {
                        TextField("QR / Barcode Label ID", text: $qrCode)
                        if DataScannerViewController.isSupported && DataScannerViewController.isAvailable {
                            Button {
                                showQRScanner = true
                            } label: {
                                Image(systemName: "qrcode.viewfinder")
                            }
                        }
                    }
                }

                Section("Notes") {
                    TextEditor(text: $notes)
                        .frame(minHeight: 80)
                }
            }
            .navigationTitle(existingTool == nil ? "Add Tool" : "Edit Tool")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Cancel") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("Save") { saveTool() }
                        .disabled(name.trimmingCharacters(in: .whitespaces).isEmpty)
                }
            }
            .onAppear { populateInitialValues() }
            .onChange(of: selectedPhotoItem) { _, newItem in
                guard let newItem else { return }
                Task {
                    if let data = try? await newItem.loadTransferable(type: Data.self),
                       let savedName = try? VaultFileManager.shared.savePhotoData(data) {
                        photoFilename = savedName
                    }
                }
            }
            .fileImporter(
                isPresented: Binding(
                    get: { activeImporter != nil },
                    set: { if !$0 { activeImporter = nil } }
                ),
                allowedContentTypes: activeImporter?.allowedTypes ?? [.item],
                allowsMultipleSelection: false
            ) { result in
                handleFileImport(result)
            }
            .fullScreenCover(isPresented: $show3DScanner) {
                ObjectCaptureScannerView { filename, dims in
                    model3DFilename = filename
                    widthCM = dims?.widthCM
                    heightCM = dims?.heightCM
                    depthCM = dims?.depthCM
                }
            }
            .sheet(isPresented: $showQRScanner) {
                QRCodeScannerView { code in qrCode = code }
            }
            .alert("Import Failed", isPresented: .constant(importError != nil)) {
                Button("OK") { importError = nil }
            } message: {
                Text(importError ?? "")
            }
        }
    }

    private func populateInitialValues() {
        if let tool = existingTool {
            name = tool.name
            brand = tool.brand
            modelNumber = tool.modelNumber
            serialNumber = tool.serialNumber
            qrCode = tool.qrCode ?? ""
            purchasePriceText = tool.purchasePrice.map { String(format: "%.2f", $0) } ?? ""
            notes = tool.notes
            selectedFolder = tool.folder
            selectedTagIDs = Set(tool.tags.map(\.id))
            photoFilename = tool.photoFilename
            model3DFilename = tool.model3DFilename
            manualPDFFilename = tool.manualPDFFilename
            manualDisplayName = tool.manualDisplayName
            widthCM = tool.widthCM
            heightCM = tool.heightCM
            depthCM = tool.depthCM
        } else {
            selectedFolder = preselectedFolder
            if let preloadedModelFilename {
                model3DFilename = preloadedModelFilename
                widthCM = preloadedDimensions?.widthCM
                heightCM = preloadedDimensions?.heightCM
                depthCM = preloadedDimensions?.depthCM
            }
        }
    }

    private func handleFileImport(_ result: Result<[URL], Error>) {
        guard let kind = activeImporter else { return }
        switch result {
        case .success(let urls):
            guard let sourceURL = urls.first else { return }
            do {
                switch kind {
                case .photo:
                    photoFilename = try VaultFileManager.shared.importExternalFile(from: sourceURL, kind: .photos)
                case .model3D:
                    let saved = try VaultFileManager.shared.importExternalFile(from: sourceURL, kind: .models)
                    model3DFilename = saved
                    let localURL = VaultFileManager.shared.url(for: saved, in: .models)
                    Task {
                        if let dims = await VaultFileManager.shared.extractDimensions(from: localURL) {
                            widthCM = dims.widthCM
                            heightCM = dims.heightCM
                            depthCM = dims.depthCM
                        }
                    }
                case .manualPDF:
                    manualPDFFilename = try VaultFileManager.shared.importExternalFile(from: sourceURL, kind: .manuals)
                    manualDisplayName = sourceURL.lastPathComponent
                }
            } catch {
                importError = error.localizedDescription
            }
        case .failure(let error):
            importError = error.localizedDescription
        }
    }

    private func saveTool() {
        let target = existingTool ?? ToolItem(name: name)
        target.name = name.trimmingCharacters(in: .whitespaces)
        target.brand = brand
        target.modelNumber = modelNumber
        target.serialNumber = serialNumber
        target.qrCode = qrCode.isEmpty ? nil : qrCode
        target.purchasePrice = Double(purchasePriceText)
        target.notes = notes
        target.folder = selectedFolder
        target.tags = allTags.filter { selectedTagIDs.contains($0.id) }
        target.photoFilename = photoFilename
        target.model3DFilename = model3DFilename
        target.manualPDFFilename = manualPDFFilename
        target.manualDisplayName = manualDisplayName
        target.widthCM = widthCM
        target.heightCM = heightCM
        target.depthCM = depthCM

        if existingTool == nil {
            modelContext.insert(target)
        }
        dismiss()
    }
}
