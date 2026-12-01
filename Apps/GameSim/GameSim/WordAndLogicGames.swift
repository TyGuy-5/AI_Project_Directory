import SwiftUI

// MARK: - 27. Word Scramble

struct WordScrambleView: View {
    private struct LetterTile: Identifiable {
        let id: Int
        let char: Character
    }

    private let words = [
        ("PLANET", "Space"), ("GUITAR", "Music"), ("CASTLE", "History"),
        ("BRIDGE", "Structure"), ("ORANGE", "Fruit"), ("ROCKET", "Space"),
        ("PYTHON", "Coding"), ("WINTER", "Season"), ("GARDEN", "Nature"),
        ("PUZZLE", "Game"), ("SILVER", "Metal"), ("ISLAND", "Geography"),
        ("FOREST", "Nature"), ("KNIGHT", "Chess"), ("MARKET", "Town"),
        ("DOLPHIN", "Ocean"), ("VOLCANO", "Earth"), ("DIAMOND", "Gem")
    ]

    @AppStorage("best_wordScramble") private var bestScore = 0
    @State private var target = ""
    @State private var hint = ""
    @State private var scrambled: [LetterTile] = []
    @State private var pickedIDs: [Int] = []
    @State private var score = 0
    @State private var feedback = ""

    var body: some View {
        VStack(spacing: 18) {
            HStack {
                ScorePill(title: "SCORE", value: "\(score)")
                Spacer()
                ScorePill(title: "BEST", value: "\(bestScore)")
            }
            .padding(.horizontal)

            Text("Hint: \(hint)")
                .font(.subheadline.bold())
                .foregroundStyle(.secondary)

            // Answer slots
            HStack(spacing: 8) {
                ForEach(0..<target.count, id: \.self) { idx in
                    let charStr: String = idx < pickedIDs.count
                        ? String(scrambled.first(where: { $0.id == pickedIDs[idx] })?.char ?? " ")
                        : ""
                    Text(charStr)
                        .font(.title2.bold())
                        .frame(width: 42, height: 48)
                        .background(Color(.secondarySystemBackground))
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                }
            }

            if !feedback.isEmpty {
                Text(feedback)
                    .font(.headline)
                    .foregroundStyle(feedback.contains("Correct") ? .green : .red)
            }

            // Letter bank
            HStack(spacing: 8) {
                ForEach(scrambled) { (item: LetterTile) in
                    Button {
                        tapLetter(item.id)
                    } label: {
                        Text(String(item.char))
                            .font(.title3.bold())
                            .frame(width: 44, height: 48)
                            .background(pickedIDs.contains(item.id) ? Color.secondary.opacity(0.2) : Color.indigo)
                            .foregroundStyle(pickedIDs.contains(item.id) ? Color.secondary : Color.white)
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                    }
                    .disabled(pickedIDs.contains(item.id))
                }
            }

            HStack(spacing: 12) {
                Button("Clear") {
                    pickedIDs = []
                    feedback = ""
                }
                .buttonStyle(.bordered)

                Button("Skip Word") {
                    score = max(0, score - 1)
                    nextWord()
                }
                .buttonStyle(.borderedProminent)
            }

            Spacer()
        }
        .padding(.vertical)
        .navigationTitle("Word Scramble")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            if target.isEmpty { nextWord() }
        }
    }

    private func nextWord() {
        let pick = words.randomElement()!
        target = pick.0
        hint = pick.1
        var chars = Array(target).enumerated().map { LetterTile(id: $0.offset, char: $0.element) }.shuffled()
        if String(chars.map(\.char)) == target {
            chars.reverse()
        }
        scrambled = chars
        pickedIDs = []
        feedback = ""
    }

    private func tapLetter(_ id: Int) {
        pickedIDs.append(id)
        if pickedIDs.count == target.count {
            let guess = String(pickedIDs.compactMap { id in scrambled.first(where: { $0.id == id })?.char })
            if guess == target {
                score += 1
                if score > bestScore { bestScore = score }
                feedback = "Correct! +\(1)"
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.6) {
                    nextWord()
                }
            } else {
                feedback = "Not quite — try again!"
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.5) {
                    pickedIDs = []
                }
            }
        }
    }
}

// MARK: - 28. Hangman

struct HangmanView: View {
    private let bank = [
        ("ELEPHANT", "Animal"), ("UMBRELLA", "Weather"), ("ASTRONAUT", "Space"),
        ("CHOCOLATE", "Food"), ("SUBMARINE", "Vehicle"), ("MOUNTAIN", "Nature"),
        ("KANGAROO", "Animal"), ("TRIANGLE", "Geometry"), ("KEYBOARD", "Tech"),
        ("PINEAPPLE", "Fruit"), ("ARCHITECT", "Career"), ("SYMPHONY", "Music")
    ]

    private let rows = [
        Array("QWERTYUIOP"),
        Array("ASDFGHJKL"),
        Array("ZXCVBNM")
    ]

    @AppStorage("wins_hangman") private var wins = 0
    @State private var word = ""
    @State private var category = ""
    @State private var guessed: Set<Character> = []
    @State private var wrongCount = 0

    private var isWon: Bool {
        !word.isEmpty && word.allSatisfy { guessed.contains($0) }
    }
    private var isLost: Bool { wrongCount >= 6 }

