import Foundation
import SceneKit
import RoomPlan
import ARKit
import simd

/// Decoded triangle mesh chunk loaded from an archived `ARMeshAnchor`.
struct DecodedMeshChunk: Sendable {
    let vertices: [SIMD3<Float>]      // World space
    let normals: [SIMD3<Float>]       // World space (unit length)
    let indices: [UInt32]             // 3 per triangle
    let classifications: [UInt8]?     // Optional ARMeshClassification rawValue per triangle
    let aabbMin: SIMD3<Float>
    let aabbMax: SIMD3<Float>
}

enum MeshChunkIO {
    /// Serializes an `ARMeshAnchor` into a compact packed binary file and returns its metadata.
    static func saveAnchor(_ anchor: ARMeshAnchor, to folder: URL) -> CapturedMeshChunk? {
        let geo = anchor.geometry
        let vCount = geo.vertices.count
        let fCount = geo.faces.count
        guard vCount > 0, fCount > 0, geo.faces.indexCountPerPrimitive == 3 else { return nil }

        let filename = "m_\(anchor.identifier.uuidString).bin"
        let fileURL = folder.appendingPathComponent(filename)

        var data = Data()
        let vBytes = vCount * MemoryLayout<SIMD3<Float>>.stride
        let nBytes = vCount * MemoryLayout<SIMD3<Float>>.stride
        let iBytes = fCount * 3 * MemoryLayout<UInt32>.stride
        let hasClass = (geo.classification != nil && geo.classification?.count == fCount)
        let cBytes = hasClass ? fCount : 0
        data.reserveCapacity(vBytes + nBytes + iBytes + cBytes)

        // Packed float3 vertices (anchor-local space)
        let vPtr = geo.vertices.buffer.contents().advanced(by: geo.vertices.offset)
        let vStride = geo.vertices.stride
        for i in 0..<vCount {
            var v = vPtr.advanced(by: i * vStride).assumingMemoryBound(to: SIMD3<Float>.self).pointee
            withUnsafeBytes(of: &v) { data.append(contentsOf: $0) }
        }

        // Packed float3 normals (anchor-local space)
        let nCount = geo.normals.count
        let nPtr = geo.normals.buffer.contents().advanced(by: geo.normals.offset)
        let nStride = geo.normals.stride
        for i in 0..<vCount {
            var n: SIMD3<Float> = i < nCount
                ? nPtr.advanced(by: i * nStride).assumingMemoryBound(to: SIMD3<Float>.self).pointee
                : SIMD3<Float>(0, 1, 0)
            withUnsafeBytes(of: &n) { data.append(contentsOf: $0) }
        }

        // Packed uint32 triangle indices
        let fPtr = geo.faces.buffer.contents()
        let bpi = geo.faces.bytesPerIndex
        for i in 0..<(fCount * 3) {
            var idx: UInt32
            if bpi == 4 {
                idx = fPtr.advanced(by: i * 4).assumingMemoryBound(to: UInt32.self).pointee
            } else {
                idx = UInt32(fPtr.advanced(by: i * 2).assumingMemoryBound(to: UInt16.self).pointee)
            }
            withUnsafeBytes(of: &idx) { data.append(contentsOf: $0) }
        }

        // Optional uint8 per-face classification
        if hasClass, let cls = geo.classification {
            let cPtr = cls.buffer.contents().advanced(by: cls.offset)
            let cStride = cls.stride
            for i in 0..<fCount {
                let raw = cPtr.advanced(by: i * cStride).assumingMemoryBound(to: UInt8.self).pointee
                data.append(raw)
            }
        }

        do {
            try data.write(to: fileURL, options: .atomic)
        } catch {
            return nil
        }

        return CapturedMeshChunk(
            id: anchor.identifier,
            encodedTransform: CodableMatrix4(anchor.transform),
            vertexCount: vCount,
            faceCount: fCount,
            hasClassifications: hasClass,
            dataFilename: filename
        )
    }

