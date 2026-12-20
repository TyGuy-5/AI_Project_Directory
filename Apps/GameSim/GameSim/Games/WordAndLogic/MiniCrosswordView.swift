import SwiftUI

// MARK: - 32. Mini Crossword

struct MiniCrosswordView: View {
    private struct Puzzle {
        let solution: [[Character]] // '#' for black square
        let acrossClues: [String]
        let downClues: [String]
    }

    private let puzzles: [Puzzle] = [
        Puzzle(
            solution: [
                Array("STAR#"),
                Array("TREE#"),
                Array("ART#S"),
                Array("#RAIN"),
                Array("#ENDS")
            ],
            acrossClues: ["1. Night sky light", "2. Forest giant", "3. Museum work", "4. Storm drops", "5. Finishes"],
            downClues: ["1. Night sky light / ...", "2. ... / ..."]
        ),
        Puzzle(
            solution: [
                Array("CAKE#"),
                Array("AREA#"),
                Array("TORN#"),
                Array("#REED"),
                Array("#ENDS")
            ],
            acrossClues: ["1. Birthday dessert", "2. Region or zone", "3. Ripped", "4. Marsh plant", "5. Stops"],
            downClues: ["Col 1: Cat...", "Col 2: Are..."]
        )
    ]

    @AppStorage("wins_crossword") private var solved = 0
    @State private var puzzleIdx = 0
    @State private var entries: [[String]] = Array(repeating: Array(repeating: "", count: 5), count: 5)
    @State private var selected: (r: Int, c: Int)? = (0, 0)
    @State private var isSolved = false

    private var puzzle: Puzzle { puzzles[puzzleIdx % puzzles.count] }
    private let keys = ["QWERTYUIOP", "ASDFGHJKL", "ZXCVBNM"]

    var body: some View {
        VStack(spacing: 12) {
            HStack {
                ScorePill(title: "PUZZLE", value: "#\(puzzleIdx + 1)")
                Spacer()
                ScorePill(title: "SOLVED", value: "\(solved)")
            }
            .padding(.horizontal)

            VStack(spacing: 4) {
                ForEach(0..<5, id: \.self) { r in
                    HStack(spacing: 4) {
                        ForEach(0..<5, id: \.self) { c in
                            let sol = puzzle.solution[r][c]
                            if sol == "#" {
                                Rectangle().fill(Color.primary).frame(width: 46, height: 46)
                            } else {
                                let isSel = selected?.r == r && selected?.c == c
                                Text(entries[r][c])
                                    .font(.title3.bold())
                                    .frame(width: 46, height: 46)
                                    .background(isSel ? Color.blue.opacity(0.25) : Color(.secondarySystemBackground))
                                    .overlay(RoundedRectangle(cornerRadius: 6).stroke(isSel ? Color.blue : Color.clear, lineWidth: 2))
                                    .clipShape(RoundedRectangle(cornerRadius: 6))
                                    .onTapGesture {
                                        selected = (r, c)
                                    }
                            }
                        }
                    }
                }
            }

            VStack(alignment: .leading, spacing: 3) {
                ForEach(puzzle.acrossClues, id: \.self) { clue in
                    Text(clue).font(.caption)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal)

            if isSolved {
                Text("Crossword Solved!")
                    .font(.headline)
                    .foregroundStyle(.green)
            }

            VStack(spacing: 4) {
                ForEach(keys, id: \.self) { row in
                    HStack(spacing: 4) {
                        ForEach(Array(row), id: \.self) { ch in
                            Button(String(ch)) {
                                enterChar(String(ch))
                            }
                            .font(.subheadline.bold())
                            .frame(maxWidth: .infinity, minHeight: 34)
                            .background(Color(.secondarySystemBackground))
                            .clipShape(RoundedRectangle(cornerRadius: 6))
                        }
                    }
                }
            }
            .padding(.horizontal, 8)

            HStack {
                Button("Reveal Letter") { revealOne() }
                    .buttonStyle(.bordered)
                Button("Next Puzzle") {
                    puzzleIdx += 1
                    resetGrid()
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .padding(.vertical, 8)
        .navigationTitle("Mini Crossword")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func enterChar(_ ch: String) {
        guard let sel = selected, puzzle.solution[sel.r][sel.c] != "#" else { return }
        entries[sel.r][sel.c] = ch
        advanceSelection(from: sel)
        checkSolved()
    }

    private func advanceSelection(from pos: (r: Int, c: Int)) {
        var nr = pos.r, nc = pos.c + 1
        while nr < 5 {
            while nc < 5 {
                if puzzle.solution[nr][nc] != "#" {
                    selected = (nr, nc)
                    return
                }
                nc += 1
            }
            nr += 1; nc = 0
        }
    }

    private func revealOne() {
        for r in 0..<5 {
            for c in 0..<5 where puzzle.solution[r][c] != "#" && entries[r][c] != String(puzzle.solution[r][c]) {
                entries[r][c] = String(puzzle.solution[r][c])
                checkSolved()
                return
            }
        }
    }

    private func checkSolved() {
        for r in 0..<5 {
            for c in 0..<5 where puzzle.solution[r][c] != "#" {
                if entries[r][c] != String(puzzle.solution[r][c]) { return }
            }
        }
        if !isSolved {
            isSolved = true
            solved += 1
        }
    }

    private func resetGrid() {
        entries = Array(repeating: Array(repeating: "", count: 5), count: 5)
        selected = (0, 0)
        isSolved = false
    }
}
