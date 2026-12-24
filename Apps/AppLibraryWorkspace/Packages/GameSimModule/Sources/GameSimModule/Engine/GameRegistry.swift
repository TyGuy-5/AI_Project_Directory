import SwiftUI

enum GameCategory: String, CaseIterable, Identifiable {
    case all = "All"
    case simulations = "Simulations"
    case puzzle = "Puzzle"
    case arcade = "Arcade"
    case classic = "Classic"
    case sports = "Sports"

    var id: String { rawValue }
}

enum MiniGame: String, CaseIterable, Identifiable, Hashable {
    // 4 SceneKit 3D Neon Arcade Games
    case turboDrift3D = "Turbo Drift 3D"
    case starblazer3D = "Starblazer 3D"
    case neonRunner3D = "Neon Runner 3D"
    case cyberStack3D = "Cyber Stack 3D"

    // 5 Emergent Simulation Labs
    case alchemySandLab = "Alchemy Sand Lab"
    case polyRhythmOrbit = "PolyRhythm Orbit"
    case opticsPrismLab = "Optics & Prism Lab"
    case boidsTerrarium = "Boids Terrarium"
    case metroFlowEngineer = "Metro Flow Engineer"

    // Core & Puzzle
    case game2048 = "2048"
    case snake = "Snake"
    case minesweeper = "Minesweeper"
    case memory = "Memory Match"
    case ticTacToe = "Tic-Tac-Toe"

    // Arcade Reaction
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

    // Arcade Action
    case coinCollector = "Coin Collector"
    case laneSwitch = "Lane Switch"
    case pong = "Pong"
    case brickBreaker = "Brick Breaker"
    case airHockey = "Air Hockey"
    case targetPractice = "Target Practice"
    case dodgeBall = "Dodge Ball"
    case mazeRunner = "Maze Runner"

    // Board & Strategy
    case checkers = "Checkers"
    case reversi = "Reversi"
    case connectFour = "Connect Four"
    case gomoku = "Gomoku"
    case dotsAndBoxes = "Dots & Boxes"
    case mastermind = "Mastermind"

    // Word & Logic
    case hangman = "Hangman"
    case wordSearch = "Word Search"
    case anagrams = "Anagrams"
    case boggle = "Boggle"
    case crossword = "Mini Crossword"
    case sudoku = "Sudoku"
    case kakuro = "Kakuro"
    case nonogram = "Nonogram"

    // Quiz & Trivia
    case trivia = "Trivia Rush"
    case geography = "Geo Quiz"
    case capitals = "Capital Quiz"
    case flags = "Flag Finder"
    case animals = "Animal Trivia"

