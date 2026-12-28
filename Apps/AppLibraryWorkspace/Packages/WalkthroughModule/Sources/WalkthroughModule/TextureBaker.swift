import UIKit
import SceneKit
import RoomPlan
import simd
import CoreGraphics

/// Unified wrapper so TextureBaker works identically on a merged CapturedStructure or a single CapturedRoom.
struct HouseGeometry: @unchecked Sendable {
    let walls: [CapturedRoom.Surface]
    let floors: [CapturedRoom.Surface]
    let doors: [CapturedRoom.Surface]
    let openings: [CapturedRoom.Surface]
    let windows: [CapturedRoom.Surface]
    let objects: [CapturedRoom.Object]
    let sections: [CapturedRoom.Section]

    init(structure: CapturedStructure) {
        self.walls = structure.walls
        self.floors = structure.floors
        self.doors = structure.doors
        self.openings = structure.openings
        self.windows = structure.windows
        self.objects = structure.objects
        self.sections = structure.sections
    }

    init(room: CapturedRoom) {
        self.walls = room.walls
        self.floors = room.floors
        self.doors = room.doors
        self.openings = room.openings
        self.windows = room.windows
        self.objects = room.objects
        self.sections = room.sections
    }

    init(combiningRooms rooms: [CapturedRoom]) {
        self.walls = rooms.flatMap(\.walls)
        self.floors = rooms.flatMap(\.floors)
        self.doors = rooms.flatMap(\.doors)
        self.openings = rooms.flatMap(\.openings)
        self.windows = rooms.flatMap(\.windows)
        self.objects = rooms.flatMap(\.objects)
        self.sections = rooms.flatMap(\.sections)
    }
}

/// Oriented bounding box with a world-space AABB fast-rejection guard for rapid ray occlusion.
private struct OccluderBox: Sendable {
    let ownerID: Int
    let inverse: simd_float4x4
    let half: SIMD3<Float>
    let aabbMin: SIMD3<Float>
    let aabbMax: SIMD3<Float>

    init(ownerID: Int, transform: simd_float4x4, half: SIMD3<Float>) {
        self.ownerID = ownerID
        self.inverse = transform.inverse
        self.half = half

        let c = SIMD3<Float>(transform.columns.3.x, transform.columns.3.y, transform.columns.3.z)
        let rx = abs(SIMD3<Float>(transform.columns.0.x, transform.columns.0.y, transform.columns.0.z)) * half.x
        let ry = abs(SIMD3<Float>(transform.columns.1.x, transform.columns.1.y, transform.columns.1.z)) * half.y
        let rz = abs(SIMD3<Float>(transform.columns.2.x, transform.columns.2.y, transform.columns.2.z)) * half.z
        let extent = rx + ry + rz
        self.aabbMin = c - extent
        self.aabbMax = c + extent
    }

    @inline(__always)
    func blocks(_ from: SIMD3<Float>, _ to: SIMD3<Float>, ignoringID: Int) -> Bool {
        if ownerID == ignoringID { return false }

        let segMin = simd_min(from, to)
        let segMax = simd_max(from, to)
        if segMax.x < aabbMin.x || segMin.x > aabbMax.x ||
           segMax.y < aabbMin.y || segMin.y > aabbMax.y ||
           segMax.z < aabbMin.z || segMin.z > aabbMax.z {
            return false
        }

        let a = inverse * SIMD4<Float>(from, 1)
        let b = inverse * SIMD4<Float>(to, 1)
        var near: Float = 0.015
        var far: Float = 0.985
        for k in 0..<3 {
            let d = b[k] - a[k]
            if abs(d) < 1e-6 {
                if abs(a[k]) > half[k] { return false }
                continue
            }
            let invD = 1.0 / d
            let t1 = (-half[k] - a[k]) * invD
            let t2 = (half[k] - a[k]) * invD
            near = max(near, min(t1, t2))
            far = min(far, max(t1, t2))
            if near > far { return false }
        }
        return true
    }
}

private struct CutWallPanel: Sendable {
    let wallGroupID: Int
    let transform: simd_float4x4
    let width: Float
    let height: Float
    let isCollisionWall: Bool
}

/// Manages writing baked textures directly to disk as JPEGs to keep memory & `.scn` size tiny.
private final class TextureDiskWriter: @unchecked Sendable {
    let folderURL: URL
    private let lock = NSLock()
    private var counter = 0

    init(folderURL: URL) {
        self.folderURL = folderURL
    }

    func save(_ image: UIImage) -> String? {
        guard let jpeg = image.jpegData(compressionQuality: 0.86) else { return nil }
        lock.lock()
        counter += 1
        let filename = String(format: "tex_%04d.jpg", counter)
        lock.unlock()

        let url = folderURL.appendingPathComponent(filename)
        do {
            try jpeg.write(to: url, options: .atomic)
            return filename
        } catch {
            return nil
        }
    }
}

/// Thread-safe LRU cache that streams decoded keyframes from disk with bounded memory,
/// allowing arbitrarily long multi-room scans without OOM crashes or throwing away frames.
private final class KeyframeCache: @unchecked Sendable {
    private let folderURL: URL
    private let maxCached: Int
    private let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
    private let lock = NSLock()
    private var entries: [Int: DecodedKeyframe] = [:]
    private var accessOrder: [Int] = []
    private let records: [KeyframeRecord]

    init(records: [KeyframeRecord], folderURL: URL, maxCached: Int = 40) {
        self.records = records
        self.folderURL = folderURL
        self.maxCached = max(8, maxCached)
    }

    func load(indices: [Int]) -> [DecodedKeyframe] {
        var result = [DecodedKeyframe?](repeating: nil, count: indices.count)
        result.withUnsafeMutableBufferPointer { buf in
            DispatchQueue.concurrentPerform(iterations: indices.count) { pos in
                let idx = indices[pos]
                guard idx >= 0, idx < records.count else { return }
                buf[pos] = getOrDecode(index: idx)
            }
        }
        return result.compactMap { $0 }
    }

    private func getOrDecode(index: Int) -> DecodedKeyframe? {
        lock.lock()
        if let hit = entries[index] {
            if let existingPos = accessOrder.firstIndex(of: index) {
                accessOrder.remove(at: existingPos)
            }
            accessOrder.append(index)
            lock.unlock()
            return hit
        }
        lock.unlock()

        guard let decoded = decodeSingle(records[index]) else { return nil }

        lock.lock()
        entries[index] = decoded
        if let existingPos = accessOrder.firstIndex(of: index) {
            accessOrder.remove(at: existingPos)
        }
        accessOrder.append(index)
        while accessOrder.count > maxCached {
            let evict = accessOrder.removeFirst()
            entries.removeValue(forKey: evict)
        }
        lock.unlock()
        return decoded
    }

    private func decodeSingle(_ rec: KeyframeRecord) -> DecodedKeyframe? {
        let url = rec.imageURL(in: folderURL)
        guard let data = try? Data(contentsOf: url),
              let uiImage = UIImage(data: data),
              let cgImage = uiImage.cgImage else { return nil }

        let w = rec.width
        let h = rec.height
        var pixels = [UInt8](repeating: 0, count: w * h * 4)
        let bitmapInfo = CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue

        let ok = pixels.withUnsafeMutableBytes { rawBuf -> Bool in
            guard let ctx = CGContext(
                data: rawBuf.baseAddress,
                width: w,
                height: h,
                bitsPerComponent: 8,
                bytesPerRow: w * 4,
                space: colorSpace,
                bitmapInfo: bitmapInfo
            ) else { return false }
            ctx.draw(cgImage, in: CGRect(x: 0, y: 0, width: w, height: h))
            return true
        }
        guard ok else { return nil }

        var depthMM: [UInt16]? = nil
        if let depthURL = rec.depthURL(in: folderURL),
           rec.depthWidth > 0, rec.depthHeight > 0,
           let rawDepth = try? Data(contentsOf: depthURL),
           rawDepth.count == rec.depthWidth * rec.depthHeight * MemoryLayout<UInt16>.size {
            depthMM = rawDepth.withUnsafeBytes { Array($0.bindMemory(to: UInt16.self)) }
        }

        let t = rec.transform
        return DecodedKeyframe(
            pixels: pixels,
            width: w,
            height: h,
            depthMM: depthMM,
            depthWidth: depthMM == nil ? 0 : rec.depthWidth,
            depthHeight: depthMM == nil ? 0 : rec.depthHeight,
            transform: t,
            inverseTransform: t.inverse,
            fx: rec.fx, fy: rec.fy,
            cx: rec.cx, cy: rec.cy,
            sharpness: rec.sharpness,
            exposureDuration: rec.exposureDuration
        )
    }
}

enum TextureBaker {
    static let wallTexelsPerMeter: Float = 104
    static let floorTexelsPerMeter: Float = 72
    static let ceilingTexelsPerMeter: Float = 44
    static let objectTexelsPerMeter: Float = 56
    static let maxFramesPerSurface = 20
    static let maxFramesPerLargeSurface = 28
    static let maxFramesPerObject = 22

    enum BakeError: LocalizedError {
        case noGeometry
        case noFrames
        case saveFailed

        var errorDescription: String? {
            switch self {
            case .noGeometry: return "No walls were found in the scan."
            case .noFrames: return "No camera frames were captured for texturing."
            case .saveFailed: return "Could not write the finished 3D scene to disk."
            }
        }
    }

    /// Re-attaches externally stored JPEG textures to materials named `tex_XXXX.jpg` when loading a scene.
    static func hydrateExternalTextures(in scene: SCNScene, texturesFolder: URL) {
        scene.rootNode.enumerateChildNodes { node, _ in
            guard let materials = node.geometry?.materials else { return }
            for mat in materials {
                guard let name = mat.name, name.hasPrefix("tex_") else { continue }
                let url = texturesFolder.appendingPathComponent(name)
                if let img = UIImage(contentsOfFile: url.path) {
                    mat.diffuse.contents = img
                    mat.diffuse.mipFilter = .linear
                    mat.diffuse.minificationFilter = .linear
                    mat.diffuse.magnificationFilter = .linear
                    mat.diffuse.wrapS = .clamp
                    mat.diffuse.wrapT = .clamp
                }
            }
        }
    }

