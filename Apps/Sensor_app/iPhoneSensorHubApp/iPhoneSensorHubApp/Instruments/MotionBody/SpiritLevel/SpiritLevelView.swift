import SwiftUI

struct SpiritLevelView: View {
    @ObservedObject var motion: MotionHub
    let compact: Bool

    var body: some View {
        let p = motion.calibratedPitchDeg
        let r = motion.calibratedRollDeg
        let tilt = motion.combinedTiltDeg
        let isLevel = tilt < 0.8

        VStack(alignment: .leading, spacing: 12) {
    HStack(spacing: 8) {
        MetricCell(label: "PITCH (Y)", value: String(format: "%+.1f°", p))
        MetricCell(label: "ROLL (X)", value: String(format: "%+.1f°", r))
        MetricCell(label: "ORIENT", value: motion.deviceOrientationText, accent: isLevel ? LabTheme.emerald : nil)
    }

    if !compact {
        HStack(spacing: 14) {
            Canvas { ctx, size in
                let c = CGPoint(x: size.width / 2, y: size.height / 2)
                let rad = Swift.min(size.width, size.height) / 2 - 6
                ctx.fill(Path(ellipseIn: CGRect(x: c.x - rad, y: c.y - rad, width: rad * 2, height: rad * 2)), with: .color(LabTheme.wellSurface))
                ctx.stroke(Path(ellipseIn: CGRect(x: c.x - rad, y: c.y - rad, width: rad * 2, height: rad * 2)), with: .color(LabTheme.hairline), lineWidth: 1.5)
                ctx.stroke(Path(ellipseIn: CGRect(x: c.x - rad * 0.5, y: c.y - rad * 0.5, width: rad, height: rad)), with: .color(LabTheme.hairline), lineWidth: 1)
                ctx.stroke(Path(ellipseIn: CGRect(x: c.x - 14, y: c.y - 14, width: 28, height: 28)), with: .color(isLevel ? LabTheme.emerald : LabTheme.cobalt), lineWidth: 1.5)
                var cross = Path()
                cross.move(to: CGPoint(x: c.x - rad, y: c.y)); cross.addLine(to: CGPoint(x: c.x + rad, y: c.y))
                cross.move(to: CGPoint(x: c.x, y: c.y - rad)); cross.addLine(to: CGPoint(x: c.x, y: c.y + rad))
                ctx.stroke(cross, with: .color(LabTheme.hairline), lineWidth: 1)
                let nx = Swift.max(-1.0, Swift.min(1.0, -r / 25.0))
                let ny = Swift.max(-1.0, Swift.min(1.0, p / 25.0))
                let mag = Darwin.sqrt(nx * nx + ny * ny)
                let scale = mag > 1.0 ? (1.0 / mag) : 1.0
                let bx = c.x + CGFloat(nx * scale) * (rad - 12)
                let by = c.y + CGFloat(ny * scale) * (rad - 12)
                ctx.fill(Path(ellipseIn: CGRect(x: bx - 11, y: by - 11, width: 22, height: 22)), with: .color(isLevel ? LabTheme.emerald : LabTheme.cobalt))
                ctx.stroke(Path(ellipseIn: CGRect(x: bx - 11, y: by - 11, width: 22, height: 22)), with: .color(.white), lineWidth: 2)
            }
            .frame(width: 132, height: 132)

            VStack(alignment: .leading, spacing: 10) {
                VStack(alignment: .leading, spacing: 4) {
                    Text("HORIZONTAL AXIS").font(.system(size: 9.5, weight: .bold, design: .monospaced)).foregroundStyle(LabTheme.secondaryText)
                    GeometryReader { geo in
                        let frac = Swift.max(0.0, Swift.min(1.0, (-r + 45.0) / 90.0))
                        let xPos = CGFloat(frac) * (geo.size.width - 14) + 7
                        ZStack(alignment: .leading) {
                            RoundedRectangle(cornerRadius: 6).fill(LabTheme.wellSurface).overlay(RoundedRectangle(cornerRadius: 6).stroke(LabTheme.hairline, lineWidth: 1))
                            Rectangle().fill(LabTheme.hairline).frame(width: 2).offset(x: geo.size.width / 2 - 1)
                            Circle().fill(abs(r) < 0.8 ? LabTheme.emerald : LabTheme.cobalt).frame(width: 14, height: 14).offset(x: xPos - 7)
                        }
                    }
                    .frame(height: 24)
                }
                HStack(spacing: 8) {
                    Button("Zero Cal") { motion.calibrateLevelZero() }
                        .buttonStyle(LabActionButtonStyle(color: LabTheme.emerald))
                        .frame(maxWidth: .infinity)
                    Button("Reset") { motion.resetLevelCalibration() }
                        .buttonStyle(LabActionButtonStyle(color: LabTheme.slate))
                }
            }
        }
    }
}
    }
}
