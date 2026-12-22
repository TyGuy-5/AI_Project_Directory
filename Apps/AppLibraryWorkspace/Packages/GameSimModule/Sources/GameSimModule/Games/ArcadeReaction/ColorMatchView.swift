import SwiftUI

struct ColorMatchView: View {
    private struct NamedColor {
        let name: String
        let color: Color
    }

    private let palette: [NamedColor] = [
        NamedColor(name: "RED", color: .red),
        NamedColor(name: "BLUE", color: .blue),
        NamedColor(name: "GREEN", color: .green),
        NamedColor(name: "ORANGE", color: .orange),
        NamedColor(name: "PURPLE", color: .purple)
    ]

    private let duration = 25.0
    @AppStorage("best_colorMatch") private var bestScore = 0
    @State private var score = 0
    @State private var streak = 0
    @State private var startDate: Date? = nil
    @State private var isPlaying = false
    @State private var wordIndex = 0
    @State private var inkIndex = 1
    @State private var matchInk = true

    var body: some View {
        TimelineView(.periodic(from: startDate ?? .now, by: 0.25)) { timeline in
            let elapsed = isPlaying ? (startDate.map { timeline.date.timeIntervalSince($0) } ?? 0) : 0
            let timeRemaining = isPlaying ? max(0, Int(ceil(duration - elapsed))) : 25

            VStack(spacing: 18) {
                HStack {
                    ScorePill(title: "SCORE", value: "\(score)")
                    ScorePill(title: "STREAK", value: "\(streak)")
                    Spacer()
                    ScorePill(title: "TIME", value: "\(timeRemaining)s")
                    ScorePill(title: "BEST", value: "\(bestScore)")
                }
                .padding(.horizontal)

                Spacer()

                if isPlaying {
                    VStack(spacing: 12) {
                        Text(matchInk ? "TAP THE INK COLOR" : "TAP THE WORD MEANING")
                            .font(.caption.bold())
                            .foregroundStyle(.secondary)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 6)
                            .background(Color(.secondarySystemBackground))
                            .clipShape(Capsule())

                        Text(palette[wordIndex].name)
                            .font(.system(size: 52, weight: .black))
                            .foregroundStyle(palette[inkIndex].color)
                            .padding(.vertical, 16)
                    }

                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                        ForEach(0..<palette.count, id: \.self) { idx in
                            Button {
                                answer(idx)
                            } label: {
                                Text(palette[idx].name)
                                    .font(.headline.bold())
                                    .foregroundStyle(.white)
                                    .frame(maxWidth: .infinity, minHeight: 54)
                                    .background(palette[idx].color)
                                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal)
                } else {
                    VStack(spacing: 10) {
                        Image(systemName: "paintpalette.fill")
                            .font(.system(size: 48))
                            .foregroundStyle(.pink)
                        Text("Match the ink color or word meaning fast!")
                            .foregroundStyle(.secondary)
                            .multilineTextAlignment(.center)
                        if score > 0 {
                            Text("Final Score: \(score)")
                                .font(.title3.bold())
                        }
                    }
                    .padding()
                }

                Spacer()

                Button(isPlaying ? "Restart" : "Start Game") {
                    startGame()
                }
                .buttonStyle(.borderedProminent)
                .padding(.horizontal)
            }
            .onChange(of: timeline.date) { _, now in
                guard isPlaying, let start = startDate else { return }
                if now.timeIntervalSince(start) >= duration {
                    isPlaying = false
                    bestScore = ScoreStore.recordHighScore(score, forKey: "best_colorMatch")
                    FeedbackEngine.notify(.success)
                }
            }
        }
        .padding(.vertical)
        .navigationTitle("Color Match")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func startGame() {
        score = 0
        streak = 0
        startDate = Date()
        isPlaying = true
        nextPrompt()
    }

    private func nextPrompt() {
        wordIndex = Int.random(in: 0..<palette.count)
        inkIndex = Int.random(in: 0..<palette.count)
        matchInk = Bool.random()
    }

    private func answer(_ idx: Int) {
        let correct = matchInk ? inkIndex : wordIndex
        if idx == correct {
            streak += 1
            score += 1 + (streak / 4)
            FeedbackEngine.impact(.light)
        } else {
            streak = 0
            score = max(0, score - 1)
            FeedbackEngine.notify(.warning)
        }
        nextPrompt()
    }
}
