import SwiftUI

// MARK: - 1. Speed Tap

struct SpeedTapView: View {
    @AppStorage("best_speedTap") private var bestScore = 0
    @State private var taps = 0
    @State private var timeRemaining = 10.0
    @State private var isPlaying = false
    @State private var roundID = UUID()
    @State private var pulse = false

    private var cps: Double {
        let elapsed = 10.0 - timeRemaining
        return elapsed > 0.2 ? Double(taps) / elapsed : 0
    }

    var body: some View {
        VStack(spacing: 18) {
            HStack {
                ScorePill(title: "TAPS", value: "\(taps)")
                ScorePill(title: "CPS", value: String(format: "%.1f", cps))
                Spacer()
                ScorePill(title: "TIME", value: String(format: "%.1fs", max(0, timeRemaining)))
                ScorePill(title: "BEST", value: "\(bestScore)")
            }
            .padding(.horizontal)

            Spacer()

            Button {
                if !isPlaying && timeRemaining == 10.0 {
                    startGame()
                }
                if isPlaying {
                    taps += 1
                    pulse.toggle()
                }
            } label: {
                ZStack {
                    Circle()
                        .fill(
                            LinearGradient(
                                colors: [.yellow, .orange],
                                startPoint: .topLeading,
                                endPoint: .bottomTrailing
                            )
                        )
                        .frame(width: 220, height: 220)
                        .scaleEffect(pulse ? 0.94 : 1.0)
                        .shadow(color: .orange.opacity(0.4), radius: 14, y: 6)

                    VStack(spacing: 6) {
                        Image(systemName: "bolt.fill")
                            .font(.system(size: 46, weight: .bold))
                        Text(isPlaying ? "TAP!" : (timeRemaining <= 0 ? "DONE!" : "TAP TO START"))
                            .font(.title2.bold())
                    }
                    .foregroundStyle(.white)
                }
            }
            .buttonStyle(.plain)
            .disabled(!isPlaying && timeRemaining <= 0)

            Spacer()

            Button("Reset") {
                resetGame()
            }
            .buttonStyle(.borderedProminent)
            .padding(.horizontal)
        }
        .padding(.vertical)
        .navigationTitle("Speed Tap")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func startGame() {
        roundID = UUID()
        let current = roundID
        taps = 0
        timeRemaining = 10.0
        isPlaying = true
        Task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(100))
                guard current == roundID else { return }
                if timeRemaining > 0.1 {
                    timeRemaining = max(0, timeRemaining - 0.1)
                } else {
                    timeRemaining = 0
                    isPlaying = false
                    if taps > bestScore { bestScore = taps }
                    return
                }
            }
        }
    }

    private func resetGame() {
        roundID = UUID()
        taps = 0
        timeRemaining = 10.0
        isPlaying = false
    }
}

// MARK: - 2. Color Match (Stroop Challenge)

struct ColorMatchView: View {
    private struct NamedColor {
        let name: String
        let color: Color
    }

    private let palette: [NamedColor] = [
        NamedColor(name: "RED", color: .red),
        NamedColor(name: "BLUE", color: .blue),
        NamedColor(name: "GREEN", color: .green),
        NamedColor(name: "ORANGE", color: .orange),
        NamedColor(name: "PURPLE", color: .purple)
    ]

    @AppStorage("best_colorMatch") private var bestScore = 0
    @State private var score = 0
    @State private var streak = 0
    @State private var timeRemaining = 25
    @State private var isPlaying = false
    @State private var roundID = UUID()
    @State private var wordIndex = 0
    @State private var inkIndex = 1
    @State private var matchInk = true

