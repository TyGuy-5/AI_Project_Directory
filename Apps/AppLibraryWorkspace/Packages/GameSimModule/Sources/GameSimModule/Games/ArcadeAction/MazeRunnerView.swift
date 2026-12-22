import SwiftUI

// MARK: - 19. Maze Runner

struct MazeRunnerView: View {
    @AppStorage("best_mazeRunner") private var bestMoves = 0
    @State private var grid: [[Bool]] = [] // true = wall
    @State private var player = (r: 1, c: 1)
    @State private var moves = 0
    @State private var isSolved = false

    private let size = 11

    var body: some View {
        VStack(spacing: 14) {
            HStack {
                ScorePill(title: "MOVES", value: "\(moves)")
                Spacer()
                ScorePill(title: "BEST", value: bestMoves > 0 ? "\(bestMoves)" : "--")
            }
            .padding(.horizontal)

            Text(isSolved ? "Escaped in \(moves) moves!" : "Navigate from the blue dot to the green flag.")
                .font(.subheadline)
                .foregroundStyle(isSolved ? .green : .secondary)

            if !grid.isEmpty {
                VStack(spacing: 2) {
                    ForEach(0..<size, id: \.self) { r in
                        HStack(spacing: 2) {
                            ForEach(0..<size, id: \.self) { c in
                                let isWall = grid[r][c]
                                let isPlayer = player.r == r && player.c == c
                                let isGoal = r == size - 2 && c == size - 2
                                RoundedRectangle(cornerRadius: 4)
                                    .fill(isWall ? Color.primary.opacity(0.75) : Color(.secondarySystemBackground))
                                    .aspectRatio(1, contentMode: .fit)
                                    .overlay {
                                        if isPlayer {
                                            Circle().fill(.cyan).padding(4)
                                        } else if isGoal {
                                            Image(systemName: "flag.fill")
                                                .font(.caption)
                                                .foregroundStyle(.green)
                                        }
                                    }
                            }
                        }
                    }
                }
                .padding(.horizontal, 20)
            }

            HStack(spacing: 18) {
                Button { move(dr: 0, dc: -1) } label: {
                    Image(systemName: "arrow.left.circle.fill").font(.largeTitle)
                }
                VStack(spacing: 8) {
                    Button { move(dr: -1, dc: 0) } label: {
                        Image(systemName: "arrow.up.circle.fill").font(.largeTitle)
                    }
                    Button { move(dr: 1, dc: 0) } label: {
                        Image(systemName: "arrow.down.circle.fill").font(.largeTitle)
                    }
                }
                Button { move(dr: 0, dc: 1) } label: {
                    Image(systemName: "arrow.right.circle.fill").font(.largeTitle)
                }
            }
            .disabled(isSolved)

            Button("New Maze") {
                generateMaze()
            }
            .buttonStyle(.borderedProminent)
            .padding(.horizontal)
        }
        .padding(.vertical)
        .navigationTitle("Maze Runner")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            if grid.isEmpty { generateMaze() }
        }
    }

    private func move(dr: Int, dc: Int) {
        guard !isSolved else { return }
        let nr = player.r + dr
        let nc = player.c + dc
        guard (0..<size).contains(nr), (0..<size).contains(nc), !grid[nr][nc] else { return }
        player = (nr, nc)
        moves += 1
        if nr == size - 2 && nc == size - 2 {
            isSolved = true
            if bestMoves == 0 || moves < bestMoves { bestMoves = moves }
        }
    }

    private func generateMaze() {
        var maze = Array(repeating: Array(repeating: true, count: size), count: size)
        func carve(r: Int, c: Int) {
            maze[r][c] = false
            let dirs = [(-2, 0), (2, 0), (0, -2), (0, 2)].shuffled()
            for (dr, dc) in dirs {
                let nr = r + dr
                let nc = c + dc
                if (1..<(size - 1)).contains(nr), (1..<(size - 1)).contains(nc), maze[nr][nc] {
                    maze[r + dr / 2][c + dc / 2] = false
                    carve(r: nr, c: nc)
                }
            }
        }
        carve(r: 1, c: 1)
        grid = maze
        player = (1, 1)
        moves = 0
        isSolved = false
    }
}
