import Observation
import SwiftUI

@Observable
final class LaneSwitchEngine {
    struct Obstacle {
        let lane: Int
        var y: CGFloat
        let isStar: Bool
    }

    var playerLane = 1
    var score = 0
    var bestScore = ScoreStore.integer(forKey: "best_laneSwitch")
    var isPlaying = false

    @ObservationIgnored private(set) var obstacles: [Obstacle] = []
    @ObservationIgnored private let clock = FrameDeltaClock()
    @ObservationIgnored private var spawnAccumulator: TimeInterval = 0

    func start() {
        playerLane = 1
        obstacles = []
        score = 0
        spawnAccumulator = 0
        clock.reset()
        isPlaying = true
    }

    func moveLeft() {
        if playerLane > 0 { playerLane -= 1 }
    }

    func moveRight() {
        if playerLane < 2 { playerLane += 1 }
    }

    func step(to date: Date) {
        guard isPlaying else { return }
        let dt = clock.step(to: date)
        guard dt > 0 else { return }

        let speed = min(0.92, 0.43 + CGFloat(score) * 0.008) // normalized height/sec
        var remaining: [Obstacle] = []
        for var obs in obstacles {
            obs.y += speed * CGFloat(dt)
            if abs(obs.y - 0.84) < 0.06 && obs.lane == playerLane {
                if obs.isStar {
                    score += 5
                    FeedbackEngine.impact(.light)
                    continue
                } else {
                    isPlaying = false
                    bestScore = ScoreStore.recordHighScore(score, forKey: "best_laneSwitch")
                    FeedbackEngine.notify(.error)
                    return
                }
            }
            if obs.y < 1.05 {
                remaining.append(obs)
            } else if !obs.isStar {
                score += 1
            }
        }
        obstacles = remaining

        spawnAccumulator += dt
        let spawnInterval = max(0.36, 0.60 - Double(score) * 0.004)
        if spawnAccumulator >= spawnInterval {
            spawnAccumulator -= spawnInterval
            obstacles.append(
                Obstacle(
                    lane: Int.random(in: 0...2),
                    y: -0.05,
                    isStar: Int.random(in: 0..<5) == 0
                )
            )
        }
    }
}

struct LaneSwitchView: View {
    @State private var engine = LaneSwitchEngine()

    var body: some View {
        VStack(spacing: 14) {
            HStack {
                ScorePill(title: "SCORE", value: "\(engine.score)")
                Spacer()
                ScorePill(title: "BEST", value: "\(engine.bestScore)")
            }
            .padding(.horizontal)

            ZStack {
                RoundedRectangle(cornerRadius: 22, style: .continuous)
                    .fill(Color(.secondarySystemBackground))

                TimelineView(.animation(paused: !engine.isPlaying)) { timeline in
                    Canvas { context, size in
                        engine.step(to: timeline.date)
                        let laneWidth = size.width / 3

                        // Lane dividers
                        for i in 1...2 {
                            let x = laneWidth * CGFloat(i)
                            var p = Path()
                            p.move(to: CGPoint(x: x, y: 0))
                            p.addLine(to: CGPoint(x: x, y: size.height))
                            context.stroke(p, with: .color(.secondary.opacity(0.25)), style: StrokeStyle(lineWidth: 2, dash: [10, 8]))
                        }

                        guard engine.isPlaying else { return }

                        // Obstacles & Stars
                        for obs in engine.obstacles {
                            let cx = laneWidth * (CGFloat(obs.lane) + 0.5)
                            let cy = obs.y * size.height
                            let rect = CGRect(x: cx - 18, y: cy - 18, width: 36, height: 36)
                            if obs.isStar {
                                context.fill(Path(ellipseIn: rect), with: .color(.yellow.opacity(0.25)))
                                context.draw(
                                    Image(systemName: "star.fill"),
                                    at: CGPoint(x: cx, y: cy)
                                )
                            } else {
                                context.fill(Path(roundedRect: rect, cornerRadius: 8), with: .color(.red))
                                context.draw(
                                    Text("!").font(.headline.bold()).foregroundStyle(.white),
                                    at: CGPoint(x: cx, y: cy)
                                )
                            }
                        }

                        // Player vehicle
                        let px = laneWidth * (CGFloat(engine.playerLane) + 0.5)
                        let py = size.height * 0.84
                        let carRect = CGRect(x: px - 18, y: py - 24, width: 36, height: 48)
                        context.fill(Path(roundedRect: carRect, cornerRadius: 10), with: .color(.cyan))
                        context.stroke(Path(roundedRect: carRect, cornerRadius: 10), with: .color(.white.opacity(0.8)), lineWidth: 2)
                    }
                }

                if !engine.isPlaying {
                    VStack(spacing: 10) {
                        Image(systemName: "arrow.left.arrow.right")
                            .font(.system(size: 46))
                            .foregroundStyle(.cyan)
                        Text("Switch lanes to dodge red barriers & grab stars!")
                            .font(.subheadline)
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                            .padding(.horizontal)
                        if engine.score > 0 {
                            Text("Final Score: \(engine.score)")
                                .font(.title3.bold())
                        }
                    }
                }
            }
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .padding(.horizontal)

            HStack(spacing: 14) {
                Button {
                    engine.moveLeft()
                } label: {
                    Label("Left", systemImage: "chevron.left")
                        .frame(maxWidth: .infinity, minHeight: 48)
                }
                .buttonStyle(.bordered)
                .disabled(!engine.isPlaying)

                Button(engine.isPlaying ? "Restart" : "Start") {
                    engine.start()
                }
                .buttonStyle(.borderedProminent)
                .frame(maxWidth: .infinity)

                Button {
                    engine.moveRight()
                } label: {
                    Label("Right", systemImage: "chevron.right")
                        .frame(maxWidth: .infinity, minHeight: 48)
                }
                .buttonStyle(.bordered)
                .disabled(!engine.isPlaying)
            }
            .padding(.horizontal)
        }
        .padding(.vertical)
        .navigationTitle("Lane Switch")
        .navigationBarTitleDisplayMode(.inline)
        .onDisappear { engine.isPlaying = false }
    }
}
