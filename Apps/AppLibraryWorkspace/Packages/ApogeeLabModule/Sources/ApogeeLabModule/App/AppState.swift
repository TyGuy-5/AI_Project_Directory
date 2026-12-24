import Foundation
import Observation
import SwiftData
import RocketCore

enum AppTab: String, CaseIterable, Identifiable {
    case build = "Build"
    case launch = "Flight"
    case report = "Analysis"
    case missions = "Missions"

    var id: String { rawValue }

    var systemImage: String {
        switch self {
        case .build: return "wrench.and.screwdriver"
        case .launch: return "flame.fill"
        case .report: return "chart.xyaxis.line"
        case .missions: return "flag.checkered"
        }
    }
}

@MainActor
@Observable
final class AppState {
    let catalog: PartCatalog
    let solarSystem: SolarSystem = .sfsStandard
    let missions: [Mission]

    var selectedTab: AppTab = .build
    var activeDesign: RocketDesign
    var environment: SimulationEnvironment = .earthOrbital
    var activeMission: Mission? = nil
    var isSandboxMode: Bool = true

    // SFS World, Modes, Difficulty & Cheats
    var worldName: String = "Solar World 1"
    var gameMode: GameMode = .sandbox
    var difficulty: DifficultyMode = .normal {
        didSet {
            // Keep default station altitude scaled with difficulty if user hasn't launched yet
            if worldVessels.count == 1 && worldVessels[0].name == "Apogee Orbital Station" {
                worldVessels = [WorldVessel.defaultApogeeStation(difficulty: difficulty)]
            }
        }
    }
    var cheats: CheatSettings = CheatSettings()
    var launchBodyId: CelestialBodyID = .earth
    var symmetryMirrorEnabled: Bool = false

    // Persistent Fleet, Targets, Quicksaves & Milestones
    var worldVessels: [WorldVessel] = [WorldVessel.defaultApogeeStation()]
    var targetVesselId: UUID? = nil
    var targetBodyId: CelestialBodyID? = nil
    var quicksaves: [QuicksaveSlot] = []
    var achievedMilestones: [AchievedMilestone] = []

    // Undo / Redo history
    private var undoStack: [RocketDesign] = []
    private var redoStack: [RocketDesign] = []

    // Current & Ghost flight reports
    var latestFlight: FlightRecord?
    var ghostFlight: FlightRecord?

    var canUndo: Bool { !undoStack.isEmpty }
    var canRedo: Bool { !redoStack.isEmpty }

    var launchBody: CelestialBodySpec {
        solarSystem.body(launchBodyId)
    }

    var currentStats: RocketStats {
        StatsCalculator.calculate(
            design: activeDesign,
            body: solarSystem.body(launchBodyId),
            catalog: catalog,
            difficulty: difficulty
        )
    }

    init() {
        self.catalog = ResourceLoader.loadPartCatalog()
        self.missions = ResourceLoader.loadMissions()
        self.activeDesign = .sfsTwoStageOrbital
        self.activeMission = nil
        self.isSandboxMode = true
        self.targetVesselId = worldVessels.first?.id
    }

    /// Enabling any cheat permanently converts a Challenge world into Sandbox (SFS rule).
    func updateCheats(_ mutate: (inout CheatSettings) -> Void) {
        mutate(&cheats)
        if gameMode == .challenge && cheats.anyActive {
            gameMode = .sandbox
        }
    }

    func setLaunchBody(_ id: CelestialBodyID) {
        launchBodyId = id
        switch id {
        case .moon: environment.body = .moon
        case .mars: environment.body = .mars
        default: environment.body = .earth
        }
    }

    func clearDebris() {
        worldVessels.removeAll(where: \.isDebris)
    }

    // MARK: - Build Mutations with Undo

    func mutateDesign(_ mutation: (inout RocketDesign) -> Void) {
        undoStack.append(activeDesign)
        if undoStack.count > 40 { undoStack.removeFirst() }
        redoStack.removeAll()
        mutation(&activeDesign)
        HapticsManager.partSnap()
    }

    func undo() {
        guard let previous = undoStack.popLast() else { return }
        redoStack.append(activeDesign)
        activeDesign = previous
        HapticsManager.partSnap()
    }

    func redo() {
        guard let next = redoStack.popLast() else { return }
        undoStack.append(activeDesign)
        activeDesign = next
        HapticsManager.partSnap()
    }

