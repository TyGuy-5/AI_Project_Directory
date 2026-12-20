import Observation
import SwiftUI

@Observable
final class SnakeEngine {
    let gridSize = 15
    var score = 0
    var bestScore = ScoreStore.integer(forKey: "highScore_snake")
    var isPlaying = false
    var isGameOver = false

    @ObservationIgnored private(set) var snake: [GridPoint] = [
        GridPoint(x: 7, y: 7),
        GridPoint(x: 6, y: 7),
        GridPoint(x: 5, y: 7)
    ]
    @ObservationIgnored private(set) var direction: GridDirection = .right
    @ObservationIgnored private(set) var queuedDirection: GridDirection = .right
    @ObservationIgnored private(set) var food = GridPoint(x: 11, y: 7)
    @ObservationIgnored private let clock = FrameDeltaClock()
    @ObservationIgnored private var accumulator: TimeInterval = 0

    func turn(_ newDir: GridDirection) {
        if !isPlaying && !isGameOver {
            clock.reset()
            isPlaying = true
        }
        guard !direction.isOpposite(to: newDir) else { return }
        queuedDirection = newDir
    }

    func togglePlay() {
        if isGameOver {
            reset(startImmediately: true)
        } else {
            clock.reset()
            isPlaying.toggle()
        }
    }

    func reset(startImmediately: Bool) {
        snake = [GridPoint(x: 7, y: 7), GridPoint(x: 6, y: 7), GridPoint(x: 5, y: 7)]
        direction = .right
        queuedDirection = .right
        score = 0
        isGameOver = false
        accumulator = 0
        clock.reset()
        spawnFood()
        isPlaying = startImmediately
    }

    func advance(to date: Date) {
        guard isPlaying else { return }
        let dt = clock.step(to: date)
        accumulator += dt
        let stepInterval = max(0.085, 0.185 - Double(score) * 0.004)
        while accumulator >= stepInterval && isPlaying {
            accumulator -= stepInterval
            step()
        }
    }

    private func step() {
        direction = queuedDirection
        guard let head = snake.first else { return }
        let next = head.moved(by: direction)

        if next.x < 0 || next.x >= gridSize || next.y < 0 || next.y >= gridSize {
            isPlaying = false
            isGameOver = true
            FeedbackEngine.notify(.error)
            return
        }

        let willEat = (next == food)
        let bodyToCheck = willEat ? snake : Array(snake.dropLast())
        if bodyToCheck.contains(next) {
            isPlaying = false
            isGameOver = true
            FeedbackEngine.notify(.error)
            return
        }

        snake.insert(next, at: 0)
        if willEat {
            score += 1
            bestScore = ScoreStore.recordHighScore(score, forKey: "highScore_snake")
            FeedbackEngine.impact(.rigid)
            spawnFood()
        } else {
            snake.removeLast()
        }
    }

    private func spawnFood() {
        var open: [GridPoint] = []
        let occupied = Set(snake)
        for y in 0..<gridSize {
            for x in 0..<gridSize {
                let p = GridPoint(x: x, y: y)
                if !occupied.contains(p) { open.append(p) }
            }
        }
        if let spot = open.randomElement() {
            food = spot
        } else {
            isPlaying = false
            isGameOver = true
        }
    }
}

struct SnakeGameView: View {
    @State private var engine = SnakeEngine()

    var body: some View {
        VStack(spacing: 16) {
            HStack(spacing: 12) {
                ScorePill(title: "SCORE", value: "\(engine.score)")
                ScorePill(title: "BEST", value: "\(engine.bestScore)")
                Spacer()
                Button {
                    engine.togglePlay()
                } label: {
                    Image(systemName: engine.isPlaying ? "pause.fill" : "play.fill")
                        .font(.headline)
                        .frame(width: 44, height: 44)
                        .background(Color.accentColor)
                        .foregroundStyle(.white)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                }
            }
            .padding(.horizontal)

            ZStack {
                TimelineView(.animation(paused: !engine.isPlaying)) { timeline in
                    Canvas { context, size in
                        engine.advance(to: timeline.date)
                        let gridSize = engine.gridSize
                        let cellW = size.width / CGFloat(gridSize)
                        let cellH = size.height / CGFloat(gridSize)

                        for y in 0..<gridSize {
                            for x in 0..<gridSize {
                                let rect = CGRect(x: CGFloat(x) * cellW, y: CGFloat(y) * cellH, width: cellW, height: cellH)
                                let shade: Color = (x + y).isMultiple(of: 2)
                                    ? Color(.secondarySystemBackground)
                                    : Color(.tertiarySystemBackground)
                                context.fill(Path(rect), with: .color(shade))
                            }
                        }

                        let foodRect = CGRect(
                            x: CGFloat(engine.food.x) * cellW + 3,
                            y: CGFloat(engine.food.y) * cellH + 3,
                            width: cellW - 6,
                            height: cellH - 6
                        )
                        context.fill(Path(ellipseIn: foodRect), with: .color(.red))

                        for (idx, seg) in engine.snake.enumerated() {
                            let inset: CGFloat = idx == 0 ? 1 : 2
                            let rect = CGRect(
                                x: CGFloat(seg.x) * cellW + inset,
                                y: CGFloat(seg.y) * cellH + inset,
                                width: cellW - inset * 2,
                                height: cellH - inset * 2
                            )
                            let color: Color = idx == 0 ? .green : .teal
                            context.fill(
                                Path(roundedRect: rect, cornerRadius: idx == 0 ? 6 : 4),
                                with: .color(color)
                            )
                        }
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .stroke(Color(.separator), lineWidth: 1)
                )

                if !engine.isPlaying {
                    VStack(spacing: 10) {
                        Text(engine.isGameOver ? "Game Over" : "Ready?")
                            .font(.title.bold())
                        if engine.isGameOver {
                            Text("Score: \(engine.score)")
                                .font(.headline)
                                .foregroundStyle(.secondary)
                        }
                        Button(engine.isGameOver ? "Play Again" : "Start") {
                            if engine.isGameOver {
                                engine.reset(startImmediately: true)
                            } else {
                                engine.togglePlay()
                            }
                        }
                        .buttonStyle(.borderedProminent)
                    }
                    .padding(24)
                    .background(.ultraThinMaterial)
                    .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                }
            }
            .aspectRatio(1, contentMode: .fit)
            .padding(.horizontal)
            .gesture(
                DragGesture(minimumDistance: 20)
                    .onEnded { value in
                        let dx = value.translation.width
                        let dy = value.translation.height
                        if abs(dx) > abs(dy) {
                            engine.turn(dx > 0 ? .right : .left)
                        } else {
                            engine.turn(dy > 0 ? .down : .up)
                        }
                    }
            )

            VStack(spacing: 8) {
                dpadButton("chevron.up", dir: .up)
                HStack(spacing: 48) {
                    dpadButton("chevron.left", dir: .left)
                    dpadButton("chevron.right", dir: .right)
                }
                dpadButton("chevron.down", dir: .down)
            }
            .padding(.top, 4)

            Spacer()
        }
        .padding(.top)
        .navigationTitle("Snake")
        .navigationBarTitleDisplayMode(.inline)
        .onDisappear {
            engine.isPlaying = false
        }
    }

    private func dpadButton(_ icon: String, dir: GridDirection) -> some View {
        Button {
            engine.turn(dir)
        } label: {
            Image(systemName: icon)
                .font(.title3.bold())
                .frame(width: 56, height: 44)
                .background(Color(.secondarySystemFill))
                .clipShape(RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
    }
}
