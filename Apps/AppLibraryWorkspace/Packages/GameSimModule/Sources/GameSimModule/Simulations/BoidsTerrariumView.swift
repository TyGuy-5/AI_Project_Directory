import Charts
import Observation
import SwiftUI

@Observable
final class BoidsTerrariumEngine {
    enum SpawnMode: String, CaseIterable, Identifiable {
        case prey = "Prey"
        case predator = "Predator"
        case food = "Food"
        var id: String { rawValue }
    }

    struct Boid {
        var pos: CGPoint
        var vel: CGVector
        var isPredator: Bool
        var energy: Double
        var speedGene: Double
        var hue: Double
    }

    struct PopulationSample: Identifiable {
        let id = UUID()
        let tick: Int
        let species: String
        let count: Int
    }

    var spawnMode: SpawnMode = .prey
    var cohesionWeight: Double = 1.0
    var speedMultiplier: Double = 1.0
    var mutationRate: Double = 0.25
    var isPaused = false

    var preyCount = 0
    var predatorCount = 0
    var foodCount = 0
    var history: [PopulationSample] = []

    @ObservationIgnored private(set) var boids: [Boid] = []
    @ObservationIgnored private(set) var food: [CGPoint] = []
    @ObservationIgnored private let clock = FrameDeltaClock()
    @ObservationIgnored private var sampleAccum: TimeInterval = 0
    @ObservationIgnored private var sampleTick = 0
    @ObservationIgnored private var spatialGrid: [Int: [Int]] = [:]
    private let hashCols = 10
    private let hashRows = 10

    init() {
        resetEcosystem()
    }

    func resetEcosystem() {
        boids.removeAll()
        food.removeAll()
        history.removeAll()
        sampleTick = 0
        sampleAccum = 0

        for _ in 0..<28 {
            addPrey(at: CGPoint(x: CGFloat.random(in: 0.1...0.9), y: CGFloat.random(in: 0.1...0.9)), speedGene: 1.0, hue: 0.45)
        }
        for _ in 0..<4 {
            addPredator(at: CGPoint(x: CGFloat.random(in: 0.15...0.85), y: CGFloat.random(in: 0.15...0.85)), speedGene: 1.0)
        }
        for _ in 0..<24 {
            food.append(CGPoint(x: CGFloat.random(in: 0.08...0.92), y: CGFloat.random(in: 0.08...0.92)))
        }
        syncCounts()
        recordSample()
    }

    func spawn(at normalized: CGPoint) {
        switch spawnMode {
        case .prey:
            if boids.count < 110 {
                addPrey(at: normalized, speedGene: 1.0, hue: 0.46)
            }
        case .predator:
            if boids.count < 110 {
                addPredator(at: normalized, speedGene: 1.0)
            }
        case .food:
            for _ in 0..<4 where food.count < 90 {
                let jitter = CGPoint(
                    x: Physics2D.clamp(normalized.x + CGFloat.random(in: -0.05...0.05), min: 0.04, max: 0.96),
                    y: Physics2D.clamp(normalized.y + CGFloat.random(in: -0.05...0.05), min: 0.04, max: 0.96)
                )
                food.append(jitter)
            }
        }
        syncCounts()
        FeedbackEngine.impact(.light)
    }

    private func addPrey(at pos: CGPoint, speedGene: Double, hue: Double) {
        let angle = Double.random(in: 0...(2 * .pi))
        let baseSpeed = 0.20 * speedGene
        boids.append(
            Boid(
                pos: pos,
                vel: CGVector(dx: cos(angle) * baseSpeed, dy: sin(angle) * baseSpeed),
                isPredator: false,
                energy: 1.0,
                speedGene: speedGene,
                hue: hue
            )
        )
    }

    private func addPredator(at pos: CGPoint, speedGene: Double) {
        let angle = Double.random(in: 0...(2 * .pi))
        let baseSpeed = 0.24 * speedGene
        boids.append(
            Boid(
                pos: pos,
                vel: CGVector(dx: cos(angle) * baseSpeed, dy: sin(angle) * baseSpeed),
                isPredator: true,
                energy: 1.4,
                speedGene: speedGene,
                hue: 0.02
            )
        )
    }

