import SwiftUI

// MARK: - 45. Spades

struct SpadesView: View {
    @AppStorage("wins_spades") private var wins = 0
    @State private var playerHand: [PlayingCard] = []
    @State private var botHands: [[PlayingCard]] = [[], [], []]
    @State private var trick: [PlayingCard] = []
    @State private var yourTricks = 0
    @State private var oppTricks = 0
    @State private var statusText = "♠ Spades are trump! Tap a card."

    var body: some View {
        VStack(spacing: 14) {
            HStack {
                ScorePill(title: "YOUR TEAM", value: "\(yourTricks)")
                ScorePill(title: "OPPONENTS", value: "\(oppTricks)")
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

            Button("New Deal") {
                deal()
            }
            .buttonStyle(.borderedProminent)
            .padding(.horizontal)
        }
        .padding(.vertical)
        .navigationTitle("Spades")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            if playerHand.isEmpty { deal() }
        }
    }

    private func deal() {
        let deck = PlayingCard.standardDeck()
        playerHand = Array(deck[0..<13]).sorted { $0.suit.rawValue < $1.suit.rawValue || ($0.suit == $1.suit && $0.rank < $1.rank) }
        botHands = [Array(deck[13..<26]), Array(deck[26..<39]), Array(deck[39..<52])]
        trick = []
        yourTricks = 0
        oppTricks = 0
        statusText = "♠ Spades are trump! Tap a card."
    }

    private func playCard(_ card: PlayingCard) {
        guard let idx = playerHand.firstIndex(of: card) else { return }
        playerHand.remove(at: idx)
        var played = [card]
        for b in 0..<3 {
            if let follow = botHands[b].firstIndex(where: { $0.suit == card.suit }) {
                played.append(botHands[b].remove(at: follow))
            } else {
                played.append(botHands[b].removeFirst())
            }
        }
        trick = played

        let trumpExists = played.contains { $0.suit == .spades }
        let winningSuit: PlayingCard.Suit = trumpExists ? .spades : card.suit
        let winner = played.enumerated()
            .filter { $0.element.suit == winningSuit }
            .max { $0.element.rank < $1.element.rank }?.offset ?? 0

        if winner == 0 || winner == 2 {
            yourTricks += 1
            statusText = "Your team won the trick!"
        } else {
            oppTricks += 1
            statusText = "Opponents won the trick"
        }

        if playerHand.isEmpty {
            if yourTricks > oppTricks {
                wins += 1
                statusText = "Match Over — Your Team Wins \(yourTricks)–\(oppTricks)!"
            } else {
                statusText = "Match Over — Opponents Win \(oppTricks)–\(yourTricks)"
            }
        }
    }
}
