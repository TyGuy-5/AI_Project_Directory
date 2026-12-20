import Observation
import SwiftUI

@Observable
final class BowlingEngine {
    var frame = 1
    var standingPins: [Bool] = Array(repeating: true, count: 10)
    var ballInFrame = 1
    var totalScore = 0
    var bestScore = ScoreStore.integer(forKey: "best_bowling")
    var isRolling = false
    var statusText = "Tap Bowl when aligned with the pins!"

    @ObservationIgnored private(set) var aimX: CGFloat = 0.5
    @ObservationIgnored private(set) var ballX: CGFloat = 0.5
    @ObservationIgnored private(set) var ballY: CGFloat = 0.85
    @ObservationIgnored private(set) var ballScale: CGFloat = 1.0
    @ObservationIgnored private(set) var ballRotation: Double = 0

    @ObservationIgnored private let clock = FrameDeltaClock()
    @ObservationIgnored private var rollProgress: Double = 0
    @ObservationIgnored private var launchX: CGFloat = 0.5
    @ObservationIgnored private var inCooldown = false
    @ObservationIgnored private var cooldownRemaining: TimeInterval = 0

    let pinLayout: [(x: CGFloat, y: CGFloat)] = [
        (0.32, 0.13), (0.44, 0.13), (0.56, 0.13), (0.68, 0.13),
        (0.38, 0.19), (0.50, 0.19), (0.62, 0.19),
        (0.44, 0.25), (0.56, 0.25),
        (0.50, 0.31)
    ]

    func step(to date: Date) {
        let dt = clock.step(to: date)
        guard dt > 0 else { return }

        if inCooldown {
            cooldownRemaining -= dt
            if cooldownRemaining <= 0 {
                inCooldown = false
                finishBallTurn()
            }
            return
        }

        if isRolling {
            rollProgress = min(1.0, rollProgress + dt / 0.48)
            ballY = 0.85 - CGFloat(rollProgress) * 0.64
            let isGutter = abs(launchX - 0.5) > 0.25
            ballX = isGutter ? launchX : launchX + (0.5 - launchX) * CGFloat(rollProgress * 0.15)
            ballScale = 1.0 - CGFloat(rollProgress) * 0.28
            ballRotation += dt * 1260

            if rollProgress >= 1.0 {
                resolvePinImpact(at: ballX)
                inCooldown = true
                cooldownRemaining = 0.65
            }
        } else if frame <= 10 {
            aimX = 0.5 + 0.32 * sin(clock.elapsed * 3.0)
        }
    }

    func roll() {
        guard !isRolling, frame <= 10 else { return }
        launchX = aimX
        ballX = launchX
        ballY = 0.85
        ballScale = 1.0
        ballRotation = 0
        rollProgress = 0
        inCooldown = false
        isRolling = true
        statusText = "Rolling..."
    }

    private func resolvePinImpact(at impactX: CGFloat) {
        let isGutter = abs(impactX - 0.5) > 0.25
        guard !isGutter else {
            statusText = "Gutter ball!"
            FeedbackEngine.impact(.rigid)
            return
        }

        let accuracy = max(0, 1.0 - abs(impactX - 0.5) * 3.6)
        var knocked = 0
        for idx in 0..<10 where standingPins[idx] {
            let pinDist = abs(pinLayout[idx].x - impactX)
            let threshold = 0.08 + accuracy * 0.24
            if pinDist <= threshold || (accuracy > 0.82 && Double.random(in: 0...1) < 0.88) {
                standingPins[idx] = false
                knocked += 1
            }
        }

        totalScore += knocked
        let pinsLeft = standingPins.filter { $0 }.count
        if pinsLeft == 0 {
            if ballInFrame == 1 {
                totalScore += 5
                statusText = "STRIKE! (+5 bonus)"
            } else {
                totalScore += 2
                statusText = "SPARE! (+2 bonus)"
            }
            FeedbackEngine.notify(.success)
        } else if knocked == 0 {
            statusText = "Missed the pins!"
        } else {
            statusText = "Knocked \(knocked) pin\(knocked == 1 ? "" : "s")!"
            FeedbackEngine.impact(.medium)
        }
    }

    private func finishBallTurn() {
        let pinsLeft = standingPins.filter { $0 }.count
        if pinsLeft == 0 || ballInFrame == 2 {
            frame += 1
            ballInFrame = 1
            standingPins = Array(repeating: true, count: 10)
        } else {
            ballInFrame = 2
            statusText = "Ball 2 — \(pinsLeft) pin\(pinsLeft == 1 ? "" : "s") left!"
        }

        if frame > 10 {
            bestScore = ScoreStore.recordHighScore(totalScore, forKey: "best_bowling")
            statusText = "Game Over! Final Score: \(totalScore)"
        }

        ballY = 0.85
        ballScale = 1.0
        ballRotation = 0
        isRolling = false
    }