    func step(to date: Date) {
        guard !isPaused else { return }
        let dt = clock.step(to: date)
        guard dt > 0 else { return }

        rebuildSpatialHash()

        var newOffspring: [Boid] = []
        var eatenFoodIndices = Set<Int>()
        var eatenPreyIndices = Set<Int>()

        for i in boids.indices {
            if eatenPreyIndices.contains(i) { continue }
            var boid = boids[i]
            let neighbors = nearbyIndices(for: boid.pos)

            var coh = CGVector.zero
            var ali = CGVector.zero
            var sep = CGVector.zero
            var preyCountLocal = 0

            var nearestPredDist: CGFloat = 0.20
            var fleeVec = CGVector.zero

            var nearestPreyIdx: Int?
            var nearestPreyDist: CGFloat = 0.26

            for j in neighbors where j != i && !eatenPreyIndices.contains(j) {
                let other = boids[j]
                let dx = other.pos.x - boid.pos.x
                let dy = other.pos.y - boid.pos.y
                let dist = hypot(dx, dy)
                guard dist > 0.0001 else { continue }

                if !boid.isPredator {
                    if !other.isPredator && dist < 0.14 {
                        coh.dx += other.pos.x
                        coh.dy += other.pos.y
                        ali.dx += other.vel.dx
                        ali.dy += other.vel.dy
                        preyCountLocal += 1
                        if dist < 0.045 {
                            sep.dx -= dx / dist
                            sep.dy -= dy / dist
                        }
                    } else if other.isPredator && dist < nearestPredDist {
                        nearestPredDist = dist
                        fleeVec.dx -= dx / dist
                        fleeVec.dy -= dy / dist
                    }
                } else {
                    if !other.isPredator && dist < nearestPreyDist {
                        nearestPreyDist = dist
                        nearestPreyIdx = j
                    } else if other.isPredator && dist < 0.07 {
                        sep.dx -= dx / dist
                        sep.dy -= dy / dist
                    }
                }
            }

            var accel = CGVector.zero
            if !boid.isPredator {
                if preyCountLocal > 0 {
                    let cx = (coh.dx / CGFloat(preyCountLocal) - boid.pos.x) * CGFloat(cohesionWeight) * 1.8
                    let cy = (coh.dy / CGFloat(preyCountLocal) - boid.pos.y) * CGFloat(cohesionWeight) * 1.8
                    let ax = (ali.dx / CGFloat(preyCountLocal) - boid.vel.dx) * 1.4
                    let ay = (ali.dy / CGFloat(preyCountLocal) - boid.vel.dy) * 1.4
                    accel.dx += cx + ax + sep.dx * 0.9
                    accel.dy += cy + ay + sep.dy * 0.9
                }
                accel.dx += fleeVec.dx * 1.6
                accel.dy += fleeVec.dy * 1.6

                // Seek nearest food
                var bestFoodIdx: Int?
                var bestFoodDist: CGFloat = 0.25
                for fIdx in food.indices where !eatenFoodIndices.contains(fIdx) {
                    let d = Physics2D.distance(boid.pos, food[fIdx])
                    if d < bestFoodDist {
                        bestFoodDist = d
                        bestFoodIdx = fIdx
                    }
                }
                if let fIdx = bestFoodIdx {
                    let f = food[fIdx]
                    let d = max(0.001, bestFoodDist)
                    accel.dx += ((f.x - boid.pos.x) / d) * 0.65
                    accel.dy += ((f.y - boid.pos.y) / d) * 0.65
                    if bestFoodDist < 0.025 {
                        eatenFoodIndices.insert(fIdx)
                        boid.energy = min(2.2, boid.energy + 0.55)
                    }
                }
            } else {
                // Predator hunts nearest prey
                if let pIdx = nearestPreyIdx {
                    let target = boids[pIdx]
                    let d = max(0.001, nearestPreyDist)
                    accel.dx += ((target.pos.x - boid.pos.x) / d) * 0.95
                    accel.dy += ((target.pos.y - boid.pos.y) / d) * 0.95
                    if nearestPreyDist < 0.028 {
                        eatenPreyIndices.insert(pIdx)
                        boid.energy = min(2.6, boid.energy + 0.75)
                    }
                }
                accel.dx += sep.dx * 0.7
                accel.dy += sep.dy * 0.7
            }

            // Integrate velocity & clamp speed
            let fdt = CGFloat(dt)
            boid.vel.dx += accel.dx * fdt
            boid.vel.dy += accel.dy * fdt

            let maxSpeed = CGFloat((boid.isPredator ? 0.27 : 0.22) * boid.speedGene * speedMultiplier)
            let speed = hypot(boid.vel.dx, boid.vel.dy)
            if speed > maxSpeed && speed > 0.0001 {
                boid.vel.dx = (boid.vel.dx / speed) * maxSpeed
                boid.vel.dy = (boid.vel.dy / speed) * maxSpeed
            } else if speed < 0.06 {
                let scale = 0.08 / max(0.001, speed)
                boid.vel.dx *= scale
                boid.vel.dy *= scale
            }

            boid.pos.x += boid.vel.dx * fdt
            boid.pos.y += boid.vel.dy * fdt
            Physics2D.bounceInBounds(position: &boid.pos, velocity: &boid.vel, minX: 0.03, maxX: 0.97, minY: 0.03, maxY: 0.97)

            // Energy & evolution
            boid.energy -= dt * (boid.isPredator ? 0.11 : 0.045)
            if !boid.isPredator && boid.energy > 1.75 && boids.count + newOffspring.count < 95 {
                boid.energy -= 0.7
                let delta = Double.random(in: -mutationRate...mutationRate)
                let childGene = Physics2D.clamp(boid.speedGene + delta * 0.35, min: 0.65, max: 1.55)
                let childHue = (boid.hue + delta * 0.12 + 1.0).truncatingRemainder(dividingBy: 1.0)
                newOffspring.append(
                    Boid(
                        pos: boid.pos,
                        vel: CGVector(dx: -boid.vel.dy, dy: boid.vel.dx),
                        isPredator: false,
                        energy: 0.9,
                        speedGene: childGene,
                        hue: childHue
                    )
                )
            } else if boid.isPredator && boid.energy > 2.25 && boids.count + newOffspring.count < 95 {
                boid.energy -= 1.0
                let delta = Double.random(in: -mutationRate...mutationRate)
                let childGene = Physics2D.clamp(boid.speedGene + delta * 0.3, min: 0.7, max: 1.45)
                newOffspring.append(
                    Boid(
                        pos: boid.pos,
                        vel: CGVector(dx: -boid.vel.dx, dy: boid.vel.dy),
                        isPredator: true,
                        energy: 1.1,
                        speedGene: childGene,
                        hue: 0.02
                    )
                )
            }

            boids[i] = boid
        }

        // Remove eaten food & dead/eaten boids
        if !eatenFoodIndices.isEmpty {
            food = food.enumerated().compactMap { eatenFoodIndices.contains($0.offset) ? nil : $0.element }
        }
        var survivors: [Boid] = []
        survivors.reserveCapacity(boids.count + newOffspring.count)
        for (idx, b) in boids.enumerated() {
            if eatenPreyIndices.contains(idx) { continue }
            if b.energy <= 0 { continue }
            survivors.append(b)
        }
        survivors.append(contentsOf: newOffspring)
        boids = survivors

        // Natural pond food regrowth
        if food.count < 32 && Int.random(in: 0..<18) == 0 {
            food.append(CGPoint(x: CGFloat.random(in: 0.06...0.94), y: CGFloat.random(in: 0.06...0.94)))
        }

        sampleAccum += dt
        if sampleAccum >= 0.6 {
            sampleAccum -= 0.6
            syncCounts()
            recordSample()
        }
    }

