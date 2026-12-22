import SwiftUI

// MARK: - 35. Nonogram

struct NonogramView: View {
    private let puzzles: [[[Int]]] = [
        [ // Heart
            [0,1,0,1,0],
            [1,1,1,1,1],
            [1,1,1,1,1],
            [0,1,1,1,0],
            [0,0,1,0,0]
        ],
        [ // Smiley
            [0,1,0,1,0],
            [0,1,0,1,0],
            [0,0,0,0,0],
            [1,0,0,0,1],
            [0,1,1,1,0]
        ],
        [ // House
            [0,0,1,0,0],
            [0,1,1,1,0],
            [1,1,1,1,1],
            [0,1,0,1,0],
            [0,1,1,1,0]
        ]
    ]

    @AppStorage("wins_nonogram") private var wins = 0
    @State private var puzzleIdx = 0
    @State private var grid = Array(repeating: Array(repeating: 0, count: 5), count: 5) // 0 empty, 1 filled, 2 marked X
    @State private var isSolved = false

    private var solution: [[Int]] { puzzles[puzzleIdx % puzzles.count] }

    var body: some View {
        VStack(spacing: 14) {
            HStack {
                ScorePill(title: "PUZZLE", value: "#\(puzzleIdx + 1)")
                Spacer()
                ScorePill(title: "WINS", value: "\(wins)")
            }
            .padding(.horizontal)

            Text(isSolved ? "Picture Revealed!" : "Tap to fill • Long-press or double-cycle to mark X")
                .font(.caption)
                .foregroundStyle(isSolved ? .green : .secondary)

            VStack(spacing: 4) {
                HStack(spacing: 4) {
                    Color.clear.frame(width: 48, height: 42)
                    ForEach(0..<5, id: \.self) { c in
                        Text(clues(for: (0..<5).map { solution[$0][c] }))
                            .font(.caption2.bold())
                            .multilineTextAlignment(.center)
                            .frame(width: 48, height: 42)
                    }
                }
                ForEach(0..<5, id: \.self) { r in
                    HStack(spacing: 4) {
                        Text(clues(for: solution[r]))
                            .font(.caption2.bold())
                            .frame(width: 48, height: 48)
                        ForEach(0..<5, id: \.self) { c in
                            let val = grid[r][c]
                            RoundedRectangle(cornerRadius: 8)
                                .fill(val == 1 ? Color.orange : Color(.secondarySystemBackground))
                                .frame(width: 48, height: 48)
                                .overlay(val == 2 ? Text("×").foregroundStyle(.secondary) : nil)
                                .onTapGesture {
                                    guard !isSolved else { return }
                                    grid[r][c] = (grid[r][c] + 1) % 3
                                    checkSolved()
                                }
                        }
                    }
                }
            }

            Spacer()

            Button(isSolved ? "Next Picture" : "Reset") {
                if isSolved { puzzleIdx += 1 }
                grid = Array(repeating: Array(repeating: 0, count: 5), count: 5)
                isSolved = false
            }
            .buttonStyle(.borderedProminent)
            .padding(.horizontal)
        }
        .padding(.vertical)
        .navigationTitle("Nonogram")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func clues(for line: [Int]) -> String {
        var runs: [Int] = []
        var cur = 0
        for v in line {
            if v == 1 { cur += 1 }
            else if cur > 0 { runs.append(cur); cur = 0 }
        }
        if cur > 0 { runs.append(cur) }
        return runs.isEmpty ? "0" : runs.map(String.init).joined(separator: " ")
    }

    private func checkSolved() {
        for r in 0..<5 {
            for c in 0..<5 {
                let filled = grid[r][c] == 1 ? 1 : 0
                if filled != solution[r][c] { return }
            }
        }
        isSolved = true
        wins += 1
    }
}
