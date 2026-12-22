import Observation
import SwiftUI

@Observable
final class OpticsPrismEngine {
    enum OpticPiece: Int, CaseIterable {
        case empty = 0
        case mirrorSlash = 1      // /
        case mirrorBackslash = 2  // \
        case splitter = 3         // reflects 90 deg + transmits straight
        case prism = 4            // disperses white -> R (up), G (straight), B (down)

        var label: String {
            switch self {
            case .empty: "Empty"
            case .mirrorSlash: "Mirror /"
            case .mirrorBackslash: "Mirror \\"
            case .splitter: "Splitter"
            case .prism: "Prism"
            }
        }
    }

    struct LightColor: OptionSet, Hashable {
        let rawValue: Int
        static let red = LightColor(rawValue: 1 << 0)
        static let green = LightColor(rawValue: 1 << 1)
        static let blue = LightColor(rawValue: 1 << 2)
        static let white: LightColor = [.red, .green, .blue]

        var swiftUIColor: Color {
            switch rawValue {
            case LightColor.red.rawValue: .red
            case LightColor.green.rawValue: .green
            case LightColor.blue.rawValue: .blue
            case LightColor.red.union(.green).rawValue: .yellow
            case LightColor.red.union(.blue).rawValue: .purple
            case LightColor.green.union(.blue).rawValue: .cyan
            default: .white
            }
        }
    }

    struct RaySegment {
        let start: GridPoint
        let end: GridPoint
        let color: LightColor
    }

    struct Receiver {
        let pos: GridPoint
        let requiredColor: LightColor
        var isPowered: Bool = false
    }

    let cols = 7
    let rows = 9

    var levelIndex = 0
    var solvedCount = ScoreStore.integer(forKey: "best_opticsPrismLab")
    var selectedTool: OpticPiece = .mirrorSlash
    var isSolved = false

    @ObservationIgnored private(set) var emitter = GridPoint(r: 4, c: 0)
    @ObservationIgnored private(set) var emitterDir = GridDirection.right
    @ObservationIgnored private(set) var board: [OpticPiece] = Array(repeating: .empty, count: 63)
    @ObservationIgnored private(set) var lockedCells: Set<Int> = []
    @ObservationIgnored private(set) var receivers: [Receiver] = []
    @ObservationIgnored private(set) var rays: [RaySegment] = []

    init() {
        loadLevel(0)
    }

    func loadLevel(_ index: Int) {
        levelIndex = index % 3
        board = Array(repeating: .empty, count: cols * rows)
        lockedCells = []
        isSolved = false

        switch levelIndex {
        case 0:
            // Level 1: Split white into RGB and catch R & B + G
            emitter = GridPoint(r: 4, c: 0)
            emitterDir = .right
            receivers = [
                Receiver(pos: GridPoint(r: 1, c: 3), requiredColor: .red),
                Receiver(pos: GridPoint(r: 4, c: 6), requiredColor: .green),
                Receiver(pos: GridPoint(r: 7, c: 3), requiredColor: .blue)
            ]
            // Starter hint prism
            board[4 * cols + 3] = .prism
        case 1:
            // Level 2: Two mirrors + prism routing
            emitter = GridPoint(r: 1, c: 0)
            emitterDir = .right
            receivers = [
                Receiver(pos: GridPoint(r: 3, c: 5), requiredColor: .red),
                Receiver(pos: GridPoint(r: 6, c: 6), requiredColor: .green),
                Receiver(pos: GridPoint(r: 8, c: 5), requiredColor: .blue)
            ]
        default:
            // Level 3: Splitter + Prism challenge
            emitter = GridPoint(r: 7, c: 0)
            emitterDir = .right
            receivers = [
                Receiver(pos: GridPoint(r: 1, c: 2), requiredColor: .white),
                Receiver(pos: GridPoint(r: 4, c: 5), requiredColor: .red),
                Receiver(pos: GridPoint(r: 7, c: 6), requiredColor: .green)
            ]
        }

        lockedCells.insert(emitter.r * cols + emitter.c)
        for r in receivers {
            lockedCells.insert(r.pos.r * cols + r.pos.c)
        }
        traceAllRays()
    }