    var body: some View {
        VStack(spacing: 18) {
            HStack {
                ScorePill(title: "SCORE", value: "\(score)")
                ScorePill(title: "STREAK", value: "\(streak)")
                Spacer()
                ScorePill(title: "TIME", value: "\(timeRemaining)s")
                ScorePill(title: "BEST", value: "\(bestScore)")
            }
            .padding(.horizontal)

            Spacer()

            if isPlaying {
                VStack(spacing: 12) {
                    Text(matchInk ? "TAP THE INK COLOR" : "TAP THE WORD MEANING")
                        .font(.caption.bold())
                        .foregroundStyle(.secondary)
                        .padding(.horizontal, 12)
                        .padding(.vertical, 6)
                        .background(Color(.secondarySystemBackground))
                        .clipShape(Capsule())

                    Text(palette[wordIndex].name)
                        .font(.system(size: 52, weight: .black))
                        .foregroundStyle(palette[inkIndex].color)
                        .padding(.vertical, 16)
                }

                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                    ForEach(0..<palette.count, id: \.self) { idx in
                        Button {
                            answer(idx)
                        } label: {
                            Text(palette[idx].name)
                                .font(.headline.bold())
                                .foregroundStyle(.white)
                                .frame(maxWidth: .infinity, minHeight: 54)
                                .background(palette[idx].color)
                                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal)
            } else {
                VStack(spacing: 10) {
                    Image(systemName: "paintpalette.fill")
                        .font(.system(size: 48))
                        .foregroundStyle(.pink)
                    Text("Match the ink color or word meaning fast!")
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                    if score > 0 {
                        Text("Final Score: \(score)")
                            .font(.title3.bold())
                    }
                }
                .padding()
            }

            Spacer()

            Button(isPlaying ? "Restart" : "Start Game") {
                startGame()
            }
            .buttonStyle(.borderedProminent)
            .padding(.horizontal)
        }
        .padding(.vertical)
        .navigationTitle("Color Match")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func startGame() {
        roundID = UUID()
        let current = roundID
        score = 0
        streak = 0
        timeRemaining = 25
        isPlaying = true
        nextPrompt()

        Task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                guard current == roundID else { return }
                if timeRemaining > 1 {
                    timeRemaining -= 1
                } else {
                    timeRemaining = 0
                    isPlaying = false
                    if score > bestScore { bestScore = score }
                    return
                }
            }
        }
    }

    private func nextPrompt() {
        wordIndex = Int.random(in: 0..<palette.count)
        inkIndex = Int.random(in: 0..<palette.count)
        matchInk = Bool.random()
    }

    private func answer(_ idx: Int) {
        let correct = matchInk ? inkIndex : wordIndex
        if idx == correct {
            streak += 1
            score += 1 + (streak / 4)
        } else {
            streak = 0
            score = max(0, score - 1)
        }
        nextPrompt()
    }
}

// MARK: - 3. Number Rush

struct NumberRushView: View {
    @AppStorage("best_numberRush") private var bestTenths = 0
    @State private var numbers: [Int] = Array(1...16).shuffled()
    @State private var nextTarget = 1
    @State private var elapsedTenths = 0
    @State private var isRunning = false
    @State private var isFinished = false
    @State private var roundID = UUID()

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 10), count: 4)

    var body: some View {
        VStack(spacing: 18) {
            HStack {
                ScorePill(title: "NEXT", value: isFinished ? "DONE" : "\(nextTarget)")
                ScorePill(title: "TIME", value: String(format: "%.1fs", Double(elapsedTenths) / 10.0))
                Spacer()
                ScorePill(
                    title: "BEST",
                    value: bestTenths > 0 ? String(format: "%.1fs", Double(bestTenths) / 10.0) : "--"
                )
            }
            .padding(.horizontal)

            Text("Tap numbers 1 to 16 in order as fast as possible.")
                .font(.caption)
                .foregroundStyle(.secondary)

            LazyVGrid(columns: columns, spacing: 10) {
                ForEach(numbers, id: \.self) { num in
                    let cleared = num < nextTarget
                    Button {
                        tapNumber(num)
                    } label: {
                        Text("\(num)")
                            .font(.title2.bold().monospacedDigit())
                            .frame(maxWidth: .infinity, minHeight: 68)
                            .background(cleared ? Color.green.opacity(0.22) : Color(.secondarySystemBackground))
                            .foregroundStyle(cleared ? .green : .primary)
                            .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    }
                    .buttonStyle(.plain)
                    .disabled(cleared || isFinished)
                }
            }
            .padding(.horizontal)

            if isFinished {
                Text(String(format: "Cleared in %.1f seconds!", Double(elapsedTenths) / 10.0))
                    .font(.headline)
                    .foregroundStyle(.green)
            }

            Spacer()

            Button("New Board") {
                resetGame()
            }
            .buttonStyle(.borderedProminent)
            .padding(.horizontal)
        }
        .padding(.vertical)
        .navigationTitle("Number Rush")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func tapNumber(_ num: Int) {
        if !isRunning && !isFinished {
            startTimer()
        }
        guard num == nextTarget else { return }
        if nextTarget == 16 {
            nextTarget = 17
            isRunning = false
            isFinished = true
            roundID = UUID()
            if bestTenths == 0 || elapsedTenths < bestTenths {
                bestTenths = elapsedTenths
            }
        } else {
            nextTarget += 1
        }
    }

    private func startTimer() {
        isRunning = true
        roundID = UUID()
        let current = roundID
        Task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(100))
                guard current == roundID, isRunning else { return }
                elapsedTenths += 1
            }
        }
    }

    private func resetGame() {
        roundID = UUID()
        numbers = Array(1...16).shuffled()
        nextTarget = 1
        elapsedTenths = 0
        isRunning = false
        isFinished = false
    }
}

