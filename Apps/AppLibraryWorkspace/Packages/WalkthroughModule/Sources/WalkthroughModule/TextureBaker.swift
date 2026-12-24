import UIKit
import SceneKit
import RoomPlan
import simd
import CoreGraphics

/// Unified wrapper so TextureBaker works identically on a merged CapturedStructure or a single CapturedRoom.
struct HouseGeometry: Sendable {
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

/// Oriented bounding box used to test ray occlusion while baking.
private struct OccluderBox: Sendable {
    let ownerID: Int
    let inverse: simd_float4x4
    let half: SIMD3<Float>

    func blocks(_ from: SIMD3<Float>, _ to: SIMD3<Float>, ignoringID: Int) -> Bool {
        if ownerID == ignoringID { return false }
        let a = inverse * SIMD4<Float>(from, 1)
        let b = inverse * SIMD4<Float>(to, 1)
        var near: Float = 0.001
        var far: Float = 0.985
        for k in 0..<3 {
            let d = b[k] - a[k]
            if abs(d) < 1e-6 {
                if abs(a[k]) > half[k] { return false }
                continue
            }
            let t1 = (-half[k] - a[k]) / d
            let t2 = (half[k] - a[k]) / d
            near = max(near, min(t1, t2))
            far = min(far, max(t1, t2))
            if near > far { return false }
        }
        return true
    }
}

private struct CutWallPanel: Sendable {
    let id: Int
    let transform: simd_float4x4
    let width: Float
    let height: Float
    let isCollisionWall: Bool
}

enum TextureBaker {
    static let wallTexelsPerMeter: Float = 72
    static let floorTexelsPerMeter: Float = 64
    static let ceilingTexelsPerMeter: Float = 40
    static let objectTexelsPerMeter: Float = 44
    static let maxDecodedFrames = 180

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