    func tapCell(r: Int, c: Int) {
        guard GridMath.inBounds(r: r, c: c, rows: rows, cols: cols) else { return }
        let idx = r * cols + c
        guard !lockedCells.contains(idx) else { return }

        if board[idx] == selectedTool {
            // Cycle orientation or clear
            switch board[idx] {
            case .mirrorSlash: board[idx] = .mirrorBackslash
            case .mirrorBackslash: board[idx] = .empty
            default: board[idx] = .empty
            }
        } else {
            board[idx] = selectedTool
        }
        FeedbackEngine.impact(.light)
        traceAllRays()
    }

    func clearBoard() {
        for idx in board.indices where !lockedCells.contains(idx) {
            board[idx] = .empty
        }
        isSolved = false
        traceAllRays()
    }

    func traceAllRays() {
        rays = []
        for i in receivers.indices {
            receivers[i].isPowered = false
        }

        var receivedColors: [GridPoint: LightColor] = [:]
        var visitedStates = Set<Int>()

        func trace(from start: GridPoint, dir: GridDirection, color: LightColor, depth: Int) {
            guard depth < 24, !color.isEmpty else { return }
            var cur = start
            var steps = 0

            while steps < 20 {
                steps += 1
                let next = cur.moved(by: dir)
                if !GridMath.inBounds(r: next.r, c: next.c, rows: rows, cols: cols) {
                    rays.append(RaySegment(start: start, end: cur, color: color))
                    return
                }

                // Check receiver hit
                if let rIdx = receivers.firstIndex(where: { $0.pos == next }) {
                    rays.append(RaySegment(start: start, end: next, color: color))
                    let merged = (receivedColors[next] ?? []).union(color)
                    receivedColors[next] = merged
                    if merged.contains(receivers[rIdx].requiredColor) {
                        receivers[rIdx].isPowered = true
                    }
                    return
                }

                let piece = board[next.r * cols + next.c]
                if piece != .empty {
                    rays.append(RaySegment(start: start, end: next, color: color))
                    let stateKey = ((next.r * cols + next.c) << 8) | (dirHash(dir) << 4) | color.rawValue
                    guard visitedStates.insert(stateKey).inserted else { return }

                    switch piece {
                    case .empty:
                        break
                    case .mirrorSlash:
                        // / reflects: right->up, up->right, left->down, down->left
                        let newDir: GridDirection = switch dir {
                        case .right: .up
                        case .up: .right
                        case .left: .down
                        case .down: .left
                        }
                        trace(from: next, dir: newDir, color: color, depth: depth + 1)
                    case .mirrorBackslash:
                        // \ reflects: right->down, down->right, left->up, up->left
                        let newDir: GridDirection = switch dir {
                        case .right: .down
                        case .down: .right
                        case .left: .up
                        case .up: .left
                        }
                        trace(from: next, dir: newDir, color: color, depth: depth + 1)
                    case .splitter:
                        let perpDir: GridDirection = switch dir {
                        case .right: .up
                        case .up: .right
                        case .left: .down
                        case .down: .left
                        }
                        trace(from: next, dir: dir, color: color, depth: depth + 1)
                        trace(from: next, dir: perpDir, color: color, depth: depth + 1)
                    case .prism:
                        // Refracts components into 3 angles (left-turn = red, straight = green, right-turn = blue)
                        if color.contains(.red) {
                            trace(from: next, dir: turnLeft(dir), color: .red, depth: depth + 1)
                        }
                        if color.contains(.green) {
                            trace(from: next, dir: dir, color: .green, depth: depth + 1)
                        }
                        if color.contains(.blue) {
                            trace(from: next, dir: turnRight(dir), color: .blue, depth: depth + 1)
                        }
                    }
                    return
                }
                cur = next
            }
        }

        trace(from: emitter, dir: emitterDir, color: .white, depth: 0)

        let wasSolved = isSolved
        isSolved = receivers.allSatisfy(\.isPowered)
        if isSolved && !wasSolved {
            solvedCount = ScoreStore.incrementWins(forKey: "best_opticsPrismLab")
            FeedbackEngine.notify(.success)
        }
    }

