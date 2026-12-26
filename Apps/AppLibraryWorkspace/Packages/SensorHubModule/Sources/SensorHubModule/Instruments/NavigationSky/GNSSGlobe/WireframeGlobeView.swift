import SwiftUI
import simd
import Darwin

struct WireframeGlobeView: View {
    @Binding var orientation: simd_quatf
    @Binding var lockToGPS: Bool
    let gpsLatDeg: Double?
    let gpsLonDeg: Double?
    let headingDeg: Double?
    let horizontalAccuracyM: Double?

    @State private var zoom: CGFloat = 1.0
    @State private var twoFingerMode: TwoFingerSwipeMode = .polarTilt

    // MARK: - Precomputed High-Resolution Graticule

    private struct GraticuleCurve {
        let points: [SIMD3<Float>]
        let kind: Kind

        enum Kind {
            case minor
            case major
            case equator
            case primeMeridian
            case antimeridian
            case tropic
            case polarCircle
        }
    }

    private static let graticule: [GraticuleCurve] = {
        var curves: [GraticuleCurve] = []

        // Parallels (every 15 deg, sampled every 2.5-3 deg)
        for lat in stride(from: -75.0, through: 75.0, by: 15.0) {
            let isEquator = lat == 0.0
            let isMajor = Int(abs(lat)) % 30 == 0
            let step = isEquator ? 2.0 : (isMajor ? 2.5 : 3.0)
            let pts = stride(from: -180.0, through: 180.0, by: step).map { lon in
                WorldGeoCatalog.geoToCartesian(latDeg: lat, lonDeg: lon)
            }
            let kind: GraticuleCurve.Kind = isEquator ? .equator : (isMajor ? .major : .minor)
            curves.append(GraticuleCurve(points: pts, kind: kind))
        }

        // Tropics & Polar Circles
        let specialParallels: [(Double, GraticuleCurve.Kind)] = [
            (23.436, .tropic),
            (-23.436, .tropic),
            (66.564, .polarCircle),
            (-66.564, .polarCircle)
        ]
        for (lat, kind) in specialParallels {
            let pts = stride(from: -180.0, through: 180.0, by: 3.0).map { lon in
                WorldGeoCatalog.geoToCartesian(latDeg: lat, lonDeg: lon)
            }
            curves.append(GraticuleCurve(points: pts, kind: kind))
        }

        // Meridians (every 15 deg, sampled every 2.5-3 deg)
        for lon in stride(from: -180.0, to: 180.0, by: 15.0) {
            let isPrime = lon == 0.0
            let isAnti = lon == -180.0
            let isMajor = Int(abs(lon)) % 30 == 0
            let step = isPrime ? 2.0 : (isMajor ? 2.5 : 3.0)
            let pts = stride(from: -90.0, through: 90.0, by: step).map { lat in
                WorldGeoCatalog.geoToCartesian(latDeg: lat, lonDeg: lon)
            }
            let kind: GraticuleCurve.Kind
            if isPrime {
                kind = .primeMeridian
            } else if isAnti {
                kind = .antimeridian
            } else if isMajor {
                kind = .major
            } else {
                kind = .minor
            }
            curves.append(GraticuleCurve(points: pts, kind: kind))
        }

        return curves
    }()

    private static let northPole = SIMD3<Float>(0, 1, 0)
    private static let southPole = SIMD3<Float>(0, -1, 0)

    // MARK: - Orientation Helpers

    /// Returns a quaternion that centers `(latDeg, lonDeg)` facing the viewer (+Z) with North up.
    static func orientationFor(latDeg: Double, lonDeg: Double) -> simd_quatf {
        let qLon = simd_quatf(angle: Float(-lonDeg * .pi / 180.0), axis: SIMD3<Float>(0, 1, 0))
        let qLat = simd_quatf(angle: Float(latDeg * .pi / 180.0), axis: SIMD3<Float>(1, 0, 0))
        return simd_normalize(qLat * qLon)
    }

    /// Geographic coordinates currently centered under the viewer's bore-sight (+Z).
    static func centerGeo(from orientation: simd_quatf) -> (latDeg: Double, lonDeg: Double) {
        let worldView = orientation.inverse.act(SIMD3<Float>(0, 0, 1))
        return WorldGeoCatalog.cartesianToGeo(worldView)
    }

