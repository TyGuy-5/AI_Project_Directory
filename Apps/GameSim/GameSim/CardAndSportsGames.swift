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
        .shadow(color: .black.opacity(isSelected ? 0.22 : 0.08), radius: isSelected ? 6 : 3, y: isSelected ? 4 : 2)
        .offset(y: isSelected ? -8 : 0)
        .scaleEffect(isSelected ? 1.06 : 1.0)
        .animation(.spring(response: 0.25, dampingFraction: 0.72), value: isSelected)
        .animation(.easeInOut(duration: 0.22), value: card.faceUp)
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

// MARK: - 46. Basketball

struct BasketballView: View {
    @AppStorage("best_basketball") private var bestScore = 0
    @State private var score = 0
    @State private var shotsLeft = 10
    @State private var aimX: CGFloat = 0.5
    @State private var ballX: CGFloat = 0.5
    @State private var ballY: CGFloat = 0.78
    @State private var ballScale: CGFloat = 1.0
    @State private var ballSpin: Double = 0
    @State private var isShooting = false
    @State private var rimPulse = false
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
                .animation(.easeInOut(duration: 0.2), value: resultText)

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
                        .fill(rimPulse ? .green : .orange)
                        .frame(width: 64, height: 10)
                        .scaleEffect(rimPulse ? 1.15 : 1.0)
                        .animation(.spring(response: 0.25, dampingFraction: 0.5), value: rimPulse)
                        .position(x: geo.size.width * 0.5, y: 95)

                    // Basketball
                    Image(systemName: "basketball.fill")
                        .font(.system(size: 42))
                        .foregroundStyle(.orange)
                        .rotationEffect(.degrees(ballSpin))
                        .scaleEffect(ballScale)
                        .position(
                            x: (isShooting ? ballX : aimX) * geo.size.width,
                            y: (isShooting ? ballY : 0.78) * geo.size.height
                        )
                }
            }
            .padding(.horizontal)

            Button(shotsLeft == 0 ? "Play Again" : (isShooting ? "Shooting..." : "Shoot!")) {
                if shotsLeft == 0 {
                    score = 0
                    shotsLeft = 10
                    resultText = "Tap Shoot when aligned with the hoop!"
                } else {
                    shoot()
                }
            }
            .buttonStyle(.borderedProminent)
            .disabled(isShooting)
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
                if !isShooting {
                    t += 0.08
                    aimX = 0.5 + 0.4 * sin(t)
                }
            }
        }
    }

    private func shoot() {
        guard !isShooting else { return }
        shotsLeft -= 1
        let startX = aimX
        let offset = abs(startX - 0.5)
        let isSwish = offset < 0.06
        let isBucket = offset < 0.14
        let targetX: CGFloat = isBucket ? 0.5 : (startX < 0.5 ? 0.34 : 0.66)

        ballX = startX
        ballY = 0.78
        ballScale = 1.0
        ballSpin = 0
        isShooting = true

        let current = roundID
        Task {
            let steps = 18
            for step in 1...steps {
                try? await Task.sleep(for: .milliseconds(20))
                guard current == roundID else { return }
                let p = Double(step) / Double(steps)
                let arc = sin(p * .pi) * 0.14
                ballX = startX + (targetX - startX) * CGFloat(p)
                ballY = 0.78 - CGFloat(p) * 0.56 - CGFloat(arc)
                ballScale = 1.0 - CGFloat(p) * 0.35
                ballSpin += 20
            }

            guard current == roundID else { return }
            if isSwish {
                score += 3
                resultText = "SWISH! +3 pts"
                rimPulse = true
            } else if isBucket {
                score += 2
                resultText = "Bucket! +2 pts"
                rimPulse = true
            } else {
                resultText = "Clank! Missed"
            }

            if shotsLeft == 0 && score > bestScore {
                bestScore = score
            }

            try? await Task.sleep(for: .milliseconds(320))
            guard current == roundID else { return }
            rimPulse = false
            isShooting = false
            ballScale = 1.0
            ballSpin = 0
        }
    }
}

