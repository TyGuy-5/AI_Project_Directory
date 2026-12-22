import SwiftUI

// MARK: - 21. Checkers

struct CheckersView: View {
    private enum Piece: Equatable {
        case empty
        case red(king: Bool)
        case black(king: Bool)

        var isRed: Bool {
            if case .red = self { return true }
            return false
        }

        var isBlack: Bool {
            if case .black = self { return true }
            return false
        }

        var isKing: Bool {
            switch self {
            case .red(let k), .black(let k): return k
            case .empty: return false
            }
        }
    }

    private struct Move {
        let fromR: Int, fromC: Int, toR: Int, toC: Int
        let captured: (Int, Int)?
    }

    @AppStorage("wins_checkers") private var wins = 0
    @State private var board: [[Piece]] = []
    @State private var selected: (r: Int, c: Int)? = nil
    @State private var playerTurn = true
    @State private var statusText = "Your Turn (Red)"
    @State private var isOver = false

    var body: some View {
        VStack(spacing: 16) {
            HStack {
                ScorePill(title: "RED", value: "\(countPieces(red: true))")
                ScorePill(title: "BLACK", value: "\(countPieces(red: false))")
                Spacer()
                ScorePill(title: "WINS", value: "\(wins)")
            }
            .padding(.horizontal)

            Text(statusText)
                .font(.headline)

            if !board.isEmpty {
                let validMoves = allMoves(forRed: true)
                let selectedTargets = selected.map { sel in
                    validMoves.filter { $0.fromR == sel.r && $0.fromC == sel.c }
                } ?? []

                VStack(spacing: 2) {
                    ForEach(0..<8, id: \.self) { r in
                        HStack(spacing: 2) {
                            ForEach(0..<8, id: \.self) { c in
                                let dark = (r + c) % 2 == 1
                                let isSel = selected?.r == r && selected?.c == c
                                let isTarget = selectedTargets.contains { $0.toR == r && $0.toC == c }

                                ZStack {
                                    Rectangle()
                                        .fill(dark ? Color.brown.opacity(0.75) : Color(.secondarySystemBackground))
                                        .aspectRatio(1, contentMode: .fit)

                                    if isSel {
                                        Rectangle().stroke(.yellow, lineWidth: 3)
                                    } else if isTarget {
                                        Circle().fill(.green.opacity(0.6)).frame(width: 14, height: 14)
                                    }

                                    pieceView(board[r][c])
                                }
                                .onTapGesture {
                                    tapSquare(r: r, c: c)
                                }
                            }
                        }
                    }
                }
                .padding(8)
                .background(Color(.tertiarySystemBackground))
                .clipShape(RoundedRectangle(cornerRadius: 14))
                .padding(.horizontal)
            }

            Spacer()

            Button("New Match") {
                resetBoard()
            }
            .buttonStyle(.borderedProminent)
            .padding(.horizontal)
        }
        .padding(.vertical)
        .navigationTitle("Checkers")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            if board.isEmpty { resetBoard() }
        }
    }

    @ViewBuilder
    private func pieceView(_ piece: Piece) -> some View {
        switch piece {
        case .empty:
            EmptyView()
        case .red(let king):
            Circle()
                .fill(.red)
                .padding(5)
                .overlay(king ? Image(systemName: "crown.fill").font(.caption2).foregroundStyle(.yellow) : nil)
        case .black(let king):
            Circle()
                .fill(.black)
                .padding(5)
                .overlay(king ? Image(systemName: "crown.fill").font(.caption2).foregroundStyle(.yellow) : nil)
        }
    }

    private func countPieces(red: Bool) -> Int {
        board.flatMap { $0 }.filter { red ? $0.isRed : $0.isBlack }.count
    }

    private func resetBoard() {
        var b = Array(repeating: Array(repeating: Piece.empty, count: 8), count: 8)
        for r in 0..<3 {
            for c in 0..<8 where (r + c) % 2 == 1 {
                b[r][c] = .black(king: false)
            }
        }
        for r in 5..<8 {
            for c in 0..<8 where (r + c) % 2 == 1 {
                b[r][c] = .red(king: false)
            }
        }
        board = b
        selected = nil
        playerTurn = true
        isOver = false
        statusText = "Your Turn (Red)"
    }

    private func allMoves(forRed: Bool) -> [Move] {
        var jumps: [Move] = []
        var steps: [Move] = []

        for r in 0..<8 {
            for c in 0..<8 {
                let p = board[r][c]
                guard (forRed && p.isRed) || (!forRed && p.isBlack) else { continue }
                let rowDirs: [Int] = p.isKing ? [-1, 1] : (forRed ? [-1] : [1])
                for dr in rowDirs {
                    for dc in [-1, 1] {
                        let nr = r + dr, nc = c + dc
                        if (0..<8).contains(nr), (0..<8).contains(nc), board[nr][nc] == .empty {
                            steps.append(Move(fromR: r, fromC: c, toR: nr, toC: nc, captured: nil))
                        }
                        let jr = r + dr * 2, jc = c + dc * 2
                        if (0..<8).contains(jr), (0..<8).contains(jc), board[jr][jc] == .empty {
                            let mid = board[nr][nc]
                            if (forRed && mid.isBlack) || (!forRed && mid.isRed) {
                                jumps.append(Move(fromR: r, fromC: c, toR: jr, toC: jc, captured: (nr, nc)))
                            }
                        }
                    }
                }
            }
        }
        return jumps.isEmpty ? steps : jumps
    }

    private func applyMove(_ move: Move) {
        var p = board[move.fromR][move.fromC]
        board[move.fromR][move.fromC] = .empty
        if let cap = move.captured {
            board[cap.0][cap.1] = .empty
        }
        if case .red(let k) = p, move.toR == 0 { p = .red(king: true || k) }
        if case .black(let k) = p, move.toR == 7 { p = .black(king: true || k) }
        board[move.toR][move.toC] = p
    }

    private func tapSquare(r: Int, c: Int) {
        guard playerTurn, !isOver else { return }
        let moves = allMoves(forRed: true)
        if let sel = selected, let move = moves.first(where: { $0.fromR == sel.r && $0.fromC == sel.c && $0.toR == r && $0.toC == c }) {
            applyMove(move)
            selected = nil
            if allMoves(forRed: false).isEmpty || countPieces(red: false) == 0 {
                isOver = true
                wins += 1
                statusText = "You Win!"
                return
            }
            playerTurn = false
            statusText = "Bot thinking..."
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                botMove()
            }
        } else if board[r][c].isRed {
            selected = (r, c)
        } else {
            selected = nil
        }
    }

    private func botMove() {
        guard !isOver else { return }
        let moves = allMoves(forRed: false)
        guard let pick = moves.randomElement() else {
            isOver = true
            wins += 1
            statusText = "You Win!"
            return
        }
        applyMove(pick)
        if allMoves(forRed: true).isEmpty || countPieces(red: true) == 0 {
            isOver = true
            statusText = "Bot Wins!"
            return
        }
        playerTurn = true
        statusText = "Your Turn (Red)"
    }
}