    /// Screen-plane roll angle in degrees (0° = North directly up).
    static func rollAngleDeg(from orientation: simd_quatf) -> Double {
        let northInView = orientation.act(northPole)
        let projLen = hypot(northInView.x, northInView.y)
        guard projLen > 0.05 else { return 0.0 }
        return atan2(Double(northInView.x), Double(northInView.y)) * 180.0 / .pi
    }

    /// Resets roll to North-Up while preserving the currently centered latitude/longitude.
    static func northUpOrientation(preservingCenterOf orientation: simd_quatf) -> simd_quatf {
        let center = centerGeo(from: orientation)
        return orientationFor(latDeg: center.latDeg, lonDeg: center.lonDeg)
    }

    // MARK: - View

    var body: some View {
        let center = Self.centerGeo(from: orientation)
        let rollDeg = Self.rollAngleDeg(from: orientation)

        VStack(spacing: 6) {
            ZStack {
                Canvas { ctx, size in
                    let viewCenter = CGPoint(x: size.width / 2, y: size.height / 2)
                    let bezelRadius = Swift.min(size.width, size.height) * 0.455
                    let effectiveRadius = bezelRadius * zoom
                    let bezelRect = CGRect(
                        x: viewCenter.x - bezelRadius,
                        y: viewCenter.y - bezelRadius,
                        width: bezelRadius * 2,
                        height: bezelRadius * 2
                    )
                    let bezelPath = Path(ellipseIn: bezelRect)

                    // Sphere base fill
                    ctx.fill(bezelPath, with: .color(LabTheme.cardSurface))

                    // Outer optical degree ticks around bezel
                    drawBezelTicks(center: viewCenter, radius: bezelRadius, ctx: &ctx)

                    // Clipped globe interior
                    ctx.drawLayer { layer in
                        layer.clip(to: bezelPath)

                        // Subtle inner limb ring for depth when unzoomed
                        let innerLimbRadius = effectiveRadius * 0.992
                        layer.stroke(
                            Path(ellipseIn: CGRect(
                                x: viewCenter.x - innerLimbRadius,
                                y: viewCenter.y - innerLimbRadius,
                                width: innerLimbRadius * 2,
                                height: innerLimbRadius * 2
                            )),
                            with: .color(LabTheme.wellSurface),
                            lineWidth: 2.0
                        )

                        // 1. Graticule (exact z=0 horizon split)
                        drawGraticule(center: viewCenter, radius: effectiveRadius, ctx: &layer)

                        // 2. Polar axis (subtle internal reference line)
                        drawPolarAxis(center: viewCenter, radius: effectiveRadius, ctx: &layer)

                        // 3. Full 177-country wireframe (depth-bucketed with horizon clipping)
                        drawCountries(center: viewCenter, radius: effectiveRadius, ctx: &layer)

                        // 4. Country label cues (closest to bore-sight / zoom-adaptive)
                        drawCountryLabels(center: viewCenter, radius: effectiveRadius, ctx: &layer)

                        // 5. Pole markers (N / S)
                        drawPoleMarkers(center: viewCenter, radius: effectiveRadius, ctx: &layer)

                        // 6. Live GPS fix marker + great-circle heading arc + accuracy ring
                        if let gLat = gpsLatDeg, let gLon = gpsLonDeg {
                            drawGPSMarker(
                                latDeg: gLat,
                                lonDeg: gLon,
                                headingDeg: headingDeg,
                                accuracyM: horizontalAccuracyM,
                                center: viewCenter,
                                radius: effectiveRadius,
                                ctx: &layer
                            )
                        }

                        // 7. Subtle precision crosshair at bore-sight
                        drawCenterReticle(center: viewCenter, ctx: &layer)
                    }

                    // Crisp outer bezel rim
                    ctx.stroke(bezelPath, with: .color(LabTheme.cobalt.opacity(0.9)), lineWidth: 1.5)
                    let outerHairline = bezelRadius + 2.5
                    ctx.stroke(
                        Path(ellipseIn: CGRect(
                            x: viewCenter.x - outerHairline,
                            y: viewCenter.y - outerHairline,
                            width: outerHairline * 2,
                            height: outerHairline * 2
                        )),
                        with: .color(LabTheme.hairline),
                        lineWidth: 0.75
                    )
                }
                .contentShape(Rectangle())

                GlobeGestureOverlay(
                    orientation: $orientation,
                    zoom: $zoom,
                    lockToGPS: $lockToGPS,
                    twoFingerMode: twoFingerMode,
                    onDoubleTap: {
                        withAnimation(.snappy) {
                            zoom = 1.0
                            if let lat = gpsLatDeg, let lon = gpsLonDeg, lockToGPS {
                                orientation = Self.orientationFor(latDeg: lat, lonDeg: lon)
                            } else {
                                orientation = Self.northUpOrientation(preservingCenterOf: orientation)
                            }
                        }
                    }
                )

                // Top-left live orientation telemetry badge
                VStack(alignment: .leading, spacing: 2) {
                    Text(String(format: "%.1f°%@ %.1f°%@",
                                abs(center.latDeg), center.latDeg >= 0 ? "N" : "S",
                                abs(center.lonDeg), center.lonDeg >= 0 ? "E" : "W"))
                        .font(.system(size: 9.5, weight: .semibold, design: .monospaced))
                        .foregroundStyle(LabTheme.primaryText)
                    HStack(spacing: 6) {
                        Text(String(format: "ROLL %+.0f°", rollDeg))
                        if zoom > 1.04 {
                            Text(String(format: "%.1f×", zoom))
                                .foregroundStyle(LabTheme.cobalt)
                        }
                    }
                    .font(.system(size: 8.5, weight: .medium, design: .monospaced))
                    .foregroundStyle(LabTheme.secondaryText)
                }
                .padding(.horizontal, 7)
                .padding(.vertical, 4)
                .background(LabTheme.wellSurface.opacity(0.92))
                .clipShape(RoundedRectangle(cornerRadius: 6))
                .overlay(
                    RoundedRectangle(cornerRadius: 6)
                        .stroke(LabTheme.hairline, lineWidth: 0.75)
                )
                .padding(6)
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                .allowsHitTesting(false)
            }

            // Compact orientation control strip
            HStack(spacing: 6) {
                Button {
                    twoFingerMode = (twoFingerMode == .polarTilt) ? .rollTilt : .polarTilt
                } label: {
                    HStack(spacing: 4) {
                        Image(systemName: twoFingerMode == .polarTilt ? "globe.americas" : "rotate.right")
                            .font(.system(size: 9.5, weight: .semibold))
                        Text("2F: \(twoFingerMode.rawValue)")
                            .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                    }
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(LabTheme.wellSurface)
                    .foregroundStyle(LabTheme.cobalt)
                    .clipShape(Capsule())
                    .overlay(Capsule().stroke(LabTheme.hairline, lineWidth: 0.75))
                }

                Button {
                    withAnimation(.snappy) {
                        orientation = Self.northUpOrientation(preservingCenterOf: orientation)
                    }
                } label: {
                    Text("N-Up")
                        .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(LabTheme.wellSurface)
                        .foregroundStyle(LabTheme.primaryText)
                        .clipShape(Capsule())
                        .overlay(Capsule().stroke(LabTheme.hairline, lineWidth: 0.75))
                }

                if zoom > 1.04 {
                    Button {
                        withAnimation(.snappy) {
                            zoom = 1.0
                        }
                    } label: {
                        Text("1.0×")
                            .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(LabTheme.wellSurface)
                            .foregroundStyle(LabTheme.teal)
                            .clipShape(Capsule())
                            .overlay(Capsule().stroke(LabTheme.hairline, lineWidth: 0.75))
                    }
                }

                Spacer()

                Text("1F Orbit · 2F Swipe/Twist/Pinch")
                    .font(.system(size: 9, weight: .medium, design: .monospaced))
                    .foregroundStyle(LabTheme.secondaryText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            }
            .padding(.horizontal, 2)
        }
    }

    // MARK: - Projection & Horizon Clipping

    private func project(_ p: SIMD3<Float>, center: CGPoint, radius: CGFloat) -> CGPoint {
        CGPoint(
            x: center.x + CGFloat(p.x) * radius,
            y: center.y - CGFloat(p.y) * radius
        )
    }

    /// Appends segment `(p0, p1)` split accurately at the exact `z = 0` horizon crossing.
    private func appendHorizonSplitSegment(
        p0: SIMD3<Float>,
        p1: SIMD3<Float>,
        center: CGPoint,
        radius: CGFloat,
        frontPath: inout Path,
        backPath: inout Path
    ) {
        let f0 = p0.z >= 0
        let f1 = p1.z >= 0

        if f0 && f1 {
            frontPath.move(to: project(p0, center: center, radius: radius))
            frontPath.addLine(to: project(p1, center: center, radius: radius))
        } else if !f0 && !f1 {
            backPath.move(to: project(p0, center: center, radius: radius))
            backPath.addLine(to: project(p1, center: center, radius: radius))
        } else {
            let denom = p0.z - p1.z
            let t = abs(denom) > 1e-6 ? (p0.z / denom) : 0.5
            let pm = SIMD3<Float>(
                p0.x + (p1.x - p0.x) * t,
                p0.y + (p1.y - p0.y) * t,
                0
            )
            let s0 = project(p0, center: center, radius: radius)
            let sm = project(pm, center: center, radius: radius)
            let s1 = project(p1, center: center, radius: radius)

            if f0 {
                frontPath.move(to: s0)
                frontPath.addLine(to: sm)
                backPath.move(to: sm)
                backPath.addLine(to: s1)
            } else {
                backPath.move(to: s0)
                backPath.addLine(to: sm)
                frontPath.move(to: sm)
                frontPath.addLine(to: s1)
            }
        }
    }

    // MARK: - Drawing Passes

    private func drawBezelTicks(center: CGPoint, radius: CGFloat, ctx: inout GraphicsContext) {
        var minorTicks = Path()
        var majorTicks = Path()
        let outerR = radius + 2.5

        for deg in stride(from: 0, to: 360, by: 5) {
            let rad = CGFloat(deg) * .pi / 180.0
            let cosA = cos(rad)
            let sinA = sin(rad)
            let isMajor = deg % 30 == 0
            let isMid = deg % 15 == 0
            let tickLen: CGFloat = isMajor ? 5.5 : (isMid ? 4.0 : 2.5)
            let p0 = CGPoint(x: center.x + cosA * outerR, y: center.y + sinA * outerR)
            let p1 = CGPoint(x: center.x + cosA * (outerR + tickLen), y: center.y + sinA * (outerR + tickLen))
            if isMajor {
                majorTicks.move(to: p0)
                majorTicks.addLine(to: p1)
            } else {
                minorTicks.move(to: p0)
                minorTicks.addLine(to: p1)
            }
        }
        ctx.stroke(minorTicks, with: .color(LabTheme.hairline), lineWidth: 0.7)
        ctx.stroke(majorTicks, with: .color(LabTheme.slate.opacity(0.6)), lineWidth: 1.0)
    }

    private func drawGraticule(center: CGPoint, radius: CGFloat, ctx: inout GraphicsContext) {
        var backMinor = Path()
        var frontMinor = Path()
        var backMajor = Path()
        var frontMajor = Path()
        var backPrimary = Path()
        var frontPrimary = Path()
        var frontTropic = Path()
        var backTropic = Path()
        var frontPolar = Path()
        var backPolar = Path()
        var frontAnti = Path()
        var backAnti = Path()

        let q = orientation
        for curve in Self.graticule {
            let pts = curve.points
            guard pts.count > 1 else { continue }
            var prev = q.act(pts[0])
            for i in 1..<pts.count {
                let curr = q.act(pts[i])
                switch curve.kind {
                case .minor:
                    appendHorizonSplitSegment(p0: prev, p1: curr, center: center, radius: radius, frontPath: &frontMinor, backPath: &backMinor)
                case .major:
                    appendHorizonSplitSegment(p0: prev, p1: curr, center: center, radius: radius, frontPath: &frontMajor, backPath: &backMajor)
                case .equator, .primeMeridian:
                    appendHorizonSplitSegment(p0: prev, p1: curr, center: center, radius: radius, frontPath: &frontPrimary, backPath: &backPrimary)
                case .tropic:
                    appendHorizonSplitSegment(p0: prev, p1: curr, center: center, radius: radius, frontPath: &frontTropic, backPath: &backTropic)
                case .polarCircle:
                    appendHorizonSplitSegment(p0: prev, p1: curr, center: center, radius: radius, frontPath: &frontPolar, backPath: &backPolar)
                case .antimeridian:
                    appendHorizonSplitSegment(p0: prev, p1: curr, center: center, radius: radius, frontPath: &frontAnti, backPath: &backAnti)
                }
                prev = curr
            }
        }

        let dashStyle = StrokeStyle(lineWidth: 0.7, dash: [3, 3])
        let backDashStyle = StrokeStyle(lineWidth: 0.5, dash: [2, 3])

        // Back hemisphere graticule
        ctx.stroke(backMinor, with: .color(LabTheme.hairline.opacity(0.32)), lineWidth: 0.45)
        ctx.stroke(backMajor, with: .color(LabTheme.hairline.opacity(0.55)), lineWidth: 0.55)
        ctx.stroke(backTropic, with: .color(LabTheme.amber.opacity(0.14)), style: backDashStyle)
        ctx.stroke(backPolar, with: .color(LabTheme.slate.opacity(0.14)), style: backDashStyle)
        ctx.stroke(backAnti, with: .color(LabTheme.slate.opacity(0.14)), style: backDashStyle)
        ctx.stroke(backPrimary, with: .color(LabTheme.cobalt.opacity(0.18)), lineWidth: 0.65)

        // Front hemisphere graticule
        ctx.stroke(frontMinor, with: .color(LabTheme.cobalt.opacity(0.18)), lineWidth: 0.55)
        ctx.stroke(frontMajor, with: .color(LabTheme.cobalt.opacity(0.34)), lineWidth: 0.7)
        ctx.stroke(frontTropic, with: .color(LabTheme.amber.opacity(0.45)), style: dashStyle)
        ctx.stroke(frontPolar, with: .color(LabTheme.slate.opacity(0.42)), style: dashStyle)
        ctx.stroke(frontAnti, with: .color(LabTheme.slate.opacity(0.40)), style: dashStyle)
        ctx.stroke(frontPrimary, with: .color(LabTheme.cobalt.opacity(0.68)), lineWidth: 1.05)
    }

    private func drawPolarAxis(center: CGPoint, radius: CGFloat, ctx: inout GraphicsContext) {
        let n = orientation.act(Self.northPole)
        let s = orientation.act(Self.southPole)
        var axis = Path()
        axis.move(to: project(s, center: center, radius: radius))
        axis.addLine(to: project(n, center: center, radius: radius))
        ctx.stroke(
            axis,
            with: .color(LabTheme.navy.opacity(0.22)),
            style: StrokeStyle(lineWidth: 0.75, dash: [4, 4])
        )
    }

    private func drawCountries(center: CGPoint, radius: CGFloat, ctx: inout GraphicsContext) {
        var backPath = Path()
        var limbPath = Path()
        var frontPath = Path()

        let q = orientation
        let countries = WorldGeoCatalog.countries
        let limbThreshold: Float = 0.32

        for country in countries {
            for ring in country.rings {
                guard ring.count > 1 else { continue }
                var prev = q.act(ring[0])
                for i in 1..<ring.count {
                    let curr = q.act(ring[i])
                    let f0 = prev.z >= 0
                    let f1 = curr.z >= 0

                    if f0 && f1 {
                        let avgZ = (prev.z + curr.z) * 0.5
                        let s0 = project(prev, center: center, radius: radius)
                        let s1 = project(curr, center: center, radius: radius)
                        if avgZ >= limbThreshold {
                            frontPath.move(to: s0)
                            frontPath.addLine(to: s1)
                        } else {
                            limbPath.move(to: s0)
                            limbPath.addLine(to: s1)
                        }
                    } else if !f0 && !f1 {
                        backPath.move(to: project(prev, center: center, radius: radius))
                        backPath.addLine(to: project(curr, center: center, radius: radius))
                    } else {
                        let denom = prev.z - curr.z
                        let t = abs(denom) > 1e-6 ? (prev.z / denom) : 0.5
                        let pm = SIMD3<Float>(
                            prev.x + (curr.x - prev.x) * t,
                            prev.y + (curr.y - prev.y) * t,
                            0
                        )
                        let s0 = project(prev, center: center, radius: radius)
                        let sm = project(pm, center: center, radius: radius)
                        let s1 = project(curr, center: center, radius: radius)
                        if f0 {
                            limbPath.move(to: s0)
                            limbPath.addLine(to: sm)
                            backPath.move(to: sm)
                            backPath.addLine(to: s1)
                        } else {
                            backPath.move(to: s0)
                            backPath.addLine(to: sm)
                            limbPath.move(to: sm)
                            limbPath.addLine(to: s1)
                        }
                    }
                    prev = curr
                }
            }
        }

        let zoomWidthBoost = zoom > 1.8 ? 1.15 : 1.0
        ctx.stroke(backPath, with: .color(LabTheme.teal.opacity(0.14)), lineWidth: 0.5)
        ctx.stroke(limbPath, with: .color(LabTheme.teal.opacity(0.58)), lineWidth: 0.8 * zoomWidthBoost)
        ctx.stroke(frontPath, with: .color(LabTheme.teal.opacity(0.95)), lineWidth: 1.05 * zoomWidthBoost)
    }

    private func drawCountryLabels(center: CGPoint, radius: CGFloat, ctx: inout GraphicsContext) {
        let q = orientation
        let minZ: Float = zoom >= 2.0 ? 0.55 : 0.82
        let maxLabels = zoom >= 2.2 ? 6 : 1

        var candidates: [(code: String, name: String, pt: SIMD3<Float>)] = []
        for country in WorldGeoCatalog.countries {
            guard let lp = country.labelPoint, !country.code.isEmpty else { continue }
            let rp = q.act(lp)
            guard rp.z >= minZ else { continue }
            candidates.append((country.code, country.name, rp))
        }

        candidates.sort { $0.pt.z > $1.pt.z }

        let chosen = candidates.prefix(maxLabels)
        for item in chosen {
            let screenPt = project(item.pt, center: center, radius: radius)
            let dx = screenPt.x - center.x
            let dy = screenPt.y - center.y
            // Keep label comfortably inside bezel
            guard hypot(dx, dy) < (radius / zoom) * 0.88 else { continue }

            let text = zoom >= 2.0 ? item.code : item.name
            let opacity = Double(min(1.0, max(0.35, (item.pt.z - minZ + 0.15) * 1.8)))
            ctx.draw(
                Text(text)
                    .font(.system(size: zoom >= 2.0 ? 8.5 : 8, weight: .semibold, design: .monospaced))
                    .foregroundStyle(LabTheme.navy.opacity(opacity * 0.78)),
                at: screenPt
            )
        }
    }

    private func drawPoleMarkers(center: CGPoint, radius: CGFloat, ctx: inout GraphicsContext) {
        let poles: [(SIMD3<Float>, String, Color)] = [
            (Self.northPole, "N", LabTheme.navy),
            (Self.southPole, "S", LabTheme.slate)
        ]
        for (vec, label, color) in poles {
            let p = orientation.act(vec)
            let s = project(p, center: center, radius: radius)
            let isFront = p.z >= 0
            let dotR: CGFloat = isFront ? 2.5 : 1.8
            ctx.fill(
                Path(ellipseIn: CGRect(x: s.x - dotR, y: s.y - dotR, width: dotR * 2, height: dotR * 2)),
                with: .color(color.opacity(isFront ? 0.9 : 0.3))
            )
            ctx.draw(
                Text(label)
                    .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                    .foregroundStyle(color.opacity(isFront ? 0.95 : 0.32)),
                at: CGPoint(x: s.x, y: s.y - (isFront ? 8 : 7))
            )
        }
    }

    private func drawGPSMarker(
        latDeg: Double,
        lonDeg: Double,
        headingDeg: Double?,
        accuracyM: Double?,
        center: CGPoint,
        radius: CGFloat,
        ctx: inout GraphicsContext
    ) {
        let rawPos = WorldGeoCatalog.geoToCartesian(latDeg: latDeg, lonDeg: lonDeg)
        let gps3D = orientation.act(rawPos)
        let markerPt = project(gps3D, center: center, radius: radius)
        let isFront = gps3D.z >= 0

        // Great-circle curved heading arc along unit sphere
        if let hdg = headingDeg {
            let hRad = Float(hdg * .pi / 180.0)
            let latRad = Float(latDeg * .pi / 180.0)
            let lonRad = Float(lonDeg * .pi / 180.0)
            let east = SIMD3<Float>(cos(lonRad), 0, -sin(lonRad))
            let north = SIMD3<Float>(-sin(latRad) * sin(lonRad), cos(latRad), -sin(latRad) * cos(lonRad))
            let tangent = simd_normalize(north * cos(hRad) + east * sin(hRad))

            let arcAngle: Float = 0.24 / Float(max(1.0, zoom * 0.55))
            let steps = 8
            var headingPath = Path()
            var lastTip = markerPt
            var prevTip = markerPt

            for i in 0...steps {
                let a = arcAngle * Float(i) / Float(steps)
                let pos = cos(a) * rawPos + sin(a) * tangent
                let rotated = orientation.act(pos)
                let pt = project(rotated, center: center, radius: radius)
                if i == 0 {
                    headingPath.move(to: pt)
                } else {
                    headingPath.addLine(to: pt)
                }
                if i == steps - 1 { prevTip = pt }
                if i == steps { lastTip = pt }
            }

            let hColor = LabTheme.crimson.opacity(isFront ? 0.95 : 0.28)
            ctx.stroke(headingPath, with: .color(hColor), lineWidth: 2.0)

            // Crisp arrowhead
            let dirX = lastTip.x - prevTip.x
            let dirY = lastTip.y - prevTip.y
            let len = hypot(dirX, dirY)
            if len > 0.5 && isFront {
                let ux = dirX / len
                let uy = dirY / len
                let headLen: CGFloat = 5.5
                let wing: CGFloat = 3.0
                var head = Path()
                head.move(to: lastTip)
                head.addLine(to: CGPoint(x: lastTip.x - ux * headLen - uy * wing, y: lastTip.y - uy * headLen + ux * wing))
                head.move(to: lastTip)
                head.addLine(to: CGPoint(x: lastTip.x - ux * headLen + uy * wing, y: lastTip.y - uy * headLen - ux * wing))
                ctx.stroke(head, with: .color(hColor), lineWidth: 1.8)
            }
        }

        // Subtle accuracy / lock ring
        let baseRingR: CGFloat = accuracyM.map { acc in
            CGFloat(min(18.0, max(8.5, 7.0 + log10(max(acc, 1.0)) * 3.5)))
        } ?? 10.0

        let haloRect = CGRect(
            x: markerPt.x - baseRingR,
            y: markerPt.y - baseRingR,
            width: baseRingR * 2,
            height: baseRingR * 2
        )
        if isFront {
            ctx.fill(Path(ellipseIn: haloRect), with: .color(LabTheme.crimson.opacity(0.14)))
            ctx.stroke(Path(ellipseIn: haloRect), with: .color(LabTheme.crimson.opacity(0.45)), lineWidth: 1.0)
        }

        let dotR: CGFloat = isFront ? 4.5 : 3.5
        let dotRect = CGRect(x: markerPt.x - dotR, y: markerPt.y - dotR, width: dotR * 2, height: dotR * 2)
        ctx.fill(Path(ellipseIn: dotRect), with: .color(LabTheme.crimson.opacity(isFront ? 1.0 : 0.32)))
        if isFront {
            ctx.stroke(Path(ellipseIn: dotRect), with: .color(.white), lineWidth: 1.4)
        }
    }

    private func drawCenterReticle(center: CGPoint, ctx: inout GraphicsContext) {
        let gap: CGFloat = 3.0
        let arm: CGFloat = 4.5
        var cross = Path()
        cross.move(to: CGPoint(x: center.x - gap - arm, y: center.y))
        cross.addLine(to: CGPoint(x: center.x - gap, y: center.y))
        cross.move(to: CGPoint(x: center.x + gap, y: center.y))
        cross.addLine(to: CGPoint(x: center.x + gap + arm, y: center.y))
        cross.move(to: CGPoint(x: center.x, y: center.y - gap - arm))
        cross.addLine(to: CGPoint(x: center.x, y: center.y - gap))
        cross.move(to: CGPoint(x: center.x, y: center.y + gap))
        cross.addLine(to: CGPoint(x: center.x, y: center.y + gap + arm))
        ctx.stroke(cross, with: .color(LabTheme.slate.opacity(0.4)), lineWidth: 0.9)
    }
}
