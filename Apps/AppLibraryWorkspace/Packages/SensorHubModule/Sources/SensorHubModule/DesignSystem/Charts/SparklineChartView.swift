import SwiftUI

struct SparklineChartView: View {
    let values: [Double]
    let color: Color
    let title: String
    let unit: String

    var body: some View {
        let minVal = values.min() ?? 0
        let maxVal = values.max() ?? 1
        let latest = values.last ?? 0

        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text(title).font(.system(size: 9.5, weight: .bold, design: .monospaced)).foregroundStyle(LabTheme.secondaryText)
                Spacer()
                Text(String(format: "%.2f %@", latest, unit)).font(.system(size: 10, weight: .bold, design: .monospaced)).monospacedDigit().foregroundStyle(color)
            }
            Canvas { ctx, size in
                guard values.count >= 2 else { return }
                let span = Swift.max(maxVal - minVal, 1e-4)
                let stepX = size.width / CGFloat(values.count - 1)
                var mid = Path(); mid.move(to: CGPoint(x: 0, y: size.height / 2)); mid.addLine(to: CGPoint(x: size.width, y: size.height / 2))
                ctx.stroke(mid, with: .color(LabTheme.hairline), style: StrokeStyle(lineWidth: 0.8, dash: [4, 4]))
                var line = Path(); var fill = Path()
                for (i, v) in values.enumerated() {
                    let x = CGFloat(i) * stepX
                    let normY = (v - minVal) / span
                    let y = size.height - 6 - CGFloat(normY) * (size.height - 12)
                    if i == 0 { line.move(to: CGPoint(x: x, y: y)); fill.move(to: CGPoint(x: x, y: size.height)); fill.addLine(to: CGPoint(x: x, y: y)) }
                    else { line.addLine(to: CGPoint(x: x, y: y)); fill.addLine(to: CGPoint(x: x, y: y)) }
                }
                fill.addLine(to: CGPoint(x: size.width, y: size.height)); fill.closeSubpath()
                ctx.fill(fill, with: .color(color.opacity(0.11)))
                ctx.stroke(line, with: .color(color), lineWidth: 1.8)
            }
            .frame(height: 54)
            .background(LabTheme.wellSurface)
            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(LabTheme.hairline, lineWidth: 1))
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
    }
}
