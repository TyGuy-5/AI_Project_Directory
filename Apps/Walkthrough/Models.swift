import Foundation
import simd
import CoreGraphics

/// Codable wrapper for a 4x4 float matrix (stored column-major as 16 Floats).
struct CodableMatrix4: Codable, Sendable, Hashable {
    let values: [Float]

    init(_ m: simd_float4x4) {
        self.values = [
            m.columns.0.x, m.columns.0.y, m.columns.0.z, m.columns.0.w,
            m.columns.1.x, m.columns.1.y, m.columns.1.z, m.columns.1.w,
            m.columns.2.x, m.columns.2.y, m.columns.2.z, m.columns.2.w,
            m.columns.3.x, m.columns.3.y, m.columns.3.z, m.columns.3.w
        ]
    }

    var simd: simd_float4x4 {
        guard values.count == 16 else { return matrix_identity_float4x4 }
        return simd_float4x4(columns: (
            SIMD4(values[0], values[1], values[2], values[3]),
            SIMD4(values[4], values[5], values[6], values[7]),
            SIMD4(values[8], values[9], values[10], values[11]),
            SIMD4(values[12], values[13], values[14], values[15])
        ))
    }
}

/// Lightweight metadata for a captured camera frame + optional LiDAR depth map on disk.
struct KeyframeRecord: Codable, Sendable {
    let imageFilename: String
    let depthFilename: String?
    let width: Int
    let height: Int
    let depthWidth: Int
    let depthHeight: Int
    let encodedTransform: CodableMatrix4
    let fx: Float
    let fy: Float
    let cx: Float
    let cy: Float
    /// Normalized image sharpness score (Laplacian variance proxy, higher = sharper).
    let sharpness: Float
    /// Camera shutter exposure duration in seconds (shorter = less motion blur).
    let exposureDuration: Double

    var transform: simd_float4x4 { encodedTransform.simd }

    var position: SIMD3<Float> {
        let c = transform.columns.3
        return SIMD3(c.x, c.y, c.z)
    }

    var forward: SIMD3<Float> {
        let c = transform.columns.2
        return SIMD3(-c.x, -c.y, -c.z)
    }

    func imageURL(in folder: URL) -> URL {
        folder.appendingPathComponent(imageFilename)
    }

    func depthURL(in folder: URL) -> URL? {
        guard let depthFilename else { return nil }
        return folder.appendingPathComponent(depthFilename)
    }

    func withTransform(_ newTransform: simd_float4x4) -> KeyframeRecord {
        KeyframeRecord(
            imageFilename: imageFilename,
            depthFilename: depthFilename,
            width: width,
            height: height,
            depthWidth: depthWidth,
            depthHeight: depthHeight,
            encodedTransform: CodableMatrix4(newTransform),
            fx: fx,
            fy: fy,
            cx: cx,
            cy: cy,
            sharpness: sharpness,
            exposureDuration: exposureDuration
        )
    }

    init(
        imageFilename: String,
        depthFilename: String? = nil,
        width: Int,
        height: Int,
        depthWidth: Int = 0,
        depthHeight: Int = 0,
        encodedTransform: CodableMatrix4,
        fx: Float,
        fy: Float,
        cx: Float,
        cy: Float,
        sharpness: Float = 1.0,
        exposureDuration: Double = 0.016
    ) {
        self.imageFilename = imageFilename
        self.depthFilename = depthFilename
        self.width = width
        self.height = height
        self.depthWidth = depthWidth
        self.depthHeight = depthHeight
        self.encodedTransform = encodedTransform
        self.fx = fx
        self.fy = fy
        self.cx = cx
        self.cy = cy
        self.sharpness = sharpness
        self.exposureDuration = exposureDuration
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        imageFilename = try c.decode(String.self, forKey: .imageFilename)
        depthFilename = try c.decodeIfPresent(String.self, forKey: .depthFilename)
        width = try c.decode(Int.self, forKey: .width)
        height = try c.decode(Int.self, forKey: .height)
        depthWidth = try c.decodeIfPresent(Int.self, forKey: .depthWidth) ?? 0
        depthHeight = try c.decodeIfPresent(Int.self, forKey: .depthHeight) ?? 0
        encodedTransform = try c.decode(CodableMatrix4.self, forKey: .encodedTransform)
        fx = try c.decode(Float.self, forKey: .fx)
        fy = try c.decode(Float.self, forKey: .fy)
        cx = try c.decode(Float.self, forKey: .cx)
        cy = try c.decode(Float.self, forKey: .cy)
        sharpness = try c.decodeIfPresent(Float.self, forKey: .sharpness) ?? 1.0
        exposureDuration = try c.decodeIfPresent(Double.self, forKey: .exposureDuration) ?? 0.016
    }
}

