import SwiftUI

// MARK: - 11. Dot Connect (Flow Puzzle)

struct DotConnectView: View {
    private struct Pos: Hashable {
        let r: Int
        let c: Int
    }

    private struct Puzzle {
        let size: Int
        let pairs: [(color: Color, a: Pos, b: Pos)]
    }

    private let puzzles: [Puzzle] = [
        Puzzle(
            size: 5,
            pairs: [
                (.red, Pos(r: 0, c: 0), Pos(r: 4, c: 1)),
                (.blue, Pos(r: 0, c: 2), Pos(r: 3, c: 3)),
                (.green, Pos(r: 1, c: 1), Pos(r: 4, c: 4)),
                (.orange, Pos(r: 0, c: 4), Pos(r: 2, c: 2))
            ]
        ),
        Puzzle(
            size: 5,
            pairs: [
                (.purple, Pos(r: 0, c: 0), Pos(r: 2, c: 4)),
                (.teal, Pos(r: 1, c: 0), Pos(r: 4, c: 2)),
                (.pink, Pos(r: 0, c: 3), Pos(r: 4, c: 4)),
                (.yellow, Pos(r: 2, c: 1), Pos(r: 3, c: 3))
            ]
        ),
        Puzzle(
            size: 5,
            pairs: [
                (.red, Pos(r: 0, c: 1), Pos(r: 3, c: 4)),
                (.blue, Pos(r: 0, c: 4), Pos(r: 4, c: 0)),
                (.green, Pos(r: 1, c: 2), Pos(r: 4, c: 3)),
                (.orange, Pos(r: 2, c: 0), Pos(r: 3, c: 2))
            ]
        )
    ]

    @AppStorage("best_dotConnect") private var solvedCount = 0
    @State private var levelIndex = 0
    @State private var paths: [Int: [Pos]] = [:]
    @State private var activePair: Int? = nil
    @State private var isSolved = false

    private var puzzle: Puzzle { puzzles[levelIndex % puzzles.count] }

    var body: some View {
        VStack(spacing: 16) {
            HStack {
                ScorePill(title: "LEVEL", value: "\(levelIndex + 1)")
                ScorePill(title: "CONNECTED", value: "\(connectedPairs)/\(puzzle.pairs.count)")
                Spacer()
                ScorePill(title: "SOLVED", value: "\(solvedCount)")
            }
            .padding(.horizontal)

            Text(isSolved ? "All dots connected!" : "Select a colored dot, then tap adjacent cells to link its pair.")
                .font(.caption)
                .foregroundStyle(isSolved ? .green : .secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal)

            VStack(spacing: 6) {
                ForEach(0..<puzzle.size, id: \.self) { r in
                    HStack(spacing: 6) {
                        ForEach(0..<puzzle.size, id: \.self) { c in
                            let pos = Pos(r: r, c: c)
                            cellView(at: pos)
                        }
                    }
                }
            }
            .padding(12)
            .background(Color(.secondarySystemBackground))
            .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
            .padding(.horizontal)

            HStack(spacing: 12) {
                Button("Clear") {
                    paths = [:]
                    activePair = nil
                    isSolved = false
                }
                .buttonStyle(.bordered)
                .frame(maxWidth: .infinity)

                Button(isSolved ? "Next Puzzle" : "Skip") {
                    levelIndex += 1
                    paths = [:]
                    activePair = nil
                    isSolved = false
                }
                .buttonStyle(.borderedProminent)
                .frame(maxWidth: .infinity)
            }
            .padding(.horizontal)

            Spacer()
        }
        .padding(.vertical)
        .navigationTitle("Dot Connect")
        .navigationBarTitleDisplayMode(.inline)
    }

    private var connectedPairs: Int {
        puzzle.pairs.indices.filter { idx in
            guard let path = paths[idx], let first = path.first, let last = path.last, path.count > 1 else {
                return false
            }
            let pair = puzzle.pairs[idx]
            return (first == pair.a && last == pair.b) || (first == pair.b && last == pair.a)
        }.count
    }

    @ViewBuilder
    private func cellView(at pos: Pos) -> some View {
        let endpointIdx = puzzle.pairs.firstIndex { $0.a == pos || $0.b == pos }
        let ownerIdx = endpointIdx ?? paths.first(where: { $0.value.contains(pos) })?.key

        ZStack {
            RoundedRectangle(cornerRadius: 10, style: .continuous)
                .fill(ownerIdx.map { puzzle.pairs[$0].color.opacity(endpointIdx != nil ? 0.95 : 0.45) } ?? Color(.tertiarySystemBackground))
                .aspectRatio(1, contentMode: .fit)

            if let idx = endpointIdx {
                Circle()
                    .fill(.white.opacity(0.9))
                    .frame(width: 18, height: 18)
                    .overlay(
                        Circle()
                            .stroke(activePair == idx ? Color.primary : Color.clear, lineWidth: 2)
                    )
            }
        }
        .onTapGesture {
            tapCell(pos)
        }
    }

