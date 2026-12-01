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

// MARK: - 22. Reversi (Othello)

struct ReversiView: View {
    @AppStorage("wins_reversi") private var wins = 0
    @State private var board: [[Int]] = [] // 0 empty, 1 player (black), 2 bot (white)
    @State private var isOver = false
    @State private var statusText = "Your Turn (Black)"

    private let dirs = [(-1,-1),(-1,0),(-1,1),(0,-1),(0,1),(1,-1),(1,0),(1,1)]

    var body: some View {
        VStack(spacing: 16) {
            HStack {
                ScorePill(title: "YOU", value: "\(count(1))")
                ScorePill(title: "BOT", value: "\(count(2))")
                Spacer()
                ScorePill(title: "WINS", value: "\(wins)")
            }
            .padding(.horizontal)

            Text(statusText)
                .font(.headline)

            if !board.isEmpty {
                let legal = legalMoves(for: 1)
                VStack(spacing: 3) {
                    ForEach(0..<8, id: \.self) { r in
                        HStack(spacing: 3) {
                            ForEach(0..<8, id: \.self) { c in
                                let val = board[r][c]
                                let canPlace = legal.contains { $0.0 == r && $0.1 == c }
                                ZStack {
                                    RoundedRectangle(cornerRadius: 4)
                                        .fill(Color.green.opacity(0.75))
                                        .aspectRatio(1, contentMode: .fit)

                                    if val == 1 {
                                        Circle().fill(.black).padding(4)
                                    } else if val == 2 {
                                        Circle().fill(.white).padding(4)
                                    } else if canPlace {
                                        Circle().stroke(.yellow.opacity(0.8), lineWidth: 2).padding(10)
                                    }
                                }
                                .onTapGesture {
                                    tap(r: r, c: c)
                                }
                            }
                        }
                    }
                }
                .padding(8)
                .background(Color.green.opacity(0.9))
                .clipShape(RoundedRectangle(cornerRadius: 14))
                .padding(.horizontal)
            }

            Spacer()

            Button("New Game") {
                reset()
            }
            .buttonStyle(.borderedProminent)
            .padding(.horizontal)
        }
        .padding(.vertical)
        .navigationTitle("Reversi")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            if board.isEmpty { reset() }
        }
    }

    private func count(_ p: Int) -> Int {
        board.flatMap { $0 }.filter { $0 == p }.count
    }

    private func reset() {
        var b = Array(repeating: Array(repeating: 0, count: 8), count: 8)
        b[3][3] = 2; b[4][4] = 2
        b[3][4] = 1; b[4][3] = 1
        board = b
        isOver = false
        statusText = "Your Turn (Black)"
    }

    private func flips(r: Int, c: Int, player: Int) -> [(Int, Int)] {
        guard board[r][c] == 0 else { return [] }
        let opp = player == 1 ? 2 : 1
        var total: [(Int, Int)] = []
        for (dr, dc) in dirs {
            var line: [(Int, Int)] = []
            var nr = r + dr, nc = c + dc
            while (0..<8).contains(nr), (0..<8).contains(nc), board[nr][nc] == opp {
                line.append((nr, nc))
                nr += dr; nc += dc
            }
            if !line.isEmpty, (0..<8).contains(nr), (0..<8).contains(nc), board[nr][nc] == player {
                total.append(contentsOf: line)
            }
        }
        return total
    }

    private func legalMoves(for player: Int) -> [(Int, Int)] {
        var res: [(Int, Int)] = []
        for r in 0..<8 {
            for c in 0..<8 where !flips(r: r, c: c, player: player).isEmpty {
                res.append((r, c))
            }
        }
        return res
    }

    private func place(r: Int, c: Int, player: Int) {
        let toFlip = flips(r: r, c: c, player: player)
        board[r][c] = player
        for (fr, fc) in toFlip {
            board[fr][fc] = player
        }
    }

    private func tap(r: Int, c: Int) {
        guard !isOver, !flips(r: r, c: c, player: 1).isEmpty else { return }
        place(r: r, c: c, player: 1)
        advanceTurn()
    }

    private func advanceTurn() {
        let botMoves = legalMoves(for: 2)
        if !botMoves.isEmpty {
            statusText = "Bot thinking..."
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                let best = botMoves.max {
                    flips(r: $0.0, c: $0.1, player: 2).count < flips(r: $1.0, c: $1.1, player: 2).count
                }!
                place(r: best.0, c: best.1, player: 2)
                if legalMoves(for: 1).isEmpty {
                    if legalMoves(for: 2).isEmpty { finishGame() }
                    else { advanceTurn() }
                } else {
                    statusText = "Your Turn (Black)"
                }
            }
        } else if legalMoves(for: 1).isEmpty {
            finishGame()
        } else {
            statusText = "Bot has no moves — Your Turn!"
        }
    }

    private func finishGame() {
        isOver = true
        let p1 = count(1), p2 = count(2)
        if p1 > p2 {
            wins += 1
            statusText = "You Win \(p1)–\(p2)!"
        } else if p2 > p1 {
            statusText = "Bot Wins \(p2)–\(p1)"
        } else {
            statusText = "Tie Game \(p1)–\(p2)!"
        }
    }
}

