import Observation
import SwiftUI

@Observable
final class DartsEngine {
    struct DartHit: Identifiable {
        let id = UUID()
        let x: CGFloat
        let y: CGFloat
    }

    var remaining = 301
    var throwsCount = 0
    var bestDarts = ScoreStore.integer(forKey: "best_darts")
    var phase = 0 // 0=oscillating X, 1=oscillating Y
    var recentHits: [DartHit] = []
    var lastThrowText = "Tap Lock X to aim horizontally!"

    @ObservationIgnored private(set) var aimX: CGFloat = 0.5
    @ObservationIgnored private(set) var aimY: CGFloat = 0.5
    @ObservationIgnored private let clock = FrameDeltaClock()

    func updateAim(date: Date) {
        _ = clock.step(to: date)
        let t = clock.elapsed * 2.8
        if phase == 0 {
            aimX = 0.5 + 0.45 * sin(t)
        } else if phase == 1 {
            aimY = 0.5 + 0.45 * cos(t * 1.15)
        }
    }

    func handleThrow() {
        if phase == 0 {
            phase = 1
            lastThrowText = "Now tap Throw Dart to lock vertical aim!"
        } else if phase == 1 {
            throwsCount += 1
            recentHits.append(DartHit(x: aimX, y: aimY))
            if recentHits.count > 3 { recentHits.removeFirst() }

            let dx = (aimX - 0.5) * 260
            let dy = (aimY - 0.5) * 260
            let dist = hypot(dx, dy)
            let pts: Int
            if dist <= 10 { pts = 50 }
            else if dist <= 22 { pts = 25 }
            else if dist <= 65 { pts = Int.random(in: 12...20) * 3 }
            else if dist <= 120 { pts = Int.random(in: 10...20) * (dist > 110 ? 2 : 1) }
            else { pts = 0 }

            if pts <= remaining {
                remaining -= pts
                lastThrowText = pts > 0 ? "Scored \(pts)!" : "Missed board!"
                FeedbackEngine.impact(.medium)
            } else {
                lastThrowText = "Bust! Needed \(remaining) or less."
                FeedbackEngine.notify(.warning)
            }

            if remaining == 0 {
                lastThrowText = "Checkout in \(throwsCount) darts!"
                bestDarts = ScoreStore.recordBestLow(throwsCount, forKey: "best_darts")
                FeedbackEngine.notify(.success)
            }
            phase = 0
        }
    }

    func reset() {
        remaining = 301
        throwsCount = 0
        phase = 0
        recentHits = []
        clock.reset()
        lastThrowText = "Tap Lock X to aim horizontally!"
    }
}

struct DartsView: View {
    @State private var engine = DartsEngine()

    var body: some View {
        VStack(spacing: 16) {
            HStack {
                ScorePill(title: "LEFT", value: "\(engine.remaining)")
                ScorePill(title: "DARTS", value: "\(engine.throwsCount)")
                Spacer()
                ScorePill(title: "BEST", value: engine.bestDarts > 0 ? "\(engine.bestDarts)" : "--")
            }
            .padding(.horizontal)

            Text(engine.lastThrowText)
                .font(.subheadline.bold())
                .foregroundStyle(.secondary)

            TimelineView(.animation(paused: engine.remaining == 0)) { timeline in
                Canvas { context, size in
                    engine.updateAim(date: timeline.date)
                    let center = CGPoint(x: size.width / 2, y: size.height / 2)

                    func drawRing(diameter: CGFloat, fill: Color) {
                        let r = CGRect(x: center.x - diameter / 2, y: center.y - diameter / 2, width: diameter, height: diameter)
                        context.fill(Path(ellipseIn: r), with: .color(fill))
                    }

                    func strokeRing(diameter: CGFloat, stroke: Color, width: CGFloat) {
                        let r = CGRect(x: center.x - diameter / 2, y: center.y - diameter / 2, width: diameter, height: diameter)
                        context.stroke(Path(ellipseIn: r), with: .color(stroke), lineWidth: width)
                    }

                    drawRing(diameter: 260, fill: .black)
                    strokeRing(diameter: 240, stroke: .red, width: 14)
                    drawRing(diameter: 190, fill: Color(.systemBackground))
                    strokeRing(diameter: 130, stroke: .green, width: 14)
                    drawRing(diameter: 44, fill: .green)
                    drawRing(diameter: 20, fill: .red)

                    // Aim crosshairs
                    let vx = engine.aimX * size.width
                    let hy = engine.aimY * size.height
                    var vLine = Path()
                    vLine.move(to: CGPoint(x: vx, y: 0))
                    vLine.addLine(to: CGPoint(x: vx, y: size.height))
                    context.stroke(vLine, with: .color(.orange.opacity(0.7)), lineWidth: 2)

                    var hLine = Path()
                    hLine.move(to: CGPoint(x: 0, y: hy))
                    hLine.addLine(to: CGPoint(x: size.width, y: hy))
                    context.stroke(hLine, with: .color(.orange.opacity(0.7)), lineWidth: 2)

                    for hit in engine.recentHits {
                        let rect = CGRect(x: hit.x * size.width - 5.5, y: hit.y * size.height - 5.5, width: 11, height: 11)
                        context.fill(Path(ellipseIn: rect), with: .color(.yellow))
                        context.stroke(Path(ellipseIn: rect), with: .color(.black), lineWidth: 1.5)
                    }
                }
            }
            .frame(width: 260, height: 260)

            Spacer()

            HStack(spacing: 12) {
                Button(engine.remaining == 0 ? "New 301" : (engine.phase == 0 ? "Lock X" : "Throw Dart")) {
                    if engine.remaining == 0 {
                        engine.reset()
                    } else {
                        engine.handleThrow()
                    }
                }
                .buttonStyle(.borderedProminent)
                .frame(maxWidth: .infinity)

                Button("Reset") {
                    engine.reset()
                }
                .buttonStyle(.bordered)
            }
            .padding(.horizontal)
        }
        .padding(.vertical)
        .navigationTitle("Darts")
        .navigationBarTitleDisplayMode(.inline)
    }
}
