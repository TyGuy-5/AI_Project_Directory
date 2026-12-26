import Foundation
import RealityKit
import UIKit
import UniformTypeIdentifiers

enum VaultAssetKind: String {
    case photos
    case models
    case manuals
}

struct ModelDimensions {
    let widthCM: Double
    let heightCM: Double
    let depthCM: Double
}

final class VaultFileManager {
    static let shared = VaultFileManager()
    private let fm = FileManager.default

    private var baseDirectory: URL {
        let docs = fm.urls(for: .documentDirectory, in: .userDomainMask).first!
        return docs.appendingPathComponent("ToolVaultAssets", isDirectory: true)
    }

    private init() {
        for kind in [VaultAssetKind.photos, .models, .manuals] {
            let dir = directory(for: kind)
            if !fm.fileExists(atPath: dir.path) {
                try? fm.createDirectory(at: dir, withIntermediateDirectories: true)
            }
        }
    }

    func directory(for kind: VaultAssetKind) -> URL {
        baseDirectory.appendingPathComponent(kind.rawValue, isDirectory: true)
    }

    func url(for filename: String, in kind: VaultAssetKind) -> URL {
        directory(for: kind).appendingPathComponent(filename)
    }

    /// Safely copies an externally picked file (Files app, Polycam/Scaniverse export, PDF manual, etc.) into the app's sandbox.
    func importExternalFile(from sourceURL: URL, kind: VaultAssetKind) throws -> String {
        let accessed = sourceURL.startAccessingSecurityScopedResource()
        defer {
            if accessed { sourceURL.stopAccessingSecurityScopedResource() }
        }

        let ext = sourceURL.pathExtension.isEmpty ? defaultExtension(for: kind) : sourceURL.pathExtension
        let filename = "\(UUID().uuidString).\(ext)"
        let destinationURL = url(for: filename, in: kind)

        if fm.fileExists(atPath: destinationURL.path) {
            try fm.removeItem(at: destinationURL)
        }
        try fm.copyItem(at: sourceURL, to: destinationURL)
        return filename
    }

    /// Saves raw image data (e.g., from PhotosPicker or Camera) as a compressed JPEG.
    func savePhotoData(_ data: Data) throws -> String {
        let filename = "\(UUID().uuidString).jpg"
        let destinationURL = url(for: filename, in: .photos)

        if let uiImage = UIImage(data: data),
           let jpeg = uiImage.jpegData(compressionQuality: 0.85) {
            try jpeg.write(to: destinationURL, options: .atomic)
        } else {
            try data.write(to: destinationURL, options: .atomic)
        }
        return filename
    }

    /// Deletes a stored asset file when replaced or when a tool is removed.
    func deleteFile(named filename: String?, in kind: VaultAssetKind) {
        guard let filename else { return }
        let fileURL = url(for: filename, in: kind)
        try? fm.removeItem(at: fileURL)
    }

    /// Reads real-world bounding-box dimensions (in cm) from an imported/scanned .usdz or .reality file.
    @MainActor
    func extractDimensions(from modelURL: URL) async -> ModelDimensions? {
        do {
            let entity = try await Entity(contentsOf: modelURL)
            let bounds = entity.visualBounds(relativeTo: nil)
            let extents = bounds.extents // meters
            guard extents.x > 0, extents.y > 0, extents.z > 0 else { return nil }
            return ModelDimensions(
                widthCM: Double(extents.x * 100),
                heightCM: Double(extents.y * 100),
                depthCM: Double(extents.z * 100)
            )
        } catch {
            return nil
        }
    }

    private func defaultExtension(for kind: VaultAssetKind) -> String {
        switch kind {
        case .photos: return "jpg"
        case .models: return "usdz"
        case .manuals: return "pdf"
        }
    }
}

extension UTType {
    static var supported3DModelTypes: [UTType] {
        var types: [UTType] = [.usdz, .threeDContent]
        if let obj = UTType(filenameExtension: "obj") { types.append(obj) }
        if let reality = UTType(filenameExtension: "reality") { types.append(reality) }
        return types
    }
}
