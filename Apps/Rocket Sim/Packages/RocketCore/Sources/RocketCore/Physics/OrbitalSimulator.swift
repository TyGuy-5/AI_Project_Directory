import Foundation

public struct FlightControls: Sendable {
    public var engineOn: Bool = true
    public var throttle: Double = 1.0          // 0.0 ... 1.0
    public var rotateInput: Double = 0.0       // -1 (left/CCW) ... +1 (right/CW)
    public var rcsOn: Bool = false
    public var rcsTranslateX: Double = 0.0     // -1 ... +1 (rocket local right)
    public var rcsTranslateY: Double = 0.0     // -1 ... +1 (rocket local forward)
    public var roverDrive: Double = 0.0        // -1 ... +1 along surface

    public init() {}
}

/// Upgraded 2D SFS-grade Orbital Simulator preserving Apogee Lab's Barrowman aero,
/// dual-stage chutes, seeded failures, static fire tests, and diagnostic reporting.
public final class OrbitalSimulator {
    public static let fixedDeltaTime: Double = 1.0 / 120.0

    public let design: RocketDesign
    public let catalog: PartCatalog
    public let solarSystem: SolarSystem
    public let difficulty: DifficultyMode
    public let seed: UInt64
    public let mission: Mission?
    public var cheats: CheatSettings
    public var windSpeed: Double
    public var airDensityMultiplier: Double
    public var randomFailuresEnabled: Bool

    public private(set) var bodyId: CelestialBodyID
    public var currentBody: CelestialBodySpec { solarSystem.body(bodyId) }
    public let initialStats: RocketStats

    // Planet-centered state (meters, m/s). Launchpad starts at North Pole (0, +R).
    public private(set) var px: Double = 0
    public private(set) var py: Double = 0
    public private(set) var vx: Double = 0
    public private(set) var vy: Double = 0
    /// Attitude angle in radians relative to world +Y (0 = straight up at pad, +pi/2 = horizontal right/CW).
    public private(set) var angle: Double = 0
    public private(set) var angularVelocity: Double = 0

    // Flight controls & subsystem states
    public var controls = FlightControls()
    public private(set) var time: Double = 0
    public private(set) var activeStageIndex: Int = 0
    public private(set) var stageFuelRemaining: [Double] = []
    public private(set) var chuteState: ChuteState = .stowed
    private var drogueDeployed: Bool = false
    private var mainDeployed: Bool = false
    public private(set) var legsDeployed: Bool = false
    public private(set) var fairingsJettisoned: Bool = false
    public private(set) var solarDeployed: Bool = false
    public private(set) var heatTempC: Double = 22.0
    public private(set) var burnMarkIntensity: Double = 0.0
    public private(set) var maxTempC: Double = 22.0
    public private(set) var maxAltitude: Double = 0
    public private(set) var maxSpeed: Double = 0
    public private(set) var maxAccelG: Double = 0
    public private(set) var landingSpeed: Double = 0
    public private(set) var hasLiftedOff: Bool = false
    public private(set) var hasPassedApogee: Bool = false
    public private(set) var isFinished: Bool = false
    public private(set) var outcome: FlightOutcome = .inProgress
    public private(set) var engineCutoffRequested: Bool = false
    public private(set) var isSolidBoosterLit: Bool = false
    public private(set) var dockedTargetName: String? = nil

    // Live UI telemetry mirrors
    public private(set) var currentGimbalAngle: Double = 0
    public private(set) var currentDynamicPressure: Double = 0
    public private(set) var currentMach: Double = 0
    public private(set) var rcsFiringDirection: Int = 0
    public private(set) var sasMode: SASMode = .off
    private var sasHoldAngle: Double = 0
    public private(set) var currentOrbit: OrbitSolution
    public private(set) var telemetry: [TelemetryFrame] = []
    public private(set) var events: [FlightEvent] = []
    public private(set) var milestonesEarned: [AchievedMilestone] = []
    public var worldVessels: [WorldVessel]
    public var targetVesselId: UUID? = nil
    public var targetBodyId: CelestialBodyID? = nil

    // Deterministic failure state
    private var flameoutTime: Double?
    private var isFlamedOut: Bool = false
    private var prevRadialVelocity: Double = 0
    private var lastTelemetrySampleTime: Double = -1.0
    private var stepCounter: Int = 0
    private var orbitAchievedAnnounced: Bool = false

    public init(
        design: RocketDesign,
        bodyId: CelestialBodyID = .earth,
        difficulty: DifficultyMode = .normal,
        windSpeed: Double = 0.0,
        airDensityMultiplier: Double = 1.0,
        randomFailuresEnabled: Bool = false,
        cheats: CheatSettings = CheatSettings(),
        seed: UInt64 = 42,
        catalog: PartCatalog = .default,
        solarSystem: SolarSystem = .sfsStandard,
        worldVessels: [WorldVessel] = [],
        mission: Mission? = nil
    ) {
        self.design = design
        self.bodyId = bodyId
        self.difficulty = difficulty
        self.windSpeed = windSpeed
        self.airDensityMultiplier = airDensityMultiplier
        self.randomFailuresEnabled = randomFailuresEnabled
        self.cheats = cheats
        self.seed = seed
        self.catalog = catalog
        self.solarSystem = solarSystem
        self.worldVessels = worldVessels
        self.mission = mission

        let spec = solarSystem.body(bodyId)
        self.initialStats = StatsCalculator.calculate(design: design, body: spec, catalog: catalog, difficulty: difficulty)
        self.stageFuelRemaining = initialStats.stages.map(\.fuelMass)
        self.legsDeployed = design.parts.contains(where: { $0.preDeployed && catalog.part(id: $0.partId)?.isLandingLeg == true })
        self.solarDeployed = design.parts.contains(where: { $0.preDeployed && catalog.part(id: $0.partId)?.id == "solar_panel" })

        let r0 = spec.radius(for: difficulty) + spec.terrainHeight(atAngle: .pi / 2.0)
        self.px = 0
        self.py = r0
        self.currentOrbit = OrbitMechanics.solve(px: 0, py: r0, vx: 0, vy: 0, body: spec, difficulty: difficulty)

        if randomFailuresEnabled {
            var rng = SeededRNG(seed: seed)
            if rng.nextUnitDouble() < 0.35 {
                flameoutTime = 2.0 + rng.nextUnitDouble() * 8.0
            }
        }
    }

