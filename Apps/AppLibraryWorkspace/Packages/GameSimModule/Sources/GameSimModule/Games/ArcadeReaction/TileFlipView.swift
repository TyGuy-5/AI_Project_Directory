import SwiftUI

// MARK: - 7. Tile Flip (Lights Out)

struct TileFlipView: View {
    @AppStorage("best_tileFlip") private var bestMoves = 0
    @State private var grid: [[Bool]] = Array(repeating: Array(repeating: false, count: 5), count: 5)
    @State private var moves = 0
    @State private var isSolved = false

    var body: some View {
        VStack(spacing: 18) {
            HStack {
                ScorePill(title: "MOVES", value: "\(moves)")
                Spacer()
                ScorePill(title: "BEST", value: bestMoves > 0 ? "\(bestMoves)" : "--")
            }
            .padding(.horizontal)

            Text(isSolved ? "All lights out! Solved in \(moves) moves!" : "Tap a tile to flip it and its neighbors. Turn all off.")
                .font(.subheadline)
                .foregroundStyle(isSolved ? .green : .secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal)

            VStack(spacing: 8) {
                ForEach(0..<5, id: \.self) { r in
                    HStack(spacing: 8) {
                        ForEach(0..<5, id: \.self) { c in
                            let lit = grid[r][c]
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(lit ? Color.orange : Color(.secondarySystemBackground))
                                .aspectRatio(1, contentMode: .fit)
                                .overlay(
                                    Image(systemName: lit ? "lightbulb.fill" : "lightbulb")
                                        .foregroundStyle(lit ? .white : .secondary.opacity(0.4))
                                )
                                .onTapGesture {
                                    tap(r: r, c: c)
                                }
                        }
                    }
                }
            }
            .padding(.horizontal, 24)
            .disabled(isSolved)

            Spacer()

            Button("New Puzzle") {
                newPuzzle()
            }
            .buttonStyle(.borderedProminent)
            .padding(.horizontal)
        }
        .padding(.vertical)
        .navigationTitle("Tile Flip")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            if moves == 0 && grid.flatMap({ $0 }).allSatisfy({ !$0 }) {
                newPuzzle()
            }
        }
    }

    private func toggleAt(r: Int, c: Int) {
        let dirs = [(0, 0), (-1, 0), (1, 0), (0, -1), (0, 1)]
        for (dr, dc) in dirs {
            let nr = r + dr
            let nc = c + dc
            if (0..<5).contains(nr), (0..<5).contains(nc) {
                grid[nr][nc].toggle()
            }
        }
    }

    private func tap(r: Int, c: Int) {
        guard !isSolved else { return }
        toggleAt(r: r, c: c)
        moves += 1
        if grid.flatMap({ $0 }).allSatisfy({ !$0 }) {
            isSolved = true
            if bestMoves == 0 || moves < bestMoves {
                bestMoves = moves
            }
        }
    }

    private func newPuzzle() {
        grid = Array(repeating: Array(repeating: false, count: 5), count: 5)
        for _ in 0..<8 {
            toggleAt(r: Int.random(in: 0..<5), c: Int.random(in: 0..<5))
        }
        if grid.flatMap({ $0 }).allSatisfy({ !$0 }) {
            toggleAt(r: 2, c: 2)
        }
        moves = 0
        isSolved = false
    }
}
