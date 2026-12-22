import Observation
import SwiftUI

@Observable
final class ArcheryEngine {
    struct ArrowHit: Identifiable {
        let id = UUID()
        let x: CGFloat
        let y: CGFloat
    }

    var arrowsLeft = 6
    var score = 0
    var bestScore = ScoreStore.integer(forKey: "best_archery")
    var hits: [ArrowHit] = []
    var statusText = "Tap Loose Arrow when near the gold!"

    @ObservationIgnored private(set) var aim = CGPoint(x: 0.5, y: 0.5)
    @ObservationIgnored private let clock = FrameDeltaClock()

    func updateAim(date: Date) {
        _ = clock.step(to: date)
        let t = clock.elapsed * 2.4
        aim = CGPoint(
            x: 0.5 + 0.34 * sin(t * 1.1),
            y: 0.5 + 0.34 * cos(t * 1.4)
        )
    }

    func looseArrow() {
        guard arrowsLeft > 0 else { return }
        arrowsLeft -= 1
        hits.append(ArrowHit(x: aim.x, y: aim.y))

        let dist = hypot((aim.x - 0.5) * 240, (aim.y - 0.5) * 240)
        let pts: Int
        if dist <= 22 { pts = 10 }
        else if dist <= 48 { pts = 8 }
        else if dist <= 72 { pts = 6 }
        else if dist <= 96 { pts = 4 }
        else if dist <= 120 { pts = 2 }
        else { pts = 0 }

        score += pts
        statusText = pts > 0 ? "+\(pts) points!" : "Missed target!"
        if pts >= 8 { FeedbackEngine.notify(.success) } else { FeedbackEngine.impact(.medium) }

        if arrowsLeft == 0 {
            bestScore = ScoreStore.recordHighScore(score, forKey: "best_archery")
            statusText = "Round Complete: \(score) pts"
        }
    }

    func reset() {
        arrowsLeft = 6
        score = 0
        hits = []
        clock.reset()
        statusText = "Tap Loose Arrow when near the gold!"
    }
}

struct ArcheryView: View {
    @State private var engine = ArcheryEngine()

    var body: some View {
        VStack(spacing: 16) {
            HStack {
                ScorePill(title: "SCORE", value: "\(engine.score)")
                ScorePill(title: "ARROWS", value: "\(engine.arrowsLeft)")
                Spacer()
                ScorePill(title: "BEST", value: "\(engine.bestScore)")
            }
            .padding(.horizontal)

            Text(engine.statusText)
                .font(.subheadline.bold())
                .animation(.easeInOut(duration: 0.2), value: engine.statusText)

            TimelineView(.animation(paused: engine.arrowsLeft == 0)) { timeline in
                Canvas { context, size in
                    engine.updateAim(date: timeline.date)
                    let center = CGPoint(x: size.width / 2, y: size.height / 2)

                    let rings: [(CGFloat, Color)] = [
                        (240, .white), (192, .black), (144, .blue), (96, .red), (44, .yellow)
                    ]
                    for (diam, color) in rings {
                        let rect = CGRect(x: center.x - diam / 2, y: center.y - diam / 2, width: diam, height: diam)
                        context.fill(Path(ellipseIn: rect), with: .color(color))
                        if diam == 240 {
                            context.stroke(Path(ellipseIn: rect), with: .color(.gray), lineWidth: 2)
                        }
                    }

                    for hit in engine.hits {
                        let rect = CGRect(x: hit.x * size.width - 5, y: hit.y * size.height - 5, width: 10, height: 10)
                        context.fill(Path(ellipseIn: rect), with: .color(.green))
                        context.stroke(Path(ellipseIn: rect), with: .color(.white), lineWidth: 1.5)
                    }

                    // Crosshair
                    let ax = engine.aim.x * size.width
                    let ay = engine.aim.y * size.height
                    var ch = Path()
                    ch.move(to: CGPoint(x: ax - 10, y: ay))
                    ch.addLine(to: CGPoint(x: ax + 10, y: ay))
                    ch.move(to: CGPoint(x: ax, y: ay - 10))
                    ch.addLine(to: CGPoint(x: ax, y: ay + 10))
                    context.stroke(ch, with: .color(.green), lineWidth: 2.5)
                }
            }
            .frame(width: 240, height: 240)

            Spacer()

            Button(engine.arrowsLeft == 0 ? "Play Again" : "Loose Arrow") {
                if engine.arrowsLeft == 0 {
                    engine.reset()
                } else {
                    engine.looseArrow()
                }
            }
            .buttonStyle(.borderedProminent)
            .padding(.horizontal)
        }
        .padding(.vertical)
        .navigationTitle("Archery")
        .navigationBarTitleDisplayMode(.inline)
    }
}
