import SwiftUI

// MARK: - Shared Card Model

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

private struct PlayingCardTile: View {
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
        .shadow(color: .black.opacity(0.08), radius: 3, y: 2)
    }
}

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
                    }
                }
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
                    }
                }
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

// MARK: - 42. Solitaire (Klondike)

struct SolitaireView: View {
    @AppStorage("wins_solitaire") private var wins = 0
    @State private var stock: [PlayingCard] = []
    @State private var waste: [PlayingCard] = []
    @State private var foundations: [[PlayingCard]] = Array(repeating: [], count: 4)
    @State private var tableau: [[PlayingCard]] = Array(repeating: [], count: 7)
    @State private var selectedSource: Int? = nil // -1 = waste, 0...6 = tableau col
    @State private var moves = 0

    private var isWon: Bool {
        foundations.allSatisfy { $0.count == 13 }
    }

    var body: some View {
        VStack(spacing: 12) {
            HStack {
                ScorePill(title: "MOVES", value: "\(moves)")
                ScorePill(title: "FOUND", value: "\(foundations.reduce(0) { $0 + $1.count })/52")
                Spacer()
                ScorePill(title: "WINS", value: "\(wins)")
            }
            .padding(.horizontal)

            // Top row: Stock, Waste, Foundations
            HStack(spacing: 6) {
                Button { drawStock() } label: {
                    ZStack {
                        RoundedRectangle(cornerRadius: 8)
                            .fill(stock.isEmpty ? Color(.secondarySystemBackground) : Color.blue)
                            .frame(width: 46, height: 64)
                        Image(systemName: stock.isEmpty ? "arrow.clockwise" : "suit.spade.fill")
                            .foregroundStyle(stock.isEmpty ? Color.primary : Color.white)
                    }
                }

                if let topWaste = waste.last {
                    miniCard(topWaste, selected: selectedSource == -1)
                        .onTapGesture { tapWaste() }
                } else {
                    emptySlot()
                }

                Spacer()

                ForEach(0..<4, id: \.self) { f in
                    if let top = foundations[f].last {
                        miniCard(top, selected: false)
                            .onTapGesture { moveSelectedToFoundation(f) }
                    } else {
                        emptySlot(label: PlayingCard.Suit.allCases[f].rawValue)
                            .onTapGesture { moveSelectedToFoundation(f) }
                    }
                }
            }
            .padding(.horizontal, 10)

            // Tableau
            HStack(alignment: .top, spacing: 4) {
                ForEach(0..<7, id: \.self) { col in
                    VStack(spacing: -44) {
                        if tableau[col].isEmpty {
                            emptySlot()
                                .onTapGesture { tapTableau(col: col) }
                        } else {
                            ForEach(Array(tableau[col].enumerated()), id: \.element.id) { idx, card in
                                let isLast = idx == tableau[col].count - 1
                                miniCard(card, selected: selectedSource == col && isLast)
                            }
                            .onTapGesture { tapTableau(col: col) }
                        }
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .padding(.horizontal, 8)

            Spacer()

            if isWon {
                Text("Solitaire Complete!")
                    .font(.headline)
                    .foregroundStyle(.green)
            }

            Button("New Deal") {
                deal()
            }
            .buttonStyle(.borderedProminent)
            .padding(.horizontal)
        }
        .padding(.vertical, 8)
        .navigationTitle("Solitaire")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            if tableau.allSatisfy(\.isEmpty) && stock.isEmpty && waste.isEmpty {
                deal()
            }
        }
    }

    @ViewBuilder
    private func miniCard(_ card: PlayingCard, selected: Bool) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: 7)
                .fill(card.faceUp ? Color(.systemBackground) : Color.blue)
                .overlay(
                    RoundedRectangle(cornerRadius: 7)
                        .stroke(selected ? Color.yellow : Color.primary.opacity(0.25), lineWidth: selected ? 2.5 : 1)
                )
            if card.faceUp {
                VStack(spacing: 1) {
                    Text(card.rankLabel).font(.caption.bold())
                    Text(card.suit.rawValue).font(.caption2)
                }
                .foregroundStyle(card.suit.isRed ? .red : .primary)
            }
        }
        .frame(width: 46, height: 64)
    }

    @ViewBuilder
    private func emptySlot(label: String = "") -> some View {
        RoundedRectangle(cornerRadius: 7)
            .stroke(Color.secondary.opacity(0.35), style: StrokeStyle(lineWidth: 1.5, dash: [4]))
            .frame(width: 46, height: 64)
            .overlay(Text(label).font(.caption).foregroundStyle(.secondary))
    }

    private func deal() {
        var deck = PlayingCard.standardDeck()
        var cols: [[PlayingCard]] = Array(repeating: [], count: 7)
        for c in 0..<7 {
            for r in 0...c {
                var card = deck.removeFirst()
                card.faceUp = (r == c)
                cols[c].append(card)
            }
        }
        tableau = cols
        stock = deck.map { var c = $0; c.faceUp = false; return c }
        waste = []
        foundations = Array(repeating: [], count: 4)
        selectedSource = nil
        moves = 0
    }

    private func drawStock() {
        selectedSource = nil
        if stock.isEmpty {
            stock = waste.reversed().map { var c = $0; c.faceUp = false; return c }
            waste = []
        } else {
            var card = stock.removeLast()
            card.faceUp = true
            waste.append(card)
        }
        moves += 1
    }

    private func tapWaste() {
        selectedSource = (selectedSource == -1) ? nil : -1
    }

    private func tapTableau(col: Int) {
        guard let src = selectedSource else {
            if !tableau[col].isEmpty { selectedSource = col }
            return
        }
        if src == col {
            selectedSource = nil
            return
        }
        let movingCard: PlayingCard? = src == -1 ? waste.last : tableau[src].last
        guard let card = movingCard else { selectedSource = nil; return }

        let canPlace: Bool
        if let destTop = tableau[col].last {
            let destVal = destTop.rank == 14 ? 1 : destTop.rank
            let cardVal = card.rank == 14 ? 1 : card.rank
            canPlace = destTop.suit.isRed != card.suit.isRed && destVal == cardVal + 1
        } else {
            canPlace = card.rank == 13
        }

        if canPlace {
            if src == -1 {
                waste.removeLast()
            } else {
                tableau[src].removeLast()
                if !tableau[src].isEmpty {
                    tableau[src][tableau[src].count - 1].faceUp = true
                }
            }
            tableau[col].append(card)
            moves += 1
        }
        selectedSource = nil
    }

    private func moveSelectedToFoundation(_ f: Int) {
        guard let src = selectedSource else { return }
        let movingCard: PlayingCard? = src == -1 ? waste.last : tableau[src].last
        guard let card = movingCard else { selectedSource = nil; return }

        let targetSuit = PlayingCard.Suit.allCases[f]
        let cardVal = card.rank == 14 ? 1 : card.rank
        let nextVal = (foundations[f].last.map { $0.rank == 14 ? 1 : $0.rank } ?? 0) + 1

        if card.suit == targetSuit && cardVal == nextVal {
            if src == -1 {
                waste.removeLast()
            } else {
                tableau[src].removeLast()
                if !tableau[src].isEmpty {
                    tableau[src][tableau[src].count - 1].faceUp = true
                }
            }
            foundations[f].append(card)
            moves += 1
            if isWon { wins += 1 }
        }
        selectedSource = nil
    }
}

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
                    .onTapGesture {
                        guard canDraw else { return }
                        if held.contains(idx) { held.remove(idx) } else { held.insert(idx) }
                    }
                }
            }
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
                }
            }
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
                }
            }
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

