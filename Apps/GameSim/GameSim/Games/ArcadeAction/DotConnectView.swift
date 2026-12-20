import SwiftUI

// MARK: - 11. Dot Connect (Flow Puzzle)

struct DotConnectView: View {
    private struct Pos: Hashable {
        let r: Int
        let c: Int
    }

    private struct Puzzle {
        let size: Int
        let pairs: [(color: Color, a: Pos, b: Pos)]
    }

    private let puzzles: [Puzzle] = [
        Puzzle(
            size: 5,
            pairs: [
                (.red, Pos(r: 0, c: 0), Pos(r: 4, c: 1)),
                (.blue, Pos(r: 0, c: 2), Pos(r: 3, c: 3)),
                (.green, Pos(r: 1, c: 1), Pos(r: 4, c: 4)),
                (.orange, Pos(r: 0, c: 4), Pos(r: 2, c: 2))
            ]
        ),
        Puzzle(
            size: 5,
            pairs: [
                (.purple, Pos(r: 0, c: 0), Pos(r: 2, c: 4)),
                (.teal, Pos(r: 1, c: 0), Pos(r: 4, c: 2)),
                (.pink, Pos(r: 0, c: 3), Pos(r: 4, c: 4)),
                (.yellow, Pos(r: 2, c: 1), Pos(r: 3, c: 3))
            ]
        ),
        Puzzle(
            size: 5,
            pairs: [
                (.red, Pos(r: 0, c: 1), Pos(r: 3, c: 4)),
                (.blue, Pos(r: 0, c: 4), Pos(r: 4, c: 0)),
                (.green, Pos(r: 1, c: 2), Pos(r: 4, c: 3)),
                (.orange, Pos(r: 2, c: 0), Pos(r: 3, c: 2))
            ]
        )
    ]

    @AppStorage("best_dotConnect") private var solvedCount = 0
    @State private var levelIndex = 0
    @State private var paths: [Int: [Pos]] = [:]
    @State private var activePair: Int? = nil
    @State private var isSolved = false

    private var puzzle: Puzzle { puzzles[levelIndex % puzzles.count] }

    var body: some View {
        VStack(spacing: 16) {
            HStack {
                ScorePill(title: "LEVEL", value: "\(levelIndex + 1)")
                ScorePill(title: "CONNECTED", value: "\(connectedPairs)/\(puzzle.pairs.count)")
                Spacer()
                ScorePill(title: "SOLVED", value: "\(solvedCount)")
            }
            .padding(.horizontal)

            Text(isSolved ? "All dots connected!" : "Select a colored dot, then tap adjacent cells to link its pair.")
                .font(.caption)
                .foregroundStyle(isSolved ? .green : .secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal)

            VStack(spacing: 6) {
                ForEach(0..<puzzle.size, id: \.self) { r in
                    HStack(spacing: 6) {
                        ForEach(0..<puzzle.size, id: \.self) { c in
                            let pos = Pos(r: r, c: c)
                            cellView(at: pos)
                        }
                    }
                }
            }
            .padding(12)
            .background(Color(.secondarySystemBackground))
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .padding(.horizontal)

            HStack(spacing: 12) {
                Button("Clear") {
                    paths = [:]
                    activePair = nil
                    isSolved = false
                }
                .buttonStyle(.bordered)
                .frame(maxWidth: .infinity)

                Button(isSolved ? "Next Puzzle" : "Skip") {
                    levelIndex += 1
                    paths = [:]
                    activePair = nil
                    isSolved = false
                }
                .buttonStyle(.borderedProminent)
                .frame(maxWidth: .infinity)
            }
            .padding(.horizontal)

            Spacer()
        }
        .padding(.vertical)
        .navigationTitle("Dot Connect")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var connectedPairs: Int {
        puzzle.pairs.indices.filter { idx in
            guard let path = paths[idx], let first = path.first, let last = path.last, path.count > 1 else {
                return false
            }
            let pair = puzzle.pairs[idx]
            return (first == pair.a && last == pair.b) || (first == pair.b && last == pair.a)
        }.count
    }

    @ViewBuilder
    private func cellView(at pos: Pos) -> some View {
        let endpointIdx = puzzle.pairs.firstIndex { $0.a == pos || $0.b == pos }
        let ownerIdx = endpointIdx ?? paths.first(where: { $0.value.contains(pos) })?.key

        ZStack {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(ownerIdx.map { puzzle.pairs[$0].color.opacity(endpointIdx != nil ? 0.95 : 0.45) } ?? Color(.tertiarySystemBackground))
                .aspectRatio(1, contentMode: .fit)

            if let idx = endpointIdx {
                Circle()
                    .fill(.white.opacity(0.9))
                    .frame(width: 18, height: 18)
                    .overlay(
                        Circle()
                            .stroke(activePair == idx ? Color.primary : Color.clear, lineWidth: 2)
                    )
            }
        }
        .onTapGesture {
            tapCell(pos)
        }
    }

    private func tapCell(_ pos: Pos) {
        guard !isSolved else { return }

        if let endIdx = puzzle.pairs.firstIndex(where: { $0.a == pos || $0.b == pos }) {
            if let active = activePair, active == endIdx, let current = paths[active],
               let last = current.last, abs(last.r - pos.r) + abs(last.c - pos.c) == 1,
               !current.contains(pos) {
                paths[active]?.append(pos)
                activePair = nil
                checkWin()
                return
            }
            activePair = endIdx
            paths[endIdx] = [pos]
            return
        }

        guard let active = activePair, var current = paths[active], let last = current.last else { return }
        let pair = puzzle.pairs[active]
        if current.count > 1 && (last == pair.a || last == pair.b) { return }
        guard abs(last.r - pos.r) + abs(last.c - pos.c) == 1 else { return }

        // Clear any other path occupying this cell
        for key in paths.keys where key != active {
            if paths[key]?.contains(pos) == true {
                paths[key] = nil
            }
        }

        if let existingIdx = current.firstIndex(of: pos) {
            current = Array(current.prefix(existingIdx + 1))
        } else {
            current.append(pos)
        }
        paths[active] = current
        checkWin()
    }

    private func checkWin() {
        if connectedPairs == puzzle.pairs.count {
            isSolved = true
            solvedCount += 1
        }
    }
}
