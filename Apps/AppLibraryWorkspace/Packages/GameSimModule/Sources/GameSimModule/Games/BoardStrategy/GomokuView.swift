import SwiftUI

// MARK: - 24. Gomoku (Five in a Row)

struct GomokuView: View {
    @AppStorage("wins_gomoku") private var wins = 0
    @State private var board: [[Int]] = Array(repeating: Array(repeating: 0, count: 11), count: 11)
    @State private var isOver = false
    @State private var isBotTurn = false
    @State private var matchGen = 0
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
                matchGen &+= 1
                isBotTurn = false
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
        guard !isOver, !isBotTurn, board[r][c] == 0 else { return }
        board[r][c] = 1
        if checkFive(player: 1) {
            isOver = true
            wins += 1
            statusText = "You Win!"
            return
        }
        if !board.flatMap({ $0 }).contains(0) {
            isOver = true
            statusText = "Draw!"
            return
        }
        isBotTurn = true
        let gen = matchGen
        statusText = "Bot thinking..."
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) {
            botTurn(gen: gen)
        }
    }

    private func botTurn(gen: Int) {
        guard !isOver, gen == matchGen else { return }
        defer { isBotTurn = false }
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
        }) ?? candidates.randomElement()

        guard let pick else {
            isOver = true
            statusText = "Draw!"
            return
        }

        board[pick.0][pick.1] = 2
        if checkFive(player: 2) {
            isOver = true
            statusText = "Bot Wins!"
        } else if !board.flatMap({ $0 }).contains(0) {
            isOver = true
            statusText = "Draw!"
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