    static func bakeAndSave(
        id: UUID,
        name: String,
        roomCount: Int,
        geometry: HouseGeometry,
        roomStarts: [(String, SIMD3<Float>, Float)],
        frameRecords: [KeyframeRecord],
        framesFolder: URL,
        meshChunks: [CapturedMeshChunk] = [],
        meshesFolder: URL? = nil,
        sceneOutputURL: URL,
        texturesOutputFolder: URL,
        thumbnailOutputURL: URL,
        onProgress: @Sendable (Double, String) -> Void
    ) throws -> HouseMetadata {
        guard !geometry.walls.isEmpty else { throw BakeError.noGeometry }
        guard !frameRecords.isEmpty else { throw BakeError.noFrames }

        onProgress(0.08, "Preparing \(frameRecords.count) captured views…")
        let cache = KeyframeCache(records: frameRecords, folderURL: framesFolder, maxCached: 42)
        let decodedMeshChunks: [DecodedMeshChunk]
        if let meshesFolder, !meshChunks.isEmpty {
            decodedMeshChunks = meshChunks.compactMap { MeshChunkIO.loadChunk($0, in: meshesFolder) }
        } else {
            decodedMeshChunks = []
        }

        let writer = TextureDiskWriter(folderURL: texturesOutputFolder)
        let scene = SCNScene()
        scene.background.contents = UIColor(red: 0.08, green: 0.09, blue: 0.11, alpha: 1)

        let wallsContainer = SCNNode(); wallsContainer.name = "walls"
        let floorsContainer = SCNNode(); floorsContainer.name = "floors"
        let ceilingsContainer = SCNNode(); ceilingsContainer.name = "ceilings"
        let furnitureContainer = SCNNode(); furnitureContainer.name = "furniture"

        scene.rootNode.addChildNode(wallsContainer)
        scene.rootNode.addChildNode(floorsContainer)
        scene.rootNode.addChildNode(ceilingsContainer)
        scene.rootNode.addChildNode(furnitureContainer)

        // 1. Cut openings, open doors, and interior connecting closed doors across ALL coplanar walls
        onProgress(0.14, "Cutting doorways and openings…")
        let activePassThroughGaps: [CapturedRoom.Surface] = geometry.openings + geometry.doors.filter { door in
            if case .door(let isOpen) = door.category, isOpen {
                return true
            }
            return isConnectingDoor(door, records: frameRecords)
        }

        var cutPanels: [CutWallPanel] = []
        var occluders: [OccluderBox] = []
        var collisionSegments: [WallSegment2D] = []
        var nextID = 1

        var minP = SIMD3<Float>(repeating: .greatestFiniteMagnitude)
        var maxP = SIMD3<Float>(repeating: -.greatestFiniteMagnitude)

        for wall in geometry.walls {
            let t = wall.transform
            let w = wall.dimensions.x
            let h = wall.dimensions.y
            guard w > 0.04, h > 0.04 else { continue }

            // Shared group ID for every sub-panel cut from this wall so coplanar pieces never self-occlude along seams
            let wallGroupID = nextID
            nextID += 1

            let center = xyz(t.columns.3)
            let right = xyz(t.columns.0)
            let up = xyz(t.columns.1)
            let normal = xyz(t.columns.2)

            for sx: Float in [-0.5, 0.5] {
                for sy: Float in [-0.5, 0.5] {
                    let corner = center + right * (sx * w) + up * (sy * h)
                    minP = simd_min(minP, corner)
                    maxP = simd_max(maxP, corner)
                }
            }

            let local = t.inverse
            let holes: [(x: ClosedRange<Float>, y: ClosedRange<Float>)] = activePassThroughGaps.compactMap { gap in
                let gapNormal = xyz(gap.transform.columns.2)
                guard abs(simd_dot(normal, gapNormal)) > 0.80 else { return nil }
                let c = local * gap.transform.columns.3
                let half = gap.dimensions * 0.5
                guard abs(c.z) < 0.45,
                      abs(c.x) < (w * 0.5 + half.x),
                      abs(c.y) < (h * 0.5 + half.y) else { return nil }
                return (
                    x: (c.x - half.x)...(c.x + half.x),
                    y: (c.y - half.y)...(c.y + half.y)
                )
            }

            let xs = deduplicatedSorted(
                ([-w / 2, w / 2] + holes.flatMap { [$0.x.lowerBound, $0.x.upperBound] })
                    .map { min(w / 2, max(-w / 2, $0)) }
            )
            let ys = deduplicatedSorted(
                ([-h / 2, h / 2] + holes.flatMap { [$0.y.lowerBound, $0.y.upperBound] })
                    .map { min(h / 2, max(-h / 2, $0)) }
            )

            for (x0, x1) in zip(xs, xs.dropFirst()) where (x1 - x0) > 0.05 {
                let midX = (x0 + x1) * 0.5
                let isDoorway = holes.contains {
                    $0.x.contains(midX) &&
                    $0.y.lowerBound < (-h * 0.5 + 0.65) &&
                    $0.y.upperBound > (-h * 0.5 + 1.05)
                }
                if !isDoorway {
                    let leftTouchesDoor = holes.contains { abs($0.x.upperBound - x0) < 0.04 }
                    let rightTouchesDoor = holes.contains { abs($0.x.lowerBound - x1) < 0.04 }
                    let insetL: Float = leftTouchesDoor ? 0.04 : 0
                    let insetR: Float = rightTouchesDoor ? 0.04 : 0
                    if (x1 - insetR) - (x0 + insetL) > 0.04 {
                        let pA = center + right * (x0 + insetL)
                        let pB = center + right * (x1 - insetR)
                        collisionSegments.append(WallSegment2D(
                            ax: pA.x, az: pA.z,
                            bx: pB.x, bz: pB.z,
                            minY: center.y - h * 0.5,
                            maxY: center.y + h * 0.5
                        ))
                    }
                }

                for (y0, y1) in zip(ys, ys.dropFirst()) where (y1 - y0) > 0.03 {
                    let midY = (y0 + y1) * 0.5
                    if holes.contains(where: { $0.x.contains(midX) && $0.y.contains(midY) }) {
                        continue
                    }
                    var piece = t
                    piece.columns.3 = t * SIMD4<Float>(midX, midY, 0, 1)
                    let pw = x1 - x0
                    let ph = y1 - y0

                    cutPanels.append(CutWallPanel(
                        wallGroupID: wallGroupID,
                        transform: piece,
                        width: pw,
                        height: ph,
                        isCollisionWall: !isDoorway
                    ))
                    occluders.append(OccluderBox(
                        ownerID: wallGroupID,
                        transform: piece,
                        half: SIMD3<Float>(pw * 0.5, ph * 0.5, 0.02)
                    ))
                }
            }
        }

        // Furniture occluders
        var objectIDs: [Int] = []
        for obj in geometry.objects {
            let oid = nextID; nextID += 1
            objectIDs.append(oid)
            occluders.append(OccluderBox(
                ownerID: oid,
                transform: obj.transform,
                half: simd_max(obj.dimensions * 0.5, SIMD3<Float>(repeating: 0.02))
            ))
        }

        let totalWork = max(1, cutPanels.count + max(1, geometry.floors.count) * 2 + geometry.objects.count)
        var completedWork = 0

        // 2. Bake wall panels with spatially streamed sharp views & LiDAR plane-depth refinement
        for panel in cutPanels {
            autoreleasepool {
                let frontIndices = selectRecordIndices(
                    forTransform: panel.transform,
                    width: panel.width,
                    height: panel.height,
                    flipNormal: false,
                    maxDepth: 5.5,
                    records: frameRecords,
                    limit: maxFramesPerSurface
                )
                let backIndices = selectRecordIndices(
                    forTransform: panel.transform,
                    width: panel.width,
                    height: panel.height,
                    flipNormal: true,
                    maxDepth: 5.5,
                    records: frameRecords,
                    limit: maxFramesPerSurface
                )

                let frontFrames = frontIndices.isEmpty ? [] : cache.load(indices: frontIndices)
                let backFrames = backIndices.isEmpty ? [] : cache.load(indices: backIndices)

                let frontVisible = !frontFrames.isEmpty && hasClearViews(
                    transform: panel.transform,
                    width: panel.width,
                    height: panel.height,
                    flipNormal: false,
                    frames: frontFrames,
                    occluders: occluders,
                    ignoringID: panel.wallGroupID
                )
                let backVisible = !backFrames.isEmpty && hasClearViews(
                    transform: panel.transform,
                    width: panel.width,
                    height: panel.height,
                    flipNormal: true,
                    frames: backFrames,
                    occluders: occluders,
                    ignoringID: panel.wallGroupID
                )

                let frontNormal = xyz(panel.transform.columns.2)

                if frontVisible && backVisible {
                    var frontT = panel.transform
                    frontT.columns.3 += SIMD4<Float>(frontNormal * 0.012, 0)
                    wallsContainer.addChildNode(makeBakedPlane(
                        transform: frontT, width: panel.width, height: panel.height,
                        texelsPerMeter: wallTexelsPerMeter, maxDim: 1024,
                        frames: frontFrames, occluders: occluders, ignoringID: panel.wallGroupID,
                        doubleSided: false,
                        fallbackRGB: SIMD3(216, 212, 205),
                        writer: writer,
                        refineWallDepth: true
                    ))

                    var backT = flippedTransform(panel.transform)
                    backT.columns.3 += SIMD4<Float>(-frontNormal * 0.012, 0)
                    wallsContainer.addChildNode(makeBakedPlane(
                        transform: backT, width: panel.width, height: panel.height,
                        texelsPerMeter: wallTexelsPerMeter, maxDim: 1024,
                        frames: backFrames, occluders: occluders, ignoringID: panel.wallGroupID,
                        doubleSided: false,
                        fallbackRGB: SIMD3(216, 212, 205),
                        writer: writer,
                        refineWallDepth: true
                    ))
                } else if frontVisible {
                    wallsContainer.addChildNode(makeBakedPlane(
                        transform: panel.transform, width: panel.width, height: panel.height,
                        texelsPerMeter: wallTexelsPerMeter, maxDim: 1024,
                        frames: frontFrames, occluders: occluders, ignoringID: panel.wallGroupID,
                        doubleSided: false,
                        fallbackRGB: SIMD3(216, 212, 205),
                        writer: writer,
                        refineWallDepth: true
                    ))
                } else if backVisible {
                    let backT = flippedTransform(panel.transform)
                    wallsContainer.addChildNode(makeBakedPlane(
                        transform: backT, width: panel.width, height: panel.height,
                        texelsPerMeter: wallTexelsPerMeter, maxDim: 1024,
                        frames: backFrames, occluders: occluders, ignoringID: panel.wallGroupID,
                        doubleSided: false,
                        fallbackRGB: SIMD3(216, 212, 205),
                        writer: writer,
                        refineWallDepth: true
                    ))
                } else {
                    let fallbackFrames = !frontFrames.isEmpty ? frontFrames : backFrames
                    wallsContainer.addChildNode(makeBakedPlane(
                        transform: panel.transform, width: panel.width, height: panel.height,
                        texelsPerMeter: wallTexelsPerMeter, maxDim: 256,
                        frames: fallbackFrames, occluders: occluders, ignoringID: panel.wallGroupID,
                        doubleSided: true,
                        fallbackRGB: SIMD3(216, 212, 205),
                        writer: writer
                    ))
                }
            }

            completedWork += 1
            onProgress(0.18 + 0.68 * (Double(completedWork) / Double(totalWork)), "Painting walls…")
        }

        // 3. Bake Floors & Per-Story Ceilings (streaming per-zone sharp frames)
        var floorZones: [FloorZone] = []

        if !geometry.floors.isEmpty {
            for floorSurface in geometry.floors {
                autoreleasepool {
                    let (floorNode, ceilingNode, zone) = makePolygonFloorAndCeiling(
                        surface: floorSurface,
                        walls: geometry.walls,
                        globalMaxY: maxP.y,
                        frameRecords: frameRecords,
                        cache: cache,
                        occluders: occluders,
                        writer: writer
                    )
                    if let floorNode { floorsContainer.addChildNode(floorNode) }
                    if let ceilingNode { ceilingsContainer.addChildNode(ceilingNode) }
                    if let zone { floorZones.append(zone) }
                }

                completedWork += 2
                onProgress(0.18 + 0.68 * (Double(completedWork) / Double(totalWork)), "Painting floors & ceilings…")
            }
        } else {
            autoreleasepool {
                let (floorNode, ceilingNode) = makeFallbackFloorAndCeiling(
                    minP: minP,
                    maxP: maxP,
                    frameRecords: frameRecords,
                    cache: cache,
                    occluders: occluders,
                    writer: writer
                )
                floorsContainer.addChildNode(floorNode)
                ceilingsContainer.addChildNode(ceilingNode)
                floorZones.append(FloorZone(
                    minX: minP.x, maxX: maxP.x,
                    minZ: minP.z, maxZ: maxP.z,
                    floorY: minP.y, story: 0
                ))
            }
            completedWork += 2
        }

        // 4. Reconstruct real 3D furniture meshes (ARMeshAnchor or per-object LiDAR TSDF) with box fallback
        let floorHeights = floorZones.map(\.floorY)
        let furnitureFallbackRGB = SIMD3<Float>(168, 158, 146)
        for (idx, obj) in geometry.objects.enumerated() {
            let oid = objectIDs[idx]
            autoreleasepool {
                let objIndices = selectRecordIndices(
                    forObject: obj,
                    records: frameRecords,
                    limit: maxFramesPerObject
                )
                let objFrames = objIndices.isEmpty ? [] : cache.load(indices: objIndices)

                if let meshNode = FurnitureMesher.buildObjectNode(
                    object: obj,
                    frames: objFrames,
                    meshChunks: decodedMeshChunks,
                    floorHeights: floorHeights,
                    fallbackRGB: furnitureFallbackRGB
                ) {
                    furnitureContainer.addChildNode(meshNode)
                } else {
                    let node = makeTexturedFurnitureBox(
                        object: obj,
                        ownerID: oid,
                        frames: objFrames,
                        occluders: occluders,
                        writer: writer
                    )
                    furnitureContainer.addChildNode(node)
                }
            }

            completedWork += 1
            onProgress(0.18 + 0.68 * (Double(completedWork) / Double(totalWork)), "Reconstructing furniture…")
        }

        // 5. Build Waypoints, Start Pose, Floorplan Thumbnail & Save Scene
        onProgress(0.90, "Saving walkthrough…")
        let eyeOffset: Float = 1.55

        func floorHeightNear(_ pt: SIMD3<Float>, story: Int? = nil) -> Float {
            if let story, let match = floorZones.first(where: { $0.story == story && $0.contains(x: pt.x, z: pt.z, margin: 0.6) }) {
                return match.floorY
            }
            if let match = floorZones
                .filter({ $0.contains(x: pt.x, z: pt.z, margin: 0.6) })
                .min(by: { abs($0.floorY - (pt.y - eyeOffset)) < abs($1.floorY - (pt.y - eyeOffset)) }) {
                return match.floorY
            }
            return minP.y
        }

        let startPos: SIMD3<Float>
        let startYaw: Float
        if let first = roomStarts.first {
            let fy = floorHeightNear(first.1)
            startPos = SIMD3(first.1.x, fy + eyeOffset, first.1.z)
            startYaw = first.2
        } else {
            let fy = floorHeightNear(frameRecords[0].position)
            startPos = SIMD3(frameRecords[0].position.x, fy + eyeOffset, frameRecords[0].position.z)
            let fwd = SIMD3<Float>(-frameRecords[0].transform.columns.2.x, 0, -frameRecords[0].transform.columns.2.z)
            startYaw = atan2(-fwd.x, -fwd.z)
        }

        var waypoints: [RoomWaypoint] = []
        var usedLabels: [String: Int] = [:]
        for section in geometry.sections {
            let raw = section.label.rawValue
            guard raw != "undefined", !raw.isEmpty else { continue }
            let base = HouseScanner.formatCamelCase(raw)
            let count = (usedLabels[base] ?? 0) + 1
            usedLabels[base] = count
            let display = count == 1 ? base : "\(base) \(count)"
            let fy = floorHeightNear(section.center, story: section.story)

            let nearestStartYaw = roomStarts.min {
                simd_distance($0.1, section.center) < simd_distance($1.1, section.center)
            }?.2

            waypoints.append(RoomWaypoint(
                id: UUID(),
                name: display,
                x: section.center.x,
                y: fy + eyeOffset,
                z: section.center.z,
                story: section.story,
                yaw: nearestStartYaw
            ))
        }
        if waypoints.isEmpty {
            for (idx, item) in roomStarts.enumerated() {
                let fy = floorHeightNear(item.1)
                let story = floorZones.min(by: { abs($0.floorY - fy) < abs($1.floorY - fy) })?.story ?? 0
                waypoints.append(RoomWaypoint(
                    id: UUID(),
                    name: item.0.isEmpty ? "Room \(idx + 1)" : item.0,
                    x: item.1.x,
                    y: fy + eyeOffset,
                    z: item.1.z,
                    story: story,
                    yaw: item.2
                ))
            }
        }

        let cameraNode = SCNNode()
        cameraNode.name = "camera"
        cameraNode.camera = SCNCamera()
        cameraNode.camera?.fieldOfView = 72
        cameraNode.camera?.zNear = 0.05
        cameraNode.camera?.zFar = 120
        cameraNode.simdPosition = startPos
        scene.rootNode.addChildNode(cameraNode)

        let meta = HouseMetadata(
            id: id,
            name: name,
            createdAt: Date(),
            roomCount: roomCount,
            startX: startPos.x, startY: startPos.y, startZ: startPos.z,
            startYaw: startYaw,
            minX: minP.x, maxX: maxP.x,
            minY: minP.y, maxY: maxP.y,
            minZ: minP.z, maxZ: maxP.z,
            waypoints: waypoints,
            wallSegments: collisionSegments,
            floorZones: floorZones,
            hasExternalTextures: true
        )

        let primaryStory = meta.availableStories.first ?? 0
        renderFloorplanThumbnail(
            wallSegments: meta.wallSegments(forStory: primaryStory),
            waypoints: waypoints.filter { $0.story == primaryStory },
            to: thumbnailOutputURL
        )

        let saved = scene.write(to: sceneOutputURL, options: nil, delegate: nil, progressHandler: nil)
        guard saved else { throw BakeError.saveFailed }

        return meta
    }

