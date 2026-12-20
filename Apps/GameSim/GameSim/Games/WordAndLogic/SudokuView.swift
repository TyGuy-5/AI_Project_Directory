import SwiftUI

// MARK: - 33. Sudoku

struct SudokuView: View {
    private let basePuzzle: [[Int]] = [
        [5,3,0, 0,7,0, 0,0,0],
        [6,0,0, 1,9,5, 0,0,0],
        [0,9,8, 0,0,0, 0,6,0],
        [8,0,0, 0,6,0, 0,0,3],
        [4,0,0, 8,0,3, 0,0,1],
        [7,0,0, 0,2,0, 0,0,6],
        [0,6,0, 0,0,0, 2,8,0],
        [0,0,0, 4,1,9, 0,0,5],
        [0,0,0, 0,8,0, 0,7,9]
    ]
    private let solution: [[Int]] = [
        [5,3,4, 6,7,8, 9,1,2],
        [6,7,2, 1,9,5, 3,4,8],
        [1,9,8, 3,4,2, 5,6,7],
        [8,5,9, 7,6,1, 4,2,3],
        [4,2,6, 8,5,3, 7,9,1],
        [7,1,3, 9,2,4, 8,5,6],
        [9,6,1, 5,3,7, 2,8,4],
        [2,8,7, 4,1,9, 6,3,5],
        [3,4,5, 2,8,6, 1,7,9]
    ]

    @AppStorage("wins_sudoku") private var wins = 0
    @State private var grid: [[Int]] = []
    @State private var selected: (r: Int, c: Int)? = nil
    @State private var isSolved = false

    var body: some View {
        VStack(spacing: 12) {
            HStack {
                ScorePill(title: "MODE", value: "9×9")
                Spacer()
                ScorePill(title: "WINS", value: "\(wins)")
            }
            .padding(.horizontal)

            if !grid.isEmpty {
                VStack(spacing: 1) {
                    ForEach(0..<9, id: \.self) { r in
                        HStack(spacing: 1) {
                            ForEach(0..<9, id: \.self) { c in
                                let fixed = basePuzzle[r][c] != 0
                                let val = grid[r][c]
                                let isSel = selected?.r == r && selected?.c == c
                                let wrong = val != 0 && val != solution[r][c]
                                Text(val == 0 ? "" : "\(val)")
                                    .font(.headline.bold().monospacedDigit())
                                    .foregroundStyle(wrong ? .red : (fixed ? .primary : .blue))
                                    .frame(maxWidth: .infinity)
                                    .aspectRatio(1, contentMode: .fit)
                                    .background(isSel ? Color.blue.opacity(0.22) : ((r / 3 + c / 3) % 2 == 0 ? Color(.secondarySystemBackground) : Color(.tertiarySystemBackground)))
                                    .onTapGesture {
                                        if !fixed { selected = (r, c) }
                                    }
                            }
                        }
                    }
                }
                .padding(4)
                .background(Color.primary.opacity(0.2))
                .clipShape(RoundedRectangle(cornerRadius: 10))
                .padding(.horizontal)
            }

            if isSolved {
                Text("Sudoku Complete!")
                    .font(.headline)
                    .foregroundStyle(.green)
            }

            HStack(spacing: 6) {
                ForEach(1...9, id: \.self) { num in
                    Button("\(num)") {
                        enterNumber(num)
                    }
                    .font(.headline.bold())
                    .frame(maxWidth: .infinity, minHeight: 42)
                    .background(Color.mint.opacity(0.2))
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                }
            }
            .padding(.horizontal)
            .disabled(isSolved)

            HStack {
                Button("Erase") { enterNumber(0) }
                    .buttonStyle(.bordered)
                Button("Reset") { reset() }
                    .buttonStyle(.borderedProminent)
            }
        }
        .padding(.vertical, 8)
        .navigationTitle("Sudoku")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            if grid.isEmpty { reset() }
        }
    }

    private func reset() {
        grid = basePuzzle
        selected = nil
        isSolved = false
    }

    private func enterNumber(_ num: Int) {
        guard let sel = selected, basePuzzle[sel.r][sel.c] == 0 else { return }
        grid[sel.r][sel.c] = num
        if grid == solution && !isSolved {
            isSolved = true
            wins += 1
        }
    }
}