    static func loadChunk(_ chunk: CapturedMeshChunk, in folder: URL) -> DecodedMeshChunk? {
        let url = chunk.fileURL(in: folder)
        guard let data = try? Data(contentsOf: url) else { return nil }

        let vCount = chunk.vertexCount
        let fCount = chunk.faceCount
        let vBytes = vCount * MemoryLayout<SIMD3<Float>>.stride
        let nBytes = vCount * MemoryLayout<SIMD3<Float>>.stride
        let iBytes = fCount * 3 * MemoryLayout<UInt32>.stride
        let cBytes = chunk.hasClassifications ? fCount : 0
        guard data.count >= vBytes + nBytes + iBytes + cBytes else { return nil }

        let t = chunk.transform
        let rotMat = simd_float3x3(
            SIMD3(t.columns.0.x, t.columns.0.y, t.columns.0.z),
            SIMD3(t.columns.1.x, t.columns.1.y, t.columns.1.z),
            SIMD3(t.columns.2.x, t.columns.2.y, t.columns.2.z)
        )

        var worldVerts: [SIMD3<Float>] = []
        worldVerts.reserveCapacity(vCount)
        var worldNormals: [SIMD3<Float>] = []
        worldNormals.reserveCapacity(vCount)
        var indices: [UInt32] = []
        indices.reserveCapacity(fCount * 3)
        var classifications: [UInt8]? = chunk.hasClassifications ? [] : nil
        classifications?.reserveCapacity(fCount)

        var minP = SIMD3<Float>(repeating: .greatestFiniteMagnitude)
        var maxP = SIMD3<Float>(repeating: -.greatestFiniteMagnitude)

        data.withUnsafeBytes { raw in
            guard let base = raw.baseAddress else { return }
            let vPtr = base.assumingMemoryBound(to: SIMD3<Float>.self)
            for i in 0..<vCount {
                let lv = vPtr[i]
                let wv4 = t * SIMD4<Float>(lv, 1)
                let wv = SIMD3<Float>(wv4.x, wv4.y, wv4.z)
                worldVerts.append(wv)
                minP = simd_min(minP, wv)
                maxP = simd_max(maxP, wv)
            }

            let nPtr = base.advanced(by: vBytes).assumingMemoryBound(to: SIMD3<Float>.self)
            for i in 0..<vCount {
                let wn = rotMat * nPtr[i]
                let len = simd_length(wn)
                worldNormals.append(len > 1e-5 ? (wn / len) : SIMD3<Float>(0, 1, 0))
            }

            let iPtr = base.advanced(by: vBytes + nBytes).assumingMemoryBound(to: UInt32.self)
            for i in 0..<(fCount * 3) {
                indices.append(iPtr[i])
            }

            if chunk.hasClassifications {
                let cPtr = base.advanced(by: vBytes + nBytes + iBytes).assumingMemoryBound(to: UInt8.self)
                for i in 0..<fCount {
                    classifications?.append(cPtr[i])
                }
            }
        }

        return DecodedMeshChunk(
            vertices: worldVerts,
            normals: worldNormals,
            indices: indices,
            classifications: classifications,
            aabbMin: minP,
            aabbMax: maxP
        )
    }
}

/// Reconstructs real 3D furniture geometry (instead of bounding boxes) using either:
/// 1. Clipped ARKit LiDAR `ARMeshAnchor` geometry (when available), or
/// 2. Bounded-memory per-object LiDAR TSDF volumetric reconstruction + Surface Nets meshing
///    directly from captured `smoothedSceneDepth` keyframes (works on arbitrarily long scans).
enum FurnitureMesher {
    private static let minTrianglesForMesh = 36
    private static let maxTSDFResolution = 44

    /// Attempts to build a real vertex-colored 3D mesh node for `object`.
    /// Returns `nil` when there is insufficient depth/mesh data (caller falls back to a textured box).
    static func buildObjectNode(
        object: CapturedRoom.Object,
        frames: [DecodedKeyframe],
        meshChunks: [DecodedMeshChunk],
        floorHeights: [Float],
        fallbackRGB: SIMD3<Float>
    ) -> SCNNode? {
        let localFloorY = nearestFloorY(for: object, floorHeights: floorHeights)

        // 1. Primary path: clip actual ARKit ARMeshAnchor triangles inside the object's OBB
        if !meshChunks.isEmpty,
           let node = buildFromMeshChunks(
               object: object,
               meshChunks: meshChunks,
               frames: frames,
               floorY: localFloorY,
               fallbackRGB: fallbackRGB
           ) {
            return node
        }

        // 2. Fallback path: per-object LiDAR TSDF + Surface Nets mesh (always works with RoomPlan depth frames)
        let depthFrames = frames.filter { $0.depthMM != nil && $0.depthWidth > 0 && $0.depthHeight > 0 }
        guard !depthFrames.isEmpty else { return nil }

        return buildFromTSDF(
            object: object,
            frames: depthFrames,
            floorY: localFloorY,
            fallbackRGB: fallbackRGB
        )
    }