    private func tapCell(_ pos: Pos) {
        guard !isSolved else { return }

        if let endIdx = puzzle.pairs.firstIndex(where: { $0.a == pos || $0.b == pos }) {
            if let active = activePair, active == endIdx, let current = paths[active],
               let last = current.last, abs(last.r - pos.r) + abs(last.c - pos.c) == 1,
               !current.contains(pos) {
                paths[active]?.append(pos)
                activePair = nil
                checkWin()
                return
            }
            activePair = endIdx
            paths[endIdx] = [pos]
            return
        }

        guard let active = activePair, var current = paths[active], let last = current.last else { return }
        let pair = puzzle.pairs[active]
        if current.count > 1 && (last == pair.a || last == pair.b) { return }
        guard abs(last.r - pos.r) + abs(last.c - pos.c) == 1 else { return }

        // Clear any other path occupying this cell
        for key in paths.keys where key != active {
            if paths[key]?.contains(pos) == true {
                paths[key] = nil
            }
        }

        if let existingIdx = current.firstIndex(of: pos) {
            current = Array(current.prefix(existingIdx + 1))
        } else {
            current.append(pos)
        }
        paths[active] = current
        checkWin()
    }

    private func checkWin() {
        if connectedPairs == puzzle.pairs.count {
            isSolved = true
            solvedCount += 1
        }
    }
}

// MARK: - 12. Coin Collector

struct CoinCollectorView: View {
    private struct Hazard: Identifiable {
        let id = UUID()
        var x: CGFloat
        var y: CGFloat
        var vx: CGFloat
        var vy: CGFloat
    }

    @AppStorage("best_coinCollector") private var bestScore = 0
    @State private var playerPos = CGPoint(x: 0.5, y: 0.5)
    @State private var coinPos = CGPoint(x: 0.25, y: 0.25)
    @State private var hazards: [Hazard] = []
    @State private var score = 0
    @State private var isPlaying = false
    @State private var roundID = UUID()

    var body: some View {
        VStack(spacing: 14) {
            HStack {
                ScorePill(title: "COINS", value: "\(score)")
                Spacer()
                ScorePill(title: "BEST", value: "\(bestScore)")
            }
            .padding(.horizontal)

            GeometryReader { geo in
                ZStack {
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .fill(Color(.secondarySystemBackground))

                    if isPlaying {
                        Image(systemName: "dollarsign.circle.fill")
                            .font(.system(size: 30))
                            .foregroundStyle(.yellow)
                            .position(x: coinPos.x * geo.size.width, y: coinPos.y * geo.size.height)

                        ForEach(hazards) { h in
                            Circle()
                                .fill(.red)
                                .frame(width: 24, height: 24)
                                .position(x: h.x * geo.size.width, y: h.y * geo.size.height)
                        }

                        Circle()
                            .fill(.blue)
                            .frame(width: 30, height: 30)
                            .overlay(Circle().stroke(.white, lineWidth: 2))
                            .position(x: playerPos.x * geo.size.width, y: playerPos.y * geo.size.height)
                    } else {
                        VStack(spacing: 10) {
                            Image(systemName: "circle.circle.fill")
                                .font(.system(size: 48))
                                .foregroundStyle(.yellow)
                            Text("Drag anywhere in the arena to collect coins & dodge red orbs.")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.center)
                                .padding(.horizontal)
                            if score > 0 {
                                Text("Final Coins: \(score)")
                                    .font(.title3.bold())
                            }
                        }
                    }
                }
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            guard isPlaying else { return }
                            playerPos = CGPoint(
                                x: min(0.94, max(0.06, value.location.x / max(1, geo.size.width))),
                                y: min(0.94, max(0.06, value.location.y / max(1, geo.size.height)))
                            )
                        }
                )
            }
            .padding(.horizontal)

            Button(isPlaying ? "Restart" : "Start") {
                startGame()
            }
            .buttonStyle(.borderedProminent)
            .padding(.horizontal)
        }
        .padding(.vertical)
        .navigationTitle("Coin Collector")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func startGame() {
        roundID = UUID()
        let current = roundID
        score = 0
        playerPos = CGPoint(x: 0.5, y: 0.5)
        spawnCoin()
        hazards = [
            Hazard(x: 0.15, y: 0.15, vx: 0.011, vy: 0.008),
            Hazard(x: 0.85, y: 0.85, vx: -0.009, vy: -0.012)
        ]
        isPlaying = true

        Task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(30))
                guard current == roundID, isPlaying else { return }

                for i in hazards.indices {
                    hazards[i].x += hazards[i].vx
                    hazards[i].y += hazards[i].vy
                    if hazards[i].x < 0.06 || hazards[i].x > 0.94 { hazards[i].vx *= -1 }
                    if hazards[i].y < 0.06 || hazards[i].y > 0.94 { hazards[i].vy *= -1 }

                    let dist = hypot(hazards[i].x - playerPos.x, hazards[i].y - playerPos.y)
                    if dist < 0.065 {
                        isPlaying = false
                        if score > bestScore { bestScore = score }
                        return
                    }
                }

                if hypot(coinPos.x - playerPos.x, coinPos.y - playerPos.y) < 0.08 {
                    score += 1
                    spawnCoin()
                    if score % 5 == 0 && hazards.count < 6 {
                        hazards.append(Hazard(x: 0.1, y: 0.9, vx: 0.012, vy: -0.01))
                    }
                }
            }
        }
    }

    private func spawnCoin() {
        coinPos = CGPoint(x: CGFloat.random(in: 0.1...0.9), y: CGFloat.random(in: 0.1...0.9))
    }
}