// MARK: - 47. Penalty Kicks (Soccer)

struct PenaltyKicksView: View {
    @AppStorage("wins_soccer") private var wins = 0
    @State private var goals = 0
    @State private var kicks = 0
    @State private var keeperZone = 1 // 0 left, 1 center, 2 right
    @State private var ballZone: Int? = nil
    @State private var isKicking = false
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
                .animation(.easeInOut(duration: 0.2), value: statusText)

            // Goal frame + penalty spot
            VStack(spacing: 24) {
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
                                        .rotationEffect(.degrees(isKicking ? (zone == 0 ? -28 : (zone == 2 ? 28 : 0)) : 0))
                                        .animation(.spring(response: 0.3, dampingFraction: 0.65), value: keeperZone)
                                }
                            }
                            .frame(maxWidth: .infinity)
                        }
                    }

                    if let target = ballZone {
                        let xOffset: CGFloat = target == 0 ? -95 : (target == 2 ? 95 : 0)
                        Image(systemName: "soccerball")
                            .font(.system(size: 30))
                            .offset(x: xOffset, y: 12)
                            .transition(.scale.combined(with: .move(edge: .bottom)))
                    }
                }
                .padding(.horizontal)

                Image(systemName: "soccerball")
                    .font(.system(size: 38))
                    .opacity(ballZone == nil ? 1 : 0.2)
                    .scaleEffect(ballZone == nil ? 1 : 0.6)
                    .animation(.spring(response: 0.3, dampingFraction: 0.7), value: ballZone)
            }

            HStack(spacing: 12) {
                ForEach(0..<3, id: \.self) { idx in
                    let titles = ["Left", "Center", "Right"]
                    Button("Shoot \(titles[idx])") {
                        kick(zone: idx)
                    }
                    .buttonStyle(.borderedProminent)
                    .frame(maxWidth: .infinity)
                    .disabled(kicks >= 5 || isKicking)
                }
            }
            .padding(.horizontal)

            Spacer()

            Button("New Shootout") {
                goals = 0
                kicks = 0
                keeperZone = 1
                ballZone = nil
                isKicking = false
                statusText = "Pick a corner to shoot!"
            }
            .buttonStyle(.bordered)
        }
        .padding(.vertical)
        .navigationTitle("Penalty Kicks")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func kick(zone: Int) {
        isKicking = true
        kicks += 1
        withAnimation(.spring(response: 0.32, dampingFraction: 0.7)) {
            keeperZone = Int.random(in: 0...2)
            ballZone = zone
        }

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

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.65) {
            withAnimation(.easeOut(duration: 0.2)) {
                ballZone = nil
            }
            isKicking = false
        }
    }
}

// MARK: - 48. Field Goal (Football)

struct FieldGoalView: View {
    @AppStorage("best_football") private var bestYards = 0
    @State private var yardLine = 25
    @State private var aimX: CGFloat = 0.5
    @State private var ballX: CGFloat = 0.5
    @State private var ballY: CGFloat = 0.8
    @State private var ballScale: CGFloat = 1.0
    @State private var ballSpin: Double = 0
    @State private var isKicking = false
    @State private var postHighlight: Color = .yellow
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
                .animation(.easeInOut(duration: 0.2), value: statusText)

            GeometryReader { geo in
                ZStack {
                    RoundedRectangle(cornerRadius: 22)
                        .fill(Color.green.opacity(0.22))

                    // Goalposts
                    VStack(spacing: 0) {
                        HStack(spacing: 90) {
                            Rectangle().fill(postHighlight).frame(width: 8, height: 110)
                            Rectangle().fill(postHighlight).frame(width: 8, height: 110)
                        }
                        Rectangle().fill(postHighlight).frame(width: 98, height: 8)
                        Rectangle().fill(postHighlight).frame(width: 8, height: 40)
                    }
                    .animation(.easeInOut(duration: 0.2), value: postHighlight)
                    .position(x: geo.size.width / 2, y: 110)

                    Image(systemName: "football.fill")
                        .font(.system(size: 38))
                        .foregroundStyle(.brown)
                        .rotationEffect(.degrees(ballSpin))
                        .scaleEffect(ballScale)
                        .position(
                            x: (isKicking ? ballX : aimX) * geo.size.width,
                            y: (isKicking ? ballY : 0.8) * geo.size.height
                        )
                }
            }
            .padding(.horizontal)

