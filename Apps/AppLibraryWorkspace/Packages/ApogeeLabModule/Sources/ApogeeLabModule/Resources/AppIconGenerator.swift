import SwiftUI

struct ApogeeAppIconView: View {
    var body: some View {
        ZStack {
            // Deep aerospace blueprint gradient
            LinearGradient(
                colors: [
                    Color(red: 0.03, green: 0.07, blue: 0.14),
                    Color(red: 0.06, green: 0.14, blue: 0.26)
                ],
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )

            // Blueprint grid lines
            Canvas { ctx, size in
                let step = size.width / 8
                var grid = Path()
                for i in 1..<8 {
                    let pos = CGFloat(i) * step
                    grid.move(to: CGPoint(x: pos, y: 0))
                    grid.addLine(to: CGPoint(x: pos, y: size.height))
                    grid.move(to: CGPoint(x: 0, y: pos))
                    grid.addLine(to: CGPoint(x: size.width, y: pos))
                }
                ctx.stroke(grid, with: .color(Color.cyan.opacity(0.16)), lineWidth: 3)

                // Parabolic trajectory arc
                var arc = Path()
                arc.move(to: CGPoint(x: size.width * 0.14, y: size.height * 0.88))
                arc.addQuadCurve(
                    to: CGPoint(x: size.width * 0.86, y: size.height * 0.88),
                    control: CGPoint(x: size.width * 0.50, y: size.height * 0.08)
                )
                ctx.stroke(
                    arc,
                    with: .color(Color(red: 0.98, green: 0.78, blue: 0.18).opacity(0.75)),
                    style: StrokeStyle(lineWidth: 10, dash: [22, 16])
                )
            }

            // Stylized Blueprint Rocket
            VStack(spacing: 0) {
                // Nose
                Triangle()
                    .fill(Color(red: 0.22, green: 0.78, blue: 0.98))
                    .frame(width: 170, height: 190)

                // Body + CoM Dot
                ZStack {
                    RoundedRectangle(cornerRadius: 10)
                        .fill(Color(red: 0.88, green: 0.95, blue: 1.0))
                        .frame(width: 170, height: 310)
                    Circle()
                        .fill(Color(red: 0.98, green: 0.78, blue: 0.18))
                        .frame(width: 56, height: 56)
                        .overlay(Circle().stroke(Color.black, lineWidth: 8))
                }

                // Exhaust plume
                Triangle()
                    .fill(
                        LinearGradient(
                            colors: [.yellow, .orange, .clear],
                            startPoint: .bottom,
                            endPoint: .top
                        )
                    )
                    .rotationEffect(.degrees(180))
                    .frame(width: 120, height: 170)
            }
            .rotationEffect(.degrees(22))
            .offset(x: -10, y: 20)
        }
        .frame(width: 1024, height: 1024)
    }
}

private struct Triangle: Shape {
    func path(in rect: CGRect) -> Path {
        var p = Path()
        p.move(to: CGPoint(x: rect.midX, y: rect.minY))
        p.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
        p.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
        p.closeSubpath()
        return p
    }
}

#Preview {
    ApogeeAppIconView()
        .scaleEffect(0.32)
}