// MARK: - 13. Lane Switch

struct LaneSwitchView: View {
    private struct Obstacle: Identifiable {
        let id = UUID()
        let lane: Int
        var y: CGFloat
        let isStar: Bool
    }

    @AppStorage("best_laneSwitch") private var bestScore = 0
    @State private var playerLane = 1
    @State private var obstacles: [Obstacle] = []
    @State private var score = 0
    @State private var isPlaying = false
    @State private var roundID = UUID()

    var body: some View {
        VStack(spacing: 14) {
            HStack {
                ScorePill(title: "SCORE", value: "\(score)")
                Spacer()
                ScorePill(title: "BEST", value: "\(bestScore)")
            }
            .padding(.horizontal)

            GeometryReader { geo in
                let laneWidth = geo.size.width / 3
                ZStack {
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .fill(Color(.secondarySystemBackground))

                    HStack(spacing: 0) {
                        Spacer()
                        Rectangle().fill(.secondary.opacity(0.2)).frame(width: 2)
                        Spacer()
                        Rectangle().fill(.secondary.opacity(0.2)).frame(width: 2)
                        Spacer()
                    }

                    if isPlaying {
                        ForEach(obstacles) { obs in
                            let x = laneWidth * (CGFloat(obs.lane) + 0.5)
                            Image(systemName: obs.isStar ? "star.fill" : "exclamationmark.octagon.fill")
                                .font(.system(size: 34))
                                .foregroundStyle(obs.isStar ? .yellow : .red)
                                .position(x: x, y: obs.y * geo.size.height)
                        }

                        Image(systemName: "car.fill")
                            .font(.system(size: 38))
                            .foregroundStyle(.cyan)
                            .position(x: laneWidth * (CGFloat(playerLane) + 0.5), y: geo.size.height * 0.84)
                    } else {
                        VStack(spacing: 10) {
                            Image(systemName: "arrow.left.arrow.right")
                                .font(.system(size: 46))
                                .foregroundStyle(.cyan)
                            Text("Switch lanes to dodge red barriers & grab stars!")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.center)
                                .padding(.horizontal)
                            if score > 0 {
                                Text("Final Score: \(score)")
                                    .font(.title3.bold())
                            }
                        }
                    }
                }
                .clipped()
            }
            .padding(.horizontal)

            HStack(spacing: 14) {
                Button {
                    if playerLane > 0 { playerLane -= 1 }
                } label: {
                    Label("Left", systemImage: "chevron.left")
                        .frame(maxWidth: .infinity, minHeight: 48)
                }
                .buttonStyle(.bordered)
                .disabled(!isPlaying)

                Button(isPlaying ? "Restart" : "Start") {
                    startGame()
                }
                .buttonStyle(.borderedProminent)
                .frame(maxWidth: .infinity)

                Button {
                    if playerLane < 2 { playerLane += 1 }
                } label: {
                    Label("Right", systemImage: "chevron.right")
                        .frame(maxWidth: .infinity, minHeight: 48)
                }
                .buttonStyle(.bordered)
                .disabled(!isPlaying)
            }
            .padding(.horizontal)
        }
        .padding(.vertical)
        .navigationTitle("Lane Switch")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func startGame() {
        roundID = UUID()
        let current = roundID
        playerLane = 1
        obstacles = []
        score = 0
        isPlaying = true

        Task {
            var tick = 0
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(30))
                guard current == roundID, isPlaying else { return }
                tick += 1

                let speed = min(0.028, 0.013 + CGFloat(score) * 0.00025)
                var remaining: [Obstacle] = []
                for var obs in obstacles {
                    obs.y += speed
                    if abs(obs.y - 0.84) < 0.06 && obs.lane == playerLane {
                        if obs.isStar {
                            score += 5
                            continue
                        } else {
                            isPlaying = false
                            if score > bestScore { bestScore = score }
                            return
                        }
                    }
                    if obs.y < 1.05 {
                        remaining.append(obs)
                    } else if !obs.isStar {
                        score += 1
                    }
                }
                obstacles = remaining

                if tick % 20 == 0 {
                    obstacles.append(
                        Obstacle(
                            lane: Int.random(in: 0...2),
                            y: -0.05,
                            isStar: Int.random(in: 0..<5) == 0
                        )
                    )
                }
            }
        }
    }
}

// MARK: - 14. Pong

