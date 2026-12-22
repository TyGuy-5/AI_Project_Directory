import SwiftUI

// MARK: - 47. Penalty Kicks (Soccer)

struct PenaltyKicksView: View {
    @AppStorage("wins_soccer") private var wins = 0
    @State private var goals = 0
    @State private var kicks = 0
    @State private var keeperZone = 1 // 0 left, 1 center, 2 right
    @State private var ballZone: Int? = nil
    @State private var isKicking = false
    @State private var statusText = "Pick a corner to shoot!"

    var body: some View {
        VStack(spacing: 18) {
            HStack {
                ScorePill(title: "GOALS", value: "\(goals)")
                ScorePill(title: "KICKS", value: "\(kicks)/5")
                Spacer()
                ScorePill(title: "WINS", value: "\(wins)")
            }
            .padding(.horizontal)

            Text(statusText)
                .font(.headline)
                .animation(.easeInOut(duration: 0.2), value: statusText)

            // Goal frame + penalty spot
            VStack(spacing: 24) {
                ZStack {
                    RoundedRectangle(cornerRadius: 12)
                        .fill(Color.green.opacity(0.18))
                        .overlay(
                            RoundedRectangle(cornerRadius: 12)
                                .stroke(.white, lineWidth: 5)
                        )
                        .frame(height: 180)

                    HStack(spacing: 0) {
                        ForEach(0..<3, id: \.self) { zone in
                            ZStack {
                                Color.clear
                                if keeperZone == zone {
                                    Image(systemName: "figure.stand")
                                        .font(.system(size: 52))
                                        .foregroundStyle(.red)
                                        .rotationEffect(.degrees(isKicking ? (zone == 0 ? -28 : (zone == 2 ? 28 : 0)) : 0))
                                        .animation(.spring(response: 0.3, dampingFraction: 0.65), value: keeperZone)
                                }
                            }
                            .frame(maxWidth: .infinity)
                        }
                    }

                    if let target = ballZone {
                        let xOffset: CGFloat = target == 0 ? -95 : (target == 2 ? 95 : 0)
                        Image(systemName: "soccerball")
                            .font(.system(size: 30))
                            .offset(x: xOffset, y: 12)
                            .transition(.scale.combined(with: .move(edge: .bottom)))
                    }
                }
                .padding(.horizontal)

                Image(systemName: "soccerball")
                    .font(.system(size: 38))
                    .opacity(ballZone == nil ? 1 : 0.2)
                    .scaleEffect(ballZone == nil ? 1 : 0.6)
                    .animation(.spring(response: 0.3, dampingFraction: 0.7), value: ballZone)
            }

            HStack(spacing: 12) {
                ForEach(0..<3, id: \.self) { idx in
                    let titles = ["Left", "Center", "Right"]
                    Button("Shoot \(titles[idx])") {
                        kick(zone: idx)
                    }
                    .buttonStyle(.borderedProminent)
                    .frame(maxWidth: .infinity)
                    .disabled(kicks >= 5 || isKicking)
                }
            }
            .padding(.horizontal)

            Spacer()

            Button("New Shootout") {
                goals = 0
                kicks = 0
                keeperZone = 1
                ballZone = nil
                isKicking = false
                statusText = "Pick a corner to shoot!"
            }
            .buttonStyle(.bordered)
        }
        .padding(.vertical)
        .navigationTitle("Penalty Kicks")
        .navigationBarTitleDisplayMode(.inline)
    }

    private func kick(zone: Int) {
        isKicking = true
        kicks += 1
        withAnimation(.spring(response: 0.32, dampingFraction: 0.7)) {
            keeperZone = Int.random(in: 0...2)
            ballZone = zone
        }

        if zone == keeperZone {
            statusText = "Saved by the keeper!"
        } else {
            goals += 1
            statusText = "GOAL!"
        }

        if kicks == 5 {
            if goals >= 3 {
                wins += 1
                statusText = "Shootout Won \(goals)/5!"
            } else {
                statusText = "Shootout Over: \(goals)/5 Goals"
            }
        }

        DispatchQueue.main.asyncAfter(deadline: .now() + 0.65) {
            withAnimation(.easeOut(duration: 0.2)) {
                ballZone = nil
            }
            isKicking = false
        }
    }
}
