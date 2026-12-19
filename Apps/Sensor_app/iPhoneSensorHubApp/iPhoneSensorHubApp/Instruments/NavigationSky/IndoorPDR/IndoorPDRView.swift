import SwiftUI

struct IndoorPDRView: View {
    @ObservedObject var navTrack: NavigationTrackManager
    let compact: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if compact {
                HStack(spacing: 8) {
                    MetricCell(label: "STEPS", value: "\(navTrack.pdrSteps)")
                    MetricCell(label: "DIST", value: String(format: "%.1f m", navTrack.pdrDistanceM))
                    MetricCell(label: "STATE", value: navTrack.isPDRActive ? "LIVE" : "IDLE")
                }
            } else {
                indoorPDRSection
            }
        }
    }

private var indoorPDRSection: some View {
    VStack(alignment: .leading, spacing: 10) {
        HStack {
            Text(navTrack.pdrStatusText)
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(LabTheme.secondaryText)
            Spacer()
            Button(navTrack.isPDRActive ? "Stop" : "Start PDR") { navTrack.togglePDR() }
                .buttonStyle(LabActionButtonStyle(color: navTrack.isPDRActive ? LabTheme.crimson : LabTheme.teal, isActive: navTrack.isPDRActive))
        }
        Canvas { ctx, size in
            let pts = navTrack.pdrPath
            let xs = pts.map(\.x), ys = pts.map(\.y)
            let minX = xs.min() ?? -1, maxX = xs.max() ?? 1
            let minY = ys.min() ?? -1, maxY = ys.max() ?? 1
            let span = Swift.max(4.0, Swift.max(maxX - minX, maxY - minY) * 1.3)
            let midX = (minX + maxX) / 2, midY = (minY + maxY) / 2
            func map(_ p: CGPoint) -> CGPoint {
                CGPoint(x: size.width / 2 + ((p.x - midX) / span) * (size.width - 20), y: size.height / 2 - ((p.y - midY) / span) * (size.height - 20))
            }
            var path = Path()
            for (i, p) in pts.enumerated() {
                let m = map(p)
                if i == 0 { path.move(to: m) } else { path.addLine(to: m) }
            }
            ctx.stroke(path, with: .color(LabTheme.cobalt), lineWidth: 2.2)
            if let origin = pts.first {
                let o = map(origin)
                ctx.fill(Path(ellipseIn: CGRect(x: o.x - 4, y: o.y - 4, width: 8, height: 8)), with: .color(LabTheme.emerald))
            }
            if let cur = pts.last {
                let c = map(cur)
                ctx.fill(Path(ellipseIn: CGRect(x: c.x - 5, y: c.y - 5, width: 10, height: 10)), with: .color(LabTheme.crimson))
            }
        }
        .frame(height: 140)
        .background(LabTheme.wellSurface)
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(LabTheme.hairline, lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 10))
        HStack {
            Text(String(format: "Stride: %.2f m", navTrack.strideLengthM)).font(.system(size: 11, design: .monospaced))
            Slider(value: $navTrack.strideLengthM, in: 0.45...1.15, step: 0.02)
            Button("Reset") { navTrack.resetPDRPath() }
                .buttonStyle(LabActionButtonStyle(color: LabTheme.slate))
        }
    }
}
}