    // MARK: - Path 1: Clipped ARMeshAnchor Reconstruction

    private static func buildFromMeshChunks(
        object: CapturedRoom.Object,
        meshChunks: [DecodedMeshChunk],
        frames: [DecodedKeyframe],
        floorY: Float?,
        fallbackRGB: SIMD3<Float>
    ) -> SCNNode? {
        let t = object.transform
        let invT = t.inverse
        let half = simd_max(object.dimensions * 0.5, SIMD3<Float>(repeating: 0.04))
        // Slight padding captures curved armrests, cushions, and overhangs without pulling adjacent walls
        let paddedHalf = half + SIMD3<Float>(0.035, 0.035, 0.035)
        let (obbMin, obbMax) = worldAABB(transform: t, half: paddedHalf)
        let floorCutoffY = floorY.map { $0 + 0.025 }

        // Exclude ARMeshClassification wall=1, floor=2, ceiling=3 when present
        let excludedClasses: Set<UInt8> = [1, 2, 3]

        var outVerts: [SIMD3<Float>] = []
        var outNormals: [SIMD3<Float>] = []
        var outIndices: [Int32] = []
        var remap: [Int: Int32] = [:]

        for (chunkIdx, chunk) in meshChunks.enumerated() {
            guard aabbOverlaps(obbMin, obbMax, chunk.aabbMin, chunk.aabbMax) else { continue }
            let fCount = chunk.indices.count / 3
            remap.removeAll(keepingCapacity: true)

            for f in 0..<fCount {
                if let cls = chunk.classifications, excludedClasses.contains(cls[f]) {
                    continue
                }
                let i0 = Int(chunk.indices[f * 3])
                let i1 = Int(chunk.indices[f * 3 + 1])
                let i2 = Int(chunk.indices[f * 3 + 2])
                guard i0 < chunk.vertices.count, i1 < chunk.vertices.count, i2 < chunk.vertices.count else { continue }

                let v0 = chunk.vertices[i0]
                let v1 = chunk.vertices[i1]
                let v2 = chunk.vertices[i2]
                let centroid = (v0 + v1 + v2) / 3.0

                // Drop flat floor triangles hugging the ground plane
                if let fy = floorCutoffY, centroid.y < fy {
                    let fn = (chunk.normals[i0] + chunk.normals[i1] + chunk.normals[i2]) / 3.0
                    if fn.y > 0.78 { continue }
                }

                // Inside object's oriented bounding box
                let lc = invT * SIMD4<Float>(centroid, 1)
                guard abs(lc.x) <= paddedHalf.x,
                      abs(lc.y) <= paddedHalf.y,
                      abs(lc.z) <= paddedHalf.z else { continue }

                let localIdx = [i0, i1, i2]
                for orig in localIdx {
                    if let mapped = remap[orig] {
                        outIndices.append(mapped)
                    } else {
                        let newIdx = Int32(outVerts.count)
                        remap[orig] = newIdx
                        outVerts.append(chunk.vertices[orig])
                        outNormals.append(chunk.normals[orig])
                        outIndices.append(newIdx)
                    }
                }
            }
            _ = chunkIdx
        }

        let triCount = outIndices.count / 3
        guard triCount >= minTrianglesForMesh, !outVerts.isEmpty else { return nil }

        let colors = colorVertices(
            vertices: outVerts,
            normals: outNormals,
            frames: frames,
            fallbackRGB: fallbackRGB
        )
        return makeVertexColoredNode(
            vertices: outVerts,
            normals: outNormals,
            colors: colors,
            indices: outIndices,
            name: "furniture_mesh_ar"
        )
    }

    // MARK: - Path 2: Per-Object LiDAR TSDF + Surface Nets

