import SwiftUI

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