    // MARK: Computed Telemetry Helpers
    public var surfaceRadius: Double {
        let theta = atan2(py, px)
        return currentBody.radius(for: difficulty) + currentBody.terrainHeight(atAngle: theta)
    }

    public var altitude: Double { max(0, hypot(px, py) - surfaceRadius) }
    public var speed: Double { hypot(vx, vy) }

    public var downrangeX: Double {
        let theta = atan2(py, px)
        let dTheta = OrbitMechanics.normalizeAngle(.pi / 2.0 - theta)
        return dTheta * currentBody.radius(for: difficulty)
    }

    public var localUp: (x: Double, y: Double) {
        let r = max(1.0, hypot(px, py))
        return (px / r, py / r)
    }

    public var localVerticalSpeed: Double {
        let up = localUp
        return vx * up.x + vy * up.y
    }

    public var localHorizontalSpeed: Double {
        let up = localUp
        let vRad = vx * up.x + vy * up.y
        return hypot(vx - vRad * up.x, vy - vRad * up.y)
    }

    public var pitchFromVerticalDeg: Double {
        let up = localUp
        let localUpWorldAngle = atan2(up.x, up.y) // 0 at north pole
        return OrbitMechanics.normalizeAngle(angle - localUpWorldAngle) * 180.0 / .pi
    }

    public var recommendedGravityTurnDeg: Double {
        guard currentBody.baseAtmosphereHeight > 0 else { return altitude < 500 ? 0 : 75 }
        let h = altitude
        if h < 500 { return 0 }
        if h < 3_000 { return 20.0 * (h - 500) / 2_500.0 }
        if h < 12_000 { return 20.0 + 25.0 * (h - 3_000) / 9_000.0 }
        if h < 25_000 { return 45.0 + 30.0 * (h - 12_000) / 13_000.0 }
        return 90.0
    }

    public var activePartIndices: [Int] {
        guard !initialStats.stages.isEmpty else { return Array(design.parts.indices) }
        return initialStats.stages[activeStageIndex...].flatMap(\.partIndices).sorted()
    }

    public var activeStageFuelRemaining: Double {
        activeStageIndex < stageFuelRemaining.count ? stageFuelRemaining[activeStageIndex] : 0
    }

    public var currentMass: Double {
        var m = 0.0
        for s in activeStageIndex..<initialStats.stages.count {
            m += initialStats.stages[s].dryMass + stageFuelRemaining[s]
        }
        return max(1.0, m)
    }

    public var canStage: Bool { activeStageIndex + 1 < initialStats.stages.count }
    public var isMainChuteActive: Bool { mainDeployed }
    public var canDeployChute: Bool {
        if chuteState == .torn { return false }
        let hasDrogue = activePartIndices.contains { catalog.part(id: design.parts[$0].partId)?.id == "chute_drogue" }
        let hasMain = activePartIndices.contains {
            let p = catalog.part(id: design.parts[$0].partId)
            return (p?.chuteDragArea ?? 0) > 0 && p?.id != "chute_drogue"
        }
        if hasDrogue && !drogueDeployed && !mainDeployed { return true }
        if hasMain && !mainDeployed { return true }
        return false
    }
    public var hasRCS: Bool {
        activePartIndices.contains { catalog.part(id: design.parts[$0].partId)?.isRCS == true }
    }
    public var hasFairing: Bool {
        !fairingsJettisoned && activePartIndices.contains { catalog.part(id: design.parts[$0].partId)?.isFairing == true }
    }
    public var hasLandingLegs: Bool {
        activePartIndices.contains { catalog.part(id: design.parts[$0].partId)?.isLandingLeg == true }
    }
    public var hasSolarPanels: Bool {
        activePartIndices.contains { catalog.part(id: design.parts[$0].partId)?.id == "solar_panel" }
    }
    public var hasHeatShield: Bool {
        activePartIndices.contains { catalog.part(id: design.parts[$0].partId)?.isHeatShield == true }
    }
    public var hasRoverWheels: Bool {
        activePartIndices.contains { catalog.part(id: design.parts[$0].partId)?.isRoverWheel == true }
    }
    public var canDriveRover: Bool {
        hasRoverWheels && altitude < 3.0 && speed < 30.0
    }
    public var activeStageFuelFraction: Double {
        guard activeStageIndex < initialStats.stages.count else { return 0 }
        let cap = initialStats.stages[activeStageIndex].fuelMass
        return cap > 0 ? max(0, min(1, activeStageFuelRemaining / cap)) : 0
    }

