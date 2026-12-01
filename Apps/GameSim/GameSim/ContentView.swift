import SwiftUI

// MARK: - Game Library Hub

enum GameCategory: String, CaseIterable, Identifiable {
    case all = "All"
    case puzzle = "Puzzle"
    case arcade = "Arcade"
    case classic = "Classic"
    case sports = "Sports"
    case strategy = "Strategy"

    var id: String { rawValue }
}

enum MiniGame: String, CaseIterable, Identifiable, Hashable {
    case game2048 = "2048"
    case snake = "Snake"
    case minesweeper = "Minesweeper"
    case memory = "Memory Match"
    case ticTacToe = "Tic-Tac-Toe"
    case speedTap = "Speed Tap"
    case colorMatch = "Color Match"
    case wordScramble = "Word Scramble"
    case numberRush = "Number Rush"
    case quickMath = "Quick Math"
    case oddOneOut = "Odd One Out"
    case patternPop = "Pattern Pop"
    case dotConnect = "Dot Connect"
    case tileFlip = "Tile Flip"
    case shapeShift = "Shape Shift"
    case balloonPop = "Balloon Pop"
    case reactionRace = "Reaction Race"
    case coinCollector = "Coin Collector"
    case laneSwitch = "Lane Switch"
    case pong = "Pong"
    case brickBreaker = "Brick Breaker"
    case airHockey = "Air Hockey"
    case targetPractice = "Target Practice"
    case dodgeBall = "Dodge Ball"
    case mazeRunner = "Maze Runner"
    case checkers = "Checkers"
    case reversi = "Reversi"
    case connectFour = "Connect Four"
    case gomoku = "Gomoku"
    case dotsAndBoxes = "Dots & Boxes"
    case hangman = "Hangman"
    case wordSearch = "Word Search"
    case anagrams = "Anagrams"
    case boggle = "Boggle"
    case crossword = "Mini Crossword"
    case sudoku = "Sudoku"
    case kakuro = "Kakuro"
    case nonogram = "Nonogram"
    case mastermind = "Mastermind"
    case trivia = "Trivia Rush"
    case geography = "Geo Quiz"
    case capitals = "Capital Quiz"
    case flags = "Flag Finder"
    case animals = "Animal Trivia"
    case blackjack = "Blackjack"
    case solitaire = "Solitaire"
    case poker = "Five Card Poker"
    case hearts = "Hearts"
    case spades = "Spades"
    case basketball = "Basketball"
    case soccer = "Penalty Kicks"
    case football = "Field Goal"
    case bowling = "Bowling"
    case darts = "Darts"
    case archery = "Archery"

    var id: String { rawValue }

    var subtitle: String {
        switch self {
        case .game2048: "Slide & merge tiles"
        case .snake: "Classic arcade grid"
        case .minesweeper: "Clear the minefield"
        case .memory: "Flip & match pairs"
        case .ticTacToe: "vs Bot or 2-Player"
        case .speedTap: "Tap as fast as you can"
        case .colorMatch: "Match the target color"
        case .wordScramble: "Unscramble fast"
        case .numberRush: "Beat the number clock"
        case .quickMath: "Solve in a flash"
        case .oddOneOut: "Spot the outsider"
        case .patternPop: "Follow the sequence"
        case .dotConnect: "Link matching dots"
        case .tileFlip: "Reveal the hidden tile"
        case .shapeShift: "Match shapes and shifts"
        case .balloonPop: "Pop the moving target"
        case .reactionRace: "Test your reflexes"
        case .coinCollector: "Collect every coin"
        case .laneSwitch: "Switch lanes quickly"
        case .pong: "Classic paddle rally"
        case .brickBreaker: "Break every brick"
        case .airHockey: "First to score"
        case .targetPractice: "Hit the bullseye"
        case .dodgeBall: "Stay in motion"
        case .mazeRunner: "Find the exit"
        case .checkers: "Classic board duel"
        case .reversi: "Outflank every piece"
        case .connectFour: "Line up four"
        case .gomoku: "Build five in a row"
        case .dotsAndBoxes: "Claim the boxes"
        case .hangman: "Guess the word"
        case .wordSearch: "Find hidden words"
        case .anagrams: "Reorder every letter"
        case .boggle: "Make as many words"
        case .crossword: "Solve a mini grid"
        case .sudoku: "Complete the grid"
        case .kakuro: "Fill the sums"
        case .nonogram: "Reveal the picture"
        case .mastermind: "Crack the code"
        case .trivia: "Answer before time"
        case .geography: "Name the location"
        case .capitals: "Match world capitals"
        case .flags: "Identify the flag"
        case .animals: "Name that animal"
        case .blackjack: "Hit, stand, or win"
        case .solitaire: "Clear the deck"
        case .poker: "Make the best hand"
        case .hearts: "Avoid penalty points"
        case .spades: "Bid and take tricks"
        case .basketball: "Sink the basket"
        case .soccer: "Beat the goalkeeper"
        case .football: "Kick through the posts"
        case .bowling: "Knock down the pins"
        case .darts: "Score on the board"
        case .archery: "Aim for the center"
        }
    }