            Button(isOver ? "Play Again" : (isKicking ? "Kicking..." : "Kick!")) {
                if isOver {
                    yardLine = 25
                    isOver = false
                    postHighlight = .yellow
                    statusText = "Tap Kick when centered between the uprights!"
                } else {
                    kick()
                }
            }
            .buttonStyle(.borderedProminent)
            .disabled(isKicking)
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
                if !isKicking {
                    let speed = 0.06 + Double(yardLine - 25) * 0.002
                    t += speed
                    aimX = 0.5 + 0.4 * sin(t)
                }
            }
        }
    }

    private func kick() {
        guard !isKicking else { return }
        let launchX = aimX
        let isGood = abs(launchX - 0.5) < 0.14
        ballX = launchX
        ballY = 0.8
        ballScale = 1.0
        ballSpin = 0
        isKicking = true

        let current = roundID
        Task {
            let steps = 18
            for step in 1...steps {
                try? await Task.sleep(for: .milliseconds(20))
                guard current == roundID else { return }
                let p = Double(step) / Double(steps)
                ballY = 0.8 - CGFloat(p) * 0.62
                ballX = launchX
                ballScale = 1.0 - CGFloat(p) * 0.42
                ballSpin += 30
            }

            guard current == roundID else { return }
            if isGood {
                postHighlight = .green
                if yardLine > bestYards { bestYards = yardLine }
                yardLine += 5
                statusText = "IT'S GOOD! Next: \(yardLine) yds"
            } else {
                postHighlight = .red
                isOver = true
                statusText = "Wide! Missed from \(yardLine) yds."
            }

            try? await Task.sleep(for: .milliseconds(450))
            guard current == roundID else { return }
            if !isOver { postHighlight = .yellow }
            ballScale = 1.0
            ballSpin = 0
            isKicking = false
        }
    }
}

// MARK: - 49. Bowling

struct BowlingView: View {
    @AppStorage("best_bowling") private var bestScore = 0
    @State private var frame = 1
    @State private var standingPins: [Bool] = Array(repeating: true, count: 10)
    @State private var ballInFrame = 1
    @State private var totalScore = 0
    @State private var aimX: CGFloat = 0.5
    @State private var ballX: CGFloat = 0.5
    @State private var ballY: CGFloat = 0.85
    @State private var ballScale: CGFloat = 1.0
    @State private var ballRotation: Double = 0
    @State private var isRolling = false
    @State private var statusText = "Tap Bowl when aligned with the pins!"
    @State private var roundID = UUID()

    // 10-pin triangle coordinates (normalized to lane width/height): back row (4) to head pin (1)
    private let pinLayout: [(x: CGFloat, y: CGFloat)] = [
        // Row 4 (back): pins 6,7,8,9
        (0.32, 0.13), (0.44, 0.13), (0.56, 0.13), (0.68, 0.13),
        // Row 3: pins 3,4,5
        (0.38, 0.19), (0.50, 0.19), (0.62, 0.19),
        // Row 2: pins 1,2
        (0.44, 0.25), (0.56, 0.25),
        // Row 1 (head pin): pin 0
        (0.50, 0.31)
    ]

    private var pinsRemaining: Int {
        standingPins.filter { $0 }.count
    }