    public var isInAtmosphere: Bool {
        altitude < currentBody.atmosphereHeight(for: difficulty) && currentBody.baseAirDensity > 0
    }

    public var isEngineBurning: Bool {
        guard !isFlamedOut, !engineCutoffRequested else { return false }
        let stage = activeStageIndex < initialStats.stages.count ? initialStats.stages[activeStageIndex] : nil
        guard let stage, stage.thrust > 0 else { return false }
        let hasFuel = cheats.infiniteFuel || activeStageFuelRemaining > 0.01
        return hasFuel && (isSolidBoosterLit || (controls.engineOn && controls.throttle > 0.01))
    }

    public var canRailWarp: Bool {
        !isInAtmosphere && !isEngineBurning && !(controls.rcsOn && (controls.rcsTranslateX != 0 || controls.rcsTranslateY != 0))
    }

    public var reentryHeatRatio: Double {
        let limit = hasHeatShield ? 4500.0 : 1250.0
        return max(0.0, min(1.0, (heatTempC - 120.0) / max(100.0, limit - 120.0)))
    }

    // MARK: Player Interactions
    public func manualEngineCutoff() {
        guard !isSolidBoosterLit else { return }
        engineCutoffRequested = true
        controls.engineOn = false
        controls.throttle = 0
        events.append(FlightEvent(time: time, altitude: altitude, kind: .manualEngineCutoff, message: "Main Engine Cutoff (MECO)"))
    }

    public func toggleEngine(_ on: Bool) {
        if on { engineCutoffRequested = false }
        controls.engineOn = on
    }

    @discardableResult
    public func triggerStageSeparation() -> Bool {
        guard canStage else { return false }
        activeStageIndex += 1
        engineCutoffRequested = false
        isSolidBoosterLit = false
        events.append(FlightEvent(time: time, altitude: altitude, kind: .stageSeparated, message: "Stage \(activeStageIndex) separated → Stage \(activeStageIndex + 1) active"))
        return true
    }

    @discardableResult
    public func deployParachute() -> Bool {
        guard canDeployChute else { return false }
        let chutes = activePartIndices.compactMap { catalog.part(id: design.parts[$0].partId) }.filter { $0.chuteDragArea > 0 }
        let deployingDrogue = chutes.contains(where: { $0.id == "chute_drogue" }) && !drogueDeployed && !mainDeployed
        let targetLimit: Double
        if deployingDrogue {
            targetLimit = chutes.first(where: { $0.id == "chute_drogue" })?.chuteMaxDeploySpeed ?? 240.0
        } else {
            targetLimit = chutes.filter { $0.id != "chute_drogue" }.map(\.chuteMaxDeploySpeed).min() ?? 110.0
        }

        if speed > targetLimit && currentBody.airDensity(atAltitude: altitude, difficulty: difficulty, multiplier: airDensityMultiplier) > 0.01 {
            chuteState = .torn
            events.append(FlightEvent(time: time, altitude: altitude, kind: .chuteTorn, message: String(format: "Parachute ripped at %.0f m/s (limit %.0f m/s)", speed, targetLimit), isAnomaly: true))
            return false
        }
        if deployingDrogue {
            drogueDeployed = true
        } else {
            mainDeployed = true
        }
        chuteState = .deployed
        events.append(FlightEvent(time: time, altitude: altitude, kind: .chuteDeployed, message: String(format: "%@ deployed at %.0f m", deployingDrogue ? "Drogue chute" : "Main parachute", altitude)))
        return true
    }

    public func jettisonFairings() {
        guard hasFairing else { return }
        fairingsJettisoned = true
        events.append(FlightEvent(time: time, altitude: altitude, kind: .fairingJettisoned, message: "Payload fairings jettisoned"))
    }

    public func toggleLandingLegs() {
        legsDeployed.toggle()
        events.append(FlightEvent(time: time, altitude: altitude, kind: .legsDeployed, message: legsDeployed ? "Landing legs deployed" : "Landing legs retracted"))
    }

    public func toggleSolarPanels() {
        solarDeployed.toggle()
        events.append(FlightEvent(time: time, altitude: altitude, kind: .solarToggled, message: solarDeployed ? "Solar arrays deployed" : "Solar arrays retracted"))
    }

    public func setSASMode(_ mode: SASMode) {
        sasMode = mode
        if mode == .hold {
            sasHoldAngle = angle
        }
    }

    public func completeFlightInOrbit() {
        guard !isFinished else { return }
        if currentOrbit.isStableOrbit || dockedTargetName != nil {
            outcome = .landedSafely
            isFinished = true
            earnMilestone(.lowOrbit)
            events.append(FlightEvent(time: time, altitude: altitude, kind: .orbitAchieved, message: "Orbital mission concluded cleanly!"))
        }
    }

    public func transferFuel(fromStage: Int, toStage: Int, amountKg: Double) {
        guard fromStage != toStage,
              fromStage >= activeStageIndex, toStage >= activeStageIndex,
              fromStage < stageFuelRemaining.count, toStage < stageFuelRemaining.count else { return }
        let capacity = initialStats.stages[toStage].fuelMass - stageFuelRemaining[toStage]
        let moved = min(amountKg, min(stageFuelRemaining[fromStage], capacity))
        guard moved > 0 else { return }
        stageFuelRemaining[fromStage] -= moved
        stageFuelRemaining[toStage] += moved
    }

