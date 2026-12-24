import SwiftUI
import simd
import Darwin

struct WireframeGlobeView: View {
    @Binding var orientation: simd_quatf
    @Binding var lockToGPS: Bool
    let gpsLatDeg: Double?
    let gpsLonDeg: Double?
    let headingDeg: Double?

    @State private var lastTranslation: CGSize = .zero

    private static let continents: [[(Double, Double)]] = [
        [(60, -140), (70, -160), (68, -95), (52, -55), (30, -81), (20, -97), (15, -85), (32, -117), (49, -125), (60, -140)],
        [(10, -75), (5, -50), (-15, -39), (-35, -54), (-54, -68), (-40, -74), (-5, -81), (10, -75)],
        [(36, -9), (51, 2), (60, 10), (70, 28), (55, 38), (42, 28), (36, -9)],
        [(35, -6), (32, 32), (12, 51), (-34, 25), (-34, 18), (5, -10), (20, -17), (35, -6)],
        [(42, 28), (68, 60), (72, 130), (55, 160), (35, 138), (22, 114), (8, 77), (25, 58), (42, 28)],
        [(-12, 130), (-20, 149), (-38, 148), (-34, 115), (-20, 114), (-12, 130)]
    ]

    /// Returns a quaternion that centers `(latDeg, lonDeg)` facing the viewer (+Z).
    static func orientationFor(latDeg: Double, lonDeg: Double) -> simd_quatf {
        let qLon = simd_quatf(angle: Float(-lonDeg * .pi / 180.0), axis: SIMD3<Float>(0, 1, 0))
        let qLat = simd_quatf(angle: Float(latDeg * .pi / 180.0), axis: SIMD3<Float>(1, 0, 0))
        return simd_normalize(qLat * qLon)
    }