    // MARK: - Smart Door Detection

    private static func isConnectingDoor(_ door: CapturedRoom.Surface, records: [KeyframeRecord]) -> Bool {
        let local = door.transform.inverse
        var hasFront = false
        var hasBack = false

        for rec in records {
            let rel = local * SIMD4<Float>(rec.position, 1)
            guard abs(rel.x) < 2.2, abs(rel.y) < 1.8, abs(rel.z) < 3.0 else { continue }
            if rel.z > 0.35 { hasFront = true }
            if rel.z < -0.35 { hasBack = true }
            if hasFront && hasBack { return true }
        }
        return false
    }

    // MARK: - Spatial & Sharpness-Ranked Keyframe Selection (Bounded Memory on Long Scans)

    /// Selects the best spatially diverse, sharp, perpendicular frames seeing a rectangular surface.
    private static func selectRecordIndices(
        forTransform transform: simd_float4x4,
        width: Float,
        height: Float,
        flipNormal: Bool,
        maxDepth: Float,
        records: [KeyframeRecord],
        limit: Int
    ) -> [Int] {
        let right = xyz(transform.columns.0)
        let up = xyz(transform.columns.1)
        let normal = flipNormal ? -xyz(transform.columns.2) : xyz(transform.columns.2)
        let center = xyz(transform.columns.3)
        let halfW = width * 0.5
        let halfH = height * 0.5

        let corners: [SIMD3<Float>] = [
            center - right * halfW + up * halfH,
            center + right * halfW + up * halfH,
            center - right * halfW - up * halfH,
            center + right * halfW - up * halfH
        ]

        var scored: [(index: Int, score: Float, pos: SIMD3<Float>, fwd: SIMD3<Float>)] = []
        scored.reserveCapacity(64)

        for (i, r) in records.enumerated() {
            let rel = r.position - center
            let planeDist = simd_dot(rel, normal)
            guard planeDist > 0.08, planeDist < maxDepth else { continue }

            let clampedX = min(halfW, max(-halfW, simd_dot(rel, right)))
            let clampedY = min(halfH, max(-halfH, simd_dot(rel, up)))
            let closest = center + right * clampedX + up * clampedY
            let dist = simd_distance(r.position, closest)
            guard dist > 0.10, dist < maxDepth else { continue }

            let invT = r.transform.inverse
            let fw = Float(r.width)
            let fh = Float(r.height)
            var outNear = true, outLeft = true, outRight = true, outTop = true, outBottom = true
            for cWorld in corners {
                let c = invT * SIMD4<Float>(cWorld, 1)
                let d = -c.z
                let px = r.fx * c.x + r.cx * d
                let py = r.cy * d - r.fy * c.y
                if d >= 0.12 { outNear = false }
                if px >= 0 { outLeft = false }
                if px <= fw * d { outRight = false }
                if py >= 0 { outTop = false }
                if py <= fh * d { outBottom = false }
            }
            if outNear || outLeft || outRight || outTop || outBottom { continue }

            // Facing alignment + sharpness + short exposure + close distance
            let viewDir = (r.position - closest) / max(0.01, dist)
            let cosA = max(0.0, simd_dot(normal, viewDir))
            let sharp = max(0.4, min(2.4, r.sharpness))
            let shutterPenalty: Float = r.exposureDuration > 0.025 ? 0.65 : 1.0
            let distFactor = 1.0 / (1.0 + dist * 0.40)
            let lookAlignment = max(0.15, simd_dot(r.forward, -viewDir))
            let score = (cosA * cosA + 0.15) * lookAlignment * sharp * shutterPenalty * distFactor
            scored.append((i, score, r.position, r.forward))
        }

        guard !scored.isEmpty else { return [] }
        scored.sort { $0.score > $1.score }
        if scored.count <= limit { return scored.map(\.index) }

        // Greedy diversity selection: keeps the sharpest frames spread along long walls & floors
        var picked: [(index: Int, score: Float, pos: SIMD3<Float>, fwd: SIMD3<Float>)] = []
        picked.reserveCapacity(limit)
        var remaining = scored

        picked.append(remaining.removeFirst())
        while picked.count < limit && !remaining.isEmpty {
            var bestPickPos = 0
            var bestValue: Float = -1
            let scanCap = min(remaining.count, 80)
            for idx in 0..<scanCap {
                let cand = remaining[idx]
                var minGap: Float = .greatestFiniteMagnitude
                for p in picked {
                    let g = simd_distance(cand.pos, p.pos) + (1.0 - max(-1, min(1, simd_dot(cand.fwd, p.fwd)))) * 0.9
                    if g < minGap { minGap = g }
                }
                let val = cand.score * (0.35 + min(1.0, minGap * 1.4) * 0.65)
                if val > bestValue {
                    bestValue = val
                    bestPickPos = idx
                }
            }
            picked.append(remaining.remove(at: bestPickPos))
        }
        return picked.map(\.index)
    }

