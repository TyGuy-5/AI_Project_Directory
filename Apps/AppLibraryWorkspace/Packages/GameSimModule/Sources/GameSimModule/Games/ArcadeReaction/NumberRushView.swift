import SwiftUI

struct NumberRushView: View {
    @AppStorage("best_numberRush") private var bestTenths = 0
    @State private var numbers: [Int] = Array(1...16).shuffled()
    @State private var nextTarget = 1
    @State private var startDate: Date? = nil
    @State private var finalTenths = 0
    @State private var isRunning = false
    @State private var isFinished = false

    private let columns = Array(repeating: GridItem(.flexible(), spacing: 10), count: 4)

    var body: some View {
        TimelineView(.animation(paused: !isRunning)) { timeline in
            let currentTenths: Int = {
                if isFinished { return finalTenths }
                guard isRunning, let start = startDate else { return 0 }
                return max(0, Int(timeline.date.timeIntervalSince(start) * 10))
            }()

            VStack(spacing: 18) {
                HStack {
                    ScorePill(title: "NEXT", value: isFinished ? "DONE" : "\(nextTarget)")
                    ScorePill(title: "TIME", value: String(format: "%.1fs", Double(currentTenths) / 10.0))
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
                            tapNumber(num, now: timeline.date)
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
                    Text(String(format: "Cleared in %.1f seconds!", Double(finalTenths) / 10.0))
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
        }
        .padding(.vertical)
        .navigationTitle("Number Rush")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func tapNumber(_ num: Int, now: Date) {
        if !isRunning && !isFinished {
            startDate = now
            isRunning = true
        }
        guard num == nextTarget else { return }
        FeedbackEngine.impact(.light)
        if nextTarget == 16 {
            nextTarget = 17
            isRunning = false
            isFinished = true
            let tenths = max(1, Int((now.timeIntervalSince(startDate ?? now)) * 10))
            finalTenths = tenths
            bestTenths = ScoreStore.recordBestLow(tenths, forKey: "best_numberRush")
            FeedbackEngine.notify(.success)
        } else {
            nextTarget += 1
        }
    }

    private func resetGame() {
        numbers = Array(1...16).shuffled()
        nextTarget = 1
        startDate = nil
        finalTenths = 0
        isRunning = false
        isFinished = false
    }
}