    var body: some View {
        Canvas { ctx, size in
            let center = CGPoint(x: size.width / 2, y: size.height / 2)
            let radius = Swift.min(size.width, size.height) * 0.44

            ctx.fill(
                Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)),
                with: .color(LabTheme.cardSurface)
            )
            ctx.stroke(
                Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)),
                with: .color(LabTheme.cobalt),
                lineWidth: 1.5
            )

            // 1. Latitude rings (parallels)
            for lat in stride(from: -75.0, through: 75.0, by: 15.0) {
                let pts = stride(from: -180.0, through: 180.0, by: 6.0).map { lon in
                    geoToCartesian(latDeg: lat, lonDeg: lon)
                }
                let isEquator = lat == 0
                drawDepthSplitCurve(
                    points: pts,
                    center: center,
                    radius: radius,
                    frontColor: isEquator ? LabTheme.cobalt.opacity(0.65) : LabTheme.cobalt.opacity(0.45),
                    backColor: LabTheme.hairline.opacity(0.45),
                    frontWidth: isEquator ? 1.2 : 0.85,
                    backWidth: 0.6,
                    ctx: &ctx
                )
            }

            // 2. Longitude rings (meridians)
            for lon in stride(from: -180.0, to: 180.0, by: 15.0) {
                let pts = stride(from: -90.0, through: 90.0, by: 6.0).map { lat in
                    geoToCartesian(latDeg: lat, lonDeg: lon)
                }
                let isPrime = lon == 0
                drawDepthSplitCurve(
                    points: pts,
                    center: center,
                    radius: radius,
                    frontColor: isPrime ? LabTheme.cobalt.opacity(0.65) : LabTheme.cobalt.opacity(0.45),
                    backColor: LabTheme.hairline.opacity(0.45),
                    frontWidth: isPrime ? 1.2 : 0.85,
                    backWidth: 0.6,
                    ctx: &ctx
                )
            }

            // 3. Continents (depth-split)
            for poly in Self.continents {
                let pts = poly.map { geoToCartesian(latDeg: $0.0, lonDeg: $0.1) }
                drawDepthSplitCurve(
                    points: pts,
                    center: center,
                    radius: radius,
                    frontColor: LabTheme.teal.opacity(0.92),
                    backColor: LabTheme.teal.opacity(0.22),
                    frontWidth: 1.3,
                    backWidth: 0.75,
                    ctx: &ctx
                )
            }

            // 4. Live GPS fix marker + 3D-rotated heading vector
            if let gLat = gpsLatDeg, let gLon = gpsLonDeg {
                let rawPos = geoToCartesian(latDeg: gLat, lonDeg: gLon)
                let gps3D = orientation.act(rawPos)
                let markerPt = project(gps3D, center: center, radius: radius)
                let isFront = gps3D.z >= 0

                if let hdg = headingDeg {
                    let hRad = Float(hdg * .pi / 180.0)
                    let latRad = Float(gLat * .pi / 180.0)
                    let lonRad = Float(gLon * .pi / 180.0)
                    // Local North and East tangent vectors on the unit sphere
                    let east = SIMD3<Float>(cos(lonRad), 0, -sin(lonRad))
                    let north = SIMD3<Float>(-sin(latRad) * sin(lonRad), cos(latRad), -sin(latRad) * cos(lonRad))
                    let tangentDir = north * cos(hRad) + east * sin(hRad)
                    let tip3D = orientation.act(simd_normalize(rawPos + tangentDir * 0.22))
                    let tipPt = project(tip3D, center: center, radius: radius)
                    var arrow = Path()
                    arrow.move(to: markerPt)
                    arrow.addLine(to: tipPt)
                    ctx.stroke(arrow, with: .color(LabTheme.crimson.opacity(isFront ? 1.0 : 0.3)), lineWidth: 2.2)
                }

                let rect = CGRect(x: markerPt.x - 5, y: markerPt.y - 5, width: 10, height: 10)
                ctx.fill(Path(ellipseIn: rect), with: .color(LabTheme.crimson.opacity(isFront ? 1.0 : 0.35)))
                if isFront {
                    ctx.stroke(Path(ellipseIn: rect), with: .color(.white), lineWidth: 1.5)
                }
            }
        }
        .contentShape(Rectangle())
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { value in
                    let dx = Float(value.translation.width - lastTranslation.width)
                    let dy = Float(value.translation.height - lastTranslation.height)
                    lastTranslation = value.translation

                    let distance = hypot(dx, dy)
                    guard distance > 0.001 else { return }

                    if lockToGPS { lockToGPS = false }

                    // Screen-space trackball rotation (left-multiplied, zero gimbal lock)
                    let axis = simd_normalize(SIMD3<Float>(dy, dx, 0))
                    let sensitivity: Float = 0.008
                    let deltaQuat = simd_quatf(angle: distance * sensitivity, axis: axis)
                    orientation = simd_normalize(deltaQuat * orientation)
                }
                .onEnded { _ in
                    lastTranslation = .zero
                }
        )
    }

    private func geoToCartesian(latDeg: Double, lonDeg: Double) -> SIMD3<Float> {
        let lat = Float(latDeg * .pi / 180.0)
        let lon = Float(lonDeg * .pi / 180.0)
        let cosLat = cos(lat)
        return SIMD3<Float>(
            cosLat * sin(lon),
            sin(lat),
            cosLat * cos(lon)
        )
    }

    private func project(_ p: SIMD3<Float>, center: CGPoint, radius: CGFloat) -> CGPoint {
        CGPoint(
            x: center.x + CGFloat(p.x) * radius,
            y: center.y - CGFloat(p.y) * radius
        )
    }

    private func drawDepthSplitCurve(
        points: [SIMD3<Float>],
        center: CGPoint,
        radius: CGFloat,
        frontColor: Color,
        backColor: Color,
        frontWidth: CGFloat,
        backWidth: CGFloat,
        ctx: inout GraphicsContext
    ) {
        let rotated = points.map { orientation.act($0) }
        guard rotated.count > 1 else { return }

        var frontPath = Path()
        var backPath = Path()

        for i in 1..<rotated.count {
            let p0 = rotated[i - 1]
            let p1 = rotated[i]
            let s0 = project(p0, center: center, radius: radius)
            let s1 = project(p1, center: center, radius: radius)

            if (p0.z + p1.z) * 0.5 >= 0 {
                frontPath.move(to: s0)
                frontPath.addLine(to: s1)
            } else {
                backPath.move(to: s0)
                backPath.addLine(to: s1)
            }
        }

        ctx.stroke(backPath, with: .color(backColor), lineWidth: backWidth)
        ctx.stroke(frontPath, with: .color(frontColor), lineWidth: frontWidth)
    }
}
