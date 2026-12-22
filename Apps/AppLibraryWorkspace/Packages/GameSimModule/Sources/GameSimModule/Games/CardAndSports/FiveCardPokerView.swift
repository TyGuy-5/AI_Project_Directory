import SwiftUI

// MARK: - 43. Five Card Poker (Video Poker)

struct FiveCardPokerView: View {
    @AppStorage("chips_poker") private var chips = 500
    @State private var deck: [PlayingCard] = []
    @State private var hand: [PlayingCard] = []
    @State private var held: Set<Int> = []
    @State private var canDraw = false
    @State private var resultText = "Tap Deal to play Jacks or Better!"

    var body: some View {
        VStack(spacing: 18) {
            HStack {
                ScorePill(title: "CHIPS", value: "$\(chips)")
                ScorePill(title: "BET", value: "$25")
                Spacer()
            }
            .padding(.horizontal)

            Text(resultText)
                .font(.headline)
                .multilineTextAlignment(.center)
                .padding(.horizontal)

            HStack(spacing: 8) {
                ForEach(0..<hand.count, id: \.self) { idx in
                    VStack(spacing: 4) {
                        PlayingCardTile(card: hand[idx], isSelected: held.contains(idx))
                        Text(held.contains(idx) ? "HOLD" : " ")
                            .font(.caption2.bold())
                            .foregroundStyle(.yellow)
                    }
                    .transition(.scale.combined(with: .opacity))
                    .onTapGesture {
                        guard canDraw else { return }
                        if held.contains(idx) { held.remove(idx) } else { held.insert(idx) }
                    }
                }
            }
            .animation(.spring(response: 0.32, dampingFraction: 0.75), value: hand)
            .frame(minHeight: 110)

            Spacer()

            Button(canDraw ? "Draw" : "Deal ($25)") {
                if canDraw { draw() } else { deal() }
            }
            .buttonStyle(.borderedProminent)
            .padding(.horizontal)
        }
        .padding(.vertical)
        .navigationTitle("Five Card Poker")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func deal() {
        if chips < 25 { chips = 500 }
        chips -= 25
        deck = PlayingCard.standardDeck()
        hand = Array(deck.prefix(5))
        deck.removeFirst(5)
        held = []
        canDraw = true
        resultText = "Tap cards to HOLD, then Draw"
    }

    private func draw() {
        for i in 0..<5 where !held.contains(i) {
            hand[i] = deck.removeFirst()
        }
        canDraw = false
        let (name, mult) = evaluateHand()
        let payout = 25 * mult
        chips += payout
        resultText = mult > 0 ? "\(name)! Won $\(payout)" : "No winning hand — Try again!"
    }

    private func evaluateHand() -> (String, Int) {
        let ranks = hand.map(\.rank).sorted()
        let suits = Set(hand.map(\.suit))
        let isFlush = suits.count == 1
        let isStraight = (0..<4).allSatisfy { ranks[$0 + 1] == ranks[$0] + 1 } || ranks == [2, 3, 4, 5, 14]
        var counts: [Int: Int] = [:]
        for r in ranks { counts[r, default: 0] += 1 }
        let freq = counts.values.sorted(by: >)

        if isFlush && isStraight && ranks.last == 14 { return ("Royal Flush", 250) }
        if isFlush && isStraight { return ("Straight Flush", 50) }
        if freq == [4, 1] { return ("Four of a Kind", 25) }
        if freq == [3, 2] { return ("Full House", 9) }
        if isFlush { return ("Flush", 6) }
        if isStraight { return ("Straight", 4) }
        if freq == [3, 1, 1] { return ("Three of a Kind", 3) }
        if freq == [2, 2, 1] { return ("Two Pair", 2) }
        if let pairRank = counts.first(where: { $0.value == 2 })?.key, pairRank >= 11 {
            return ("Jacks or Better", 1)
        }
        return ("High Card", 0)
    }
}
