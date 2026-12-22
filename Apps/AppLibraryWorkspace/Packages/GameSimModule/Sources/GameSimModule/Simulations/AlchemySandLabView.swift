import Observation
import SwiftUI

enum SandElement: UInt8, CaseIterable, Identifiable {
    case empty = 0
    case sand = 1
    case water = 2
    case fire = 3
    case acid = 4
    case wood = 5
    case steam = 6
    case stone = 7

    var id: UInt8 { rawValue }

    var label: String {
        switch self {
        case .empty: "Erase"
        case .sand: "Sand"
        case .water: "Water"
        case .fire: "Fire"
        case .acid: "Acid"
        case .wood: "Wood"
        case .steam: "Steam"
        case .stone: "Stone"
        }
    }

    var color: Color {
        switch self {
        case .empty: Color(.systemGray4)
        case .sand: Color(red: 0.92, green: 0.76, blue: 0.42)
        case .water: Color(red: 0.18, green: 0.56, blue: 0.96)
        case .fire: Color(red: 1.0, green: 0.36, blue: 0.10)
        case .acid: Color(red: 0.52, green: 0.98, blue: 0.18)
        case .wood: Color(red: 0.52, green: 0.32, blue: 0.16)
        case .steam: Color(red: 0.82, green: 0.88, blue: 0.95)
        case .stone: Color(red: 0.46, green: 0.49, blue: 0.54)
        }
    }
}

@Observable
final class AlchemySandEngine {
    let cols = 96
    let rows = 128

    var selectedElement: SandElement = .sand
    var brushRadius = 3
    var isPaused = false
    var activeParticles = 0

    /// Flat 1D UInt8 grid buffer for cache-friendly cellular automata updates.
    @ObservationIgnored private(set) var grid: [UInt8]
    @ObservationIgnored private var life: [UInt8]
    @ObservationIgnored private var parity = false
    @ObservationIgnored private let clock = FrameDeltaClock()
    @ObservationIgnored private var accumulator: TimeInterval = 0

    init() {
        let count = 96 * 128
        self.grid = Array(repeating: SandElement.empty.rawValue, count: count)
        self.life = Array(repeating: 0, count: count)
        loadVolcanoPreset()
    }

    func clear() {
        grid = Array(repeating: SandElement.empty.rawValue, count: cols * rows)
        life = Array(repeating: 0, count: cols * rows)
        activeParticles = 0
    }

    func loadVolcanoPreset() {
        clear()
        // Stone bowl
        for x in 16..<(cols - 16) {
            setCell(x: x, y: rows - 10, element: .stone)
            setCell(x: x, y: rows - 9, element: .stone)
        }
        for y in (rows - 34)..<(rows - 9) {
            setCell(x: 16, y: y, element: .stone)
            setCell(x: cols - 17, y: y, element: .stone)
        }
        // Wood bridge
        for x in 26..<(cols - 26) {
            setCell(x: x, y: rows - 52, element: .wood)
            setCell(x: x, y: rows - 51, element: .wood)
        }
        // Water pool & sand mound
        for y in (rows - 22)..<(rows - 11) {
            for x in 22..<42 {
                setCell(x: x, y: y, element: .water)
            }
        }
        for y in (rows - 70)..<(rows - 54) {
            let spread = (y - (rows - 70)) / 2
            for x in (48 - spread)...(48 + spread) {
                setCell(x: x, y: y, element: .sand)
            }
        }
        recountParticles()
    }

    func paint(at normalized: CGPoint) {
        let cx = Int(normalized.x * CGFloat(cols))
        let cy = Int(normalized.y * CGFloat(rows))
        let r = brushRadius
        for dy in -r...r {
            for dx in -r...r where dx * dx + dy * dy <= r * r {
                let x = cx + dx
                let y = cy + dy
                guard x >= 0 && x < cols && y >= 0 && y < rows else { continue }
                if selectedElement == .sand || selectedElement == .water || selectedElement == .fire || selectedElement == .acid {
                    if Int.random(in: 0..<3) == 0 { continue }
                }
                setCell(x: x, y: y, element: selectedElement)
            }
        }
        recountParticles()
    }

    private func setCell(x: Int, y: Int, element: SandElement) {
        let idx = y * cols + x
        grid[idx] = element.rawValue
        switch element {
        case .fire: life[idx] = UInt8.random(in: 18...42)
        case .steam: life[idx] = UInt8.random(in: 50...110)
        case .acid: life[idx] = 6
        default: life[idx] = 0
        }
    }

    func advance(to date: Date) {
        guard !isPaused else { return }
        let dt = clock.step(to: date)
        accumulator += dt
        let stepInterval = 1.0 / 45.0
        var didStep = false
        while accumulator >= stepInterval {
            accumulator -= stepInterval
            stepSimulation()
            didStep = true
        }
        if didStep {
            recountParticles()
        }
    }

