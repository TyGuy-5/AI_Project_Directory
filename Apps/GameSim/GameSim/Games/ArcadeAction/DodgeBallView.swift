import Observation
import SwiftUI

@Observable
final class DodgeBallEngine {
    struct Ball {
        var position: CGPoint
        var velocity: CGVector
    }

    var seconds = 0
    var bestSeconds = ScoreStore.integer(forKey: "best_dodgeBall")
    var isPlaying = false

    @ObservationIgnored var player = CGPoint(x: 0.5, y: 0.5)
    @ObservationIgnored private(set) var balls: [Ball] = []
    @ObservationIgnored private let clock = FrameDeltaClock()
    @ObservationIgnored private var secondAccumulator: TimeInterval = 0

    func start() {
        seconds = 0
        player = CGPoint(x: 0.5, y: 0.5)
        balls = [
            Ball(position: CGPoint(x: 0.1, y: 0.1), velocity: CGVector(dx: 0.43, dy: 0.36)),
            Ball(position: CGPoint(x: 0.9, y: 0.1), velocity: CGVector(dx: -0.40, dy: 0.46))
        ]
        secondAccumulator = 0
        clock.reset()
        isPlaying = true
    }

    func step(to date: Date) {
        guard isPlaying else { return }
        let dt = clock.step(to: date)
        guard dt > 0 else { return }
        let fdt = CGFloat(dt)

        for i in balls.indices {
            var pos = balls[i].position
            var vel = balls[i].velocity
            pos.x += vel.dx * fdt
            pos.y += vel.dy * fdt
            Physics2D.bounceInBounds(
                position: &pos,
                velocity: &vel,
                minX: 0.04, maxX: 0.96,
                minY: 0.04, maxY: 0.96
            )
            balls[i].position = pos
            balls[i].velocity = vel

            if Physics2D.distance(pos, player) < 0.065 {
                isPlaying = false
                bestSeconds = ScoreStore.recordHighScore(seconds, forKey: "best_dodgeBall")
                FeedbackEngine.notify(.error)
                return
            }
        }

        secondAccumulator += dt
        if secondAccumulator >= 1.0 {
            secondAccumulator -= 1.0
            seconds += 1
            if seconds.isMultiple(of: 5) && balls.count < 8 {
                balls.append(Ball(position: CGPoint(x: 0.1, y: 0.9), velocity: CGVector(dx: 0.46, dy: -0.43)))
            }
        }
    }
}

struct DodgeBallView: View {
    @State private var engine = DodgeBallEngine()

    var body: some View {
        VStack(spacing: 14) {
            HStack {
                ScorePill(title: "TIME", value: "\(engine.seconds)s")
                Spacer()
                ScorePill(title: "BEST", value: "\(engine.bestSeconds)s")
            }
            .padding(.horizontal)

            GeometryReader { geo in
                ZStack {
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .fill(Color(.secondarySystemBackground))

                    if engine.isPlaying {
                        TimelineView(.animation(paused: !engine.isPlaying)) { timeline in
                            Canvas { context, size in
                                engine.step(to: timeline.date)

                                for b in engine.balls {
                                    let rect = CGRect(
                                        x: b.position.x * size.width - 12,
                                        y: b.position.y * size.height - 12,
                                        width: 24,
                                        height: 24
                                    )
                                    context.fill(Path(ellipseIn: rect), with: .color(.red))
                                }

                                let playerRect = CGRect(
                                    x: engine.player.x * size.width - 15,
                                    y: engine.player.y * size.height - 15,
                                    width: 30,
                                    height: 30
                                )
                                context.fill(Path(ellipseIn: playerRect), with: .color(.cyan))
                            }
                        }
                    } else {
                        VStack(spacing: 10) {
                            Image(systemName: "figure.run")
                                .font(.system(size: 48))
                                .foregroundStyle(.cyan)
                            Text("Drag to dodge bouncing dodgeballs as long as possible.")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.center)
                                .padding(.horizontal)
                            if engine.seconds > 0 {
                                Text("Survived \(engine.seconds) seconds")
                                    .font(.headline)
                            }
                        }
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            guard engine.isPlaying else { return }
                            engine.player = CGPoint(
                                x: Physics2D.clamp(value.location.x / max(1, geo.size.width), min: 0.06, max: 0.94),
                                y: Physics2D.clamp(value.location.y / max(1, geo.size.height), min: 0.06, max: 0.94)
                            )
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
        .navigationTitle("Dodge Ball")
        .navigationBarTitleDisplayMode(.inline)
        .onDisappear { engine.isPlaying = false }
    }
}