// MARK: - 23. Connect Four

struct ConnectFourView: View {
    @AppStorage("wins_connectFour") private var wins = 0
    @State private var board: [[Int]] = Array(repeating: Array(repeating: 0, count: 7), count: 6)
    @State private var isOver = false
    @State private var statusText = "Your Turn (Red)"

    var body: some View {
        VStack(spacing: 18) {
            HStack {
                ScorePill(title: "MODE", value: "vs Bot")
                Spacer()
                ScorePill(title: "WINS", value: "\(wins)")
            }
            .padding(.horizontal)

            Text(statusText)
                .font(.headline)

            VStack(spacing: 6) {
                ForEach(0..<6, id: \.self) { r in
                    HStack(spacing: 6) {
                        ForEach(0..<7, id: \.self) { c in
                            let val = board[r][c]
                            Circle()
                                .fill(val == 1 ? .red : (val == 2 ? .yellow : Color(.systemBackground)))
                                .aspectRatio(1, contentMode: .fit)
                                .onTapGesture {
                                    dropInColumn(c)
                                }
                        }
                    }
                }
            }
            .padding(12)
            .background(Color.blue)
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .padding(.horizontal)

            Spacer()

            Button("New Game") {
                board = Array(repeating: Array(repeating: 0, count: 7), count: 6)
                isOver = false
                statusText = "Your Turn (Red)"
            }
            .buttonStyle(.borderedProminent)
            .padding(.horizontal)
        }
        .padding(.vertical)
        .navigationTitle("Connect Four")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func dropRow(in col: Int) -> Int? {
        for r in (0..<6).reversed() where board[r][col] == 0 {
            return r
        }
        return nil
    }

    private func dropInColumn(_ col: Int) {
        guard !isOver, let r = dropRow(in: col) else { return }
        board[r][col] = 1
        if checkWin(player: 1) {
            isOver = true
            wins += 1
            statusText = "You Win!"
            return
        }
        if isFull() {
            isOver = true
            statusText = "Draw!"
            return
        }
        statusText = "Bot thinking..."
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
            botTurn()
        }
    }

    private func botTurn() {
        guard !isOver else { return }
        let validCols = (0..<7).filter { dropRow(in: $0) != nil }
        guard !validCols.isEmpty else { return }

        // Check winning or blocking move
        let chosen = validCols.first { c in
            guard let r = dropRow(in: c) else { return false }
            board[r][c] = 2
            let win = checkWin(player: 2)
            board[r][c] = 0
            return win
        } ?? validCols.first { c in
            guard let r = dropRow(in: c) else { return false }
            board[r][c] = 1
            let block = checkWin(player: 1)
            board[r][c] = 0
            return block
        } ?? validCols.randomElement()!

        if let r = dropRow(in: chosen) {
            board[r][chosen] = 2
        }
        if checkWin(player: 2) {
            isOver = true
            statusText = "Bot Wins!"
        } else if isFull() {
            isOver = true
            statusText = "Draw!"
        } else {
            statusText = "Your Turn (Red)"
        }
    }

    private func isFull() -> Bool {
        board[0].allSatisfy { $0 != 0 }
    }

    private func checkWin(player: Int) -> Bool {
        let dirs = [(0,1),(1,0),(1,1),(1,-1)]
        for r in 0..<6 {
            for c in 0..<7 where board[r][c] == player {
                for (dr, dc) in dirs {
                    var ok = true
                    for step in 1..<4 {
                        let nr = r + dr * step, nc = c + dc * step
                        if !(0..<6).contains(nr) || !(0..<7).contains(nc) || board[nr][nc] != player {
                            ok = false
                            break
                        }
                    }
                    if ok { return true }
                }
            }
        }
        return false
    }
}

// MARK: - 24. Gomoku (Five in a Row)

