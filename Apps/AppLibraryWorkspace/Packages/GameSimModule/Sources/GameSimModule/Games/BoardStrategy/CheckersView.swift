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

    private struct Move: Equatable {
        let fromR: Int, fromC: Int, toR: Int, toC: Int
        let capturedR: Int?
        let capturedC: Int?
        var isJump: Bool { capturedR != nil }
    }

    @AppStorage("wins_checkers") private var wins = 0
    @State private var board: [[Piece]] = []
    @State private var selected: (r: Int, c: Int)? = nil
    @State private var lockedJumpPiece: (r: Int, c: Int)? = nil
    @State private var playerTurn = true
    @State private var matchGen = 0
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
                let validMoves = currentPlayerMoves()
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
                                let mustJumpHere = playerTurn && !isOver && validMoves.contains { $0.isJump && $0.fromR == r && $0.fromC == c }

                                ZStack {
                                    Rectangle()
                                        .fill(dark ? Color.brown.opacity(0.75) : Color(.secondarySystemBackground))
                                        .aspectRatio(1, contentMode: .fit)
                                    if isSel {
                                        Rectangle().stroke(.yellow, lineWidth: 3)
                                    } else if mustJumpHere {
                                        Rectangle().stroke(.orange.opacity(0.85), lineWidth: 2)
                                    }
                                    if isTarget {
                                        Circle().fill(.green.opacity(0.65)).frame(width: 14, height: 14)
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
        matchGen &+= 1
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
        lockedJumpPiece = nil
        playerTurn = true
        isOver = false
        statusText = "Your Turn (Red)"
    }

    private func currentPlayerMoves() -> [Move] {
        if let lock = lockedJumpPiece {
            return jumpsFrom(r: lock.r, c: lock.c, forRed: true, on: board)
        }
        return allMoves(forRed: true, on: board)
    }

    private func jumpsFrom(r: Int, c: Int, forRed: Bool, on b: [[Piece]]) -> [Move] {
        let p = b[r][c]
        guard (forRed && p.isRed) || (!forRed && p.isBlack) else { return [] }
        let rowDirs: [Int] = p.isKing ? [-1, 1] : (forRed ? [-1] : [1])
        var jumps: [Move] = []
        for dr in rowDirs {
            for dc in [-1, 1] {
                let nr = r + dr, nc = c + dc
                let jr = r + dr * 2, jc = c + dc * 2
                if (0..<8).contains(jr), (0..<8).contains(jc), b[jr][jc] == .empty {
                    let mid = b[nr][nc]
                    if (forRed && mid.isBlack) || (!forRed && mid.isRed) {
                        jumps.append(Move(fromR: r, fromC: c, toR: jr, toC: jc, capturedR: nr, capturedC: nc))
                    }
                }
            }
        }
        return jumps
    }

    private func allMoves(forRed: Bool, on b: [[Piece]]) -> [Move] {
        var jumps: [Move] = []
        var steps: [Move] = []
        for r in 0..<8 {
            for c in 0..<8 {
                let p = b[r][c]
                guard (forRed && p.isRed) || (!forRed && p.isBlack) else { continue }
                let pieceJumps = jumpsFrom(r: r, c: c, forRed: forRed, on: b)
                jumps.append(contentsOf: pieceJumps)
                if jumps.isEmpty {
                    let rowDirs: [Int] = p.isKing ? [-1, 1] : (forRed ? [-1] : [1])
                    for dr in rowDirs {
                        for dc in [-1, 1] {
                            let nr = r + dr, nc = c + dc
                            if (0..<8).contains(nr), (0..<8).contains(nc), b[nr][nc] == .empty {
                                steps.append(Move(fromR: r, fromC: c, toR: nr, toC: nc, capturedR: nil, capturedC: nil))
                            }
                        }
                    }
                }
            }
        }
        return jumps.isEmpty ? steps : jumps
    }

    /// Applies a single move onto `b` and returns `true` if the moving piece was newly crowned.
    @discardableResult
    private func applyMove(_ move: Move, on b: inout [[Piece]]) -> Bool {
        var p = b[move.fromR][move.fromC]
        let wasKing = p.isKing
        b[move.fromR][move.fromC] = .empty
        if let cr = move.capturedR, let cc = move.capturedC {
            b[cr][cc] = .empty
        }
        if case .red = p, move.toR == 0 { p = .red(king: true) }
        if case .black = p, move.toR == 7 { p = .black(king: true) }
        b[move.toR][move.toC] = p
        return !wasKing && p.isKing
    }

    private func tapSquare(r: Int, c: Int) {
        guard playerTurn, !isOver else { return }
        let moves = currentPlayerMoves()
        if let sel = selected,
           let move = moves.first(where: { $0.fromR == sel.r && $0.fromC == sel.c && $0.toR == r && $0.toC == c }) {
            let newlyCrowned = applyMove(move, on: &board)

            // Check for mandatory multi-jump continuation (crowning ends the chain).
            if move.isJump && !newlyCrowned {
                let nextJumps = jumpsFrom(r: move.toR, c: move.toC, forRed: true, on: board)
                if !nextJumps.isEmpty {
                    lockedJumpPiece = (move.toR, move.toC)
                    selected = (move.toR, move.toC)
                    statusText = "Multi-Jump! Continue capturing"
                    return
                }
            }

            lockedJumpPiece = nil
            selected = nil
            if allMoves(forRed: false, on: board).isEmpty || countPieces(red: false) == 0 {
                isOver = true
                wins += 1
                statusText = "You Win!"
                return
            }
            playerTurn = false
            let gen = matchGen
            statusText = "Bot thinking..."
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) {
                startBotTurn(gen: gen)
            }
        } else if lockedJumpPiece == nil && board[r][c].isRed {
            if moves.contains(where: { $0.fromR == r && $0.fromC == c }) {
                selected = (r, c)
            } else {
                selected = nil
                statusText = "Jump required! Select a highlighted piece"
            }
        } else if lockedJumpPiece == nil {
            selected = nil
        }
    }

    // MARK: - Multi-Jump Tactical Bot

    private func startBotTurn(gen: Int) {
        guard !isOver, gen == matchGen else { return }
        let sequences = allBotTurnSequences(on: board)
        guard !sequences.isEmpty else {
            isOver = true
            wins += 1
            statusText = "You Win!"
            return
        }
        let scored = sequences.map { seq in (seq: seq, score: scoreBotSequence(seq, on: board)) }
        let bestScore = scored.map(\.score).max() ?? 0
        guard let chosen = scored.filter({ $0.score == bestScore }).randomElement()?.seq else { return }
        executeBotSequence(chosen, index: 0, gen: gen)
    }

    private func executeBotSequence(_ seq: [Move], index: Int, gen: Int) {
        guard !isOver, gen == matchGen, index < seq.count else { return }
        applyMove(seq[index], on: &board)
        if index + 1 < seq.count {
            statusText = "Bot multi-jump (\(index + 2)/\(seq.count))..."
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.32) {
                executeBotSequence(seq, index: index + 1, gen: gen)
            }
        } else {
            if allMoves(forRed: true, on: board).isEmpty || countPieces(red: true) == 0 {
                isOver = true
                statusText = "Bot Wins!"
                return
            }
            playerTurn = true
            let playerHasJump = allMoves(forRed: true, on: board).contains(where: \.isJump)
            statusText = playerHasJump ? "Your Turn — Jump required!" : "Your Turn (Red)"
        }
    }

    private func allBotTurnSequences(on b: [[Piece]]) -> [[Move]] {
        let initial = allMoves(forRed: false, on: b)
        guard !initial.isEmpty else { return [] }
        if !initial[0].isJump {
            return initial.map { [$0] }
        }
        var results: [[Move]] = []
        for move in initial {
            var nextBoard = b
            let crowned = applyMove(move, on: &nextBoard)
            expandBotJumps(prefix: [move], r: move.toR, c: move.toC, crowned: crowned, on: nextBoard, out: &results)
        }
        return results
    }

    private func expandBotJumps(prefix: [Move], r: Int, c: Int, crowned: Bool, on b: [[Piece]], out: inout [[Move]]) {
        if crowned {
            out.append(prefix)
            return
        }
        let next = jumpsFrom(r: r, c: c, forRed: false, on: b)
        if next.isEmpty {
            out.append(prefix)
            return
        }
        for move in next {
            var nextBoard = b
            let didCrown = applyMove(move, on: &nextBoard)
            expandBotJumps(prefix: prefix + [move], r: move.toR, c: move.toC, crowned: didCrown, on: nextBoard, out: &out)
        }
    }

    private func scoreBotSequence(_ seq: [Move], on startBoard: [[Piece]]) -> Int {
        var b = startBoard
        var score = 0
        for move in seq {
            if let cr = move.capturedR, let cc = move.capturedC {
                score += b[cr][cc].isKing ? 16 : 10
            }
            if applyMove(move, on: &b) {
                score += 9
            }
        }
        let playerReply = allMoves(forRed: true, on: b)
        if playerReply.contains(where: \.isJump) {
            score -= 8
        }
        if let last = seq.last {
            if last.toC == 0 || last.toC == 7 { score += 2 }
            if (2...5).contains(last.toC) { score += 1 }
        }
        return score
    }
}