    var category: GameCategory {
        switch self {
        case .game2048, .minesweeper, .memory: .puzzle
        case .snake, .speedTap, .colorMatch, .wordScramble, .numberRush, .quickMath,
             .oddOneOut, .patternPop, .dotConnect, .tileFlip, .shapeShift, .balloonPop,
             .reactionRace, .coinCollector, .laneSwitch, .pong, .brickBreaker, .airHockey,
             .targetPractice, .dodgeBall, .mazeRunner, .darts, .archery: .arcade
        case .ticTacToe, .checkers, .reversi, .connectFour, .gomoku, .dotsAndBoxes,
             .hangman, .wordSearch, .anagrams, .boggle, .crossword, .sudoku, .kakuro,
             .nonogram, .mastermind, .trivia, .geography, .capitals, .flags, .animals,
             .blackjack, .solitaire, .poker, .hearts, .spades: .classic
        case .basketball, .soccer, .football, .bowling: .sports
        }
    }

    var icon: String {
        switch self {
        case .game2048: "square.grid.2x2.fill"
        case .snake: "scribble.variable"
        case .minesweeper: "flag.fill"
        case .memory: "rectangle.on.rectangle.angled"
        case .ticTacToe: "number"
        case .speedTap, .reactionRace, .targetPractice: "bolt.fill"
        case .colorMatch, .patternPop, .shapeShift: "circle.grid.3x3.fill"
        case .wordScramble, .hangman, .wordSearch, .anagrams, .boggle, .crossword:
            "textformat"
        case .numberRush, .quickMath, .sudoku, .kakuro: "123.rectangle.fill"
        case .oddOneOut, .mastermind: "eye.fill"
        case .dotConnect, .dotsAndBoxes: "point.topleft.down.curvedto.point.bottomright.fill"
        case .tileFlip, .nonogram: "square.grid.2x2"
        case .balloonPop: "balloon.fill"
        case .coinCollector: "circle.circle.fill"
        case .laneSwitch, .dodgeBall, .mazeRunner: "arrow.left.arrow.right"
        case .pong, .airHockey: "figure.table.tennis"
        case .brickBreaker: "square.stack.3d.down.right.fill"
        case .checkers, .reversi, .connectFour, .gomoku:
            "checkerboard.rectangle"
        case .trivia, .geography, .capitals, .flags, .animals: "questionmark.circle.fill"
        case .blackjack, .solitaire, .poker, .hearts, .spades: "suit.spade.fill"
        case .basketball: "basketball.fill"
        case .soccer: "soccerball"
        case .football: "football.fill"
        case .bowling: "figure.bowling"
        case .darts: "target"
        case .archery: "figure.archery"
        }
    }

    var gradient: [Color] {
        switch self {
        case .game2048: [.orange, .red]
        case .snake: [.green, .teal]
        case .minesweeper: [.blue, .indigo]
        case .memory: [.purple, .pink]
        case .ticTacToe: [.cyan, .blue]
        case .speedTap, .reactionRace, .targetPractice: [.yellow, .orange]
        case .colorMatch, .patternPop, .shapeShift: [.pink, .purple]
        case .wordScramble, .hangman, .wordSearch, .anagrams, .boggle, .crossword:
            [.indigo, .blue]
        case .numberRush, .quickMath, .sudoku, .kakuro: [.mint, .green]
        case .oddOneOut, .mastermind: [.red, .pink]
        case .dotConnect, .dotsAndBoxes: [.teal, .cyan]
        case .tileFlip, .nonogram: [.orange, .yellow]
        case .balloonPop: [.pink, .red]
        case .coinCollector: [.yellow, .brown]
        case .laneSwitch, .dodgeBall, .mazeRunner: [.cyan, .indigo]
        case .pong, .airHockey: [.green, .blue]
        case .brickBreaker: [.orange, .purple]
        case .checkers, .reversi, .connectFour, .gomoku:
            [.gray, .black]
        case .trivia, .geography, .capitals, .flags, .animals: [.blue, .purple]
        case .blackjack, .solitaire, .poker, .hearts, .spades: [.green, .mint]
        case .basketball: [.orange, .brown]
        case .soccer: [.green, .teal]
        case .football: [.brown, .orange]
        case .bowling: [.blue, .cyan]
        case .darts, .archery: [.red, .orange]
        }
    }
}

