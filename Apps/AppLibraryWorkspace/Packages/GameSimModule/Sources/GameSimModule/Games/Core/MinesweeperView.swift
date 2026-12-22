import SwiftUI

struct MinesweeperView: View {
    struct Cell: Identifiable {
        let id: Int
        var isMine = false
        var isRevealed = false
        var isFlagged = false
        var adjacentMines = 0
    }

    private let rows = 9
    private let cols = 9
    private let totalMines = 10

    @AppStorage("bestTime_minesweeper") private var bestTime = 0
    @State private var cells: [Cell] = (0..<81).map { Cell(id: $0) }
    @State private var hasGeneratedMines = false
    @State private var isFlagMode = false
    @State private var gameState: MineGameState = .playing
    @State private var trippedMineID: Int?
    @State private var startDate: Date? = nil
    @State private var finishedSeconds = 0

    enum MineGameState { case playing, won, lost }

    private var flagsRemaining: Int {
        totalMines - cells.filter(\.isFlagged).count
    }

    var body: some View {
        TimelineView(.periodic(from: startDate ?? .now, by: 0.5)) { timeline in
            let elapsedSeconds: Int = {
                if gameState != .playing { return finishedSeconds }
                guard hasGeneratedMines, let start = startDate else { return 0 }
                return max(0, Int(timeline.date.timeIntervalSince(start)))
            }()

            VStack(spacing: 16) {
                HStack(spacing: 12) {
                    ScorePill(title: "MINES", value: "\(flagsRemaining)")
                    ScorePill(title: "TIME", value: "\(elapsedSeconds)s")
                    if bestTime > 0 {
                        ScorePill(title: "BEST", value: "\(bestTime)s")
                    }
                    Spacer()
                    Button {
                        resetBoard()
                    } label: {
                        Image(systemName: "arrow.clockwise")
                            .font(.headline)
                            .frame(width: 44, height: 44)
                            .background(Color(.secondarySystemFill))
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                    }
                }
                .padding(.horizontal)

                Picker("Action Mode", selection: $isFlagMode) {
                    Label("Reveal", systemImage: "hand.tap.fill").tag(false)
                    Label("Flag", systemImage: "flag.fill").tag(true)
                }
                .pickerStyle(.segmented)
                .padding(.horizontal)

                let gridColumns = Array(repeating: GridItem(.flexible(), spacing: 4), count: cols)
                LazyVGrid(columns: gridColumns, spacing: 4) {
                    ForEach(cells) { cell in
                        mineCellView(cell)
                            .onTapGesture {
                                handleTap(at: cell.id, now: timeline.date)
                            }
                            .onLongPressGesture(minimumDuration: 0.3) {
                                toggleFlag(at: cell.id)
                            }
                    }
                }
                .padding(10)
                .background(Color(.secondarySystemBackground))
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .padding(.horizontal)
                .sensoryFeedback(.success, trigger: gameState == .won)
                .sensoryFeedback(.error, trigger: gameState == .lost)

                if gameState == .won {
                    Label("Field Cleared in \(finishedSeconds)s!", systemImage: "trophy.fill")
                        .font(.headline)
                        .foregroundStyle(.green)
                } else if gameState == .lost {
                    Label("Boom! Tap reset to try again.", systemImage: "flame.fill")
                        .font(.headline)
                        .foregroundStyle(.red)
                } else {
                    Text("Tip: Long-press any tile to drop a flag quickly.")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                }

                Spacer()
            }
        }
        .padding(.top)
        .navigationTitle("Minesweeper")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func mineCellView(_ cell: Cell) -> some View {
        ZStack {
            RoundedRectangle(cornerRadius: 6, style: .continuous)
                .fill(cellBackground(cell))

            if cell.isRevealed {
                if cell.isMine {
                    Image(systemName: "asterisk")
                        .font(.subheadline.bold())
                        .foregroundStyle(.white)
                } else if cell.adjacentMines > 0 {
                    Text("\(cell.adjacentMines)")
                        .font(.subheadline.bold())
                        .foregroundStyle(numberColor(cell.adjacentMines))
                }
            } else if cell.isFlagged {
                Image(systemName: "flag.fill")
                    .font(.caption.bold())
                    .foregroundStyle(.red)
            }
        }
        .aspectRatio(1, contentMode: .fit)
    }

    private func cellBackground(_ cell: Cell) -> Color {
        if cell.id == trippedMineID { return .red }
        if cell.isRevealed {
            return cell.isMine ? Color.red.opacity(0.75) : Color(.systemBackground)
        }
        return Color(.systemGray4)
    }

    private func numberColor(_ n: Int) -> Color {
        switch n {
        case 1: .blue
        case 2: .green
        case 3: .red
        case 4: .indigo
        case 5: .brown
        case 6: .teal
        default: .primary
        }
    }

    private func handleTap(at index: Int, now: Date) {
        guard gameState == .playing else { return }
        if isFlagMode {
            toggleFlag(at: index)
            return
        }
        guard !cells[index].isFlagged && !cells[index].isRevealed else { return }

        if !hasGeneratedMines {
            placeMines(avoiding: index)
            hasGeneratedMines = true
            startDate = now
        }

        if cells[index].isMine {
            trippedMineID = index
            for i in cells.indices where cells[i].isMine {
                cells[i].isRevealed = true
            }
            finishedSeconds = max(0, Int(now.timeIntervalSince(startDate ?? now)))
            gameState = .lost
            return
        }

        revealRegion(from: index)
        checkWin(now: now)
    }

    private func toggleFlag(at index: Int) {
        guard gameState == .playing, !cells[index].isRevealed else { return }
        cells[index].isFlagged.toggle()
    }

    private func placeMines(avoiding safeIndex: Int) {
        let safeZone = Set([safeIndex] + GridMath.eightWayNeighbors(ofIndex: safeIndex, rows: rows, cols: cols))
        let candidates = cells.indices.filter { !safeZone.contains($0) }.shuffled()
        for idx in candidates.prefix(totalMines) {
            cells[idx].isMine = true
        }
        for idx in cells.indices where !cells[idx].isMine {
            cells[idx].adjacentMines = GridMath.eightWayNeighbors(ofIndex: idx, rows: rows, cols: cols).filter { cells[$0].isMine }.count
        }
    }

    private func revealRegion(from start: Int) {
        var queue = [start]
        var visited = Set([start])

        while !queue.isEmpty {
            let current = queue.removeFirst()
            cells[current].isRevealed = true
            cells[current].isFlagged = false

            if cells[current].adjacentMines == 0 {
                for n in GridMath.eightWayNeighbors(ofIndex: current, rows: rows, cols: cols)
                where !visited.contains(n) && !cells[n].isRevealed && !cells[n].isMine {
                    visited.insert(n)
                    queue.append(n)
                }
            }
        }
    }

    private func checkWin(now: Date) {
        let unrevealedSafe = cells.contains { !$0.isMine && !$0.isRevealed }
        if !unrevealedSafe {
            let elapsed = max(1, Int(now.timeIntervalSince(startDate ?? now)))
            finishedSeconds = elapsed
            gameState = .won
            bestTime = ScoreStore.recordBestLow(elapsed, forKey: "bestTime_minesweeper")
        }
    }

    private func resetBoard() {
        cells = (0..<(rows * cols)).map { Cell(id: $0) }
        hasGeneratedMines = false
        gameState = .playing
        trippedMineID = nil
        startDate = nil
        finishedSeconds = 0
    }
}
