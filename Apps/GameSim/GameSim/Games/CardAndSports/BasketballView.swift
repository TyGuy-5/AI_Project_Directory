import Observation
import SwiftUI

@Observable
final class BasketballEngine {
    var score = 0
    var shotsLeft = 10
    var bestScore = ScoreStore.integer(forKey: "best_basketball")
    var isShooting = false
    var rimPulse = false
    var resultText = "Tap Shoot when aligned with the hoop!"

    @ObservationIgnored private(set) var aimX: CGFloat = 0.5
    @ObservationIgnored private(set) var ballX: CGFloat = 0.5
    @ObservationIgnored private(set) var ballY: CGFloat = 0.78
    @ObservationIgnored private(set) var ballScale: CGFloat = 1.0
    @ObservationIgnored private(set) var ballSpin: Double = 0

    @ObservationIgnored private let clock = FrameDeltaClock()
    @ObservationIgnored private var shotProgress: Double = 0
    @ObservationIgnored private var shotStartX: CGFloat = 0.5
    @ObservationIgnored private var shotTargetX: CGFloat = 0.5
    @ObservationIgnored private var shotIsSwish = false
    @ObservationIgnored private var shotIsBucket = false
    @ObservationIgnored private var cooldownRemaining: TimeInterval = 0
    @ObservationIgnored private var inCooldown = false

    func step(to date: Date) {
        let dt = clock.step(to: date)
        guard dt > 0 else { return }

        if inCooldown {
            cooldownRemaining -= dt
            if cooldownRemaining <= 0 {
                inCooldown = false
                rimPulse = false
                isShooting = false
                ballScale = 1.0
                ballSpin = 0
            }
            return
        }

        if isShooting {
            shotProgress = min(1.0, shotProgress + dt / 0.36)
            let p = shotProgress
            let arc = sin(p * .pi) * 0.14
            ballX = shotStartX + (shotTargetX - shotStartX) * CGFloat(p)
            ballY = 0.78 - CGFloat(p) * 0.56 - CGFloat(arc)
            ballScale = 1.0 - CGFloat(p) * 0.35
            ballSpin += dt * 900

            if shotProgress >= 1.0 {
                if shotIsSwish {
                    score += 3
                    resultText = "SWISH! +3 pts"
                    rimPulse = true
                    FeedbackEngine.notify(.success)
                } else if shotIsBucket {
                    score += 2
                    resultText = "Bucket! +2 pts"
                    rimPulse = true
                    FeedbackEngine.impact(.medium)
                } else {
                    resultText = "Clank! Missed"
                    FeedbackEngine.impact(.rigid)
                }

                if shotsLeft == 0 {
                    bestScore = ScoreStore.recordHighScore(score, forKey: "best_basketball")
                }

                inCooldown = true
                cooldownRemaining = 0.32
            }
        } else {
            aimX = 0.5 + 0.4 * sin(clock.elapsed * 3.2)
        }
    }

    func shoot() {
        guard !isShooting, shotsLeft > 0 else { return }
        shotsLeft -= 1
        shotStartX = aimX
        let offset = abs(shotStartX - 0.5)
        shotIsSwish = offset < 0.06
        shotIsBucket = offset < 0.14
        shotTargetX = shotIsBucket ? 0.5 : (shotStartX < 0.5 ? 0.34 : 0.66)

        ballX = shotStartX
        ballY = 0.78
        ballScale = 1.0
        ballSpin = 0
        shotProgress = 0
        inCooldown = false
        isShooting = true
    }

    func reset() {
        score = 0
        shotsLeft = 10
        isShooting = false
        inCooldown = false
        rimPulse = false
        ballScale = 1.0
        ballSpin = 0
        clock.reset()
        resultText = "Tap Shoot when aligned with the hoop!"
    }
}

struct BasketballView: View {
    @State private var engine = BasketballEngine()

    var body: some View {
        VStack(spacing: 16) {
            HStack {
                ScorePill(title: "SCORE", value: "\(engine.score)")
                ScorePill(title: "SHOTS", value: "\(engine.shotsLeft)")
                Spacer()
                ScorePill(title: "BEST", value: "\(engine.bestScore)")
            }
            .padding(.horizontal)

            Text(engine.resultText)
                .font(.headline)
                .animation(.easeInOut(duration: 0.2), value: engine.resultText)

            TimelineView(.animation) { timeline in
                Canvas { context, size in
                    engine.step(to: timeline.date)

                    // Backboard
                    let boardRect = CGRect(x: size.width * 0.5 - 55, y: 35, width: 110, height: 70)
                    context.stroke(Path(roundedRect: boardRect, cornerRadius: 6), with: .color(.primary), lineWidth: 3)

                    // Rim
                    let rimScale: CGFloat = engine.rimPulse ? 1.15 : 1.0
                    let rimW: CGFloat = 64 * rimScale
                    let rimRect = CGRect(x: size.width * 0.5 - rimW / 2, y: 90, width: rimW, height: 10)
                    context.fill(Path(roundedRect: rimRect, cornerRadius: 5), with: .color(engine.rimPulse ? .green : .orange))

                    // Ball
                    let bx = (engine.isShooting ? engine.ballX : engine.aimX) * size.width
                    let by = (engine.isShooting ? engine.ballY : 0.78) * size.height
                    let radius = 21 * engine.ballScale
                    let ballRect = CGRect(x: bx - radius, y: by - radius, width: radius * 2, height: radius * 2)
                    context.fill(Path(ellipseIn: ballRect), with: .color(.orange))
                    context.stroke(Path(ellipseIn: ballRect), with: .color(.brown), lineWidth: 2)

                    // Rotating seam line
                    let rad = engine.ballSpin * .pi / 180
                    var seam = Path()
                    seam.move(to: CGPoint(x: bx + cos(rad) * radius, y: by + sin(rad) * radius))
                    seam.addLine(to: CGPoint(x: bx - cos(rad) * radius, y: by - sin(rad) * radius))
                    context.stroke(seam, with: .color(.black.opacity(0.45)), lineWidth: 1.5)
                }
            }
            .background(Color.orange.opacity(0.12))
            .clipShape(RoundedRectangle(cornerRadius: 22))
            .padding(.horizontal)

            Button(engine.shotsLeft == 0 ? "Play Again" : (engine.isShooting ? "Shooting..." : "Shoot!")) {
                if engine.shotsLeft == 0 {
                    engine.reset()
                } else {
                    engine.shoot()
                }
            }
            .buttonStyle(.borderedProminent)
            .disabled(engine.isShooting)
            .padding(.horizontal)
        }
        .padding(.vertical)
        .navigationTitle("Basketball")
        .navigationBarTitleDisplayMode(.inline)
    }
}
