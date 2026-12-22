import SwiftUI

struct QuickMathView: View {
    private let duration = 30.0
    @AppStorage("best_quickMath") private var bestScore = 0
    @State private var score = 0
    @State private var streak = 0
    @State private var startDate: Date? = nil
    @State private var isPlaying = false
    @State private var prompt = ""
    @State private var choices: [Int] = []
    @State private var correctAnswer = 0

    var body: some View {
        TimelineView(.periodic(from: startDate ?? .now, by: 0.25)) { timeline in
            let elapsed = isPlaying ? (startDate.map { timeline.date.timeIntervalSince($0) } ?? 0) : 0
            let timeRemaining = isPlaying ? max(0, Int(ceil(duration - elapsed))) : 30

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
                    Text(prompt)
                        .font(.system(size: 48, weight: .black, design: .rounded))
                        .padding()

                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                        ForEach(choices, id: \.self) { choice in
                            Button {
                                submit(choice)
                            } label: {
                                Text("\(choice)")
                                    .font(.title.bold().monospacedDigit())
                                    .frame(maxWidth: .infinity, minHeight: 68)
                                    .background(Color.mint.opacity(0.2))
                                    .foregroundStyle(.primary)
                                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal)
                } else {
                    VStack(spacing: 10) {
                        Image(systemName: "123.rectangle.fill")
                            .font(.system(size: 48))
                            .foregroundStyle(.mint)
                        Text("Solve as many equations as you can in 30s.")
                            .foregroundStyle(.secondary)
                        if score > 0 {
                            Text("Final Score: \(score)")
                                .font(.title3.bold())
                        }
                    }
                    .padding()
                }

                Spacer()

                Button(isPlaying ? "Restart" : "Start Quiz") {
                    startGame()
                }
                .buttonStyle(.borderedProminent)
                .padding(.horizontal)
            }
            .onChange(of: timeline.date) { _, now in
                guard isPlaying, let start = startDate else { return }
                if now.timeIntervalSince(start) >= duration {
                    isPlaying = false
                    bestScore = ScoreStore.recordHighScore(score, forKey: "best_quickMath")
                    FeedbackEngine.notify(.success)
                }
            }
        }
        .padding(.vertical)
        .navigationTitle("Quick Math")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func startGame() {
        score = 0
        streak = 0
        startDate = Date()
        isPlaying = true
        generateQuestion()
    }

    private func generateQuestion() {
        let op = Int.random(in: 0...2)
        let a: Int
        let b: Int
        switch op {
        case 0:
            a = Int.random(in: 4...45)
            b = Int.random(in: 4...45)
            correctAnswer = a + b
            prompt = "\(a) + \(b)"
        case 1:
            a = Int.random(in: 12...60)
            b = Int.random(in: 2...min(a - 1, 35))
            correctAnswer = a - b
            prompt = "\(a) − \(b)"
        default:
            a = Int.random(in: 2...12)
            b = Int.random(in: 2...12)
            correctAnswer = a * b
            prompt = "\(a) × \(b)"
        }

        var set: Set<Int> = [correctAnswer]
        while set.count < 4 {
            let offset = Int.random(in: -10...10)
            let candidate = max(1, correctAnswer + offset)
            set.insert(candidate)
        }
        choices = Array(set).shuffled()
    }

    private func submit(_ value: Int) {
        if value == correctAnswer {
            streak += 1
            score += 1 + (streak / 5)
            FeedbackEngine.impact(.light)
        } else {
            streak = 0
            score = max(0, score - 1)
            FeedbackEngine.notify(.warning)
        }
        generateQuestion()
    }
}
