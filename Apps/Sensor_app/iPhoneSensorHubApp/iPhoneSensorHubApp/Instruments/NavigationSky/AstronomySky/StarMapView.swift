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
    @State private var showConstellations: Bool = true
    @State private var showLabels: Bool = true

    var body: some View {
        let lat = location.latitude ?? 45.14
        let lon = location.longitude ?? -93.15
        let now = atomicTime.atomicDate
        let lst = StarSkyCatalog.localSiderealTimeDeg(date: now, lonDeg: lon)
        let sun = LocationHub.computeSolarPosition(latDeg: lat, lonDeg: lon, date: now)
        let moon = LocationHub.computeMoonTelemetry(latDeg: lat, lonDeg: lon, date: now)
        let look = currentLookBasis()

        ZStack {
            Color(red: 0.04, green: 0.06, blue: 0.10).ignoresSafeArea()
            Canvas { ctx, size in
                let center = CGPoint(x: size.width / 2, y: size.height / 2)
                let fovScale = Swift.min(size.width, size.height) * 0.92
                func project(azDeg: Double, altDeg: Double) -> CGPoint? {
                    let vWorld = enuVector(azDeg: azDeg, altDeg: altDeg)
                    let z = simd_dot(vWorld, look.forward)
                    guard z > 0.15 else { return nil }
                    return CGPoint(x: center.x + CGFloat(simd_dot(vWorld, look.right) / z) * fovScale, y: center.y - CGFloat(simd_dot(vWorld, look.up) / z) * fovScale)
                }
                var horizon = Path(); var started = false
                for deg in stride(from: 0.0, through: 360.0, by: 6.0) {
                    if let pt = project(azDeg: deg, altDeg: 0.0) {
                        if !started { horizon.move(to: pt); started = true } else { horizon.addLine(to: pt) }
                    } else { started = false }
                }
                ctx.stroke(horizon, with: .color(.white.opacity(0.35)), style: StrokeStyle(lineWidth: 1.2, dash: [6, 6]))
                for (lbl, az) in [("N", 0.0), ("NE", 45.0), ("E", 90.0), ("SE", 135.0), ("S", 180.0), ("SW", 225.0), ("W", 270.0), ("NW", 315.0)] {
                    if let pt = project(azDeg: az, altDeg: 1.5) {
                        ctx.draw(Text(lbl).font(.system(size: 12, weight: .bold, design: .monospaced)).foregroundStyle(.white.opacity(0.8)), at: pt)
                    }
                }
                var starPts: [String: CGPoint] = [:]
                for star in StarSkyCatalog.stars {
                    let h = StarSkyCatalog.equatorialToHorizontal(raHours: star.raHours, decDeg: star.decDeg, latDeg: lat, lstDeg: lst)
                    if let pt = project(azDeg: h.az, altDeg: h.alt) { starPts[star.id] = pt }
                }
                if showConstellations {
                    for c in StarSkyCatalog.constellations {
                        var lines = Path()
                        for pair in c.pairs where pair.count == 2 {
                            let a = pair[0], b = pair[1]
                            if let pa = starPts[a], let pb = starPts[b] { lines.move(to: pa); lines.addLine(to: pb) }
                        }
                        ctx.stroke(lines, with: .color(Color(red: 0.35, green: 0.58, blue: 0.85).opacity(0.65)), lineWidth: 1.1)
                    }
                }
                for star in StarSkyCatalog.stars {
                    guard let pt = starPts[star.id] else { continue }
                    let r = Swift.max(2.0, CGFloat(4.6 - star.magnitude * 0.8))
                    ctx.fill(Path(ellipseIn: CGRect(x: pt.x - r, y: pt.y - r, width: r * 2, height: r * 2)), with: .color(hexColor(star.colorHex)))
                    if showLabels && star.magnitude < 2.2 {
                        ctx.draw(Text(star.name).font(.system(size: 11, weight: .semibold)).foregroundStyle(.white.opacity(0.85)), at: CGPoint(x: pt.x, y: pt.y - r - 9))
                    }
                }
                if let sp = project(azDeg: sun.azimuthDeg, altDeg: sun.elevationDeg) {
                    ctx.fill(Path(ellipseIn: CGRect(x: sp.x - 10, y: sp.y - 10, width: 20, height: 20)), with: .color(.yellow))
                    ctx.draw(Text("SUN").font(.system(size: 10, weight: .bold, design: .monospaced)).foregroundStyle(.yellow), at: CGPoint(x: sp.x, y: sp.y - 17))
                }
                if let mAz = moon.azimuthDeg, let mEl = moon.elevationDeg, let mp = project(azDeg: mAz, altDeg: mEl) {
                    ctx.fill(Path(ellipseIn: CGRect(x: mp.x - 8, y: mp.y - 8, width: 16, height: 16)), with: .color(.white))
                    ctx.draw(Text("MOON \(Int(moon.illuminationPct))%").font(.system(size: 10, weight: .bold, design: .monospaced)).foregroundStyle(.white), at: CGPoint(x: mp.x, y: mp.y - 15))
                }
                ctx.stroke(Path(ellipseIn: CGRect(x: center.x - 16, y: center.y - 16, width: 32, height: 32)), with: .color(.white.opacity(0.55)), lineWidth: 1.2)
            }
            .gesture(DragGesture().onChanged { val in
                guard manualDragMode || motion.attitudeMatrix == nil else { return }
                manualAzDeg = (manualAzDeg - Double(val.translation.width) * 0.04).truncatingRemainder(dividingBy: 360.0)
                if manualAzDeg < 0 { manualAzDeg += 360.0 }
                manualAltDeg = Swift.max(-40.0, Swift.min(89.0, manualAltDeg + Double(val.translation.height) * 0.03))
            })
            VStack {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("CELESTIAL SKY MAP").font(.system(size: 14, weight: .bold, design: .monospaced)).foregroundStyle(.white)
                        Text(String(format: "Az %.0f° | Alt %+.0f° | %@", look.azDeg, look.altDeg, (manualDragMode || motion.attitudeMatrix == nil) ? "Manual" : "Live IMU"))
                            .font(.system(size: 11, design: .monospaced)).foregroundStyle(.white.opacity(0.78))
                    }
                    Spacer()
                    Button { dismiss() } label: {
                        Image(systemName: "xmark.circle.fill").font(.system(size: 28)).foregroundStyle(.white).frame(width: LabTheme.minTap, height: LabTheme.minTap)
                    }
                }
                .padding(16)
                Spacer()
                HStack(spacing: 10) {
                    Toggle("Lines", isOn: $showConstellations).toggleStyle(.button).tint(LabTheme.cobalt)
                    Toggle("Labels", isOn: $showLabels).toggleStyle(.button).tint(LabTheme.cobalt)
                    Toggle(manualDragMode ? "Manual" : "Live IMU", isOn: $manualDragMode).toggleStyle(.button).tint(LabTheme.teal)
                }
                .padding(12).background(Color.black.opacity(0.7)).clipShape(RoundedRectangle(cornerRadius: 12)).padding(.bottom, 16)
            }
        }
    }

    private func enuVector(azDeg: Double, altDeg: Double) -> SIMD3<Double> {
        let az = azDeg * .pi / 180.0, alt = altDeg * .pi / 180.0
        return SIMD3<Double>(Darwin.cos(alt) * Darwin.sin(az), Darwin.cos(alt) * Darwin.cos(az), Darwin.sin(alt))
    }

    private func currentLookBasis() -> (forward: SIMD3<Double>, right: SIMD3<Double>, up: SIMD3<Double>, azDeg: Double, altDeg: Double) {
        if manualDragMode || motion.attitudeMatrix == nil {
            let fwd = enuVector(azDeg: manualAzDeg, altDeg: manualAltDeg)
            let right = simd_normalize(simd_cross(fwd, SIMD3<Double>(0, 0, 1)))
            let up = simd_normalize(simd_cross(right, fwd))
            return (fwd, right, up, manualAzDeg, manualAltDeg)
        }
        let r = motion.attitudeMatrix!
        func toENU(_ v: SIMD3<Double>) -> SIMD3<Double> { simd_normalize(SIMD3<Double>(-v.y, v.x, v.z)) }
        let fwd = toENU(SIMD3<Double>(-r.m13, -r.m23, -r.m33))
        let right = toENU(SIMD3<Double>(r.m11, r.m21, r.m31))
        let up = toENU(SIMD3<Double>(r.m12, r.m22, r.m32))
        var az = Darwin.atan2(fwd.x, fwd.y) * 180.0 / .pi
        if az < 0 { az += 360.0 }
        let alt = Darwin.asin(Swift.max(-1.0, Swift.min(1.0, fwd.z))) * 180.0 / .pi
        return (fwd, right, up, az, alt)
    }

    private func hexColor(_ hex: UInt32) -> Color {
        Color(red: Double((hex >> 16) & 0xFF) / 255.0, green: Double((hex >> 8) & 0xFF) / 255.0, blue: Double(hex & 0xFF) / 255.0)
    }
}