    func addPart(_ part: PartDefinition, at index: Int? = nil, gridX: Int = 0, symmetry: Int = 4) {
        mutateDesign { design in
            let usesSymmetry = part.finSpan > 0 || part.id == "rcs_block"
            let nextY = (design.parts.map(\.gridY).max() ?? -3) + 3
            let placed = PlacedPart(
                partId: part.id,
                symmetry: usesSymmetry ? symmetry : 1,
                gridX: gridX,
                gridY: nextY
            )
            if gridX != 0 {
                design.parts.append(placed)
                if symmetryMirrorEnabled {
                    design.parts.append(PlacedPart(
                        partId: part.id,
                        symmetry: 1,
                        gridX: -gridX,
                        gridY: nextY
                    ))
                }
                return
            }

            if let index, index >= 0 && index <= design.parts.count {
                design.parts.insert(placed, at: index)
            } else {
                switch part.category {
                case .nose:
                    design.parts.insert(placed, at: 0)
                case .command where part.isCommand:
                    design.parts.insert(placed, at: 0)
                case .chute:
                    let topIsNoseOrPod = design.parts.first.flatMap {
                        let def = catalog.part(id: $0.partId)
                        return def?.category == .nose || def?.isCommand == true
                    } ?? false
                    let pos = topIsNoseOrPod ? 1 : 0
                    design.parts.insert(placed, at: min(pos, design.parts.count))
                case .engine:
                    design.parts.append(placed)
                default:
                    let hasBottomEngine = design.parts.last.flatMap { catalog.part(id: $0.partId)?.category == .engine } ?? false
                    let insertPos = max(0, design.parts.count - (hasBottomEngine ? 1 : 0))
                    design.parts.insert(placed, at: insertPos)
                }
            }
        }
    }

    func removePart(id: UUID) {
        mutateDesign { design in
            design.parts.removeAll { $0.id == id }
        }
    }

    func moveParts(from source: IndexSet, to destination: Int) {
        mutateDesign { design in
            design.parts.move(fromOffsets: source, toOffset: destination)
        }
    }

    func setSymmetry(for placedId: UUID, symmetry: Int) {
        mutateDesign { design in
            guard let idx = design.parts.firstIndex(where: { $0.id == placedId }) else { return }
            design.parts[idx].symmetry = max(2, min(4, symmetry))
        }
    }

    func duplicatePart(id: UUID) {
        mutateDesign { design in
            guard let idx = design.parts.firstIndex(where: { $0.id == id }) else { return }
            var copy = design.parts[idx]
            copy.id = UUID()
            if copy.gridX != 0 {
                copy.gridX = copy.gridX > 0 ? -copy.gridX : abs(copy.gridX)
            } else {
                copy.gridY += 2
            }
            design.parts.insert(copy, at: min(idx + 1, design.parts.count))
            syncCenterlineGridY(in: &design)
        }
    }

    func rotatePart(id: UUID) {
        mutateDesign { design in
            guard let idx = design.parts.firstIndex(where: { $0.id == id }) else { return }
            design.parts[idx].rotationDeg = (design.parts[idx].rotationDeg + 90) % 360
        }
    }

    func setPartStage(id: UUID, stage: Int?) {
        mutateDesign { design in
            guard let idx = design.parts.firstIndex(where: { $0.id == id }) else { return }
            design.parts[idx].stageGroup = stage
        }
    }

    func clearExplicitStages() {
        mutateDesign { design in
            for idx in design.parts.indices {
                design.parts[idx].stageGroup = nil
            }
        }
    }

    func nudgePartGridX(id: UUID, delta: Int) {
        mutateDesign { design in
            guard let idx = design.parts.firstIndex(where: { $0.id == id }) else { return }
            design.parts[idx].gridX = max(-8, min(8, design.parts[idx].gridX + delta))
            syncCenterlineGridY(in: &design)
        }
    }

    func repositionPart(id: UUID, centerlineInsertIndex: Int?, gridX: Int, gridY: Int) {
        mutateDesign { design in
            guard let currentIdx = design.parts.firstIndex(where: { $0.id == id }) else { return }
            var part = design.parts.remove(at: currentIdx)
            let clampedX = max(-8, min(8, gridX))
            part.gridX = clampedX
            part.gridY = max(0, gridY)
            if clampedX == 0, let target = centerlineInsertIndex {
                let adj = target > currentIdx ? target - 1 : target
                let insertAt = max(0, min(design.parts.count, adj))
                design.parts.insert(part, at: insertAt)
            } else {
                let insertAt = max(0, min(design.parts.count, currentIdx))
                design.parts.insert(part, at: insertAt)
            }
            syncCenterlineGridY(in: &design)
        }
    }