    // Card & Sports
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
        case .turboDrift3D: "Open-city 3D stunt driving"
        case .starblazer3D: "3D neon starfighter blitz"
        case .neonRunner3D: "3-lane 3D obstacle dash"
        case .cyberStack3D: "3D neon tower builder"
        case .alchemySandLab: "Cellular automata sandbox"
        case .polyRhythmOrbit: "Generative synth orbits"
        case .opticsPrismLab: "Ray-traced RGB prisms"
        case .boidsTerrarium: "Artificial life & charts"
        case .metroFlowEngineer: "Rail graph & express flow"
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
        case .alchemySandLab, .polyRhythmOrbit, .opticsPrismLab, .boidsTerrarium, .metroFlowEngineer:
            .simulations
        case .game2048, .minesweeper, .memory:
            .puzzle
        case .turboDrift3D, .starblazer3D, .neonRunner3D, .cyberStack3D,
             .snake, .speedTap, .colorMatch, .wordScramble, .numberRush, .quickMath,
             .oddOneOut, .patternPop, .dotConnect, .tileFlip, .shapeShift, .balloonPop,
             .reactionRace, .coinCollector, .laneSwitch, .pong, .brickBreaker, .airHockey,
             .targetPractice, .dodgeBall, .mazeRunner, .darts, .archery:
            .arcade
        case .ticTacToe, .checkers, .reversi, .connectFour, .gomoku, .dotsAndBoxes,
             .hangman, .wordSearch, .anagrams, .boggle, .crossword, .sudoku, .kakuro,
             .nonogram, .mastermind, .trivia, .geography, .capitals, .flags, .animals,
             .blackjack, .solitaire, .poker, .hearts, .spades:
            .classic
        case .basketball, .soccer, .football, .bowling:
            .sports
        }
    }

    var icon: String {
        switch self {
        case .turboDrift3D: "car.fill"
        case .starblazer3D: "airplane"
        case .neonRunner3D: "figure.run"
        case .cyberStack3D: "square.stack.3d.up.fill"
        case .alchemySandLab: "flame.fill"
        case .polyRhythmOrbit: "waveform.circle.fill"
        case .opticsPrismLab: "prism.fill"
        case .boidsTerrarium: "fish.fill"
        case .metroFlowEngineer: "tram.fill"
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
        case .turboDrift3D: [.cyan, .blue]
        case .starblazer3D: [.pink, .purple]
        case .neonRunner3D: [.green, .teal]
        case .cyberStack3D: [.orange, .red]
        case .alchemySandLab: [Color(red: 0.92, green: 0.42, blue: 0.14), Color(red: 0.48, green: 0.18, blue: 0.08)]
        case .polyRhythmOrbit: [Color(red: 0.32, green: 0.22, blue: 0.85), Color(red: 0.78, green: 0.22, blue: 0.68)]
        case .opticsPrismLab: [Color(red: 0.08, green: 0.52, blue: 0.82), Color(red: 0.14, green: 0.12, blue: 0.36)]
        case .boidsTerrarium: [Color(red: 0.08, green: 0.62, blue: 0.48), Color(red: 0.07, green: 0.34, blue: 0.48)]
        case .metroFlowEngineer: [Color(red: 0.15, green: 0.36, blue: 0.78), Color(red: 0.10, green: 0.18, blue: 0.38)]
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

    func statText() -> String {
        switch self {
        case .turboDrift3D:
            let v = ScoreStore.integer(forKey: "hs_turboDrift")
            return v > 0 ? "Best: \(v)" : "3D City Drive"
        case .starblazer3D:
            let v = ScoreStore.integer(forKey: "hs_starblazer")
            return v > 0 ? "Best: \(v)" : "3D Space Shooter"
        case .neonRunner3D:
            let v = ScoreStore.integer(forKey: "hs_neonRunner")
            return v > 0 ? "Best: \(v)" : "3D Endless Dash"
        case .cyberStack3D:
            let v = ScoreStore.integer(forKey: "hs_cyberStack")
            return v > 0 ? "Best: \(v) floors" : "3D Tower Stacker"
        case .alchemySandLab:
            return "Interactive Sandbox"
        case .polyRhythmOrbit:
            return "Generative Synth"
        case .opticsPrismLab:
            let v = ScoreStore.integer(forKey: "best_opticsPrismLab")
            return v > 0 ? "Solved: \(v)" : "Ray-Tracing Lab"
        case .boidsTerrarium:
            return "Ecosystem Sim"
        case .metroFlowEngineer:
            let v = ScoreStore.integer(forKey: "best_metroFlowEngineer")
            return v > 0 ? "Best: \(v) riders" : "Network Sim"
        case .game2048:
            let v = ScoreStore.integer(forKey: "highScore_2048")
            return v > 0 ? "Best: \(v)" : "No score yet"
        case .snake:
            let v = ScoreStore.integer(forKey: "highScore_snake")
            return v > 0 ? "Best: \(v)" : "No score yet"
        case .minesweeper:
            let v = ScoreStore.integer(forKey: "bestTime_minesweeper")
            return v > 0 ? "Best: \(v)s" : "Unbeaten"
        case .memory:
            let v = ScoreStore.integer(forKey: "bestMoves_memory")
            return v > 0 ? "Best: \(v) moves" : "Not played"
        case .ticTacToe:
            let v = ScoreStore.integer(forKey: "wins_tictactoe")
            return v > 0 ? "Wins: \(v)" : "Ready to play"
        case .speedTap:
            let v = ScoreStore.integer(forKey: "best_speedTap")
            return v > 0 ? "Best: \(v) taps" : "Ready to play"
        case .colorMatch:
            let v = ScoreStore.integer(forKey: "best_colorMatch")
            return v > 0 ? "Best: \(v)" : "Ready to play"
        case .numberRush:
            let v = ScoreStore.integer(forKey: "best_numberRush")
            return v > 0 ? String(format: "Best: %.1fs", Double(v) / 10.0) : "Ready to play"
        case .quickMath:
            let v = ScoreStore.integer(forKey: "best_quickMath")
            return v > 0 ? "Best: \(v)" : "Ready to play"
        case .oddOneOut:
            let v = ScoreStore.integer(forKey: "best_oddOneOut")
            return v > 0 ? "Best: Lv \(v)" : "Ready to play"
        case .patternPop:
            let v = ScoreStore.integer(forKey: "best_patternPop")
            return v > 0 ? "Best: Lv \(v)" : "Ready to play"
        case .tileFlip:
            let v = ScoreStore.integer(forKey: "best_tileFlip")
            return v > 0 ? "Best: \(v) moves" : "Ready to play"
        case .shapeShift:
            let v = ScoreStore.integer(forKey: "best_shapeShift")
            return v > 0 ? "Best: \(v)" : "Ready to play"
        case .balloonPop:
            let v = ScoreStore.integer(forKey: "best_balloonPop")
            return v > 0 ? "Best: \(v)" : "Ready to play"
        case .reactionRace:
            let v = ScoreStore.integer(forKey: "best_reactionRace")
            return v > 0 ? "Best: \(v) ms" : "Ready to play"
        case .dotConnect:
            let v = ScoreStore.integer(forKey: "best_dotConnect")
            return v > 0 ? "Solved: \(v)" : "Ready to play"
        case .coinCollector:
            let v = ScoreStore.integer(forKey: "best_coinCollector")
            return v > 0 ? "Best: \(v)" : "Ready to play"
        case .laneSwitch:
            let v = ScoreStore.integer(forKey: "best_laneSwitch")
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
            let v = ScoreStore.integer(forKey: keyMap[self] ?? "")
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
            let v = ScoreStore.integer(forKey: keyMap[self] ?? "")
            return v > 0 ? "Best: \(v)" : "Ready to play"
        case .dodgeBall:
            let v = ScoreStore.integer(forKey: "best_dodgeBall")
            return v > 0 ? "Best: \(v)s" : "Ready to play"
        case .mazeRunner:
            let v = ScoreStore.integer(forKey: "best_mazeRunner")
            return v > 0 ? "Best: \(v) moves" : "Ready to play"
        case .darts:
            let v = ScoreStore.integer(forKey: "best_darts")
            return v > 0 ? "Best: \(v) darts" : "Ready to play"
        case .blackjack:
            let v = ScoreStore.integer(forKey: "chips_blackjack")
            return v > 0 ? "Chips: $\(v)" : "Ready to play"
        case .poker:
            let v = ScoreStore.integer(forKey: "chips_poker")
            return v > 0 ? "Chips: $\(v)" : "Ready to play"
        case .football:
            let v = ScoreStore.integer(forKey: "best_football")
            return v > 0 ? "Best: \(v) yd" : "Ready to play"
        }
    }

    @ViewBuilder
    func makeDestinationView() -> some View {
        switch self {
        case .turboDrift3D: TurboDrift3DView()
        case .starblazer3D: Starblazer3DView()
        case .neonRunner3D: NeonRunner3DView()
        case .cyberStack3D: CyberStack3DView()
        case .alchemySandLab: AlchemySandLabView()
        case .polyRhythmOrbit: PolyRhythmOrbitView()
        case .opticsPrismLab: OpticsPrismLabView()
        case .boidsTerrarium: BoidsTerrariumView()
        case .metroFlowEngineer: MetroFlowEngineerView()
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
}
