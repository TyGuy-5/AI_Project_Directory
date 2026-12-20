import SwiftUI

// MARK: - 41. Blackjack

struct BlackjackView: View {
    @AppStorage("chips_blackjack") private var chips = 500
    @State private var deck: [PlayingCard] = []
    @State private var playerHand: [PlayingCard] = []
    @State private var dealerHand: [PlayingCard] = []
    @State private var inRound = false
    @State private var bet = 50
    @State private var statusText = "Place a bet & Deal!"

    var body: some View {
        VStack(spacing: 16) {
            HStack {
                ScorePill(title: "CHIPS", value: "$\(chips)")
                ScorePill(title: "BET", value: "$\(bet)")
                Spacer()
                ScorePill(title: "YOU", value: "\(handTotal(playerHand))")
            }
            .padding(.horizontal)

            VStack(spacing: 8) {
                Text("Dealer (\(inRound ? "?" : "\(handTotal(dealerHand))"))")
                    .font(.subheadline.bold())
                    .foregroundStyle(.secondary)
                HStack(spacing: 8) {
                    ForEach(dealerHand) { card in
                        PlayingCardTile(card: card)
                            .transition(.asymmetric(insertion: .move(edge: .top).combined(with: .opacity), removal: .opacity))
                    }
                }
                .animation(.spring(response: 0.35, dampingFraction: 0.78), value: dealerHand.count)
                .frame(minHeight: 84)
            }

            Text(statusText)
                .font(.headline)

            VStack(spacing: 8) {
                Text("Your Hand (\(handTotal(playerHand)))")
                    .font(.subheadline.bold())
                    .foregroundStyle(.secondary)
                HStack(spacing: 8) {
                    ForEach(playerHand) { card in
                        PlayingCardTile(card: card)
                            .transition(.asymmetric(insertion: .move(edge: .bottom).combined(with: .opacity), removal: .opacity))
                    }
                }
                .animation(.spring(response: 0.35, dampingFraction: 0.78), value: playerHand.count)
                .frame(minHeight: 84)
            }

            Spacer()

            if inRound {
                HStack(spacing: 12) {
                    Button("Hit") { hit() }
                        .buttonStyle(.borderedProminent)
                        .frame(maxWidth: .infinity)
                    Button("Stand") { stand() }
                        .buttonStyle(.bordered)
                        .frame(maxWidth: .infinity)
                }
                .padding(.horizontal)
            } else {
                VStack(spacing: 10) {
                    HStack(spacing: 10) {
                        ForEach([25, 50, 100], id: \.self) { amt in
                            Button("$\(amt)") { bet = amt }
                                .buttonStyle(.bordered)
                                .tint(bet == amt ? .green : .secondary)
                        }
                        if chips < 25 {
                            Button("Refill $500") { chips = 500 }
                                .buttonStyle(.bordered)
                        }
                    }
                    Button("Deal") { deal() }
                        .buttonStyle(.borderedProminent)
                        .frame(maxWidth: .infinity)
                        .padding(.horizontal)
                        .disabled(chips < bet)
                }
            }
        }
        .padding(.vertical)
        .navigationTitle("Blackjack")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func handTotal(_ hand: [PlayingCard]) -> Int {
        var total = hand.filter(\.faceUp).reduce(0) { $0 + $1.blackjackValue }
        var aces = hand.filter { $0.faceUp && $0.rank == 14 }.count
        while total > 21 && aces > 0 {
            total -= 10
            aces -= 1
        }
        return total
    }

    private func deal() {
        chips -= bet
        deck = PlayingCard.standardDeck()
        playerHand = [deck.removeFirst(), deck.removeFirst()]
        var d2 = deck.removeFirst()
        d2.faceUp = false
        dealerHand = [deck.removeFirst(), d2]
        inRound = true
        statusText = "Hit or Stand?"

        if handTotal(playerHand) == 21 {
            stand()
        }
    }

    private func hit() {
        playerHand.append(deck.removeFirst())
        if handTotal(playerHand) > 21 {
            revealDealer()
            inRound = false
            statusText = "Bust! Dealer wins."
        }
    }

    private func stand() {
        revealDealer()
        while handTotal(dealerHand) < 17 {
            dealerHand.append(deck.removeFirst())
        }
        inRound = false
        let p = handTotal(playerHand)
        let d = handTotal(dealerHand)
        if d > 21 || p > d {
            chips += bet * 2
            statusText = "You Win +$\(bet)!"
        } else if p == d {
            chips += bet
            statusText = "Push — Bet Returned"
        } else {
            statusText = "Dealer Wins"
        }
    }

    private func revealDealer() {
        for i in dealerHand.indices { dealerHand[i].faceUp = true }
    }
}