// MARK: - 4. Quick Math

struct QuickMathView: View {
    @AppStorage("best_quickMath") private var bestScore = 0
    @State private var score = 0
    @State private var streak = 0
    @State private var timeRemaining = 30
    @State private var isPlaying = false
    @State private var roundID = UUID()
    @State private var prompt = ""
    @State private var choices: [Int] = []
    @State private var correctAnswer = 0

    var body: some View {
        VStack(spacing: 18) {
            HStack {
                ScorePill(title: "SCORE", value: "\(score)")
                ScorePill(title: "STREAK", value: "\(streak)")
                Spacer()
                ScorePill(title: "TIME", value: "\(timeRemaining)s")
                ScorePill(title: "BEST", value: "\(bestScore)")
            }
            .padding(.horizontal)

            Spacer()

            if isPlaying {
                Text(prompt)
                    .font(.system(size: 48, weight: .black, design: .rounded))
                    .padding()

                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 12) {
                    ForEach(choices, id: \.self) { choice in
                        Button {
                            submit(choice)
                        } label: {
                            Text("\(choice)")
                                .font(.title.bold().monospacedDigit())
                                .frame(maxWidth: .infinity, minHeight: 68)
                                .background(Color.mint.opacity(0.2))
                                .foregroundStyle(.primary)
                                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal)
            } else {
                VStack(spacing: 10) {
                    Image(systemName: "123.rectangle.fill")
                        .font(.system(size: 48))
                        .foregroundStyle(.mint)
                    Text("Solve as many equations as you can in 30s.")
                        .foregroundStyle(.secondary)
                    if score > 0 {
                        Text("Final Score: \(score)")
                            .font(.title3.bold())
                    }
                }
                .padding()
            }

            Spacer()

            Button(isPlaying ? "Restart" : "Start Quiz") {
                startGame()
            }
            .buttonStyle(.borderedProminent)
            .padding(.horizontal)
        }
        .padding(.vertical)
        .navigationTitle("Quick Math")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func startGame() {
        roundID = UUID()
        let current = roundID
        score = 0
        streak = 0
        timeRemaining = 30
        isPlaying = true
        generateQuestion()

        Task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                guard current == roundID else { return }
                if timeRemaining > 1 {
                    timeRemaining -= 1
                } else {
                    timeRemaining = 0
                    isPlaying = false
                    if score > bestScore { bestScore = score }
                    return
                }
            }
        }
    }

