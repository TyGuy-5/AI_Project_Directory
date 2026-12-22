import SwiftUI

// MARK: - 4. Memory Match

struct MemoryMatchView: View {
    struct Card: Identifiable {
        let id = UUID()
        let symbol: String
        let color: Color
        var isFaceUp = false
        var isMatched = false
    }

    @AppStorage("bestMoves_memory") private var bestMoves = 0
    @State private var cards: [Card] = []
    @State private var firstPickIndex: Int?
    @State private var isLocked = false
    @State private var moves = 0
    @State private var matches = 0
    @State private var roundID = UUID()

    private let symbols: [(String, Color)] = [
        ("flame.fill", .orange),
        ("bolt.fill", .yellow),
        ("drop.fill", .blue),
        ("leaf.fill", .green),
        ("moon.stars.fill", .indigo),
        ("heart.fill", .pink),
        ("star.fill", .purple),
        ("hare.fill", .teal)
    ]

    var body: some View {
        VStack(spacing: 18) {
            HStack(spacing: 12) {
                ScorePill(title: "MOVES", value: "\(moves)")
                ScorePill(title: "BEST", value: bestMoves > 0 ? "\(bestMoves)" : "—")
                Spacer()
                Button {
                    startNewGame()
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.headline)
                        .frame(width: 44, height: 44)
                        .background(Color(.secondarySystemFill))
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                }
            }
            .padding(.horizontal)

            let columns = Array(repeating: GridItem(.flexible(), spacing: 10), count: 4)
            LazyVGrid(columns: columns, spacing: 10) {
                ForEach(cards.indices, id: \.self) { idx in
                    let card = cards[idx]
                    ZStack {
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(card.isFaceUp || card.isMatched ? Color(.secondarySystemBackground) : Color.accentColor)
                            .overlay(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .stroke(card.isMatched ? card.color : .clear, lineWidth: 2.5)
                            )

                        if card.isFaceUp || card.isMatched {
                            Image(systemName: card.symbol)
                                .font(.title.bold())
                                .foregroundStyle(card.color)
                        } else {
                            Image(systemName: "questionmark")
                                .font(.title3.bold())
                                .foregroundStyle(.white.opacity(0.75))
                        }
                    }
                    .aspectRatio(1, contentMode: .fit)
                    .rotation3DEffect(.degrees(card.isFaceUp || card.isMatched ? 0 : 180), axis: (x: 0, y: 1, z: 0))
                    .opacity(card.isMatched ? 0.85 : 1)
                    .onTapGesture {
                        flipCard(at: idx)
                    }
                }
            }
            .padding(.horizontal)
            .sensoryFeedback(.success, trigger: matches)

            if matches == symbols.count {
                VStack(spacing: 10) {
                    Text("Matched all pairs in \(moves) moves!")
                        .font(.headline)
                        .foregroundStyle(.green)
                    Button("Play Again") {
                        startNewGame()
                    }
                    .buttonStyle(.borderedProminent)
                }
            }

            Spacer()
        }
        .padding(.top)
        .navigationTitle("Memory Match")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            if cards.isEmpty { startNewGame() }
        }
    }

    private func startNewGame() {
        roundID = UUID()
        var deck: [Card] = []
        for (sym, col) in symbols {
            deck.append(Card(symbol: sym, color: col))
            deck.append(Card(symbol: sym, color: col))
        }
        cards = deck.shuffled()
        firstPickIndex = nil
        isLocked = false
        moves = 0
        matches = 0
    }

    private func flipCard(at index: Int) {
        guard !isLocked, !cards[index].isFaceUp, !cards[index].isMatched else { return }

        withAnimation(.spring(duration: 0.3)) {
            cards[index].isFaceUp = true
        }

        if let first = firstPickIndex {
            moves += 1
            firstPickIndex = nil

            if cards[first].symbol == cards[index].symbol {
                cards[first].isMatched = true
                cards[index].isMatched = true
                matches += 1
                if matches == symbols.count && (bestMoves == 0 || moves < bestMoves) {
                    bestMoves = moves
                }
            } else {
                isLocked = true
                let currentRound = roundID
                Task {
                    try? await Task.sleep(for: .milliseconds(650))
                    guard currentRound == roundID else { return }
                    withAnimation(.spring(duration: 0.3)) {
                        cards[first].isFaceUp = false
                        cards[index].isFaceUp = false
                    }
                    isLocked = false
                }
            }
        } else {
            firstPickIndex = index
        }
    }
}