// MARK: - 46. Basketball

struct BasketballView: View {
    @AppStorage("best_basketball") private var bestScore = 0
    @State private var score = 0
    @State private var shotsLeft = 10
    @State private var aimX: CGFloat = 0.5
    @State private var resultText = "Tap Shoot when aligned with the hoop!"
    @State private var roundID = UUID()

    var body: some View {
        VStack(spacing: 16) {
            HStack {
                ScorePill(title: "SCORE", value: "\(score)")
                ScorePill(title: "SHOTS", value: "\(shotsLeft)")
                Spacer()
                ScorePill(title: "BEST", value: "\(bestScore)")
            }
            .padding(.horizontal)

            Text(resultText)
                .font(.headline)

            GeometryReader { geo in
                ZStack {
                    RoundedRectangle(cornerRadius: 22)
                        .fill(Color.orange.opacity(0.12))

                    // Backboard & rim
                    RoundedRectangle(cornerRadius: 6)
                        .stroke(.primary, lineWidth: 3)
                        .frame(width: 110, height: 70)
                        .position(x: geo.size.width * 0.5, y: 70)

                    Capsule()
                        .fill(.orange)
                        .frame(width: 64, height: 10)
                        .position(x: geo.size.width * 0.5, y: 95)

                    // Moving aim marker
                    Image(systemName: "basketball.fill")
                        .font(.system(size: 42))
                        .foregroundStyle(.orange)
                        .position(x: aimX * geo.size.width, y: geo.size.height * 0.78)
                }
            }
            .padding(.horizontal)

            Button(shotsLeft == 0 ? "Play Again" : "Shoot!") {
                if shotsLeft == 0 {
                    score = 0
                    shotsLeft = 10
                    resultText = "Tap Shoot when aligned with the hoop!"
                } else {
                    shoot()
                }
            }
            .buttonStyle(.borderedProminent)
            .padding(.horizontal)
        }
        .padding(.vertical)
        .navigationTitle("Basketball")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { startAim() }
        .onDisappear { roundID = UUID() }
    }