    var body: some View {
        VStack(spacing: 16) {
            HStack {
                ScorePill(title: "SCORE", value: "\(totalScore)")
                ScorePill(title: "FRAME", value: "\(min(frame, 10))/10")
                ScorePill(title: "BALL", value: "\(ballInFrame)/2")
                Spacer()
                ScorePill(title: "BEST", value: "\(bestScore)")
            }
            .padding(.horizontal)

            Text(statusText)
                .font(.headline)
                .animation(.easeInOut(duration: 0.2), value: statusText)

            GeometryReader { geo in
                ZStack {
                    // Gutters
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .fill(Color(.secondarySystemBackground))

                    // Wood lane surface
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(
                            LinearGradient(
                                colors: [Color.orange.opacity(0.22), Color.brown.opacity(0.28)],
                                startPoint: .top,
                                endPoint: .bottom
                            )
                        )
                        .padding(.horizontal, geo.size.width * 0.14)
                        .padding(.vertical, 10)

                    // Aim arrows on lane
                    HStack(spacing: 18) {
                        ForEach(0..<5, id: \.self) { _ in
                            Image(systemName: "chevron.up")
                                .font(.caption2.bold())
                                .foregroundStyle(.brown.opacity(0.45))
                        }
                    }
                    .position(x: geo.size.width * 0.5, y: geo.size.height * 0.62)

                    // 10-Pin triangle rack
                    ForEach(0..<10, id: \.self) { idx in
                        let pos = pinLayout[idx]
                        let up = standingPins[idx]
                        ZStack {
                            Circle()
                                .fill(.white)
                                .frame(width: 20, height: 20)
                                .overlay(Circle().stroke(.red, lineWidth: 2.5))
                                .shadow(color: .black.opacity(0.18), radius: 2, y: 1)
                        }
                        .scaleEffect(up ? 1.0 : 0.2)
                        .opacity(up ? 1.0 : 0.0)
                        .offset(y: up ? 0 : -16)
                        .animation(.spring(response: 0.32, dampingFraction: 0.65), value: up)
                        .position(
                            x: pos.x * geo.size.width,
                            y: pos.y * geo.size.height
                        )
                    }

                    // Bowling ball
                    ZStack {
                        Circle()
                            .fill(
                                RadialGradient(
                                    colors: [.cyan, .blue, .indigo],
                                    center: .topLeading,
                                    startRadius: 2,
                                    endRadius: 22
                                )
                            )
                            .frame(width: 36, height: 36)
                        // Finger holes
                        HStack(spacing: 4) {
                            Circle().fill(.black.opacity(0.6)).frame(width: 4, height: 4)
                            Circle().fill(.black.opacity(0.6)).frame(width: 4, height: 4)
                        }
                        .offset(y: -5)
                    }
                    .rotationEffect(.degrees(ballRotation))
                    .scaleEffect(ballScale)
                    .shadow(color: .black.opacity(0.25), radius: 4, y: 2)
                    .position(
                        x: (isRolling ? ballX : aimX) * geo.size.width,
                        y: (isRolling ? ballY : 0.85) * geo.size.height
                    )
                }
            }
            .padding(.horizontal)

            Button(frame > 10 ? "New Game" : (isRolling ? "Rolling..." : "Bowl!")) {
                if frame > 10 {
                    resetGame()
                } else {
                    roll()
                }
            }
            .buttonStyle(.borderedProminent)
            .disabled(isRolling)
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
                if !isRolling {
                    t += 0.075
                    aimX = 0.5 + 0.32 * sin(t)
                }
            }
        }
    }

    private func roll() {
        guard !isRolling else { return }
        let launchX = aimX
        ballX = launchX
        ballY = 0.85
        ballScale = 1.0
        ballRotation = 0
        isRolling = true
        statusText = "Rolling..."

        let current = roundID
        Task {
            // Animate ball rolling down the lane
            let steps = 22
            for step in 1...steps {
                try? await Task.sleep(for: .milliseconds(22))
                guard current == roundID else { return }
                let progress = Double(step) / Double(steps)
                withAnimation(.linear(duration: 0.022)) {
                    ballY = 0.85 - CGFloat(progress) * 0.64
                    // Subtle hook toward center if inside lane, or drift into gutter if wide
                    let isGutter = abs(launchX - 0.5) > 0.25
                    ballX = isGutter ? launchX : launchX + (0.5 - launchX) * CGFloat(progress * 0.15)
                    ballScale = 1.0 - CGFloat(progress) * 0.28
                    ballRotation += 28
                }
            }

            guard current == roundID else { return }
            resolvePinImpact(at: ballX)

            // Brief pause to show knocked pins before resetting ball / advancing frame
            try? await Task.sleep(for: .milliseconds(650))
            guard current == roundID else { return }
            finishBallTurn()
        }
    }

    private func resolvePinImpact(at impactX: CGFloat) {
        let isGutter = abs(impactX - 0.5) > 0.25
        guard !isGutter else {
            statusText = "Gutter ball!"
            return
        }

        // Determine which standing pins are knocked down based on proximity to impactX + chain reaction
        let accuracy = max(0, 1.0 - abs(impactX - 0.5) * 3.6)
        var knocked = 0
        withAnimation(.spring(response: 0.32, dampingFraction: 0.65)) {
            for idx in 0..<10 where standingPins[idx] {
                let pinDist = abs(pinLayout[idx].x - impactX)
                let threshold = 0.08 + accuracy * 0.24
                if pinDist <= threshold || (accuracy > 0.82 && Double.random(in: 0...1) < 0.88) {
                    standingPins[idx] = false
                    knocked += 1
                }
            }
        }

        totalScore += knocked
        if pinsRemaining == 0 {
            if ballInFrame == 1 {
                totalScore += 5
                statusText = "STRIKE! (+5 bonus)"
            } else {
                totalScore += 2
                statusText = "SPARE! (+2 bonus)"
            }
        } else if knocked == 0 {
            statusText = "Missed the pins!"
        } else {
            statusText = "Knocked \(knocked) pin\(knocked == 1 ? "" : "s")!"
        }
    }

    private func finishBallTurn() {
        if pinsRemaining == 0 || ballInFrame == 2 {
            frame += 1
            ballInFrame = 1
            withAnimation(.spring(response: 0.35, dampingFraction: 0.8)) {
                standingPins = Array(repeating: true, count: 10)
            }
        } else {
            ballInFrame = 2
            statusText = "Ball 2 — \(pinsRemaining) pin\(pinsRemaining == 1 ? "" : "s") left!"
        }

        if frame > 10 {
            if totalScore > bestScore { bestScore = totalScore }
            statusText = "Game Over! Final Score: \(totalScore)"
        }

        ballY = 0.85
        ballScale = 1.0
        ballRotation = 0
        isRolling = false
    }

    private func resetGame() {
        frame = 1
        standingPins = Array(repeating: true, count: 10)
        ballInFrame = 1
        totalScore = 0
        ballY = 0.85
        ballScale = 1.0
        isRolling = false
        statusText = "Tap Bowl when aligned with the pins!"
    }
}

