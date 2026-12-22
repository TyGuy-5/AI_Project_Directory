import SwiftUI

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