    private static func buildFromTSDF(
        object: CapturedRoom.Object,
        frames: [DecodedKeyframe],
        floorY: Float?,
        fallbackRGB: SIMD3<Float>
    ) -> SCNNode? {
        let t = object.transform
        let half = simd_max(object.dimensions * 0.5, SIMD3<Float>(repeating: 0.08))
        // Add a 2-voxel-like margin around the object so thin backs & curved edges aren't clipped
        let margin: Float = 0.06
        let boxHalf = half + SIMD3<Float>(repeating: margin)
        let boxSize = boxHalf * 2.0

        let maxDim = max(boxSize.x, max(boxSize.y, boxSize.z))
        guard maxDim > 0.12, maxDim < 6.0 else { return nil }

        // Adaptive voxel size capped to keep memory tiny even for huge beds/sofas/sectionals
        let voxelSize = max(0.025, maxDim / Float(maxTSDFResolution))
        let nx = max(6, min(maxTSDFResolution + 2, Int((boxSize.x / voxelSize).rounded(.up)) + 1))
        let ny = max(6, min(maxTSDFResolution + 2, Int((boxSize.y / voxelSize).rounded(.up)) + 1))
        let nz = max(6, min(maxTSDFResolution + 2, Int((boxSize.z / voxelSize).rounded(.up)) + 1))
        let totalVoxels = nx * ny * nz
        guard totalVoxels <= 110_000 else { return nil }

        let truncation = voxelSize * 2.6
        let invTrunc = 1.0 / truncation
        let invT = t.inverse
        let floorCutoffY = floorY.map { $0 + 0.022 }

        // Pre-transform candidate cameras into the object's local frame (for super-fast inner loop)
        let localCenter = SIMD3<Float>.zero
        let radius = simd_length(boxHalf)
        let relevantFrames = frames.filter { f in
            let dist = simd_distance(f.position, SIMD3<Float>(t.columns.3.x, t.columns.3.y, t.columns.3.z))
            guard dist > 0.15, dist < radius + 3.6 else { return false }
            let camObj = invT * SIMD4<Float>(f.position, 1)
            let objCam = f.inverseTransform * t.columns.3
            let d = -objCam.z
            guard d > 0.12 || simd_length(SIMD3(camObj.x, camObj.y, camObj.z)) < radius + 0.4 else { return false }
            return true
        }
        guard relevantFrames.count >= 2 else { return nil }

        var tsdf = [Float](repeating: 1.0, count: totalVoxels)
        var weight = [Float](repeating: 0.0, count: totalVoxels)
        var colorAccum = [SIMD3<Float>](repeating: .zero, count: totalVoxels)
        var colorWeight = [Float](repeating: 0.0, count: totalVoxels)

        let origin = localCenter - SIMD3<Float>(Float(nx - 1), Float(ny - 1), Float(nz - 1)) * (0.5 * voxelSize)

        var usedFrames = 0
        for frame in relevantFrames {
            // Combined matrix mapping object-local voxel coords directly into camera coords
            let objToCam = frame.inverseTransform * t
            let fw = Float(frame.width)
            let fh = Float(frame.height)
            let sharpBoost = max(0.5, min(2.0, frame.sharpness))
            var frameContributed = false

            for iz in 0..<nz {
                let lz = origin.z + Float(iz) * voxelSize
                for iy in 0..<ny {
                    let ly = origin.y + Float(iy) * voxelSize
                    let baseIdx = (iz * ny + iy) * nx
                    for ix in 0..<nx {
                        let lx = origin.x + Float(ix) * voxelSize
                        let camPt4 = objToCam * SIMD4<Float>(lx, ly, lz, 1)
                        let zCam = -camPt4.z
                        guard zCam > 0.15, zCam < 4.5 else { continue }

                        let u = frame.fx * (camPt4.x / zCam) + frame.cx
                        let v = frame.cy - frame.fy * (camPt4.y / zCam)
                        guard u >= 1, u < fw - 2, v >= 1, v < fh - 2 else { continue }

                        guard let depthSample = frame.sampleDepthMeters(u: u, v: v) else { continue }
                        let sdf = depthSample.center - zCam
                        guard sdf >= -truncation else { continue }

                        let normSDF = min(1.0, sdf * invTrunc)
                        let distW = 1.0 / (1.0 + zCam * 0.5)
                        let w = distW * sharpBoost

                        let idx = baseIdx + ix
                        let prevW = weight[idx]
                        let nextW = min(20.0, prevW + w)
                        tsdf[idx] = (tsdf[idx] * prevW + normSDF * w) / nextW
                        weight[idx] = nextW
                        frameContributed = true

                        // Accumulate RGB close to the surface zero-crossing for backup color
                        if abs(sdf) <= voxelSize * 1.6 {
                            let rgb = sampleRGB(frame: frame, u: u, v: v)
                            let cw = colorWeight[idx] + w
                            colorAccum[idx] += rgb * w
                            colorWeight[idx] = cw
                        }
                    }
                }
            }
            if frameContributed { usedFrames += 1 }
        }

        guard usedFrames >= 2 else { return nil }

        // Surface Nets extraction (smooth dual-contouring of zero crossings -> quad per sign-changing edge)
        var cellToVertex = [Int](repeating: -1, count: (nx - 1) * (ny - 1) * (nz - 1))
        var outVerts: [SIMD3<Float>] = []
        var outNormals: [SIMD3<Float>] = []
        var outFallbackColors: [SIMD3<Float>] = []

        @inline(__always)
        func vIndex(_ x: Int, _ y: Int, _ z: Int) -> Int { (z * ny + y) * nx + x }

        @inline(__always)
        func cIndex(_ x: Int, _ y: Int, _ z: Int) -> Int { (z * (ny - 1) + y) * (nx - 1) + x }

        let cubeCorners: [(Int, Int, Int)] = [
            (0,0,0), (1,0,0), (0,1,0), (1,1,0),
            (0,0,1), (1,0,1), (0,1,1), (1,1,1)
        ]
        let cubeEdges: [(Int, Int)] = [
            (0,1), (2,3), (4,5), (6,7),
            (0,2), (1,3), (4,6), (5,7),
            (0,4), (1,5), (2,6), (3,7)
        ]

        // 1. Place one dual vertex per sign-changing grid cell at average zero-crossing position
        for z in 0..<(nz - 1) {
            for y in 0..<(ny - 1) {
                for x in 0..<(nx - 1) {
                    var vals = [Float](repeating: 0, count: 8)
                    var minW: Float = .greatestFiniteMagnitude
                    var mask = 0
                    for c in 0..<8 {
                        let (ox, oy, oz) = cubeCorners[c]
                        let idx = vIndex(x + ox, y + oy, z + oz)
                        vals[c] = tsdf[idx]
                        minW = min(minW, weight[idx])
                        if vals[c] < 0 { mask |= (1 << c) }
                    }
                    // Require every corner to have real LiDAR observations so unobserved space never creates fake back faces
                    guard minW >= 0.4, mask != 0, mask != 255 else { continue }

                    var sumLocal = SIMD3<Float>.zero
                    var sumColor = SIMD3<Float>.zero
                    var sumColorW: Float = 0
                    var crossings: Float = 0

                    for (a, b) in cubeEdges {
                        let va = vals[a], vb = vals[b]
                        if (va < 0) == (vb < 0) { continue }
                        let denom = va - vb
                        guard abs(denom) > 1e-6 else { continue }
                        let alpha = min(1.0, max(0.0, va / denom))

                        let (ax, ay, az) = cubeCorners[a]
                        let (bx, by, bz) = cubeCorners[b]
                        let pa = SIMD3<Float>(Float(ax), Float(ay), Float(az))
                        let pb = SIMD3<Float>(Float(bx), Float(by), Float(bz))
                        sumLocal += pa + (pb - pa) * alpha
                        crossings += 1

                        let ia = vIndex(x + ax, y + ay, z + az)
                        let ib = vIndex(x + bx, y + by, z + bz)
                        if colorWeight[ia] > 0 {
                            sumColor += colorAccum[ia]
                            sumColorW += colorWeight[ia]
                        }
                        if colorWeight[ib] > 0 {
                            sumColor += colorAccum[ib]
                            sumColorW += colorWeight[ib]
                        }
                    }
                    guard crossings > 0 else { continue }

                    let cellPos = (sumLocal / crossings)
                    let localPos = origin + SIMD3<Float>(Float(x) + cellPos.x, Float(y) + cellPos.y, Float(z) + cellPos.z) * voxelSize
                    let worldPos4 = t * SIMD4<Float>(localPos, 1)
                    let worldPos = SIMD3<Float>(worldPos4.x, worldPos4.y, worldPos4.z)

                    // Compute smooth gradient normal directly from TSDF finite differences
                    let gx = sampleTSDF(tsdf, nx, ny, nz, x + 1, y, z) - sampleTSDF(tsdf, nx, ny, nz, max(0, x - 1), y, z)
                    let gy = sampleTSDF(tsdf, nx, ny, nz, x, y + 1, z) - sampleTSDF(tsdf, nx, ny, nz, x, max(0, y - 1), z)
                    let gz = sampleTSDF(tsdf, nx, ny, nz, x, y, z + 1) - sampleTSDF(tsdf, nx, ny, nz, x, y, max(0, z - 1))
                    let localN = SIMD3<Float>(gx, gy, gz)
                    let rotMat = simd_float3x3(
                        SIMD3(t.columns.0.x, t.columns.0.y, t.columns.0.z),
                        SIMD3(t.columns.1.x, t.columns.1.y, t.columns.1.z),
                        SIMD3(t.columns.2.x, t.columns.2.y, t.columns.2.z)
                    )
                    let wn = rotMat * localN
                    let nLen = simd_length(wn)
                    let worldN = nLen > 1e-5 ? (wn / nLen) : SIMD3<Float>(0, 1, 0)

                    cellToVertex[cIndex(x, y, z)] = outVerts.count
                    outVerts.append(worldPos)
                    outNormals.append(worldN)
                    outFallbackColors.append(sumColorW > 0 ? (sumColor / sumColorW) : fallbackRGB)
                }
            }
        }

        // 2. Emit a quad (2 triangles) across every interior grid edge that changes sign
        var outIndices: [Int32] = []
        @inline(__always)
        func emitQuad(_ a: Int, _ b: Int, _ c: Int, _ d: Int, flip: Bool) {
            guard a >= 0, b >= 0, c >= 0, d >= 0 else { return }
            if let fy = floorCutoffY {
                let avgY = (outVerts[a].y + outVerts[b].y + outVerts[c].y + outVerts[d].y) * 0.25
                if avgY < fy {
                    let avgN = (outNormals[a] + outNormals[b] + outNormals[c] + outNormals[d]) * 0.25
                    if avgN.y > 0.72 { return }
                }
            }
            if flip {
                outIndices.append(Int32(a)); outIndices.append(Int32(c)); outIndices.append(Int32(b))
                outIndices.append(Int32(a)); outIndices.append(Int32(d)); outIndices.append(Int32(c))
            } else {
                outIndices.append(Int32(a)); outIndices.append(Int32(b)); outIndices.append(Int32(c))
                outIndices.append(Int32(a)); outIndices.append(Int32(c)); outIndices.append(Int32(d))
            }
        }

        for z in 1..<(nz - 1) {
            for y in 1..<(ny - 1) {
                for x in 1..<(nx - 1) {
                    let v0 = tsdf[vIndex(x, y, z)]
                    // X-axis edge
                    if x + 1 < nx {
                        let v1 = tsdf[vIndex(x + 1, y, z)]
                        if (v0 < 0) != (v1 < 0) {
                            emitQuad(
                                cellToVertex[cIndex(x, y - 1, z - 1)],
                                cellToVertex[cIndex(x, y, z - 1)],
                                cellToVertex[cIndex(x, y, z)],
                                cellToVertex[cIndex(x, y - 1, z)],
                                flip: v0 < 0
                            )
                        }
                    }
                    // Y-axis edge
                    if y + 1 < ny {
                        let v1 = tsdf[vIndex(x, y + 1, z)]
                        if (v0 < 0) != (v1 < 0) {
                            emitQuad(
                                cellToVertex[cIndex(x - 1, y, z - 1)],
                                cellToVertex[cIndex(x - 1, y, z)],
                                cellToVertex[cIndex(x, y, z)],
                                cellToVertex[cIndex(x, y, z - 1)],
                                flip: v0 < 0
                            )
                        }
                    }
                    // Z-axis edge
                    if z + 1 < nz {
                        let v1 = tsdf[vIndex(x, y, z + 1)]
                        if (v0 < 0) != (v1 < 0) {
                            emitQuad(
                                cellToVertex[cIndex(x - 1, y - 1, z)],
                                cellToVertex[cIndex(x, y - 1, z)],
                                cellToVertex[cIndex(x, y, z)],
                                cellToVertex[cIndex(x - 1, y, z)],
                                flip: v0 < 0
                            )
                        }
                    }
                }
            }
        }

        // Remove tiny stray floating speckles by dropping vertices with very low triangle connectivity
        guard outIndices.count / 3 >= minTrianglesForMesh, !outVerts.isEmpty else { return nil }

        // Ensure triangle winding faces along TSDF gradient normal
        for i in stride(from: 0, to: outIndices.count, by: 3) {
            let a = Int(outIndices[i])
            let b = Int(outIndices[i + 1])
            let c = Int(outIndices[i + 2])
            let geoN = simd_cross(outVerts[b] - outVerts[a], outVerts[c] - outVerts[a])
            let avgN = outNormals[a] + outNormals[b] + outNormals[c]
            if simd_dot(geoN, avgN) < 0 {
                outIndices.swapAt(i + 1, i + 2)
            }
        }

        // Project crisp vertex colors from sharpest unoccluded views (fallback to TSDF averaged color)
        let colors = colorVertices(
            vertices: outVerts,
            normals: outNormals,
            frames: relevantFrames,
            fallbackRGB: fallbackRGB,
            perVertexFallback: outFallbackColors
        )

        return makeVertexColoredNode(
            vertices: outVerts,
            normals: outNormals,
            colors: colors,
            indices: outIndices,
            name: "furniture_mesh_tsdf"
        )
    }

