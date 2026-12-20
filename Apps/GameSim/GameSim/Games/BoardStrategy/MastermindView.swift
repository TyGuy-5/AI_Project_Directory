import SwiftUI

// MARK: - 26. Mastermind

struct MastermindView: View {
    private struct GuessRow: Identifiable {
        let id = UUID()
        let pegs: [Int]
        let exact: Int
        let misplaced: Int
    }

    private let colors: [Color] = [.red, .blue, .green, .yellow, .purple, .orange]

    @AppStorage("wins_mastermind") private var wins = 0
    @State private var secret: [Int] = []
    @State private var currentGuess: [Int] = [0, 1, 2, 3]
    @State private var history: [GuessRow] = []
    @State private var isWon = false
    @State private var isLost = false

    var body: some View {
        VStack(spacing: 14) {
            HStack {
                ScorePill(title: "TRIES", value: "\(history.count)/10")
                Spacer()
                ScorePill(title: "WINS", value: "\(wins)")
            }
            .padding(.horizontal)

            ScrollView {
                VStack(spacing: 8) {
                    ForEach(history) { row in
                        HStack {
                            HStack(spacing: 8) {
                                ForEach(0..<4, id: \.self) { i in
                                    Circle().fill(colors[row.pegs[i]]).frame(width: 28, height: 28)
                                }
                            }
                            Spacer()
                            Text("● \(row.exact)  ○ \(row.misplaced)")
                                .font(.subheadline.bold().monospacedDigit())
                        }
                        .padding(.horizontal, 14)
                        .padding(.vertical, 8)
                        .background(Color(.secondarySystemBackground))
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                    }
                }
                .padding(.horizontal)
            }

            if isWon || isLost {
                Text(isWon ? "Code Cracked in \(history.count) tries!" : "Out of tries!")
                    .font(.headline)
                    .foregroundStyle(isWon ? .green : .red)
            }

            HStack(spacing: 12) {
                ForEach(0..<4, id: \.self) { idx in
                    Circle()
                        .fill(colors[currentGuess[idx]])
                        .frame(width: 48, height: 48)
                        .overlay(Circle().stroke(.primary.opacity(0.25), lineWidth: 2))
                        .onTapGesture {
                            currentGuess[idx] = (currentGuess[idx] + 1) % colors.count
                        }
                }
            }
            .disabled(isWon || isLost)

            Text("Tap pegs to cycle colors • ● = exact, ○ = wrong spot")
                .font(.caption)
                .foregroundStyle(.secondary)

            HStack(spacing: 12) {
                Button("Submit Guess") {
                    submitGuess()
                }
                .buttonStyle(.borderedProminent)
                .frame(maxWidth: .infinity)
                .disabled(isWon || isLost)

                Button("New Code") {
                    newGame()
                }
                .buttonStyle(.bordered)
            }
            .padding(.horizontal)
        }
        .padding(.vertical)
        .navigationTitle("Mastermind")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear {
            if secret.isEmpty { newGame() }
        }
    }

    private func newGame() {
        secret = (0..<4).map { _ in Int.random(in: 0..<colors.count) }
        currentGuess = [0, 1, 2, 3]
        history = []
        isWon = false
        isLost = false
    }

    private func submitGuess() {
        var exact = 0
        var remSecret: [Int] = []
        var remGuess: [Int] = []
        for i in 0..<4 {
            if currentGuess[i] == secret[i] {
                exact += 1
            } else {
                remSecret.append(secret[i])
                remGuess.append(currentGuess[i])
            }
        }
        var misplaced = 0
        for g in remGuess {
            if let idx = remSecret.firstIndex(of: g) {
                misplaced += 1
                remSecret.remove(at: idx)
            }
        }

        history.append(GuessRow(pegs: currentGuess, exact: exact, misplaced: misplaced))
        if exact == 4 {
            isWon = true
            wins += 1
        } else if history.count >= 10 {
            isLost = true
        }
    }
}
