import Observation
import SwiftUI

@Observable
final class MetroFlowEngine {
    enum StationShape: Int, CaseIterable {
        case circle = 0
        case triangle = 1
        case square = 2
        case diamond = 3

        var color: Color {
            switch self {
            case .circle: .cyan
            case .triangle: .orange
            case .square: .purple
            case .diamond: .mint
            }
        }
    }

    struct Station: Identifiable {
        let id: Int
        let position: CGPoint
        let shape: StationShape
        var waitingPassengers: [StationShape] = []
        var overloadTimer: Double = 0
        let maxCapacity = 7
    }

    struct RailLine: Identifiable {
        let id: Int
        let name: String
        let color: Color
        var stationIDs: [Int] = []
        var isExpress: Bool = false
    }

    struct Train {
        let lineID: Int
        var segmentIndex: Int = 0
        var progress: CGFloat = 0 // 0...1 along cubic Bezier segment
        var forward: Bool = true
        var passengers: [StationShape] = []
        let capacity = 6
    }

    var selectedLineID = 0
    var ridersDelivered = 0
    var bestRiders = ScoreStore.integer(forKey: "best_metroFlowEngineer")
    var activeStationsCount = 0
    var isGameOver = false
    var isPaused = false
    var statusText = "Tap stations in order to extend the active rail line!"
    var expressToggle = false

    @ObservationIgnored private(set) var stations: [Station] = []
    @ObservationIgnored private(set) var lines: [RailLine] = []
    @ObservationIgnored private(set) var trains: [Train] = []
    @ObservationIgnored private let clock = FrameDeltaClock()
    @ObservationIgnored private var passengerSpawnAccum: TimeInterval = 0
    @ObservationIgnored private var stationSpawnAccum: TimeInterval = 0

    init() {
        resetCity()
    }

    func resetCity() {
        stations = [
            Station(id: 0, position: CGPoint(x: 0.24, y: 0.28), shape: .circle, waitingPassengers: [.triangle, .square]),
            Station(id: 1, position: CGPoint(x: 0.74, y: 0.25), shape: .triangle, waitingPassengers: [.circle]),
            Station(id: 2, position: CGPoint(x: 0.50, y: 0.55), shape: .square, waitingPassengers: [.diamond, .circle]),
            Station(id: 3, position: CGPoint(x: 0.28, y: 0.78), shape: .diamond, waitingPassengers: [.square])
        ]
        lines = [
            RailLine(id: 0, name: "Red", color: .red, stationIDs: [0, 1, 2], isExpress: false),
            RailLine(id: 1, name: "Blue", color: .blue, stationIDs: [2, 3], isExpress: false),
            RailLine(id: 2, name: "Amber", color: .orange, stationIDs: [], isExpress: false)
        ]
        trains = [
            Train(lineID: 0, segmentIndex: 0, progress: 0.1, forward: true),
            Train(lineID: 1, segmentIndex: 0, progress: 0.2, forward: true)
        ]
        selectedLineID = 0
        expressToggle = false
        ridersDelivered = 0
        activeStationsCount = stations.count
        isGameOver = false
        isPaused = false
        passengerSpawnAccum = 0
        stationSpawnAccum = 0
        clock.reset()
        statusText = "Tap stations to extend Red/Blue/Amber lines. Toggle Express for 1.6x speed!"
    }

    func selectLine(_ id: Int) {
        selectedLineID = id
        expressToggle = lines[id].isExpress
        FeedbackEngine.selection()
    }

    func toggleExpressForSelectedLine() {
        lines[selectedLineID].isExpress.toggle()
        expressToggle = lines[selectedLineID].isExpress
        FeedbackEngine.impact(.light)
    }

    func clearSelectedLine() {
        lines[selectedLineID].stationIDs.removeAll()
        trains.removeAll { $0.lineID == selectedLineID }
        FeedbackEngine.impact(.soft)
    }