    public func createQuicksave(label: String = "Quicksave") -> QuicksaveSlot {
        QuicksaveSlot(
            label: label, worldTime: time, bodyId: bodyId,
            px: px, py: py, vx: vx, vy: vy, angle: angle, angularVelocity: angularVelocity,
            activeStageIndex: activeStageIndex, stageFuelRemaining: stageFuelRemaining,
            throttle: controls.throttle, engineOn: controls.engineOn, rcsOn: controls.rcsOn
        )
    }

    public func restoreQuicksave(_ slot: QuicksaveSlot) {
        time = slot.worldTime; bodyId = slot.bodyId
        px = slot.px; py = slot.py; vx = slot.vx; vy = slot.vy
        angle = slot.angle; angularVelocity = slot.angularVelocity
        activeStageIndex = slot.activeStageIndex
        stageFuelRemaining = slot.stageFuelRemaining
        controls.throttle = slot.throttle; controls.engineOn = slot.engineOn; controls.rcsOn = slot.rcsOn
        isFinished = false; outcome = .inProgress
        currentOrbit = OrbitMechanics.solve(px: px, py: py, vx: vx, vy: vy, body: currentBody, difficulty: difficulty)
    }

    // MARK: Rail Timewarp (Space Only)
    public func railWarp(seconds: Double) {
        guard canRailWarp, seconds > 0 else { return }
        if let next = OrbitMechanics.propagateKepler(px: px, py: py, vx: vx, vy: vy, dt: seconds, body: currentBody, difficulty: difficulty) {
            px = next.px; py = next.py; vx = next.vx; vy = next.vy
            time += seconds
            advanceWorldVessels(dt: seconds)
            currentOrbit = OrbitMechanics.solve(px: px, py: py, vx: vx, vy: vy, body: currentBody, difficulty: difficulty)
            checkSOITransition()
            recordTelemetry(accelG: 0, qKPa: 0, burning: false, thrustN: 0)
        }
    }

    /// Computes active Hohmann transfer plan to selected target vessel or satellite body (when around same parent).
    public func activeTransferPlan() -> TransferPlan? {
        if let targetId = targetVesselId, let target = worldVessels.first(where: { $0.id == targetId && $0.bodyId == bodyId }) {
            return OrbitMechanics.computeHohmannTransfer(
                chaserPos: (px, py),
                targetPos: (target.px, target.py),
                targetName: target.name,
                mu: currentBody.mu(for: difficulty)
            )
        }
        if let tb = targetBodyId, solarSystem.body(tb).parentId == bodyId {
            let mState = solarSystem.bodyState(id: tb, at: time, difficulty: difficulty)
            return OrbitMechanics.computeHohmannTransfer(
                chaserPos: (px, py),
                targetPos: (mState.x, mState.y),
                targetName: solarSystem.body(tb).name,
                mu: currentBody.mu(for: difficulty)
            )
        }
        return nil
    }

