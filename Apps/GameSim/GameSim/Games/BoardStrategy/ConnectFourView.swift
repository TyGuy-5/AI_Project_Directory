import SwiftUI

// MARK: - 23. Connect Four

struct ConnectFourView: View {
    @AppStorage("wins_connectFour") private var wins = 0
    @State private var board: [[Int]] = Array(repeating: Array(repeating: 0, count: 7), count: 6)
    @State private var isOver = false
    @State private var isBotTurn = false
    @State private var matchGen = 0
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
                matchGen &+= 1
                isBotTurn = false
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
        guard !isOver, !isBotTurn, let r = dropRow(in: col) else { return }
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
        isBotTurn = true
        let gen = matchGen
        statusText = "Bot thinking..."
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
            botTurn(gen: gen)
        }
    }

    private func botTurn(gen: Int) {
        guard !isOver, gen == matchGen else { return }
        defer { isBotTurn = false }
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