struct GomokuView: View {
    @AppStorage("wins_gomoku") private var wins = 0
    @State private var board: [[Int]] = Array(repeating: Array(repeating: 0, count: 11), count: 11)
    @State private var isOver = false
    @State private var statusText = "Your Turn (Black)"

    var body: some View {
        VStack(spacing: 14) {
            HStack {
                ScorePill(title: "GOAL", value: "5 in a Row")
                Spacer()
                ScorePill(title: "WINS", value: "\(wins)")
            }
            .padding(.horizontal)

            Text(statusText)
                .font(.headline)

            VStack(spacing: 2) {
                ForEach(0..<11, id: \.self) { r in
                    HStack(spacing: 2) {
                        ForEach(0..<11, id: \.self) { c in
                            let val = board[r][c]
                            ZStack {
                                Rectangle()
                                    .fill(Color.orange.opacity(0.28))
                                    .aspectRatio(1, contentMode: .fit)
                                if val == 1 {
                                    Circle().fill(.black).padding(3)
                                } else if val == 2 {
                                    Circle().fill(.white).padding(3)
                                }
                            }
                            .onTapGesture {
                                tap(r: r, c: c)
                            }
                        }
                    }
                }
            }
            .padding(8)
            .background(Color.orange.opacity(0.45))
            .clipShape(RoundedRectangle(cornerRadius: 14))
            .padding(.horizontal)

            Spacer()

            Button("New Game") {
                board = Array(repeating: Array(repeating: 0, count: 11), count: 11)
                isOver = false
                statusText = "Your Turn (Black)"
            }
            .buttonStyle(.borderedProminent)
            .padding(.horizontal)
        }
        .padding(.vertical)
        .navigationTitle("Gomoku")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func tap(r: Int, c: Int) {
        guard !isOver, board[r][c] == 0 else { return }
        board[r][c] = 1
        if checkFive(player: 1) {
            isOver = true
            wins += 1
            statusText = "You Win!"
            return
        }
        statusText = "Bot thinking..."
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
            botTurn()
        }
    }

    private func botTurn() {
        guard !isOver else { return }
        var candidates: [(Int, Int)] = []
        for r in 0..<11 {
            for c in 0..<11 where board[r][c] == 0 {
                // Prefer near existing stones
                let near = (-1...1).contains { dr in
                    (-1...1).contains { dc in
                        let nr = r + dr, nc = c + dc
                        return (0..<11).contains(nr) && (0..<11).contains(nc) && board[nr][nc] != 0
                    }
                }
                if near { candidates.append((r, c)) }
            }
        }
        let pick = candidates.first(where: { r, c in
            board[r][c] = 2
            let win = checkFive(player: 2)
            board[r][c] = 0
            return win
        }) ?? candidates.first(where: { r, c in
            board[r][c] = 1
            let block = checkFive(player: 1)
            board[r][c] = 0
            return block
        }) ?? candidates.randomElement() ?? (5, 5)

        board[pick.0][pick.1] = 2
        if checkFive(player: 2) {
            isOver = true
            statusText = "Bot Wins!"
        } else {
            statusText = "Your Turn (Black)"
        }
    }

    private func checkFive(player: Int) -> Bool {
        let dirs = [(0,1),(1,0),(1,1),(1,-1)]
        for r in 0..<11 {
            for c in 0..<11 where board[r][c] == player {
                for (dr, dc) in dirs {
                    var ok = true
                    for step in 1..<5 {
                        let nr = r + dr * step, nc = c + dc * step
                        if !(0..<11).contains(nr) || !(0..<11).contains(nc) || board[nr][nc] != player {
                            ok = false; break
                        }
                    }
                    if ok { return true }
                }
            }
        }
        return false
    }
}

// MARK: - 25. Dots & Boxes

struct DotsAndBoxesView: View {
    @AppStorage("wins_dotsAndBoxes") private var wins = 0
    @State private var hLines = Array(repeating: Array(repeating: false, count: 4), count: 5)
    @State private var vLines = Array(repeating: Array(repeating: false, count: 5), count: 4)
    @State private var boxes = Array(repeating: Array(repeating: 0, count: 4), count: 4)
    @State private var isOver = false
    @State private var statusText = "Your Turn — Tap an edge"