struct PongView: View {
    @AppStorage("wins_pong") private var wins = 0
    @State private var playerX: CGFloat = 0.5
    @State private var botX: CGFloat = 0.5
    @State private var ball = CGPoint(x: 0.5, y: 0.5)
    @State private var vx: CGFloat = 0.012
    @State private var vy: CGFloat = 0.015
    @State private var playerScore = 0
    @State private var botScore = 0
    @State private var isPlaying = false
    @State private var roundID = UUID()

    var body: some View {
        VStack(spacing: 14) {
            HStack {
                ScorePill(title: "YOU", value: "\(playerScore)")
                ScorePill(title: "BOT", value: "\(botScore)")
                Spacer()
                ScorePill(title: "WINS", value: "\(wins)")
            }
            .padding(.horizontal)

            GeometryReader { geo in
                ZStack {
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .fill(Color(.secondarySystemBackground))

                    Path { p in
                        p.move(to: CGPoint(x: 0, y: geo.size.height / 2))
                        p.addLine(to: CGPoint(x: geo.size.width, y: geo.size.height / 2))
                    }
                    .stroke(style: StrokeStyle(lineWidth: 2, dash: [8]))
                    .foregroundStyle(.secondary.opacity(0.3))

                    // Bot paddle
                    Capsule()
                        .fill(.red)
                        .frame(width: 90, height: 14)
                        .position(x: botX * geo.size.width, y: geo.size.height * 0.08)

                    // Player paddle
                    Capsule()
                        .fill(.green)
                        .frame(width: 90, height: 14)
                        .position(x: playerX * geo.size.width, y: geo.size.height * 0.92)

                    Circle()
                        .fill(.primary)
                        .frame(width: 18, height: 18)
                        .position(x: ball.x * geo.size.width, y: ball.y * geo.size.height)

                    if !isPlaying {
                        Text(playerScore >= 7 ? "You Win!" : (botScore >= 7 ? "Bot Wins!" : "First to 7 wins. Drag to move paddle."))
                            .font(.headline)
                            .padding(12)
                            .background(.ultraThinMaterial)
                            .clipShape(Capsule())
                    }
                }
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            playerX = min(0.86, max(0.14, value.location.x / max(1, geo.size.width)))
                        }
                )
            }
            .padding(.horizontal)

            Button(isPlaying ? "Restart" : "Start Match") {
                startGame()
            }
            .buttonStyle(.borderedProminent)
            .padding(.horizontal)
        }
        .padding(.vertical)
        .navigationTitle("Pong")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func startGame() {
        roundID = UUID()
        let current = roundID
        playerScore = 0
        botScore = 0
        resetBall(towardsPlayer: true)
        isPlaying = true

        Task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(25))
                guard current == roundID, isPlaying else { return }

                ball.x += vx
                ball.y += vy

                if ball.x < 0.03 || ball.x > 0.97 { vx *= -1 }

                // Bot AI
                let diff = ball.x - botX
                botX += min(0.015, max(-0.015, diff))
                botX = min(0.86, max(0.14, botX))

                // Player paddle bounce
                if vy > 0 && abs(ball.y - 0.90) < 0.03 && abs(ball.x - playerX) < 0.15 {
                    vy = -abs(vy) * 1.03
                    vx += (ball.x - playerX) * 0.04
                }

                // Bot paddle bounce
                if vy < 0 && abs(ball.y - 0.10) < 0.03 && abs(ball.x - botX) < 0.15 {
                    vy = abs(vy) * 1.02
                }

                if ball.y > 1.02 {
                    botScore += 1
                    if botScore >= 7 { isPlaying = false; return }
                    resetBall(towardsPlayer: false)
                } else if ball.y < -0.02 {
                    playerScore += 1
                    if playerScore >= 7 {
                        wins += 1
                        isPlaying = false
                        return
                    }
                    resetBall(towardsPlayer: true)
                }
            }
        }
    }

    private func resetBall(towardsPlayer: Bool) {
        ball = CGPoint(x: 0.5, y: 0.5)
        vx = Bool.random() ? 0.011 : -0.011
        vy = towardsPlayer ? 0.014 : -0.014
    }
}

// MARK: - 15. Brick Breaker

struct BrickBreakerView: View {
    private struct Brick: Identifiable {
        let id = UUID()
        let row: Int
        let col: Int
        var alive: Bool = true
    }

    @AppStorage("best_brickBreaker") private var bestScore = 0
    @State private var bricks: [Brick] = []
    @State private var paddleX: CGFloat = 0.5
    @State private var ball = CGPoint(x: 0.5, y: 0.78)
    @State private var vx: CGFloat = 0.011
    @State private var vy: CGFloat = -0.014
    @State private var score = 0
    @State private var lives = 3
    @State private var isPlaying = false
    @State private var roundID = UUID()

    private let cols = 6
    private let rows = 4
    private let rowColors: [Color] = [.red, .orange, .yellow, .green]

