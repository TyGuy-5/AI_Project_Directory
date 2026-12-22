import SwiftUI

// MARK: - 25. Dots & Boxes

struct DotsAndBoxesView: View {
    private struct Edge: Equatable {
        let isHorizontal: Bool
        let r: Int
        let c: Int
    }

    @AppStorage("wins_dotsAndBoxes") private var wins = 0
    @State private var hLines = Array(repeating: Array(repeating: false, count: 4), count: 5)
    @State private var vLines = Array(repeating: Array(repeating: false, count: 5), count: 4)
    @State private var boxes = Array(repeating: Array(repeating: 0, count: 4), count: 4)
    @State private var lastEdge: Edge? = nil
    @State private var lastEdgeByBot = false
    @State private var isBotTurn = false
    @State private var matchGen = 0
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
                let edge = Edge(isHorizontal: true, r: r, c: c)
                Circle().fill(.primary).frame(width: 12, height: 12)
                Rectangle()
                    .fill(edgeColor(edge, drawn: hLines[r][c]))
                    .frame(height: 10)
                    .frame(maxWidth: .infinity)
                    .contentShape(Rectangle().inset(by: -8))
                    .onTapGesture {
                        tapEdge(edge)
                    }
            }
            Circle().fill(.primary).frame(width: 12, height: 12)
        }
    }

    @ViewBuilder
    private func boxRow(r: Int) -> some View {
        HStack(spacing: 0) {
            ForEach(0..<4, id: \.self) { c in
                let edge = Edge(isHorizontal: false, r: r, c: c)
                Rectangle()
                    .fill(edgeColor(edge, drawn: vLines[r][c]))
                    .frame(width: 10, height: 52)
                    .contentShape(Rectangle().inset(by: -8))
                    .onTapGesture {
                        tapEdge(edge)
                    }
                RoundedRectangle(cornerRadius: 6)
                    .fill(boxes[r][c] == 1 ? Color.cyan.opacity(0.55) : (boxes[r][c] == 2 ? Color.orange.opacity(0.55) : Color.clear))
                    .frame(maxWidth: .infinity, minHeight: 52, maxHeight: 52)
                    .overlay(
                        Text(boxes[r][c] == 1 ? "YOU" : (boxes[r][c] == 2 ? "BOT" : ""))
                            .font(.caption2.bold())
                    )
            }
            let rightEdge = Edge(isHorizontal: false, r: r, c: 4)
            Rectangle()
                .fill(edgeColor(rightEdge, drawn: vLines[r][4]))
                .frame(width: 10, height: 52)
                .contentShape(Rectangle().inset(by: -8))
                .onTapGesture {
                    tapEdge(rightEdge)
                }
        }
    }

    private func edgeColor(_ edge: Edge, drawn: Bool) -> Color {
        guard drawn else { return Color.secondary.opacity(0.22) }
        if lastEdge == edge {
            return lastEdgeByBot ? Color.orange : Color.cyan
        }
        return Color.blue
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

    private func tapEdge(_ edge: Edge) {
        guard !isOver, !isBotTurn, !isDrawn(edge, h: hLines, v: vLines) else { return }
        draw(edge, h: &hLines, v: &vLines)
        lastEdge = edge
        lastEdgeByBot = false
        let scored = claimBoxes(player: 1)
        if checkOver() { return }
        if scored {
            statusText = "Box claimed! Go again."
        } else {
            isBotTurn = true
            let gen = matchGen
            statusText = "Bot thinking..."
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
                botTurn(gen: gen)
            }
        }
    }

    private func botTurn(gen: Int) {
        guard !isOver, gen == matchGen else { return }
        guard let pick = chooseSmartBotEdge() else {
            isBotTurn = false
            return
        }
        draw(pick, h: &hLines, v: &vLines)
        lastEdge = pick
        lastEdgeByBot = true
        let scored = claimBoxes(player: 2)
        if checkOver() {
            isBotTurn = false
            return
        }
        if scored {
            statusText = "Bot claimed a box..."
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.25) {
                botTurn(gen: gen)
            }
        } else {
            isBotTurn = false
            statusText = "Your Turn — Tap an edge"
        }
    }

    // MARK: - Smart Bot Strategy

    private func chooseSmartBotEdge() -> Edge? {
        let open = openEdges(h: hLines, v: vLines)
        guard !open.isEmpty else { return nil }

        // 1. Complete any 3-sided box immediately (prefer double-box closures).
        let scoringMoves = open.compactMap { edge -> (Edge, Int)? in
            let completes = adjacentBoxes(for: edge).filter { sidesDrawn(r: $0.0, c: $0.1, h: hLines, v: vLines) == 3 }.count
            return completes > 0 ? (edge, completes) : nil
        }
        if let maxCompletions = scoringMoves.map(\.1).max() {
            return scoringMoves.filter { $0.1 == maxCompletions }.randomElement()?.0
        }

        // 2. Choose a safe edge that does not create a 3-sided box for the player.
        let safeMoves = open.filter { edge in
            adjacentBoxes(for: edge).allSatisfy { sidesDrawn(r: $0.0, c: $0.1, h: hLines, v: vLines) < 2 }
        }
        if let safePick = safeMoves.randomElement() {
            return safePick
        }

        // 3. Forced sacrifice: pick the edge that hands over the shortest capture chain.
        var bestLoss = Int.max
        var bestEdges: [Edge] = []
        for edge in open {
            let loss = simulatedChainLoss(afterPlaying: edge)
            if loss < bestLoss {
                bestLoss = loss
                bestEdges = [edge]
            } else if loss == bestLoss {
                bestEdges.append(edge)
            }
        }
        return bestEdges.randomElement() ?? open.randomElement()
    }

    private func simulatedChainLoss(afterPlaying edge: Edge) -> Int {
        var h = hLines
        var v = vLines
        var b = boxes
        draw(edge, h: &h, v: &v)
        var captured = 0
        var progress = true
        while progress {
            progress = false
            for r in 0..<4 {
                for c in 0..<4 where b[r][c] == 0 {
                    if sidesDrawn(r: r, c: c, h: h, v: v) == 3 {
                        if let fourth = missingEdge(r: r, c: c, h: h, v: v) {
                            draw(fourth, h: &h, v: &v)
                        }
                        for br in 0..<4 {
                            for bc in 0..<4 where b[br][bc] == 0 && sidesDrawn(r: br, c: bc, h: h, v: v) == 4 {
                                b[br][bc] = 1
                                captured += 1
                            }
                        }
                        progress = true
                    }
                }
            }
        }
        return captured
    }

    private func openEdges(h: [[Bool]], v: [[Bool]]) -> [Edge] {
        var result: [Edge] = []
        for r in 0..<5 {
            for c in 0..<4 where !h[r][c] { result.append(Edge(isHorizontal: true, r: r, c: c)) }
        }
        for r in 0..<4 {
            for c in 0..<5 where !v[r][c] { result.append(Edge(isHorizontal: false, r: r, c: c)) }
        }
        return result
    }

    private func isDrawn(_ edge: Edge, h: [[Bool]], v: [[Bool]]) -> Bool {
        edge.isHorizontal ? h[edge.r][edge.c] : v[edge.r][edge.c]
    }

    private func draw(_ edge: Edge, h: inout [[Bool]], v: inout [[Bool]]) {
        if edge.isHorizontal { h[edge.r][edge.c] = true } else { v[edge.r][edge.c] = true }
    }

    private func adjacentBoxes(for edge: Edge) -> [(Int, Int)] {
        var res: [(Int, Int)] = []
        if edge.isHorizontal {
            if edge.r > 0 { res.append((edge.r - 1, edge.c)) }
            if edge.r < 4 { res.append((edge.r, edge.c)) }
        } else {
            if edge.c > 0 { res.append((edge.r, edge.c - 1)) }
            if edge.c < 4 { res.append((edge.r, edge.c)) }
        }
        return res
    }

    private func sidesDrawn(r: Int, c: Int, h: [[Bool]], v: [[Bool]]) -> Int {
        (h[r][c] ? 1 : 0) + (h[r + 1][c] ? 1 : 0) + (v[r][c] ? 1 : 0) + (v[r][c + 1] ? 1 : 0)
    }

    private func missingEdge(r: Int, c: Int, h: [[Bool]], v: [[Bool]]) -> Edge? {
        if !h[r][c] { return Edge(isHorizontal: true, r: r, c: c) }
        if !h[r + 1][c] { return Edge(isHorizontal: true, r: r + 1, c: c) }
        if !v[r][c] { return Edge(isHorizontal: false, r: r, c: c) }
        if !v[r][c + 1] { return Edge(isHorizontal: false, r: r, c: c + 1) }
        return nil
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
        matchGen &+= 1
        isBotTurn = false
        lastEdge = nil
        hLines = Array(repeating: Array(repeating: false, count: 4), count: 5)
        vLines = Array(repeating: Array(repeating: false, count: 5), count: 4)
        boxes = Array(repeating: Array(repeating: 0, count: 4), count: 4)
        isOver = false
        statusText = "Your Turn — Tap an edge"
    }
}
