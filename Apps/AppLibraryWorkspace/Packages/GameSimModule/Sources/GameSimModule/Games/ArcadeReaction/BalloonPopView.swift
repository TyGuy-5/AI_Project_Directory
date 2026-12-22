import Observation
import SwiftUI

@Observable
final class BalloonPopEngine {
    struct Balloon {
        let id: UUID
        var x: CGFloat
        var y: CGFloat
        let speed: CGFloat
        let color: Color
        let points: Int
        let isBomb: Bool
    }

    var score = 0
    var timeRemaining = 25
    var bestScore = ScoreStore.integer(forKey: "best_balloonPop")
    var isPlaying = false

    @ObservationIgnored private(set) var balloons: [Balloon] = []
    @ObservationIgnored private let clock = FrameDeltaClock()
    @ObservationIgnored private var spawnAccum: TimeInterval = 0
    @ObservationIgnored private var secondAccum: TimeInterval = 0

    func start() {
        score = 0
        timeRemaining = 25
        balloons = []
        spawnAccum = 0
        secondAccum = 0
        clock.reset()
        isPlaying = true
    }

    func step(to date: Date) {
        guard isPlaying else { return }
        let dt = clock.step(to: date)
        guard dt > 0 else { return }
        let fdt = CGFloat(dt)

        for i in balloons.indices {
            balloons[i].y -= balloons[i].speed * fdt
        }
        balloons.removeAll { $0.y < -0.1 }

        spawnAccum += dt
        if spawnAccum >= 0.40 {
            spawnAccum -= 0.40
            spawnBalloon()
        }

        secondAccum += dt
        if secondAccum >= 1.0 {
            secondAccum -= 1.0
            if timeRemaining > 1 {
                timeRemaining -= 1
            } else {
                timeRemaining = 0
                isPlaying = false
                bestScore = ScoreStore.recordHighScore(score, forKey: "best_balloonPop")
                FeedbackEngine.notify(.success)
            }
        }
    }

    func handleTap(at location: CGPoint, in size: CGSize) {
        guard isPlaying, size.width > 0, size.height > 0 else { return }
        // Check topmost balloon (last drawn)
        for idx in balloons.indices.reversed() {
            let b = balloons[idx]
            let bx = b.x * size.width
            let by = b.y * size.height
            if hypot(location.x - bx, location.y - by) < 32 {
                let removed = balloons.remove(at: idx)
                score = max(0, score + removed.points)
                if removed.isBomb {
                    FeedbackEngine.notify(.error)
                } else {
                    FeedbackEngine.impact(.light)
                }
                return
            }
        }
    }

    private func spawnBalloon() {
        let roll = Int.random(in: 0..<10)
        let isBomb = roll == 0
        let isGold = roll == 1
        let color: Color = isBomb ? .primary : (isGold ? .yellow : [.pink, .red, .blue, .green, .purple].randomElement()!)
        let pts = isBomb ? -3 : (isGold ? 3 : 1)
        balloons.append(
            Balloon(
                id: UUID(),
                x: CGFloat.random(in: 0.12...0.88),
                y: 1.08,
                speed: CGFloat.random(in: 0.30...0.60),
                color: color,
                points: pts,
                isBomb: isBomb
            )
        )
    }
}

struct BalloonPopView: View {
    @State private var engine = BalloonPopEngine()

    var body: some View {
        VStack(spacing: 14) {
            HStack {
                ScorePill(title: "SCORE", value: "\(engine.score)")
                Spacer()
                ScorePill(title: "TIME", value: "\(engine.timeRemaining)s")
                ScorePill(title: "BEST", value: "\(engine.bestScore)")
            }
            .padding(.horizontal)

            GeometryReader { geo in
                ZStack {
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .fill(Color.cyan.opacity(0.12))

                    if engine.isPlaying {
                        TimelineView(.animation(paused: !engine.isPlaying)) { timeline in
                            Canvas { context, size in
                                engine.step(to: timeline.date)

                                for b in engine.balloons {
                                    let cx = b.x * size.width
                                    let cy = b.y * size.height

                                    if b.isBomb {
                                        let rect = CGRect(x: cx - 20, y: cy - 20, width: 40, height: 40)
                                        context.fill(Path(ellipseIn: rect), with: .color(.primary))
                                        context.draw(
                                            Text("💣").font(.title2),
                                            at: CGPoint(x: cx, y: cy)
                                        )
                                    } else {
                                        // String
                                        var str = Path()
                                        str.move(to: CGPoint(x: cx, y: cy + 22))
                                        str.addQuadCurve(
                                            to: CGPoint(x: cx + 4, y: cy + 44),
                                            control: CGPoint(x: cx - 6, y: cy + 33)
                                        )
                                        context.stroke(str, with: .color(.secondary.opacity(0.5)), lineWidth: 1.5)

                                        let rect = CGRect(x: cx - 20, y: cy - 24, width: 40, height: 48)
                                        context.fill(Path(ellipseIn: rect), with: .color(b.color))
                                        context.fill(
                                            Path(ellipseIn: CGRect(x: cx - 10, y: cy - 16, width: 8, height: 12)),
                                            with: .color(.white.opacity(0.35))
                                        )
                                        if b.points > 1 {
                                            context.draw(
                                                Text("+\(b.points)").font(.caption.bold()).foregroundStyle(.black),
                                                at: CGPoint(x: cx, y: cy)
                                            )
                                        }
                                    }
                                }
                            }
                        }
                        .contentShape(Rectangle())
                        .gesture(
                            SpatialTapGesture()
                                .onEnded { value in
                                    engine.handleTap(at: value.location, in: geo.size)
                                }
                        )
                    } else {
                        VStack(spacing: 10) {
                            Image(systemName: "balloon.fill")
                                .font(.system(size: 48))
                                .foregroundStyle(.pink)
                            Text("Pop rising balloons! Gold = +3, avoid bombs (-3).")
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
            }
            .padding(.horizontal)

            Button(engine.isPlaying ? "Restart" : "Start") {
                engine.start()
            }
            .buttonStyle(.borderedProminent)
            .padding(.horizontal)
        }
        .padding(.vertical)
        .navigationTitle("Balloon Pop")
        .navigationBarTitleDisplayMode(.inline)
        .onDisappear { engine.isPlaying = false }
    }
}