    var body: some View {
        VStack(spacing: 14) {
            HStack {
                ScorePill(title: "SCORE", value: "\(score)")
                ScorePill(title: "LIVES", value: "\(lives)")
                Spacer()
                ScorePill(title: "BEST", value: "\(bestScore)")
            }
            .padding(.horizontal)

            GeometryReader { geo in
                ZStack {
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .fill(Color(.secondarySystemBackground))

                    let brickW = (geo.size.width - 40) / CGFloat(cols)
                    ForEach(bricks.filter(\.alive)) { b in
                        RoundedRectangle(cornerRadius: 6)
                            .fill(rowColors[b.row % rowColors.count])
                            .frame(width: brickW - 6, height: 20)
                            .position(
                                x: 20 + brickW * (CGFloat(b.col) + 0.5),
                                y: 40 + CGFloat(b.row) * 28
                            )
                    }

                    Capsule()
                        .fill(.purple)
                        .frame(width: 96, height: 14)
                        .position(x: paddleX * geo.size.width, y: geo.size.height * 0.9)

                    Circle()
                        .fill(.primary)
                        .frame(width: 16, height: 16)
                        .position(x: ball.x * geo.size.width, y: ball.y * geo.size.height)

                    if !isPlaying {
                        Text(bricks.allSatisfy({ !$0.alive }) && score > 0 ? "Cleared!" : "Drag to move paddle")
                            .font(.headline)
                            .padding(12)
                            .background(.ultraThinMaterial)
                            .clipShape(Capsule())
                    }
                }
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            paddleX = min(0.86, max(0.14, value.location.x / max(1, geo.size.width)))
                        }
                )
            }
            .padding(.horizontal)

            Button(isPlaying ? "Restart" : "Start") {
                startGame()
            }
            .buttonStyle(.borderedProminent)
            .padding(.horizontal)
        }
        .padding(.vertical)
        .navigationTitle("Brick Breaker")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            if bricks.isEmpty { resetBricks() }
        }
    }

    private func resetBricks() {
        var list: [Brick] = []
        for r in 0..<rows {
            for c in 0..<cols {
                list.append(Brick(row: r, col: c))
            }
        }
        bricks = list
    }

    private func startGame() {
        roundID = UUID()
        let current = roundID
        score = 0
        lives = 3
        resetBricks()
        ball = CGPoint(x: 0.5, y: 0.78)
        vx = 0.011
        vy = -0.014
        isPlaying = true

        Task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(25))
                guard current == roundID, isPlaying else { return }

                ball.x += vx
                ball.y += vy

                if ball.x < 0.03 || ball.x > 0.97 { vx *= -1 }
                if ball.y < 0.03 { vy = abs(vy) }

                if vy > 0 && abs(ball.y - 0.88) < 0.03 && abs(ball.x - paddleX) < 0.16 {
                    vy = -abs(vy)
                    vx += (ball.x - paddleX) * 0.03
                }

                for i in bricks.indices where bricks[i].alive {
                    let bx = (CGFloat(bricks[i].col) + 0.5) / CGFloat(cols)
                    let by = 0.10 + CGFloat(bricks[i].row) * 0.07
                    if abs(ball.x - bx) < 0.09 && abs(ball.y - by) < 0.04 {
                        bricks[i].alive = false
                        vy *= -1
                        score += 10
                        if score > bestScore { bestScore = score }
                        break
                    }
                }

                if bricks.allSatisfy({ !$0.alive }) {
                    isPlaying = false
                    return
                }

                if ball.y > 1.02 {
                    lives -= 1
                    if lives <= 0 {
                        isPlaying = false
                        return
                    }
                    ball = CGPoint(x: 0.5, y: 0.78)
                    vy = -0.014
                }
            }
        }
    }
}

// MARK: - 16. Air Hockey

struct AirHockeyView: View {
    @AppStorage("wins_airHockey") private var wins = 0
    @State private var player = CGPoint(x: 0.5, y: 0.82)
    @State private var bot = CGPoint(x: 0.5, y: 0.18)
    @State private var puck = CGPoint(x: 0.5, y: 0.5)
    @State private var vx: CGFloat = 0.008
    @State private var vy: CGFloat = 0.011
    @State private var playerScore = 0
    @State private var botScore = 0
    @State private var isPlaying = false
    @State private var roundID = UUID()

