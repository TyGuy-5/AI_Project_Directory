import Observation
import SwiftUI

@Observable
final class AirHockeyEngine {
    var playerScore = 0
    var botScore = 0
    var wins = ScoreStore.integer(forKey: "wins_airHockey")
    var isPlaying = false

    @ObservationIgnored var player = CGPoint(x: 0.5, y: 0.82)
    @ObservationIgnored private(set) var bot = CGPoint(x: 0.5, y: 0.18)
    @ObservationIgnored private(set) var puck = CGPoint(x: 0.5, y: 0.5)
    @ObservationIgnored private var velocity = CGVector(dx: 0.36, dy: 0.44)
    @ObservationIgnored private let clock = FrameDeltaClock()

    func start() {
        playerScore = 0
        botScore = 0
        resetPuck()
        clock.reset()
        isPlaying = true
    }

    func step(to date: Date) {
        guard isPlaying else { return }
        let dt = CGFloat(clock.step(to: date))
        guard dt > 0 else { return }

        puck.x += velocity.dx * dt
        puck.y += velocity.dy * dt
        let damping = pow(0.85, dt)
        velocity.dx *= damping
        velocity.dy *= damping

        if puck.x < 0.04 {
            puck.x = 0.04
            velocity.dx = abs(velocity.dx)
        } else if puck.x > 0.96 {
            puck.x = 0.96
            velocity.dx = -abs(velocity.dx)
        }

        let inGoalX = puck.x > 0.32 && puck.x < 0.68
        if puck.y < 0.02 {
            if inGoalX {
                playerScore += 1
                FeedbackEngine.impact(.medium)
                if playerScore >= 5 {
                    wins = ScoreStore.incrementWins(forKey: "wins_airHockey")
                    isPlaying = false
                    FeedbackEngine.notify(.success)
                    return
                }
                resetPuck()
            } else {
                puck.y = 0.02
                velocity.dy = abs(velocity.dy)
            }
        } else if puck.y > 0.98 {
            if inGoalX {
                botScore += 1
                FeedbackEngine.impact(.medium)
                if botScore >= 5 {
                    isPlaying = false
                    FeedbackEngine.notify(.error)
                    return
                }
                resetPuck()
            } else {
                puck.y = 0.98
                velocity.dy = -abs(velocity.dy)
            }
        }

        // Bot AI
        let targetX = Physics2D.clamp(puck.x, min: 0.15, max: 0.85)
        let maxBotStep = 0.60 * dt
        bot.x += Physics2D.clamp(targetX - bot.x, min: -maxBotStep, max: maxBotStep)

        // Striker collisions
        for striker in [player, bot] {
            if let normal = Physics2D.collisionNormal(from: striker, to: puck, threshold: 0.09) {
                velocity = CGVector(dx: normal.dx * 0.88, dy: normal.dy * 0.88)
                puck.x = striker.x + normal.dx * 0.091
                puck.y = striker.y + normal.dy * 0.091
                FeedbackEngine.impact(.light)
            }
        }
    }

    private func resetPuck() {
        puck = CGPoint(x: 0.5, y: 0.5)
        velocity = CGVector(dx: Bool.random() ? 0.36 : -0.36, dy: Bool.random() ? 0.44 : -0.44)
    }
}

struct AirHockeyView: View {
    @State private var engine = AirHockeyEngine()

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
                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .fill(Color.blue.opacity(0.08))
                        .overlay(
                            RoundedRectangle(cornerRadius: 24, style: .continuous)
                                .stroke(Color.blue.opacity(0.3), lineWidth: 3)
                        )

                    TimelineView(.animation(paused: !engine.isPlaying)) { timeline in
                        Canvas { context, size in
                            engine.step(to: timeline.date)

                            // Center line
                            var center = Path()
                            center.move(to: CGPoint(x: 0, y: size.height / 2))
                            center.addLine(to: CGPoint(x: size.width, y: size.height / 2))
                            context.stroke(center, with: .color(.blue.opacity(0.25)), lineWidth: 2)

                            // Goals
                            let goalW = size.width * 0.36
                            let topGoal = CGRect(x: (size.width - goalW) / 2, y: 0, width: goalW, height: 8)
                            let botGoal = CGRect(x: (size.width - goalW) / 2, y: size.height - 8, width: goalW, height: 8)
                            context.fill(Path(roundedRect: topGoal, cornerRadius: 4), with: .color(.red.opacity(0.6)))
                            context.fill(Path(roundedRect: botGoal, cornerRadius: 4), with: .color(.green.opacity(0.6)))

                            // Strikers
                            let botRect = CGRect(x: engine.bot.x * size.width - 22, y: engine.bot.y * size.height - 22, width: 44, height: 44)
                            context.fill(Path(ellipseIn: botRect), with: .color(.red))

                            let playerRect = CGRect(x: engine.player.x * size.width - 22, y: engine.player.y * size.height - 22, width: 44, height: 44)
                            context.fill(Path(ellipseIn: playerRect), with: .color(.green))

                            // Puck
                            let puckRect = CGRect(x: engine.puck.x * size.width - 12, y: engine.puck.y * size.height - 12, width: 24, height: 24)
                            context.fill(Path(ellipseIn: puckRect), with: .color(.primary))
                        }
                    }

                    if !engine.isPlaying {
                        Text(engine.playerScore >= 5 ? "You Win!" : (engine.botScore >= 5 ? "Bot Wins!" : "First to 5! Drag your green striker."))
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
                            engine.player = CGPoint(
                                x: Physics2D.clamp(value.location.x / max(1, geo.size.width), min: 0.08, max: 0.92),
                                y: Physics2D.clamp(value.location.y / max(1, geo.size.height), min: 0.55, max: 0.92)
                            )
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
        .navigationTitle("Air Hockey")
        .navigationBarTitleDisplayMode(.inline)
        .onDisappear { engine.isPlaying = false }
    }
}
