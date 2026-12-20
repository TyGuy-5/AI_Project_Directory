import SwiftUI

// MARK: - Score Pill

struct ScorePill: View {
    let title: String
    let value: String

    var body: some View {
        VStack(spacing: 2) {
            Text(title)
                .font(.caption2.bold())
                .foregroundStyle(.secondary)
            Text(value)
                .font(.headline.bold().monospacedDigit())
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(Color(.secondarySystemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}

// MARK: - Hub Card

struct GameCardView: View {
    let game: MiniGame
    let statText: String

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Image(systemName: game.icon)
                    .font(.title2.weight(.bold))
                    .foregroundStyle(.white)
                    .frame(width: 44, height: 44)
                    .background(.white.opacity(0.22))
                    .clipShape(RoundedRectangle(cornerRadius: 12))

                Spacer()

                Text(game.category.rawValue)
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(.white.opacity(0.9))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(.black.opacity(0.18))
                    .clipShape(Capsule())
            }

            Spacer(minLength: 4)

            VStack(alignment: .leading, spacing: 3) {
                Text(game.rawValue)
                    .font(.headline.weight(.bold))
                    .foregroundStyle(.white)

                Text(game.subtitle)
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.85))
                    .lineLimit(1)
            }

            Text(statText)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(.white.opacity(0.2))
                .clipShape(Capsule())
        }
        .padding(14)
        .frame(maxWidth: .infinity, minHeight: 162, alignment: .leading)
        .background(
            LinearGradient(
                colors: game.gradient,
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .shadow(color: game.gradient.first?.opacity(0.25) ?? .clear, radius: 8, y: 4)
    }
}

// MARK: - Shared Card Model & Tile

struct PlayingCard: Identifiable, Equatable {
    enum Suit: String, CaseIterable {
        case spades = "♠"
        case hearts = "♥"
        case diamonds = "♦"
        case clubs = "♣"

        var isRed: Bool { self == .hearts || self == .diamonds }
    }

    let id = UUID()
    let suit: Suit
    let rank: Int // 2...14 (14 = Ace)
    var faceUp: Bool = true

    var rankLabel: String {
        switch rank {
        case 11: "J"
        case 12: "Q"
        case 13: "K"
        case 14: "A"
        default: "\(rank)"
        }
    }

    var blackjackValue: Int {
        switch rank {
        case 11...13: 10
        case 14: 11
        default: rank
        }
    }

    static func standardDeck() -> [PlayingCard] {
        var deck: [PlayingCard] = []
        for suit in Suit.allCases {
            for rank in 2...14 {
                deck.append(PlayingCard(suit: suit, rank: rank))
            }
        }
        return deck.shuffled()
    }
}

struct PlayingCardTile: View {
    let card: PlayingCard
    var isSelected: Bool = false

    var body: some View {
        ZStack {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(card.faceUp ? Color(.systemBackground) : Color.blue)
                .overlay(
                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                        .stroke(isSelected ? Color.yellow : Color.primary.opacity(0.2), lineWidth: isSelected ? 3 : 1)
                )

            if card.faceUp {
                VStack(spacing: 2) {
                    Text(card.rankLabel)
                        .font(.headline.bold())
                    Text(card.suit.rawValue)
                        .font(.title3)
                }
                .foregroundStyle(card.suit.isRed ? .red : .primary)
            } else {
                Image(systemName: "suit.spade.fill")
                    .foregroundStyle(.white.opacity(0.6))
            }
        }
        .frame(width: 56, height: 80)
        .shadow(color: .black.opacity(isSelected ? 0.22 : 0.08), radius: isSelected ? 6 : 3, y: isSelected ? 4 : 2)
        .offset(y: isSelected ? -8 : 0)
        .scaleEffect(isSelected ? 1.06 : 1.0)
        .animation(.spring(response: 0.25, dampingFraction: 0.72), value: isSelected)
        .animation(.easeInOut(duration: 0.22), value: card.faceUp)
    }
}

// MARK: - Shared Quiz Engine

struct QuizQuestion: Identifiable {
    let id = UUID()
    let prompt: String
    let options: [String]
    let answerIndex: Int
    let emoji: String?
}

struct MultipleChoiceQuizView: View {
    let title: String
    let storageKey: String
    let accent: Color
    let questions: [QuizQuestion]

