import SwiftUI

// MARK: - 17. Target Practice

struct TargetPracticeView: View {
    @AppStorage("best_targetPractice") private var bestScore = 0
    @State private var target = CGPoint(x: 0.5, y: 0.5)
    @State private var shotsLeft = 12
    @State private var score = 0
    @State private var lastHit = ""
    @State private var isPlaying = false

    var body: some View {
        VStack(spacing: 14) {
            HStack {
                ScorePill(title: "SCORE", value: "\(score)")
                ScorePill(title: "SHOTS", value: "\(shotsLeft)")
                Spacer()
                ScorePill(title: "BEST", value: "\(bestScore)")
            }
            .padding(.horizontal)

            GeometryReader { geo in
                ZStack {
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .fill(Color(.secondarySystemBackground))

                    if isPlaying {
                        ZStack {
                            Circle().fill(.red).frame(width: 84, height: 84)
                            Circle().fill(.white).frame(width: 56, height: 56)
                            Circle().fill(.red).frame(width: 28, height: 28)
                        }
                        .position(x: target.x * geo.size.width, y: target.y * geo.size.height)
                        .onTapGesture { loc in
                            let tx = target.x * geo.size.width
                            let ty = target.y * geo.size.height
                            let dist = hypot(loc.x - tx, loc.y - ty)
                            let pts = dist < 14 ? 50 : (dist < 28 ? 25 : 10)
                            score += pts
                            lastHit = "+\(pts)!"
                            advanceShot()
                        }
                    } else {
                        VStack(spacing: 10) {
                            Image(systemName: "target")
                                .font(.system(size: 48))
                                .foregroundStyle(.red)
                            Text(shotsLeft == 0 ? "Round Complete! Score: \(score)" : "Hit the bullseye for 50 pts!")
                                .font(.headline)
                        }
                    }
                }
                .contentShape(Rectangle())
                .onTapGesture {
                    if isPlaying {
                        lastHit = "Miss"
                        advanceShot()
                    }
                }
            }
            .padding(.horizontal)

            if !lastHit.isEmpty {
                Text(lastHit)
                    .font(.subheadline.bold())
                    .foregroundStyle(.secondary)
            }

            Button(isPlaying ? "Restart" : "Start") {
                shotsLeft = 12
                score = 0
                lastHit = ""
                isPlaying = true
                moveTarget()
            }
            .buttonStyle(.borderedProminent)
            .padding(.horizontal)
        }
        .padding(.vertical)
        .navigationTitle("Target Practice")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func advanceShot() {
        shotsLeft -= 1
        if shotsLeft <= 0 {
            isPlaying = false
            if score > bestScore { bestScore = score }
        } else {
            moveTarget()
        }
    }

    private func moveTarget() {
        target = CGPoint(x: CGFloat.random(in: 0.16...0.84), y: CGFloat.random(in: 0.16...0.84))
    }
}