    var body: some View {
        VStack(spacing: 14) {
            HStack {
                ScorePill(title: "MISTAKES", value: "\(wrongCount)/6")
                ScorePill(title: "TOPIC", value: category)
                Spacer()
                ScorePill(title: "WINS", value: "\(wins)")
            }
            .padding(.horizontal)

            // Gallows figure
            Canvas { ctx, size in
                let w = size.width, h = size.height
                var gallows = Path()
                gallows.move(to: CGPoint(x: w * 0.2, y: h * 0.9))
                gallows.addLine(to: CGPoint(x: w * 0.5, y: h * 0.9))
                gallows.move(to: CGPoint(x: w * 0.35, y: h * 0.9))
                gallows.addLine(to: CGPoint(x: w * 0.35, y: h * 0.1))
                gallows.addLine(to: CGPoint(x: w * 0.65, y: h * 0.1))
                gallows.addLine(to: CGPoint(x: w * 0.65, y: h * 0.22))
                ctx.stroke(gallows, with: .color(.primary), lineWidth: 3)

                var bodyPath = Path()
                if wrongCount >= 1 {
                    bodyPath.addEllipse(in: CGRect(x: w * 0.65 - 14, y: h * 0.22, width: 28, height: 28))
                }
                if wrongCount >= 2 {
                    bodyPath.move(to: CGPoint(x: w * 0.65, y: h * 0.22 + 28))
                    bodyPath.addLine(to: CGPoint(x: w * 0.65, y: h * 0.62))
                }
                if wrongCount >= 3 {
                    bodyPath.move(to: CGPoint(x: w * 0.65, y: h * 0.42))
                    bodyPath.addLine(to: CGPoint(x: w * 0.54, y: h * 0.52))
                }
                if wrongCount >= 4 {
                    bodyPath.move(to: CGPoint(x: w * 0.65, y: h * 0.42))
                    bodyPath.addLine(to: CGPoint(x: w * 0.76, y: h * 0.52))
                }
                if wrongCount >= 5 {
                    bodyPath.move(to: CGPoint(x: w * 0.65, y: h * 0.62))
                    bodyPath.addLine(to: CGPoint(x: w * 0.56, y: h * 0.80))
                }
                if wrongCount >= 6 {
                    bodyPath.move(to: CGPoint(x: w * 0.65, y: h * 0.62))
                    bodyPath.addLine(to: CGPoint(x: w * 0.74, y: h * 0.80))
                }
                ctx.stroke(bodyPath, with: .color(.red), lineWidth: 3)
            }
            .frame(height: 150)

            HStack(spacing: 6) {
                ForEach(Array(word.enumerated()), id: \.offset) { _, ch in
                    Text(guessed.contains(ch) || isLost ? String(ch) : "_")
                        .font(.title2.bold().monospaced())
                        .foregroundStyle(isLost && !guessed.contains(ch) ? .red : .primary)
                        .frame(minWidth: 22)
                }
            }

            if isWon || isLost {
                Text(isWon ? "You Saved Him!" : "Word was \(word)")
                    .font(.headline)
                    .foregroundStyle(isWon ? .green : .red)
            }

            VStack(spacing: 6) {
                ForEach(0..<rows.count, id: \.self) { r in
                    HStack(spacing: 4) {
                        ForEach(rows[r], id: \.self) { ch in
                            let used = guessed.contains(ch)
                            Button {
                                guess(ch)
                            } label: {
                                Text(String(ch))
                                    .font(.subheadline.bold())
                                    .frame(maxWidth: .infinity, minHeight: 38)
                                    .background(used ? Color.secondary.opacity(0.2) : Color(.secondarySystemBackground))
                                    .foregroundStyle(used ? .secondary : .primary)
                                    .clipShape(RoundedRectangle(cornerRadius: 6))
                            }
                            .disabled(used || isWon || isLost)
                        }
                    }
                }
            }
            .padding(.horizontal, 8)

            Button("New Word") {
                newWord()
            }
            .buttonStyle(.borderedProminent)
            .padding(.horizontal)
        }
        .padding(.vertical)
        .navigationTitle("Hangman")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            if word.isEmpty { newWord() }
        }
    }

    private func newWord() {
        let pick = bank.randomElement()!
        word = pick.0
        category = pick.1
        guessed = []
        wrongCount = 0
    }

    private func guess(_ ch: Character) {
        guessed.insert(ch)
        if !word.contains(ch) {
            wrongCount += 1
        }
        if isWon {
            wins += 1
        }
    }
}

// MARK: - 29. Word Search

struct WordSearchView: View {
    private struct CellPos: Hashable { let r: Int; let c: Int }

    @AppStorage("wins_wordSearch") private var wins = 0
    @State private var grid: [[Character]] = []
    @State private var targetWords: [String] = []
    @State private var foundWords: Set<String> = []
    @State private var foundCells: Set<CellPos> = []
    @State private var startCell: CellPos? = nil

    private let size = 8
    private let wordSets = [
        ["SWIFT", "CODE", "APPLE", "GAME", "STAR"],
        ["OCEAN", "SHARK", "CORAL", "WHALE", "WAVE"],
        ["TIGER", "ZEBRA", "PANDA", "KOALA", "EAGLE"],
        ["PIZZA", "PASTA", "BREAD", "SALAD", "FRUIT"]
    ]

