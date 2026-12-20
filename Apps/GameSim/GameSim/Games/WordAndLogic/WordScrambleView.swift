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