    private func startAim() {
        roundID = UUID()
        let current = roundID
        Task {
            var t: Double = 0
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(25))
                guard current == roundID else { return }
                t += 0.08
                aimX = 0.5 + 0.4 * sin(t)
            }
        }
    }

    private func shoot() {
        shotsLeft -= 1
        let offset = abs(aimX - 0.5)
        if offset < 0.06 {
            score += 3
            resultText = "SWISH! +3 pts"
        } else if offset < 0.14 {
            score += 2
            resultText = "Bucket! +2 pts"
        } else {
            resultText = "Clank! Missed"
        }
        if shotsLeft == 0 && score > bestScore {
            bestScore = score
        }
    }
}

// MARK: - 47. Penalty Kicks (Soccer)

struct PenaltyKicksView: View {
    @AppStorage("wins_soccer") private var wins = 0
    @State private var goals = 0
    @State private var kicks = 0
    @State private var keeperZone = 1 // 0 left, 1 center, 2 right
    @State private var statusText = "Pick a corner to shoot!"

    var body: some View {
        VStack(spacing: 18) {
            HStack {
                ScorePill(title: "GOALS", value: "\(goals)")
                ScorePill(title: "KICKS", value: "\(kicks)/5")
                Spacer()
                ScorePill(title: "WINS", value: "\(wins)")
            }
            .padding(.horizontal)

            Text(statusText)
                .font(.headline)

            // Goal frame
            ZStack {
                RoundedRectangle(cornerRadius: 12)
                    .fill(Color.green.opacity(0.18))
                    .overlay(
                        RoundedRectangle(cornerRadius: 12)
                            .stroke(.white, lineWidth: 5)
                    )
                    .frame(height: 180)

                HStack(spacing: 0) {
                    ForEach(0..<3, id: \.self) { zone in
                        ZStack {
                            Color.clear
                            if keeperZone == zone {
                                Image(systemName: "figure.stand")
                                    .font(.system(size: 52))
                                    .foregroundStyle(.red)
                            }
                        }
                        .frame(maxWidth: .infinity)
                    }
                }
            }
            .padding(.horizontal)

            HStack(spacing: 12) {
                ForEach(["Left", "Center", "Right"].indices, id: \.self) { idx in
                    let titles = ["Left", "Center", "Right"]
                    Button("Shoot \(titles[idx])") {
                        kick(zone: idx)
                    }
                    .buttonStyle(.borderedProminent)
                    .frame(maxWidth: .infinity)
                    .disabled(kicks >= 5)
                }
            }
            .padding(.horizontal)

            Spacer()

            Button("New Shootout") {
                goals = 0
                kicks = 0
                keeperZone = 1
                statusText = "Pick a corner to shoot!"
            }
            .buttonStyle(.bordered)
        }
        .padding(.vertical)
        .navigationTitle("Penalty Kicks")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func kick(zone: Int) {
        kicks += 1
        keeperZone = Int.random(in: 0...2)
        if zone == keeperZone {
            statusText = "Saved by the keeper!"
        } else {
            goals += 1
            statusText = "GOAL!"
        }
        if kicks == 5 {
            if goals >= 3 {
                wins += 1
                statusText = "Shootout Won \(goals)/5!"
            } else {
                statusText = "Shootout Over: \(goals)/5 Goals"
            }
        }
    }
}

// MARK: - 48. Field Goal (Football)

struct FieldGoalView: View {
    @AppStorage("best_football") private var bestYards = 0
    @State private var yardLine = 25
    @State private var aimX: CGFloat = 0.5
    @State private var isOver = false
    @State private var statusText = "Tap Kick when centered between the uprights!"
    @State private var roundID = UUID()