    var body: some View {
        VStack(spacing: 14) {
            HStack {
                ScorePill(title: "FOUND", value: "\(foundWords.count)/\(targetWords.count)")
                Spacer()
                ScorePill(title: "WINS", value: "\(wins)")
            }
            .padding(.horizontal)

            // Word list
            HStack(spacing: 8) {
                ForEach(targetWords, id: \.self) { w in
                    Text(w)
                        .font(.caption.bold())
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(foundWords.contains(w) ? Color.green.opacity(0.25) : Color(.secondarySystemBackground))
                        .strikethrough(foundWords.contains(w))
                        .clipShape(Capsule())
                }
            }

            Text("Tap first letter, then tap last letter of a word.")
                .font(.caption)
                .foregroundStyle(.secondary)

            if !grid.isEmpty {
                VStack(spacing: 4) {
                    ForEach(0..<size, id: \.self) { r in
                        HStack(spacing: 4) {
                            ForEach(0..<size, id: \.self) { c in
                                let pos = CellPos(r: r, c: c)
                                let isStart = startCell == pos
                                let isFound = foundCells.contains(pos)
                                Text(String(grid[r][c]))
                                    .font(.headline.bold())
                                    .frame(maxWidth: .infinity)
                                    .aspectRatio(1, contentMode: .fit)
                                    .background(isStart ? Color.blue.opacity(0.35) : (isFound ? Color.green.opacity(0.3) : Color(.secondarySystemBackground)))
                                    .clipShape(RoundedRectangle(cornerRadius: 8))
                                    .onTapGesture {
                                        tapCell(pos)
                                    }
                            }
                        }
                    }
                }
                .padding(.horizontal)
            }

            Spacer()

            Button("New Grid") {
                buildGrid()
            }
            .buttonStyle(.borderedProminent)
            .padding(.horizontal)
        }
        .padding(.vertical)
        .navigationTitle("Word Search")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            if grid.isEmpty { buildGrid() }
        }
    }

    private func buildGrid() {
        let words = wordSets.randomElement()!
        targetWords = words
        foundWords = []
        foundCells = []
        startCell = nil

        var g: [[Character?]] = Array(repeating: Array(repeating: nil, count: size), count: size)
        let dirs = [(0, 1), (1, 0), (1, 1)]
        for word in words {
            let chars = Array(word)
            for _ in 0..<80 {
                let d = dirs.randomElement()!
                let r = Int.random(in: 0..<size)
                let c = Int.random(in: 0..<size)
                let endR = r + d.0 * (chars.count - 1)
                let endC = c + d.1 * (chars.count - 1)
                guard (0..<size).contains(endR), (0..<size).contains(endC) else { continue }
                var fits = true
                for i in 0..<chars.count {
                    if let existing = g[r + d.0 * i][c + d.1 * i], existing != chars[i] {
                        fits = false; break
                    }
                }
                if fits {
                    for i in 0..<chars.count {
                        g[r + d.0 * i][c + d.1 * i] = chars[i]
                    }
                    break
                }
            }
        }
        let alphabet = Array("ABCDEFGHIJKLMNOPQRSTUVWXYZ")
        grid = g.map { row in row.map { $0 ?? alphabet.randomElement()! } }
    }

    private func tapCell(_ pos: CellPos) {
        guard let start = startCell else {
            startCell = pos
            return
        }
        defer { startCell = nil }
        let dr = pos.r - start.r
        let dc = pos.c - start.c
        let steps = max(abs(dr), abs(dc))
        guard steps > 0, (dr == 0 || dc == 0 || abs(dr) == abs(dc)) else { return }

        let sr = dr == 0 ? 0 : dr / abs(dr)
        let sc = dc == 0 ? 0 : dc / abs(dc)
        var chars: [Character] = []
        var cells: [CellPos] = []
        for i in 0...steps {
            let r = start.r + sr * i, c = start.c + sc * i
            chars.append(grid[r][c])
            cells.append(CellPos(r: r, c: c))
        }
        let forward = String(chars)
        let backward = String(chars.reversed())
        if let match = targetWords.first(where: { ($0 == forward || $0 == backward) && !foundWords.contains($0) }) {
            foundWords.insert(match)
            foundCells.formUnion(cells)
            if foundWords.count == targetWords.count {
                wins += 1
            }
        }
    }
}

// MARK: - 30. Anagrams

struct AnagramsView: View {
    private struct RackTile: Identifiable {
        let id: Int
        let ch: Character
    }

    private struct Rack {
        let letters: String
        let validWords: [String]
    }

    private let racks: [Rack] = [
        Rack(letters: "STREAM", validWords: ["STREAM", "MASTER", "TAMER", "STEAM", "TEAMS", "SMART", "RATES", "STARE", "MEAT", "TEAM", "RATE", "STAR", "EAST", "SEAT", "MATE", "TAME", "ART", "EAT", "SAT", "MAT", "RAT", "TEA", "SEA"]),
        Rack(letters: "PLANET", validWords: ["PLANET", "PLANT", "PLATE", "PLANE", "LEAPT", "PANEL", "TAPE", "LATE", "PALE", "PLAN", "NEAT", "LEAN", "ANT", "APE", "EAT", "NET", "PAN", "PAT", "PEN", "PET", "TAP", "TEA", "TEN"]),
        Rack(letters: "GARDEN", validWords: ["GARDEN", "DANGER", "RANGED", "GRAND", "GRADE", "RANGE", "ANGER", "DARE", "DEAR", "EARN", "GEAR", "NEAR", "RAGE", "READ", "AGED", "AND", "ARE", "EAR", "END", "ERA", "RAN", "RED"])
    ]