    private func turnLeft(_ dir: GridDirection) -> GridDirection {
        switch dir {
        case .right: .up
        case .up: .left
        case .left: .down
        case .down: .right
        }
    }

    private func turnRight(_ dir: GridDirection) -> GridDirection {
        switch dir {
        case .right: .down
        case .down: .left
        case .left: .up
        case .up: .right
        }
    }

    private func dirHash(_ dir: GridDirection) -> Int {
        switch dir {
        case .up: 0
        case .down: 1
        case .left: 2
        case .right: 3
        }
    }
}

struct OpticsPrismLabView: View {
    @State private var engine = OpticsPrismEngine()

    var body: some View {
        VStack(spacing: 12) {
            HStack {
                ScorePill(title: "LEVEL", value: "\(engine.levelIndex + 1)/3")
                ScorePill(title: "TARGETS", value: "\(engine.receivers.filter(\.isPowered).count)/\(engine.receivers.count)")
                Spacer()
                ScorePill(title: "SOLVED", value: "\(engine.solvedCount)")
            }
            .padding(.horizontal)

            Text(engine.isSolved ? "All receivers powered!" : "Place mirrors, splitters & prisms to route RGB beams.")
                .font(.caption.bold())
                .foregroundStyle(engine.isSolved ? .green : .secondary)

            GeometryReader { geo in
                Canvas { context, size in
                    let cw = size.width / CGFloat(engine.cols)
                    let ch = size.height / CGFloat(engine.rows)

                    context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Color(red: 0.04, green: 0.05, blue: 0.09)))

                    // Subtle grid
                    for r in 0..<engine.rows {
                        for c in 0..<engine.cols {
                            let rect = CGRect(x: CGFloat(c) * cw + 2, y: CGFloat(r) * ch + 2, width: cw - 4, height: ch - 4)
                            context.stroke(Path(roundedRect: rect, cornerRadius: 8), with: .color(.white.opacity(0.08)), lineWidth: 1)
                        }
                    }

                    // Additive glow laser rays
                    context.drawLayer { layer in
                        layer.blendMode = .plusLighter
                        for seg in engine.rays {
                            let p1 = CGPoint(x: (CGFloat(seg.start.c) + 0.5) * cw, y: (CGFloat(seg.start.r) + 0.5) * ch)
                            let p2 = CGPoint(x: (CGFloat(seg.end.c) + 0.5) * cw, y: (CGFloat(seg.end.r) + 0.5) * ch)
                            var path = Path()
                            path.move(to: p1)
                            path.addLine(to: p2)
                            let col = seg.color.swiftUIColor
                            layer.stroke(path, with: .color(col.opacity(0.35)), lineWidth: 10)
                            layer.stroke(path, with: .color(col), lineWidth: 3)
                        }
                    }

                    // Emitter
                    let ex = (CGFloat(engine.emitter.c) + 0.5) * cw
                    let ey = (CGFloat(engine.emitter.r) + 0.5) * ch
                    let eRect = CGRect(x: ex - 16, y: ey - 16, width: 32, height: 32)
                    context.fill(Path(roundedRect: eRect, cornerRadius: 8), with: .color(.white))
                    context.draw(Image(systemName: "laser.burst"), at: CGPoint(x: ex, y: ey))

                    // Receivers
                    for rec in engine.receivers {
                        let rx = (CGFloat(rec.pos.c) + 0.5) * cw
                        let ry = (CGFloat(rec.pos.r) + 0.5) * ch
                        let rect = CGRect(x: rx - 16, y: ry - 16, width: 32, height: 32)
                        let col = rec.requiredColor.swiftUIColor
                        context.fill(Path(ellipseIn: rect), with: .color(rec.isPowered ? col : col.opacity(0.22)))
                        context.stroke(Path(ellipseIn: rect), with: .color(col), lineWidth: 2.5)
                    }

                    // Optical components
                    for r in 0..<engine.rows {
                        for c in 0..<engine.cols {
                            let piece = engine.board[r * engine.cols + c]
                            guard piece != .empty else { continue }
                            let cx = (CGFloat(c) + 0.5) * cw
                            let cy = (CGFloat(r) + 0.5) * ch
                            let d = min(cw, ch) * 0.34

                            switch piece {
                            case .empty: break
                            case .mirrorSlash:
                                var p = Path()
                                p.move(to: CGPoint(x: cx - d, y: cy + d))
                                p.addLine(to: CGPoint(x: cx + d, y: cy - d))
                                context.stroke(p, with: .color(.cyan), lineWidth: 4)
                            case .mirrorBackslash:
                                var p = Path()
                                p.move(to: CGPoint(x: cx - d, y: cy - d))
                                p.addLine(to: CGPoint(x: cx + d, y: cy + d))
                                context.stroke(p, with: .color(.cyan), lineWidth: 4)
                            case .splitter:
                                var p = Path()
                                p.move(to: CGPoint(x: cx - d, y: cy + d))
                                p.addLine(to: CGPoint(x: cx + d, y: cy - d))
                                context.stroke(p, with: .color(.yellow), style: StrokeStyle(lineWidth: 4, dash: [5, 4]))
                            case .prism:
                                var tri = Path()
                                tri.move(to: CGPoint(x: cx, y: cy - d))
                                tri.addLine(to: CGPoint(x: cx + d, y: cy + d))
                                tri.addLine(to: CGPoint(x: cx - d, y: cy + d))
                                tri.closeSubpath()
                                context.fill(tri, with: .color(.white.opacity(0.22)))
                                context.stroke(tri, with: .color(.white), lineWidth: 2)
                            }
                        }
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                .contentShape(Rectangle())
                .gesture(
                    SpatialTapGesture()
                        .onEnded { value in
                            let c = Int((value.location.x / max(1, geo.size.width)) * CGFloat(engine.cols))
                            let r = Int((value.location.y / max(1, geo.size.height)) * CGFloat(engine.rows))
                            engine.tapCell(r: r, c: c)
                        }
                )
            }
            .padding(.horizontal)

            // Tool selector
            HStack(spacing: 8) {
                ForEach([OpticsPrismEngine.OpticPiece.mirrorSlash, .mirrorBackslash, .splitter, .prism], id: \.self) { tool in
                    let selected = engine.selectedTool == tool
                    Button(tool.label) {
                        engine.selectedTool = tool
                        FeedbackEngine.selection()
                    }
                    .font(.caption.weight(.semibold))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 8)
                    .frame(maxWidth: .infinity)
                    .background(selected ? Color.accentColor : Color(.secondarySystemBackground))
                    .foregroundStyle(selected ? .white : .primary)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                }
            }
            .padding(.horizontal)

            HStack(spacing: 12) {
                Button("Clear") {
                    engine.clearBoard()
                }
                .buttonStyle(.bordered)
                .frame(maxWidth: .infinity)

                Button(engine.isSolved ? "Next Level" : "Skip Level") {
                    engine.loadLevel(engine.levelIndex + 1)
                }
                .buttonStyle(.borderedProminent)
                .frame(maxWidth: .infinity)
            }
            .padding(.horizontal)
        }
        .padding(.vertical, 10)
        .navigationTitle("Optics & Prism Lab")
        .navigationBarTitleDisplayMode(.inline)
    }
}