    /// Selects diverse sharp frames encircling a furniture object (preferring views with LiDAR depth).
    private static func selectRecordIndices(
        forObject obj: CapturedRoom.Object,
        records: [KeyframeRecord],
        limit: Int
    ) -> [Int] {
        let objCenter = xyz(obj.transform.columns.3)
        let objRadius = simd_length(obj.dimensions * 0.5)
        let maxDist = objRadius + 3.8

        var scored: [(index: Int, score: Float, dir: SIMD3<Float>)] = []
        for (i, r) in records.enumerated() {
            let toCam = r.position - objCenter
            let dist = simd_length(toCam)
            guard dist > 0.15, dist < maxDist else { continue }
            let dir = toCam / dist

            // Must generally point toward the object
            let aim = simd_dot(r.forward, -dir)
            guard aim > 0.35 else { continue }

            let hasDepthBonus: Float = (r.depthFilename != nil) ? 1.5 : 0.6
            let sharp = max(0.4, min(2.4, r.sharpness))
            let distW = 1.0 / (1.0 + dist * 0.35)
            let score = aim * sharp * hasDepthBonus * distW
            scored.append((i, score, dir))
        }

        guard !scored.isEmpty else { return [] }
        scored.sort { $0.score > $1.score }
        if scored.count <= limit { return scored.map(\.index) }

        // Greedy angular-spread selection so we reconstruct front, sides, back & top of furniture
        var picked: [(index: Int, score: Float, dir: SIMD3<Float>)] = []
        var remaining = scored
        picked.append(remaining.removeFirst())

        while picked.count < limit && !remaining.isEmpty {
            var bestIdx = 0
            var bestVal: Float = -1
            let scanCap = min(remaining.count, 90)
            for idx in 0..<scanCap {
                let c = remaining[idx]
                var maxDot: Float = -1
                for p in picked {
                    let d = simd_dot(c.dir, p.dir)
                    if d > maxDot { maxDot = d }
                }
                let novelty = max(0.05, 1.0 - max(0, maxDot))
                let val = c.score * (0.25 + 0.75 * novelty)
                if val > bestVal {
                    bestVal = val
                    bestIdx = idx
                }
            }
            picked.append(remaining.remove(at: bestIdx))
        }
        return picked.map(\.index)
    }

    // MARK: - Geometry Builders

    private static func configureMaterial(
        _ material: SCNMaterial,
        bakedImage: UIImage,
        fallbackRGB: SIMD3<Float>,
        doubleSided: Bool,
        writer: TextureDiskWriter
    ) {
        material.lightingModel = .constant
        material.isDoubleSided = doubleSided
        material.diffuse.mipFilter = .linear
        material.diffuse.minificationFilter = .linear
        material.diffuse.magnificationFilter = .linear
        material.diffuse.wrapS = .clamp
        material.diffuse.wrapT = .clamp

        if let filename = writer.save(bakedImage) {
            material.name = filename
            material.diffuse.contents = UIColor(
                red: CGFloat(fallbackRGB.x / 255),
                green: CGFloat(fallbackRGB.y / 255),
                blue: CGFloat(fallbackRGB.z / 255),
                alpha: 1
            )
        } else {
            material.diffuse.contents = bakedImage
        }
    }

    private static func makeBakedPlane(
        transform: simd_float4x4,
        width: Float,
        height: Float,
        texelsPerMeter: Float,
        maxDim: Int,
        frames: [DecodedKeyframe],
        occluders: [OccluderBox],
        ignoringID: Int,
        doubleSided: Bool,
        fallbackRGB: SIMD3<Float>,
        writer: TextureDiskWriter,
        isFurniture: Bool = false,
        refineWallDepth: Bool = false
    ) -> SCNNode {
        let plane = SCNPlane(width: CGFloat(width), height: CGFloat(height))
        if let material = plane.firstMaterial {
            let img = bakeTexture(
                transform: transform,
                width: width,
                height: height,
                texelsPerMeter: texelsPerMeter,
                maxDim: maxDim,
                frames: frames,
                occluders: occluders,
                ignoringID: ignoringID,
                fallbackRGB: fallbackRGB,
                isFurniture: isFurniture,
                refineWallDepth: refineWallDepth
            )
            configureMaterial(material, bakedImage: img, fallbackRGB: fallbackRGB, doubleSided: doubleSided, writer: writer)
        }
        let node = SCNNode(geometry: plane)
        node.simdTransform = transform
        return node
    }