// MARK: - 50. Archery

struct ArcheryView: View {
    private struct ArrowHit: Identifiable {
        let id = UUID()
        let x: CGFloat
        let y: CGFloat
    }

    @AppStorage("best_archery") private var bestScore = 0
    @State private var arrowsLeft = 6
    @State private var score = 0
    @State private var aim = CGPoint(x: 0.5, y: 0.5)
    @State private var hits: [ArrowHit] = []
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
                .animation(.easeInOut(duration: 0.2), value: statusText)

            ZStack {
                Circle().fill(.white).frame(width: 240, height: 240).overlay(Circle().stroke(.gray, lineWidth: 2))
                Circle().fill(.black).frame(width: 192, height: 192)
                Circle().fill(.blue).frame(width: 144, height: 144)
                Circle().fill(.red).frame(width: 96, height: 96)
                Circle().fill(.yellow).frame(width: 44, height: 44)

                ForEach(hits) { hit in
                    Circle()
                        .fill(.green)
                        .frame(width: 10, height: 10)
                        .overlay(Circle().stroke(.white, lineWidth: 1.5))
                        .offset(x: (hit.x - 0.5) * 240, y: (hit.y - 0.5) * 240)
                        .transition(.scale(scale: 2.4).combined(with: .opacity))
                }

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
                    hits = []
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
        withAnimation(.spring(response: 0.28, dampingFraction: 0.55)) {
            hits.append(ArrowHit(x: aim.x, y: aim.y))
        }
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