struct ContentView: View {
    @State private var selectedCategory: GameCategory = .all
    @State private var searchText = ""
    @State private var navigationPath: [MiniGame] = []

    @AppStorage("highScore_2048") private var best2048 = 0
    @AppStorage("highScore_snake") private var bestSnake = 0
    @AppStorage("bestTime_minesweeper") private var bestMineTime = 0
    @AppStorage("bestMoves_memory") private var bestMemoryMoves = 0
    @AppStorage("wins_tictactoe") private var ticTacToeWins = 0

    private let columns = [
        GridItem(.flexible(), spacing: 14),
        GridItem(.flexible(), spacing: 14)
    ]

    private var filteredGames: [MiniGame] {
        MiniGame.allCases.filter { game in
            let matchesCategory = selectedCategory == .all || game.category == selectedCategory
            let matchesSearch = searchText.isEmpty
                || game.rawValue.localizedCaseInsensitiveContains(searchText)
                || game.subtitle.localizedCaseInsensitiveContains(searchText)
            return matchesCategory && matchesSearch
        }
    }

    var body: some View {
        NavigationStack(path: $navigationPath) {
            ScrollView {
                VStack(alignment: .leading, spacing: 18) {
                    categoryPicker

                    LazyVGrid(columns: columns, spacing: 14) {
                        ForEach(filteredGames) { game in
                            NavigationLink(value: game) {
                                GameCardView(game: game, statText: statText(for: game))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding()
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("Offline Arcade")
            .searchable(text: $searchText, prompt: "Search games")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        if let pick = filteredGames.randomElement() {
                            navigationPath.append(pick)
                        }
                    } label: {
                        Label("Random Game", systemImage: "die.face.5.fill")
                    }
                    .disabled(filteredGames.isEmpty)
                }
            }
            .navigationDestination(for: MiniGame.self) { game in
                destinationView(for: game)
            }
        }
    }

    private var categoryPicker: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(GameCategory.allCases) { category in
                    Button {
                        withAnimation(.snappy) {
                            selectedCategory = category
                        }
                    } label: {
                        Text(category.rawValue)
                            .font(.subheadline.weight(.semibold))
                            .padding(.horizontal, 14)
                            .padding(.vertical, 8)
                            .background(
                                selectedCategory == category
                                    ? Color.accentColor
                                    : Color(.secondarySystemGroupedBackground)
                            )
                            .foregroundStyle(selectedCategory == category ? .white : .primary)
                            .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
        }
    }

    @ViewBuilder
    private func destinationView(for game: MiniGame) -> some View {
        switch game {
        case .game2048: Game2048View()
        case .snake: SnakeGameView()
        case .minesweeper: MinesweeperView()
        case .memory: MemoryMatchView()
        case .ticTacToe: TicTacToeView()
        case .speedTap: SpeedTapView()
        case .colorMatch: ColorMatchView()
        case .wordScramble: WordScrambleView()
        case .numberRush: NumberRushView()
        case .quickMath: QuickMathView()
        case .oddOneOut: OddOneOutView()
        case .patternPop: PatternPopView()
        case .dotConnect: DotConnectView()
        case .tileFlip: TileFlipView()
        case .shapeShift: ShapeShiftView()
        case .balloonPop: BalloonPopView()
        case .reactionRace: ReactionRaceView()
        case .coinCollector: CoinCollectorView()
        case .laneSwitch: LaneSwitchView()
        case .pong: PongView()
        case .brickBreaker: BrickBreakerView()
        case .airHockey: AirHockeyView()
        case .targetPractice: TargetPracticeView()
        case .dodgeBall: DodgeBallView()
        case .mazeRunner: MazeRunnerView()
        case .checkers: CheckersView()
        case .reversi: ReversiView()
        case .connectFour: ConnectFourView()
        case .gomoku: GomokuView()
        case .dotsAndBoxes: DotsAndBoxesView()
        case .hangman: HangmanView()
        case .wordSearch: WordSearchView()
        case .anagrams: AnagramsView()
        case .boggle: BoggleView()
        case .crossword: MiniCrosswordView()
        case .sudoku: SudokuView()
        case .kakuro: KakuroView()
        case .nonogram: NonogramView()
        case .mastermind: MastermindView()
        case .trivia: TriviaRushView()
        case .geography: GeoQuizView()
        case .capitals: CapitalQuizView()
        case .flags: FlagFinderView()
        case .animals: AnimalTriviaView()
        case .blackjack: BlackjackView()
        case .solitaire: SolitaireView()
        case .poker: FiveCardPokerView()
        case .hearts: HeartsView()
        case .spades: SpadesView()
        case .basketball: BasketballView()
        case .soccer: PenaltyKicksView()
        case .football: FieldGoalView()
        case .bowling: BowlingView()
        case .darts: DartsView()
        case .archery: ArcheryView()
        }
    }

    private func statText(for game: MiniGame) -> String {
        let ud = UserDefaults.standard
        switch game {
        case .game2048:
            return best2048 > 0 ? "Best: \(best2048)" : "No score yet"
        case .snake:
            return bestSnake > 0 ? "Best: \(bestSnake)" : "No score yet"
        case .minesweeper:
            return bestMineTime > 0 ? "Best: \(bestMineTime)s" : "Unbeaten"
        case .memory:
            return bestMemoryMoves > 0 ? "Best: \(bestMemoryMoves) moves" : "Not played"
        case .ticTacToe:
            return ticTacToeWins > 0 ? "Wins: \(ticTacToeWins)" : "Ready to play"
        case .speedTap:
            let v = ud.integer(forKey: "best_speedTap")
            return v > 0 ? "Best: \(v) taps" : "Ready to play"
        case .colorMatch:
            let v = ud.integer(forKey: "best_colorMatch")
            return v > 0 ? "Best: \(v)" : "Ready to play"
        case .numberRush:
            let v = ud.integer(forKey: "best_numberRush")
            return v > 0 ? String(format: "Best: %.1fs", Double(v) / 10.0) : "Ready to play"
        case .quickMath:
            let v = ud.integer(forKey: "best_quickMath")
            return v > 0 ? "Best: \(v)" : "Ready to play"
        case .oddOneOut:
            let v = ud.integer(forKey: "best_oddOneOut")
            return v > 0 ? "Best: Lv \(v)" : "Ready to play"
        case .patternPop:
            let v = ud.integer(forKey: "best_patternPop")
            return v > 0 ? "Best: Lv \(v)" : "Ready to play"
        case .tileFlip:
            let v = ud.integer(forKey: "best_tileFlip")
            return v > 0 ? "Best: \(v) moves" : "Ready to play"
        case .shapeShift:
            let v = ud.integer(forKey: "best_shapeShift")
            return v > 0 ? "Best: \(v)" : "Ready to play"
        case .balloonPop:
            let v = ud.integer(forKey: "best_balloonPop")
            return v > 0 ? "Best: \(v)" : "Ready to play"
        case .reactionRace:
            let v = ud.integer(forKey: "best_reactionRace")
            return v > 0 ? "Best: \(v) ms" : "Ready to play"
        case .dotConnect:
            let v = ud.integer(forKey: "best_dotConnect")
            return v > 0 ? "Solved: \(v)" : "Ready to play"
        case .coinCollector:
            let v = ud.integer(forKey: "best_coinCollector")
            return v > 0 ? "Best: \(v)" : "Ready to play"
        case .laneSwitch:
            let v = ud.integer(forKey: "best_laneSwitch")
            return v > 0 ? "Best: \(v)" : "Ready to play"
        case .pong, .airHockey, .checkers, .reversi, .connectFour, .gomoku, .dotsAndBoxes,
             .mastermind, .hangman, .wordSearch, .crossword, .sudoku, .kakuro, .nonogram,
             .solitaire, .hearts, .spades, .soccer:
            let keyMap: [MiniGame: String] = [
                .pong: "wins_pong", .airHockey: "wins_airHockey", .checkers: "wins_checkers",
                .reversi: "wins_reversi", .connectFour: "wins_connectFour", .gomoku: "wins_gomoku",
                .dotsAndBoxes: "wins_dotsAndBoxes", .mastermind: "wins_mastermind",
                .hangman: "wins_hangman", .wordSearch: "wins_wordSearch",
                .crossword: "wins_crossword", .sudoku: "wins_sudoku", .kakuro: "wins_kakuro",
                .nonogram: "wins_nonogram", .solitaire: "wins_solitaire", .hearts: "wins_hearts",
                .spades: "wins_spades", .soccer: "wins_soccer"
            ]
            let v = ud.integer(forKey: keyMap[game] ?? "")
            return v > 0 ? "Wins: \(v)" : "Ready to play"
        case .brickBreaker, .targetPractice, .wordScramble, .anagrams, .boggle,
             .trivia, .geography, .capitals, .flags, .animals, .basketball, .bowling, .archery:
            let keyMap: [MiniGame: String] = [
                .brickBreaker: "best_brickBreaker", .targetPractice: "best_targetPractice",
                .wordScramble: "best_wordScramble", .anagrams: "best_anagrams",
                .boggle: "best_boggle", .trivia: "best_trivia", .geography: "best_geography",
                .capitals: "best_capitals", .flags: "best_flags", .animals: "best_animals",
                .basketball: "best_basketball", .bowling: "best_bowling", .archery: "best_archery"
            ]
            let v = ud.integer(forKey: keyMap[game] ?? "")
            return v > 0 ? "Best: \(v)" : "Ready to play"
        case .dodgeBall:
            let v = ud.integer(forKey: "best_dodgeBall")
            return v > 0 ? "Best: \(v)s" : "Ready to play"
        case .mazeRunner:
            let v = ud.integer(forKey: "best_mazeRunner")
            return v > 0 ? "Best: \(v) moves" : "Ready to play"
        case .darts:
            let v = ud.integer(forKey: "best_darts")
            return v > 0 ? "Best: \(v) darts" : "Ready to play"
        case .blackjack:
            let v = ud.integer(forKey: "chips_blackjack")
            return v > 0 ? "Chips: $\(v)" : "Ready to play"
        case .poker:
            let v = ud.integer(forKey: "chips_poker")
            return v > 0 ? "Chips: $\(v)" : "Ready to play"
        case .football:
            let v = ud.integer(forKey: "best_football")
            return v > 0 ? "Best: \(v) yd" : "Ready to play"
        }
    }
}

private struct GameCardView: View {
    let game: MiniGame
    let statText: String

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Image(systemName: game.icon)
                    .font(.title2.weight(.bold))
                    .foregroundStyle(.white)
                    .frame(width: 44, height: 44)
                    .background(.white.opacity(0.22))
                    .clipShape(RoundedRectangle(cornerRadius: 12))

                Spacer()

                Text(game.category.rawValue)
                    .font(.caption2.weight(.bold))
                    .foregroundStyle(.white.opacity(0.9))
                    .padding(.horizontal, 8)
                    .padding(.vertical, 4)
                    .background(.black.opacity(0.18))
                    .clipShape(Capsule())
            }

            Spacer(minLength: 4)

            VStack(alignment: .leading, spacing: 3) {
                Text(game.rawValue)
                    .font(.headline.weight(.bold))
                    .foregroundStyle(.white)

                Text(game.subtitle)
                    .font(.caption)
                    .foregroundStyle(.white.opacity(0.85))
                    .lineLimit(1)
            }

            Text(statText)
                .font(.caption2.weight(.semibold))
                .foregroundStyle(.white)
                .padding(.horizontal, 8)
                .padding(.vertical, 4)
                .background(.white.opacity(0.2))
                .clipShape(Capsule())
        }
        .padding(14)
        .frame(maxWidth: .infinity, minHeight: 162, alignment: .leading)
        .background(
            LinearGradient(
                colors: game.gradient,
                startPoint: .topLeading,
                endPoint: .bottomTrailing
            )
        )
        .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
        .shadow(color: game.gradient.first?.opacity(0.25) ?? .clear, radius: 8, y: 4)
    }
}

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