    private func generateQuestion() {
        let op = Int.random(in: 0...2)
        let a: Int
        let b: Int
        switch op {
        case 0:
            a = Int.random(in: 4...45)
            b = Int.random(in: 4...45)
            correctAnswer = a + b
            prompt = "\(a) + \(b)"
        case 1:
            a = Int.random(in: 12...60)
            b = Int.random(in: 2...min(a - 1, 35))
            correctAnswer = a - b
            prompt = "\(a) − \(b)"
        default:
            a = Int.random(in: 2...12)
            b = Int.random(in: 2...12)
            correctAnswer = a * b
            prompt = "\(a) × \(b)"
        }

        var set: Set<Int> = [correctAnswer]
        while set.count < 4 {
            let offset = Int.random(in: -10...10)
            let candidate = max(1, correctAnswer + offset)
            set.insert(candidate)
        }
        choices = Array(set).shuffled()
    }

    private func submit(_ value: Int) {
        if value == correctAnswer {
            streak += 1
            score += 1 + (streak / 5)
        } else {
            streak = 0
            score = max(0, score - 1)
        }
        generateQuestion()
    }
}

// MARK: - 5. Odd One Out

struct OddOneOutView: View {
    @AppStorage("best_oddOneOut") private var bestLevel = 0
    @State private var level = 1
    @State private var lives = 3
    @State private var gridSize = 3
    @State private var oddIndex = 0
    @State private var baseHue: Double = 0.55
    @State private var isOver = false

    private var hueDelta: Double {
        max(0.025, 0.16 - Double(level) * 0.012)
    }

    var body: some View {
        VStack(spacing: 16) {
            HStack {
                ScorePill(title: "LEVEL", value: "\(level)")
                ScorePill(title: "LIVES", value: String(repeating: "♥", count: max(0, lives)))
                Spacer()
                ScorePill(title: "BEST", value: "\(bestLevel)")
            }
            .padding(.horizontal)

            Text(isOver ? "Game Over! Reached Level \(level)" : "Spot the tile with the slightly different shade.")
                .font(.subheadline)
                .foregroundStyle(isOver ? .red : .secondary)

            let total = gridSize * gridSize
            LazyVGrid(
                columns: Array(repeating: GridItem(.flexible(), spacing: 8), count: gridSize),
                spacing: 8
            ) {
                ForEach(0..<total, id: \.self) { idx in
                    let isOdd = idx == oddIndex
                    let hue = isOdd ? (baseHue + hueDelta).truncatingRemainder(dividingBy: 1.0) : baseHue
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .fill(Color(hue: hue, saturation: 0.72, brightness: 0.85))
                        .aspectRatio(1, contentMode: .fit)
                        .onTapGesture {
                            tapTile(idx)
                        }
                }
            }
            .padding(.horizontal)
            .disabled(isOver)

            Spacer()

            Button("New Game") {
                resetGame()
            }
            .buttonStyle(.borderedProminent)
            .padding(.horizontal)
        }
        .padding(.vertical)
        .navigationTitle("Odd One Out")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            if level == 1 && oddIndex == 0 {
                setupRound()
            }
        }
    }

    private func setupRound() {
        gridSize = min(6, 2 + (level + 1) / 3)
        baseHue = Double.random(in: 0.05...0.95)
        oddIndex = Int.random(in: 0..<(gridSize * gridSize))
    }

    private func tapTile(_ idx: Int) {
        guard !isOver else { return }
        if idx == oddIndex {
            level += 1
            if level - 1 > bestLevel { bestLevel = level - 1 }
            setupRound()
        } else {
            lives -= 1
            if lives <= 0 {
                isOver = true
                if level - 1 > bestLevel { bestLevel = level - 1 }
            }
        }
    }

    private func resetGame() {
        level = 1
        lives = 3
        isOver = false
        setupRound()
    }
}

// MARK: - 6. Pattern Pop (Simon Sequence)

struct PatternPopView: View {
    @AppStorage("best_patternPop") private var bestLevel = 0
    @State private var sequence: [Int] = []
    @State private var userIndex = 0
    @State private var litPad: Int? = nil
    @State private var isShowingSequence = false
    @State private var isPlaying = false
    @State private var statusText = "Tap Start to watch the pattern"
    @State private var roundID = UUID()

    private let colors: [Color] = [.red, .blue, .green, .yellow]