    var body: some View {
        VStack(spacing: 16) {
            HStack {
                ScorePill(title: "YOU", value: "\(boxCount(1))")
                ScorePill(title: "BOT", value: "\(boxCount(2))")
                Spacer()
                ScorePill(title: "WINS", value: "\(wins)")
            }
            .padding(.horizontal)

            Text(statusText)
                .font(.headline)

            VStack(spacing: 0) {
                ForEach(0..<4, id: \.self) { r in
                    dotRow(r: r)
                    boxRow(r: r)
                }
                dotRow(r: 4)
            }
            .padding()
            .background(Color(.secondarySystemBackground))
            .clipShape(RoundedRectangle(cornerRadius: 18))
            .padding(.horizontal)

            Spacer()

            Button("New Game") {
                reset()
            }
            .buttonStyle(.borderedProminent)
            .padding(.horizontal)
        }
        .padding(.vertical)
        .navigationTitle("Dots & Boxes")
        .navigationBarTitleDisplayMode(.inline)
    }

    @ViewBuilder
    private func dotRow(r: Int) -> some View {
        HStack(spacing: 0) {
            ForEach(0..<4, id: \.self) { c in
                Circle().fill(.primary).frame(width: 12, height: 12)
                Rectangle()
                    .fill(hLines[r][c] ? Color.blue : Color.secondary.opacity(0.22))
                    .frame(height: 10)
                    .frame(maxWidth: .infinity)
                    .contentShape(Rectangle().inset(by: -8))
                    .onTapGesture {
                        tapHorizontal(r: r, c: c)
                    }
            }
            Circle().fill(.primary).frame(width: 12, height: 12)
        }
    }

    @ViewBuilder
    private func boxRow(r: Int) -> some View {
        HStack(spacing: 0) {
            ForEach(0..<4, id: \.self) { c in
                Rectangle()
                    .fill(vLines[r][c] ? Color.blue : Color.secondary.opacity(0.22))
                    .frame(width: 10, height: 52)
                    .contentShape(Rectangle().inset(by: -8))
                    .onTapGesture {
                        tapVertical(r: r, c: c)
                    }

                RoundedRectangle(cornerRadius: 6)
                    .fill(boxes[r][c] == 1 ? Color.cyan.opacity(0.55) : (boxes[r][c] == 2 ? Color.orange.opacity(0.55) : Color.clear))
                    .frame(maxWidth: .infinity, minHeight: 52, maxHeight: 52)
                    .overlay(
                        Text(boxes[r][c] == 1 ? "YOU" : (boxes[r][c] == 2 ? "BOT" : ""))
                            .font(.caption2.bold())
                    )
            }
            Rectangle()
                .fill(vLines[r][4] ? Color.blue : Color.secondary.opacity(0.22))
                .frame(width: 10, height: 52)
                .contentShape(Rectangle().inset(by: -8))
                .onTapGesture {
                    tapVertical(r: r, c: 4)
                }
        }
    }

    private func boxCount(_ player: Int) -> Int {
        boxes.flatMap { $0 }.filter { $0 == player }.count
    }

    private func claimBoxes(player: Int) -> Bool {
        var claimed = false
        for r in 0..<4 {
            for c in 0..<4 where boxes[r][c] == 0 {
                if hLines[r][c] && hLines[r + 1][c] && vLines[r][c] && vLines[r][c + 1] {
                    boxes[r][c] = player
                    claimed = true
                }
            }
        }
        return claimed
    }

    private func tapHorizontal(r: Int, c: Int) {
        guard !isOver, !hLines[r][c] else { return }
        hLines[r][c] = true
        afterPlayerMove()
    }

    private func tapVertical(r: Int, c: Int) {
        guard !isOver, !vLines[r][c] else { return }
        vLines[r][c] = true
        afterPlayerMove()
    }

    private func afterPlayerMove() {
        let scored = claimBoxes(player: 1)
        if checkOver() { return }
        if scored {
            statusText = "Box claimed! Go again."
        } else {
            statusText = "Bot thinking..."
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                botTurn()
            }
        }
    }

    private func botTurn() {
        guard !isOver else { return }
        var available: [(Bool, Int, Int)] = []
        for r in 0..<5 {
            for c in 0..<4 where !hLines[r][c] { available.append((true, r, c)) }
        }
        for r in 0..<4 {
            for c in 0..<5 where !vLines[r][c] { available.append((false, r, c)) }
        }
        guard let pick = available.randomElement() else { return }
        if pick.0 { hLines[pick.1][pick.2] = true } else { vLines[pick.1][pick.2] = true }
        let scored = claimBoxes(player: 2)
        if checkOver() { return }
        if scored {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                botTurn()
            }
        } else {
            statusText = "Your Turn — Tap an edge"
        }
    }

    private func checkOver() -> Bool {
        let total = boxCount(1) + boxCount(2)
        if total == 16 {
            isOver = true
            let p1 = boxCount(1), p2 = boxCount(2)
            if p1 > p2 {
                wins += 1
                statusText = "You Win \(p1)–\(p2)!"
            } else if p2 > p1 {
                statusText = "Bot Wins \(p2)–\(p1)"
            } else {
                statusText = "Tie \(p1)–\(p2)!"
            }
            return true
        }
        return false
    }

    private func reset() {
        hLines = Array(repeating: Array(repeating: false, count: 4), count: 5)
        vLines = Array(repeating: Array(repeating: false, count: 5), count: 4)
        boxes = Array(repeating: Array(repeating: 0, count: 4), count: 4)
        isOver = false
        statusText = "Your Turn — Tap an edge"
    }
}