/// Snapshot of one ARKit `ARMeshAnchor` saved to disk for reconstructing real furniture geometry.
struct CapturedMeshChunk: Codable, Sendable {
    let id: UUID
    let encodedTransform: CodableMatrix4
    let vertexCount: Int
    let faceCount: Int
    let hasClassifications: Bool
    /// Binary file containing packed float3 vertices, float3 normals, uint32 indices, and optional uint8 face classifications.
    let dataFilename: String

    var transform: simd_float4x4 { encodedTransform.simd }

    func withTransform(_ newTransform: simd_float4x4) -> CapturedMeshChunk {
        CapturedMeshChunk(
            id: id,
            encodedTransform: CodableMatrix4(newTransform),
            vertexCount: vertexCount,
            faceCount: faceCount,
            hasClassifications: hasClassifications,
            dataFilename: dataFilename
        )
    }

    func fileURL(in folder: URL) -> URL {
        folder.appendingPathComponent(dataFilename)
    }
}

/// Per-direction (45° azimuth sector) coverage quality measured during live scanning.
struct ScanSectorStatus: Equatable, Sendable {
    /// Number of crisp, steady, depth-valid keyframes aimed into this sector.
    var sharpFrames: Int = 0
    /// Cumulative seconds the camera lingered steadily (low motion/rotation) on this sector.
    var steadySeconds: Double = 0
    /// Best sharpness score observed in this sector.
    var bestSharpness: Float = 0

    /// 0 = unseen, 1 = needs more/steadier scan, 2 = solid coverage.
    var level: Int {
        if sharpFrames >= 2 && steadySeconds >= 0.8 { return 2 }
        if sharpFrames >= 1 || steadySeconds >= 0.35 { return 1 }
        return 0
    }

    var progress: Double {
        let framePart = min(1.0, Double(sharpFrames) / 2.0)
        let timePart = min(1.0, steadySeconds / 0.8)
        return framePart * 0.65 + timePart * 0.35
    }
}

/// Live in-app scan readiness report for the current room.
struct RoomScanQuality: Equatable, Sendable {
    static let sectorCount = 8
    static let requiredGreenSectors = 6
    static let requiredCoveredSectors = 7
    static let requiredSharpFrames = 14
    static let requiredSteadySeconds: Double = 8.0

    var sectors: [ScanSectorStatus] = Array(repeating: ScanSectorStatus(), count: sectorCount)
    var activeSectorIndex: Int? = nil
    var hasFloorView = false
    var hasCeilingOrUpperView = false
    var sharpFrames = 0
    var skippedBlurFrames = 0
    var skippedMotionFrames = 0
    var steadyDwellSeconds: Double = 0
    var currentHoldSeconds: Double = 0
    var isHoldingStill = false
    var needsHoldPrompt = false
    var meanSharpness: Float = 0

    var coveredSectorCount: Int {
        sectors.filter { $0.level >= 1 }.count
    }

    var greenSectorCount: Int {
        sectors.filter { $0.level >= 2 }.count
    }

    /// 0.0...1.0 aggregate quality score for the current room.
    var score: Double {
        let sectorAvg = sectors.map(\.progress).reduce(0, +) / Double(Self.sectorCount)
        let frameScore = min(1.0, Double(sharpFrames) / Double(Self.requiredSharpFrames))
        let timeScore = min(1.0, steadyDwellSeconds / Self.requiredSteadySeconds)
        let tiltBonus = (hasFloorView ? 0.5 : 0.0) + (hasCeilingOrUpperView ? 0.5 : 0.0)
        return min(1.0, sectorAvg * 0.50 + frameScore * 0.22 + timeScore * 0.18 + tiltBonus * 0.10)
    }

