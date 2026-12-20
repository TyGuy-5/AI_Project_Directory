import SwiftUI

// MARK: - 5. Odd One Out

struct OddOneOutView: View {
    @AppStorage("best_oddOneOut") private var bestLevel = 0
    @State private var level = 1
    @State private var lives = 3
    @State private var gridSize = 3
    @State private var oddIndex = 0
    @State private var baseHue: Double = 0.55
    @State private var isOver = false

    private var hueDelta: Double {
        max(0.025, 0.16 - Double(level) * 0.012)
    }

    var body: some View {
        VStack(spacing: 16) {
            HStack {
                ScorePill(title: "LEVEL", value: "\(level)")
                ScorePill(title: "LIVES", value: String(repeating: "♥", count: max(0, lives)))
                Spacer()
                ScorePill(title: "BEST", value: "\(bestLevel)")
            }
            .padding(.horizontal)

            Text(isOver ? "Game Over! Reached Level \(level)" : "Spot the tile with the slightly different shade.")
                .font(.subheadline)
                .foregroundStyle(isOver ? .red : .secondary)

            let total = gridSize * gridSize
            LazyVGrid(
                columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: gridSize),
                spacing: 8
            ) {
                ForEach(0..<total, id: \.self) { idx in
                    let isOdd = idx == oddIndex
                    let hue = isOdd ? (baseHue + hueDelta).truncatingRemainder(dividingBy: 1.0) : baseHue
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(Color(hue: hue, saturation: 0.72, brightness: 0.85))
                        .aspectRatio(1, contentMode: .fit)
                        .onTapGesture {
                            tapTile(idx)
                        }
                }
            }
            .padding(.horizontal)
            .disabled(isOver)

            Spacer()

            Button("New Game") {
                resetGame()
            }
            .buttonStyle(.borderedProminent)
            .padding(.horizontal)
        }
        .padding(.vertical)
        .navigationTitle("Odd One Out")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            if level == 1 && oddIndex == 0 {
                setupRound()
            }
        }
    }

    private func setupRound() {
        gridSize = min(6, 2 + (level + 1) / 3)
        baseHue = Double.random(in: 0.05...0.95)
        oddIndex = Int.random(in: 0..<(gridSize * gridSize))
    }

    private func tapTile(_ idx: Int) {
        guard !isOver else { return }
        if idx == oddIndex {
            level += 1
            if level - 1 > bestLevel { bestLevel = level - 1 }
            setupRound()
        } else {
            lives -= 1
            if lives <= 0 {
                isOver = true
                if level - 1 > bestLevel { bestLevel = level - 1 }
            }
        }
    }

    private func resetGame() {
        level = 1
        lives = 3
        isOver = false
        setupRound()
    }
}