    private func recountParticles() {
        var count = 0
        for cell in grid where cell != SandElement.empty.rawValue {
            count += 1
        }
        activeParticles = count
    }

    private func stepSimulation() {
        parity.toggle()
        // Bottom-up pass for falling elements (sand, water, acid)
        for y in stride(from: rows - 1, through: 0, by: -1) {
            let xRange = parity ? Array(0..<cols) : Array((0..<cols).reversed())
            for x in xRange {
                let idx = y * cols + x
                let raw = grid[idx]
                switch raw {
                case SandElement.sand.rawValue:
                    updateSand(x: x, y: y, idx: idx)
                case SandElement.water.rawValue:
                    updateWater(x: x, y: y, idx: idx)
                case SandElement.acid.rawValue:
                    updateAcid(x: x, y: y, idx: idx)
                default:
                    break
                }
            }
        }

        // Top-down pass for rising elements (fire, steam)
        for y in 0..<rows {
            let xRange = parity ? Array((0..<cols).reversed()) : Array(0..<cols)
            for x in xRange {
                let idx = y * cols + x
                let raw = grid[idx]
                if raw == SandElement.fire.rawValue {
                    updateFire(x: x, y: y, idx: idx)
                } else if raw == SandElement.steam.rawValue {
                    updateSteam(x: x, y: y, idx: idx)
                }
            }
        }
    }

    private func swap(_ a: Int, _ b: Int) {
        let tmpG = grid[a]
        grid[a] = grid[b]
        grid[b] = tmpG
        let tmpL = life[a]
        life[a] = life[b]
        life[b] = tmpL
    }

    private func updateSand(x: Int, y: Int, idx: Int) {
        guard y + 1 < rows else { return }
        let below = (y + 1) * cols + x
        let belowVal = grid[below]
        if belowVal == SandElement.empty.rawValue || belowVal == SandElement.water.rawValue || belowVal == SandElement.steam.rawValue {
            swap(idx, below)
            return
        }
        let dir = Bool.random() ? -1 : 1
        for d in [dir, -dir] {
            let nx = x + d
            if nx >= 0 && nx < cols {
                let diag = (y + 1) * cols + nx
                let v = grid[diag]
                if v == SandElement.empty.rawValue || v == SandElement.water.rawValue {
                    swap(idx, diag)
                    return
                }
            }
        }
    }

    private func updateWater(x: Int, y: Int, idx: Int) {
        if y + 1 < rows {
            let below = (y + 1) * cols + x
            if grid[below] == SandElement.empty.rawValue || grid[below] == SandElement.steam.rawValue {
                swap(idx, below)
                return
            }
            if grid[below] == SandElement.fire.rawValue {
                grid[below] = SandElement.steam.rawValue
                life[below] = 75
                grid[idx] = SandElement.empty.rawValue
                return
            }
        }
        let dir = Bool.random() ? -1 : 1
        for d in [dir, -dir] {
            let nx = x + d
            guard nx >= 0 && nx < cols else { continue }
            if y + 1 < rows {
                let diag = (y + 1) * cols + nx
                if grid[diag] == SandElement.empty.rawValue {
                    swap(idx, diag)
                    return
                }
            }
            let side = y * cols + nx
            if grid[side] == SandElement.empty.rawValue {
                swap(idx, side)
                return
            }
        }
    }

    private func updateAcid(x: Int, y: Int, idx: Int) {
        // React with neighbors (dissolve sand, wood, stone)
        let offsets = [(0, 1), (-1, 0), (1, 0), (0, -1)]
        for (dx, dy) in offsets {
            let nx = x + dx
            let ny = y + dy
            guard nx >= 0 && nx < cols && ny >= 0 && ny < rows else { continue }
            let nIdx = ny * cols + nx
            let target = grid[nIdx]
            if target == SandElement.sand.rawValue || target == SandElement.wood.rawValue || (target == SandElement.stone.rawValue && Int.random(in: 0..<5) == 0) {
                grid[nIdx] = SandElement.steam.rawValue
                life[nIdx] = 35
                if life[idx] <= 1 {
                    grid[idx] = SandElement.empty.rawValue
                    return
                } else {
                    life[idx] -= 1
                }
            }
        }
        // Flow like water
        updateWater(x: x, y: y, idx: idx)
    }

    private func updateFire(x: Int, y: Int, idx: Int) {
        if life[idx] <= 1 {
            grid[idx] = SandElement.empty.rawValue
            return
        }
        life[idx] -= 1

        // Ignite adjacent wood or extinguish on water
        for (dx, dy) in GridMath.orthogonalOffsets {
            let nx = x + dx
            let ny = y + dy
            guard nx >= 0 && nx < cols && ny >= 0 && ny < rows else { continue }
            let nIdx = ny * cols + nx
            if grid[nIdx] == SandElement.wood.rawValue && Int.random(in: 0..<4) == 0 {
                grid[nIdx] = SandElement.fire.rawValue
                life[nIdx] = UInt8.random(in: 24...48)
            } else if grid[nIdx] == SandElement.water.rawValue {
                grid[idx] = SandElement.steam.rawValue
                life[idx] = 75
                grid[nIdx] = SandElement.empty.rawValue
                return
            }
        }

        // Flicker upward
        if y > 0 {
            let dx = Int.random(in: -1...1)
            let nx = max(0, min(cols - 1, x + dx))
            let above = (y - 1) * cols + nx
            if grid[above] == SandElement.empty.rawValue {
                swap(idx, above)
            }
        }
    }