    var body: some View {
        VStack(spacing: 18) {
            HStack {
                ScorePill(title: "LEVEL", value: "\(max(0, sequence.count))")
                Spacer()
                ScorePill(title: "BEST", value: "\(bestLevel)")
            }
            .padding(.horizontal)

            Text(statusText)
                .font(.headline)

            Spacer()

            LazyVGrid(columns: [GridItem(.flexible(), spacing: 14), GridItem(.flexible(), spacing: 14)], spacing: 14) {
                ForEach(0..<4, id: \.self) { idx in
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .fill(colors[idx].opacity(litPad == idx ? 1.0 : 0.45))
                        .frame(height: 140)
                        .overlay(
                            RoundedRectangle(cornerRadius: 22, style: .continuous)
                                .stroke(.white.opacity(litPad == idx ? 0.9 : 0.15), lineWidth: 3)
                        )
                        .scaleEffect(litPad == idx ? 1.03 : 1.0)
                        .onTapGesture {
                            tapPad(idx)
                        }
                }
            }
            .padding(.horizontal, 24)
            .disabled(!isPlaying || isShowingSequence)

            Spacer()

            Button(isPlaying ? "Restart" : "Start") {
                startGame()
            }
            .buttonStyle(.borderedProminent)
            .padding(.horizontal)
        }
        .padding(.vertical)
        .navigationTitle("Pattern Pop")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func startGame() {
        roundID = UUID()
        sequence = []
        isPlaying = true
        nextRound()
    }

    private func nextRound() {
        sequence.append(Int.random(in: 0..<4))
        userIndex = 0
        playSequence()
    }

    private func playSequence() {
        isShowingSequence = true
        statusText = "Watch carefully..."
        let current = roundID
        let seq = sequence

        Task {
            try? await Task.sleep(for: .milliseconds(350))
            for pad in seq {
                guard current == roundID else { return }
                withAnimation(.easeInOut(duration: 0.15)) { litPad = pad }
                try? await Task.sleep(for: .milliseconds(420))
                guard current == roundID else { return }
                withAnimation(.easeInOut(duration: 0.15)) { litPad = nil }
                try? await Task.sleep(for: .milliseconds(160))
            }
            guard current == roundID else { return }
            isShowingSequence = false
            statusText = "Your turn! (\(seq.count) steps)"
        }
    }

    private func tapPad(_ idx: Int) {
        guard isPlaying, !isShowingSequence else { return }
        litPad = idx
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.16) {
            if litPad == idx { litPad = nil }
        }

        if idx == sequence[userIndex] {
            userIndex += 1
            if userIndex == sequence.count {
                if sequence.count > bestLevel { bestLevel = sequence.count }
                nextRound()
            }
        } else {
            isPlaying = false
            statusText = "Wrong pad! Reached level \(sequence.count)"
        }
    }
}

// MARK: - 7. Tile Flip (Lights Out)

struct TileFlipView: View {
    @AppStorage("best_tileFlip") private var bestMoves = 0
    @State private var grid: [[Bool]] = Array(repeating: Array(repeating: false, count: 5), count: 5)
    @State private var moves = 0
    @State private var isSolved = false

