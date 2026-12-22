import SwiftUI

struct ShapeShiftView: View {
    private struct ShapeItem: Equatable {
        let symbol: String
        let color: Color
        let id: Int
    }

    private let symbols = ["circle.fill", "square.fill", "triangle.fill", "diamond.fill", "star.fill", "hexagon.fill"]
    private let palette: [Color] = [.red, .blue, .green, .orange, .purple]
    private let duration = 25.0

    @AppStorage("best_shapeShift") private var bestScore = 0
    @State private var score = 0
    @State private var startDate: Date? = nil
    @State private var isPlaying = false
    @State private var target = ShapeItem(symbol: "star.fill", color: .purple, id: 0)
    @State private var options: [ShapeItem] = []

    var body: some View {
        TimelineView(.periodic(from: startDate ?? .now, by: 0.25)) { timeline in
            let elapsed = isPlaying ? (startDate.map { timeline.date.timeIntervalSince($0) } ?? 0) : 0
            let timeRemaining = isPlaying ? max(0, Int(ceil(duration - elapsed))) : 25

            VStack(spacing: 16) {
                HStack {
                    ScorePill(title: "SCORE", value: "\(score)")
                    Spacer()
                    ScorePill(title: "TIME", value: "\(timeRemaining)s")
                    ScorePill(title: "BEST", value: "\(bestScore)")
                }
                .padding(.horizontal)

                if isPlaying {
                    VStack(spacing: 8) {
                        Text("FIND THIS SHAPE & COLOR")
                            .font(.caption.bold())
                            .foregroundStyle(.secondary)
                        Image(systemName: target.symbol)
                            .font(.system(size: 56))
                            .foregroundStyle(target.color)
                            .padding()
                            .background(Color(.secondarySystemBackground))
                            .clipShape(RoundedRectangle(cornerRadius: 18))
                    }

                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 3), spacing: 12) {
                        ForEach(options, id: \.id) { item in
                            Button {
                                pick(item)
                            } label: {
                                Image(systemName: item.symbol)
                                    .font(.system(size: 36))
                                    .foregroundStyle(item.color)
                                    .frame(maxWidth: .infinity, minHeight: 78)
                                    .background(Color(.secondarySystemBackground))
                                    .clipShape(RoundedRectangle(cornerRadius: 16))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                    .padding(.horizontal)
                } else {
                    Spacer()
                    VStack(spacing: 10) {
                        Image(systemName: "star.fill")
                            .font(.system(size: 48))
                            .foregroundStyle(.purple)
                        Text("Match both the exact shape and color!")
                            .foregroundStyle(.secondary)
                        if score > 0 {
                            Text("Final Score: \(score)")
                                .font(.title3.bold())
                        }
                    }
                    Spacer()
                }

                Spacer()

                Button(isPlaying ? "Restart" : "Start") {
                    startGame()
                }
                .buttonStyle(.borderedProminent)
                .padding(.horizontal)
            }
            .onChange(of: timeline.date) { _, now in
                guard isPlaying, let start = startDate else { return }
                if now.timeIntervalSince(start) >= duration {
                    isPlaying = false
                    bestScore = ScoreStore.recordHighScore(score, forKey: "best_shapeShift")
                    FeedbackEngine.notify(.success)
                }
            }
        }
        .padding(.vertical)
        .navigationTitle("Shape Shift")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func startGame() {
        score = 0
        startDate = Date()
        isPlaying = true
        nextBoard()
    }

    private func nextBoard() {
        let targetSymbol = symbols.randomElement()!
        let targetColor = palette.randomElement()!
        target = ShapeItem(symbol: targetSymbol, color: targetColor, id: 999)

        var items: [ShapeItem] = [ShapeItem(symbol: targetSymbol, color: targetColor, id: 0)]
        var nextID = 1
        while items.count < 9 {
            let s = symbols.randomElement()!
            let c = palette.randomElement()!
            if s == targetSymbol && c == targetColor { continue }
            items.append(ShapeItem(symbol: s, color: c, id: nextID))
            nextID += 1
        }
        options = items.shuffled()
    }

    private func pick(_ item: ShapeItem) {
        if item.symbol == target.symbol && item.color == target.color {
            score += 1
            FeedbackEngine.impact(.light)
        } else {
            score = max(0, score - 1)
            FeedbackEngine.notify(.warning)
        }
        nextBoard()
    }
}