    var isReady: Bool {
        greenSectorCount >= Self.requiredGreenSectors &&
        coveredSectorCount >= Self.requiredCoveredSectors &&
        sharpFrames >= Self.requiredSharpFrames &&
        steadyDwellSeconds >= Self.requiredSteadySeconds &&
        hasFloorView
    }

    /// Human-readable missing items displayed in the live pill and pre-save check sheet.
    var issues: [String] {
        var list: [String] = []
        if coveredSectorCount < Self.requiredCoveredSectors || greenSectorCount < Self.requiredGreenSectors {
            let weakDirs = Self.directionNames(for: sectors.enumerated().filter { $0.element.level < 2 }.map(\.offset))
            if weakDirs.isEmpty {
                list.append("Coverage: \(greenSectorCount)/\(Self.sectorCount) directions fully sharp")
            } else {
                list.append("Scan more of: \(weakDirs.prefix(3).joined(separator: ", "))")
            }
        }
        if sharpFrames < Self.requiredSharpFrames {
            list.append("Sharp frames: \(sharpFrames)/\(Self.requiredSharpFrames) captured")
        }
        if steadyDwellSeconds < Self.requiredSteadySeconds {
            list.append(String(format: "Steady scan time: %.0fs / %.0fs needed", steadyDwellSeconds, Self.requiredSteadySeconds))
        }
        if !hasFloorView {
            list.append("Tilt down slightly to capture the floor & baseboards")
        }
        if !hasCeilingOrUpperView {
            list.append("Tilt up briefly to capture upper walls / ceiling")
        }
        if skippedBlurFrames >= 6 && skippedBlurFrames > sharpFrames / 2 {
            list.append("Motion blur detected (\(skippedBlurFrames) blurry frames skipped) — hold steadier")
        }
        return list
    }

    var nextDirectionHint: String? {
        guard !isReady else { return nil }
        if needsHoldPrompt {
            return "Hold still ~1s to sharpen this wall"
        }
        if let firstEmpty = sectors.firstIndex(where: { $0.level == 0 }) {
            return "Turn to \(Self.sectorLabel(firstEmpty))"
        }
        if let firstWeak = sectors.firstIndex(where: { $0.level == 1 }) {
            return "Rescan \(Self.sectorLabel(firstWeak)) slowly"
        }
        if !hasFloorView {
            return "Tilt down for the floor"
        }
        if !hasCeilingOrUpperView {
            return "Tilt up for upper walls"
        }
        if steadyDwellSeconds < Self.requiredSteadySeconds {
            return "Hold steady a bit longer"
        }
        return nil
    }

    static func sectorLabel(_ index: Int) -> String {
        switch ((index % sectorCount) + sectorCount) % sectorCount {
        case 0: return "Front"
        case 1: return "Front-Right"
        case 2: return "Right"
        case 3: return "Back-Right"
        case 4: return "Back"
        case 5: return "Back-Left"
        case 6: return "Left"
        case 7: return "Front-Left"
        default: return "Around"
        }
    }

    static func directionNames(for indices: [Int]) -> [String] {
        indices.map { sectorLabel($0) }
    }
}

/// Decoded RGBA bitmap + optional quantized LiDAR depth map (millimeters) used during texture baking.
struct DecodedKeyframe: Sendable {
    let pixels: [UInt8]            // RGBA8, top-left origin
    let width: Int
    let height: Int
    let depthMM: [UInt16]?         // Row-major top-left depth in mm (0 = invalid)
    let depthWidth: Int
    let depthHeight: Int
    let transform: simd_float4x4
    let inverseTransform: simd_float4x4
    let fx: Float
    let fy: Float
    let cx: Float
    let cy: Float
    let sharpness: Float
    let exposureDuration: Double

    var position: SIMD3<Float> {
        let c = transform.columns.3
        return SIMD3(c.x, c.y, c.z)
    }

    var forward: SIMD3<Float> {
        let c = transform.columns.2
        return SIMD3(-c.x, -c.y, -c.z)
    }

