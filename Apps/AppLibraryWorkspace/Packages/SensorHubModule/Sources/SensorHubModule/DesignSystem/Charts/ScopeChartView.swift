import SwiftUI

/// Reusable scientific oscilloscope / multi-trace line chart.
struct ScopeChartView: View {
    struct Trace: Identifiable {
        let id: String
        let values: [Double]
        let color: Color
    }

    let traces: [Trace]
    var minY: Double? = nil
    var maxY: Double? = nil
    var gridLines: Int = 3

    var body: some View {
        Canvas { ctx, size in
            let rect = CGRect(origin: .zero, size: size)
            ctx.fill(Path(roundedRect: rect, cornerRadius: 8), with: .color(LabTheme.wellSurface))

            if gridLines > 0 {
                for i in 1...gridLines {
                    let y = size.height * CGFloat(i) / CGFloat(gridLines + 1)
                    var g = Path()
                    g.move(to: CGPoint(x: 0, y: y))
                    g.addLine(to: CGPoint(x: size.width, y: y))
                    ctx.stroke(g, with: .color(LabTheme.hairline), lineWidth: 0.7)
                }
            }

            let allVals = traces.flatMap(\.values)
            let lo = minY ?? (allVals.min() ?? 0)
            let hi = Swift.max(lo + 1e-6, maxY ?? (allVals.max() ?? 1))
            let span = hi - lo

            for trace in traces where trace.values.count > 1 {
                var p = Path()
                for (idx, v) in trace.values.enumerated() {
                    let x = size.width * CGFloat(idx) / CGFloat(trace.values.count - 1)
                    let norm = (v - lo) / span
                    let y = size.height - 4 - CGFloat(norm) * (size.height - 8)
                    if idx == 0 { p.move(to: CGPoint(x: x, y: y)) }
                    else { p.addLine(to: CGPoint(x: x, y: y)) }
                }
                ctx.stroke(p, with: .color(trace.color), style: StrokeStyle(lineWidth: 1.8, lineCap: .round, lineJoin: .round))
            }
        }
        .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(LabTheme.hairline, lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
    }
}