// MARK: - 2. Snake

struct SnakeGameView: View {
    struct Point: Equatable, Hashable {
        var x: Int
        var y: Int
    }

    enum SnakeDirection {
        case up, down, left, right

        func isOpposite(to other: SnakeDirection) -> Bool {
            switch (self, other) {
            case (.up, .down), (.down, .up), (.left, .right), (.right, .left): true
            default: false
            }
        }
    }

    private let gridSize = 15
    @AppStorage("highScore_snake") private var bestScore = 0
    @State private var snake: [Point] = [Point(x: 7, y: 7), Point(x: 6, y: 7), Point(x: 5, y: 7)]
    @State private var direction: SnakeDirection = .right
    @State private var queuedDirection: SnakeDirection = .right
    @State private var food = Point(x: 11, y: 7)
    @State private var score = 0
    @State private var isPlaying = false
    @State private var isGameOver = false

    var body: some View {
        VStack(spacing: 16) {
            HStack(spacing: 12) {
                ScorePill(title: "SCORE", value: "\(score)")
                ScorePill(title: "BEST", value: "\(bestScore)")
                Spacer()
                Button {
                    if isGameOver {
                        resetGame(startImmediately: true)
                    } else {
                        isPlaying.toggle()
                    }
                } label: {
                    Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                        .font(.headline)
                        .frame(width: 44, height: 44)
                        .background(Color.accentColor)
                        .foregroundStyle(.white)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                }
            }
            .padding(.horizontal)

            ZStack {
                Canvas { context, size in
                    let cellW = size.width / CGFloat(gridSize)
                    let cellH = size.height / CGFloat(gridSize)

                    // Subtle checkerboard
                    for y in 0..<gridSize {
                        for x in 0..<gridSize {
                            let rect = CGRect(x: CGFloat(x) * cellW, y: CGFloat(y) * cellH, width: cellW, height: cellH)
                            let shade: Color = (x + y).isMultiple(of: 2)
                                ? Color(.secondarySystemBackground)
                                : Color(.tertiarySystemBackground)
                            context.fill(Path(rect), with: .color(shade))
                        }
                    }

                    // Food
                    let foodRect = CGRect(
                        x: CGFloat(food.x) * cellW + 3,
                        y: CGFloat(food.y) * cellH + 3,
                        width: cellW - 6,
                        height: cellH - 6
                    )
                    context.fill(Path(ellipseIn: foodRect), with: .color(.red))

                    // Snake
                    for (idx, seg) in snake.enumerated() {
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
                .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 16, style: .continuous)
                        .stroke(Color(.separator), lineWidth: 1)
                )

                if !isPlaying {
                    VStack(spacing: 10) {
                        Text(isGameOver ? "Game Over" : "Ready?")
                            .font(.title.bold())
                        if isGameOver {
                            Text("Score: \(score)")
                                .font(.headline)
                                .foregroundStyle(.secondary)
                        }
                        Button(isGameOver ? "Play Again" : "Start") {
                            if isGameOver {
                                resetGame(startImmediately: true)
                            } else {
                                isPlaying = true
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
                            turn(dx > 0 ? .right : .left)
                        } else {
                            turn(dy > 0 ? .down : .up)
                        }
                    }
            )
            .sensoryFeedback(.impact(flexibility: .rigid), trigger: score)
            .sensoryFeedback(.error, trigger: isGameOver)

            // On-screen D-Pad for one-handed play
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
        .task(id: isPlaying) {
            guard isPlaying else { return }
            while isPlaying && !Task.isCancelled {
                let speedMs = max(85, 185 - score * 4)
                try? await Task.sleep(for: .milliseconds(speedMs))
                if isPlaying && !Task.isCancelled {
                    step()
                }
            }
        }
        .onDisappear {
            isPlaying = false
        }
    }

    private func dpadButton(_ icon: String, dir: SnakeDirection) -> some View {
        Button {
            turn(dir)
        } label: {
            Image(systemName: icon)
                .font(.title3.bold())
                .frame(width: 56, height: 44)
                .background(Color(.secondarySystemFill))
                .clipShape(RoundedRectangle(cornerRadius: 12))
        }
        .buttonStyle(.plain)
    }

    private func turn(_ newDir: SnakeDirection) {
        if !isPlaying && !isGameOver {
            isPlaying = true
        }
        guard !direction.isOpposite(to: newDir) else { return }
        queuedDirection = newDir
    }

    private func step() {
        direction = queuedDirection
        guard let head = snake.first else { return }

        var next = head
        switch direction {
        case .up: next.y -= 1
        case .down: next.y += 1
        case .left: next.x -= 1
        case .right: next.x += 1
        }

        // Wall collision
        if next.x < 0 || next.x >= gridSize || next.y < 0 || next.y >= gridSize {
            isPlaying = false
            isGameOver = true
            return
        }

        let willEat = (next == food)
        let bodyToCheck = willEat ? snake : Array(snake.dropLast())
        if bodyToCheck.contains(next) {
            isPlaying = false
            isGameOver = true
            return
        }

        snake.insert(next, at: 0)
        if willEat {
            score += 1
            if score > bestScore { bestScore = score }
            spawnFood()
        } else {
            snake.removeLast()
        }
    }

    private func spawnFood() {
        var open: [Point] = []
        let occupied = Set(snake)
        for y in 0..<gridSize {
            for x in 0..<gridSize {
                let p = Point(x: x, y: y)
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

    private func resetGame(startImmediately: Bool) {
        snake = [Point(x: 7, y: 7), Point(x: 6, y: 7), Point(x: 5, y: 7)]
        direction = .right
        queuedDirection = .right
        score = 0
        isGameOver = false
        spawnFood()
        isPlaying = startImmediately
    }
}

// MARK: - 3. Minesweeper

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
    @State private var elapsedSeconds = 0

    enum MineGameState { case playing, won, lost }

    private var flagsRemaining: Int {
        totalMines - cells.filter(\.isFlagged).count
    }

    var body: some View {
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
                            handleTap(at: cell.id)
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
                Label("Field Cleared in \(elapsedSeconds)s!", systemImage: "trophy.fill")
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
        .padding(.top)
        .navigationTitle("Minesweeper")
        .navigationBarTitleDisplayMode(.inline)
        .task(id: hasGeneratedMines && gameState == .playing) {
            guard hasGeneratedMines && gameState == .playing else { return }
            while gameState == .playing && !Task.isCancelled {
                try? await Task.sleep(for: .seconds(1))
                if gameState == .playing && !Task.isCancelled {
                    elapsedSeconds += 1
                }
            }
        }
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

    private func handleTap(at index: Int) {
        guard gameState == .playing else { return }
        if isFlagMode {
            toggleFlag(at: index)
            return
        }
        guard !cells[index].isFlagged && !cells[index].isRevealed else { return }

        if !hasGeneratedMines {
            placeMines(avoiding: index)
            hasGeneratedMines = true
        }

        if cells[index].isMine {
            trippedMineID = index
            for i in cells.indices where cells[i].isMine {
                cells[i].isRevealed = true
            }
            gameState = .lost
            return
        }

        revealRegion(from: index)
        checkWin()
    }

    private func toggleFlag(at index: Int) {
        guard gameState == .playing, !cells[index].isRevealed else { return }
        cells[index].isFlagged.toggle()
    }

    private func placeMines(avoiding safeIndex: Int) {
        let safeZone = Set([safeIndex] + neighbors(of: safeIndex))
        let candidates = cells.indices.filter { !safeZone.contains($0) }.shuffled()
        for idx in candidates.prefix(totalMines) {
            cells[idx].isMine = true
        }
        for idx in cells.indices where !cells[idx].isMine {
            cells[idx].adjacentMines = neighbors(of: idx).filter { cells[$0].isMine }.count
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
                for n in neighbors(of: current) where !visited.contains(n) && !cells[n].isRevealed && !cells[n].isMine {
                    visited.insert(n)
                    queue.append(n)
                }
            }
        }
    }

    private func checkWin() {
        let unrevealedSafe = cells.contains { !$0.isMine && !$0.isRevealed }
        if !unrevealedSafe {
            gameState = .won
            if bestTime == 0 || elapsedSeconds < bestTime {
                bestTime = max(1, elapsedSeconds)
            }
        }
    }

    private func neighbors(of index: Int) -> [Int] {
        let r = index / cols
        let c = index % cols
        var result: [Int] = []
        for dr in -1...1 {
            for dc in -1...1 where !(dr == 0 && dc == 0) {
                let nr = r + dr
                let nc = c + dc
                if nr >= 0 && nr < rows && nc >= 0 && nc < cols {
                    result.append(nr * cols + nc)
                }
            }
        }
        return result
    }

    private func resetBoard() {
        cells = (0..<(rows * cols)).map { Cell(id: $0) }
        hasGeneratedMines = false
        gameState = .playing
        trippedMineID = nil
        elapsedSeconds = 0
    }
}

// MARK: - 4. Memory Match

struct MemoryMatchView: View {
    struct Card: Identifiable {
        let id = UUID()
        let symbol: String
        let color: Color
        var isFaceUp = false
        var isMatched = false
    }

    @AppStorage("bestMoves_memory") private var bestMoves = 0
    @State private var cards: [Card] = []
    @State private var firstPickIndex: Int?
    @State private var isLocked = false
    @State private var moves = 0
    @State private var matches = 0
    @State private var roundID = UUID()

    private let symbols: [(String, Color)] = [
        ("flame.fill", .orange),
        ("bolt.fill", .yellow),
        ("drop.fill", .blue),
        ("leaf.fill", .green),
        ("moon.stars.fill", .indigo),
        ("heart.fill", .pink),
        ("star.fill", .purple),
        ("hare.fill", .teal)
    ]

    var body: some View {
        VStack(spacing: 18) {
            HStack(spacing: 12) {
                ScorePill(title: "MOVES", value: "\(moves)")
                ScorePill(title: "BEST", value: bestMoves > 0 ? "\(bestMoves)" : "—")
                Spacer()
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

            let columns = Array(repeating: GridItem(.flexible(), spacing: 10), count: 4)
            LazyVGrid(columns: columns, spacing: 10) {
                ForEach(cards.indices, id: \.self) { idx in
                    let card = cards[idx]
                    ZStack {
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .fill(card.isFaceUp || card.isMatched ? Color(.secondarySystemBackground) : Color.accentColor)
                            .overlay(
                                RoundedRectangle(cornerRadius: 14, style: .continuous)
                                    .stroke(card.isMatched ? card.color : .clear, lineWidth: 2.5)
                            )

                        if card.isFaceUp || card.isMatched {
                            Image(systemName: card.symbol)
                                .font(.title.bold())
                                .foregroundStyle(card.color)
                        } else {
                            Image(systemName: "questionmark")
                                .font(.title3.bold())
                                .foregroundStyle(.white.opacity(0.75))
                        }
                    }
                    .aspectRatio(1, contentMode: .fit)
                    .rotation3DEffect(.degrees(card.isFaceUp || card.isMatched ? 0 : 180), axis: (x: 0, y: 1, z: 0))
                    .opacity(card.isMatched ? 0.85 : 1)
                    .onTapGesture {
                        flipCard(at: idx)
                    }
                }
            }
            .padding(.horizontal)
            .sensoryFeedback(.success, trigger: matches)

            if matches == symbols.count {
                VStack(spacing: 10) {
                    Text("Matched all pairs in \(moves) moves!")
                        .font(.headline)
                        .foregroundStyle(.green)
                    Button("Play Again") {
                        startNewGame()
                    }
                    .buttonStyle(.borderedProminent)
                }
            }

            Spacer()
        }
        .padding(.top)
        .navigationTitle("Memory Match")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            if cards.isEmpty { startNewGame() }
        }
    }

    private func startNewGame() {
        roundID = UUID()
        var deck: [Card] = []
        for (sym, col) in symbols {
            deck.append(Card(symbol: sym, color: col))
            deck.append(Card(symbol: sym, color: col))
        }
        cards = deck.shuffled()
        firstPickIndex = nil
        isLocked = false
        moves = 0
        matches = 0
    }

    private func flipCard(at index: Int) {
        guard !isLocked, !cards[index].isFaceUp, !cards[index].isMatched else { return }

        withAnimation(.spring(duration: 0.3)) {
            cards[index].isFaceUp = true
        }

        if let first = firstPickIndex {
            moves += 1
            firstPickIndex = nil

            if cards[first].symbol == cards[index].symbol {
                cards[first].isMatched = true
                cards[index].isMatched = true
                matches += 1
                if matches == symbols.count && (bestMoves == 0 || moves < bestMoves) {
                    bestMoves = moves
                }
            } else {
                isLocked = true
                let currentRound = roundID
                Task {
                    try? await Task.sleep(for: .milliseconds(650))
                    guard currentRound == roundID else { return }
                    withAnimation(.spring(duration: 0.3)) {
                        cards[first].isFaceUp = false
                        cards[index].isFaceUp = false
                    }
                    isLocked = false
                }
            }
        } else {
            firstPickIndex = index
        }
    }
}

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

// MARK: - Shared UI Component

struct ScorePill: View {
    let title: String
    let value: String

    var body: some View {
        VStack(spacing: 2) {
            Text(title)
                .font(.caption2.bold())
                .foregroundStyle(.secondary)
            Text(value)
                .font(.headline.bold().monospacedDigit())
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 6)
        .background(Color(.secondarySystemBackground))
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }
}