    /// Samples LiDAR depth (meters) at RGB pixel (u, v), returning center depth and 3x3 minimum
    /// to catch thin foreground edges (chair backs, lamps, door jambs) before they project onto walls.
    @inline(__always)
    func sampleDepthMeters(u: Float, v: Float) -> (center: Float, minNeighbor: Float)? {
        guard let depthMM, depthWidth > 0, depthHeight > 0 else { return nil }
        let dx = min(depthWidth - 1, max(0, Int((u * Float(depthWidth) / Float(width)).rounded(.down))))
        let dy = min(depthHeight - 1, max(0, Int((v * Float(depthHeight) / Float(height)).rounded(.down))))

        let centerRaw = depthMM[dy * depthWidth + dx]
        guard centerRaw > 0 else { return nil }

        var minRaw = centerRaw
        let y0 = max(0, dy - 1), y1 = min(depthHeight - 1, dy + 1)
        let x0 = max(0, dx - 1), x1 = min(depthWidth - 1, dx + 1)
        for ny in y0...y1 {
            let row = ny * depthWidth
            for nx in x0...x1 {
                let val = depthMM[row + nx]
                if val > 0 && val < minRaw { minRaw = val }
            }
        }
        return (Float(centerRaw) * 0.001, Float(minRaw) * 0.001)
    }
}

/// 2D wall segment used for live minimaps and first-person wall collision sliding.
struct WallSegment2D: Codable, Sendable, Hashable {
    let ax: Float
    let az: Float
    let bx: Float
    let bz: Float
    let minY: Float
    let maxY: Float
}

/// Walkable floor elevation zone used for multi-story or split-level eye-height adaptation.
struct FloorZone: Codable, Sendable, Hashable {
    let minX: Float
    let maxX: Float
    let minZ: Float
    let maxZ: Float
    let floorY: Float
    let story: Int

    func contains(x: Float, z: Float, margin: Float = 0.25) -> Bool {
        x >= minX - margin && x <= maxX + margin &&
        z >= minZ - margin && z <= maxZ + margin
    }
}

/// Jumpable room location extracted from RoomPlan sections or scan start positions.
struct RoomWaypoint: Codable, Identifiable, Sendable, Hashable {
    let id: UUID
    let name: String
    let x: Float
    let y: Float
    let z: Float
    let story: Int
    let yaw: Float?

    var position: SIMD3<Float> { SIMD3(x, y, z) }

    init(id: UUID, name: String, x: Float, y: Float, z: Float, story: Int, yaw: Float? = nil) {
        self.id = id
        self.name = name
        self.x = x
        self.y = y
        self.z = z
        self.story = story
        self.yaw = yaw
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        x = try c.decode(Float.self, forKey: .x)
        y = try c.decode(Float.self, forKey: .y)
        z = try c.decode(Float.self, forKey: .z)
        story = try c.decode(Int.self, forKey: .story)
        yaw = try c.decodeIfPresent(Float.self, forKey: .yaw)
    }
}

/// Metadata stored alongside each saved house scan (backward-compatible decoding).
struct HouseMetadata: Codable, Identifiable, Sendable {
    let id: UUID
    var name: String
    let createdAt: Date
    let roomCount: Int
    let startX: Float
    let startY: Float
    let startZ: Float
    let startYaw: Float
    let minX: Float
    let maxX: Float
    let minY: Float
    let maxY: Float
    let minZ: Float
    let maxZ: Float
    let waypoints: [RoomWaypoint]
    let wallSegments: [WallSegment2D]
    let floorZones: [FloorZone]
    let hasExternalTextures: Bool

    var startPosition: SIMD3<Float> { SIMD3(startX, startY, startZ) }
    var boundsCenter: SIMD3<Float> {
        SIMD3((minX + maxX) * 0.5, (minY + maxY) * 0.5, (minZ + maxZ) * 0.5)
    }
    var boundsRadius: Float {
        let dx = maxX - minX, dy = maxY - minY, dz = maxZ - minZ
        return max(2.0, sqrt(dx * dx + dy * dy + dz * dz) * 0.5)
    }