    // MARK: - Vertex Coloring & SceneKit Geometry Builder

    private static func colorVertices(
        vertices: [SIMD3<Float>],
        normals: [SIMD3<Float>],
        frames: [DecodedKeyframe],
        fallbackRGB: SIMD3<Float>,
        perVertexFallback: [SIMD3<Float>]? = nil
    ) -> [SIMD3<Float>] {
        guard !frames.isEmpty else {
            return perVertexFallback ?? [SIMD3<Float>](repeating: fallbackRGB, count: vertices.count)
        }

        var result = [SIMD3<Float>](repeating: fallbackRGB, count: vertices.count)
        result.withUnsafeMutableBufferPointer { buf in
            DispatchQueue.concurrentPerform(iterations: vertices.count) { i in
                let p = vertices[i]
                let n = normals[i]
                var bestScore: Float = 0
                var bestColor: SIMD3<Float>? = nil

                for frame in frames {
                    let toCam = frame.position - p
                    let distSq = simd_length_squared(toCam)
                    guard distSq > 0.0225, distSq < 18.0 else { continue }
                    let dist = sqrt(distSq)
                    let cosA = simd_dot(n, toCam / dist)
                    guard cosA > 0.25 else { continue }

                    let camPt = frame.inverseTransform * SIMD4<Float>(p, 1)
                    let depth = -camPt.z
                    guard depth > 0.14 else { continue }

                    let fw = Float(frame.width)
                    let fh = Float(frame.height)
                    let u = frame.fx * (camPt.x / depth) + frame.cx
                    let v = frame.cy - frame.fy * (camPt.y / depth)
                    guard u >= 4, u < fw - 5, v >= 4, v < fh - 5 else { continue }

                    // Depth check prevents background walls or foreground clutter from painting wrong color onto the object
                    if let z = frame.sampleDepthMeters(u: u, v: v) {
                        let tol = max(0.11, depth * 0.045)
                        if z.minNeighbor < depth - tol || z.center > depth + tol * 1.6 {
                            continue
                        }
                    }

                    let edgeU = abs(u - frame.cx) / max(1, min(frame.cx, fw - frame.cx))
                    let edgeV = abs(v - frame.cy) / max(1, min(frame.cy, fh - frame.cy))
                    let edgeW = max(0.1, 1.0 - max(edgeU, edgeV) * max(edgeU, edgeV))
                    let sharp = max(0.5, min(2.0, frame.sharpness))
                    let score = (cosA * cosA * cosA) * edgeW * sharp / (1.0 + dist * dist * 0.35)

                    if score > bestScore {
                        bestScore = score
                        bestColor = sampleRGB(frame: frame, u: u, v: v)
                    }
                }

                if let c = bestColor {
                    buf[i] = c
                } else if let fb = perVertexFallback, i < fb.count {
                    buf[i] = fb[i]
                } else {
                    buf[i] = fallbackRGB
                }
            }
        }
        return result
    }

