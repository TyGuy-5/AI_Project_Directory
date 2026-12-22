import SwiftUI
import Darwin

struct WireframeGlobeView: View {
    let centerLatDeg: Double
    let centerLonDeg: Double
    let gpsLatDeg: Double?
    let gpsLonDeg: Double?
    let headingDeg: Double?

    private static let continents: [[(Double, Double)]] = [
        [(60, -140), (70, -160), (68, -95), (52, -55), (30, -81), (20, -97), (15, -85), (32, -117), (49, -125), (60, -140)],
        [(10, -75), (5, -50), (-15, -39), (-35, -54), (-54, -68), (-40, -74), (-5, -81), (10, -75)],
        [(36, -9), (51, 2), (60, 10), (70, 28), (55, 38), (42, 28), (36, -9)],
        [(35, -6), (32, 32), (12, 51), (-34, 25), (-34, 18), (5, -10), (20, -17), (35, -6)],
        [(42, 28), (68, 60), (72, 130), (55, 160), (35, 138), (22, 114), (8, 77), (25, 58), (42, 28)],
        [(-12, 130), (-20, 149), (-38, 148), (-34, 115), (-20, 114), (-12, 130)]
    ]

    var body: some View {
        Canvas { ctx, size in
            let cx = size.width / 2, cy = size.height / 2
            let r = Swift.min(size.width, size.height) * 0.44
            let degToRad = Double.pi / 180.0
            let lat0 = centerLatDeg * degToRad, lon0 = centerLonDeg * degToRad
            func project(latDeg: Double, lonDeg: Double) -> (pt: CGPoint, visible: Bool) {
                let lat = latDeg * degToRad, lon = lonDeg * degToRad, dLon = lon - lon0
                let cosC = Darwin.sin(lat0) * Darwin.sin(lat) + Darwin.cos(lat0) * Darwin.cos(lat) * Darwin.cos(dLon)
                let x = Darwin.cos(lat) * Darwin.sin(dLon)
                let y = Darwin.cos(lat0) * Darwin.sin(lat) - Darwin.sin(lat0) * Darwin.cos(lat) * Darwin.cos(dLon)
                return (CGPoint(x: cx + CGFloat(x) * r, y: cy - CGFloat(y) * r), cosC >= 0)
            }
            ctx.fill(Path(ellipseIn: CGRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2)), with: .color(LabTheme.cardSurface))
            ctx.stroke(Path(ellipseIn: CGRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2)), with: .color(LabTheme.cobalt), lineWidth: 1.5)
            for lat in stride(from: -60.0, through: 60.0, by: 30.0) {
                var p = Path(); var pen = false
                for lon in stride(from: -180.0, through: 180.0, by: 6.0) {
                    let pr = project(latDeg: lat, lonDeg: lon)
                    if pr.visible { if !pen { p.move(to: pr.pt); pen = true } else { p.addLine(to: pr.pt) } } else { pen = false }
                }
                ctx.stroke(p, with: .color(lat == 0 ? LabTheme.cobalt.opacity(0.45) : LabTheme.hairline), lineWidth: lat == 0 ? 1.2 : 0.8)
            }
            for lon in stride(from: -180.0, to: 180.0, by: 30.0) {
                var p = Path(); var pen = false
                for lat in stride(from: -90.0, through: 90.0, by: 6.0) {
                    let pr = project(latDeg: lat, lonDeg: lon)
                    if pr.visible { if !pen { p.move(to: pr.pt); pen = true } else { p.addLine(to: pr.pt) } } else { pen = false }
                }
                ctx.stroke(p, with: .color(lon == 0 ? LabTheme.cobalt.opacity(0.45) : LabTheme.hairline), lineWidth: lon == 0 ? 1.2 : 0.8)
            }
            for poly in Self.continents {
                var p = Path(); var pen = false
                for (la, lo) in poly {
                    let pr = project(latDeg: la, lonDeg: lo)
                    if pr.visible { if !pen { p.move(to: pr.pt); pen = true } else { p.addLine(to: pr.pt) } } else { pen = false }
                }
                ctx.stroke(p, with: .color(LabTheme.teal.opacity(0.85)), lineWidth: 1.2)
            }
            if let gLat = gpsLatDeg, let gLon = gpsLonDeg {
                let pr = project(latDeg: gLat, lonDeg: gLon)
                if pr.visible {
                    if let hdg = headingDeg {
                        let hRad = hdg * degToRad
                        let tip = CGPoint(x: pr.pt.x + CGFloat(Darwin.sin(hRad)) * 22.0, y: pr.pt.y - CGFloat(Darwin.cos(hRad)) * 22.0)
                        var arrow = Path(); arrow.move(to: pr.pt); arrow.addLine(to: tip)
                        ctx.stroke(arrow, with: .color(LabTheme.crimson), lineWidth: 2.2)
                    }
                    ctx.fill(Path(ellipseIn: CGRect(x: pr.pt.x - 5, y: pr.pt.y - 5, width: 10, height: 10)), with: .color(LabTheme.crimson))
                    ctx.stroke(Path(ellipseIn: CGRect(x: pr.pt.x - 5, y: pr.pt.y - 5, width: 10, height: 10)), with: .color(.white), lineWidth: 1.5)
                }
            }
        }
    }
}