    @AppStorage("best_anagrams") private var bestCount = 0
    @State private var rackIndex = 0
    @State private var tiles: [RackTile] = []
    @State private var picked: [Int] = []
    @State private var found: [String] = []
    @State private var feedback = "Tap letters to form 3–6 letter words"

    private var currentRack: Rack { racks[rackIndex % racks.count] }

    var body: some View {
        VStack(spacing: 16) {
            HStack {
                ScorePill(title: "FOUND", value: "\(found.count)/\(currentRack.validWords.count)")
                Spacer()
                ScorePill(title: "BEST", value: "\(bestCount)")
            }
            .padding(.horizontal)

            Text(feedback)
                .font(.subheadline)
                .foregroundStyle(.secondary)

            Text(picked.isEmpty ? " " : String(picked.compactMap { id in tiles.first(where: { $0.id == id })?.ch }))
                .font(.largeTitle.bold())
                .frame(height: 48)

            HStack(spacing: 8) {
                ForEach(tiles) { (item: RackTile) in
                    Button {
                        picked.append(item.id)
                    } label: {
                        Text(String(item.ch))
                            .font(.title2.bold())
                            .frame(width: 48, height: 52)
                            .background(picked.contains(item.id) ? Color.secondary.opacity(0.2) : Color.indigo)
                            .foregroundStyle(picked.contains(item.id) ? Color.secondary : Color.white)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                    }
                    .disabled(picked.contains(item.id))
                }
            }

            HStack(spacing: 12) {
                Button("Clear") { picked = [] }
                    .buttonStyle(.bordered)
                Button("Submit") { submitWord() }
                    .buttonStyle(.borderedProminent)
                Button("Shuffle") { tiles.shuffle() }
                    .buttonStyle(.bordered)
            }

            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 80))], spacing: 8) {
                    ForEach(found, id: \.self) { w in
                        Text(w)
                            .font(.caption.bold())
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(Color.green.opacity(0.2))
                            .clipShape(Capsule())
                    }
                }
                .padding(.horizontal)
            }

            Button("Next Rack") {
                rackIndex += 1
                loadRack()
            }
            .buttonStyle(.bordered)
        }
        .padding(.vertical)
        .navigationTitle("Anagrams")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            if tiles.isEmpty { loadRack() }
        }
    }

    private func loadRack() {
        tiles = Array(currentRack.letters).enumerated().map { RackTile(id: $0.offset, ch: $0.element) }.shuffled()
        picked = []
        found = []
        feedback = "Tap letters to form 3–6 letter words"
    }

    private func submitWord() {
        let word = String(picked.compactMap { id in tiles.first(where: { $0.id == id })?.ch })
        picked = []
        guard word.count >= 3 else {
            feedback = "At least 3 letters!"
            return
        }
        if currentRack.validWords.contains(word) && !found.contains(word) {
            found.append(word)
            feedback = "Nice! Found \(word)"
            if found.count > bestCount { bestCount = found.count }
        } else if found.contains(word) {
            feedback = "Already found \(word)"
        } else {
            feedback = "\(word) not in word list"
        }
    }
}

// MARK: - 31. Boggle

struct BoggleView: View {
    private struct Pos: Hashable { let r: Int; let c: Int }

    private let dictionary: Set<String> = [
        "STAR", "TARS", "RATS", "ARTS", "CART", "PART", "TRAP", "TRIP", "GRIP",
        "RAIN", "TRAIN", "PAIN", "MAIN", "LINE", "PINE", "MINE", "TIME", "DIME",
        "GAME", "NAME", "SAME", "CAME", "TEAM", "MEAT", "SEAT", "HEAT", "BEAT",
        "CAT", "DOG", "BAT", "RAT", "SAT", "MAT", "HAT", "PAT", "TAP", "TOP",
        "POT", "HOT", "DOT", "LOT", "SUN", "RUN", "FUN", "GUN", "CAR", "BAR",
        "FAR", "JAR", "TAR", "ART", "EAR", "ERA", "EAT", "TEA", "SEA", "PEA",
        "RED", "BED", "FED", "LED", "NET", "PET", "SET", "WET", "JET", "TEN",
        "PEN", "MEN", "HEN", "ONE", "TWO", "SIX", "ICE", "ACE", "AGE", "APE",
        "ARE", "ARM", "AIR", "AND", "ANT", "ANY", "ASK", "BAG", "BIG", "BOX",
        "BOY", "BUS", "BUT", "BUY", "CAN", "CAP", "CUP", "CUT", "DAY", "DID",
        "DIG", "END", "EYE", "FAN", "FIT", "FIX", "FLY", "FOG", "FOR", "FOX",
        "GAS", "GET", "GOD", "GOT", "HAD", "HAS", "HER", "HIM", "HIS", "HIT",
        "HOP", "HOW", "HUG", "ICE", "ILL", "INK", "JOB", "JOG", "JOY", "KEY",
        "KID", "KIT", "LAP", "LAW", "LAY", "LEG", "LET", "LID", "LIE", "LIP",
        "LOG", "LOW", "MAD", "MAN", "MAP", "MAY", "MIX", "MOM", "MUD", "NAP",
        "NEW", "NOD", "NOR", "NOT", "NOW", "NUT", "OAR", "ODD", "OFF", "OIL",
        "OLD", "OUR", "OUT", "OWL", "OWN", "PAD", "PAN", "PAY", "PIG", "PIN",
        "PIT", "POD", "POP", "PRO", "PUT", "RAG", "RAM", "RAN", "RAW", "RIB",
        "RID", "RIG", "RIM", "RIP", "ROB", "ROD", "ROW", "RUB", "RUG", "SAD",
        "SAY", "SEE", "SEW", "SHE", "SHY", "SIN", "SIP", "SIR", "SIT", "SKY",
        "SLY", "SOB", "SOD", "SON", "SOY", "SPY", "SUM", "TAN", "TAX", "THE",
        "TIE", "TIN", "TIP", "TOE", "TON", "TOO", "TOY", "TRY", "TUB", "TUG",
        "URN", "USE", "VAN", "VAT", "VET", "WAR", "WAS", "WAX", "WAY", "WEB",
        "WED", "WHO", "WHY", "WIG", "WIN", "WIT", "WON", "YAM", "YES", "YET",
        "YOU", "ZAP", "ZIP", "ZOO", "CARD", "WORD", "WORK", "PLAY", "FIRE", "WIND",
        "TREE", "BOOK", "READ", "HAND", "LAND", "SAND", "BAND", "RING", "SING",
        "KING", "WING", "SONG", "LONG", "FAST", "LAST", "PAST", "CAST", "VAST",
        "MINE", "FINE", "NINE", "WINE", "GOLD", "BOLD", "COLD", "FOLD", "HOLD",
        "TOLD", "SOLD", "MOLD", "MAKE", "TAKE", "CAKE", "LAKE", "BAKE", "WAKE"
    ]

