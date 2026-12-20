import SwiftUI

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