    static func bakeAndSave(
        id: UUID,
        name: String,
        roomCount: Int,
        geometry: HouseGeometry,
        roomStarts: [(String, SIMD3<Float>)],
        frameRecords: [KeyframeRecord],
        sceneOutputURL: URL,
        onProgress: @Sendable (Double, String) -> Void
    ) throws -> HouseMetadata {
        guard !geometry.walls.isEmpty else { throw BakeError.noGeometry }
        guard !frameRecords.isEmpty else { throw BakeError.noFrames }

        onProgress(0.12, "Decoding captured views…")
        let frames = decodeKeyframes(selectBestRecords(frameRecords, limit: maxDecodedFrames))
        guard !frames.isEmpty else { throw BakeError.noFrames }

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

        // 1. Cut every wall around openings and doors (open doors are cut cleanly; closed doors are
        //    cut from collision so you can walk through every room).
        onProgress(0.20, "Cutting doorways and openings…")
        var cutPanels: [CutWallPanel] = []
        var occluders: [OccluderBox] = []
        var collisionSegments: [WallSegment2D] = []
        var nextID = 1

        var minP = SIMD3<Float>(repeating: .greatestFiniteMagnitude)
        var maxP = SIMD3<Float>(repeating: -.greatestFiniteMagnitude)

        let passThroughGaps = geometry.openings + geometry.doors

        for wall in geometry.walls {
            let t = wall.transform
            let w = wall.dimensions.x
            let h = wall.dimensions.y
            guard w > 0.04, h > 0.04 else { continue }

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
            let holes: [(x: ClosedRange<Float>, y: ClosedRange<Float>)] = passThroughGaps.compactMap { gap in
                // Match by parentIdentifier when available, otherwise require aligned normal + 3D overlap
                if let parent = gap.parentIdentifier {
                    guard parent == wall.identifier else { return nil }
                } else {
                    let gapNormal = xyz(gap.transform.columns.2)
                    guard abs(simd_dot(normal, gapNormal)) > 0.85 else { return nil }
                }
                let c = local * gap.transform.columns.3
                let half = gap.dimensions * 0.5
                guard abs(c.z) < 0.35,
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

            // Build 2D collision segments only for horizontal spans that are solid at walk height
            for (x0, x1) in zip(xs, xs.dropFirst()) where (x1 - x0) > 0.05 {
                let midX = (x0 + x1) * 0.5
                let walkY = -h * 0.5 + 1.0
                let isDoorway = holes.contains { $0.x.contains(midX) && $0.y.contains(walkY) }
                if !isDoorway {
                    let pA = center + right * x0
                    let pB = center + right * x1
                    collisionSegments.append(WallSegment2D(
                        ax: pA.x, az: pA.z,
                        bx: pB.x, bz: pB.z,
                        minY: center.y - h * 0.5,
                        maxY: center.y + h * 0.5
                    ))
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
                    let pid = nextID; nextID += 1

                    cutPanels.append(CutWallPanel(
                        id: pid,
                        transform: piece,
                        width: pw,
                        height: ph,
                        isCollisionWall: !isDoorway
                    ))
                    occluders.append(OccluderBox(
                        ownerID: pid,
                        inverse: piece.inverse,
                        half: SIMD3<Float>(pw * 0.5, ph * 0.5, 0.025)
                    ))
                }
            }
        }

        // Furniture occluders (keep ownerID so each piece doesn't block itself when textured)
        var objectIDs: [Int] = []
        for obj in geometry.objects {
            let oid = nextID; nextID += 1
            objectIDs.append(oid)
            occluders.append(OccluderBox(
                ownerID: oid,
                inverse: obj.transform.inverse,
                half: simd_max(obj.dimensions * 0.5, SIMD3<Float>(repeating: 0.02))
            ))
        }

        let totalWork = max(1, cutPanels.count + max(1, geometry.floors.count) * 2 + geometry.objects.count)
        var completedWork = 0

        // 2. Bake wall panels (supports TWO-SIDED shared interior walls!)
        for panel in cutPanels {
            let frontNormal = xyz(panel.transform.columns.2)
            let center = xyz(panel.transform.columns.3)

            let frontVisible = hasClearViews(
                center: center, normal: frontNormal,
                frames: frames, occluders: occluders, ignoringID: panel.id
            )
            let backVisible = hasClearViews(
                center: center, normal: -frontNormal,
                frames: frames, occluders: occluders, ignoringID: panel.id
            )

            // Bake both sides if cameras saw both rooms; otherwise bake the seen side (or front fallback)
            let bakeFront = frontVisible || !backVisible
            let bakeBack = backVisible

            if bakeFront && bakeBack {
                var frontT = panel.transform
                frontT.columns.3 += SIMD4<Float>(frontNormal * 0.012, 0)
                wallsContainer.addChildNode(makeBakedPlane(
                    transform: frontT, width: panel.width, height: panel.height,
                    texelsPerMeter: wallTexelsPerMeter,
                    frames: frames, occluders: occluders, ignoringID: panel.id,
                    doubleSided: false,
                    fallbackRGB: SIMD3(216, 212, 205)
                ))

                var backT = flippedTransform(panel.transform)
                backT.columns.3 += SIMD4<Float>(-frontNormal * 0.012, 0)
                wallsContainer.addChildNode(makeBakedPlane(
                    transform: backT, width: panel.width, height: panel.height,
                    texelsPerMeter: wallTexelsPerMeter,
                    frames: frames, occluders: occluders, ignoringID: panel.id,
                    doubleSided: false,
                    fallbackRGB: SIMD3(216, 212, 205)
                ))
            } else if bakeFront {
                wallsContainer.addChildNode(makeBakedPlane(
                    transform: panel.transform, width: panel.width, height: panel.height,
                    texelsPerMeter: wallTexelsPerMeter,
                    frames: frames, occluders: occluders, ignoringID: panel.id,
                    doubleSided: true,
                    fallbackRGB: SIMD3(216, 212, 205)
                ))
            } else {
                let backT = flippedTransform(panel.transform)
                wallsContainer.addChildNode(makeBakedPlane(
                    transform: backT, width: panel.width, height: panel.height,
                    texelsPerMeter: wallTexelsPerMeter,
                    frames: frames, occluders: occluders, ignoringID: panel.id,
                    doubleSided: true,
                    fallbackRGB: SIMD3(216, 212, 205)
                ))
            }

            completedWork += 1
            onProgress(0.22 + 0.50 * (Double(completedWork) / Double(totalWork)), "Painting walls…")
        }

        // 3. Bake Floors & Inferred Ceilings (using exact iOS 17+ polygonCorners when present)
        if !geometry.floors.isEmpty {
            for floorSurface in geometry.floors {
                let (floorNode, ceilingNode) = makePolygonFloorAndCeiling(
                    surface: floorSurface,
                    ceilingY: maxP.y,
                    frames: frames,
                    occluders: occluders
                )
                if let floorNode { floorsContainer.addChildNode(floorNode) }
                if let ceilingNode { ceilingsContainer.addChildNode(ceilingNode) }

                completedWork += 2
                onProgress(0.22 + 0.50 * (Double(completedWork) / Double(totalWork)), "Painting floors & ceilings…")
            }
        } else {
            let (floorNode, ceilingNode) = makeFallbackFloorAndCeiling(
                walls: geometry.walls,
                minP: minP,
                maxP: maxP,
                frames: frames,
                occluders: occluders
            )
            floorsContainer.addChildNode(floorNode)
            ceilingsContainer.addChildNode(ceilingNode)
            completedWork += 2
        }

        // 4. Bake textured furniture boxes into a toggleable layer
        for (idx, obj) in geometry.objects.enumerated() {
            let oid = objectIDs[idx]
            let node = makeTexturedFurnitureBox(
                object: obj,
                ownerID: oid,
                frames: frames,
                occluders: occluders
            )
            furnitureContainer.addChildNode(node)

            completedWork += 1
            onProgress(0.22 + 0.65 * (Double(completedWork) / Double(totalWork)), "Texturing furniture…")
        }

        // 5. Build Waypoints & Camera
        onProgress(0.90, "Saving walkthrough…")
        let eyeY = minP.y + 1.55
        let startPos: SIMD3<Float> = {
            if let first = roomStarts.first?.1 {
                return SIMD3(first.x, eyeY, first.z)
            }
            return SIMD3(frames[0].position.x, eyeY, frames[0].position.z)
        }()

        var waypoints: [RoomWaypoint] = []
        var usedLabels: [String: Int] = [:]
        for section in geometry.sections {
            let raw = section.label.rawValue
            guard raw != "undefined", !raw.isEmpty else { continue }
            let base = HouseScanner.formatCamelCase(raw)
            let count = (usedLabels[base] ?? 0) + 1
            usedLabels[base] = count
            let display = count == 1 ? base : "\(base) \(count)"
            waypoints.append(RoomWaypoint(
                id: UUID(),
                name: display,
                x: section.center.x,
                y: max(minP.y + 1.55, section.center.y),
                z: section.center.z,
                story: section.story
            ))
        }
        if waypoints.isEmpty {
            for (idx, item) in roomStarts.enumerated() {
                waypoints.append(RoomWaypoint(
                    id: UUID(),
                    name: item.0.isEmpty ? "Room \(idx + 1)" : item.0,
                    x: item.1.x,
                    y: eyeY,
                    z: item.1.z,
                    story: 0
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

        let saved = scene.write(to: sceneOutputURL, options: nil, delegate: nil, progressHandler: nil)
        guard saved else { throw BakeError.saveFailed }

        return HouseMetadata(
            id: id,
            name: name,
            createdAt: Date(),
            roomCount: roomCount,
            startX: startPos.x, startY: startPos.y, startZ: startPos.z,
            minX: minP.x, maxX: maxP.x,
            minY: minP.y, maxY: maxP.y,
            minZ: minP.z, maxZ: maxP.z,
            waypoints: waypoints,
            wallSegments: collisionSegments
        )
    }

    // MARK: - Keyframe Selection & Decoding

    private static func selectBestRecords(_ records: [KeyframeRecord], limit: Int) -> [KeyframeRecord] {
        guard records.count > limit else { return records }
        let step = Double(records.count) / Double(limit)
        return (0..<limit).map { records[min(records.count - 1, Int(Double($0) * step))] }
    }

    private static func decodeKeyframes(_ records: [KeyframeRecord]) -> [DecodedKeyframe] {
        var decoded = [DecodedKeyframe?](repeating: nil, count: records.count)
        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()

        decoded.withUnsafeMutableBufferPointer { buffer in
            DispatchQueue.concurrentPerform(iterations: records.count) { i in
                let rec = records[i]
                guard let data = try? Data(contentsOf: rec.imageURL),
                      let uiImage = UIImage(data: data),
                      let cgImage = uiImage.cgImage else { return }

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
                    // CGContext origin is bottom-left; drawing cgImage places pixel (0,0) at top-left in memory.
                    ctx.draw(cgImage, in: CGRect(x: 0, y: 0, width: w, height: h))
                    return true
                }
                guard ok else { return }

                buffer[i] = DecodedKeyframe(
                    pixels: pixels,
                    width: w,
                    height: h,
                    transform: rec.transform,
                    inverseTransform: rec.transform.inverse,
                    fx: rec.fx, fy: rec.fy,
                    cx: rec.cx, cy: rec.cy
                )
            }
        }
        return decoded.compactMap { $0 }
    }

    // MARK: - Geometry Builders

    private static func makeBakedPlane(
        transform: simd_float4x4,
        width: Float,
        height: Float,
        texelsPerMeter: Float,
        frames: [DecodedKeyframe],
        occluders: [OccluderBox],
        ignoringID: Int,
        doubleSided: Bool,
        fallbackRGB: SIMD3<Float>
    ) -> SCNNode {
        let plane = SCNPlane(width: CGFloat(width), height: CGFloat(height))
        if let material = plane.firstMaterial {
            material.lightingModel = .constant
            material.isDoubleSided = doubleSided
            material.diffuse.contents = bakeTexture(
                transform: transform,
                width: width,
                height: height,
                texelsPerMeter: texelsPerMeter,
                frames: frames,
                occluders: occluders,
                ignoringID: ignoringID,
                fallbackRGB: fallbackRGB
            )
            material.diffuse.mipFilter = .linear
        }
        let node = SCNNode(geometry: plane)
        node.simdTransform = transform
        return node
    }

    private static func makePolygonFloorAndCeiling(
        surface: CapturedRoom.Surface,
        ceilingY: Float,
        frames: [DecodedKeyframe],
        occluders: [OccluderBox]
    ) -> (SCNNode?, SCNNode?) {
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

        guard worldCorners.count >= 3 else { return (nil, nil) }

        let floorY = worldCorners.map(\.y).reduce(0, +) / Float(worldCorners.count)

        // Guaranteed right-handed upward-facing basis (right = +X, upOnPlane = -Z, normal = +Y)
        let axisX = SIMD3<Float>(1, 0, 0)
        let axisY = SIMD3<Float>(0, 0, -1)
        let floorNormal = SIMD3<Float>(0, 1, 0)

        var pts2D = worldCorners.map { SIMD2<Float>(simd_dot($0, axisX), simd_dot($0, axisY)) }
        if signedArea(pts2D) < 0 { pts2D.reverse() }

        guard let indices = triangulatePolygon(pts2D), !indices.isEmpty else { return (nil, nil) }

        var min2 = SIMD2<Float>(repeating: .greatestFiniteMagnitude)
        var max2 = SIMD2<Float>(repeating: -.greatestFiniteMagnitude)
        for p in pts2D {
            min2 = simd_min(min2, p)
            max2 = simd_max(max2, p)
        }

        let w = max(0.2, max2.x - min2.x)
        let h = max(0.2, max2.y - min2.y)
        let cx2 = (min2.x + max2.x) * 0.5
        let cy2 = (min2.y + max2.y) * 0.5

        // Floor node
        let floorCenter = axisX * cx2 + axisY * cy2 + floorNormal * floorY
        let floorTransform = simd_float4x4(columns: (
            SIMD4<Float>(axisX, 0),
            SIMD4<Float>(axisY, 0),
            SIMD4<Float>(floorNormal, 0),
            SIMD4<Float>(floorCenter, 1)
        ))

        let floorVertices = pts2D.map { p in
            SCNVector3(p.x, floorY, -p.y)
        }
        let floorUVs = pts2D.map { p in
            CGPoint(x: CGFloat((p.x - min2.x) / w), y: CGFloat(1.0 - (p.y - min2.y) / h))
        }
        let floorNormals = [SCNVector3](repeating: SCNVector3(0, 1, 0), count: pts2D.count)
        let floorGeo = buildPolygonGeometry(
            vertices: floorVertices,
            normals: floorNormals,
            uvs: floorUVs,
            indices: indices
        )
        if let mat = floorGeo.firstMaterial {
            mat.lightingModel = .constant
            mat.isDoubleSided = false
            mat.diffuse.contents = bakeTexture(
                transform: floorTransform,
                width: w,
                height: h,
                texelsPerMeter: floorTexelsPerMeter,
                frames: frames,
                occluders: occluders,
                ignoringID: -1,
                fallbackRGB: SIMD3(172, 162, 148)
            )
            mat.diffuse.mipFilter = .linear
        }
        let floorNode = SCNNode(geometry: floorGeo)
        floorNode.name = "floor_poly"

        // Inferred ceiling node (same polygon at ceilingY, facing downward)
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

        let ceilVertices = pts2D.map { p in
            SCNVector3(p.x, ceilingY, -p.y)
        }
        // Reverse triangle winding so front face points down (-Y)
        var ceilIndices: [Int32] = []
        ceilIndices.reserveCapacity(indices.count)
        for i in stride(from: 0, to: indices.count, by: 3) {
            ceilIndices.append(indices[i])
            ceilIndices.append(indices[i + 2])
            ceilIndices.append(indices[i + 1])
        }
        let ceilUVs = pts2D.map { p in
            // In ceilTransform: localX = p.x - cx2, localY = (-p.y) - (-cy2) = cy2 - p.y
            // So localY = +h/2 corresponds to p.y = min2.y (top of texture, v = 0)
            CGPoint(x: CGFloat((p.x - min2.x) / w), y: CGFloat((p.y - min2.y) / h))
        }
        let ceilNormals = [SCNVector3](repeating: SCNVector3(0, -1, 0), count: pts2D.count)
        let ceilGeo = buildPolygonGeometry(
            vertices: ceilVertices,
            normals: ceilNormals,
            uvs: ceilUVs,
            indices: ceilIndices
        )
        if let mat = ceilGeo.firstMaterial {
            mat.lightingModel = .constant
            mat.isDoubleSided = false
            mat.diffuse.contents = bakeTexture(
                transform: ceilTransform,
                width: w,
                height: h,
                texelsPerMeter: ceilingTexelsPerMeter,
                frames: frames,
                occluders: occluders,
                ignoringID: -1,
                fallbackRGB: SIMD3(234, 234, 232)
            )
            mat.diffuse.mipFilter = .linear
        }
        let ceilNode = SCNNode(geometry: ceilGeo)
        ceilNode.name = "ceiling_poly"

        return (floorNode, ceilNode)
    }

    private static func makeFallbackFloorAndCeiling(
        walls: [CapturedRoom.Surface],
        minP: SIMD3<Float>,
        maxP: SIMD3<Float>,
        frames: [DecodedKeyframe],
        occluders: [OccluderBox]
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
        let floorNode = makeBakedPlane(
            transform: floorTransform,
            width: w,
            height: d,
            texelsPerMeter: floorTexelsPerMeter,
            frames: frames,
            occluders: occluders,
            ignoringID: -1,
            doubleSided: false,
            fallbackRGB: SIMD3(172, 162, 148)
        )

        let ceilTransform = simd_float4x4(columns: (
            SIMD4<Float>(1, 0, 0, 0),
            SIMD4<Float>(0, 0, 1, 0),
            SIMD4<Float>(0, -1, 0, 0),
            SIMD4<Float>(center.x, maxP.y, center.z, 1)
        ))
        let ceilNode = makeBakedPlane(
            transform: ceilTransform,
            width: w,
            height: d,
            texelsPerMeter: ceilingTexelsPerMeter,
            frames: frames,
            occluders: occluders,
            ignoringID: -1,
            doubleSided: false,
            fallbackRGB: SIMD3(234, 234, 232)
        )

        return (floorNode, ceilNode)
    }

    private static func makeTexturedFurnitureBox(
        object: CapturedRoom.Object,
        ownerID: Int,
        frames: [DecodedKeyframe],
        occluders: [OccluderBox]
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
            (right, up, fwd, fwd * (dz * 0.5), dx, dy, true),           // +Z front
            (-fwd, up, right, right * (dx * 0.5), dz, dy, true),        // +X right
            (-right, up, -fwd, -fwd * (dz * 0.5), dx, dy, true),        // -Z back
            (fwd, up, -right, -right * (dx * 0.5), dz, dy, true),       // -X left
            (right, -fwd, up, up * (dy * 0.5), dx, dz, true),           // +Y top
            (right, fwd, -up, -up * (dy * 0.5), dx, dz, false)          // -Y bottom
        ]

        box.materials = faceSpecs.map { spec in
            let mat = SCNMaterial()
            mat.lightingModel = .constant
            if spec.bake {
                let faceT = simd_float4x4(columns: (
                    SIMD4<Float>(spec.r, 0),
                    SIMD4<Float>(spec.u, 0),
                    SIMD4<Float>(spec.n, 0),
                    SIMD4<Float>(center + spec.offset, 1)
                ))
                mat.diffuse.contents = bakeTexture(
                    transform: faceT,
                    width: spec.w,
                    height: spec.h,
                    texelsPerMeter: objectTexelsPerMeter,
                    frames: frames,
                    occluders: occluders,
                    ignoringID: ownerID,
                    fallbackRGB: fallback
                )
                mat.diffuse.mipFilter = .linear
            } else {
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

    // MARK: - Multi-Core Texture Baking & Inpainting

    private static func hasClearViews(
        center: SIMD3<Float>,
        normal: SIMD3<Float>,
        frames: [DecodedKeyframe],
        occluders: [OccluderBox],
        ignoringID: Int
    ) -> Bool {
        for frame in frames {
            let toCam = frame.position - center
            let dist = simd_length(toCam)
            guard dist > 0.15, dist < 12.0 else { continue }
            let dir = toCam / dist
            guard simd_dot(normal, dir) > 0.18 else { continue }

            let camPt = frame.inverseTransform * SIMD4<Float>(center, 1)
            let depth = -camPt.z
            guard depth > 0.1 else { continue }
            let u = frame.fx * (camPt.x / depth) + frame.cx
            let v = frame.cy - frame.fy * (camPt.y / depth)
            guard u >= 0, u < Float(frame.width), v >= 0, v < Float(frame.height) else { continue }

            if !occluders.contains(where: { $0.blocks(center, frame.position, ignoringID: ignoringID) }) {
                return true
            }
        }
        return false
    }

    private static func bakeTexture(
        transform: simd_float4x4,
        width: Float,
        height: Float,
        texelsPerMeter: Float,
        frames: [DecodedKeyframe],
        occluders: [OccluderBox],
        ignoringID: Int,
        fallbackRGB: SIMD3<Float>
    ) -> UIImage {
        let texW = min(512, max(8, Int((width * texelsPerMeter).rounded())))
        let texH = min(512, max(8, Int((height * texelsPerMeter).rounded())))

        let right = xyz(transform.columns.0)
        let up = xyz(transform.columns.1)
        let normal = xyz(transform.columns.2)
        let center = xyz(transform.columns.3)

        // Pre-filter frames that face this surface and are within range
        let maxDiag = sqrt(width * width + height * height) * 0.5 + 10.0
        let candidateFrames = frames.filter { frame in
            let toCam = frame.position - center
            let dist = simd_length(toCam)
            guard dist > 0.1, dist < maxDiag else { return false }
            return simd_dot(normal, toCam / dist) > 0.05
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

                        for px in 0..<texW {
                            let localX = ((Float(px) + 0.5) / Float(texW) - 0.5) * width
                            let worldPt = rowBase + right * localX

                            var bestScore: Float = 0
                            var bestColor = SIMD3<Float>(repeating: 0)

                            for frame in candidateFrames {
                                let toCam = frame.position - worldPt
                                let distSq = simd_length_squared(toCam)
                                guard distSq > 0.02 else { continue }
                                let dist = sqrt(distSq)
                                let cosA = simd_dot(normal, toCam / dist)
                                guard cosA > 0.12 else { continue }

                                let camPt = frame.inverseTransform * SIMD4<Float>(worldPt, 1)
                                let depth = -camPt.z
                                guard depth > 0.08 else { continue }

                                let u = frame.fx * (camPt.x / depth) + frame.cx
                                let v = frame.cy - frame.fy * (camPt.y / depth)
                                guard u >= 1, u < Float(frame.width - 2),
                                      v >= 1, v < Float(frame.height - 2) else { continue }

                                // Quick score check before running ray-occlusion test
                                let score = cosA / (1.0 + dist * 0.25)
                                guard score > bestScore else { continue }

                                if occluders.contains(where: { $0.blocks(worldPt, frame.position, ignoringID: ignoringID) }) {
                                    continue
                                }

                                bestScore = score
                                bestColor = sampleBilinear(frame: frame, u: u, v: v)
                            }

                            let idx = py * texW + px
                            if bestScore > 0 {
                                rgbBuf[idx] = bestColor
                                validBuf[idx] = true
                            }
                        }
                    }
                }
            }
        }

        // Neighbor-dilation inpainting: smoothly fills unseen regions (e.g., behind furniture)
        // from adjacent seen texels instead of leaving harsh dark-gray blotches.
        inpaintMissingTexels(rgb: &rgb, valid: &valid, width: texW, height: texH, maxPasses: 24)

        var rgba = [UInt8](repeating: 255, count: count * 4)
        for i in 0..<count {
            let c = valid[i] ? rgb[i] : fallbackRGB
            let base = i * 4
            rgba[base] = UInt8(min(255, max(0, Int(c.x.rounded()))))
            rgba[base + 1] = UInt8(min(255, max(0, Int(c.y.rounded()))))
            rgba[base + 2] = UInt8(min(255, max(0, Int(c.z.rounded()))))
        }

        return makeUIImage(rgba: rgba, width: texW, height: texH) ?? UIColorImage(fallbackRGB)
    }

    private static func sampleBilinear(frame: DecodedKeyframe, u: Float, v: Float) -> SIMD3<Float> {
        let x0 = Int(floor(u))
        let y0 = Int(floor(v))
        let x1 = min(frame.width - 1, x0 + 1)
        let y1 = min(frame.height - 1, y0 + 1)
        let tx = u - Float(x0)
        let ty = v - Float(y0)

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

    private static func inpaintMissingTexels(
        rgb: inout [SIMD3<Float>],
        valid: inout [Bool],
        width: Int,
        height: Int,
        maxPasses: Int
    ) {
        var nextRGB = rgb
        var nextValid = valid

        for _ in 0..<maxPasses {
            var anyFilled = false
            for y in 0..<height {
                for x in 0..<width {
                    let idx = y * width + x
                    if valid[idx] { continue }

                    var sum = SIMD3<Float>.zero
                    var hits: Float = 0
                    for dy in -1...1 {
                        let ny = y + dy
                        if ny < 0 || ny >= height { continue }
                        for dx in -1...1 {
                            if dx == 0 && dy == 0 { continue }
                            let nx = x + dx
                            if nx < 0 || nx >= width { continue }
                            let nIdx = ny * width + nx
                            if valid[nIdx] {
                                sum += rgb[nIdx]
                                hits += 1
                            }
                        }
                    }

                    if hits > 0 {
                        nextRGB[idx] = sum / hits
                        nextValid[idx] = true
                        anyFilled = true
                    }
                }
            }
            rgb = nextRGB
            valid = nextValid
            if !anyFilled { break }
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

    /// Ear-clipping triangulation for simple 2D floor polygons (CCW winding).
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
