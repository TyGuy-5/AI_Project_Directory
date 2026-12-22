import SwiftUI

// MARK: - 22. Reversi (Othello)

struct ReversiView: View {
    @AppStorage("wins_reversi") private var wins = 0
    @State private var board: [[Int]] = [] // 0 empty, 1 player (black), 2 bot (white)
    @State private var isOver = false
    @State private var isBotTurn = false
    @State private var matchGen = 0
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
        matchGen &+= 1
        isBotTurn = false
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
        guard !isOver, !isBotTurn, !flips(r: r, c: c, player: 1).isEmpty else { return }
        place(r: r, c: c, player: 1)
        advanceTurn()
    }

    private func advanceTurn() {
        let botMoves = legalMoves(for: 2)
        if !botMoves.isEmpty {
            isBotTurn = true
            let gen = matchGen
            statusText = "Bot thinking..."
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                guard !isOver, gen == matchGen else { return }
                let best = botMoves.max {
                    flips(r: $0.0, c: $0.1, player: 2).count < flips(r: $1.0, c: $1.1, player: 2).count
                }!
                place(r: best.0, c: best.1, player: 2)
                if legalMoves(for: 1).isEmpty {
                    if legalMoves(for: 2).isEmpty {
                        isBotTurn = false
                        finishGame()
                    } else {
                        advanceTurn()
                    }
                } else {
                    isBotTurn = false
                    statusText = "Your Turn (Black)"
                }
            }
        } else if legalMoves(for: 1).isEmpty {
            isBotTurn = false
            finishGame()
        } else {
            isBotTurn = false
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