    func handleTap(at normalizedPoint: CGPoint) {
        guard !isGameOver else { return }
        guard let tapped = stations.min(by: {
            Physics2D.distance($0.position, normalizedPoint) < Physics2D.distance($1.position, normalizedPoint)
        }), Physics2D.distance(tapped.position, normalizedPoint) < 0.09 else { return }

        var line = lines[selectedLineID]
        if line.stationIDs.last == tapped.id { return }
        if let existingIdx = line.stationIDs.firstIndex(of: tapped.id) {
            // Trim back to tapped station if already in line
            line.stationIDs = Array(line.stationIDs.prefix(existingIdx + 1))
        } else {
            line.stationIDs.append(tapped.id)
        }
        lines[selectedLineID] = line

        // Ensure a train runs on any line with >= 2 stations
        if line.stationIDs.count >= 2 && !trains.contains(where: { $0.lineID == selectedLineID }) {
            trains.append(Train(lineID: selectedLineID))
        } else if line.stationIDs.count < 2 {
            trains.removeAll { $0.lineID == selectedLineID }
        }
        FeedbackEngine.impact(.light)
    }

    func step(to date: Date) {
        guard !isPaused, !isGameOver else { return }
        let dt = clock.step(to: date)
        guard dt > 0 else { return }

        // Advance trains along Bezier segments
        for tIdx in trains.indices {
            let line = lines[trains[tIdx].lineID]
            guard line.stationIDs.count >= 2 else { continue }
            let segCount = line.stationIDs.count - 1
            if trains[tIdx].segmentIndex >= segCount {
                trains[tIdx].segmentIndex = max(0, segCount - 1)
                trains[tIdx].forward = false
            }

            let speed: CGFloat = line.isExpress ? 0.65 : 0.40
            let delta = speed * CGFloat(dt)
            if trains[tIdx].forward {
                trains[tIdx].progress += delta
                if trains[tIdx].progress >= 1.0 {
                    let arrivedStationID = line.stationIDs[trains[tIdx].segmentIndex + 1]
                    serviceStation(stationID: arrivedStationID, trainIndex: tIdx, line: line)
                    if trains[tIdx].segmentIndex + 1 < segCount {
                        trains[tIdx].segmentIndex += 1
                        trains[tIdx].progress -= 1.0
                    } else {
                        trains[tIdx].forward = false
                        trains[tIdx].progress = 1.0
                    }
                }
            } else {
                trains[tIdx].progress -= delta
                if trains[tIdx].progress <= 0.0 {
                    let arrivedStationID = line.stationIDs[trains[tIdx].segmentIndex]
                    serviceStation(stationID: arrivedStationID, trainIndex: tIdx, line: line)
                    if trains[tIdx].segmentIndex > 0 {
                        trains[tIdx].segmentIndex -= 1
                        trains[tIdx].progress += 1.0
                    } else {
                        trains[tIdx].forward = true
                        trains[tIdx].progress = 0.0
                    }
                }
            }
        }

        // Spawn passengers
        passengerSpawnAccum += dt
        let spawnPeriod = max(1.1, 2.5 - Double(ridersDelivered) * 0.012)
        if passengerSpawnAccum >= spawnPeriod {
            passengerSpawnAccum -= spawnPeriod
            if let sIdx = stations.indices.randomElement() {
                let targetShape = StationShape.allCases.filter { $0 != stations[sIdx].shape }.randomElement() ?? .circle
                stations[sIdx].waitingPassengers.append(targetShape)
            }
        }

        // Dynamically spawn new stations up to 9
        stationSpawnAccum += dt
        if stationSpawnAccum >= 12.0 && stations.count < 9 {
            stationSpawnAccum -= 12.0
            spawnNewStation()
        }

        // Check overcrowding
        for i in stations.indices {
            if stations[i].waitingPassengers.count > stations[i].maxCapacity {
                stations[i].overloadTimer += dt
                if stations[i].overloadTimer >= 5.0 {
                    isGameOver = true
                    bestRiders = ScoreStore.recordHighScore(ridersDelivered, forKey: "best_metroFlowEngineer")
                    statusText = "Station overcrowded! Delivered \(ridersDelivered) riders."
                    FeedbackEngine.notify(.error)
                    return
                }
            } else {
                stations[i].overloadTimer = max(0, stations[i].overloadTimer - dt * 1.5)
            }
        }
    }

