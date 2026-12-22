import Observation
import SwiftUI

@Observable
final class CoinCollectorEngine {
    struct Hazard {
        var position: CGPoint
        var velocity: CGVector // normalized units per second
    }

    var score = 0
    var bestScore = ScoreStore.integer(forKey: "best_coinCollector")
    var isPlaying = false

    @ObservationIgnored var playerPos = CGPoint(x: 0.5, y: 0.5)
    @ObservationIgnored private(set) var coinPos = CGPoint(x: 0.25, y: 0.25)
    @ObservationIgnored private(set) var hazards: [Hazard] = []
    @ObservationIgnored private let clock = FrameDeltaClock()

    func start() {
        score = 0
        playerPos = CGPoint(x: 0.5, y: 0.5)
        spawnCoin()
        hazards = [
            Hazard(position: CGPoint(x: 0.15, y: 0.15), velocity: CGVector(dx: 0.36, dy: 0.27)),
            Hazard(position: CGPoint(x: 0.85, y: 0.85), velocity: CGVector(dx: -0.30, dy: -0.40))
        ]
        clock.reset()
        isPlaying = true
    }

    func step(to date: Date) {
        guard isPlaying else { return }
        let dt = CGFloat(clock.step(to: date))
        guard dt > 0 else { return }

        for i in hazards.indices {
            var pos = hazards[i].position
            var vel = hazards[i].velocity
            pos.x += vel.dx * dt
            pos.y += vel.dy * dt
            Physics2D.bounceInBounds(
                position: &pos,
                velocity: &vel,
                minX: 0.06, maxX: 0.94,
                minY: 0.06, maxY: 0.94
            )
            hazards[i].position = pos
            hazards[i].velocity = vel

            if Physics2D.distance(pos, playerPos) < 0.065 {
                isPlaying = false
                bestScore = ScoreStore.recordHighScore(score, forKey: "best_coinCollector")
                FeedbackEngine.notify(.error)
                return
            }
        }

        if Physics2D.distance(coinPos, playerPos) < 0.08 {
            score += 1
            FeedbackEngine.impact(.light)
            spawnCoin()
            if score.isMultiple(of: 5) && hazards.count < 6 {
                hazards.append(Hazard(position: CGPoint(x: 0.1, y: 0.9), velocity: CGVector(dx: 0.40, dy: -0.33)))
            }
        }
    }

    private func spawnCoin() {
        coinPos = CGPoint(x: CGFloat.random(in: 0.1...0.9), y: CGFloat.random(in: 0.1...0.9))
    }
}

struct CoinCollectorView: View {
    @State private var engine = CoinCollectorEngine()

    var body: some View {
        VStack(spacing: 14) {
            HStack {
                ScorePill(title: "COINS", value: "\(engine.score)")
                Spacer()
                ScorePill(title: "BEST", value: "\(engine.bestScore)")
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

                                // Coin
                                let cx = engine.coinPos.x * size.width
                                let cy = engine.coinPos.y * size.height
                                let coinRect = CGRect(x: cx - 15, y: cy - 15, width: 30, height: 30)
                                context.fill(Path(ellipseIn: coinRect), with: .color(.yellow))
                                context.stroke(Path(ellipseIn: coinRect), with: .color(.orange), lineWidth: 2)
                                context.draw(
                                    Text("$").font(.system(size: 16, weight: .black)).foregroundStyle(.brown),
                                    at: CGPoint(x: cx, y: cy)
                                )

                                // Hazards
                                for h in engine.hazards {
                                    let hx = h.position.x * size.width
                                    let hy = h.position.y * size.height
                                    let rect = CGRect(x: hx - 12, y: hy - 12, width: 24, height: 24)
                                    context.fill(Path(ellipseIn: rect), with: .color(.red))
                                }

                                // Player
                                let px = engine.playerPos.x * size.width
                                let py = engine.playerPos.y * size.height
                                let pRect = CGRect(x: px - 15, y: py - 15, width: 30, height: 30)
                                context.fill(Path(ellipseIn: pRect), with: .color(.blue))
                                context.stroke(Path(ellipseIn: pRect), with: .color(.white), lineWidth: 2.5)
                            }
                        }
                    } else {
                        VStack(spacing: 10) {
                            Image(systemName: "circle.circle.fill")
                                .font(.system(size: 48))
                                .foregroundStyle(.yellow)
                            Text("Drag anywhere in the arena to collect coins & dodge red orbs.")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.center)
                                .padding(.horizontal)
                            if engine.score > 0 {
                                Text("Final Coins: \(engine.score)")
                                    .font(.title3.bold())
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
                            engine.playerPos = CGPoint(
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
        .navigationTitle("Coin Collector")
        .navigationBarTitleDisplayMode(.inline)
        .onDisappear { engine.isPlaying = false }
    }
}