    private func rebuildSpatialHash() {
        spatialGrid.removeAll(keepingCapacity: true)
        for (idx, b) in boids.enumerated() {
            let cx = max(0, min(hashCols - 1, Int(b.pos.x * CGFloat(hashCols))))
            let cy = max(0, min(hashRows - 1, Int(b.pos.y * CGFloat(hashRows))))
            let key = cy * hashCols + cx
            spatialGrid[key, default: []].append(idx)
        }
    }

    private func nearbyIndices(for pos: CGPoint) -> [Int] {
        let cx = max(0, min(hashCols - 1, Int(pos.x * CGFloat(hashCols))))
        let cy = max(0, min(hashRows - 1, Int(pos.y * CGFloat(hashRows))))
        var result: [Int] = []
        for dy in -1...1 {
            for dx in -1...1 {
                let nx = cx + dx
                let ny = cy + dy
                guard nx >= 0 && nx < hashCols && ny >= 0 && ny < hashRows else { continue }
                if let bucket = spatialGrid[ny * hashCols + nx] {
                    result.append(contentsOf: bucket)
                }
            }
        }
        return result
    }

    private func syncCounts() {
        var prey = 0
        var preds = 0
        for b in boids {
            if b.isPredator { preds += 1 } else { prey += 1 }
        }
        preyCount = prey
        predatorCount = preds
        foodCount = food.count
    }

    private func recordSample() {
        sampleTick += 1
        history.append(PopulationSample(tick: sampleTick, species: "Prey", count: preyCount))
        history.append(PopulationSample(tick: sampleTick, species: "Predators", count: predatorCount))
        history.append(PopulationSample(tick: sampleTick, species: "Food", count: foodCount))
        if history.count > 90 {
            history.removeFirst(history.count - 90)
        }
    }
}

struct BoidsTerrariumView: View {
    @State private var engine = BoidsTerrariumEngine()