    private func serviceStation(stationID: Int, trainIndex: Int, line: RailLine) {
        guard let sIdx = stations.firstIndex(where: { $0.id == stationID }) else { return }
        let stationShape = stations[sIdx].shape

        // 1. Disembark passengers whose destination matches this station's shape
        let before = trains[trainIndex].passengers.count
        trains[trainIndex].passengers.removeAll { $0 == stationShape }
        let deliveredHere = before - trains[trainIndex].passengers.count
        if deliveredHere > 0 {
            ridersDelivered += deliveredHere
            bestRiders = ScoreStore.recordHighScore(ridersDelivered, forKey: "best_metroFlowEngineer")
        }

        // 2. Also disembark transfer passengers if this station connects to another line closer to their destination
        let lineDestinations = Set(line.stationIDs.compactMap { id in stations.first(where: { $0.id == id })?.shape })
        var remainingOnTrain: [StationShape] = []
        for p in trains[trainIndex].passengers {
            if !lineDestinations.contains(p) && isTransferHub(stationID: stationID) && stations[sIdx].waitingPassengers.count < stations[sIdx].maxCapacity {
                stations[sIdx].waitingPassengers.append(p)
            } else {
                remainingOnTrain.append(p)
            }
        }
        trains[trainIndex].passengers = remainingOnTrain

        // 3. Board waiting passengers using graph BFS reachability
        var stillWaiting: [StationShape] = []
        for p in stations[sIdx].waitingPassengers {
            if trains[trainIndex].passengers.count < trains[trainIndex].capacity,
               let nextLineID = firstLineToward(destination: p, from: stationID),
               nextLineID == line.id {
                trains[trainIndex].passengers.append(p)
            } else {
                stillWaiting.append(p)
            }
        }
        stations[sIdx].waitingPassengers = stillWaiting
    }

    private func isTransferHub(stationID: Int) -> Bool {
        lines.filter { $0.stationIDs.contains(stationID) }.count > 1
    }

    /// Graph BFS over the multi-line rail network to pick which line boards a passenger at `startID`.
    private func firstLineToward(destination targetShape: StationShape, from startID: Int) -> Int? {
        var adjacency: [Int: [(neighbor: Int, lineID: Int)]] = [:]
        for line in lines where line.stationIDs.count >= 2 {
            for i in 0..<(line.stationIDs.count - 1) {
                let a = line.stationIDs[i]
                let b = line.stationIDs[i + 1]
                adjacency[a, default: []].append((b, line.id))
                adjacency[b, default: []].append((a, line.id))
            }
        }

        var queue: [(stationID: Int, firstLineID: Int?)] = [(startID, nil)]
        var visited = Set([startID])

        while !queue.isEmpty {
            let (curr, firstLine) = queue.removeFirst()
            if curr != startID, let st = stations.first(where: { $0.id == curr }), st.shape == targetShape {
                return firstLine
            }
            for edge in adjacency[curr] ?? [] where !visited.contains(edge.neighbor) {
                visited.insert(edge.neighbor)
                queue.append((edge.neighbor, firstLine ?? edge.lineID))
            }
        }
        return nil
    }

    private func spawnNewStation() {
        for _ in 0..<25 {
            let candidate = CGPoint(x: CGFloat.random(in: 0.14...0.86), y: CGFloat.random(in: 0.14...0.86))
            if stations.allSatisfy({ Physics2D.distance($0.position, candidate) > 0.18 }) {
                let shape = StationShape.allCases.randomElement() ?? .circle
                let newID = (stations.map(\.id).max() ?? 0) + 1
                stations.append(Station(id: newID, position: candidate, shape: shape, waitingPassengers: [.circle]))
                activeStationsCount = stations.count
                return
            }
        }
    }

    func bezierPoint(from a: CGPoint, to b: CGPoint, t: CGFloat) -> CGPoint {
        let midX = (a.x + b.x) * 0.5
        let c1 = CGPoint(x: midX, y: a.y)
        let c2 = CGPoint(x: midX, y: b.y)
        let u = 1 - t
        let tt = t * t
        let uu = u * u
        let uuu = uu * u
        let ttt = tt * t
        let x = uuu * a.x + 3 * uu * t * c1.x + 3 * u * tt * c2.x + ttt * b.x
        let y = uuu * a.y + 3 * uu * t * c1.y + 3 * u * tt * c2.y + ttt * b.y
        return CGPoint(x: x, y: y)
    }
}

struct MetroFlowEngineerView: View {
    @State private var engine = MetroFlowEngine()