    @AppStorage("best_boggle") private var bestScore = 0
    @State private var board: [[Character]] = []
    @State private var path: [Pos] = []
    @State private var found: [String] = []
    @State private var score = 0
    @State private var feedback = "Chain adjacent letters (3+)"

    var body: some View {
        VStack(spacing: 14) {
            HStack {
                ScorePill(title: "SCORE", value: "\(score)")
                ScorePill(title: "WORDS", value: "\(found.count)")
                Spacer()
                ScorePill(title: "BEST", value: "\(bestScore)")
            }
            .padding(.horizontal)

            Text(path.isEmpty ? feedback : String(path.map { board[$0.r][$0.c] }))
                .font(.headline)

            if !board.isEmpty {
                VStack(spacing: 8) {
                    ForEach(0..<4, id: \.self) { r in
                        HStack(spacing: 8) {
                            ForEach(0..<4, id: \.self) { c in
                                let pos = Pos(r: r, c: c)
                                let selected = path.contains(pos)
                                Text(String(board[r][c]))
                                    .font(.title2.bold())
                                    .frame(maxWidth: .infinity)
                                    .aspectRatio(1, contentMode: .fit)
                                    .background(selected ? Color.indigo : Color(.secondarySystemBackground))
                                    .foregroundStyle(selected ? .white : .primary)
                                    .clipShape(RoundedRectangle(cornerRadius: 12))
                                    .onTapGesture {
                                        tapDie(pos)
                                    }
                            }
                        }
                    }
                }
                .padding(.horizontal, 24)
            }

            HStack(spacing: 12) {
                Button("Clear") { path = [] }
                    .buttonStyle(.bordered)
                Button("Submit") { submit() }
                    .buttonStyle(.borderedProminent)
                Button("New Board") { newBoard() }
                    .buttonStyle(.bordered)
            }

            ScrollView {
                LazyVGrid(columns: [GridItem(.adaptive(minimum: 72))], spacing: 6) {
                    ForEach(found, id: \.self) { w in
                        Text(w)
                            .font(.caption.bold())
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(Color.green.opacity(0.2))
                            .clipShape(Capsule())
                    }
                }
                .padding(.horizontal)
            }
        }
        .padding(.vertical)
        .navigationTitle("Boggle")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            if board.isEmpty { newBoard() }
        }
    }

    private func newBoard() {
        let pool = Array("EEEEEEEEAAAARRRRIIIINNNNOOOOTTTTSSSSLLLLCCCCDDDDUUUUPPPPMMMMGGGGHHHHBBBBFFFFYYYYWWWWKKVVXZ")
        board = (0..<4).map { _ in (0..<4).map { _ in pool.randomElement()! } }
        path = []
        found = []
        score = 0
        feedback = "Chain adjacent letters (3+)"
    }

    private func tapDie(_ pos: Pos) {
        if let idx = path.firstIndex(of: pos) {
            path = Array(path.prefix(idx + 1))
            return
        }
        if let last = path.last {
            guard abs(last.r - pos.r) <= 1 && abs(last.c - pos.c) <= 1 else { return }
        }
        path.append(pos)
    }

    private func submit() {
        let word = String(path.map { board[$0.r][$0.c] })
        path = []
        guard word.count >= 3 else {
            feedback = "Need 3+ letters"
            return
        }
        if dictionary.contains(word) && !found.contains(word) {
            found.append(word)
            score += max(1, word.count - 2)
            if score > bestScore { bestScore = score }
            feedback = "+\(max(1, word.count - 2)) for \(word)!"
        } else {
            feedback = found.contains(word) ? "Already found \(word)" : "\(word) not recognized"
        }
    }
}

// MARK: - 32. Mini Crossword

struct MiniCrosswordView: View {
    private struct Puzzle {
        let solution: [[Character]] // '#' for black square
        let acrossClues: [String]
        let downClues: [String]
    }