    var body: some View {
        VStack(spacing: 16) {
            HStack {
                ScorePill(title: "DISTANCE", value: "\(yardLine) yd")
                Spacer()
                ScorePill(title: "BEST", value: "\(bestYards) yd")
            }
            .padding(.horizontal)

            Text(statusText)
                .font(.subheadline.bold())

            GeometryReader { geo in
                ZStack {
                    RoundedRectangle(cornerRadius: 22)
                        .fill(Color.green.opacity(0.22))

                    // Goalposts
                    VStack(spacing: 0) {
                        HStack(spacing: 90) {
                            Rectangle().fill(.yellow).frame(width: 8, height: 110)
                            Rectangle().fill(.yellow).frame(width: 8, height: 110)
                        }
                        Rectangle().fill(.yellow).frame(width: 98, height: 8)
                        Rectangle().fill(.yellow).frame(width: 8, height: 40)
                    }
                    .position(x: geo.size.width / 2, y: 110)

                    Image(systemName: "football.fill")
                        .font(.system(size: 38))
                        .foregroundStyle(.brown)
                        .position(x: aimX * geo.size.width, y: geo.size.height * 0.8)
                }
            }
            .padding(.horizontal)

            Button(isOver ? "Play Again" : "Kick!") {
                if isOver {
                    yardLine = 25
                    isOver = false
                    statusText = "Tap Kick when centered between the uprights!"
                } else {
                    kick()
                }
            }
            .buttonStyle(.borderedProminent)
            .padding(.horizontal)
        }
        .padding(.vertical)
        .navigationTitle("Field Goal")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { startMeter() }
        .onDisappear { roundID = UUID() }
    }

    private func startMeter() {
        roundID = UUID()
        let current = roundID
        Task {
            var t: Double = 0
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(25))
                guard current == roundID else { return }
                let speed = 0.06 + Double(yardLine - 25) * 0.002
                t += speed
                aimX = 0.5 + 0.4 * sin(t)
            }
        }
    }

    private func kick() {
        if abs(aimX - 0.5) < 0.14 {
            if yardLine > bestYards { bestYards = yardLine }
            yardLine += 5
            statusText = "IT'S GOOD! Next: \(yardLine) yds"
        } else {
            isOver = true
            statusText = "Wide! Missed from \(yardLine) yds."
        }
    }
}

// MARK: - 49. Bowling

struct BowlingView: View {
    @AppStorage("best_bowling") private var bestScore = 0
    @State private var frame = 1
    @State private var pinsStanding = 10
    @State private var ballInFrame = 1
    @State private var totalScore = 0
    @State private var aimX: CGFloat = 0.5
    @State private var statusText = "Tap Bowl to roll!"
    @State private var roundID = UUID()

    var body: some View {
        VStack(spacing: 16) {
            HStack {
                ScorePill(title: "SCORE", value: "\(totalScore)")
                ScorePill(title: "FRAME", value: "\(min(frame, 10))/10")
                Spacer()
                ScorePill(title: "BEST", value: "\(bestScore)")
            }
            .padding(.horizontal)

            Text(statusText)
                .font(.headline)

            GeometryReader { geo in
                ZStack {
                    RoundedRectangle(cornerRadius: 22)
                        .fill(Color.brown.opacity(0.18))

                    // Pins
                    HStack(spacing: 10) {
                        ForEach(0..<pinsStanding, id: \.self) { _ in
                            Circle()
                                .fill(.white)
                                .frame(width: 18, height: 18)
                                .overlay(Circle().stroke(.red, lineWidth: 2))
                        }
                    }
                    .position(x: geo.size.width / 2, y: 60)

                    Circle()
                        .fill(.blue)
                        .frame(width: 34, height: 34)
                        .position(x: aimX * geo.size.width, y: geo.size.height * 0.82)
                }
            }
            .padding(.horizontal)

            Button(frame > 10 ? "New Game" : "Bowl!") {
                if frame > 10 {
                    frame = 1; pinsStanding = 10; ballInFrame = 1; totalScore = 0
                    statusText = "Tap Bowl to roll!"
                } else {
                    roll()
                }
            }
            .buttonStyle(.borderedProminent)
            .padding(.horizontal)
        }
        .padding(.vertical)
        .navigationTitle("Bowling")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { startAim() }
        .onDisappear { roundID = UUID() }
    }