    var body: some View {
        VStack(spacing: 14) {
            HStack {
                ScorePill(title: "YOU", value: "\(playerScore)")
                ScorePill(title: "BOT", value: "\(botScore)")
                Spacer()
                ScorePill(title: "WINS", value: "\(wins)")
            }
            .padding(.horizontal)

            GeometryReader { geo in
                ZStack {
                    RoundedRectangle(cornerRadius: 24, style: .continuous)
                        .fill(Color.blue.opacity(0.08))
                        .overlay(
                            RoundedRectangle(cornerRadius: 24, style: .continuous)
                                .stroke(Color.blue.opacity(0.3), lineWidth: 3)
                        )

                    // Center line & goals
                    Rectangle()
                        .fill(Color.blue.opacity(0.25))
                        .frame(height: 2)
                    RoundedRectangle(cornerRadius: 4)
                        .fill(.red.opacity(0.6))
                        .frame(width: geo.size.width * 0.36, height: 8)
                        .position(x: geo.size.width / 2, y: 4)
                    RoundedRectangle(cornerRadius: 4)
                        .fill(.green.opacity(0.6))
                        .frame(width: geo.size.width * 0.36, height: 8)
                        .position(x: geo.size.width / 2, y: geo.size.height - 4)

                    Circle()
                        .fill(.red)
                        .frame(width: 44, height: 44)
                        .position(x: bot.x * geo.size.width, y: bot.y * geo.size.height)

                    Circle()
                        .fill(.green)
                        .frame(width: 44, height: 44)
                        .position(x: player.x * geo.size.width, y: player.y * geo.size.height)

                    Circle()
                        .fill(.primary)
                        .frame(width: 24, height: 24)
                        .position(x: puck.x * geo.size.width, y: puck.y * geo.size.height)

                    if !isPlaying {
                        Text(playerScore >= 5 ? "You Win!" : (botScore >= 5 ? "Bot Wins!" : "First to 5! Drag your green striker."))
                            .font(.headline)
                            .padding(12)
                            .background(.ultraThinMaterial)
                            .clipShape(Capsule())
                    }
                }
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            player = CGPoint(
                                x: min(0.92, max(0.08, value.location.x / max(1, geo.size.width))),
                                y: min(0.92, max(0.55, value.location.y / max(1, geo.size.height)))
                            )
                        }
                )
            }
            .padding(.horizontal)

            Button(isPlaying ? "Restart" : "Start Match") {
                startGame()
            }
            .buttonStyle(.borderedProminent)
            .padding(.horizontal)
        }
        .padding(.vertical)
        .navigationTitle("Air Hockey")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func startGame() {
        roundID = UUID()
        let current = roundID
        playerScore = 0
        botScore = 0
        resetPuck()
        isPlaying = true

        Task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(25))
                guard current == roundID, isPlaying else { return }

                puck.x += vx
                puck.y += vy
                vx *= 0.996
                vy *= 0.996

                if puck.x < 0.04 || puck.x > 0.96 { vx *= -1 }

                // Goal check
                let inGoalX = puck.x > 0.32 && puck.x < 0.68
                if puck.y < 0.02 {
                    if inGoalX {
                        playerScore += 1
                        if playerScore >= 5 { wins += 1; isPlaying = false; return }
                        resetPuck()
                    } else {
                        vy = abs(vy)
                    }
                } else if puck.y > 0.98 {
                    if inGoalX {
                        botScore += 1
                        if botScore >= 5 { isPlaying = false; return }
                        resetPuck()
                    } else {
                        vy = -abs(vy)
                    }
                }

                // Bot AI
                let targetX = min(0.85, max(0.15, puck.x))
                bot.x += min(0.015, max(-0.015, targetX - bot.x))

                // Collisions
                for striker in [player, bot] {
                    let dx = puck.x - striker.x
                    let dy = puck.y - striker.y
                    let dist = hypot(dx, dy)
                    if dist < 0.09 && dist > 0.001 {
                        vx = (dx / dist) * 0.022
                        vy = (dy / dist) * 0.022
                    }
                }
            }
        }
    }

    private func resetPuck() {
        puck = CGPoint(x: 0.5, y: 0.5)
        vx = Bool.random() ? 0.009 : -0.009
        vy = Bool.random() ? 0.011 : -0.011
    }
}

// MARK: - 17. Target Practice

struct TargetPracticeView: View {
    @AppStorage("best_targetPractice") private var bestScore = 0
    @State private var target = CGPoint(x: 0.5, y: 0.5)
    @State private var shotsLeft = 12
    @State private var score = 0
    @State private var lastHit = ""
    @State private var isPlaying = false

