import UIKit
import SceneKit
import RoomPlan
import simd

/// A detected piece of furniture, used to stop it being painted onto surfaces behind it.
struct Box {
    let inverse: simd_float4x4
    let half: SIMD3<Float>

    func blocks(_ from: SIMD3<Float>, _ to: SIMD3<Float>) -> Bool {
        let a = inverse * SIMD4(from, 1), b = inverse * SIMD4(to, 1)
        var near: Float = 0, far: Float = 0.98
        for k in 0..<3 {
            let d = b[k] - a[k]
            if abs(d) < 1e-6 {
                if abs(a[k]) > half[k] { return false }
                continue
            }
            let t1 = (-half[k] - a[k]) / d, t2 = (half[k] - a[k]) / d
            near = max(near, min(t1, t2))
            far = min(far, max(t1, t2))
            if near > far { return false }
        }
        return true
    }
}

enum TextureBaker {
    static let texelsPerMeter: Float = 64

    static func node(room: CapturedRoom, frames: [Keyframe]) -> (node: SCNNode, floorY: Float) {
        let root = SCNNode()
        let boxes = room.objects.map { Box(inverse: $0.transform.inverse, half: $0.dimensions / 2) }
        let walls = room.walls.map { Box(inverse: $0.transform.inverse, half: $0.dimensions / 2) }
        let blockers = walls + boxes

        // 2. Measure the floor along the longest wall, not along AR's axes
        let longest = room.walls.max { $0.dimensions.x < $1.dimensions.x }!
        let direction = xyz(longest.transform.columns.0)
        let a = simd_normalize(SIMD3<Float>(direction.x, 0, direction.z))
        let b = simd_cross(SIMD3<Float>(0, 1, 0), a)
        var low = SIMD2<Float>(repeating: .greatestFiniteMagnitude)
        var high = -low
        var floorY = Float.greatestFiniteMagnitude

        let gaps = room.openings + room.doors.filter { (door: CapturedRoom.Surface) -> Bool in
            if case .door(let isOpen) = door.category { return isOpen }
            return false
        }

        for wall in room.walls {
            var t = wall.transform
            let center = xyz(t.columns.3)
            let w = wall.dimensions.x, h = wall.dimensions.y
            // Turn each wall to face the frames that could actually see it
            let normal = xyz(t.columns.2)
            var votes: Float = 0
            for offset: Float in [-0.35, 0, 0.35] {
                let p = center + xyz(t.columns.0) * (offset * w)
                for f in frames where project(p, f, f.transform.inverse) != nil
                    && !walls.contains(where: { $0.blocks(f.position, p) }) {
                    votes += simd_dot(f.position - p, normal) > 0 ? 1 : -1
                }
            }
            if votes == 0 {   // no clear view: fall back to the nearest camera
                let nearest = frames.min {
                    simd_distance($0.position, center) < simd_distance($1.position, center)
                }!
                votes = simd_dot(nearest.position - center, normal)
            }
            if votes < 0 {
                t.columns.0 = -t.columns.0
                t.columns.2 = -t.columns.2
            }
            let local = t.inverse
            let holes: [(x: ClosedRange<Float>, y: ClosedRange<Float>)] = gaps.compactMap { gap in
                let c = local * gap.transform.columns.3
                let half = gap.dimensions / 2
                guard abs(c.z) < 0.3, abs(c.x) < w / 2 else { return nil }
                return (x: (c.x - half.x)...(c.x + half.x), y: (c.y - half.y)...(c.y + half.y))
            }
            // Split the wall at the hole edges and build only the solid pieces
            let xs = ([-w / 2, w / 2] + holes.flatMap { [$0.x.lowerBound, $0.x.upperBound] })
                .map { min(w / 2, max(-w / 2, $0)) }.sorted()
            let ys = ([-h / 2, h / 2] + holes.flatMap { [$0.y.lowerBound, $0.y.upperBound] })
                .map { min(h / 2, max(-h / 2, $0)) }.sorted()
            for (x0, x1) in zip(xs, xs.dropFirst()) {
                for (y0, y1) in zip(ys, ys.dropFirst()) where x1 - x0 > 0.02 && y1 - y0 > 0.02 {
                    let x = (x0 + x1) / 2, y = (y0 + y1) / 2
                    if holes.contains(where: { $0.x.contains(x) && $0.y.contains(y) }) { continue }
                    var piece = t
                    piece.columns.3 = t * SIMD4<Float>(x, y, 0, 1)
                    root.addChildNode(plane(piece, x1 - x0, y1 - y0, frames, blockers))
                }
            }
            for side: Float in [-0.5, 0.5] {
                let end = center + xyz(t.columns.0) * (side * w)
                let q = SIMD2<Float>(simd_dot(end, a), simd_dot(end, b))
                low = simd_min(low, q)
                high = simd_max(high, q)
                floorY = min(floorY, end.y - h / 2)
            }
        }

        let mid = (low + high) / 2
        let origin = a * mid.x + b * mid.y + SIMD3<Float>(0, floorY, 0)
        let floor = simd_float4x4(SIMD4<Float>(a, 0), SIMD4<Float>(b, 0),
                                  SIMD4<Float>(0, 1, 0, 0), SIMD4<Float>(origin, 1))
        root.addChildNode(plane(floor, high.x - low.x, high.y - low.y, frames, blockers))

        // Furniture as shaded blocks
        for object in room.objects {
            let d = object.dimensions
            let box = SCNBox(width: CGFloat(d.x), height: CGFloat(d.y),
                             length: CGFloat(d.z), chamferRadius: 0.02)
            box.materials = [0.5, 0.4, 0.45, 0.35, 0.6, 0.25].map { (shade: CGFloat) -> SCNMaterial in
                let m = SCNMaterial()
                m.lightingModel = .constant
                m.diffuse.contents = UIColor(white: shade, alpha: 1)
                return m
            }
            let node = SCNNode(geometry: box)
            node.simdTransform = object.transform
            root.addChildNode(node)
        }
        return (root, floorY)
    }