    private static func makePolygonFloorAndCeiling(
        surface: CapturedRoom.Surface,
        walls: [CapturedRoom.Surface],
        globalMaxY: Float,
        frameRecords: [KeyframeRecord],
        cache: KeyframeCache,
        occluders: [OccluderBox],
        writer: TextureDiskWriter
    ) -> (SCNNode?, SCNNode?, FloorZone?) {
        let worldCorners: [SIMD3<Float>]
        if surface.polygonCorners.count >= 3 {
            worldCorners = surface.polygonCorners.map { corner in
                xyz(surface.transform * SIMD4<Float>(corner.x, corner.y, corner.z, 1))
            }
        } else {
            let hx = surface.dimensions.x * 0.5
            let hy = surface.dimensions.y * 0.5
            worldCorners = [
                SIMD3(-hx, -hy, 0), SIMD3(hx, -hy, 0),
                SIMD3(hx, hy, 0), SIMD3(-hx, hy, 0)
            ].map { xyz(surface.transform * SIMD4<Float>($0, 1)) }
        }

        guard worldCorners.count >= 3 else { return (nil, nil, nil) }

        let floorY = worldCorners.map(\.y).reduce(0, +) / Float(worldCorners.count)

        let axisX = SIMD3<Float>(1, 0, 0)
        let axisY = SIMD3<Float>(0, 0, -1)
        let floorNormal = SIMD3<Float>(0, 1, 0)

        var pts2D = worldCorners.map { SIMD2<Float>(simd_dot($0, axisX), simd_dot($0, axisY)) }
        if signedArea(pts2D) < 0 { pts2D.reverse() }

        guard let indices = triangulatePolygon(pts2D), !indices.isEmpty else { return (nil, nil, nil) }

        var min2 = SIMD2<Float>(repeating: .greatestFiniteMagnitude)
        var max2 = SIMD2<Float>(repeating: -.greatestFiniteMagnitude)
        for p in pts2D {
            min2 = simd_min(min2, p)
            max2 = simd_max(max2, p)
        }

        let minWorldX = min2.x, maxWorldX = max2.x
        let minWorldZ = -max2.y, maxWorldZ = -min2.y

        let localWallTops: [Float] = walls.compactMap { wall in
            let c = xyz(wall.transform.columns.3)
            let h = wall.dimensions.y
            let wallBottom = c.y - h * 0.5
            let wallTop = c.y + h * 0.5
            guard abs(wallBottom - floorY) < 0.75,
                  wallTop > floorY + 1.5,
                  c.x >= minWorldX - 1.2 && c.x <= maxWorldX + 1.2,
                  c.z >= minWorldZ - 1.2 && c.z <= maxWorldZ + 1.2 else { return nil }
            return wallTop
        }
        let ceilingY: Float
        if !localWallTops.isEmpty {
            let sortedTops = localWallTops.sorted()
            ceilingY = sortedTops[min(sortedTops.count - 1, Int(Float(sortedTops.count) * 0.75))]
        } else {
            ceilingY = min(globalMaxY, floorY + 2.65)
        }

        let w = max(0.2, max2.x - min2.x)
        let h = max(0.2, max2.y - min2.y)
        let cx2 = (min2.x + max2.x) * 0.5
        let cy2 = (min2.y + max2.y) * 0.5

        let floorCenter = axisX * cx2 + axisY * cy2 + floorNormal * floorY
        let floorTransform = simd_float4x4(columns: (
            SIMD4<Float>(axisX, 0),
            SIMD4<Float>(axisY, 0),
            SIMD4<Float>(floorNormal, 0),
            SIMD4<Float>(floorCenter, 1)
        ))

        let floorVertices = pts2D.map { SCNVector3($0.x, floorY, -$0.y) }
        let floorUVs = pts2D.map {
            CGPoint(x: CGFloat(($0.x - min2.x) / w), y: CGFloat(1.0 - ($0.y - min2.y) / h))
        }
        let floorNormals = [SCNVector3](repeating: SCNVector3(0, 1, 0), count: pts2D.count)
        let floorGeo = buildPolygonGeometry(
            vertices: floorVertices,
            normals: floorNormals,
            uvs: floorUVs,
            indices: indices
        )
        if let mat = floorGeo.firstMaterial {
            let floorIndices = selectRecordIndices(
                forTransform: floorTransform,
                width: w,
                height: h,
                flipNormal: false,
                maxDepth: 6.0,
                records: frameRecords,
                limit: maxFramesPerLargeSurface
            )
            let floorFrames = floorIndices.isEmpty ? [] : cache.load(indices: floorIndices)
            let img = bakeTexture(
                transform: floorTransform,
                width: w,
                height: h,
                texelsPerMeter: floorTexelsPerMeter,
                maxDim: 1024,
                frames: floorFrames,
                occluders: occluders,
                ignoringID: -1,
                fallbackRGB: SIMD3(172, 162, 148)
            )
            configureMaterial(mat, bakedImage: img, fallbackRGB: SIMD3(172, 162, 148), doubleSided: false, writer: writer)
        }
        let floorNode = SCNNode(geometry: floorGeo)
        floorNode.name = "floor_poly"

        let ceilAxisX = SIMD3<Float>(1, 0, 0)
        let ceilAxisY = SIMD3<Float>(0, 0, 1)
        let ceilNormal = SIMD3<Float>(0, -1, 0)
        let ceilCenter = SIMD3<Float>(cx2, ceilingY, -cy2)
        let ceilTransform = simd_float4x4(columns: (
            SIMD4<Float>(ceilAxisX, 0),
            SIMD4<Float>(ceilAxisY, 0),
            SIMD4<Float>(ceilNormal, 0),
            SIMD4<Float>(ceilCenter, 1)
        ))

        let ceilVertices = pts2D.map { SCNVector3($0.x, ceilingY, -$0.y) }
        var ceilIndices: [Int32] = []
        ceilIndices.reserveCapacity(indices.count)
        for i in stride(from: 0, to: indices.count, by: 3) {
            ceilIndices.append(indices[i])
            ceilIndices.append(indices[i + 2])
            ceilIndices.append(indices[i + 1])
        }
        let ceilUVs = pts2D.map {
            CGPoint(x: CGFloat(($0.x - min2.x) / w), y: CGFloat(($0.y - min2.y) / h))
        }
        let ceilNormals = [SCNVector3](repeating: SCNVector3(0, -1, 0), count: pts2D.count)
        let ceilGeo = buildPolygonGeometry(
            vertices: ceilVertices,
            normals: ceilNormals,
            uvs: ceilUVs,
            indices: ceilIndices
        )
        if let mat = ceilGeo.firstMaterial {
            let ceilFrameIndices = selectRecordIndices(
                forTransform: ceilTransform,
                width: w,
                height: h,
                flipNormal: false,
                maxDepth: 6.0,
                records: frameRecords,
                limit: maxFramesPerLargeSurface
            )
            let ceilFrames = ceilFrameIndices.isEmpty ? [] : cache.load(indices: ceilFrameIndices)
            let img = bakeTexture(
                transform: ceilTransform,
                width: w,
                height: h,
                texelsPerMeter: ceilingTexelsPerMeter,
                maxDim: 512,
                frames: ceilFrames,
                occluders: occluders,
                ignoringID: -1,
                fallbackRGB: SIMD3(234, 234, 232)
            )
            configureMaterial(mat, bakedImage: img, fallbackRGB: SIMD3(234, 234, 232), doubleSided: false, writer: writer)
        }
        let ceilNode = SCNNode(geometry: ceilGeo)
        ceilNode.name = "ceiling_poly"

        let zone = FloorZone(
            minX: minWorldX, maxX: maxWorldX,
            minZ: minWorldZ, maxZ: maxWorldZ,
            floorY: floorY, story: surface.story
        )
        return (floorNode, ceilNode, zone)
    }

    private static func makeFallbackFloorAndCeiling(
        minP: SIMD3<Float>,
        maxP: SIMD3<Float>,
        frameRecords: [KeyframeRecord],
        cache: KeyframeCache,
        occluders: [OccluderBox],
        writer: TextureDiskWriter
    ) -> (SCNNode, SCNNode) {
        let center = (minP + maxP) * 0.5
        let w = max(1.0, maxP.x - minP.x)
        let d = max(1.0, maxP.z - minP.z)

        let floorTransform = simd_float4x4(columns: (
            SIMD4<Float>(1, 0, 0, 0),
            SIMD4<Float>(0, 0, -1, 0),
            SIMD4<Float>(0, 1, 0, 0),
            SIMD4<Float>(center.x, minP.y, center.z, 1)
        ))
        let floorIdx = selectRecordIndices(
            forTransform: floorTransform,
            width: w, height: d,
            flipNormal: false, maxDepth: 6.0,
            records: frameRecords, limit: maxFramesPerLargeSurface
        )
        let floorNode = makeBakedPlane(
            transform: floorTransform,
            width: w,
            height: d,
            texelsPerMeter: floorTexelsPerMeter,
            maxDim: 1024,
            frames: floorIdx.isEmpty ? [] : cache.load(indices: floorIdx),
            occluders: occluders,
            ignoringID: -1,
            doubleSided: false,
            fallbackRGB: SIMD3(172, 162, 148),
            writer: writer
        )
        floorNode.name = "floor_poly"

        let ceilTransform = simd_float4x4(columns: (
            SIMD4<Float>(1, 0, 0, 0),
            SIMD4<Float>(0, 0, 1, 0),
            SIMD4<Float>(0, -1, 0, 0),
            SIMD4<Float>(center.x, maxP.y, center.z, 1)
        ))
        let ceilIdx = selectRecordIndices(
            forTransform: ceilTransform,
            width: w, height: d,
            flipNormal: false, maxDepth: 6.0,
            records: frameRecords, limit: maxFramesPerLargeSurface
        )
        let ceilNode = makeBakedPlane(
            transform: ceilTransform,
            width: w,
            height: d,
            texelsPerMeter: ceilingTexelsPerMeter,
            maxDim: 512,
            frames: ceilIdx.isEmpty ? [] : cache.load(indices: ceilIdx),
            occluders: occluders,
            ignoringID: -1,
            doubleSided: false,
            fallbackRGB: SIMD3(234, 234, 232),
            writer: writer
        )
        ceilNode.name = "ceiling_poly"

        return (floorNode, ceilNode)
    }