    // MARK: Fixed 1/120 s Physics Step
    public func step() {
        guard !isFinished else { return }
        let dt = Self.fixedDeltaTime
        stepCounter += 1

        let spec = currentBody
        let mu = spec.mu(for: difficulty)
        let r = max(1.0, hypot(px, py))
        let upX = px / r
        let upY = py / r
        let rightX = upY     // Tangent CW (+downrange)
        let rightY = -upX
        let alt = max(0, r - surfaceRadius)

        if let fTime = flameoutTime, !isFlamedOut, time >= fTime, hasLiftedOff {
            isFlamedOut = true
            events.append(FlightEvent(time: time, altitude: alt, kind: .flameout, message: "Engine flameout (seeded failure)", isAnomaly: true))
        }

        let mass = currentMass
        let stage = activeStageIndex < initialStats.stages.count ? initialStats.stages[activeStageIndex] : nil

        // 1. Thrust & Gimbal
        var thrustMag = 0.0
        var gimbalRad = 0.0
        var offAxisTorque = 0.0
        if let stage, !isFlamedOut, !engineCutoffRequested, stage.thrust > 0 {
            let hasSRB = stage.partIndices.contains { catalog.part(id: design.parts[$0].partId)?.isSolidBooster == true }
            if hasSRB && controls.engineOn && controls.throttle > 0.01 { isSolidBoosterLit = true }

            let activeThrottle = isSolidBoosterLit ? 1.0 : (controls.engineOn ? controls.throttle : 0.0)
            let hasFuel = cheats.infiniteFuel || stageFuelRemaining[activeStageIndex] > 0.001
            if activeThrottle > 0.001 && hasFuel {
                thrustMag = stage.thrust * activeThrottle
                if !cheats.infiniteFuel && stage.effectiveIsp > 0 {
                    let burnKg = (thrustMag / (stage.effectiveIsp * 9.8)) * dt
                    stageFuelRemaining[activeStageIndex] = max(0, stageFuelRemaining[activeStageIndex] - burnKg)
                }
                let maxGimbal = stage.partIndices.compactMap { catalog.part(id: design.parts[$0].partId)?.gimbalDegrees }.max() ?? 0
                gimbalRad = controls.rotateInput * (maxGimbal * .pi / 180.0)
                // Off-axis engine torque (3D builder offsetX or unbalanced gridX engines)
                for idx in stage.partIndices {
                    let placed = design.parts[idx]
                    if let def = catalog.part(id: placed.partId), def.thrust > 0, !def.isRCS, placed.engineEnabled {
                        let latX = placed.offsetX + Double(placed.gridX) * 0.5
                        if abs(latX) > 0.05 {
                            offAxisTorque += (def.thrust * activeThrottle) * latX
                        }
                    }
                }
            }
        }
        currentGimbalAngle = gimbalRad

        let noseX = sin(angle)
        let noseY = cos(angle)
        let thrustAngle = angle + gimbalRad
        var fx = thrustMag * sin(thrustAngle)
        var fy = thrustMag * cos(thrustAngle)

        // 2. RCS Translation (4-way docking pad)
        rcsFiringDirection = 0
        if controls.rcsOn && hasRCS {
            let rcsThrust = 1.5 * 9800.0
            let localRightX = cos(angle)
            let localRightY = -sin(angle)
            if abs(controls.rcsTranslateX) > 0.05 || abs(controls.rcsTranslateY) > 0.05 {
                fx += (controls.rcsTranslateY * noseX + controls.rcsTranslateX * localRightX) * rcsThrust
                fy += (controls.rcsTranslateY * noseY + controls.rcsTranslateX * localRightY) * rcsThrust
                if !cheats.infiniteFuel && activeStageIndex < stageFuelRemaining.count {
                    stageFuelRemaining[activeStageIndex] = max(0, stageFuelRemaining[activeStageIndex] - 12.5 * dt)
                }
            }
            if abs(controls.rotateInput) > 0.05 {
                rcsFiringDirection = controls.rotateInput > 0 ? 1 : -1
            }
        }

        // 3. Newtonian Radial Gravity
        if !cheats.noGravity {
            let gravMag = mu * mass / (r * r)
            fx -= gravMag * upX
            fy -= gravMag * upY
        }

        // 4. Aerodynamic Drag, Weathercocking & Reentry Thermodynamics
        let rho = cheats.noAtmosphericDrag ? 0.0 : spec.airDensity(atAltitude: alt, difficulty: difficulty, multiplier: airDensityMultiplier)
        let vRelX = vx - windSpeed * rightX
        let vRelY = vy - windSpeed * rightY
        let vRel = hypot(vRelX, vRelY)
        let q = 0.5 * rho * vRel * vRel
        currentDynamicPressure = q
        currentMach = spec.baseAirDensity > 0 ? vRel / 340.0 : 0

        if rho > 0 && vRel > 0.05 {
            let hasNoseOrFairing = activePartIndices.contains {
                let p = catalog.part(id: design.parts[$0].partId)
                return p?.category == .nose || p?.isCommand == true || (p?.isFairing == true && !fairingsJettisoned)
            }
            let bodyCd = hasNoseOrFairing ? 0.28 : 0.85
            let refArea = .pi * pow(initialStats.referenceDiameter * 0.5, 2.0)
            var dragArea = bodyCd * refArea

            if chuteState == .deployed {
                if mainDeployed {
                    let mainArea = activePartIndices.compactMap { idx -> Double? in
                        let p = catalog.part(id: design.parts[idx].partId)
                        return (p?.id != "chute_drogue" && (p?.chuteDragArea ?? 0) > 0) ? p?.chuteDragArea : nil
                    }.max() ?? 90.0
                    dragArea += mainArea
                } else if drogueDeployed {
                    dragArea += 22.0
                }
            }

            let dragMag = q * dragArea
            fx -= dragMag * (vRelX / vRel)
            fy -= dragMag * (vRelY / vRel)

            // Reentry Plasma Heating (triggers at supersonic orbital entry speeds > 480 m/s)
            if vRel > 480.0 {
                let flowDotNose = (vRelX * noseX + vRelY * noseY) / vRel
                let shieldFactor = (hasHeatShield && flowDotNose < -0.5) ? 0.22 : 1.0
                let heatInput = pow((vRel - 420.0) / 180.0, 2.2) * (rho / 0.25) * 28.0 * shieldFactor
                heatTempC += heatInput * dt
                maxTempC = max(maxTempC, heatTempC)
                if !cheats.noBurnMarks && heatTempC > 400 {
                    burnMarkIntensity = min(1.0, burnMarkIntensity + 0.08 * dt)
                }
                let thermalLimit = (hasHeatShield && flowDotNose < -0.5) ? 4500.0 : 1250.0
                if !cheats.noHeatDamage && heatTempC > thermalLimit {
                    events.append(FlightEvent(time: time, altitude: alt, kind: .overheated, message: String(format: "Structural overheat (%.0f °C) during reentry!", heatTempC), isAnomaly: true))
                    outcome = .overheated
                    landingSpeed = vRel
                    isFinished = true
                    return
                }
            } else {
                heatTempC = max(22.0, heatTempC - (heatTempC - 22.0) * 0.35 * dt)
            }
        } else {
            heatTempC = max(22.0, heatTempC - (heatTempC - 22.0) * 0.12 * dt)
        }

        // 5. Attitude Dynamics (boosted manual authority + gimbal + Barrowman stability)
        let inertia = max(50.0, mass * pow(initialStats.totalHeight, 2.0) / 12.0)
        var torque = offAxisTorque

        let cmdTorque = max(900.0, activePartIndices.compactMap { catalog.part(id: design.parts[$0].partId)?.torqueNMOrControl }.reduce(0, +))
        let rcsBoost = (controls.rcsOn && hasRCS) ? 18_000.0 : 0.0
        var effectiveRotate = controls.rotateInput
        if abs(controls.rotateInput) < 0.05 && sasMode != .off {
            let desiredAngle: Double? = {
                switch sasMode {
                case .off: return nil
                case .hold: return sasHoldAngle
                case .prograde: return speed > 2.0 ? atan2(vx, vy) : nil
                case .retrograde: return speed > 2.0 ? atan2(-vx, -vy) : nil
                }
            }()
            if let desiredAngle {
                let err = OrbitMechanics.normalizeAngle(desiredAngle - angle)
                effectiveRotate = max(-1.0, min(1.0, err * 2.8 - angularVelocity * 1.6))
                if controls.rcsOn && hasRCS && abs(err) > 0.05 {
                    rcsFiringDirection = effectiveRotate > 0 ? 1 : -1
                }
            }
        } else if abs(controls.rotateInput) >= 0.05 && sasMode == .hold {
            sasHoldAngle = angle
        }
        torque += effectiveRotate * (cmdTorque * 1.15 + rcsBoost)

        let gimbalLever = min(6.0, max(1.2, initialStats.totalHeight * 0.75))
        torque += thrustMag * sin(gimbalRad) * gimbalLever

        if rho > 0 && vRel > 2.0 {
            let flowAngle = atan2(vRelX, vRelY)
            let aoa = OrbitMechanics.normalizeAngle(angle - flowAngle)
            let leverArm = initialStats.stabilityMarginCalibers * initialStats.referenceDiameter
            let aeroStiffness = q * (.pi * pow(initialStats.referenceDiameter * 0.5, 2.0)) * 3.8 * leverArm
            torque -= aeroStiffness * sin(aoa)
            torque -= angularVelocity * (q * 1.4 + 45.0)
        } else if abs(controls.rotateInput) < 0.05 {
            torque -= angularVelocity * max(400.0, cmdTorque * 0.5)
        }

        if chuteState == .deployed {
            let upAngle = atan2(upX, upY)
            let tilt = OrbitMechanics.normalizeAngle(angle - upAngle)
            torque -= tilt * mass * 12.0
            torque -= angularVelocity * mass * 4.0
        }

        // On-pad restraint check
        let netRadialForce = fx * upX + fy * upY
        if !hasLiftedOff {
            if netRadialForce > 10.0 {
                hasLiftedOff = true
                outcome = .inProgress
                events.append(FlightEvent(time: time, altitude: 0, kind: .liftoff, message: "Liftoff from \(spec.name)!"))
            } else {
                time += dt
                if (stage?.thrust ?? 0) <= 0 || (!cheats.infiniteFuel && activeStageFuelRemaining <= 0.01) || time > 4.0 {
                    outcome = .failedToLiftOff
                    isFinished = true
                    events.append(FlightEvent(time: time, altitude: 0, kind: .touchdown, message: "Insufficient TWR to leave the launch pad", isAnomaly: true))
                }
                recordTelemetry(accelG: 1.0, qKPa: 0, burning: thrustMag > 0, thrustN: thrustMag)
                return
            }
        }

        // Integrate linear & angular motion
        let ax = fx / mass
        let ay = fy / mass
        vx += ax * dt
        vy += ay * dt
        px += vx * dt
        py += vy * dt

        angularVelocity += (torque / inertia) * dt
        angle = OrbitMechanics.normalizeAngle(angle + angularVelocity * dt)
        time += dt

        advanceWorldVessels(dt: dt)

        let newAlt = altitude
        let newSpeed = speed
        let vRad = vx * upX + vy * upY
        let accelG = hypot(ax, ay) / 9.8
        maxAltitude = max(maxAltitude, newAlt)
        maxSpeed = max(maxSpeed, newSpeed)
        maxAccelG = max(maxAccelG, accelG)

        if hasLiftedOff && !hasPassedApogee && prevRadialVelocity > 0 && vRad <= 0 && newAlt > 20 {
            hasPassedApogee = true
            events.append(FlightEvent(time: time, altitude: newAlt, kind: .apogee, message: String(format: "Apogee reached: %.1f km", newAlt / 1000.0)))
        }
        prevRadialVelocity = vRad

        if isInAtmosphere && hasLiftedOff && chuteState != .deployed && !events.contains(where: { $0.kind == .tumbleDetected }) {
            let flowAngle = atan2(vRelX, vRelY)
            let aoa = abs(OrbitMechanics.normalizeAngle(angle - flowAngle))
            if aoa > 1.15 && newSpeed > 25 && initialStats.stabilityMarginCalibers < 0.25 {
                events.append(FlightEvent(time: time, altitude: newAlt, kind: .tumbleDetected, message: String(format: "Aerodynamic tumble (AoA %.0f°)", aoa * 180 / .pi), isAnomaly: true))
            }
        }

        if stepCounter % 6 == 0 {
            currentOrbit = OrbitMechanics.solve(px: px, py: py, vx: vx, vy: vy, body: spec, difficulty: difficulty)
            checkMilestones(alt: newAlt)
            checkDocking()
            checkSOITransition()
        }

        // Surface Collision / Touchdown / Rover Driving
        let newR = hypot(px, py)
        if newR <= surfaceRadius && time > 0.5 {
            let impactSpeed = abs(vRad)
            let totalTouchSpeed = newSpeed
            let maxSafe = maxLandingTolerance()
            let corr = surfaceRadius / max(1.0, newR)
            px *= corr; py *= corr

            let hasWheels = activePartIndices.contains { catalog.part(id: design.parts[$0].partId)?.isRoverWheel == true }
            if hasWheels && impactSpeed < maxSafe && abs(controls.roverDrive) > 0.05 {
                let driveSpeed = controls.roverDrive * 18.0
                vx = rightX * driveSpeed
                vy = rightY * driveSpeed
            } else {
                landingSpeed = totalTouchSpeed
                vx = 0; vy = 0
                if cheats.noCollisionDamage || totalTouchSpeed <= maxSafe {
                    outcome = .landedSafely
                    earnMilestone(.landedSafely)
                    if bodyId == .earth && maxAltitude > 30_000 { earnMilestone(.returnedToEarth) }
                    events.append(FlightEvent(time: time, altitude: 0, kind: .touchdown, message: String(format: "Safe touchdown at %.1f m/s", totalTouchSpeed)))
                } else {
                    outcome = .crashed
                    events.append(FlightEvent(time: time, altitude: 0, kind: .crash, message: String(format: "Hard impact at %.1f m/s (limit %.1f m/s)", totalTouchSpeed, maxSafe), isAnomaly: true))
                }
                isFinished = true
            }
        }

        recordTelemetry(accelG: accelG, qKPa: q / 1000.0, burning: thrustMag > 0, thrustN: thrustMag)
    }