// MARK: - 26. Mastermind

struct MastermindView: View {
    private struct GuessRow: Identifiable {
        let id = UUID()
        let pegs: [Int]
        let exact: Int
        let misplaced: Int
    }

    private let colors: [Color] = [.red, .blue, .green, .yellow, .purple, .orange]

    @AppStorage("wins_mastermind") private var wins = 0
    @State private var secret: [Int] = []
    @State private var currentGuess: [Int] = [0, 1, 2, 3]
    @State private var history: [GuessRow] = []
    @State private var isWon = false
    @State private var isLost = false

    var body: some View {
        VStack(spacing: 14) {
            HStack {
                ScorePill(title: "TRIES", value: "\(history.count)/10")
                Spacer()
                ScorePill(title: "WINS", value: "\(wins)")
            }
            .padding(.horizontal)

            ScrollView {
                VStack(spacing: 8) {
                    ForEach(history) { row in
                        HStack {
                            HStack(spacing: 8) {
                                ForEach(0..<4, id: \.self) { i in
                                    Circle().fill(colors[row.pegs[i]]).frame(width: 28, height: 28)
                                }
                            }
                            Spacer()
                            Text("● \(row.exact)  ○ \(row.misplaced)")
                                .font(.subheadline.bold().monospacedDigit())
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(Color(.secondarySystemBackground))
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                    }
                }
                .padding(.horizontal)
            }

            if isWon || isLost {
                Text(isWon ? "Code Cracked in \(history.count) tries!" : "Out of tries!")
                    .font(.headline)
                    .foregroundStyle(isWon ? .green : .red)
            }

            HStack(spacing: 12) {
                ForEach(0..<4, id: \.self) { idx in
                    Circle()
                        .fill(colors[currentGuess[idx]])
                        .frame(width: 48, height: 48)
                        .overlay(Circle().stroke(.primary.opacity(0.25), lineWidth: 2))
                        .onTapGesture {
                            currentGuess[idx] = (currentGuess[idx] + 1) % colors.count
                        }
                }
            }
            .disabled(isWon || isLost)

            Text("Tap pegs to cycle colors • ● = exact, ○ = wrong spot")
                .font(.caption)
                .foregroundStyle(.secondary)

            HStack(spacing: 12) {
                Button("Submit Guess") {
                    submitGuess()
                }
                .buttonStyle(.borderedProminent)
                .frame(maxWidth: .infinity)
                .disabled(isWon || isLost)

                Button("New Code") {
                    newGame()
                }
                .buttonStyle(.bordered)
            }
            .padding(.horizontal)
        }
        .padding(.vertical)
        .navigationTitle("Mastermind")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            if secret.isEmpty { newGame() }
        }
    }

    private func newGame() {
        secret = (0..<4).map { _ in Int.random(in: 0..<colors.count) }
        currentGuess = [0, 1, 2, 3]
        history = []
        isWon = false
        isLost = false
    }

    private func submitGuess() {
        var exact = 0
        var remSecret: [Int] = []
        var remGuess: [Int] = []
        for i in 0..<4 {
            if currentGuess[i] == secret[i] {
                exact += 1
            } else {
                remSecret.append(secret[i])
                remGuess.append(currentGuess[i])
            }
        }
        var misplaced = 0
        for g in remGuess {
            if let idx = remSecret.firstIndex(of: g) {
                misplaced += 1
                remSecret.remove(at: idx)
            }
        }

        history.append(GuessRow(pegs: currentGuess, exact: exact, misplaced: misplaced))
        if exact == 4 {
            isWon = true
            wins += 1
        } else if history.count >= 10 {
            isLost = true
        }
    }
}