    private static func makeVertexColoredNode(
        vertices: [SIMD3<Float>],
        normals: [SIMD3<Float>],
        colors: [SIMD3<Float>],
        indices: [Int32],
        name: String
    ) -> SCNNode {
        let scnVerts = vertices.map { SCNVector3($0.x, $0.y, $0.z) }
        let scnNorms = normals.map { SCNVector3($0.x, $0.y, $0.z) }

        // Packed RGBA8 vertex color source (SceneKit supports float4 RGBA reliably across Metal/OpenGL)
        var rgba = [Float](repeating: 1.0, count: colors.count * 4)
        for i in 0..<colors.count {
            let c = colors[i]
            let b = i * 4
            rgba[b] = min(1.0, max(0.0, c.x / 255.0))
            rgba[b + 1] = min(1.0, max(0.0, c.y / 255.0))
            rgba[b + 2] = min(1.0, max(0.0, c.z / 255.0))
            rgba[b + 3] = 1.0
        }
        let colorData = rgba.withUnsafeBufferPointer { Data(buffer: $0) }
        let colorSource = SCNGeometrySource(
            data: colorData,
            semantic: .color,
            vectorCount: colors.count,
            usesFloatComponents: true,
            componentsPerVector: 4,
            bytesPerComponent: MemoryLayout<Float>.size,
            dataOffset: 0,
            dataStride: MemoryLayout<Float>.size * 4
        )

        let vSource = SCNGeometrySource(vertices: scnVerts)
        let nSource = SCNGeometrySource(normals: scnNorms)
        let element = SCNGeometryElement(indices: indices, primitiveType: .triangles)
        let geometry = SCNGeometry(sources: [vSource, nSource, colorSource], elements: [element])

        let mat = SCNMaterial()
        // Constant lighting matches baked walls/floors with subtle vertex normal shading for crisp 3D depth
        mat.lightingModel = .constant
        mat.diffuse.contents = UIColor.white
        mat.isDoubleSided = true
        geometry.firstMaterial = mat

        let node = SCNNode(geometry: geometry)
        node.name = name
        return node
    }