    private func startAim() {
        roundID = UUID()
        let current = roundID
        Task {
            var t: Double = 0
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(25))
                guard current == roundID else { return }
                t += 0.08
                aimX = 0.5 + 0.38 * sin(t)
            }
        }
    }

    private func roll() {
        let accuracy = max(0, 1.0 - abs(aimX - 0.5) * 3.0)
        let knocked = min(pinsStanding, max(0, Int(round(Double(pinsStanding) * accuracy))))
        totalScore += knocked
        pinsStanding -= knocked

        if pinsStanding == 0 {
            if ballInFrame == 1 {
                totalScore += 5 // Strike bonus
                statusText = "STRIKE! (+5 bonus)"
            } else {
                totalScore += 2 // Spare bonus
                statusText = "SPARE! (+2 bonus)"
            }
            frame += 1
            pinsStanding = 10
            ballInFrame = 1
        } else if ballInFrame == 1 {
            ballInFrame = 2
            statusText = "Knocked \(knocked) — \(pinsStanding) left!"
        } else {
            statusText = "Knocked \(knocked) — Next frame"
            frame += 1
            pinsStanding = 10
            ballInFrame = 1
        }

        if frame > 10 {
            if totalScore > bestScore { bestScore = totalScore }
            statusText = "Game Over! Final Score: \(totalScore)"
        }
    }
}

// MARK: - 50. Archery

struct ArcheryView: View {
    @AppStorage("best_archery") private var bestScore = 0
    @State private var arrowsLeft = 6
    @State private var score = 0
    @State private var aim = CGPoint(x: 0.5, y: 0.5)
    @State private var statusText = "Tap Loose Arrow when near the gold!"
    @State private var roundID = UUID()

    var body: some View {
        VStack(spacing: 16) {
            HStack {
                ScorePill(title: "SCORE", value: "\(score)")
                ScorePill(title: "ARROWS", value: "\(arrowsLeft)")
                Spacer()
                ScorePill(title: "BEST", value: "\(bestScore)")
            }
            .padding(.horizontal)

            Text(statusText)
                .font(.subheadline.bold())

            ZStack {
                Circle().fill(.white).frame(width: 240, height: 240).overlay(Circle().stroke(.gray, lineWidth: 2))
                Circle().fill(.black).frame(width: 192, height: 192)
                Circle().fill(.blue).frame(width: 144, height: 144)
                Circle().fill(.red).frame(width: 96, height: 96)
                Circle().fill(.yellow).frame(width: 44, height: 44)

                Image(systemName: "plus")
                    .font(.title2.bold())
                    .foregroundStyle(.green)
                    .offset(x: (aim.x - 0.5) * 240, y: (aim.y - 0.5) * 240)
            }
            .frame(width: 240, height: 240)

            Spacer()

            Button(arrowsLeft == 0 ? "Play Again" : "Loose Arrow") {
                if arrowsLeft == 0 {
                    arrowsLeft = 6
                    score = 0
                    statusText = "Tap Loose Arrow when near the gold!"
                } else {
                    looseArrow()
                }
            }
            .buttonStyle(.borderedProminent)
            .padding(.horizontal)
        }
        .padding(.vertical)
        .navigationTitle("Archery")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { startSway() }
        .onDisappear { roundID = UUID() }
    }

    private func startSway() {
        roundID = UUID()
        let current = roundID
        Task {
            var t: Double = 0
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(25))
                guard current == roundID else { return }
                t += 0.06
                aim = CGPoint(
                    x: 0.5 + 0.34 * sin(t * 1.1),
                    y: 0.5 + 0.34 * cos(t * 1.4)
                )
            }
        }
    }

    private func looseArrow() {
        arrowsLeft -= 1
        let dist = hypot((aim.x - 0.5) * 240, (aim.y - 0.5) * 240)
        let pts: Int
        if dist <= 22 { pts = 10 }
        else if dist <= 48 { pts = 8 }
        else if dist <= 72 { pts = 6 }
        else if dist <= 96 { pts = 4 }
        else if dist <= 120 { pts = 2 }
        else { pts = 0 }

        score += pts
        statusText = pts == 10 ? "Bullseye! +10" : (pts > 0 ? "Hit ring: +\(pts)" : "Missed target!")
        if arrowsLeft == 0 && score > bestScore {
            bestScore = score
        }
    }
}