    var body: some View {
        VStack(spacing: 14) {
            HStack {
                ScorePill(title: "SCORE", value: "\(score)")
                ScorePill(title: "SHOTS", value: "\(shotsLeft)")
                Spacer()
                ScorePill(title: "BEST", value: "\(bestScore)")
            }
            .padding(.horizontal)

            GeometryReader { geo in
                ZStack {
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .fill(Color(.secondarySystemBackground))

                    if isPlaying {
                        ZStack {
                            Circle().fill(.red).frame(width: 84, height: 84)
                            Circle().fill(.white).frame(width: 56, height: 56)
                            Circle().fill(.red).frame(width: 28, height: 28)
                        }
                        .position(x: target.x * geo.size.width, y: target.y * geo.size.height)
                        .onTapGesture { loc in
                            let tx = target.x * geo.size.width
                            let ty = target.y * geo.size.height
                            let dist = hypot(loc.x - tx, loc.y - ty)
                            let pts = dist < 14 ? 50 : (dist < 28 ? 25 : 10)
                            score += pts
                            lastHit = "+\(pts)!"
                            advanceShot()
                        }
                    } else {
                        VStack(spacing: 10) {
                            Image(systemName: "target")
                                .font(.system(size: 48))
                                .foregroundStyle(.red)
                            Text(shotsLeft == 0 ? "Round Complete! Score: \(score)" : "Hit the bullseye for 50 pts!")
                                .font(.headline)
                        }
                    }
                }
                .contentShape(Rectangle())
                .onTapGesture {
                    if isPlaying {
                        lastHit = "Miss"
                        advanceShot()
                    }
                }
            }
            .padding(.horizontal)

            if !lastHit.isEmpty {
                Text(lastHit)
                    .font(.subheadline.bold())
                    .foregroundStyle(.secondary)
            }

            Button(isPlaying ? "Restart" : "Start") {
                shotsLeft = 12
                score = 0
                lastHit = ""
                isPlaying = true
                moveTarget()
            }
            .buttonStyle(.borderedProminent)
            .padding(.horizontal)
        }
        .padding(.vertical)
        .navigationTitle("Target Practice")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func advanceShot() {
        shotsLeft -= 1
        if shotsLeft <= 0 {
            isPlaying = false
            if score > bestScore { bestScore = score }
        } else {
            moveTarget()
        }
    }

    private func moveTarget() {
        target = CGPoint(x: CGFloat.random(in: 0.16...0.84), y: CGFloat.random(in: 0.16...0.84))
    }
}

// MARK: - 18. Dodge Ball

struct DodgeBallView: View {
    private struct Ball: Identifiable {
        let id = UUID()
        var x: CGFloat
        var y: CGFloat
        var vx: CGFloat
        var vy: CGFloat
    }

    @AppStorage("best_dodgeBall") private var bestSeconds = 0
    @State private var player = CGPoint(x: 0.5, y: 0.5)
    @State private var balls: [Ball] = []
    @State private var seconds = 0
    @State private var isPlaying = false
    @State private var roundID = UUID()

    var body: some View {
        VStack(spacing: 14) {
            HStack {
                ScorePill(title: "TIME", value: "\(seconds)s")
                Spacer()
                ScorePill(title: "BEST", value: "\(bestSeconds)s")
            }
            .padding(.horizontal)

            GeometryReader { geo in
                ZStack {
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .fill(Color(.secondarySystemBackground))

                    if isPlaying {
                        ForEach(balls) { b in
                            Circle()
                                .fill(.red)
                                .frame(width: 24, height: 24)
                                .position(x: b.x * geo.size.width, y: b.y * geo.size.height)
                        }

                        Circle()
                            .fill(.cyan)
                            .frame(width: 30, height: 30)
                            .position(x: player.x * geo.size.width, y: player.y * geo.size.height)
                    } else {
                        VStack(spacing: 10) {
                            Image(systemName: "figure.run")
                                .font(.system(size: 48))
                                .foregroundStyle(.cyan)
                            Text("Drag to dodge bouncing dodgeballs as long as possible.")
                                .font(.subheadline)
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.center)
                                .padding(.horizontal)
                            if seconds > 0 {
                                Text("Survived \(seconds) seconds")
                                    .font(.headline)
                            }
                        }
                    }
                }
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            guard isPlaying else { return }
                            player = CGPoint(
                                x: min(0.94, max(0.06, value.location.x / max(1, geo.size.width))),
                                y: min(0.94, max(0.06, value.location.y / max(1, geo.size.height)))
                            )
                        }
                )
            }
            .padding(.horizontal)

            Button(isPlaying ? "Restart" : "Start") {
                startGame()
            }
            .buttonStyle(.borderedProminent)
            .padding(.horizontal)
        }
        .padding(.vertical)
        .navigationTitle("Dodge Ball")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func startGame() {
        roundID = UUID()
        let current = roundID
        seconds = 0
        player = CGPoint(x: 0.5, y: 0.5)
        balls = [
            Ball(x: 0.1, y: 0.1, vx: 0.013, vy: 0.011),
            Ball(x: 0.9, y: 0.1, vx: -0.012, vy: 0.014)
        ]
        isPlaying = true

        Task {
            var ticks = 0
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(30))
                guard current == roundID, isPlaying else { return }
                ticks += 1

                for i in balls.indices {
                    balls[i].x += balls[i].vx
                    balls[i].y += balls[i].vy
                    if balls[i].x < 0.04 || balls[i].x > 0.96 { balls[i].vx *= -1 }
                    if balls[i].y < 0.04 || balls[i].y > 0.96 { balls[i].vy *= -1 }

                    if hypot(balls[i].x - player.x, balls[i].y - player.y) < 0.065 {
                        isPlaying = false
                        if seconds > bestSeconds { bestSeconds = seconds }
                        return
                    }
                }

                if ticks % 33 == 0 {
                    seconds += 1
                    if seconds % 5 == 0 && balls.count < 8 {
                        balls.append(Ball(x: 0.1, y: 0.9, vx: 0.014, vy: -0.013))
                    }
                }
            }
        }
    }
}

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