    private let puzzles: [Puzzle] = [
        Puzzle(
            solution: [
                Array("STAR#"),
                Array("TREE#"),
                Array("ART#S"),
                Array("#RAIN"),
                Array("#ENDS")
            ],
            acrossClues: ["1. Night sky light", "2. Forest giant", "3. Museum work", "4. Storm drops", "5. Finishes"],
            downClues: ["1. Night sky light / ...", "2. ... / ..."]
        ),
        Puzzle(
            solution: [
                Array("CAKE#"),
                Array("AREA#"),
                Array("TORN#"),
                Array("#REED"),
                Array("#ENDS")
            ],
            acrossClues: ["1. Birthday dessert", "2. Region or zone", "3. Ripped", "4. Marsh plant", "5. Stops"],
            downClues: ["Col 1: Cat...", "Col 2: Are..."]
        )
    ]

    @AppStorage("wins_crossword") private var solved = 0
    @State private var puzzleIdx = 0
    @State private var entries: [[String]] = Array(repeating: Array(repeating: "", count: 5), count: 5)
    @State private var selected: (r: Int, c: Int)? = (0, 0)
    @State private var isSolved = false

    private var puzzle: Puzzle { puzzles[puzzleIdx % puzzles.count] }
    private let keys = ["QWERTYUIOP", "ASDFGHJKL", "ZXCVBNM"]

    var body: some View {
        VStack(spacing: 12) {
            HStack {
                ScorePill(title: "PUZZLE", value: "#\(puzzleIdx + 1)")
                Spacer()
                ScorePill(title: "SOLVED", value: "\(solved)")
            }
            .padding(.horizontal)

            VStack(spacing: 4) {
                ForEach(0..<5, id: \.self) { r in
                    HStack(spacing: 4) {
                        ForEach(0..<5, id: \.self) { c in
                            let sol = puzzle.solution[r][c]
                            if sol == "#" {
                                Rectangle().fill(Color.primary).frame(width: 46, height: 46)
                            } else {
                                let isSel = selected?.r == r && selected?.c == c
                                Text(entries[r][c])
                                    .font(.title3.bold())
                                    .frame(width: 46, height: 46)
                                    .background(isSel ? Color.blue.opacity(0.25) : Color(.secondarySystemBackground))
                                    .overlay(RoundedRectangle(cornerRadius: 6).stroke(isSel ? Color.blue : Color.clear, lineWidth: 2))
                                    .clipShape(RoundedRectangle(cornerRadius: 6))
                                    .onTapGesture {
                                        selected = (r, c)
                                    }
                            }
                        }
                    }
                }
            }

            VStack(alignment: .leading, spacing: 3) {
                ForEach(puzzle.acrossClues, id: \.self) { clue in
                    Text(clue).font(.caption)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal)

            if isSolved {
                Text("Crossword Solved!")
                    .font(.headline)
                    .foregroundStyle(.green)
            }

            VStack(spacing: 4) {
                ForEach(keys, id: \.self) { row in
                    HStack(spacing: 4) {
                        ForEach(Array(row), id: \.self) { ch in
                            Button(String(ch)) {
                                enterChar(String(ch))
                            }
                            .font(.subheadline.bold())
                            .frame(maxWidth: .infinity, minHeight: 34)
                            .background(Color(.secondarySystemBackground))
                            .clipShape(RoundedRectangle(cornerRadius: 6))
                        }
                    }
                }
            }
            .padding(.horizontal, 8)

            HStack {
                Button("Reveal Letter") { revealOne() }
                    .buttonStyle(.bordered)
                Button("Next Puzzle") {
                    puzzleIdx += 1
                    resetGrid()
                }
                .buttonStyle(.borderedProminent)
            }
        }
        .padding(.vertical, 8)
        .navigationTitle("Mini Crossword")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func enterChar(_ ch: String) {
        guard let sel = selected, puzzle.solution[sel.r][sel.c] != "#" else { return }
        entries[sel.r][sel.c] = ch
        advanceSelection(from: sel)
        checkSolved()
    }

    private func advanceSelection(from pos: (r: Int, c: Int)) {
        var nr = pos.r, nc = pos.c + 1
        while nr < 5 {
            while nc < 5 {
                if puzzle.solution[nr][nc] != "#" {
                    selected = (nr, nc)
                    return
                }
                nc += 1
            }
            nr += 1; nc = 0
        }
    }

    private func revealOne() {
        for r in 0..<5 {
            for c in 0..<5 where puzzle.solution[r][c] != "#" && entries[r][c] != String(puzzle.solution[r][c]) {
                entries[r][c] = String(puzzle.solution[r][c])
                checkSolved()
                return
            }
        }
    }

    private func checkSolved() {
        for r in 0..<5 {
            for c in 0..<5 where puzzle.solution[r][c] != "#" {
                if entries[r][c] != String(puzzle.solution[r][c]) { return }
            }
        }
        if !isSolved {
            isSolved = true
            solved += 1
        }
    }

    private func resetGrid() {
        entries = Array(repeating: Array(repeating: "", count: 5), count: 5)
        selected = (0, 0)
        isSolved = false
    }
}

// MARK: - 33. Sudoku

struct SudokuView: View {
    private let basePuzzle: [[Int]] = [
        [5,3,0, 0,7,0, 0,0,0],
        [6,0,0, 1,9,5, 0,0,0],
        [0,9,8, 0,0,0, 0,6,0],
        [8,0,0, 0,6,0, 0,0,3],
        [4,0,0, 8,0,3, 0,0,1],
        [7,0,0, 0,2,0, 0,0,6],
        [0,6,0, 0,0,0, 2,8,0],
        [0,0,0, 4,1,9, 0,0,5],
        [0,0,0, 0,8,0, 0,7,9]
    ]
    private let solution: [[Int]] = [
        [5,3,4, 6,7,8, 9,1,2],
        [6,7,2, 1,9,5, 3,4,8],
        [1,9,8, 3,4,2, 5,6,7],
        [8,5,9, 7,6,1, 4,2,3],
        [4,2,6, 8,5,3, 7,9,1],
        [7,1,3, 9,2,4, 8,5,6],
        [9,6,1, 5,3,7, 2,8,4],
        [2,8,7, 4,1,9, 6,3,5],
        [3,4,5, 2,8,6, 1,7,9]
    ]

    @AppStorage("wins_sudoku") private var wins = 0
    @State private var grid: [[Int]] = []
    @State private var selected: (r: Int, c: Int)? = nil
    @State private var isSolved = false

    var body: some View {
        VStack(spacing: 12) {
            HStack {
                ScorePill(title: "MODE", value: "9×9")
                Spacer()
                ScorePill(title: "WINS", value: "\(wins)")
            }
            .padding(.horizontal)

            if !grid.isEmpty {
                VStack(spacing: 1) {
                    ForEach(0..<9, id: \.self) { r in
                        HStack(spacing: 1) {
                            ForEach(0..<9, id: \.self) { c in
                                let fixed = basePuzzle[r][c] != 0
                                let val = grid[r][c]
                                let isSel = selected?.r == r && selected?.c == c
                                let wrong = val != 0 && val != solution[r][c]
                                Text(val == 0 ? "" : "\(val)")
                                    .font(.headline.bold().monospacedDigit())
                                    .foregroundStyle(wrong ? .red : (fixed ? .primary : .blue))
                                    .frame(maxWidth: .infinity)
                                    .aspectRatio(1, contentMode: .fit)
                                    .background(isSel ? Color.blue.opacity(0.22) : ((r / 3 + c / 3) % 2 == 0 ? Color(.secondarySystemBackground) : Color(.tertiarySystemBackground)))
                                    .onTapGesture {
                                        if !fixed { selected = (r, c) }
                                    }
                            }
                        }
                    }
                }
                .padding(4)
                .background(Color.primary.opacity(0.2))
                .clipShape(RoundedRectangle(cornerRadius: 10))
                .padding(.horizontal)
            }

            if isSolved {
                Text("Sudoku Complete!")
                    .font(.headline)
                    .foregroundStyle(.green)
            }

            HStack(spacing: 6) {
                ForEach(1...9, id: \.self) { num in
                    Button("\(num)") {
                        enterNumber(num)
                    }
                    .font(.headline.bold())
                    .frame(maxWidth: .infinity, minHeight: 42)
                    .background(Color.mint.opacity(0.2))
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                }
            }
            .padding(.horizontal)
            .disabled(isSolved)

            HStack {
                Button("Erase") { enterNumber(0) }
                    .buttonStyle(.bordered)
                Button("Reset") { reset() }
                    .buttonStyle(.borderedProminent)
            }
        }
        .padding(.vertical, 8)
        .navigationTitle("Sudoku")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            if grid.isEmpty { reset() }
        }
    }

    private func reset() {
        grid = basePuzzle
        selected = nil
        isSolved = false
    }

    private func enterNumber(_ num: Int) {
        guard let sel = selected, basePuzzle[sel.r][sel.c] == 0 else { return }
        grid[sel.r][sel.c] = num
        if grid == solution && !isSolved {
            isSolved = true
            wins += 1
        }
    }
}

// MARK: - 34. Kakuro

struct KakuroView: View {
    private let solution = [
        [3, 4, 1],
        [2, 1, 5],
        [4, 2, 3]
    ]
    private let rowSums = [8, 8, 9]
    private let colSums = [9, 7, 9]

