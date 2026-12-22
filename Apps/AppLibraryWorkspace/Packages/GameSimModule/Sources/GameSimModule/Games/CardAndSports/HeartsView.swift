import SwiftUI

// MARK: - 44. Hearts

struct HeartsView: View {
    @AppStorage("wins_hearts") private var wins = 0
    @State private var playerHand: [PlayingCard] = []
    @State private var botHands: [[PlayingCard]] = [[], [], []]
    @State private var trick: [PlayingCard] = []
    @State private var scores = [0, 0, 0, 0]
    @State private var statusText = "Tap a card to lead the trick"

    var body: some View {
        VStack(spacing: 14) {
            HStack {
                ScorePill(title: "YOU", value: "\(scores[0])")
                ScorePill(title: "BOTS", value: "\(scores[1])/\(scores[2])/\(scores[3])")
                Spacer()
                ScorePill(title: "WINS", value: "\(wins)")
            }
            .padding(.horizontal)

            Text(statusText)
                .font(.subheadline.bold())

            HStack(spacing: 8) {
                ForEach(trick) { card in
                    PlayingCardTile(card: card)
                        .transition(.scale.combined(with: .opacity))
                }
            }
            .animation(.spring(response: 0.32, dampingFraction: 0.75), value: trick)
            .frame(height: 90)

            Spacer()

            Text("Your Hand (Avoid ♥ = 1pt & Q♠ = 13pt)")
                .font(.caption)
                .foregroundStyle(.secondary)

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(playerHand) { card in
                        PlayingCardTile(card: card)
                            .onTapGesture {
                                playCard(card)
                            }
                    }
                }
                .padding(.horizontal)
            }

            Button("New Hand") {
                deal()
            }
            .buttonStyle(.borderedProminent)
            .padding(.horizontal)
        }
        .padding(.vertical)
        .navigationTitle("Hearts")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            if playerHand.isEmpty && scores == [0, 0, 0, 0] { deal() }
        }
    }

    private func deal() {
        let deck = PlayingCard.standardDeck()
        playerHand = Array(deck[0..<13]).sorted { $0.suit.rawValue < $1.suit.rawValue || ($0.suit == $1.suit && $0.rank < $1.rank) }
        botHands = [Array(deck[13..<26]), Array(deck[26..<39]), Array(deck[39..<52])]
        trick = []
        scores = [0, 0, 0, 0]
        statusText = "Tap a card to play a trick"
    }

    private func playCard(_ card: PlayingCard) {
        guard let idx = playerHand.firstIndex(of: card) else { return }
        playerHand.remove(at: idx)

        var played = [card]
        for b in 0..<3 {
            let leadSuit = card.suit
            if let followIdx = botHands[b].firstIndex(where: { $0.suit == leadSuit }) {
                played.append(botHands[b].remove(at: followIdx))
            } else {
                played.append(botHands[b].removeFirst())
            }
        }
        trick = played

        let leadSuit = card.suit
        let winner = played.enumerated()
            .filter { $0.element.suit == leadSuit }
            .max { $0.element.rank < $1.element.rank }?.offset ?? 0

        let penalty = played.reduce(0) { sum, c in
            if c.suit == .hearts { return sum + 1 }
            if c.suit == .spades && c.rank == 12 { return sum + 13 }
            return sum
        }
        scores[winner] += penalty
        statusText = winner == 0 ? "You took the trick (+\(penalty) pts)" : "Bot \(winner) took the trick (+\(penalty) pts)"

        if playerHand.isEmpty {
            if scores[0] == scores.min() {
                wins += 1
                statusText = "Hand Over — Lowest Score! You Win!"
            } else {
                statusText = "Hand Over — Your Score: \(scores[0])"
            }
        }
    }
}