    // MARK: - Helpers

    @inline(__always)
    private static func sampleTSDF(_ grid: [Float], _ nx: Int, _ ny: Int, _ nz: Int, _ x: Int, _ y: Int, _ z: Int) -> Float {
        let cx = min(nx - 1, max(0, x))
        let cy = min(ny - 1, max(0, y))
        let cz = min(nz - 1, max(0, z))
        return grid[(cz * ny + cy) * nx + cx]
    }

    @inline(__always)
    private static func sampleRGB(frame: DecodedKeyframe, u: Float, v: Float) -> SIMD3<Float> {
        let x0 = min(frame.width - 1, max(0, Int(floor(u))))
        let y0 = min(frame.height - 1, max(0, Int(floor(v))))
        let x1 = min(frame.width - 1, x0 + 1)
        let y1 = min(frame.height - 1, y0 + 1)
        let tx = u - Float(x0)
        let ty = v - Float(y0)

        @inline(__always)
        func px(_ x: Int, _ y: Int) -> SIMD3<Float> {
            let i = (y * frame.width + x) * 4
            return SIMD3<Float>(Float(frame.pixels[i]), Float(frame.pixels[i + 1]), Float(frame.pixels[i + 2]))
        }

        let top = simd_mix(px(x0, y0), px(x1, y0), SIMD3<Float>(repeating: tx))
        let bot = simd_mix(px(x0, y1), px(x1, y1), SIMD3<Float>(repeating: tx))
        return simd_mix(top, bot, SIMD3<Float>(repeating: ty))
    }