    var body: some View {
        VStack(spacing: 12) {
            HStack {
                ScorePill(title: "RIDERS", value: "\(engine.ridersDelivered)")
                ScorePill(title: "STATIONS", value: "\(engine.activeStationsCount)")
                Spacer()
                ScorePill(title: "BEST", value: "\(engine.bestRiders)")
                Button {
                    engine.isPaused.toggle()
                } label: {
                    Image(systemName: engine.isPaused ? "play.fill" : "pause.fill")
                        .frame(width: 38, height: 36)
                        .background(Color(.secondarySystemFill))
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                }
            }
            .padding(.horizontal)

            Text(engine.statusText)
                .font(.caption.bold())
                .foregroundStyle(engine.isGameOver ? .red : .secondary)
                .multilineTextAlignment(.center)
                .padding(.horizontal)

            GeometryReader { geo in
                ZStack {
                    TimelineView(.animation(paused: engine.isPaused || engine.isGameOver)) { timeline in
                        Canvas { context, size in
                            engine.step(to: timeline.date)

                            context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Color(red: 0.95, green: 0.96, blue: 0.98)))

                            // Draw Cubic Bezier rail lines
                            for line in engine.lines where line.stationIDs.count >= 2 {
                                var railPath = Path()
                                for i in 0..<(line.stationIDs.count - 1) {
                                    guard let sA = engine.stations.first(where: { $0.id == line.stationIDs[i] }),
                                          let sB = engine.stations.first(where: { $0.id == line.stationIDs[i + 1] }) else { continue }
                                    let p1 = CGPoint(x: sA.position.x * size.width, y: sA.position.y * size.height)
                                    let p2 = CGPoint(x: sB.position.x * size.width, y: sB.position.y * size.height)
                                    let midX = (p1.x + p2.x) * 0.5
                                    railPath.move(to: p1)
                                    railPath.addCurve(
                                        to: p2,
                                        control1: CGPoint(x: midX, y: p1.y),
                                        control2: CGPoint(x: midX, y: p2.y)
                                    )
                                }
                                let style = line.isExpress
                                    ? StrokeStyle(lineWidth: 7, lineCap: .round, dash: [12, 6])
                                    : StrokeStyle(lineWidth: 6, lineCap: .round)
                                context.stroke(railPath, with: .color(line.color.opacity(0.85)), style: style)
                            }

                            // Draw stations & overload warning rings
                            for st in engine.stations {
                                let cx = st.position.x * size.width
                                let cy = st.position.y * size.height
                                if st.overloadTimer > 0 {
                                    let pct = min(1.0, st.overloadTimer / 5.0)
                                    let warnRect = CGRect(x: cx - 22, y: cy - 22, width: 44, height: 44)
                                    context.stroke(Path(ellipseIn: warnRect), with: .color(.red.opacity(pct)), lineWidth: 3.5)
                                }

                                let rect = CGRect(x: cx - 14, y: cy - 14, width: 28, height: 28)
                                switch st.shape {
                                case .circle:
                                    context.fill(Path(ellipseIn: rect), with: .color(.white))
                                    context.stroke(Path(ellipseIn: rect), with: .color(.black), lineWidth: 3)
                                case .square:
                                    context.fill(Path(rect), with: .color(.white))
                                    context.stroke(Path(rect), with: .color(.black), lineWidth: 3)
                                case .triangle:
                                    var tri = Path()
                                    tri.move(to: CGPoint(x: cx, y: cy - 15))
                                    tri.addLine(to: CGPoint(x: cx + 15, y: cy + 12))
                                    tri.addLine(to: CGPoint(x: cx - 15, y: cy + 12))
                                    tri.closeSubpath()
                                    context.fill(tri, with: .color(.white))
                                    context.stroke(tri, with: .color(.black), lineWidth: 3)
                                case .diamond:
                                    var dia = Path()
                                    dia.move(to: CGPoint(x: cx, y: cy - 16))
                                    dia.addLine(to: CGPoint(x: cx + 16, y: cy))
                                    dia.addLine(to: CGPoint(x: cx, y: cy + 16))
                                    dia.addLine(to: CGPoint(x: cx - 16, y: cy))
                                    dia.closeSubpath()
                                    context.fill(dia, with: .color(.white))
                                    context.stroke(dia, with: .color(.black), lineWidth: 3)
                                }

                                // Waiting passenger dots
                                for (idx, p) in st.waitingPassengers.prefix(8).enumerated() {
                                    let px = cx + 20 + CGFloat(idx % 4) * 8
                                    let py = cy - 8 + CGFloat(idx / 4) * 9
                                    context.fill(
                                        Path(ellipseIn: CGRect(x: px - 3, y: py - 3, width: 6, height: 6)),
                                        with: .color(p.color)
                                    )
                                }
                            }

                            // Draw trains moving smoothly along Bezier paths
                            for train in engine.trains {
                                let line = engine.lines[train.lineID]
                                guard train.segmentIndex + 1 < line.stationIDs.count,
                                      let sA = engine.stations.first(where: { $0.id == line.stationIDs[train.segmentIndex] }),
                                      let sB = engine.stations.first(where: { $0.id == line.stationIDs[train.segmentIndex + 1] }) else { continue }
                                let p1 = CGPoint(x: sA.position.x * size.width, y: sA.position.y * size.height)
                                let p2 = CGPoint(x: sB.position.x * size.width, y: sB.position.y * size.height)
                                let pos = engine.bezierPoint(from: p1, to: p2, t: train.progress)
                                let trainRect = CGRect(x: pos.x - 11, y: pos.y - 8, width: 22, height: 16)
                                context.fill(Path(roundedRect: trainRect, cornerRadius: 4), with: .color(line.color))
                                context.stroke(Path(roundedRect: trainRect, cornerRadius: 4), with: .color(.white), lineWidth: 2)
                                if !train.passengers.isEmpty {
                                    context.draw(
                                        Text("\(train.passengers.count)").font(.caption2.bold()).foregroundStyle(.white),
                                        at: pos
                                    )
                                }
                            }
                        }
                    }
                    .clipShape(RoundedRectangle(cornerRadius: 20, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: 20, style: .continuous)
                            .stroke(Color(.separator), lineWidth: 1)
                    )
                    .contentShape(Rectangle())
                    .gesture(
                        SpatialTapGesture()
                            .onEnded { value in
                                let norm = CGPoint(
                                    x: Physics2D.clamp(value.location.x / max(1, geo.size.width), min: 0.05, max: 0.95),
                                    y: Physics2D.clamp(value.location.y / max(1, geo.size.height), min: 0.05, max: 0.95)
                                )
                                engine.handleTap(at: norm)
                            }
                    )

                    if engine.isGameOver {
                        VStack(spacing: 10) {
                            Text("Gridlock!")
                                .font(.title.bold())
                            Text("Delivered \(engine.ridersDelivered) passengers")
                                .font(.headline)
                                .foregroundStyle(.secondary)
                            Button("New City") {
                                engine.resetCity()
                            }
                            .buttonStyle(.borderedProminent)
                        }
                        .padding(22)
                        .background(.ultraThinMaterial)
                        .clipShape(RoundedRectangle(cornerRadius: 18))
                    }
                }
            }
            .padding(.horizontal)

