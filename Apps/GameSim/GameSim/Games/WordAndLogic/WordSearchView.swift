import SwiftUI

// MARK: - 29. Word Search

struct WordSearchView: View {
    private struct CellPos: Hashable { let r: Int; let c: Int }

    @AppStorage("wins_wordSearch") private var wins = 0
    @State private var grid: [[Character]] = []
    @State private var targetWords: [String] = []
    @State private var foundWords: Set<String> = []
    @State private var foundCells: Set<CellPos> = []
    @State private var startCell: CellPos? = nil

    private let size = 8
    private let wordSets = [
        ["SWIFT", "CODE", "APPLE", "GAME", "STAR"],
        ["OCEAN", "SHARK", "CORAL", "WHALE", "WAVE"],
        ["TIGER", "ZEBRA", "PANDA", "KOALA", "EAGLE"],
        ["PIZZA", "PASTA", "BREAD", "SALAD", "FRUIT"]
    ]

    var body: some View {
        VStack(spacing: 14) {
            HStack {
                ScorePill(title: "FOUND", value: "\(foundWords.count)/\(targetWords.count)")
                Spacer()
                ScorePill(title: "WINS", value: "\(wins)")
            }
            .padding(.horizontal)

            // Word list
            HStack(spacing: 8) {
                ForEach(targetWords, id: \.self) { w in
                    Text(w)
                        .font(.caption.bold())
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(foundWords.contains(w) ? Color.green.opacity(0.25) : Color(.secondarySystemBackground))
                        .strikethrough(foundWords.contains(w))
                        .clipShape(Capsule())
                }
            }

            Text("Tap first letter, then tap last letter of a word.")
                .font(.caption)
                .foregroundStyle(.secondary)

            if !grid.isEmpty {
                VStack(spacing: 4) {
                    ForEach(0..<size, id: \.self) { r in
                        HStack(spacing: 4) {
                            ForEach(0..<size, id: \.self) { c in
                                let pos = CellPos(r: r, c: c)
                                let isStart = startCell == pos
                                let isFound = foundCells.contains(pos)
                                Text(String(grid[r][c]))
                                    .font(.headline.bold())
                                    .frame(maxWidth: .infinity)
                                    .aspectRatio(1, contentMode: .fit)
                                    .background(isStart ? Color.blue.opacity(0.35) : (isFound ? Color.green.opacity(0.3) : Color(.secondarySystemBackground)))
                                    .clipShape(RoundedRectangle(cornerRadius: 8))
                                    .onTapGesture {
                                        tapCell(pos)
                                    }
                            }
                        }
                    }
                }
                .padding(.horizontal)
            }

            Spacer()

            Button("New Grid") {
                buildGrid()
            }
            .buttonStyle(.borderedProminent)
            .padding(.horizontal)
        }
        .padding(.vertical)
        .navigationTitle("Word Search")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            if grid.isEmpty { buildGrid() }
        }
    }

    private func buildGrid() {
        let words = wordSets.randomElement()!
        targetWords = words
        foundWords = []
        foundCells = []
        startCell = nil

        var g: [[Character?]] = Array(repeating: Array(repeating: nil, count: size), count: size)
        let dirs = [(0, 1), (1, 0), (1, 1)]
        for word in words {
            let chars = Array(word)
            for _ in 0..<80 {
                let d = dirs.randomElement()!
                let r = Int.random(in: 0..<size)
                let c = Int.random(in: 0..<size)
                let endR = r + d.0 * (chars.count - 1)
                let endC = c + d.1 * (chars.count - 1)
                guard (0..<size).contains(endR), (0..<size).contains(endC) else { continue }
                var fits = true
                for i in 0..<chars.count {
                    if let existing = g[r + d.0 * i][c + d.1 * i], existing != chars[i] {
                        fits = false; break
                    }
                }
                if fits {
                    for i in 0..<chars.count {
                        g[r + d.0 * i][c + d.1 * i] = chars[i]
                    }
                    break
                }
            }
        }
        let alphabet = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ")
        grid = g.map { row in row.map { $0 ?? alphabet.randomElement()! } }
    }

    private func tapCell(_ pos: CellPos) {
        guard let start = startCell else {
            startCell = pos
            return
        }
        defer { startCell = nil }
        let dr = pos.r - start.r
        let dc = pos.c - start.c
        let steps = max(abs(dr), abs(dc))
        guard steps > 0, (dr == 0 || dc == 0 || abs(dr) == abs(dc)) else { return }

        let sr = dr == 0 ? 0 : dr / abs(dr)
        let sc = dc == 0 ? 0 : dc / abs(dc)
        var chars: [Character] = []
        var cells: [CellPos] = []
        for i in 0...steps {
            let r = start.r + sr * i, c = start.c + sc * i
            chars.append(grid[r][c])
            cells.append(CellPos(r: r, c: c))
        }
        let forward = String(chars)
        let backward = String(chars.reversed())
        if let match = targetWords.first(where: { ($0 == forward || $0 == backward) && !foundWords.contains($0) }) {
            foundWords.insert(match)
            foundCells.formUnion(cells)
            if foundWords.count == targetWords.count {
                wins += 1
            }
        }
    }
}