    @AppStorage("wins_kakuro") private var wins = 0
    @State private var grid = Array(repeating: Array(repeating: 0, count: 3), count: 3)
    @State private var selected: (r: Int, c: Int)? = (0, 0)
    @State private var isSolved = false

    var body: some View {
        VStack(spacing: 16) {
            HStack {
                ScorePill(title: "GRID", value: "3×3")
                Spacer()
                ScorePill(title: "WINS", value: "\(wins)")
            }
            .padding(.horizontal)

            Text("Fill digits 1–9 so each row & column matches its sum with no repeats.")
                .font(.caption)
                .foregroundStyle(.secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal)

            VStack(spacing: 6) {
                HStack(spacing: 6) {
                    Color.clear.frame(width: 48, height: 48)
                    ForEach(0..<3, id: \.self) { c in
                        Text("↓\(colSums[c])")
                            .font(.headline.bold())
                            .frame(width: 64, height: 48)
                            .background(Color.mint.opacity(0.2))
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                    }
                }
                ForEach(0..<3, id: \.self) { r in
                    HStack(spacing: 6) {
                        Text("→\(rowSums[r])")
                            .font(.headline.bold())
                            .frame(width: 48, height: 64)
                            .background(Color.mint.opacity(0.2))
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                        ForEach(0..<3, id: \.self) { c in
                            let val = grid[r][c]
                            let isSel = selected?.r == r && selected?.c == c
                            Text(val == 0 ? "" : "\(val)")
                                .font(.title2.bold())
                                .frame(width: 64, height: 64)
                                .background(isSel ? Color.blue.opacity(0.25) : Color(.secondarySystemBackground))
                                .clipShape(RoundedRectangle(cornerRadius: 12))
                                .onTapGesture {
                                    selected = (r, c)
                                }
                        }
                    }
                }
            }

            if isSolved {
                Text("Kakuro Solved!")
                    .font(.headline)
                    .foregroundStyle(.green)
            }

            HStack(spacing: 8) {
                ForEach(1...9, id: \.self) { n in
                    Button("\(n)") {
                        if let s = selected {
                            grid[s.r][s.c] = n
                            checkWin()
                        }
                    }
                    .font(.headline.bold())
                    .frame(maxWidth: .infinity, minHeight: 42)
                    .background(Color(.secondarySystemBackground))
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                }
            }
            .padding(.horizontal)
            .disabled(isSolved)

            Button("Reset") {
                grid = Array(repeating: Array(repeating: 0, count: 3), count: 3)
                isSolved = false
            }
            .buttonStyle(.borderedProminent)
            .padding(.horizontal)

            Spacer()
        }
        .padding(.vertical)
        .navigationTitle("Kakuro")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func checkWin() {
        for r in 0..<3 {
            let row = grid[r]
            if row.contains(0) || Set(row).count != 3 || row.reduce(0, +) != rowSums[r] { return }
        }
        for c in 0..<3 {
            let col = [grid[0][c], grid[1][c], grid[2][c]]
            if Set(col).count != 3 || col.reduce(0, +) != colSums[c] { return }
        }
        if !isSolved {
            isSolved = true
            wins += 1
        }
    }
}

// MARK: - 35. Nonogram

struct NonogramView: View {
    private let puzzles: [[[Int]]] = [
        [ // Heart
            [0,1,0,1,0],
            [1,1,1,1,1],
            [1,1,1,1,1],
            [0,1,1,1,0],
            [0,0,1,0,0]
        ],
        [ // Smiley
            [0,1,0,1,0],
            [0,1,0,1,0],
            [0,0,0,0,0],
            [1,0,0,0,1],
            [0,1,1,1,0]
        ],
        [ // House
            [0,0,1,0,0],
            [0,1,1,1,0],
            [1,1,1,1,1],
            [0,1,0,1,0],
            [0,1,1,1,0]
        ]
    ]