    var body: some View {
        VStack(spacing: 10) {
            HStack(spacing: 8) {
                ScorePill(title: "PREY", value: "\(engine.preyCount)")
                ScorePill(title: "PRED", value: "\(engine.predatorCount)")
                ScorePill(title: "FOOD", value: "\(engine.foodCount)")
                Spacer()
                Button {
                    engine.isPaused.toggle()
                } label: {
                    Image(systemName: engine.isPaused ? "play.fill" : "pause.fill")
                        .frame(width: 38, height: 36)
                        .background(Color(.secondarySystemFill))
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                }
                Button {
                    engine.resetEcosystem()
                } label: {
                    Image(systemName: "arrow.clockwise")
                        .frame(width: 38, height: 36)
                        .background(Color(.secondarySystemFill))
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                }
            }
            .padding(.horizontal)

            Picker("Spawn", selection: $engine.spawnMode) {
                ForEach(BoidsTerrariumEngine.SpawnMode.allCases) { mode in
                    Text(mode.rawValue).tag(mode)
                }
            }
            .pickerStyle(.segmented)
            .padding(.horizontal)

            GeometryReader { geo in
                TimelineView(.animation(paused: engine.isPaused)) { timeline in
                    Canvas { context, size in
                        engine.step(to: timeline.date)

                        // Pond gradient
                        context.fill(
                            Path(CGRect(origin: .zero, size: size)),
                            with: .linearGradient(
                                Gradient(colors: [
                                    Color(red: 0.04, green: 0.16, blue: 0.22),
                                    Color(red: 0.03, green: 0.09, blue: 0.15)
                                ]),
                                startPoint: .zero,
                                endPoint: CGPoint(x: 0, y: size.height)
                            )
                        )

                        // Food pellets
                        for f in engine.food {
                            let fx = f.x * size.width
                            let fy = f.y * size.height
                            let rect = CGRect(x: fx - 3, y: fy - 3, width: 6, height: 6)
                            context.fill(Path(ellipseIn: rect), with: .color(.green))
                        }

                        // Boids & Predators
                        for b in engine.boids {
                            let bx = b.pos.x * size.width
                            let by = b.pos.y * size.height
                            let angle = atan2(b.vel.dy, b.vel.dx)
                            let r: CGFloat = b.isPredator ? 9 : 6

                            context.drawLayer { layer in
                                layer.translateBy(x: bx, y: by)
                                layer.rotate(by: .radians(angle))
                                var tri = Path()
                                tri.move(to: CGPoint(x: r * 1.3, y: 0))
                                tri.addLine(to: CGPoint(x: -r, y: -r * 0.72))
                                tri.addLine(to: CGPoint(x: -r * 0.5, y: 0))
                                tri.addLine(to: CGPoint(x: -r, y: r * 0.72))
                                tri.closeSubpath()

                                let color = b.isPredator
                                    ? Color.red
                                    : Color(hue: b.hue, saturation: 0.78, brightness: 0.92)
                                layer.fill(tri, with: .color(color))
                            }
                        }
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                .contentShape(Rectangle())
                .gesture(
                    SpatialTapGesture()
                        .onEnded { value in
                            let norm = CGPoint(
                                x: Physics2D.clamp(value.location.x / max(1, geo.size.width), min: 0.04, max: 0.96),
                                y: Physics2D.clamp(value.location.y / max(1, geo.size.height), min: 0.04, max: 0.96)
                            )
                            engine.spawn(at: norm)
                        }
                )
            }
            .padding(.horizontal)

            // Live Swift Charts population graph
            Chart(engine.history) { sample in
                LineMark(
                    x: .value("Tick", sample.tick),
                    y: .value("Count", sample.count)
                )
                .foregroundStyle(by: .value("Species", sample.species))
                .interpolationMethod(.catmullRom)
            }
            .chartForegroundStyleScale([
                "Prey": Color.cyan,
                "Predators": Color.red,
                "Food": Color.green
            ])
            .frame(height: 110)
            .padding(.horizontal)

            // Live simulation sliders
            VStack(spacing: 4) {
                sliderRow("Cohesion", value: $engine.cohesionWeight, range: 0.0...2.0)
                sliderRow("Speed", value: $engine.speedMultiplier, range: 0.5...2.0)
                sliderRow("Mutation", value: $engine.mutationRate, range: 0.0...0.6)
            }
            .padding(.horizontal)
        }
        .padding(.vertical, 8)
        .navigationTitle("Boids Terrarium")
        .navigationBarTitleDisplayMode(.inline)
        .onDisappear { engine.isPaused = true }
    }

    private func sliderRow(_ label: String, value: Binding<Double>, range: ClosedRange<Double>) -> some View {
        HStack {
            Text(label)
                .font(.caption.bold())
                .foregroundStyle(.secondary)
                .frame(width: 64, alignment: .leading)
            Slider(value: value, in: range)
        }
    }
}
