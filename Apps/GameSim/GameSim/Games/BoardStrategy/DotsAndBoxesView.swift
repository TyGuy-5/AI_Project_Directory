import SwiftUI

// MARK: - 25. Dots & Boxes

struct DotsAndBoxesView: View {
    @AppStorage("wins_dotsAndBoxes") private var wins = 0
    @State private var hLines = Array(repeating: Array(repeating: false, count: 4), count: 5)
    @State private var vLines = Array(repeating: Array(repeating: false, count: 5), count: 4)
    @State private var boxes = Array(repeating: Array(repeating: 0, count: 4), count: 4)
    @State private var isOver = false
    @State private var statusText = "Your Turn — Tap an edge"

    var body: some View {
        VStack(spacing: 16) {
            HStack {
                ScorePill(title: "YOU", value: "\(boxCount(1))")
                ScorePill(title: "BOT", value: "\(boxCount(2))")
                Spacer()
                ScorePill(title: "WINS", value: "\(wins)")
            }
            .padding(.horizontal)

            Text(statusText)
                .font(.headline)

            VStack(spacing: 0) {
                ForEach(0..<4, id: \.self) { r in
                    dotRow(r: r)
                    boxRow(r: r)
                }
                dotRow(r: 4)
            }
            .padding()
            .background(Color(.secondarySystemBackground))
            .clipShape(RoundedRectangle(cornerRadius: 18))
            .padding(.horizontal)

            Spacer()

            Button("New Game") {
                reset()
            }
            .buttonStyle(.borderedProminent)
            .padding(.horizontal)
        }
        .padding(.vertical)
        .navigationTitle("Dots & Boxes")
        .navigationBarTitleDisplayMode(.inline)
    }

    @ViewBuilder
    private func dotRow(r: Int) -> some View {
        HStack(spacing: 0) {
            ForEach(0..<4, id: \.self) { c in
                Circle().fill(.primary).frame(width: 12, height: 12)
                Rectangle()
                    .fill(hLines[r][c] ? Color.blue : Color.secondary.opacity(0.22))
                    .frame(height: 10)
                    .frame(maxWidth: .infinity)
                    .contentShape(Rectangle().inset(by: -8))
                    .onTapGesture {
                        tapHorizontal(r: r, c: c)
                    }
            }
            Circle().fill(.primary).frame(width: 12, height: 12)
        }
    }

    @ViewBuilder
    private func boxRow(r: Int) -> some View {
        HStack(spacing: 0) {
            ForEach(0..<4, id: \.self) { c in
                Rectangle()
                    .fill(vLines[r][c] ? Color.blue : Color.secondary.opacity(0.22))
                    .frame(width: 10, height: 52)
                    .contentShape(Rectangle().inset(by: -8))
                    .onTapGesture {
                        tapVertical(r: r, c: c)
                    }

                RoundedRectangle(cornerRadius: 6)
                    .fill(boxes[r][c] == 1 ? Color.cyan.opacity(0.55) : (boxes[r][c] == 2 ? Color.orange.opacity(0.55) : Color.clear))
                    .frame(maxWidth: .infinity, minHeight: 52, maxHeight: 52)
                    .overlay(
                        Text(boxes[r][c] == 1 ? "YOU" : (boxes[r][c] == 2 ? "BOT" : ""))
                            .font(.caption2.bold())
                    )
            }
            Rectangle()
                .fill(vLines[r][4] ? Color.blue : Color.secondary.opacity(0.22))
                .frame(width: 10, height: 52)
                .contentShape(Rectangle().inset(by: -8))
                .onTapGesture {
                    tapVertical(r: r, c: 4)
                }
        }
    }

    private func boxCount(_ player: Int) -> Int {
        boxes.flatMap { $0 }.filter { $0 == player }.count
    }

    private func claimBoxes(player: Int) -> Bool {
        var claimed = false
        for r in 0..<4 {
            for c in 0..<4 where boxes[r][c] == 0 {
                if hLines[r][c] && hLines[r + 1][c] && vLines[r][c] && vLines[r][c + 1] {
                    boxes[r][c] = player
                    claimed = true
                }
            }
        }
        return claimed
    }

    private func tapHorizontal(r: Int, c: Int) {
        guard !isOver, !hLines[r][c] else { return }
        hLines[r][c] = true
        afterPlayerMove()
    }

    private func tapVertical(r: Int, c: Int) {
        guard !isOver, !vLines[r][c] else { return }
        vLines[r][c] = true
        afterPlayerMove()
    }

    private func afterPlayerMove() {
        let scored = claimBoxes(player: 1)
        if checkOver() { return }
        if scored {
            statusText = "Box claimed! Go again."
        } else {
            statusText = "Bot thinking..."
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                botTurn()
            }
        }
    }

    private func botTurn() {
        guard !isOver else { return }
        var available: [(Bool, Int, Int)] = []
        for r in 0..<5 {
            for c in 0..<4 where !hLines[r][c] { available.append((true, r, c)) }
        }
        for r in 0..<4 {
            for c in 0..<5 where !vLines[r][c] { available.append((false, r, c)) }
        }
        guard let pick = available.randomElement() else { return }
        if pick.0 { hLines[pick.1][pick.2] = true } else { vLines[pick.1][pick.2] = true }
        let scored = claimBoxes(player: 2)
        if checkOver() { return }
        if scored {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                botTurn()
            }
        } else {
            statusText = "Your Turn — Tap an edge"
        }
    }

    private func checkOver() -> Bool {
        let total = boxCount(1) + boxCount(2)
        if total == 16 {
            isOver = true
            let p1 = boxCount(1), p2 = boxCount(2)
            if p1 > p2 {
                wins += 1
                statusText = "You Win \(p1)–\(p2)!"
            } else if p2 > p1 {
                statusText = "Bot Wins \(p2)–\(p1)"
            } else {
                statusText = "Tie \(p1)–\(p2)!"
            }
            return true
        }
        return false
    }

    private func reset() {
        hLines = Array(repeating: Array(repeating: false, count: 4), count: 5)
        vLines = Array(repeating: Array(repeating: false, count: 5), count: 4)
        boxes = Array(repeating: Array(repeating: 0, count: 4), count: 4)
        isOver = false
        statusText = "Your Turn — Tap an edge"
    }
}