    private static func xyz(_ v: SIMD4<Float>) -> SIMD3<Float> { SIMD3(v.x, v.y, v.z) }

    private static func plane(_ t: simd_float4x4, _ w: Float, _ h: Float,
                              _ frames: [Keyframe], _ boxes: [Box]) -> SCNNode {
        let geometry = SCNPlane(width: CGFloat(w), height: CGFloat(h))
        let material = geometry.firstMaterial!
        material.lightingModel = .constant
        material.diffuse.contents = bake(t, w, h, frames, boxes)
        let node = SCNNode(geometry: geometry)
        node.simdTransform = t
        return node
    }

    private static func project(_ p: SIMD3<Float>, _ f: Keyframe, _ toCamera: simd_float4x4)
        -> (u: Float, v: Float, depth: Float)? {
        let c = toCamera * SIMD4<Float>(p.x, p.y, p.z, 1)
        let depth: Float = -c.z
        if depth < 0.1 { return nil }
        let u: Float = f.fx * c.x / depth + f.cx
        let v: Float = f.cy - f.fy * c.y / depth
        guard u >= 0, v >= 0, u < Float(f.width), v < Float(f.height) else { return nil }
        return (u, v, depth)
    }

    private static func bake(_ t: simd_float4x4, _ w: Float, _ h: Float,
                             _ frames: [Keyframe], _ boxes: [Box]) -> UIImage {
        let tw = max(1, min(768, Int(w * texelsPerMeter)))
        let th = max(1, min(768, Int(h * texelsPerMeter)))
        let center = xyz(t.columns.3), right = xyz(t.columns.0)
        let up = xyz(t.columns.1), normal = xyz(t.columns.2)

        func point(_ a: Float, _ b: Float) -> SIMD3<Float> {   // a, b are 0...1
            let across: Float = (a - 0.5) * w
            let down: Float = (0.5 - b) * h
            return center + right * across + up * down
        }
        // Skip frames that can't see this surface (the main speed-up)
        let visible: [(Keyframe, simd_float4x4)] = frames.compactMap { f in
            guard simd_dot(f.position - center, normal) > 0 else { return nil }
            let inverse = f.transform.inverse
            let outside: [[Float]] = [(0, 0), (1, 0), (0, 1), (1, 1)].map { (a, b) -> [Float] in
                let p = point(Float(a), Float(b))
                let c = inverse * SIMD4<Float>(p.x, p.y, p.z, 1)
                let d: Float = -c.z
                let u: Float = f.fx * c.x + f.cx * d
                let v: Float = f.cy * d - f.fy * c.y
                return [0.1 - d, -u, u - Float(f.width) * d, -v, v - Float(f.height) * d]
            }
            let missed = (0..<5).contains { k in outside.allSatisfy { $0[k] > 0 } }
            return missed ? nil : (f, inverse)
        }

        var out = [UInt8](repeating: 255, count: tw * th * 4)
        out.withUnsafeMutableBufferPointer { buffer in
            // One row per task, spread across all CPU cores
            DispatchQueue.concurrentPerform(iterations: th) { y in
                for x in 0..<tw {
                    let p = point((Float(x) + 0.5) / Float(tw), (Float(y) + 0.5) / Float(th))
                    var color = SIMD3<Float>(repeating: 0)
                    var total: Float = 0
                    for (f, inverse) in visible {
                        guard let s = project(p, f, inverse),
                              !boxes.contains(where: { $0.blocks(f.position, p) }) else { continue }
                        let facing: Float = simd_dot(simd_normalize(f.position - p), normal)
                        let edge: Float = max(abs(s.u - f.cx) / f.cx, abs(s.v - f.cy) / f.cy)
                        let score: Float = max(0, facing) * max(0.01, 1 - edge) / (1 + s.depth * 0.3)
                        let squared = score * score
                        let weight: Float = squared * squared * squared + 1e-12
                        let i = (Int(s.v) * f.width + Int(s.u)) * 4
                        let r = Float(f.pixels[i])
                        let g = Float(f.pixels[i + 1])
                        let b = Float(f.pixels[i + 2])
                        color += SIMD3<Float>(r, g, b) * weight
                        total += weight
                    }
                    let c = total > 0 ? color / total : SIMD3<Float>(repeating: 80)
                    let n = (y * tw + x) * 4
                    for k in 0..<3 { buffer[n + k] = UInt8(min(255, max(0, c[k]))) }
                }
            }
        }
        let provider = CGDataProvider(data: Data(out) as CFData)!
        let info = CGBitmapInfo(rawValue: CGImageAlphaInfo.noneSkipLast.rawValue)
        let image = CGImage(width: tw, height: th, bitsPerComponent: 8, bitsPerPixel: 32,
                            bytesPerRow: tw * 4, space: CGColorSpace(name: CGColorSpace.sRGB)!,
                            bitmapInfo: info, provider: provider, decode: nil,
                            shouldInterpolate: true, intent: .defaultIntent)!
        return UIImage(cgImage: image)
    }
}