    func clearDesign() {
        mutateDesign { design in
            design.parts.removeAll()
        }
    }

    private func syncCenterlineGridY(in design: inout RocketDesign) {
        var cursorY = 0
        for idx in design.parts.indices where design.parts[idx].gridX == 0 {
            design.parts[idx].gridY = cursorY
            if let def = catalog.part(id: design.parts[idx].partId) {
                cursorY += max(1, Int((def.height * 2.0).rounded()))
            } else {
                cursorY += 2
            }
        }
    }

    func setPartOffset(for placedId: UUID, x: Double, y: Double, z: Double, recordUndo: Bool = true) {
        let update: (inout RocketDesign) -> Void = { design in
            guard let idx = design.parts.firstIndex(where: { $0.id == placedId }) else { return }
            design.parts[idx].offsetX = min(max(x, -4.0), 4.0)
            design.parts[idx].offsetY = min(max(y, -4.0), 4.0)
            design.parts[idx].offsetZ = min(max(z, -4.0), 4.0)
        }
        if recordUndo {
            mutateDesign(update)
        } else {
            update(&activeDesign)
        }
    }

    func resetPartOffset(for placedId: UUID) {
        setPartOffset(for: placedId, x: 0, y: 0, z: 0, recordUndo: true)
    }

    func resetAllPartOffsets() {
        mutateDesign { design in
            for idx in design.parts.indices {
                design.parts[idx].offsetX = 0
                design.parts[idx].offsetY = 0
                design.parts[idx].offsetZ = 0
            }
        }
    }

    func applySuggestedFix(_ fix: SuggestedFix) {
        mutateDesign { design in
            design = DiagnosticEngine.applyFix(fix.action, to: design, catalog: catalog)
        }
        selectedTab = .build
    }

    func selectMission(_ mission: Mission?) {
        activeMission = mission
        isSandboxMode = (mission == nil)
        if let mission {
            setLaunchBody(mission.bodyId)
            environment = mission.environment
            if mission.requireDocking {
                targetVesselId = worldVessels.first(where: { $0.hasDockingPort })?.id
                targetBodyId = nil
            } else if mission.requireMoonLanding {
                targetBodyId = .moon
                targetVesselId = nil
            }
        }
    }

    // MARK: - Persistence Helpers

    func seedInitialDesignsIfNeeded(context: ModelContext) {
        let descriptor = FetchDescriptor<SavedDesignRecord>()
        let existingCount = (try? context.fetchCount(descriptor)) ?? 0
        guard existingCount == 0 else { return }

        for preset in [
            RocketDesign.sfsTwoStageOrbital,
            .sfsMoonLander,
            .orbitalFalcon,
            .lunarLander,
            .twoStageExplorer,
            .starterHopper,
            .unstableDemo
        ] {
            context.insert(SavedDesignRecord(design: preset))
        }
        try? context.save()
    }

    func saveActiveDesign(context: ModelContext, asNewCopy: Bool = false) {
        var toSave = activeDesign
        if asNewCopy {
            toSave.id = UUID()
            toSave.name = "\(activeDesign.name) Copy"
            activeDesign = toSave
        }

        let targetId = toSave.id
        let descriptor = FetchDescriptor<SavedDesignRecord>(predicate: #Predicate { $0.id == targetId })
        if let existing = try? context.fetch(descriptor).first {
            existing.update(with: toSave)
        } else {
            context.insert(SavedDesignRecord(design: toSave))
        }
        try? context.save()
        HapticsManager.success()
    }

    func recordCompletedFlight(_ record: FlightRecord, context: ModelContext) {
        if let previous = latestFlight {
            ghostFlight = previous
        }
        latestFlight = record

        for m in record.milestonesEarned where !achievedMilestones.contains(where: { $0.id == m.id }) {
            achievedMilestones.append(m)
        }

        context.insert(FlightHistoryRecord(record: record))

        if let eval = record.missionEvaluation, eval.passed {
            let missionId = eval.missionId
            let descriptor = FetchDescriptor<MissionProgressRecord>(predicate: #Predicate { $0.missionId == missionId })
            if let existing = try? context.fetch(descriptor).first {
                existing.bestAltitude = max(existing.bestAltitude, record.maxAltitude)
            } else {
                context.insert(MissionProgressRecord(missionId: missionId, bestAltitude: record.maxAltitude))
            }
            HapticsManager.success()
        }
        try? context.save()
        selectedTab = .report
    }
}
