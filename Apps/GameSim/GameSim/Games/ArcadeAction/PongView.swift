import Observation
import SwiftUI

@Observable
final class PongEngine {
    var playerScore = 0
    var botScore = 0
    var wins = ScoreStore.integer(forKey: "wins_pong")
    var isPlaying = false

    @ObservationIgnored var playerX: CGFloat = 0.5
    @ObservationIgnored private(set) var botX: CGFloat = 0.5
    @ObservationIgnored private(set) var ball = CGPoint(x: 0.5, y: 0.5)
    @ObservationIgnored private var velocity = CGVector(dx: 0.45, dy: 0.58)
    @ObservationIgnored private let clock = FrameDeltaClock()

    func start() {
        playerScore = 0
        botScore = 0
        resetBall(towardsPlayer: true)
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

        // Bot AI
        let diff = ball.x - botX
        let maxBotStep = 0.62 * dt
        botX += Physics2D.clamp(diff, min: -maxBotStep, max: maxBotStep)
        botX = Physics2D.clamp(botX, min: 0.14, max: 0.86)

        // Player paddle bounce
        if velocity.dy > 0 && abs(ball.y - 0.90) < 0.03 && abs(ball.x - playerX) < 0.15 {
            velocity.dy = -abs(velocity.dy) * 1.03
            velocity.dx += (ball.x - playerX) * 1.6
            FeedbackEngine.impact(.light)
        }

        // Bot paddle bounce
        if velocity.dy < 0 && abs(ball.y - 0.10) < 0.03 && abs(ball.x - botX) < 0.15 {
            velocity.dy = abs(velocity.dy) * 1.02
            FeedbackEngine.impact(.soft)
        }

        if ball.y > 1.02 {
            botScore += 1
            if botScore >= 7 {
                isPlaying = false
                FeedbackEngine.notify(.error)
                return
            }
            resetBall(towardsPlayer: false)
        } else if ball.y < -0.02 {
            playerScore += 1
            if playerScore >= 7 {
                wins = ScoreStore.incrementWins(forKey: "wins_pong")
                isPlaying = false
                FeedbackEngine.notify(.success)
                return
            }
            resetBall(towardsPlayer: true)
        }
    }

    private func resetBall(towardsPlayer: Bool) {
        ball = CGPoint(x: 0.5, y: 0.5)
        velocity = CGVector(
            dx: Bool.random() ? 0.44 : -0.44,
            dy: towardsPlayer ? 0.56 : -0.56
        )
    }
}

struct PongView: View {
    @State private var engine = PongEngine()

    var body: some View {
        VStack(spacing: 14) {
            HStack {
                ScorePill(title: "YOU", value: "\(engine.playerScore)")
                ScorePill(title: "BOT", value: "\(engine.botScore)")
                Spacer()
                ScorePill(title: "WINS", value: "\(engine.wins)")
            }
            .padding(.horizontal)

            GeometryReader { geo in
                ZStack {
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .fill(Color(.secondarySystemBackground))

                    TimelineView(.animation(paused: !engine.isPlaying)) { timeline in
                        Canvas { context, size in
                            engine.step(to: timeline.date)

                            var mid = Path()
                            mid.move(to: CGPoint(x: 0, y: size.height / 2))
                            mid.addLine(to: CGPoint(x: size.width, y: size.height / 2))
                            context.stroke(mid, with: .color(.secondary.opacity(0.3)), style: StrokeStyle(lineWidth: 2, dash: [8]))

                            let botRect = CGRect(x: engine.botX * size.width - 45, y: size.height * 0.08 - 7, width: 90, height: 14)
                            context.fill(Path(roundedRect: botRect, cornerRadius: 7), with: .color(.red))

                            let playerRect = CGRect(x: engine.playerX * size.width - 45, y: size.height * 0.92 - 7, width: 90, height: 14)
                            context.fill(Path(roundedRect: playerRect, cornerRadius: 7), with: .color(.green))

                            let ballRect = CGRect(x: engine.ball.x * size.width - 9, y: engine.ball.y * size.height - 9, width: 18, height: 18)
                            context.fill(Path(ellipseIn: ballRect), with: .color(.primary))
                        }
                    }

                    if !engine.isPlaying {
                        Text(engine.playerScore >= 7 ? "You Win!" : (engine.botScore >= 7 ? "Bot Wins!" : "First to 7 wins. Drag to move paddle."))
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
                            engine.playerX = Physics2D.clamp(value.location.x / max(1, geo.size.width), min: 0.14, max: 0.86)
                        }
                )
            }
            .padding(.horizontal)

            Button(engine.isPlaying ? "Restart" : "Start Match") {
                engine.start()
            }
            .buttonStyle(.borderedProminent)
            .padding(.horizontal)
        }
        .padding(.vertical)
        .navigationTitle("Pong")
        .navigationBarTitleDisplayMode(.inline)
        .onDisappear { engine.isPlaying = false }
    }
}