    private func updateSteam(x: Int, y: Int, idx: Int) {
        if life[idx] <= 1 {
            grid[idx] = Int.random(in: 0..<6) == 0 ? SandElement.water.rawValue : SandElement.empty.rawValue
            life[idx] = 0
            return
        }
        life[idx] -= 1

        if y > 0 {
            let dx = Int.random(in: -1...1)
            let nx = max(0, min(cols - 1, x + dx))
            let above = (y - 1) * cols + nx
            if grid[above] == SandElement.empty.rawValue || grid[above] == SandElement.water.rawValue {
                swap(idx, above)
            }
        }
    }
}

struct AlchemySandLabView: View {
    @State private var engine = AlchemySandEngine()

    var body: some View {
        VStack(spacing: 12) {
            HStack(spacing: 10) {
                ScorePill(title: "PARTICLES", value: "\(engine.activeParticles)")
                ScorePill(title: "BRUSH", value: "\(engine.brushRadius)")
                Spacer()
                Button {
                    engine.isPaused.toggle()
                } label: {
                    Image(systemName: engine.isPaused ? "play.fill" : "pause.fill")
                        .frame(width: 40, height: 38)
                        .background(Color(.secondarySystemFill))
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                }
                Button {
                    engine.loadVolcanoPreset()
                } label: {
                    Image(systemName: "sparkles")
                        .frame(width: 40, height: 38)
                        .background(Color(.secondarySystemFill))
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                }
                Button {
                    engine.clear()
                } label: {
                    Image(systemName: "trash")
                        .frame(width: 40, height: 38)
                        .background(Color(.secondarySystemFill))
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                }
            }
            .padding(.horizontal)

            GeometryReader { geo in
                TimelineView(.animation(paused: engine.isPaused)) { timeline in
                    Canvas { context, size in
                        engine.advance(to: timeline.date)
                        let cw = size.width / CGFloat(engine.cols)
                        let ch = size.height / CGFloat(engine.rows)

                        context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Color(red: 0.07, green: 0.08, blue: 0.11)))

                        let palette = SandElement.allCases.map(\.color)
                        for y in 0..<engine.rows {
                            let rowOffset = y * engine.cols
                            for x in 0..<engine.cols {
                                let raw = Int(engine.grid[rowOffset + x])
                                guard raw != 0 else { continue }
                                let rect = CGRect(x: CGFloat(x) * cw, y: CGFloat(y) * ch, width: cw + 0.5, height: ch + 0.5)
                                context.fill(Path(rect), with: .color(palette[raw]))
                            }
                        }
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: 18, style: .continuous)
                        .stroke(Color(.separator), lineWidth: 1)
                )
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { value in
                            let nx = Physics2D.clamp(value.location.x / max(1, geo.size.width), min: 0, max: 0.999)
                            let ny = Physics2D.clamp(value.location.y / max(1, geo.size.height), min: 0, max: 0.999)
                            engine.paint(at: CGPoint(x: nx, y: ny))
                        }
                )
            }
            .padding(.horizontal)

            // Element palette
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(SandElement.allCases) { element in
                        let selected = engine.selectedElement == element
                        Button {
                            engine.selectedElement = element
                            FeedbackEngine.selection()
                        } label: {
                            HStack(spacing: 6) {
                                Circle()
                                    .fill(element.color)
                                    .frame(width: 12, height: 12)
                                Text(element.label)
                                    .font(.caption.weight(.semibold))
                            }
                            .padding(.horizontal, 12)
                            .padding(.vertical, 8)
                            .background(selected ? Color.accentColor : Color(.secondarySystemBackground))
                            .foregroundStyle(selected ? .white : .primary)
                            .clipShape(Capsule())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal)
            }

            HStack {
                Text("Brush Size")
                    .font(.caption.bold())
                    .foregroundStyle(.secondary)
                Slider(
                    value: Binding(
                        get: { Double(engine.brushRadius) },
                        set: { engine.brushRadius = Int($0.rounded()) }
                    ),
                    in: 1...6,
                    step: 1
                )
            }
            .padding(.horizontal)
        }
        .padding(.vertical, 10)
        .navigationTitle("Alchemy Sand Lab")
        .navigationBarTitleDisplayMode(.inline)
        .onDisappear { engine.isPaused = true }
    }
}
