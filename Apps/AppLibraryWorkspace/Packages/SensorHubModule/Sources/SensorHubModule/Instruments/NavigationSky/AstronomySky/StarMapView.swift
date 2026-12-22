import SwiftUI
import CoreMotion
import simd
import Darwin

struct StarMapView: View {
    @ObservedObject var location: LocationHub
    @ObservedObject var motion: MotionHub
    @ObservedObject var atomicTime: AtomicTimeManager
    @Environment(\.dismiss) private var dismiss

    @State private var manualDragMode: Bool = false
    @State private var manualAzDeg: Double = 180.0
    @State private var manualAltDeg: Double = 35.0
    @State private var dragStartAzDeg: Double? = nil
    @State private var dragStartAltDeg: Double? = nil
    @State private var zoomFactor: Double = 1.0
    @State private var pinchBaseZoom: Double = 1.0
    @State private var showConstellations: Bool = true
    @State private var showLabels: Bool = true
    @State private var didStartMotionHere: Bool = false

    private let ownerID = "instrument.astronomySky"

    var body: some View {
        TimelineView(.periodic(from: .now, by: 1.0)) { _ in
            let usingFallbackLoc = location.latitude == nil || location.longitude == nil
            let lat = location.latitude ?? 45.14
            let lon = location.longitude ?? -93.15
            let now = atomicTime.isActive ? atomicTime.atomicDate : Date()
            let lst = StarSkyCatalog.localSiderealTimeDeg(date: now, lonDeg: lon)
            let sun = LocationHub.computeSolarPosition(latDeg: lat, lonDeg: lon, date: now)
            let moon = LocationHub.computeMoonTelemetry(latDeg: lat, lonDeg: lon, date: now)
            let isManual = manualDragMode || motion.attitudeMatrix == nil
            let look = currentLookBasis(isManual: isManual)

            ZStack {
                Color(red: 0.03, green: 0.05, blue: 0.10).ignoresSafeArea()

                Canvas { ctx, size in
                    let center = CGPoint(x: size.width / 2, y: size.height / 2)
                    let fovScale = Swift.min(size.width, size.height) * 0.68 * zoomFactor
                    let nearPlane: Double = 0.08

                    func projectVec(_ vWorld: SIMD3<Double>) -> CGPoint? {
                        let z = simd_dot(vWorld, look.forward)
                        guard z > nearPlane else { return nil }
                        let x = center.x + CGFloat(simd_dot(vWorld, look.right) / z) * fovScale
                        let y = center.y - CGFloat(simd_dot(vWorld, look.up) / z) * fovScale
                        return CGPoint(x: x, y: y)
                    }

                    func project(azDeg: Double, altDeg: Double) -> CGPoint? {
                        projectVec(enuVector(azDeg: azDeg, altDeg: altDeg))
                    }

                    func projectClippedSegment(_ a: SIMD3<Double>, _ b: SIMD3<Double>) -> (CGPoint, CGPoint)? {
                        let za = simd_dot(a, look.forward)
                        let zb = simd_dot(b, look.forward)
                        if za <= nearPlane && zb <= nearPlane { return nil }
                        var pa = a
                        var pb = b
                        if za <= nearPlane {
                            let t = (nearPlane - za) / (zb - za)
                            pa = simd_normalize(a + (b - a) * t)
                        } else if zb <= nearPlane {
                            let t = (nearPlane - zb) / (za - zb)
                            pb = simd_normalize(b + (a - b) * t)
                        }
                        guard let sa = projectVec(pa), let sb = projectVec(pb) else { return nil }
                        return (sa, sb)
                    }

                    // Subtle below-horizon ground band so sky vs. ground orientation is unmistakable.
                    for altBand in stride(from: -60.0, through: 60.0, by: 30.0) {
                        var ring = Path()
                        var prev = enuVector(azDeg: 0.0, altDeg: altBand)
                        for deg in stride(from: 6.0, through: 360.0, by: 6.0) {
                            let cur = enuVector(azDeg: deg, altDeg: altBand)
                            if let (pa, pb) = projectClippedSegment(prev, cur) {
                                ring.move(to: pa)
                                ring.addLine(to: pb)
                            }
                            prev = cur
                        }
                        if altBand == 0.0 {
                            ctx.stroke(ring, with: .color(Color(red: 0.55, green: 0.78, blue: 0.65).opacity(0.65)), style: StrokeStyle(lineWidth: 1.6, dash: [7, 5]))
                        } else if altBand < 0.0 {
                            ctx.stroke(ring, with: .color(Color(red: 0.45, green: 0.34, blue: 0.24).opacity(0.32)), style: StrokeStyle(lineWidth: 0.9, dash: [3, 6]))
                        } else {
                            ctx.stroke(ring, with: .color(.white.opacity(0.14)), style: StrokeStyle(lineWidth: 0.8, dash: [3, 6]))
                        }
                        for azMark in [0.0, 90.0, 180.0, 270.0] {
                            if let lp = project(azDeg: azMark, altDeg: altBand) {
                                let labelText = altBand == 0.0 ? "0° HORIZON" : String(format: "%+.0f°", altBand)
                                ctx.draw(
                                    Text(labelText).font(.caption2.monospaced().weight(.semibold))
                                        .foregroundStyle(altBand < 0 ? Color(red: 0.82, green: 0.66, blue: 0.48).opacity(0.75) : (altBand == 0 ? Color(red: 0.65, green: 0.90, blue: 0.75).opacity(0.9) : .white.opacity(0.42))),
                                    at: CGPoint(x: lp.x, y: lp.y + (altBand == 0 ? 12 : -8))
                                )
                            }
                        }
                    }

                    // Subtle cardinal labels along horizon
                    for (lbl, az) in [("N", 0.0), ("NE", 45.0), ("E", 90.0), ("SE", 135.0), ("S", 180.0), ("SW", 225.0), ("W", 270.0), ("NW", 315.0)] {
                        if let pt = project(azDeg: az, altDeg: 2.5) {
                            ctx.draw(
                                Text(lbl).font(.caption.monospaced().weight(.bold)).foregroundStyle(lbl == "N" ? Color(red: 1.0, green: 0.45, blue: 0.40) : .white.opacity(0.85)),
                                at: pt
                            )
                        }
                    }

                    // Zenith & Nadir markers
                    if let zp = project(azDeg: 0.0, altDeg: 90.0) {
                        ctx.draw(Text("ZENITH (+90°)").font(.caption2.monospaced().weight(.bold)).foregroundStyle(.cyan.opacity(0.82)), at: zp)
                    }
                    if let np = project(azDeg: 0.0, altDeg: -90.0) {
                        ctx.draw(Text("GROUND / NADIR (−90°)").font(.caption2.monospaced().weight(.bold)).foregroundStyle(Color(red: 0.82, green: 0.66, blue: 0.48).opacity(0.82)), at: np)
                    }

                    // Precompute star world vectors & screen positions
                    var starVecs: [String: SIMD3<Double>] = [:]
                    var starPts: [String: CGPoint] = [:]
                    for star in StarSkyCatalog.stars {
                        let h = StarSkyCatalog.equatorialToHorizontal(raHours: star.raHours, decDeg: star.decDeg, latDeg: lat, lstDeg: lst)
                        let v = enuVector(azDeg: h.az, altDeg: h.alt)
                        starVecs[star.id] = v
                        if let pt = projectVec(v) {
                            starPts[star.id] = pt
                        }
                    }

                    // Constellation lines with near-plane clipping
                    if showConstellations {
                        for c in StarSkyCatalog.constellations {
                            var lines = Path()
                            var centroidSum = CGPoint.zero
                            var centroidCount: CGFloat = 0
                            var seenInConst = Set<String>()

                            for pair in c.pairs where pair.count == 2 {
                                guard let va = starVecs[pair[0]], let vb = starVecs[pair[1]] else { continue }
                                if let (pa, pb) = projectClippedSegment(va, vb) {
                                    lines.move(to: pa)
                                    lines.addLine(to: pb)
                                }
                                for sid in pair where !seenInConst.contains(sid) {
                                    if let p = starPts[sid] {
                                        seenInConst.insert(sid)
                                        centroidSum.x += p.x
                                        centroidSum.y += p.y
                                        centroidCount += 1
                                    }
                                }
                            }
                            ctx.stroke(lines, with: .color(Color(red: 0.36, green: 0.62, blue: 0.92).opacity(0.72)), lineWidth: 1.2)
                            if showLabels && centroidCount > 0 {
                                let mid = CGPoint(x: centroidSum.x / centroidCount, y: centroidSum.y / centroidCount)
                                ctx.draw(
                                    Text(c.name.uppercased())
                                        .font(.caption2.monospaced().weight(.semibold))
                                        .foregroundStyle(Color(red: 0.56, green: 0.78, blue: 1.0).opacity(0.7)),
                                    at: mid
                                )
                            }
                        }
                    }

                    // Stars
                    for star in StarSkyCatalog.stars {
                        guard let pt = starPts[star.id] else { continue }
                        let r = Swift.max(1.8, CGFloat(4.8 - star.magnitude * 0.78))
                        ctx.fill(
                            Path(ellipseIn: CGRect(x: pt.x - r, y: pt.y - r, width: r * 2, height: r * 2)),
                            with: .color(hexColor(star.colorHex))
                        )
                        if showLabels && star.magnitude < 2.2 {
                            ctx.draw(
                                Text(star.name).font(.caption2.weight(.semibold)).foregroundStyle(.white.opacity(0.9)),
                                at: CGPoint(x: pt.x, y: pt.y - r - 9)
                            )
                        }
                    }

                    // Sun
                    if let sp = project(azDeg: sun.azimuthDeg, altDeg: sun.elevationDeg) {
                        ctx.fill(Path(ellipseIn: CGRect(x: sp.x - 12, y: sp.y - 12, width: 24, height: 24)), with: .color(.yellow.opacity(0.28)))
                        ctx.fill(Path(ellipseIn: CGRect(x: sp.x - 7, y: sp.y - 7, width: 14, height: 14)), with: .color(.yellow))
                        ctx.draw(Text("SUN").font(.caption2.monospaced().weight(.bold)).foregroundStyle(.yellow), at: CGPoint(x: sp.x, y: sp.y - 18))
                    }

                    // Moon
                    if let mAz = moon.azimuthDeg, let mEl = moon.elevationDeg, let mp = project(azDeg: mAz, altDeg: mEl) {
                        ctx.fill(Path(ellipseIn: CGRect(x: mp.x - 7, y: mp.y - 7, width: 14, height: 14)), with: .color(.white))
                        ctx.draw(Text("MOON \(Int(moon.illuminationPct))%").font(.caption2.monospaced().weight(.bold)).foregroundStyle(.white), at: CGPoint(x: mp.x, y: mp.y - 16))
                    }

                    // Center reticle
                    ctx.stroke(Path(ellipseIn: CGRect(x: center.x - 14, y: center.y - 14, width: 28, height: 28)), with: .color(.white.opacity(0.5)), lineWidth: 1.2)
                }
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 1)
                        .onChanged { val in
                            guard isManual else { return }
                            if dragStartAzDeg == nil || dragStartAltDeg == nil {
                                dragStartAzDeg = manualAzDeg
                                dragStartAltDeg = manualAltDeg
                            }
                            let startAz = dragStartAzDeg ?? manualAzDeg
                            let startAlt = dragStartAltDeg ?? manualAltDeg
                            let degPerPt = 0.22 / zoomFactor
                            var nextAz = (startAz - Double(val.translation.width) * degPerPt).truncatingRemainder(dividingBy: 360.0)
                            if nextAz < 0 { nextAz += 360.0 }
                            manualAzDeg = nextAz
                            manualAltDeg = Swift.max(-45.0, Swift.min(89.0, startAlt + Double(val.translation.height) * degPerPt))
                        }
                        .onEnded { _ in
                            dragStartAzDeg = nil
                            dragStartAltDeg = nil
                        }
                )
                .simultaneousGesture(
                    MagnificationGesture()
                        .onChanged { scale in
                            zoomFactor = Swift.max(0.5, Swift.min(3.0, pinchBaseZoom * Double(scale)))
                        }
                        .onEnded { _ in
                            pinchBaseZoom = zoomFactor
                        }
                )

                // HUD Overlay
                VStack {
                    HStack(alignment: .top) {
                        VStack(alignment: .leading, spacing: 3) {
                            Text("CELESTIAL SKY MAP")
                                .font(.subheadline.monospaced().weight(.bold))
                                .foregroundStyle(.white)
                            Text(String(format: "Az %.0f° · Alt %+.0f° · %.1fx · %@", look.azDeg, look.altDeg, zoomFactor, isManual ? "Manual" : "Live IMU"))
                                .font(.caption.monospaced())
                                .foregroundStyle(.white.opacity(0.82))
                            if usingFallbackLoc {
                                Text("Waiting for GPS — using fallback (45.14°, -93.15°)")
                                    .font(.caption2)
                                    .foregroundStyle(.yellow.opacity(0.9))
                            }
                            if motion.attitudeMatrix == nil && !manualDragMode {
                                Text("IMU attitude unavailable — drag to pan sky")
                                    .font(.caption2)
                                    .foregroundStyle(.orange.opacity(0.92))
                            }
                        }
                        Spacer()
                        Button { dismiss() } label: {
                            Image(systemName: "xmark.circle.fill")
                                .font(.title)
                                .foregroundStyle(.white)
                                .frame(minWidth: LabTheme.minTap, minHeight: LabTheme.minTap)
                        }
                        .accessibilityLabel("Close Celestial Sky Map")
                    }
                    .padding(16)

                    Spacer()

                    HStack(spacing: 10) {
                        Toggle("Lines", isOn: $showConstellations)
                            .toggleStyle(.button)
                            .tint(LabTheme.cobalt)
                        Toggle("Labels", isOn: $showLabels)
                            .toggleStyle(.button)
                            .tint(LabTheme.cobalt)
                        Button(isManual ? "Manual" : "Live IMU") {
                            if motion.attitudeMatrix != nil {
                                manualDragMode.toggle()
                            } else {
                                manualDragMode = true
                            }
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(isManual ? LabTheme.amber : LabTheme.teal)
                        Button {
                            zoomFactor = 1.0
                            pinchBaseZoom = 1.0
                            manualAzDeg = 180.0
                            manualAltDeg = 35.0
                        } label: {
                            Image(systemName: "arrow.counterclockwise")
                        }
                        .buttonStyle(.bordered)
                        .tint(.white)
                        .accessibilityLabel("Reset view")
                    }
                    .font(.caption.weight(.semibold))
                    .padding(10)
                    .background(Color.black.opacity(0.72))
                    .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
                    .padding(.bottom, 16)
                }
            }
        }
        .onAppear {
            location.requestLocation(ownerID: ownerID, needsHeading: true)
            if !motion.isActive {
                didStartMotionHere = true
                motion.start()
            }
            if !atomicTime.isActive {
                atomicTime.start()
            }
        }
        .onDisappear {
            location.releaseLocation(ownerID: ownerID)
            if didStartMotionHere {
                motion.stop()
                didStartMotionHere = false
            }
        }
    }

    private func enuVector(azDeg: Double, altDeg: Double) -> SIMD3<Double> {
        let az = azDeg * .pi / 180.0
        let alt = altDeg * .pi / 180.0
        return SIMD3<Double>(Darwin.cos(alt) * Darwin.sin(az), Darwin.cos(alt) * Darwin.cos(az), Darwin.sin(alt))
    }

    private func currentLookBasis(isManual: Bool) -> (forward: SIMD3<Double>, right: SIMD3<Double>, up: SIMD3<Double>, azDeg: Double, altDeg: Double) {
        if isManual || motion.attitudeMatrix == nil {
            let fwd = enuVector(azDeg: manualAzDeg, altDeg: manualAltDeg)
            let right = simd_normalize(simd_cross(fwd, SIMD3<Double>(0, 0, 1)))
            let up = simd_normalize(simd_cross(right, fwd))
            return (fwd, right, up, manualAzDeg, manualAltDeg)
        }
        let r = motion.attitudeMatrix!
        // Declination angle corrects magnetic-north reference to true north when LocationHub has both headings.
        let declinationDeg: Double = {
            if let t = location.trueHeadingDeg, let m = location.magneticHeadingDeg {
                var d = t - m
                if d > 180 { d -= 360 }
                if d < -180 { d += 360 }
                return d
            }
            return 0.0
        }()
        let decRad = declinationDeg * .pi / 180.0
        let cosD = Darwin.cos(decRad)
        let sinD = Darwin.sin(decRad)

        func toTrueENU(_ v: SIMD3<Double>) -> SIMD3<Double> {
            // CoreMotion magnetic-north frame: X=MagNorth, Y=MagWest, Z=Up -> ENU = (-Y, X, Z)
            let eMag = -v.y
            let nMag = v.x
            let eTrue = eMag * cosD + nMag * sinD
            let nTrue = -eMag * sinD + nMag * cosD
            return simd_normalize(SIMD3<Double>(eTrue, nTrue, v.z))
        }

        // CoreMotion rotationMatrix maps world -> device (v_dev = R * v_world),
        // so its transpose (rows of R) expresses device axes (X=right, Y=up, -Z=rear camera) in world coords.
        let fwd = toTrueENU(SIMD3<Double>(-r.m31, -r.m32, -r.m33))
        let right = toTrueENU(SIMD3<Double>(r.m11, r.m12, r.m13))
        let up = toTrueENU(SIMD3<Double>(r.m21, r.m22, r.m23))
        var az = Darwin.atan2(fwd.x, fwd.y) * 180.0 / .pi
        if az < 0 { az += 360.0 }
        let alt = Darwin.asin(Swift.max(-1.0, Swift.min(1.0, fwd.z))) * 180.0 / .pi
        return (fwd, right, up, az, alt)
    }

    private func hexColor(_ hex: UInt32) -> Color {
        Color(
            red: Double((hex >> 16) & 0xFF) / 255.0,
            green: Double((hex >> 8) & 0xFF) / 255.0,
            blue: Double(hex & 0xFF) / 255.0
        )
    }
}
