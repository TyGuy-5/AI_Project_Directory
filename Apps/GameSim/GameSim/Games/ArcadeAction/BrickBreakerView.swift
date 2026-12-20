import Observation
import SwiftUI

@Observable
final class BrickBreakerEngine {
    struct Brick {
        let row: Int
        let col: Int
        var alive: Bool = true
    }

    let cols = 6
    let rows = 4
    let rowColors: [Color] = [.red, .orange, .yellow, .green]

    var score = 0
    var lives = 3
    var bestScore = ScoreStore.integer(forKey: "best_brickBreaker")
    var isPlaying = false

    @ObservationIgnored var paddleX: CGFloat = 0.5
    @ObservationIgnored private(set) var bricks: [Brick] = []
    @ObservationIgnored private(set) var ball = CGPoint(x: 0.5, y: 0.78)
    @ObservationIgnored private var velocity = CGVector(dx: 0.44, dy: -0.56)
    @ObservationIgnored private let clock = FrameDeltaClock()

    init() {
        resetBricks()
    }

    func resetBricks() {
        var list: [Brick] = []
        for r in 0..<rows {
            for c in 0..<cols {
                list.append(Brick(row: r, col: c))
            }
        }
        bricks = list
    }

    func start() {
        score = 0
        lives = 3
        resetBricks()
        ball = CGPoint(x: 0.5, y: 0.78)
        velocity = CGVector(dx: 0.44, dy: -0.56)
        clock.reset()
        isPlaying = true
    }

    func step(to date: Date) {
        guard isPlaying else { return }
        let dt = CGFloat(clock.step(to: date))
        guard dt > 0 else { return }

        ball.x += velocity.dx * dt
        ball.y += velocity.dy * dt

        if ball.x < 0.03 {
            ball.x = 0.03
            velocity.dx = abs(velocity.dx)
        } else if ball.x > 0.97 {
            ball.x = 0.97
            velocity.dx = -abs(velocity.dx)
        }
        if ball.y < 0.03 {
            ball.y = 0.03
            velocity.dy = abs(velocity.dy)
        }

        if velocity.dy > 0 && abs(ball.y - 0.88) < 0.03 && abs(ball.x - paddleX) < 0.16 {
            velocity.dy = -abs(velocity.dy)
            velocity.dx += (ball.x - paddleX) * 1.2
            FeedbackEngine.impact(.light)
        }

        for i in bricks.indices where bricks[i].alive {
            let bx = (CGFloat(bricks[i].col) + 0.5) / CGFloat(cols)
            let by = 0.10 + CGFloat(bricks[i].row) * 0.07
            if abs(ball.x - bx) < 0.09 && abs(ball.y - by) < 0.04 {
                bricks[i].alive = false
                velocity.dy *= -1
                score += 10
                bestScore = ScoreStore.recordHighScore(score, forKey: "best_brickBreaker")
                FeedbackEngine.impact(.soft)
                break
            }
        }

        if bricks.allSatisfy({ !$0.alive }) {
            isPlaying = false
            FeedbackEngine.notify(.success)
            return
        }

        if ball.y > 1.02 {
            lives -= 1
            if lives <= 0 {
                isPlaying = false
                FeedbackEngine.notify(.error)
                return
            }
            ball = CGPoint(x: 0.5, y: 0.78)
            velocity = CGVector(dx: Bool.random() ? 0.44 : -0.44, dy: -0.56)
        }
    }
}

struct BrickBreakerView: View {
    @State private var engine = BrickBreakerEngine()

    var body: some View {
        VStack(spacing: 14) {
            HStack {
                ScorePill(title: "SCORE", value: "\(engine.score)")
                ScorePill(title: "LIVES", value: "\(engine.lives)")
                Spacer()
                ScorePill(title: "BEST", value: "\(engine.bestScore)")
            }
            .padding(.horizontal)

            GeometryReader { geo in
                ZStack {
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .fill(Color(.secondarySystemBackground))

                    TimelineView(.animation(paused: !engine.isPlaying)) { timeline in
                        Canvas { context, size in
                            engine.step(to: timeline.date)
                            let brickW = (size.width - 40) / CGFloat(engine.cols)

                            for b in engine.bricks where b.alive {
                                let rect = CGRect(
                                    x: 20 + brickW * CGFloat(b.col) + 3,
                                    y: 30 + CGFloat(b.row) * 28,
                                    width: brickW - 6,
                                    height: 20
                                )
                                let color = engine.rowColors[b.row % engine.rowColors.count]
                                context.fill(Path(roundedRect: rect, cornerRadius: 6), with: .color(color))
                            }

                            let paddleRect = CGRect(
                                x: engine.paddleX * size.width - 48,
                                y: size.height * 0.9 - 7,
                                width: 96,
                                height: 14
                            )
                            context.fill(Path(roundedRect: paddleRect, cornerRadius: 7), with: .color(.purple))

                            let ballRect = CGRect(
                                x: engine.ball.x * size.width - 8,
                                y: engine.ball.y * size.height - 8,
                                width: 16,
                                height: 16
                            )
                            context.fill(Path(ellipseIn: ballRect), with: .color(.primary))
                        }
                    }

                    if !engine.isPlaying {
                        Text(engine.bricks.allSatisfy({ !$0.alive }) && engine.score > 0 ? "Cleared!" : "Drag to move paddle")
                            .font(.headline)
                            .padding(12)
                            .background(.ultraThinMaterial)
                            .clipShape(Capsule())
                    }
                }
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            engine.paddleX = Physics2D.clamp(value.location.x / max(1, geo.size.width), min: 0.14, max: 0.86)
                        }
                )
            }
            .padding(.horizontal)

            Button(engine.isPlaying ? "Restart" : "Start") {
                engine.start()
            }
            .buttonStyle(.borderedProminent)
            .padding(.horizontal)
        }
        .padding(.vertical)
        .navigationTitle("Brick Breaker")
        .navigationBarTitleDisplayMode(.inline)
        .onDisappear { engine.isPlaying = false }
    }
}