    // MARK: Fast-Forward Helpers
    public func skipToApogee(maxSimulatedSeconds: Double = 600) {
        let startT = time
        while !isFinished && !hasPassedApogee && (time - startT) < maxSimulatedSeconds {
            step()
        }
    }

    public func skipToLanding(maxSimulatedSeconds: Double = 2400) {
        let startT = time
        while !isFinished && (time - startT) < maxSimulatedSeconds {
            step()
        }
    }

    public static func runStaticFire(design: RocketDesign, catalog: PartCatalog = .default) -> [StaticFireSample] {
        let stats = StatsCalculator.calculate(design: design, body: SolarSystem.sfsStandard.body(.earth), catalog: catalog)
        guard let stage1 = stats.stages.first, stage1.thrust > 0, stage1.fuelMass > 0 else { return [] }
        let burn = min(10.0, max(1.0, stage1.burnTime))
        return stride(from: 0.0, through: burn, by: 0.2).map { t in
            let ramp = min(1.0, t / 0.45)
            let tail = t > burn - 0.35 ? max(0.0, (burn - t) / 0.35) : 1.0
            let ripple = 1.0 + 0.015 * sin(t * 17.0)
            let thrust = stage1.thrust * ramp * tail * ripple
            let fuelLeft = max(0, stage1.fuelMass * (1.0 - t / max(0.1, stage1.burnTime)))
            return StaticFireSample(time: t, thrust: thrust, fuelRemaining: fuelLeft)
        }
    }

