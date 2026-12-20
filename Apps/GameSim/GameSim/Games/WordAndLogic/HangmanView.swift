import SwiftUI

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
