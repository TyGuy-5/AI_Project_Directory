import CoreGraphics
import Foundation

/// Shared 2D normalized-space collision, reflection, and interpolation helpers.
enum Physics2D {
    static func clamp(_ value: CGFloat, min minVal: CGFloat, max maxVal: CGFloat) -> CGFloat {
        Swift.max(minVal, Swift.min(maxVal, value))
    }

    static func clamp(_ value: Double, min minVal: Double, max maxVal: Double) -> Double {
        Swift.max(minVal, Swift.min(maxVal, value))
    }

    static func lerp(_ a: CGFloat, _ b: CGFloat, t: CGFloat) -> CGFloat {
        a + (b - a) * t
    }

    static func distance(_ a: CGPoint, _ b: CGPoint) -> CGFloat {
        hypot(a.x - b.x, a.y - b.y)
    }

    /// Clamps a point inside normalized bounds [minX...maxX, minY...maxY] and reflects velocity on impact.
    static func bounceInBounds(
        position: inout CGPoint,
        velocity: inout CGVector,
        minX: CGFloat,
        maxX: CGFloat,
        minY: CGFloat,
        maxY: CGFloat
    ) {
        if position.x < minX {
            position.x = minX
            velocity.dx = abs(velocity.dx)
        } else if position.x > maxX {
            position.x = maxX
            velocity.dx = -abs(velocity.dx)
        }

        if position.y < minY {
            position.y = minY
            velocity.dy = abs(velocity.dy)
        } else if position.y > maxY {
            position.y = maxY
            velocity.dy = -abs(velocity.dy)
        }
    }

    /// Returns normalized collision normal if distance between two circles is below threshold.
    static func collisionNormal(from source: CGPoint, to target: CGPoint, threshold: CGFloat) -> CGVector? {
        let dx = target.x - source.x
        let dy = target.y - source.y
        let dist = hypot(dx, dy)
        guard dist < threshold && dist > 0.0001 else { return nil }
        return CGVector(dx: dx / dist, dy: dy / dist)
    }
}