    public func buildFlightRecord() -> FlightRecord {
        let reachedOrbit = currentOrbit.isStableOrbit || orbitAchievedAnnounced || milestonesEarned.contains(where: { $0.kind == .lowOrbit || $0.kind == .highOrbit })
        let compatBody: CelestialBody = (bodyId == .moon) ? .moon : (bodyId == .mars ? .mars : .earth)
        let compatEnv = SimulationEnvironment(
            body: compatBody,
            windSpeed: windSpeed,
            airDensityMultiplier: airDensityMultiplier,
            randomFailuresEnabled: randomFailuresEnabled,
            orbitalMode: true
        )
        let diag = DiagnosticEngine.diagnose(
            design: design,
            stats: initialStats,
            environment: compatEnv,
            outcome: outcome,
            maxAltitude: maxAltitude,
            landingSpeed: landingSpeed,
            events: events,
            catalog: catalog,
            bodyNameOverride: currentBody.name,
            maxTempC: maxTempC,
            reachedOrbit: reachedOrbit,
            dockedTargetName: dockedTargetName
        )
        let draft = FlightRecord(
            designSnapshot: design,
            environment: compatEnv,
            seed: seed,
            missionId: mission?.id,
            outcome: outcome,
            duration: time,
            maxAltitude: maxAltitude,
            maxSpeed: maxSpeed,
            maxAccelerationG: maxAccelG,
            landingSpeed: landingSpeed,
            downrangeDistance: abs(downrangeX),
            telemetry: telemetry,
            events: events,
            diagnosis: diag,
            missionEvaluation: nil,
            bodyId: bodyId,
            maxTempC: maxTempC,
            dockedWithTarget: dockedTargetName != nil,
            milestonesEarned: milestonesEarned
        )
        let eval = mission?.evaluate(record: draft, stats: initialStats)
        return FlightRecord(
            id: draft.id,
            timestamp: draft.timestamp,
            designSnapshot: draft.designSnapshot,
            environment: draft.environment,
            seed: draft.seed,
            missionId: draft.missionId,
            outcome: draft.outcome,
            duration: draft.duration,
            maxAltitude: draft.maxAltitude,
            maxSpeed: draft.maxSpeed,
            maxAccelerationG: draft.maxAccelerationG,
            landingSpeed: draft.landingSpeed,
            downrangeDistance: draft.downrangeDistance,
            telemetry: draft.telemetry,
            events: draft.events,
            diagnosis: draft.diagnosis,
            missionEvaluation: eval,
            bodyId: draft.bodyId,
            maxTempC: draft.maxTempC,
            dockedWithTarget: draft.dockedWithTarget,
            milestonesEarned: draft.milestonesEarned
        )
    }

    // MARK: Internal Helpers
    private func maxLandingTolerance() -> Double {
        if activePartIndices.contains(where: { catalog.part(id: design.parts[$0].partId)?.isRoverWheel == true }) { return 60.0 }
        if legsDeployed && hasLandingLegs { return 12.5 }
        return 12.0
    }

