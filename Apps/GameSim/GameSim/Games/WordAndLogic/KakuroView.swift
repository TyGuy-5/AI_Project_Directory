import SwiftUI

// MARK: - 34. Kakuro

struct KakuroView: View {
    private let solution = [
        [3, 4, 1],
        [2, 1, 5],
        [4, 2, 3]
    ]
    private let rowSums = [8, 8, 9]
    private let colSums = [9, 7, 9]

    @AppStorage("wins_kakuro") private var wins = 0
    @State private var grid = Array(repeating: Array(repeating: 0, count: 3), count: 3)
    @State private var selected: (r: Int, c: Int)? = (0, 0)
    @State private var isSolved = false

    var body: some View {
        VStack(spacing: 16) {
            HStack {
                ScorePill(title: "GRID", value: "3×3")
                Spacer()
                ScorePill(title: "WINS", value: "\(wins)")
            }
            .padding(.horizontal)

            Text("Fill digits 1–9 so each row & column matches its sum with no repeats.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal)

            VStack(spacing: 6) {
                HStack(spacing: 6) {
                    Color.clear.frame(width: 48, height: 48)
                    ForEach(0..<3, id: \.self) { c in
                        Text("↓\(colSums[c])")
                            .font(.headline.bold())
                            .frame(width: 64, height: 48)
                            .background(Color.mint.opacity(0.2))
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                    }
                }
                ForEach(0..<3, id: \.self) { r in
                    HStack(spacing: 6) {
                        Text("→\(rowSums[r])")
                            .font(.headline.bold())
                            .frame(width: 48, height: 64)
                            .background(Color.mint.opacity(0.2))
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                        ForEach(0..<3, id: \.self) { c in
                            let val = grid[r][c]
                            let isSel = selected?.r == r && selected?.c == c
                            Text(val == 0 ? "" : "\(val)")
                                .font(.title2.bold())
                                .frame(width: 64, height: 64)
                                .background(isSel ? Color.blue.opacity(0.25) : Color(.secondarySystemBackground))
                                .clipShape(RoundedRectangle(cornerRadius: 12))
                                .onTapGesture {
                                    selected = (r, c)
                                }
                        }
                    }
                }
            }

            if isSolved {
                Text("Kakuro Solved!")
                    .font(.headline)
                    .foregroundStyle(.green)
            }

            HStack(spacing: 8) {
                ForEach(1...9, id: \.self) { n in
                    Button("\(n)") {
                        if let s = selected {
                            grid[s.r][s.c] = n
                            checkWin()
                        }
                    }
                    .font(.headline.bold())
                    .frame(maxWidth: .infinity, minHeight: 42)
                    .background(Color(.secondarySystemBackground))
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                }
            }
            .padding(.horizontal)
            .disabled(isSolved)

            Button("Reset") {
                grid = Array(repeating: Array(repeating: 0, count: 3), count: 3)
                isSolved = false
            }
            .buttonStyle(.borderedProminent)
            .padding(.horizontal)

            Spacer()
        }
        .padding(.vertical)
        .navigationTitle("Kakuro")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func checkWin() {
        for r in 0..<3 {
            let row = grid[r]
            if row.contains(0) || Set(row).count != 3 || row.reduce(0, +) != rowSums[r] { return }
        }
        for c in 0..<3 {
            let col = [grid[0][c], grid[1][c], grid[2][c]]
            if Set(col).count != 3 || col.reduce(0, +) != colSums[c] { return }
        }
        if !isSolved {
            isSolved = true
            wins += 1
        }
    }
}