    @AppStorage("wins_nonogram") private var wins = 0
    @State private var puzzleIdx = 0
    @State private var grid = Array(repeating: Array(repeating: 0, count: 5), count: 5) // 0 empty, 1 filled, 2 marked X
    @State private var isSolved = false

    private var solution: [[Int]] { puzzles[puzzleIdx % puzzles.count] }

    var body: some View {
        VStack(spacing: 14) {
            HStack {
                ScorePill(title: "PUZZLE", value: "#\(puzzleIdx + 1)")
                Spacer()
                ScorePill(title: "WINS", value: "\(wins)")
            }
            .padding(.horizontal)

            Text(isSolved ? "Picture Revealed!" : "Tap to fill • Long-press or double-cycle to mark X")
                .font(.caption)
                .foregroundStyle(isSolved ? .green : .secondary)

            VStack(spacing: 4) {
                HStack(spacing: 4) {
                    Color.clear.frame(width: 48, height: 42)
                    ForEach(0..<5, id: \.self) { c in
                        Text(clues(for: (0..<5).map { solution[$0][c] }))
                            .font(.caption2.bold())
                            .multilineTextAlignment(.center)
                            .frame(width: 48, height: 42)
                    }
                }
                ForEach(0..<5, id: \.self) { r in
                    HStack(spacing: 4) {
                        Text(clues(for: solution[r]))
                            .font(.caption2.bold())
                            .frame(width: 48, height: 48)
                        ForEach(0..<5, id: \.self) { c in
                            let val = grid[r][c]
                            RoundedRectangle(cornerRadius: 8)
                                .fill(val == 1 ? Color.orange : Color(.secondarySystemBackground))
                                .frame(width: 48, height: 48)
                                .overlay(val == 2 ? Text("×").foregroundStyle(.secondary) : nil)
                                .onTapGesture {
                                    guard !isSolved else { return }
                                    grid[r][c] = (grid[r][c] + 1) % 3
                                    checkSolved()
                                }
                        }
                    }
                }
            }

            Spacer()

            Button(isSolved ? "Next Picture" : "Reset") {
                if isSolved { puzzleIdx += 1 }
                grid = Array(repeating: Array(repeating: 0, count: 5), count: 5)
                isSolved = false
            }
            .buttonStyle(.borderedProminent)
            .padding(.horizontal)
        }
        .padding(.vertical)
        .navigationTitle("Nonogram")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func clues(for line: [Int]) -> String {
        var runs: [Int] = []
        var cur = 0
        for v in line {
            if v == 1 { cur += 1 }
            else if cur > 0 { runs.append(cur); cur = 0 }
        }
        if cur > 0 { runs.append(cur) }
        return runs.isEmpty ? "0" : runs.map(String.init).joined(separator: " ")
    }

    private func checkSolved() {
        for r in 0..<5 {
            for c in 0..<5 {
                let filled = grid[r][c] == 1 ? 1 : 0
                if filled != solution[r][c] { return }
            }
        }
        isSolved = true
        wins += 1
    }
}