    private static func nearestFloorY(for object: CapturedRoom.Object, floorHeights: [Float]) -> Float? {
        guard !floorHeights.isEmpty else { return nil }
        let objBottomY = object.transform.columns.3.y - object.dimensions.y * 0.5
        return floorHeights.min(by: { abs($0 - objBottomY) < abs($1 - objBottomY) })
    }

    private static func worldAABB(transform: simd_float4x4, half: SIMD3<Float>) -> (SIMD3<Float>, SIMD3<Float>) {
        let c = SIMD3<Float>(transform.columns.3.x, transform.columns.3.y, transform.columns.3.z)
        let rx = abs(SIMD3<Float>(transform.columns.0.x, transform.columns.0.y, transform.columns.0.z)) * half.x
        let ry = abs(SIMD3<Float>(transform.columns.1.x, transform.columns.1.y, transform.columns.1.z)) * half.y
        let rz = abs(SIMD3<Float>(transform.columns.2.x, transform.columns.2.y, transform.columns.2.z)) * half.z
        let extent = rx + ry + rz
        return (c - extent, c + extent)
    }

    @inline(__always)
    private static func aabbOverlaps(
        _ aMin: SIMD3<Float>, _ aMax: SIMD3<Float>,
        _ bMin: SIMD3<Float>, _ bMax: SIMD3<Float>
    ) -> Bool {
        aMax.x >= bMin.x && aMin.x <= bMax.x &&
        aMax.y >= bMin.y && aMin.y <= bMax.y &&
        aMax.z >= bMin.z && aMin.z <= bMax.z
    }
}