            // Line selector & controls
            HStack(spacing: 8) {
                ForEach(engine.lines) { line in
                    let selected = engine.selectedLineID == line.id
                    Button {
                        engine.selectLine(line.id)
                    } label: {
                        HStack(spacing: 5) {
                            Circle().fill(line.color).frame(width: 10, height: 10)
                            Text(line.name)
                                .font(.caption.bold())
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 8)
                        .background(selected ? line.color.opacity(0.22) : Color(.secondarySystemBackground))
                        .overlay(
                            Capsule().stroke(selected ? line.color : .clear, lineWidth: 2)
                        )
                        .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }

                Spacer()

                Button {
                    engine.toggleExpressForSelectedLine()
                } label: {
                    Label("Express", systemImage: "bolt.fill")
                        .font(.caption.bold())
                        .padding(.horizontal, 10)
                        .padding(.vertical, 8)
                        .background(engine.expressToggle ? Color.yellow.opacity(0.28) : Color(.secondarySystemBackground))
                        .clipShape(Capsule())
                }
                .buttonStyle(.plain)

                Button("Clear Line") {
                    engine.clearSelectedLine()
                }
                .font(.caption.bold())
                .buttonStyle(.bordered)
            }
            .padding(.horizontal)
        }
        .padding(.vertical, 10)
        .navigationTitle("Metro Flow Engineer")
        .navigationBarTitleDisplayMode(.inline)
        .onDisappear { engine.isPaused = true }
    }
}