// MARK: - 20. Darts (301)

struct DartsView: View {
    private struct DartHit: Identifiable {
        let id = UUID()
        let x: CGFloat
        let y: CGFloat
    }

    @AppStorage("best_darts") private var bestDarts = 0
    @State private var remaining = 301
    @State private var throwsCount = 0
    @State private var aimX: CGFloat = 0.5
    @State private var aimY: CGFloat = 0.5
    @State private var phase = 0 // 0=oscillating X, 1=oscillating Y, 2=result
    @State private var recentHits: [DartHit] = []
    @State private var lastThrowText = "Tap Lock X to aim horizontally!"
    @State private var roundID = UUID()

    var body: some View {
        VStack(spacing: 16) {
            HStack {
                ScorePill(title: "LEFT", value: "\(remaining)")
                ScorePill(title: "DARTS", value: "\(throwsCount)")
                Spacer()
                ScorePill(title: "BEST", value: bestDarts > 0 ? "\(bestDarts)" : "--")
            }
            .padding(.horizontal)

            Text(lastThrowText)
                .font(.subheadline.bold())
                .foregroundStyle(.secondary)

            ZStack {
                Circle().fill(Color.black).frame(width: 260, height: 260)
                Circle().stroke(.red, lineWidth: 14).frame(width: 240, height: 240)
                Circle().fill(Color(.systemBackground)).frame(width: 190, height: 190)
                Circle().stroke(.green, lineWidth: 14).frame(width: 130, height: 130)
                Circle().fill(.green).frame(width: 44, height: 44)
                Circle().fill(.red).frame(width: 20, height: 20)

                // Aim crosshair
                Rectangle()
                    .fill(Color.orange.opacity(0.65))
                    .frame(width: 2, height: 260)
                    .offset(x: (aimX - 0.5) * 260)
                Rectangle()
                    .fill(Color.orange.opacity(0.65))
                    .frame(width: 260, height: 2)
                    .offset(y: (aimY - 0.5) * 260)

                ForEach(recentHits) { hit in
                    Circle()
                        .fill(.yellow)
                        .frame(width: 11, height: 11)
                        .overlay(Circle().stroke(.black, lineWidth: 1.5))
                        .offset(x: (hit.x - 0.5) * 260, y: (hit.y - 0.5) * 260)
                        .transition(.scale(scale: 2.5).combined(with: .opacity))
                }
            }
            .frame(width: 260, height: 260)

            Spacer()

            HStack(spacing: 12) {
                Button(remaining == 0 ? "New 301" : (phase == 0 ? "Lock X" : "Throw Dart")) {
                    if remaining == 0 {
                        resetGame()
                    } else {
                        handleThrow()
                    }
                }
                .buttonStyle(.borderedProminent)
                .frame(maxWidth: .infinity)

                Button("Reset") {
                    resetGame()
                }
                .buttonStyle(.bordered)
            }
            .padding(.horizontal)
        }
        .padding(.vertical)
        .navigationTitle("Darts")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            startOscillation()
        }
        .onDisappear {
            roundID = UUID()
        }
    }

    private func startOscillation() {
        roundID = UUID()
        let current = roundID
        Task {
            var t: Double = 0
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(25))
                guard current == roundID else { return }
                t += 0.07
                if phase == 0 {
                    aimX = 0.5 + 0.45 * sin(t)
                } else if phase == 1 {
                    aimY = 0.5 + 0.45 * cos(t * 1.15)
                }
            }
        }
    }

    private func handleThrow() {
        if phase == 0 {
            phase = 1
            lastThrowText = "Now tap Throw Dart to lock vertical aim!"
        } else if phase == 1 {
            throwsCount += 1
            withAnimation(.spring(response: 0.28, dampingFraction: 0.55)) {
                recentHits.append(DartHit(x: aimX, y: aimY))
                if recentHits.count > 3 { recentHits.removeFirst() }
            }
            let dx = (aimX - 0.5) * 260
            let dy = (aimY - 0.5) * 260
            let dist = hypot(dx, dy)
            let pts: Int
            if dist <= 10 { pts = 50 }
            else if dist <= 22 { pts = 25 }
            else if dist <= 65 { pts = Int.random(in: 12...20) * 3 }
            else if dist <= 120 { pts = Int.random(in: 10...20) * (dist > 110 ? 2 : 1) }
            else { pts = 0 }

            if pts <= remaining {
                remaining -= pts
                lastThrowText = pts > 0 ? "Scored \(pts)!" : "Missed board!"
            } else {
                lastThrowText = "Bust! Needed \(remaining) or less."
            }

            if remaining == 0 {
                lastThrowText = "Checkout in \(throwsCount) darts!"
                if bestDarts == 0 || throwsCount < bestDarts { bestDarts = throwsCount }
            }
            phase = 0
        }
    }

    private func resetGame() {
        remaining = 301
        throwsCount = 0
        phase = 0
        recentHits = []
        lastThrowText = "Tap Lock X to aim horizontally!"
    }
}
