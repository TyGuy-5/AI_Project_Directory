import SwiftUI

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