    @State private var deck: [QuizQuestion] = []
    @State private var index = 0
    @State private var score = 0
    @State private var streak = 0
    @State private var selectedIndex: Int? = nil
    @State private var isFinished = false
    @State private var bestScore = 0

    var body: some View {
        VStack(spacing: 18) {
            HStack {
                ScorePill(title: "SCORE", value: "\(score)")
                ScorePill(title: "Q", value: "\(min(index + 1, deck.count))/\(deck.count)")
                Spacer()
                ScorePill(title: "BEST", value: "\(bestScore)")
            }
            .padding(.horizontal)

            Spacer()

            if isFinished {
                VStack(spacing: 12) {
                    Image(systemName: "trophy.fill")
                        .font(.system(size: 56))
                        .foregroundStyle(accent)
                    Text("Quiz Complete!")
                        .font(.title.bold())
                    Text("You scored \(score) / \(deck.count)")
                        .font(.headline)
                        .foregroundStyle(.secondary)
                }
            } else if index < deck.count {
                let q = deck[index]
                VStack(spacing: 14) {
                    if let emoji = q.emoji {
                        Text(emoji)
                            .font(.system(size: 72))
                    }
                    Text(q.prompt)
                        .font(.title3.bold())
                        .multilineTextAlignment(.center)
                        .padding(.horizontal)

                    VStack(spacing: 10) {
                        ForEach(0..<q.options.count, id: \.self) { idx in
                            let isSelected = selectedIndex == idx
                            let isCorrect = idx == q.answerIndex
                            Button {
                                pick(idx)
                            } label: {
                                HStack {
                                    Text(q.options[idx])
                                        .font(.headline)
                                    Spacer()
                                    if selectedIndex != nil && isCorrect {
                                        Image(systemName: "checkmark.circle.fill")
                                    } else if isSelected && !isCorrect {
                                        Image(systemName: "xmark.circle.fill")
                                    }
                                }
                                .padding()
                                .frame(maxWidth: .infinity)
                                .background(buttonBackground(idx: idx, correctIdx: q.answerIndex))
                                .foregroundStyle(selectedIndex != nil && (isCorrect || isSelected) ? .white : .primary)
                                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                            }
                            .buttonStyle(.plain)
                            .disabled(selectedIndex != nil)
                        }
                    }
                    .padding(.horizontal)
                }
            }

            Spacer()

            Button(isFinished ? "Play Again" : "Restart Quiz") {
                startQuiz()
            }
            .buttonStyle(.borderedProminent)
            .padding(.horizontal)
        }
        .padding(.vertical)
        .navigationTitle(title)
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            bestScore = ScoreStore.integer(forKey: storageKey)
            if deck.isEmpty { startQuiz() }
        }
    }

    private func buttonBackground(idx: Int, correctIdx: Int) -> Color {
        guard let sel = selectedIndex else { return Color(.secondarySystemBackground) }
        if idx == correctIdx { return .green }
        if idx == sel { return .red }
        return Color(.secondarySystemBackground)
    }

    private func startQuiz() {
        deck = Array(questions.shuffled().prefix(10))
        index = 0
        score = 0
        streak = 0
        selectedIndex = nil
        isFinished = false
    }

    private func pick(_ idx: Int) {
        selectedIndex = idx
        if idx == deck[index].answerIndex {
            score += 1
            streak += 1
        } else {
            streak = 0
        }
        Task {
            try? await Task.sleep(for: .milliseconds(650))
            selectedIndex = nil
            if index + 1 < deck.count {
                index += 1
            } else {
                isFinished = true
                bestScore = ScoreStore.recordHighScore(score, forKey: storageKey)
            }
        }
    }
}