    private func advanceWorldVessels(dt: Double) {
        for i in worldVessels.indices where worldVessels[i].bodyId == bodyId {
            let v = worldVessels[i]
            if let next = OrbitMechanics.propagateKepler(px: v.px, py: v.py, vx: v.vx, vy: v.vy, dt: dt, body: currentBody, difficulty: difficulty) {
                worldVessels[i].px = next.px; worldVessels[i].py = next.py
                worldVessels[i].vx = next.vx; worldVessels[i].vy = next.vy
            }
        }
    }

    private func checkDocking() {
        guard dockedTargetName == nil else { return }
        let hasPort = activePartIndices.contains { catalog.part(id: design.parts[$0].partId)?.isDockingPort == true }
        guard hasPort else { return }
        for vessel in worldVessels where vessel.bodyId == bodyId && vessel.hasDockingPort {
            let dist = hypot(px - vessel.px, py - vessel.py)
            let relV = hypot(vx - vessel.vx, vy - vessel.vy)
            if dist < 25.0 && relV < 2.5 {
                vx = vessel.vx; vy = vessel.vy
                dockedTargetName = vessel.name
                earnMilestone(.dockedInOrbit)
                events.append(FlightEvent(time: time, altitude: altitude, kind: .docked, message: "Docked with \(vessel.name)!"))
                break
            }
        }
    }

    private func checkSOITransition() {
        let spec = currentBody
        for moon in solarSystem.satellites(of: bodyId) {
            let mState = solarSystem.bodyState(id: moon.id, at: time, difficulty: difficulty)
            let dist = hypot(px - mState.x, py - mState.y)
            if dist < moon.soiRadius * difficulty.radiusScale {
                px -= mState.x; py -= mState.y
                vx -= mState.vx; vy -= mState.vy
                bodyId = moon.id
                if moon.id == .moon { earnMilestone(.moonEncounter) }
                events.append(FlightEvent(time: time, altitude: altitude, kind: .soiTransition, message: "Entered \(moon.name) Sphere of Influence"))
                return
            }
        }
        if let parentId = spec.parentId, hypot(px, py) > spec.soiRadius * difficulty.radiusScale {
            let myState = solarSystem.bodyState(id: bodyId, at: time, difficulty: difficulty)
            px += myState.x; py += myState.y
            vx += myState.vx; vy += myState.vy
            bodyId = parentId
            events.append(FlightEvent(time: time, altitude: altitude, kind: .soiTransition, message: "Escaped into \(solarSystem.body(parentId).name) SOI"))
        }
    }

    private func checkMilestones(alt: Double) {
        if currentBody.baseAtmosphereHeight > 0 {
            if alt > 5_000 { earnMilestone(.reachedLowerAtmosphere) }
            if alt > 15_000 { earnMilestone(.reachedUpperAtmosphere) }
            if alt > currentBody.atmosphereHeight(for: difficulty) { earnMilestone(.enteredSpace) }
        }
        if currentOrbit.isStableOrbit {
            earnMilestone(.lowOrbit)
            if currentOrbit.periapsisAltitude > 120_000 { earnMilestone(.highOrbit) }
            if !orbitAchievedAnnounced {
                orbitAchievedAnnounced = true
                events.append(FlightEvent(time: time, altitude: alt, kind: .orbitAchieved, message: String(format: "Stable %@ orbit! Ap %.1f km / Pe %.1f km", currentBody.name, currentOrbit.apoapsisAltitude / 1000, currentOrbit.periapsisAltitude / 1000)))
            }
        }
        if maxTempC > 750 && alt < 5_000 && speed < 150 {
            earnMilestone(.survivedReentry)
        }
    }

    private func earnMilestone(_ kind: MilestoneKind) {
        if !milestonesEarned.contains(where: { $0.bodyId == bodyId && $0.kind == kind }) {
            milestonesEarned.append(AchievedMilestone(bodyId: bodyId, kind: kind, achievedAt: Date()))
        }
    }

    private func recordTelemetry(accelG: Double, qKPa: Double, burning: Bool, thrustN: Double) {
        guard time - lastTelemetrySampleTime >= 0.25 || isFinished else { return }
        lastTelemetrySampleTime = time
        telemetry.append(TelemetryFrame(
            time: time,
            x: downrangeX,
            y: altitude,
            vx: vx,
            vy: vy,
            speed: speed,
            accelerationG: accelG,
            angle: pitchFromVerticalDeg * .pi / 180.0,
            angularVelocity: angularVelocity,
            thrust: thrustN,
            mass: currentMass,
            fuelRemaining: stageFuelRemaining.reduce(0, +),
            activeStageIndex: activeStageIndex,
            dynamicPressure: qKPa * 1000.0,
            chuteState: chuteState,
            engineBurning: burning,
            stabilityMarginCalibers: initialStats.stabilityMarginCalibers,
            steeringInput: controls.rotateInput,
            heatTemperature: heatTempC + 273.15,
            inOrbit: currentOrbit.isStableOrbit,
            apoapsisKm: currentOrbit.isEscape ? 9999 : currentOrbit.apoapsisAltitude / 1000.0,
            periapsisKm: currentOrbit.periapsisAltitude / 1000.0
        ))
    }
}

private extension PartDefinition {
    var torqueNMOrControl: Double {
        controlTorque
    }
}