    var body: some View {
        VStack(spacing: 18) {
            HStack {
                ScorePill(title: "MOVES", value: "\(moves)")
                Spacer()
                ScorePill(title: "BEST", value: bestMoves > 0 ? "\(bestMoves)" : "--")
            }
            .padding(.horizontal)

            Text(isSolved ? "All lights out! Solved in \(moves) moves!" : "Tap a tile to flip it and its neighbors. Turn all off.")
                .font(.subheadline)
                .foregroundStyle(isSolved ? .green : .secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal)

            VStack(spacing: 8) {
                ForEach(0..<5, id: \.self) { r in
                    HStack(spacing: 8) {
                        ForEach(0..<5, id: \.self) { c in
                            let lit = grid[r][c]
                            RoundedRectangle(cornerRadius: 12, style: .continuous)
                                .fill(lit ? Color.orange : Color(.secondarySystemBackground))
                                .aspectRatio(1, contentMode: .fit)
                                .overlay(
                                    Image(systemName: lit ? "lightbulb.fill" : "lightbulb")
                                        .foregroundStyle(lit ? .white : .secondary.opacity(0.4))
                                )
                                .onTapGesture {
                                    tap(r: r, c: c)
                                }
                        }
                    }
                }
            }
            .padding(.horizontal, 24)
            .disabled(isSolved)

            Spacer()

            Button("New Puzzle") {
                newPuzzle()
            }
            .buttonStyle(.borderedProminent)
            .padding(.horizontal)
        }
        .padding(.vertical)
        .navigationTitle("Tile Flip")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            if moves == 0 && grid.flatMap({ $0 }).allSatisfy({ !$0 }) {
                newPuzzle()
            }
        }
    }

    private func toggleAt(r: Int, c: Int) {
        let dirs = [(0, 0), (-1, 0), (1, 0), (0, -1), (0, 1)]
        for (dr, dc) in dirs {
            let nr = r + dr
            let nc = c + dc
            if (0..<5).contains(nr), (0..<5).contains(nc) {
                grid[nr][nc].toggle()
            }
        }
    }

    private func tap(r: Int, c: Int) {
        guard !isSolved else { return }
        toggleAt(r: r, c: c)
        moves += 1
        if grid.flatMap({ $0 }).allSatisfy({ !$0 }) {
            isSolved = true
            if bestMoves == 0 || moves < bestMoves {
                bestMoves = moves
            }
        }
    }

    private func newPuzzle() {
        grid = Array(repeating: Array(repeating: false, count: 5), count: 5)
        for _ in 0..<8 {
            toggleAt(r: Int.random(in: 0..<5), c: Int.random(in: 0..<5))
        }
        if grid.flatMap({ $0 }).allSatisfy({ !$0 }) {
            toggleAt(r: 2, c: 2)
        }
        moves = 0
        isSolved = false
    }
}

// MARK: - 8. Shape Shift

struct ShapeShiftView: View {
    private struct ShapeItem: Equatable {
        let symbol: String
        let color: Color
        let id: Int
    }

    private let symbols = ["circle.fill", "square.fill", "triangle.fill", "diamond.fill", "star.fill", "hexagon.fill"]
    private let palette: [Color] = [.red, .blue, .green, .orange, .purple]

    @AppStorage("best_shapeShift") private var bestScore = 0
    @State private var score = 0
    @State private var timeRemaining = 25
    @State private var isPlaying = false
    @State private var roundID = UUID()
    @State private var target = ShapeItem(symbol: "star.fill", color: .purple, id: 0)
    @State private var options: [ShapeItem] = []

    var body: some View {
        VStack(spacing: 16) {
            HStack {
                ScorePill(title: "SCORE", value: "\(score)")
                Spacer()
                ScorePill(title: "TIME", value: "\(timeRemaining)s")
                ScorePill(title: "BEST", value: "\(bestScore)")
            }
            .padding(.horizontal)

            if isPlaying {
                VStack(spacing: 8) {
                    Text("FIND THIS SHAPE & COLOR")
                        .font(.caption.bold())
                        .foregroundStyle(.secondary)
                    Image(systemName: target.symbol)
                        .font(.system(size: 56))
                        .foregroundStyle(target.color)
                        .padding()
                        .background(Color(.secondarySystemBackground))
                        .clipShape(RoundedRectangle(cornerRadius: 18))
                }

                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: 3), spacing: 12) {
                    ForEach(options, id: \.id) { item in
                        Button {
                            pick(item)
                        } label: {
                            Image(systemName: item.symbol)
                                .font(.system(size: 36))
                                .foregroundStyle(item.color)
                                .frame(maxWidth: .infinity, minHeight: 78)
                                .background(Color(.secondarySystemBackground))
                                .clipShape(RoundedRectangle(cornerRadius: 16))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal)
            } else {
                Spacer()
                VStack(spacing: 10) {
                    Image(systemName: "star.fill")
                        .font(.system(size: 48))
                        .foregroundStyle(.purple)
                    Text("Match both the exact shape and color!")
                        .foregroundStyle(.secondary)
                    if score > 0 {
                        Text("Final Score: \(score)")
                            .font(.title3.bold())
                    }
                }
                Spacer()
            }

            Spacer()

            Button(isPlaying ? "Restart" : "Start") {
                startGame()
            }
            .buttonStyle(.borderedProminent)
            .padding(.horizontal)
        }
        .padding(.vertical)
        .navigationTitle("Shape Shift")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func startGame() {
        roundID = UUID()
        let current = roundID
        score = 0
        timeRemaining = 25
        isPlaying = true
        nextBoard()

        Task {
            while !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                guard current == roundID else { return }
                if timeRemaining > 1 {
                    timeRemaining -= 1
                } else {
                    timeRemaining = 0
                    isPlaying = false
                    if score > bestScore { bestScore = score }
                    return
                }
            }
        }
    }