    func reset() {
        frame = 1
        standingPins = Array(repeating: true, count: 10)
        ballInFrame = 1
        totalScore = 0
        ballY = 0.85
        ballScale = 1.0
        ballRotation = 0
        isRolling = false
        inCooldown = false
        clock.reset()
        statusText = "Tap Bowl when aligned with the pins!"
    }
}

struct BowlingView: View {
    @State private var engine = BowlingEngine()

    var body: some View {
        VStack(spacing: 16) {
            HStack {
                ScorePill(title: "SCORE", value: "\(engine.totalScore)")
                ScorePill(title: "FRAME", value: "\(min(engine.frame, 10))/10")
                ScorePill(title: "BALL", value: "\(engine.ballInFrame)/2")
                Spacer()
                ScorePill(title: "BEST", value: "\(engine.bestScore)")
            }
            .padding(.horizontal)

            Text(engine.statusText)
                .font(.headline)
                .animation(.easeInOut(duration: 0.2), value: engine.statusText)

            TimelineView(.animation(paused: engine.frame > 10 && !engine.isRolling)) { timeline in
                Canvas { context, size in
                    engine.step(to: timeline.date)

                    // Lane surface
                    let laneInset = size.width * 0.14
                    let laneRect = CGRect(x: laneInset, y: 10, width: size.width - laneInset * 2, height: size.height - 20)
                    context.fill(
                        Path(roundedRect: laneRect, cornerRadius: 12),
                        with: .linearGradient(
                            Gradient(colors: [Color.orange.opacity(0.22), Color.brown.opacity(0.28)]),
                            startPoint: CGPoint(x: size.width / 2, y: 0),
                            endPoint: CGPoint(x: size.width / 2, y: size.height)
                        )
                    )

                    // Aim chevrons
                    for i in -2...2 {
                        let cx = size.width * 0.5 + CGFloat(i) * 26
                        let cy = size.height * 0.62
                        var chev = Path()
                        chev.move(to: CGPoint(x: cx - 5, y: cy + 4))
                        chev.addLine(to: CGPoint(x: cx, y: cy - 3))
                        chev.addLine(to: CGPoint(x: cx + 5, y: cy + 4))
                        context.stroke(chev, with: .color(.brown.opacity(0.45)), lineWidth: 2)
                    }

                    // 10-Pin triangle rack
                    for idx in 0..<10 where engine.standingPins[idx] {
                        let pos = engine.pinLayout[idx]
                        let rect = CGRect(x: pos.x * size.width - 10, y: pos.y * size.height - 10, width: 20, height: 20)
                        context.fill(Path(ellipseIn: rect), with: .color(.white))
                        context.stroke(Path(ellipseIn: rect), with: .color(.red), lineWidth: 2.5)
                    }

                    // Ball
                    let bx = (engine.isRolling ? engine.ballX : engine.aimX) * size.width
                    let by = (engine.isRolling ? engine.ballY : 0.85) * size.height
                    let r = 18 * engine.ballScale
                    context.drawLayer { layer in
                        layer.translateBy(x: bx, y: by)
                        layer.rotate(by: .degrees(engine.ballRotation))
                        let rect = CGRect(x: -r, y: -r, width: r * 2, height: r * 2)
                        layer.fill(Path(ellipseIn: rect), with: .color(.blue))
                        layer.fill(Path(ellipseIn: CGRect(x: -4, y: -r * 0.45, width: 4, height: 4)), with: .color(.black.opacity(0.7)))
                        layer.fill(Path(ellipseIn: CGRect(x: 2, y: -r * 0.45, width: 4, height: 4)), with: .color(.black.opacity(0.7)))
                    }
                }
            }
            .background(Color(.secondarySystemBackground))
            .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
            .padding(.horizontal)

            Button(engine.frame > 10 ? "New Game" : (engine.isRolling ? "Rolling..." : "Bowl!")) {
                if engine.frame > 10 {
                    engine.reset()
                } else {
                    engine.roll()
                }
            }
            .buttonStyle(.borderedProminent)
            .disabled(engine.isRolling)
            .padding(.horizontal)
        }
        .padding(.vertical)
        .navigationTitle("Bowling")
        .navigationBarTitleDisplayMode(.inline)
    }
}
