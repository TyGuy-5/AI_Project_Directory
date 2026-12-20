import Observation
import SwiftUI

@Observable
final class FieldGoalEngine {
    var yardLine = 25
    var bestYards = ScoreStore.integer(forKey: "best_football")
    var isKicking = false
    var postHighlight: Color = .yellow
    var isOver = false
    var statusText = "Tap Kick when centered between the uprights!"

    @ObservationIgnored private(set) var aimX: CGFloat = 0.5
    @ObservationIgnored private(set) var ballX: CGFloat = 0.5
    @ObservationIgnored private(set) var ballY: CGFloat = 0.8
    @ObservationIgnored private(set) var ballScale: CGFloat = 1.0
    @ObservationIgnored private(set) var ballSpin: Double = 0

    @ObservationIgnored private let clock = FrameDeltaClock()
    @ObservationIgnored private var kickProgress: Double = 0
    @ObservationIgnored private var launchX: CGFloat = 0.5
    @ObservationIgnored private var kickIsGood = false
    @ObservationIgnored private var inCooldown = false
    @ObservationIgnored private var cooldownRemaining: TimeInterval = 0

    func step(to date: Date) {
        let dt = clock.step(to: date)
        guard dt > 0 else { return }

        if inCooldown {
            cooldownRemaining -= dt
            if cooldownRemaining <= 0 {
                inCooldown = false
                if !isOver { postHighlight = .yellow }
                ballScale = 1.0
                ballSpin = 0
                isKicking = false
            }
            return
        }

        if isKicking {
            kickProgress = min(1.0, kickProgress + dt / 0.36)
            ballY = 0.8 - CGFloat(kickProgress) * 0.62
            ballX = launchX
            ballScale = 1.0 - CGFloat(kickProgress) * 0.42
            ballSpin += dt * 1500

            if kickProgress >= 1.0 {
                if kickIsGood {
                    postHighlight = .green
                    bestYards = ScoreStore.recordHighScore(yardLine, forKey: "best_football")
                    yardLine += 5
                    statusText = "IT'S GOOD! Next: \(yardLine) yds"
                    FeedbackEngine.notify(.success)
                } else {
                    postHighlight = .red
                    isOver = true
                    statusText = "Wide! Missed from \(yardLine) yds."
                    FeedbackEngine.notify(.error)
                }
                inCooldown = true
                cooldownRemaining = 0.45
            }
        } else if !isOver {
            let speed = 2.4 + Double(yardLine - 25) * 0.08
            aimX = 0.5 + 0.4 * sin(clock.elapsed * speed)
        }
    }

    func kick() {
        guard !isKicking, !isOver else { return }
        launchX = aimX
        kickIsGood = abs(launchX - 0.5) < 0.14
        ballX = launchX
        ballY = 0.8
        ballScale = 1.0
        ballSpin = 0
        kickProgress = 0
        inCooldown = false
        isKicking = true
    }

    func reset() {
        yardLine = 25
        isOver = false
        isKicking = false
        inCooldown = false
        postHighlight = .yellow
        clock.reset()
        statusText = "Tap Kick when centered between the uprights!"
    }
}

struct FieldGoalView: View {
    @State private var engine = FieldGoalEngine()

    var body: some View {
        VStack(spacing: 16) {
            HStack {
                ScorePill(title: "DISTANCE", value: "\(engine.yardLine) yd")
                Spacer()
                ScorePill(title: "BEST", value: "\(engine.bestYards) yd")
            }
            .padding(.horizontal)

            Text(engine.statusText)
                .font(.subheadline.bold())
                .animation(.easeInOut(duration: 0.2), value: engine.statusText)

            TimelineView(.animation(paused: engine.isOver && !engine.isKicking)) { timeline in
                Canvas { context, size in
                    engine.step(to: timeline.date)

                    let cx = size.width / 2
                    // Goalposts
                    let leftPost = CGRect(x: cx - 49, y: 40, width: 8, height: 110)
                    let rightPost = CGRect(x: cx + 41, y: 40, width: 8, height: 110)
                    let crossbar = CGRect(x: cx - 49, y: 150, width: 98, height: 8)
                    let base = CGRect(x: cx - 4, y: 158, width: 8, height: 40)
                    for r in [leftPost, rightPost, crossbar, base] {
                        context.fill(Path(r), with: .color(engine.postHighlight))
                    }

                    // Football
                    let bx = (engine.isKicking ? engine.ballX : engine.aimX) * size.width
                    let by = (engine.isKicking ? engine.ballY : 0.8) * size.height
                    let w = 24 * engine.ballScale
                    let h = 38 * engine.ballScale

                    context.drawLayer { layer in
                        layer.translateBy(x: bx, y: by)
                        layer.rotate(by: .degrees(engine.ballSpin))
                        let rect = CGRect(x: -w / 2, y: -h / 2, width: w, height: h)
                        layer.fill(Path(ellipseIn: rect), with: .color(.brown))
                        var laces = Path()
                        laces.move(to: CGPoint(x: 0, y: -h * 0.22))
                        laces.addLine(to: CGPoint(x: 0, y: h * 0.22))
                        layer.stroke(laces, with: .color(.white), lineWidth: 2)
                    }
                }
            }
            .background(Color.green.opacity(0.22))
            .clipShape(RoundedRectangle(cornerRadius: 22))
            .padding(.horizontal)

            Button(engine.isOver ? "Play Again" : (engine.isKicking ? "Kicking..." : "Kick!")) {
                if engine.isOver {
                    engine.reset()
                } else {
                    engine.kick()
                }
            }
            .buttonStyle(.borderedProminent)
            .disabled(engine.isKicking)
            .padding(.horizontal)
        }
        .padding(.vertical)
        .navigationTitle("Field Goal")
        .navigationBarTitleDisplayMode(.inline)
    }
}