    private func nextBoard() {
        let targetSymbol = symbols.randomElement()!
        let targetColor = palette.randomElement()!
        target = ShapeItem(symbol: targetSymbol, color: targetColor, id: 999)

        var items: [ShapeItem] = [ShapeItem(symbol: targetSymbol, color: targetColor, id: 0)]
        var nextID = 1
        while items.count < 9 {
            let s = symbols.randomElement()!
            let c = palette.randomElement()!
            if s == targetSymbol && c == targetColor { continue }
            items.append(ShapeItem(symbol: s, color: c, id: nextID))
            nextID += 1
        }
        options = items.shuffled()
    }

    private func pick(_ item: ShapeItem) {
        if item.symbol == target.symbol && item.color == target.color {
            score += 1
        } else {
            score = max(0, score - 1)
        }
        nextBoard()
    }
}

// MARK: - 9. Balloon Pop

struct BalloonPopView: View {
    private struct Balloon: Identifiable {
        let id = UUID()
        var x: CGFloat
        var y: CGFloat
        let speed: CGFloat
        let color: Color
        let points: Int
        let isBomb: Bool
    }

    @AppStorage("best_balloonPop") private var bestScore = 0
    @State private var balloons: [Balloon] = []
    @State private var score = 0
    @State private var timeRemaining = 25
    @State private var isPlaying = false
    @State private var roundID = UUID()