    private static func makeTexturedFurnitureBox(
        object: CapturedRoom.Object,
        ownerID: Int,
        frames: [DecodedKeyframe],
        occluders: [OccluderBox],
        writer: TextureDiskWriter
    ) -> SCNNode {
        let dx = max(0.05, object.dimensions.x)
        let dy = max(0.05, object.dimensions.y)
        let dz = max(0.05, object.dimensions.z)
        let box = SCNBox(width: CGFloat(dx), height: CGFloat(dy), length: CGFloat(dz), chamferRadius: 0.01)

        let t = object.transform
        let right = xyz(t.columns.0)
        let up = xyz(t.columns.1)
        let fwd = xyz(t.columns.2)
        let center = xyz(t.columns.3)
        let fallback = SIMD3<Float>(168, 158, 146)

        // SCNBox material order: [+Z, +X, -Z, -X, +Y, -Y]
        let faceSpecs: [(r: SIMD3<Float>, u: SIMD3<Float>, n: SIMD3<Float>, offset: SIMD3<Float>, w: Float, h: Float, bake: Bool)] = [
            (right, up, fwd, fwd * (dz * 0.5), dx, dy, true),
            (-fwd, up, right, right * (dx * 0.5), dz, dy, true),
            (-right, up, -fwd, -fwd * (dz * 0.5), dx, dy, true),
            (fwd, up, -right, -right * (dx * 0.5), dz, dy, true),
            (right, -fwd, up, up * (dy * 0.5), dx, dz, true),
            (right, fwd, -up, -up * (dy * 0.5), dx, dz, false)
        ]

        box.materials = faceSpecs.map { spec in
            let mat = SCNMaterial()
            if spec.bake {
                let faceT = simd_float4x4(columns: (
                    SIMD4<Float>(spec.r, 0),
                    SIMD4<Float>(spec.u, 0),
                    SIMD4<Float>(spec.n, 0),
                    SIMD4<Float>(center + spec.offset, 1)
                ))
                let img = bakeTexture(
                    transform: faceT,
                    width: spec.w,
                    height: spec.h,
                    texelsPerMeter: objectTexelsPerMeter,
                    maxDim: 384,
                    frames: frames,
                    occluders: occluders,
                    ignoringID: ownerID,
                    fallbackRGB: fallback,
                    isFurniture: true
                )
                configureMaterial(mat, bakedImage: img, fallbackRGB: fallback, doubleSided: false, writer: writer)
            } else {
                mat.lightingModel = .constant
                mat.diffuse.contents = UIColor(
                    red: CGFloat(fallback.x / 255),
                    green: CGFloat(fallback.y / 255),
                    blue: CGFloat(fallback.z / 255),
                    alpha: 1
                )
            }
            return mat
        }

        let node = SCNNode(geometry: box)
        node.simdTransform = t
        return node
    }

    private static func buildPolygonGeometry(
        vertices: [SCNVector3],
        normals: [SCNVector3],
        uvs: [CGPoint],
        indices: [Int32]
    ) -> SCNGeometry {
        let vertexSource = SCNGeometrySource(vertices: vertices)
        let normalSource = SCNGeometrySource(normals: normals)
        let uvSource = SCNGeometrySource(textureCoordinates: uvs)
        let element = SCNGeometryElement(indices: indices, primitiveType: .triangles)
        return SCNGeometry(sources: [vertexSource, normalSource, uvSource], elements: [element])
    }

    // MARK: - Depth-Checked, Parallax-Free Texture Baking & Clean Inpainting

    private static func hasClearViews(
        transform: simd_float4x4,
        width: Float,
        height: Float,
        flipNormal: Bool,
        frames: [DecodedKeyframe],
        occluders: [OccluderBox],
        ignoringID: Int
    ) -> Bool {
        let right = xyz(transform.columns.0)
        let up = xyz(transform.columns.1)
        let normal = flipNormal ? -xyz(transform.columns.2) : xyz(transform.columns.2)
        let center = xyz(transform.columns.3)

        let offsets: [(Float, Float)] = [
            (0, 0),
            (-0.35, 0.25), (0.35, 0.25),
            (-0.35, -0.25), (0.35, -0.25)
        ]

        for (ox, oy) in offsets {
            let pt = center + right * (ox * width) + up * (oy * height)
            for frame in frames {
                let toCam = frame.position - pt
                let dist = simd_length(toCam)
                guard dist > 0.15, dist < 8.5 else { continue }
                guard simd_dot(normal, toCam / dist) > 0.20 else { continue }

                let camPt = frame.inverseTransform * SIMD4<Float>(pt, 1)
                let depth = -camPt.z
                guard depth > 0.12 else { continue }
                let u = frame.fx * (camPt.x / depth) + frame.cx
                let v = frame.cy - frame.fy * (camPt.y / depth)
                guard u >= 0, u < Float(frame.width), v >= 0, v < Float(frame.height) else { continue }

                if let z = frame.sampleDepthMeters(u: u, v: v) {
                    let fgTol = max(0.18, depth * 0.06)
                    if z.minNeighbor < depth - fgTol { continue }
                }

                if !occluders.contains(where: { $0.blocks(pt, frame.position, ignoringID: ignoringID) }) {
                    return true
                }
            }
        }
        return false
    }

    /// Estimates the median signed depth offset (along the wall normal) between RoomPlan's beautified
    /// wall plane and actual LiDAR measurements so textured features don't smear or double-expose.
    private static func estimatePlaneDepthOffset(
        transform: simd_float4x4,
        width: Float,
        height: Float,
        frames: [DecodedKeyframe]
    ) -> Float {
        let right = xyz(transform.columns.0)
        let up = xyz(transform.columns.1)
        let normal = xyz(transform.columns.2)
        let center = xyz(transform.columns.3)

        var residuals: [Float] = []
        residuals.reserveCapacity(120)

        let gridOffsets: [Float] = [-0.34, -0.17, 0.0, 0.17, 0.34]
        for oy in gridOffsets {
            for ox in gridOffsets {
                let pt = center + right * (ox * width) + up * (oy * height)
                for frame in frames {
                    let toCam = frame.position - pt
                    let dist = simd_length(toCam)
                    guard dist > 0.35, dist < 4.2 else { continue }
                    let cosA = simd_dot(normal, toCam / dist)
                    guard cosA > 0.55 else { continue }

                    let camPt = frame.inverseTransform * SIMD4<Float>(pt, 1)
                    let depth = -camPt.z
                    guard depth > 0.35 else { continue }

                    let u = frame.fx * (camPt.x / depth) + frame.cx
                    let v = frame.cy - frame.fy * (camPt.y / depth)
                    guard u >= 12, u < Float(frame.width) - 13,
                          v >= 12, v < Float(frame.height) - 13 else { continue }

                    guard let z = frame.sampleDepthMeters(u: u, v: v) else { continue }
                    let signedDelta = (depth - z.center) / cosA
                    if abs(signedDelta) <= 0.18 {
                        residuals.append(signedDelta)
                    }
                }
            }
        }

        guard residuals.count >= 6 else { return 0 }
        residuals.sort()
        let q1 = residuals[residuals.count / 4]
        let q3 = residuals[(residuals.count * 3) / 4]
        // Reject cluttered walls (e.g. bookshelves/curtains) where depth spread is large
        guard (q3 - q1) < 0.09 else { return 0 }
        let median = residuals[residuals.count / 2]
        return max(-0.10, min(0.10, median))
    }

