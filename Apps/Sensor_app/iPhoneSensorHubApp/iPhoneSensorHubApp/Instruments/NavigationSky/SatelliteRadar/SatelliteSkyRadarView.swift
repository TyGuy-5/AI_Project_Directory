import SwiftUI
import Darwin

struct SatelliteSkyRadarView: View {
    let satellites: [TrackedSatellite]
    let phoneAzDeg: Double?
    let phonePitchDeg: Double
    let isAligned: Bool

    var body: some View {
        Canvas { ctx, size in
            let c = CGPoint(x: size.width / 2, y: size.height / 2)
            let rad = Swift.min(size.width, size.height) / 2 - 12
            ctx.fill(Path(ellipseIn: CGRect(x: c.x - rad, y: c.y - rad, width: rad * 2, height: rad * 2)), with: .color(LabTheme.wellSurface))
            for frac in [1.0, 0.66, 0.33] {
                let r = rad * CGFloat(frac)
                ctx.stroke(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)), with: .color(LabTheme.hairline), lineWidth: 1)
            }
            var axes = Path()
            axes.move(to: CGPoint(x: c.x - rad, y: c.y)); axes.addLine(to: CGPoint(x: c.x + rad, y: c.y))
            axes.move(to: CGPoint(x: c.x, y: c.y - rad)); axes.addLine(to: CGPoint(x: c.x, y: c.y + rad))
            ctx.stroke(axes, with: .color(LabTheme.hairline), lineWidth: 1)
            ctx.draw(Text("N").font(.system(size: 10, weight: .bold, design: .monospaced)).foregroundStyle(LabTheme.navy), at: CGPoint(x: c.x, y: c.y - rad - 6))
            ctx.draw(Text("S").font(.system(size: 10, weight: .bold, design: .monospaced)).foregroundStyle(LabTheme.secondaryText), at: CGPoint(x: c.x, y: c.y + rad + 6))
            ctx.draw(Text("E").font(.system(size: 10, weight: .bold, design: .monospaced)).foregroundStyle(LabTheme.secondaryText), at: CGPoint(x: c.x + rad + 6, y: c.y))
            ctx.draw(Text("W").font(.system(size: 10, weight: .bold, design: .monospaced)).foregroundStyle(LabTheme.secondaryText), at: CGPoint(x: c.x - rad - 6, y: c.y))
            func skyPoint(azDeg: Double, elDeg: Double) -> CGPoint {
                let rFrac = Swift.max(0.0, Swift.min(1.0, (90.0 - elDeg) / 90.0))
                let azRad = azDeg * Double.pi / 180.0
                return CGPoint(x: c.x + CGFloat(Darwin.sin(azRad) * rFrac) * rad, y: c.y - CGFloat(Darwin.cos(azRad) * rFrac) * rad)
            }
            for sat in satellites {
                let pt = skyPoint(azDeg: sat.azimuthDeg, elDeg: sat.elevationDeg)
                let col = sat.isEmergencyRelay ? LabTheme.cobalt : LabTheme.teal
                let sz: CGFloat = sat.isEmergencyRelay ? 8 : 6
                ctx.fill(Path(ellipseIn: CGRect(x: pt.x - sz / 2, y: pt.y - sz / 2, width: sz, height: sz)), with: .color(col))
            }
            if let az = phoneAzDeg {
                let aimPt = skyPoint(azDeg: az, elDeg: Swift.max(0.0, Swift.min(90.0, phonePitchDeg)))
                ctx.stroke(Path(ellipseIn: CGRect(x: aimPt.x - 8, y: aimPt.y - 8, width: 16, height: 16)), with: .color(isAligned ? LabTheme.emerald : LabTheme.crimson), lineWidth: 2)
            }
        }
    }
}