    var body: some View {
        VStack(spacing: 14) {
            HStack {
                ScorePill(title: "SCORE", value: "\(score)")
                Spacer()
                ScorePill(title: "TIME", value: "\(timeRemaining)s")
                ScorePill(title: "BEST", value: "\(bestScore)")
            }
            .padding(.horizontal)

            GeometryReader { geo in
                ZStack {
                    RoundedRectangle(cornerRadius: 22, style: .continuous)
                        .fill(Color.cyan.opacity(0.12))

                    if isPlaying {
                        ForEach(balloons) { b in
                            ZStack {
                                Image(systemName: b.isBomb ? "exclamationmark.triangle.fill" : "balloon.fill")
                                    .font(.system(size: 46))
                                    .foregroundStyle(b.color)
                                if !b.isBomb && b.points > 1 {
                                    Text("+\(b.points)")
                                        .font(.caption.bold())
                                        .foregroundStyle(.white)
                                        .offset(y: -6)
                                }
                            }
                            .position(x: b.x * geo.size.width, y: b.y * geo.size.height)
                            .onTapGesture {
                                popBalloon(b)
                            }
                        }
                    } else {
                        VStack(spacing: 10) {
                            Image(systemName: "balloon.fill")
                                .font(.system(size: 48))
                                .foregroundStyle(.pink)
                            Text("Pop rising balloons! Gold = +3, avoid black bombs (-3).")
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

            Button(isPlaying ? "Restart" : "Start") {
                startGame()
            }
            .buttonStyle(.borderedProminent)
            .padding(.horizontal)
        }
        .padding(.vertical)
        .navigationTitle("Balloon Pop")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func startGame() {
        roundID = UUID()
        let current = roundID
        score = 0
        timeRemaining = 25
        balloons = []
        isPlaying = true

        Task {
            var tick = 0
            while !Task.isCancelled {
                try? await Task.sleep(for: .milliseconds(40))
                guard current == roundID, isPlaying else { return }
                tick += 1

                for i in balloons.indices {
                    balloons[i].y -= balloons[i].speed
                }
                balloons.removeAll { $0.y < -0.1 }

                if tick % 10 == 0 {
                    spawnBalloon()
                }
                if tick % 25 == 0 {
                    if timeRemaining > 1 {
                        timeRemaining -= 1
                    } else {
                        timeRemaining = 0
                        isPlaying = false
                        if score > bestScore { bestScore = score }
                        return
                    }
                }
            }
        }
    }

    private func spawnBalloon() {
        let roll = Int.random(in: 0..<10)
        let isBomb = roll == 0
        let isGold = roll == 1
        let color: Color = isBomb ? .primary : (isGold ? .yellow : [.pink, .red, .blue, .green, .purple].randomElement()!)
        let pts = isBomb ? -3 : (isGold ? 3 : 1)
        balloons.append(
            Balloon(
                x: CGFloat.random(in: 0.12...0.88),
                y: 1.08,
                speed: CGFloat.random(in: 0.012...0.024),
                color: color,
                points: pts,
                isBomb: isBomb
            )
        )
    }

    private func popBalloon(_ balloon: Balloon) {
        balloons.removeAll { $0.id == balloon.id }
        score = max(0, score + balloon.points)
    }
}

// MARK: - 10. Reaction Race

struct ReactionRaceView: View {
    private enum Phase {
        case idle, waiting, ready, tooSoon, result
    }

    @AppStorage("best_reactionRace") private var bestMs = 0
    @State private var phase: Phase = .idle
    @State private var startDate = Date()
    @State private var lastMs = 0
    @State private var roundID = UUID()

    private var bgColor: Color {
        switch phase {
        case .idle: Color(.secondarySystemBackground)
        case .waiting: .red
        case .ready: .green
        case .tooSoon: .orange
        case .result: .blue
        }
    }

    private var headline: String {
        switch phase {
        case .idle: "Tap to Start"
        case .waiting: "Wait for Green..."
        case .ready: "TAP NOW!"
        case .tooSoon: "Too Soon! Tap to Retry"
        case .result: "\(lastMs) ms"
        }
    }

    var body: some View {
        VStack(spacing: 18) {
            HStack {
                ScorePill(title: "LAST", value: lastMs > 0 ? "\(lastMs) ms" : "--")
                Spacer()
                ScorePill(title: "BEST", value: bestMs > 0 ? "\(bestMs) ms" : "--")
            }
            .padding(.horizontal)

            RoundedRectangle(cornerRadius: 26, style: .continuous)
                .fill(bgColor)
                .overlay(
                    VStack(spacing: 10) {
                        Image(systemName: phase == .ready ? "bolt.fill" : "hand.tap.fill")
                            .font(.system(size: 52, weight: .bold))
                        Text(headline)
                            .font(.title.bold())
                        if phase == .result {
                            Text("Tap anywhere to try again")
                                .font(.subheadline)
                                .opacity(0.85)
                        }
                    }
                    .foregroundStyle(phase == .idle ? Color.primary : Color.white)
                )
                .padding()
                .onTapGesture {
                    handleTap()
                }
        }
        .navigationTitle("Reaction Race")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func handleTap() {
        switch phase {
        case .idle, .tooSoon, .result:
            startWait()
        case .waiting:
            roundID = UUID()
            phase = .tooSoon
        case .ready:
            let ms = max(1, Int(Date().timeIntervalSince(startDate) * 1000))
            lastMs = ms
            if bestMs == 0 || ms < bestMs { bestMs = ms }
            phase = .result
        }
    }

    private func startWait() {
        roundID = UUID()
        let current = roundID
        phase = .waiting
        let delay = Double.random(in: 1.5...4.2)
        Task {
            try? await Task.sleep(for: .seconds(delay))
            guard current == roundID, phase == .waiting else { return }
            startDate = Date()
            phase = .ready
        }
    }
}