    private static func bakeTexture(
        transform: simd_float4x4,
        width: Float,
        height: Float,
        texelsPerMeter: Float,
        maxDim: Int,
        frames: [DecodedKeyframe],
        occluders: [OccluderBox],
        ignoringID: Int,
        fallbackRGB: SIMD3<Float>,
        isFurniture: Bool = false,
        refineWallDepth: Bool = false
    ) -> UIImage {
        let texW = min(maxDim, max(8, Int((width * texelsPerMeter).rounded())))
        let texH = min(maxDim, max(8, Int((height * texelsPerMeter).rounded())))

        let right = xyz(transform.columns.0)
        let up = xyz(transform.columns.1)
        let normal = xyz(transform.columns.2)

        // Shift only the projection sampling plane to match actual LiDAR depth (eliminates parallax smear)
        let depthOffset: Float = refineWallDepth
            ? estimatePlaneDepthOffset(transform: transform, width: width, height: height, frames: frames)
            : 0
        let center = xyz(transform.columns.3) + normal * depthOffset
        let halfW = width * 0.5
        let halfH = height * 0.5

        let maxProjDepth: Float = isFurniture ? 3.8 : 5.5
        // Tighter facing cutoffs eliminate grazing-angle horizontal streak smearing
        let minStrictFacing: Float = isFurniture ? 0.50 : 0.48
        let minFallbackFacing: Float = 0.34

        let corners: [SIMD3<Float>] = [
            center - right * halfW + up * halfH,
            center + right * halfW + up * halfH,
            center - right * halfW - up * halfH,
            center + right * halfW - up * halfH
        ]

        // Exact per-surface frustum & closest-point distance culling
        let candidateFrames: [DecodedKeyframe] = frames.filter { f in
            let rel = f.position - center
            let planeDist = simd_dot(rel, normal)
            guard planeDist > 0.08, planeDist < maxProjDepth else { return false }

            let clampedX = min(halfW, max(-halfW, simd_dot(rel, right)))
            let clampedY = min(halfH, max(-halfH, simd_dot(rel, up)))
            let closest = center + right * clampedX + up * clampedY
            guard simd_distance(f.position, closest) < maxProjDepth else { return false }

            let fw = Float(f.width)
            let fh = Float(f.height)
            var outNear = true, outLeft = true, outRight = true, outTop = true, outBottom = true
            for cWorld in corners {
                let c = f.inverseTransform * SIMD4<Float>(cWorld, 1)
                let d = -c.z
                let px = f.fx * c.x + f.cx * d
                let py = f.cy * d - f.fy * c.y
                if d >= 0.12 { outNear = false }
                if px >= 0 { outLeft = false }
                if px <= fw * d { outRight = false }
                if py >= 0 { outTop = false }
                if py <= fh * d { outBottom = false }
            }
            return !(outNear || outLeft || outRight || outTop || outBottom)
        }

        struct ViewCandidate {
            var frameIndex: Int
            var score: Float
            var u: Float
            var v: Float
            var viewDir: SIMD3<Float>
        }

        // Compute dominant view index per 8x8 tile so neighboring pixels share the same view (zero patchwork smear)
        let tileSize = 8
        let tilesX = max(1, (texW + tileSize - 1) / tileSize)
        let tilesY = max(1, (texH + tileSize - 1) / tileSize)
        var tileDominantFrame = [Int](repeating: -1, count: tilesX * tilesY)

        if !candidateFrames.isEmpty {
            for ty in 0..<tilesY {
                let py = min(texH - 1, ty * tileSize + tileSize / 2)
                let localY = (0.5 - (Float(py) + 0.5) / Float(texH)) * height
                for tx in 0..<tilesX {
                    let px = min(texW - 1, tx * tileSize + tileSize / 2)
                    let localX = ((Float(px) + 0.5) / Float(texW) - 0.5) * width
                    let pt = center + right * localX + up * localY
                    var bestFI = -1
                    var bestScore: Float = 0

                    for fi in candidateFrames.indices {
                        let frame = candidateFrames[fi]
                        let toCam = frame.position - pt
                        let distSq = simd_length_squared(toCam)
                        guard distSq > 0.04, distSq < maxProjDepth * maxProjDepth else { continue }
                        let dist = sqrt(distSq)
                        let cosA = simd_dot(normal, toCam / dist)
                        guard cosA >= minStrictFacing else { continue }
                        let camPt = frame.inverseTransform * SIMD4<Float>(pt, 1)
                        let depth = -camPt.z
                        guard depth >= 0.14, depth <= maxProjDepth else { continue }
                        let fw = Float(frame.width), fh = Float(frame.height)
                        let u = frame.fx * (camPt.x / depth) + frame.cx
                        let v = frame.cy - frame.fy * (camPt.y / depth)
                        let mx = fw * 0.05, my = fh * 0.05
                        guard u >= mx, u < fw - 1 - mx, v >= my, v < fh - 1 - my else { continue }
                        let edgeNorm = max(abs(u - frame.cx) / max(1, min(frame.cx, fw - frame.cx)),
                                           abs(v - frame.cy) / max(1, min(frame.cy, fh - frame.cy)))
                        let edgeW = max(0.05, 1.0 - edgeNorm * edgeNorm)
                        let sharp = max(0.45, min(2.2, frame.sharpness))
                        let shutterW: Float = frame.exposureDuration > 0.025 ? 0.65 : 1.0
                        let distF = 1.0 / (1.0 + dist * 0.45)
                        let s = (cosA * cosA * cosA * cosA) * edgeW * sharp * shutterW * distF * distF
                        if s > bestScore {
                            if let z = frame.sampleDepthMeters(u: u, v: v) {
                                let fgTol = max(0.12, depth * 0.04)
                                let bgTol = isFurniture ? max(0.16, depth * 0.055) : max(0.24, depth * 0.075)
                                if z.minNeighbor < depth - fgTol || z.center > depth + bgTol { continue }
                            }
                            if occluders.contains(where: { $0.blocks(pt, frame.position, ignoringID: ignoringID) }) { continue }
                            bestScore = s
                            bestFI = fi
                        }
                    }
                    tileDominantFrame[ty * tilesX + tx] = bestFI
                }
            }
        }

        let count = texW * texH
        var rgb = [SIMD3<Float>](repeating: .zero, count: count)
        var valid = [Bool](repeating: false, count: count)

        if !candidateFrames.isEmpty {
            rgb.withUnsafeMutableBufferPointer { rgbBuf in
                valid.withUnsafeMutableBufferPointer { validBuf in
                    DispatchQueue.concurrentPerform(iterations: texH) { py in
                        let localY = (0.5 - (Float(py) + 0.5) / Float(texH)) * height
                        let rowBase = center + up * localY
                        let ty = min(tilesY - 1, py / tileSize)

                        var strictCandidates: [ViewCandidate] = []
                        strictCandidates.reserveCapacity(10)

                        for px in 0..<texW {
                            let localX = ((Float(px) + 0.5) / Float(texW) - 0.5) * width
                            let worldPt = rowBase + right * localX
                            let preferredFI = tileDominantFrame[ty * tilesX + min(tilesX - 1, px / tileSize)]

                            strictCandidates.removeAll(keepingCapacity: true)
                            var bestStrictScore: Float = 0
                            var fallbackBest: ViewCandidate? = nil

                            for fi in candidateFrames.indices {
                                let frame = candidateFrames[fi]
                                let toCam = frame.position - worldPt
                                let distSq = simd_length_squared(toCam)
                                guard distSq > 0.0225, distSq < maxProjDepth * maxProjDepth else { continue }
                                let dist = sqrt(distSq)
                                let viewDir = toCam / dist
                                let cosA = simd_dot(normal, viewDir)
                                guard cosA >= minFallbackFacing else { continue }

                                let camPt = frame.inverseTransform * SIMD4<Float>(worldPt, 1)
                                let depth = -camPt.z
                                guard depth >= 0.12, depth <= maxProjDepth else { continue }

                                let fw = Float(frame.width)
                                let fh = Float(frame.height)
                                let u = frame.fx * (camPt.x / depth) + frame.cx
                                let v = frame.cy - frame.fy * (camPt.y / depth)

                                // Crop outer 5% border where wide-angle lens distortion & vignetting are strongest
                                let marginX = fw * 0.05
                                let marginY = fh * 0.05
                                guard u >= marginX, u < fw - 1 - marginX,
                                      v >= marginY, v < fh - 1 - marginY else { continue }

                                let halfU = max(1, min(frame.cx, fw - frame.cx))
                                let halfV = max(1, min(frame.cy, fh - frame.cy))
                                let edgeNorm = max(abs(u - frame.cx) / halfU, abs(v - frame.cy) / halfV)
                                let edgeWeight = max(0.0, 1.0 - edgeNorm * edgeNorm)
                                guard edgeWeight > 0.05 else { continue }

                                let distFactor = 1.0 / (1.0 + dist * 0.45)
                                let sharp = max(0.45, min(2.2, frame.sharpness))
                                let shutterW: Float = frame.exposureDuration > 0.025 ? 0.65 : 1.0
                                let tileBonus: Float = (fi == preferredFI) ? 1.38 : 1.0
                                let score = (cosA * cosA * cosA * cosA) * edgeWeight * sharp * shutterW * distFactor * distFactor * tileBonus
                                guard score > 1e-6 else { continue }

                                let isStrict = cosA >= minStrictFacing
                                if isStrict {
                                    if bestStrictScore > 0 && score < bestStrictScore * 0.55 { continue }
                                } else {
                                    if bestStrictScore > 0 { continue }
                                    if let fb = fallbackBest, score <= fb.score { continue }
                                }

                                // 1. O(1) LiDAR depth consistency check
                                if let z = frame.sampleDepthMeters(u: u, v: v) {
                                    let fgTol = max(0.12, depth * 0.04)
                                    if z.minNeighbor < depth - fgTol { continue }

                                    let bgTol = isFurniture ? max(0.16, depth * 0.055) : max(0.24, depth * 0.075)
                                    if z.center > depth + bgTol { continue }
                                }

                                // 2. Geometric occluder fallback
                                if occluders.contains(where: { $0.blocks(worldPt, frame.position, ignoringID: ignoringID) }) {
                                    continue
                                }

                                let cand = ViewCandidate(frameIndex: fi, score: score, u: u, v: v, viewDir: viewDir)
                                if isStrict {
                                    strictCandidates.append(cand)
                                    if score > bestStrictScore { bestStrictScore = score }
                                } else {
                                    fallbackBest = cand
                                }
                            }

                            let idx = py * texW + px
                            if !strictCandidates.isEmpty {
                                // Anti-ghost dominant-view blend: only blend secondary views within ~8° (dot > 0.990)
                                // whose color agrees closely with the sharpest best view.
                                var bestIdx = 0
                                for i in 1..<strictCandidates.count where strictCandidates[i].score > strictCandidates[bestIdx].score {
                                    bestIdx = i
                                }
                                let best = strictCandidates[bestIdx]
                                let bestColor = sampleBilinear(frame: candidateFrames[best.frameIndex], u: best.u, v: best.v)
                                let minBlendScore = best.score * 0.72

                                var accumColor = bestColor * best.score
                                var accumWeight = best.score

                                for i in strictCandidates.indices where i != bestIdx {
                                    let c = strictCandidates[i]
                                    guard c.score >= minBlendScore,
                                          simd_dot(c.viewDir, best.viewDir) > 0.990 else { continue }
                                    let col = sampleBilinear(frame: candidateFrames[c.frameIndex], u: c.u, v: c.v)
                                    let colorDiff = abs(col.x - bestColor.x) + abs(col.y - bestColor.y) + abs(col.z - bestColor.z)
                                    guard colorDiff < 72 else { continue }
                                    accumColor += col * c.score
                                    accumWeight += c.score
                                    break
                                }

                                rgbBuf[idx] = accumColor / accumWeight
                                validBuf[idx] = true
                            } else if let fb = fallbackBest {
                                rgbBuf[idx] = sampleBilinear(frame: candidateFrames[fb.frameIndex], u: fb.u, v: fb.v)
                                validBuf[idx] = true
                            }
                        }
                    }
                }
            }
        }

        let surfaceFallback = computeTrimmedSurfaceTone(rgb: rgb, valid: valid, fallbackRGB: fallbackRGB)
        inpaintMissingTexels(
            rgb: &rgb,
            valid: &valid,
            width: texW,
            height: texH,
            surfaceTone: surfaceFallback,
            maxPasses: 2
        )

        var rgba = [UInt8](repeating: 255, count: count * 4)
        for i in 0..<count {
            let c = valid[i] ? rgb[i] : surfaceFallback
            let base = i * 4
            rgba[base] = UInt8(min(255, max(0, Int(c.x.rounded()))))
            rgba[base + 1] = UInt8(min(255, max(0, Int(c.y.rounded()))))
            rgba[base + 2] = UInt8(min(255, max(0, Int(c.z.rounded()))))
        }

        return makeUIImage(rgba: rgba, width: texW, height: texH) ?? UIColorImage(surfaceFallback)
    }

    /// Computes a robust trimmed mean (middle 70% by luminance) so dark shadows and bright windows don't tint filled regions.
    private static func computeTrimmedSurfaceTone(
        rgb: [SIMD3<Float>],
        valid: [Bool],
        fallbackRGB: SIMD3<Float>
    ) -> SIMD3<Float> {
        var samples: [(Float, SIMD3<Float>)] = []
        samples.reserveCapacity(valid.count / 2)
        for i in 0..<valid.count where valid[i] {
            let c = rgb[i]
            let luma = 0.299 * c.x + 0.587 * c.y + 0.114 * c.z
            samples.append((luma, c))
        }
        guard !samples.isEmpty else { return fallbackRGB }
        samples.sort { $0.0 < $1.0 }
        let lo = samples.count * 15 / 100
        let hi = max(lo + 1, samples.count * 85 / 100)
        var sum = SIMD3<Float>.zero
        for i in lo..<hi { sum += samples[i].1 }
        return sum / Float(hi - lo)
    }