    var availableStories: [Int] {
        let fromZones = Set(floorZones.map(\.story))
        let fromWaypoints = Set(waypoints.map(\.story))
        let merged = fromZones.union(fromWaypoints).sorted()
        return merged.isEmpty ? [0] : merged
    }

    func storyForElevation(_ eyeY: Float) -> Int {
        if let zone = floorZones.min(by: { abs(($0.floorY + 1.55) - eyeY) < abs(($1.floorY + 1.55) - eyeY) }) {
            return zone.story
        }
        if let wp = waypoints.min(by: { abs($0.y - eyeY) < abs($1.y - eyeY) }) {
            return wp.story
        }
        return availableStories.first ?? 0
    }

    func wallSegments(forStory story: Int) -> [WallSegment2D] {
        let storyFloors = floorZones.filter { $0.story == story }
        guard let avgFloorY = storyFloors.isEmpty
            ? nil
            : storyFloors.map(\.floorY).reduce(0, +) / Float(storyFloors.count) else {
            return wallSegments
        }
        let targetEyeY = avgFloorY + 1.55
        let filtered = wallSegments.filter { targetEyeY >= $0.minY - 0.6 && targetEyeY <= $0.maxY + 0.6 }
        return filtered.isEmpty ? wallSegments : filtered
    }

    func nearestRoomName(to position: SIMD3<Float>) -> String? {
        guard !waypoints.isEmpty else { return nil }
        let best = waypoints.min { a, b in
            let da = simd_length_squared(SIMD3(a.x - position.x, (a.y - position.y) * 2.5, a.z - position.z))
            let db = simd_length_squared(SIMD3(b.x - position.x, (b.y - position.y) * 2.5, b.z - position.z))
            return da < db
        }
        return best?.name
    }

    init(
        id: UUID,
        name: String,
        createdAt: Date,
        roomCount: Int,
        startX: Float, startY: Float, startZ: Float,
        startYaw: Float = 0,
        minX: Float, maxX: Float,
        minY: Float, maxY: Float,
        minZ: Float, maxZ: Float,
        waypoints: [RoomWaypoint],
        wallSegments: [WallSegment2D],
        floorZones: [FloorZone] = [],
        hasExternalTextures: Bool = false
    ) {
        self.id = id
        self.name = name
        self.createdAt = createdAt
        self.roomCount = roomCount
        self.startX = startX
        self.startY = startY
        self.startZ = startZ
        self.startYaw = startYaw
        self.minX = minX
        self.maxX = maxX
        self.minY = minY
        self.maxY = maxY
        self.minZ = minZ
        self.maxZ = maxZ
        self.waypoints = waypoints
        self.wallSegments = wallSegments
        self.floorZones = floorZones
        self.hasExternalTextures = hasExternalTextures
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        createdAt = try c.decode(Date.self, forKey: .createdAt)
        roomCount = try c.decode(Int.self, forKey: .roomCount)
        startX = try c.decode(Float.self, forKey: .startX)
        startY = try c.decode(Float.self, forKey: .startY)
        startZ = try c.decode(Float.self, forKey: .startZ)
        startYaw = try c.decodeIfPresent(Float.self, forKey: .startYaw) ?? 0
        minX = try c.decode(Float.self, forKey: .minX)
        maxX = try c.decode(Float.self, forKey: .maxX)
        minY = try c.decode(Float.self, forKey: .minY)
        maxY = try c.decode(Float.self, forKey: .maxY)
        minZ = try c.decode(Float.self, forKey: .minZ)
        maxZ = try c.decode(Float.self, forKey: .maxZ)
        waypoints = try c.decode([RoomWaypoint].self, forKey: .waypoints)
        wallSegments = try c.decode([WallSegment2D].self, forKey: .wallSegments)
        floorZones = try c.decodeIfPresent([FloorZone].self, forKey: .floorZones) ?? []
        hasExternalTextures = try c.decodeIfPresent(Bool.self, forKey: .hasExternalTextures) ?? false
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

    func texturesFolderURL(for id: UUID) -> URL {
        folderURL(for: id).appendingPathComponent("textures", isDirectory: true)
    }

    func thumbnailURL(for id: UUID) -> URL {
        folderURL(for: id).appendingPathComponent("thumb.jpg")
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
