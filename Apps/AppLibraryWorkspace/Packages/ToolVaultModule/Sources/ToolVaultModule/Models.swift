import Foundation
import SwiftData
import SwiftUI

@Model
final class ToolFolder {
    var id: UUID = UUID()
    var name: String
    var iconName: String
    var colorHex: String
    var qrCode: String?
    var createdAt: Date = Date()

    var parent: ToolFolder?

    @Relationship(deleteRule: .cascade, inverse: \ToolFolder.parent)
    var subfolders: [ToolFolder] = []

    @Relationship(deleteRule: .nullify, inverse: \ToolItem.folder)
    var tools: [ToolItem] = []

    init(name: String, iconName: String = "folder.fill", colorHex: String = "#007AFF", parent: ToolFolder? = nil, qrCode: String? = nil) {
        self.name = name
        self.iconName = iconName
        self.colorHex = colorHex
        self.parent = parent
        self.qrCode = qrCode
    }

    var breadcrumbPath: String {
        var names: [String] = [name]
        var current = parent
        while let p = current {
            names.insert(p.name, at: 0)
            current = p.parent
        }
        return names.joined(separator: " › ")
    }
}

@Model
final class ToolTag {
    var id: UUID = UUID()
    var name: String
    var colorHex: String

    var tools: [ToolItem] = []

    init(name: String, colorHex: String = "#FF9500") {
        self.name = name
        self.colorHex = colorHex
    }
}

@Model
final class ToolItem {
    var id: UUID = UUID()
    var name: String
    var brand: String
    var modelNumber: String
    var serialNumber: String
    var notes: String
    var purchasePrice: Double?
    var purchaseDate: Date?
    var isFavorite: Bool = false
    var qrCode: String?
    var createdAt: Date = Date()

    // Relative file paths inside Documents/ToolVaultAssets/
    var photoFilename: String?
    var model3DFilename: String?
    var manualPDFFilename: String?
    var manualDisplayName: String?

    // Real-world dimensions in cm (auto-computed from 3D scan or entered manually)
    var widthCM: Double?
    var heightCM: Double?
    var depthCM: Double?

    var folder: ToolFolder?

    @Relationship(inverse: \ToolTag.tools)
    var tags: [ToolTag] = []

    @Relationship(deleteRule: .cascade, inverse: \MaintenanceEntry.tool)
    var maintenanceEntries: [MaintenanceEntry] = []

    init(
        name: String,
        brand: String = "",
        modelNumber: String = "",
        serialNumber: String = "",
        notes: String = "",
        folder: ToolFolder? = nil
    ) {
        self.name = name
        self.brand = brand
        self.modelNumber = modelNumber
        self.serialNumber = serialNumber
        self.notes = notes
        self.folder = folder
    }

    var photoURL: URL? {
        photoFilename.map { VaultFileManager.shared.url(for: $0, in: .photos) }
    }

    var model3DURL: URL? {
        model3DFilename.map { VaultFileManager.shared.url(for: $0, in: .models) }
    }

    var manualPDFURL: URL? {
        manualPDFFilename.map { VaultFileManager.shared.url(for: $0, in: .manuals) }
    }

    var dimensionsText: String? {
        guard let w = widthCM, let h = heightCM, let d = depthCM else { return nil }
        return String(format: "%.1f × %.1f × %.1f cm", w, h, d)
    }
}

@Model
final class MaintenanceEntry {
    var id: UUID = UUID()
    var title: String
    var performedDate: Date?
    var nextDueDate: Date
    var intervalDays: Int
    var notes: String
    var tool: ToolItem?

    init(title: String, nextDueDate: Date, intervalDays: Int = 90, notes: String = "", tool: ToolItem? = nil) {
        self.title = title
        self.nextDueDate = nextDueDate
        self.intervalDays = intervalDays
        self.notes = notes
        self.tool = tool
    }

    var isOverdue: Bool { nextDueDate < Date() }
}

extension Color {
    init(hex: String) {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&int)
        let r = Double((int >> 16) & 0xFF) / 255
        let g = Double((int >> 8) & 0xFF) / 255
        let b = Double(int & 0xFF) / 255
        self.init(red: r, green: g, blue: b)
    }
}