    @inline(__always)
    private static func sampleBilinear(frame: DecodedKeyframe, u: Float, v: Float) -> SIMD3<Float> {
        let x0 = Int(floor(u))
        let y0 = Int(floor(v))
        let x1 = min(frame.width - 1, x0 + 1)
        let y1 = min(frame.height - 1, y0 + 1)
        let tx = u - Float(x0)
        let ty = v - Float(y0)

        @inline(__always)
        func pixel(_ x: Int, _ y: Int) -> SIMD3<Float> {
            let i = (y * frame.width + x) * 4
            return SIMD3<Float>(
                Float(frame.pixels[i]),
                Float(frame.pixels[i + 1]),
                Float(frame.pixels[i + 2])
            )
        }

        let top = simd_mix(pixel(x0, y0), pixel(x1, y0), SIMD3<Float>(repeating: tx))
        let bot = simd_mix(pixel(x0, y1), pixel(x1, y1), SIMD3<Float>(repeating: tx))
        return simd_mix(top, bot, SIMD3<Float>(repeating: ty))
    }

    /// Gently feathers unseen borders into the clean surface tone over 4 passes instead of smearing edges 32px outward.
    private static func inpaintMissingTexels(
        rgb: inout [SIMD3<Float>],
        valid: inout [Bool],
        width: Int,
        height: Int,
        surfaceTone: SIMD3<Float>,
        maxPasses: Int
    ) {
        var nextRGB = rgb
        var nextValid = valid

        for pass in 0..<maxPasses {
            let blendToTone = Float(pass + 1) / Float(maxPasses + 1)
            var anyFilled = false
            for y in 0..<height {
                let rowStart = y * width
                for x in 0..<width {
                    let idx = rowStart + x
                    if valid[idx] {
                        nextRGB[idx] = rgb[idx]
                        nextValid[idx] = true
                        continue
                    }

                    var sum = SIMD3<Float>.zero
                    var hits: Float = 0
                    if x > 0 && valid[idx - 1] { sum += rgb[idx - 1]; hits += 1 }
                    if x + 1 < width && valid[idx + 1] { sum += rgb[idx + 1]; hits += 1 }
                    if y > 0 && valid[idx - width] { sum += rgb[idx - width]; hits += 1 }
                    if y + 1 < height && valid[idx + width] { sum += rgb[idx + width]; hits += 1 }

                    if hits > 0 {
                        let edgeColor = sum / hits
                        nextRGB[idx] = edgeColor * (1.0 - blendToTone) + surfaceTone * blendToTone
                        nextValid[idx] = true
                        anyFilled = true
                    } else {
                        nextValid[idx] = false
                    }
                }
            }
            swap(&rgb, &nextRGB)
            swap(&valid, &nextValid)
            if !anyFilled { break }
        }
    }

    private static func renderFloorplanThumbnail(
        wallSegments: [WallSegment2D],
        waypoints: [RoomWaypoint],
        to url: URL
    ) {
        let size = CGSize(width: 240, height: 240)
        let renderer = UIGraphicsImageRenderer(size: size)
        let img = renderer.image { ctx in
            let cg = ctx.cgContext
            UIColor(red: 0.11, green: 0.12, blue: 0.16, alpha: 1).setFill()
            cg.fill(CGRect(origin: .zero, size: size))

            guard !wallSegments.isEmpty else { return }
            var minX: Float = .greatestFiniteMagnitude
            var maxX: Float = -.greatestFiniteMagnitude
            var minZ: Float = .greatestFiniteMagnitude
            var maxZ: Float = -.greatestFiniteMagnitude
            for s in wallSegments {
                minX = min(minX, s.ax, s.bx)
                maxX = max(maxX, s.ax, s.bx)
                minZ = min(minZ, s.az, s.bz)
                maxZ = max(maxZ, s.az, s.bz)
            }
            let span = max(maxX - minX, maxZ - minZ, 2.0)
            let pad: CGFloat = 24
            let scale = (size.width - pad * 2) / CGFloat(span)
            let cx = (minX + maxX) * 0.5
            let cz = (minZ + maxZ) * 0.5

            func pt(_ x: Float, _ z: Float) -> CGPoint {
                CGPoint(
                    x: size.width * 0.5 + CGFloat(x - cx) * scale,
                    y: size.height * 0.5 + CGFloat(z - cz) * scale
                )
            }

            cg.setStrokeColor(UIColor.white.withAlphaComponent(0.92).cgColor)
            cg.setLineWidth(3.0)
            cg.setLineCap(.round)
            for s in wallSegments {
                let a = pt(s.ax, s.az)
                let b = pt(s.bx, s.bz)
                cg.move(to: a)
                cg.addLine(to: b)
            }
            cg.strokePath()

            UIColor.systemCyan.setFill()
            for wp in waypoints {
                let p = pt(wp.x, wp.z)
                cg.fillEllipse(in: CGRect(x: p.x - 4, y: p.y - 4, width: 8, height: 8))
            }
        }
        if let jpeg = img.jpegData(compressionQuality: 0.85) {
            try? jpeg.write(to: url, options: .atomic)
        }
    }

    private static func makeUIImage(rgba: [UInt8], width: Int, height: Int) -> UIImage? {
        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGBitmapInfo.byteOrder32Big.rawValue | CGImageAlphaInfo.premultipliedLast.rawValue
        let data = Data(rgba)
        guard let provider = CGDataProvider(data: data as CFData),
              let cg = CGImage(
                  width: width,
                  height: height,
                  bitsPerComponent: 8,
                  bitsPerPixel: 32,
                  bytesPerRow: width * 4,
                  space: colorSpace,
                  bitmapInfo: CGBitmapInfo(rawValue: bitmapInfo),
                  provider: provider,
                  decode: nil,
                  shouldInterpolate: true,
                  intent: .defaultIntent
              ) else {
            return nil
        }
        return UIImage(cgImage: cg)
    }

    private static func UIColorImage(_ rgb: SIMD3<Float>) -> UIImage {
        let renderer = UIGraphicsImageRenderer(size: CGSize(width: 4, height: 4))
        return renderer.image { ctx in
            UIColor(
                red: CGFloat(rgb.x / 255),
                green: CGFloat(rgb.y / 255),
                blue: CGFloat(rgb.z / 255),
                alpha: 1
            ).setFill()
            ctx.fill(CGRect(x: 0, y: 0, width: 4, height: 4))
        }
    }

    // MARK: - Math & Polygon Helpers

    private static func xyz(_ v: SIMD4<Float>) -> SIMD3<Float> {
        SIMD3<Float>(v.x, v.y, v.z)
    }

    private static func flippedTransform(_ t: simd_float4x4) -> simd_float4x4 {
        simd_float4x4(columns: (
            -t.columns.0,
            t.columns.1,
            -t.columns.2,
            t.columns.3
        ))
    }

    private static func deduplicatedSorted(_ values: [Float], eps: Float = 0.015) -> [Float] {
        let sorted = values.sorted()
        var out: [Float] = []
        for v in sorted {
            if let last = out.last, abs(v - last) < eps { continue }
            out.append(v)
        }
        return out
    }

    private static func signedArea(_ pts: [SIMD2<Float>]) -> Float {
        var area: Float = 0
        for i in 0..<pts.count {
            let a = pts[i]
            let b = pts[(i + 1) % pts.count]
            area += (a.x * b.y - b.x * a.y)
        }
        return area * 0.5
    }

    private static func triangulatePolygon(_ pts: [SIMD2<Float>]) -> [Int32]? {
        let n = pts.count
        guard n >= 3 else { return nil }
        if n == 3 { return [0, 1, 2] }

        var remaining = Array(0..<n)
        var triangles: [Int32] = []
        triangles.reserveCapacity((n - 2) * 3)

        func cross(_ a: SIMD2<Float>, _ b: SIMD2<Float>, _ c: SIMD2<Float>) -> Float {
            (b.x - a.x) * (c.y - a.y) - (b.y - a.y) * (c.x - a.x)
        }

        func pointInTriangle(_ p: SIMD2<Float>, _ a: SIMD2<Float>, _ b: SIMD2<Float>, _ c: SIMD2<Float>) -> Bool {
            let c1 = cross(a, b, p)
            let c2 = cross(b, c, p)
            let c3 = cross(c, a, p)
            return c1 >= -1e-5 && c2 >= -1e-5 && c3 >= -1e-5
        }

        var guardCount = 0
        while remaining.count > 3 && guardCount < n * n {
            guardCount += 1
            var earFound = false
            let m = remaining.count

            for i in 0..<m {
                let iPrev = remaining[(i + m - 1) % m]
                let iCurr = remaining[i]
                let iNext = remaining[(i + 1) % m]

                let a = pts[iPrev], b = pts[iCurr], c = pts[iNext]
                if cross(a, b, c) <= 1e-6 { continue }

                var containsOther = false
                for j in 0..<m {
                    let idx = remaining[j]
                    if idx == iPrev || idx == iCurr || idx == iNext { continue }
                    if pointInTriangle(pts[idx], a, b, c) {
                        containsOther = true
                        break
                    }
                }
                if containsOther { continue }

                triangles.append(Int32(iPrev))
                triangles.append(Int32(iCurr))
                triangles.append(Int32(iNext))
                remaining.remove(at: i)
                earFound = true
                break
            }

            if !earFound { break }
        }

        if remaining.count == 3 {
            triangles.append(Int32(remaining[0]))
            triangles.append(Int32(remaining[1]))
            triangles.append(Int32(remaining[2]))
        }
        return triangles.isEmpty ? nil : triangles
    }
}
