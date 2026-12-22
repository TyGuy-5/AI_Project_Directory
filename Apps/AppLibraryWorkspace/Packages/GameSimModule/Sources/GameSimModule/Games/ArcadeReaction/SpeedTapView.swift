import SwiftUI

struct SpeedTapView: View {
    @AppStorage("best_speedTap") private var bestScore = 0
    @State private var taps = 0
    @State private var startDate: Date? = nil
    @State private var isPlaying = false
    @State private var isFinished = false
    @State private var pulse = false

    private let duration = 10.0

    var body: some View {
        TimelineView(.animation(paused: !isPlaying)) { timeline in
            let elapsed = isPlaying ? (startDate.map { timeline.date.timeIntervalSince($0) } ?? 0) : (isFinished ? duration : 0)
            let timeRemaining = max(0, duration - elapsed)
            let cps = elapsed > 0.2 ? Double(taps) / min(duration, elapsed) : 0

            VStack(spacing: 18) {
                HStack {
                    ScorePill(title: "TAPS", value: "\(taps)")
                    ScorePill(title: "CPS", value: String(format: "%.1f", cps))
                    Spacer()
                    ScorePill(title: "TIME", value: String(format: "%.1fs", timeRemaining))
                    ScorePill(title: "BEST", value: "\(bestScore)")
                }
                .padding(.horizontal)

                Spacer()

                Button {
                    if !isPlaying && !isFinished {
                        startGame()
                    }
                    if isPlaying {
                        taps += 1
                        pulse.toggle()
                        FeedbackEngine.impact(.light)
                    }
                } label: {
                    ZStack {
                        Circle()
                            .fill(
                                LinearGradient(
                                    colors: [.yellow, .orange],
                                    startPoint: .topLeading,
                                    endPoint: .bottomTrailing
                                )
                            )
                            .frame(width: 220, height: 220)
                            .scaleEffect(pulse ? 0.94 : 1.0)
                            .shadow(color: .orange.opacity(0.4), radius: 14, y: 6)

                        VStack(spacing: 6) {
                            Image(systemName: "bolt.fill")
                                .font(.system(size: 46, weight: .bold))
                            Text(isPlaying ? "TAP!" : (isFinished ? "DONE!" : "TAP TO START"))
                                .font(.title2.bold())
                        }
                        .foregroundStyle(.white)
                    }
                }
                .buttonStyle(.plain)
                .disabled(isFinished)

                Spacer()

                Button("Reset") {
                    resetGame()
                }
                .buttonStyle(.borderedProminent)
                .padding(.horizontal)
            }
            .onChange(of: timeline.date) { _, now in
                guard isPlaying, let start = startDate else { return }
                if now.timeIntervalSince(start) >= duration {
                    isPlaying = false
                    isFinished = true
                    bestScore = ScoreStore.recordHighScore(taps, forKey: "best_speedTap")
                    FeedbackEngine.notify(.success)
                }
            }
        }
        .padding(.vertical)
        .navigationTitle("Speed Tap")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func startGame() {
        taps = 0
        startDate = Date()
        isPlaying = true
        isFinished = false
    }

    private func resetGame() {
        taps = 0
        startDate = nil
        isPlaying = false
        isFinished = false
    }
}
