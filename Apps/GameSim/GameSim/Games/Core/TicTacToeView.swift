import SwiftUI

// MARK: - 5. Tic-Tac-Toe

struct TicTacToeView: View {
    enum OpponentMode: String, CaseIterable, Identifiable {
        case hardBot = "Hard Bot"
        case easyBot = "Casual Bot"
        case twoPlayer = "2 Players"
        var id: String { rawValue }
    }

    @AppStorage("wins_tictactoe") private var totalWins = 0
    @State private var mode: OpponentMode = .hardBot
    @State private var board: [String] = Array(repeating: "", count: 9)
    @State private var currentPlayer = "X"
    @State private var winningLine: [Int] = []
    @State private var statusText = "X's Turn"
    @State private var isOver = false
    @State private var isBotThinking = false
    @State private var roundID = UUID()

    private let winLines = [
        [0, 1, 2], [3, 4, 5], [6, 7, 8],
        [0, 3, 6], [1, 4, 7], [2, 5, 8],
        [0, 4, 8], [2, 4, 6]
    ]

    var body: some View {
        VStack(spacing: 20) {
            Picker("Mode", selection: $mode) {
                ForEach(OpponentMode.allCases) { item in
                    Text(item.rawValue).tag(item)
                }
            }
            .pickerStyle(.segmented)
            .padding(.horizontal)
            .onChange(of: mode) {
                resetBoard()
            }

            HStack {
                ScorePill(title: "TOTAL WINS", value: "\(totalWins)")
                Spacer()
                Text(statusText)
                    .font(.headline)
                    .foregroundStyle(isOver ? .orange : .primary)
            }
            .padding(.horizontal)

            let columns = Array(repeating: GridItem(.flexible(), spacing: 10), count: 3)
            LazyVGrid(columns: columns, spacing: 10) {
                ForEach(0..<9, id: \.self) { idx in
                    let mark = board[idx]
                    let isWinCell = winningLine.contains(idx)

                    Button {
                        makeMove(at: idx)
                    } label: {
                        ZStack {
                            RoundedRectangle(cornerRadius: 16, style: .continuous)
                                .fill(isWinCell ? Color.green.opacity(0.25) : Color(.secondarySystemBackground))
                                .overlay(
                                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                                        .stroke(isWinCell ? Color.green : Color(.separator), lineWidth: isWinCell ? 2.5 : 1)
                                )

                            Text(mark)
                                .font(.system(size: 52, weight: .bold, design: .rounded))
                                .foregroundStyle(mark == "X" ? .blue : .pink)
                        }
                        .aspectRatio(1, contentMode: .fit)
                    }
                    .buttonStyle(.plain)
                    .disabled(!mark.isEmpty || isOver || isBotThinking)
                }
            }
            .padding(.horizontal)
            .sensoryFeedback(.impact(flexibility: .soft), trigger: board)

            Button {
                resetBoard()
            } label: {
                Label("New Round", systemImage: "arrow.clockwise")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 6)
            }
            .buttonStyle(.borderedProminent)
            .padding(.horizontal)

            Spacer()
        }
        .padding(.top)
        .navigationTitle("Tic-Tac-Toe")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func makeMove(at index: Int) {
        guard board[index].isEmpty, !isOver else { return }
        board[index] = currentPlayer

        if evaluateBoard() { return }

        currentPlayer = currentPlayer == "X" ? "O" : "X"
        statusText = mode == .twoPlayer ? "\(currentPlayer)'s Turn" : (currentPlayer == "X" ? "Your Turn (X)" : "Bot thinking...")

        if mode != .twoPlayer && currentPlayer == "O" {
            isBotThinking = true
            let currentRound = roundID
            Task {
                try? await Task.sleep(for: .milliseconds(320))
                guard currentRound == roundID, !isOver else { return }
                let botSpot = chooseBotMove()
                if let spot = botSpot {
                    board[spot] = "O"
                }
                isBotThinking = false
                if !evaluateBoard() {
                    currentPlayer = "X"
                    statusText = "Your Turn (X)"
                }
            }
        }
    }

    private func evaluateBoard() -> Bool {
        for line in winLines {
            let a = board[line[0]]
            if !a.isEmpty && a == board[line[1]] && a == board[line[2]] {
                winningLine = line
                isOver = true
                if a == "X" {
                    totalWins += 1
                    statusText = mode == .twoPlayer ? "X Wins!" : "You Win!"
                } else {
                    statusText = mode == .twoPlayer ? "O Wins!" : "Bot Wins!"
                }
                return true
            }
        }
        if !board.contains("") {
            isOver = true
            statusText = "Draw!"
            return true
        }
        return false
    }

    private func chooseBotMove() -> Int? {
        let open = board.indices.filter { board[$0].isEmpty }
        guard !open.isEmpty else { return nil }

        if mode == .easyBot && Bool.random() {
            return open.randomElement()
        }

        var bestScore = Int.min
        var bestMove = open.first
        var copy = board

        for idx in open {
            copy[idx] = "O"
            let score = minimax(&copy, depth: 0, isMaximizing: false)
            copy[idx] = ""
            if score > bestScore {
                bestScore = score
                bestMove = idx
            }
        }
        return bestMove
    }

    private func minimax(_ state: inout [String], depth: Int, isMaximizing: Bool) -> Int {
        for line in winLines {
            let a = state[line[0]]
            if !a.isEmpty && a == state[line[1]] && a == state[line[2]] {
                return a == "O" ? (10 - depth) : (depth - 10)
            }
        }
        if !state.contains("") { return 0 }

        if isMaximizing {
            var best = Int.min
            for i in 0..<9 where state[i].isEmpty {
                state[i] = "O"
                best = max(best, minimax(&state, depth: depth + 1, isMaximizing: false))
                state[i] = ""
            }
            return best
        } else {
            var best = Int.max
            for i in 0..<9 where state[i].isEmpty {
                state[i] = "X"
                best = min(best, minimax(&state, depth: depth + 1, isMaximizing: true))
                state[i] = ""
            }
            return best
        }
    }

    private func resetBoard() {
        roundID = UUID()
        board = Array(repeating: "", count: 9)
        currentPlayer = "X"
        winningLine = []
        isOver = false
        isBotThinking = false
        statusText = mode == .twoPlayer ? "X's Turn" : "Your Turn (X)"
    }
}
