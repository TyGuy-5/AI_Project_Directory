import SwiftUI

// MARK: - 1. 2048

struct Game2048View: View {
    @AppStorage("highScore_2048") private var bestScore = 0
    @State private var board: [[Int]] = Array(repeating: Array(repeating: 0, count: 4), count: 4)
    @State private var previousBoard: [[Int]]?
    @State private var previousScore = 0
    @State private var score = 0
    @State private var isGameOver = false
    @State private var hasWon = false
    @State private var moveCount = 0

    enum Direction { case up, down, left, right }

    var body: some View {
        VStack(spacing: 20) {
            HStack(spacing: 12) {
                ScorePill(title: "SCORE", value: "\(score)")
                ScorePill(title: "BEST", value: "\(bestScore)")
                Spacer()
                Button {
                    undoMove()
                } label: {
                    Image(systemName: "arrow.uturn.backward")
                        .font(.headline)
                        .frame(width: 44, height: 44)
                        .background(Color(.secondarySystemFill))
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                }
                .disabled(previousBoard == nil)

                Button {
                    startNewGame()
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .font(.headline)
                        .frame(width: 44, height: 44)
                        .background(Color(.secondarySystemFill))
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                }
            }
            .padding(.horizontal)

            ZStack {
                RoundedRectangle(cornerRadius: 16, style: .continuous)
                    .fill(Color(.secondarySystemBackground))

                VStack(spacing: 10) {
                    ForEach(0..<4, id: \.self) { row in
                        HStack(spacing: 10) {
                            ForEach(0..<4, id: \.self) { col in
                                let value = board[row][col]
                                ZStack {
                                    RoundedRectangle(cornerRadius: 10, style: .continuous)
                                        .fill(tileColor(for: value))

                                    if value > 0 {
                                        Text("\(value)")
                                            .font(.system(size: value >= 1024 ? 22 : 28, weight: .bold, design: .rounded))
                                            .foregroundStyle(value <= 4 ? Color.primary : .white)
                                            .minimumScaleFactor(0.6)
                                    }
                                }
                                .aspectRatio(1, contentMode: .fit)
                            }
                        }
                    }
                }
                .padding(12)

                if isGameOver {
                    VStack(spacing: 12) {
                        Text("Game Over")
                            .font(.largeTitle.bold())
                        Text("Final Score: \(score)")
                            .font(.headline)
                            .foregroundStyle(.secondary)
                        Button("Play Again") {
                            startNewGame()
                        }
                        .buttonStyle(.borderedProminent)
                    }
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .background(.ultraThinMaterial)
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                }
            }
            .aspectRatio(1, contentMode: .fit)
            .padding(.horizontal)
            .gesture(
                DragGesture(minimumDistance: 24)
                    .onEnded { value in
                        guard !isGameOver else { return }
                        let dx = value.translation.width
                        let dy = value.translation.height
                        if abs(dx) > abs(dy) {
                            move(dx > 0 ? .right : .left)
                        } else {
                            move(dy > 0 ? .down : .up)
                        }
                    }
            )
            .sensoryFeedback(.impact(flexibility: .soft), trigger: moveCount)

            if hasWon && !isGameOver {
                Label("You reached 2048! Keep going for a high score.", systemImage: "trophy.fill")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(.orange)
            } else {
                Text("Swipe anywhere on the board to slide tiles.")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

            Spacer()
        }
        .padding(.top)
        .navigationTitle("2048")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            if board.flatMap({ $0 }).allSatisfy({ $0 == 0 }) {
                startNewGame()
            }
        }
    }

    private func startNewGame() {
        board = Array(repeating: Array(repeating: 0, count: 4), count: 4)
        previousBoard = nil
        previousScore = 0
        score = 0
        isGameOver = false
        hasWon = false
        spawnTile()
        spawnTile()
    }

    private func undoMove() {
        guard let prev = previousBoard else { return }
        withAnimation(.snappy(duration: 0.15)) {
            board = prev
            score = previousScore
            previousBoard = nil
            isGameOver = false
        }
    }

    private func move(_ direction: Direction) {
        var newBoard = board
        var gained = 0

        switch direction {
        case .left:
            for r in 0..<4 {
                let (merged, pts) = compress(newBoard[r])
                newBoard[r] = merged
                gained += pts
            }
        case .right:
            for r in 0..<4 {
                let (merged, pts) = compress(newBoard[r].reversed())
                newBoard[r] = merged.reversed()
                gained += pts
            }
        case .up:
            var transposed = transpose(newBoard)
            for r in 0..<4 {
                let (merged, pts) = compress(transposed[r])
                transposed[r] = merged
                gained += pts
            }
            newBoard = transpose(transposed)
        case .down:
            var transposed = transpose(newBoard)
            for r in 0..<4 {
                let (merged, pts) = compress(transposed[r].reversed())
                transposed[r] = merged.reversed()
                gained += pts
            }
            newBoard = transpose(transposed)
        }

        guard newBoard != board else { return }

        previousBoard = board
        previousScore = score

        withAnimation(.snappy(duration: 0.14)) {
            board = newBoard
            score += gained
            if score > bestScore { bestScore = score }
            moveCount += 1
            spawnTile()
        }

        if board.flatMap({ $0 }).contains(2048) {
            hasWon = true
        }
        isGameOver = !canMakeMove()
    }

    private func compress(_ row: [Int]) -> ([Int], Int) {
        let nonZero = row.filter { $0 != 0 }
        var result: [Int] = []
        var gained = 0
        var i = 0
        while i < nonZero.count {
            if i + 1 < nonZero.count && nonZero[i] == nonZero[i + 1] {
                let val = nonZero[i] * 2
                result.append(val)
                gained += val
                i += 2
            } else {
                result.append(nonZero[i])
                i += 1
            }
        }
        while result.count < 4 { result.append(0) }
        return (result, gained)
    }

    private func transpose(_ grid: [[Int]]) -> [[Int]] {
        var result = Array(repeating: Array(repeating: 0, count: 4), count: 4)
        for r in 0..<4 {
            for c in 0..<4 {
                result[c][r] = grid[r][c]
            }
        }
        return result
    }

    private func spawnTile() {
        var empty: [(Int, Int)] = []
        for r in 0..<4 {
            for c in 0..<4 where board[r][c] == 0 {
                empty.append((r, c))
            }
        }
        guard let spot = empty.randomElement() else { return }
        board[spot.0][spot.1] = Int.random(in: 0..<10) == 0 ? 4 : 2
    }

    private func canMakeMove() -> Bool {
        for r in 0..<4 {
            for c in 0..<4 {
                if board[r][c] == 0 { return true }
                if c < 3 && board[r][c] == board[r][c + 1] { return true }
                if r < 3 && board[r][c] == board[r + 1][c] { return true }
            }
        }
        return false
    }

    private func tileColor(for value: Int) -> Color {
        switch value {
        case 0: Color(.tertiarySystemFill)
        case 2: Color.orange.opacity(0.2)
        case 4: Color.orange.opacity(0.35)
        case 8: Color.orange
        case 16: Color(red: 0.96, green: 0.48, blue: 0.28)
        case 32: Color(red: 0.95, green: 0.36, blue: 0.25)
        case 64: Color.red
        case 128: Color(red: 0.93, green: 0.78, blue: 0.25)
        case 256: Color(red: 0.93, green: 0.74, blue: 0.18)
        case 512: Color(red: 0.92, green: 0.68, blue: 0.12)
        case 1024: Color.purple
        default: Color.indigo
        }
    }
}
