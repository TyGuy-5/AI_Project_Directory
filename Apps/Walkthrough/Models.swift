import Foundation
import simd
import CoreGraphics

/// Lightweight metadata for a captured camera frame whose JPEG image lives on disk.
struct KeyframeRecord: Sendable {
    let imageURL: URL
    let width: Int
    let height: Int
    let transform: simd_float4x4   // camera -> world
    let fx: Float
    let fy: Float
    let cx: Float
    let cy: Float

    var position: SIMD3<Float> {
        let c = transform.columns.3
        return SIMD3(c.x, c.y, c.z)
    }
}

/// Decoded RGBA bitmap used temporarily during texture baking.
struct DecodedKeyframe: Sendable {
    let pixels: [UInt8]            // RGBA8, top-left origin
    let width: Int
    let height: Int
    let transform: simd_float4x4
    let inverseTransform: simd_float4x4
    let fx: Float
    let fy: Float
    let cx: Float
    let cy: Float

    var position: SIMD3<Float> {
        let c = transform.columns.3
        return SIMD3(c.x, c.y, c.z)
    }
}

/// 2D wall segment used for both the live minimap and first-person wall collision sliding.
struct WallSegment2D: Codable, Sendable, Hashable {
    let ax: Float
    let az: Float
    let bx: Float
    let bz: Float
    let minY: Float
    let maxY: Float
}

/// Jumpable room location extracted from RoomPlan sections or scan start positions.
struct RoomWaypoint: Codable, Identifiable, Sendable, Hashable {
    let id: UUID
    let name: String
    let x: Float
    let y: Float
    let z: Float
    let story: Int

    var position: SIMD3<Float> { SIMD3(x, y, z) }
}

/// Metadata stored alongside each saved house scan.
struct HouseMetadata: Codable, Identifiable, Sendable {
    let id: UUID
    var name: String
    let createdAt: Date
    let roomCount: Int
    let startX: Float
    let startY: Float
    let startZ: Float
    let minX: Float
    let maxX: Float
    let minY: Float
    let maxY: Float
    let minZ: Float
    let maxZ: Float
    let waypoints: [RoomWaypoint]
    let wallSegments: [WallSegment2D]

    var startPosition: SIMD3<Float> { SIMD3(startX, startY, startZ) }
    var boundsCenter: SIMD3<Float> {
        SIMD3((minX + maxX) * 0.5, (minY + maxY) * 0.5, (minZ + maxZ) * 0.5)
    }
    var boundsRadius: Float {
        let dx = maxX - minX, dy = maxY - minY, dz = maxZ - minZ
        return max(2.0, sqrt(dx * dx + dy * dy + dz * dz) * 0.5)
    }
}

/// Manages multiple saved house walkthroughs on disk.
@MainActor
final class HouseStore: ObservableObject {
    @Published private(set) var houses: [HouseMetadata] = []

    private let rootURL: URL

    init() {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        self.rootURL = docs.appendingPathComponent("ScannedHouses", isDirectory: true)
        try? FileManager.default.createDirectory(at: rootURL, withIntermediateDirectories: true)
        reload()
    }

    func folderURL(for id: UUID) -> URL {
        rootURL.appendingPathComponent(id.uuidString, isDirectory: true)
    }

    func sceneURL(for id: UUID) -> URL {
        folderURL(for: id).appendingPathComponent("house.scn")
    }

    func usdzURL(for id: UUID) -> URL {
        folderURL(for: id).appendingPathComponent("house.usdz")
    }

    func metaURL(for id: UUID) -> URL {
        folderURL(for: id).appendingPathComponent("meta.json")
    }

    func reload() {
        guard let folders = try? FileManager.default.contentsOfDirectory(
            at: rootURL,
            includingPropertiesForKeys: nil,
            options: [.skipsHiddenFiles]
        ) else {
            houses = []
            return
        }

        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .iso8601
        var loaded: [HouseMetadata] = []
        for folder in folders {
            let metaFile = folder.appendingPathComponent("meta.json")
            let scnFile = folder.appendingPathComponent("house.scn")
            guard FileManager.default.fileExists(atPath: scnFile.path),
                  let data = try? Data(contentsOf: metaFile),
                  let meta = try? decoder.decode(HouseMetadata.self, from: data) else { continue }
            loaded.append(meta)
        }
        houses = loaded.sorted { $0.createdAt > $1.createdAt }
    }

    func saveMetadata(_ meta: HouseMetadata) throws {
        let folder = folderURL(for: meta.id)
        try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
        let encoder = JSONEncoder()
        encoder.dateEncodingStrategy = .iso8601
        let data = try encoder.encode(meta)
        try data.write(to: metaURL(for: meta.id), options: .atomic)
        reload()
    }

    func rename(id: UUID, to newName: String) {
        let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, var meta = houses.first(where: { $0.id == id }) else { return }
        meta.name = trimmed
        try? saveMetadata(meta)
    }

    func delete(_ meta: HouseMetadata) {
        try? FileManager.default.removeItem(at: folderURL(for: meta.id))
        reload()
    }
}
