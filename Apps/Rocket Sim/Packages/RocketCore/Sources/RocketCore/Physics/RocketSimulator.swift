import Foundation

public final class RocketSimulator {
    public static let fixedDeltaTime: Double = 1.0 / 120.0
    public static let safeLandingSpeed: Double = 12.0

    public let design: RocketDesign
    public let environment: SimulationEnvironment
    public let seed: UInt64
    public let catalog: PartCatalog
    public let mission: Mission?
    public let initialStats: RocketStats

    // Mutable simulation state
    public private(set) var time: Double = 0
    public private(set) var x: Double = 0
    public private(set) var y: Double = 0
    public private(set) var vx: Double = 0
    public private(set) var vy: Double = 0
    public private(set) var angle: Double = 0            // radians from vertical (+ clockwise/right)
    public private(set) var angularVelocity: Double = 0
    public private(set) var chuteState: ChuteState = .stowed
    public private(set) var outcome: FlightOutcome = .inProgress
    public private(set) var engineCutoffRequested: Bool = false
    public private(set) var throttle: Double = 1.0
    public private(set) var activeStageIndex: Int = 0
    public private(set) var events: [FlightEvent] = []
    public private(set) var telemetry: [TelemetryFrame] = []

    public private(set) var maxAltitude: Double = 0
    public private(set) var maxSpeed: Double = 0
    public private(set) var maxAccelerationG: Double = 0
    public private(set) var landingSpeed: Double = 0
    public private(set) var currentMach: Double = 0
    public private(set) var currentDynamicPressure: Double = 0
    public private(set) var hasLiftedOff: Bool = false
    public private(set) var hasPassedApogee: Bool = false
    public private(set) var hasTumbled: Bool = false

    // Active stage fuel and part tracking
    private var stageGroups: [[Int]] = []
    private var fuelRemainingByPartIndex: [Int: Double] = [:]
    private var deployedChutePartIds: Set<String> = []
    private var activeChutePartId: String?
    private var activeChuteDragArea: Double = 0
    private var activeChuteMaxSpeed: Double = 0
    private var stageIgnitionTime: Double = 0
    private var lastFrameSampleTime: Double = -1.0
    private var maxQSeen: Double = 0
    private var maxQLogged: Bool = false
    private var padWaitTime: Double = 0

    // Seeded random failure schedule
    private var rng: SeededRNG
    private var scheduledFlameoutTime: Double?
    private var scheduledChuteJam: Bool = false
    private var scheduledDecouplerJam: Bool = false
    private var flameoutOccurred: Bool = false

    public init(
        design: RocketDesign,
        environment: SimulationEnvironment,
        seed: UInt64 = 42,
        catalog: PartCatalog = .default,
        mission: Mission? = nil
    ) {
        self.design = design
        self.environment = environment
        self.seed = seed
        self.catalog = catalog
        self.mission = mission
        self.rng = SeededRNG(seed: seed)
        self.initialStats = StatsCalculator.calculate(design: design, environment: environment, catalog: catalog)
        self.stageGroups = StatsCalculator.stageGroups(for: design, catalog: catalog)

        for (idx, placed) in design.parts.enumerated() {
            if let def = catalog.part(id: placed.partId), def.fuelMass > 0 {
                fuelRemainingByPartIndex[idx] = def.fuelMass
            }
        }

        // Tiny deterministic pad-release imperfection (0.004 rad) so unstable rockets visibly diverge
        let jitter = (rng.nextUnitDouble() - 0.5) * 0.008
        self.angle = jitter == 0 ? 0.003 : jitter

        scheduleSeededFailures()
        recordEvent(.ignition, message: "Main engine ignition sequence started.")
        captureTelemetryFrame(thrust: 0, accelerationG: 1.0, dynamicPressure: 0, aero: currentAero())
    }

    public var isFinished: Bool {
        outcome != .inProgress
    }

    public var remainingStageCount: Int {
        max(0, stageGroups.count - activeStageIndex)
    }

    public var canStage: Bool {
        !isFinished && activeStageIndex + 1 < stageGroups.count
    }

    public var canDeployChute: Bool {
        !isFinished && chuteState != .jammed && !remainingChutes().isEmpty
    }

    public var nextChuteLabel: String {
        guard let next = selectBestChute(from: remainingChutes()) else { return "Chute" }
        return next.id == "chute_drogue" ? "Drogue" : "Main Chute"
    }

    public var activePartIndices: [Int] {
        guard activeStageIndex < stageGroups.count else { return [] }
        return stageGroups[activeStageIndex...].flatMap { $0 }.sorted()
    }

    public var currentMass: Double {
        currentAero().wetMass
    }

    public var activeStageFuelRemaining: Double {
        guard activeStageIndex < stageGroups.count else { return 0 }
        return stageGroups[activeStageIndex].reduce(0.0) { $0 + (fuelRemainingByPartIndex[$1] ?? 0) }
    }

    public var isMainChuteActive: Bool {
        activeChuteDragArea >= 60.0
    }

    /// Ballistic predicted apogee (meters) from current altitude & vertical velocity.
    public var predictedApogee: Double {
        guard vy > 0 else { return max(y, maxAltitude) }
        let g = environment.body.gravity
        return y + (vy * vy) / (2.0 * g)
    }

    // MARK: - Flight Controls

    public func setThrottle(_ value: Double) {
        throttle = min(1.0, max(0.0, value))
    }

    public func manualEngineCutoff() {
        guard !isFinished, !engineCutoffRequested else { return }
        engineCutoffRequested = true
        recordEvent(.manualEngineCutoff, message: "Manual engine cutoff (MECO) commanded.")
    }

    @discardableResult
    public func triggerStageSeparation() -> Bool {
        guard canStage else { return false }

        if scheduledDecouplerJam {
            scheduledDecouplerJam = false
            recordEvent(.decouplerJam, message: "Stage decoupler jammed! Retrying mechanism...", isAnomaly: true)
            return false
        }

        let droppedStageNum = activeStageIndex + 1
        activeStageIndex += 1
        stageIgnitionTime = time
        engineCutoffRequested = false
        flameoutOccurred = false

        recordEvent(.stageSeparated, message: "Stage \(droppedStageNum) separated. Stage \(activeStageIndex + 1) active.")
        return true
    }

    @discardableResult
    public func deployParachute() -> Bool {
        guard canDeployChute else { return false }

        if scheduledChuteJam {
            chuteState = .jammed
            recordEvent(.chuteJam, message: "Parachute deployment line jammed!", isAnomaly: true)
            return false
        }

        let chutes = remainingChutes()
        guard let chosen = selectBestChute(from: chutes) else { return false }
        deployedChutePartIds.insert(chosen.id)

        let rho = environment.airDensity(atAltitude: y)
        let relVx = vx - windSpeed(atAltitude: y)
        let relSpeed = hypot(relVx, vy)
        let q = 0.5 * rho * relSpeed * relSpeed

        if relSpeed > chosen.chuteMaxDeploySpeed && q > 80.0 {
            if activeChuteDragArea <= 0 {
                chuteState = .torn
            }
            recordEvent(
                .chuteTorn,
                message: String(format: "%@ tore at %.0f m/s (limit %.0f m/s)!", chosen.name, relSpeed, chosen.chuteMaxDeploySpeed),
                isAnomaly: true
            )
            return false
        } else {
            activeChutePartId = chosen.id
            activeChuteDragArea = max(activeChuteDragArea, chosen.chuteDragArea)
            // Keep the lowest tear-speed limit among all open canopies so a later drogue never masks a main chute's limit.
            if activeChuteMaxSpeed > 0 {
                activeChuteMaxSpeed = min(activeChuteMaxSpeed, chosen.chuteMaxDeploySpeed)
            } else {
                activeChuteMaxSpeed = chosen.chuteMaxDeploySpeed
            }
            chuteState = .deployed
            let note = rho < 0.005 ? " (vacuum — no drag!)" : ""
            recordEvent(.chuteDeployed, message: "\(chosen.name) deployed cleanly\(note).")
            return true
        }
    }

    // MARK: - Stepping & Fast-Forward Skips

    public func step() {
        guard !isFinished else { return }
        let dt = Self.fixedDeltaTime
        time += dt

        let aero = currentAero()
        let mass = max(1.0, aero.wetMass)

        // Check seeded flameout
        if let flameTime = scheduledFlameoutTime, !flameoutOccurred, time >= flameTime {
            flameoutOccurred = true
            recordEvent(.flameout, message: "Unexpected engine flameout!", isAnomaly: true)
        }

        let rho = environment.airDensity(atAltitude: y)
        // Normalize ambient pressure against Earth sea-level (1.225 kg/m³) so Mars thin air & space get realistic Isp/thrust gains.
        let ambientPressureRatio = min(1.0, rho / CelestialBody.earth.baseAirDensity)
        let vacuumBonus = 1.0 + 0.14 * (1.0 - ambientPressureRatio)

        // Compute active stage thrust & propellant burn
        let stageInfo = activeStageEngineProperties()
        var currentThrust = 0.0
        var engineBurning = false

        if !engineCutoffRequested && !flameoutOccurred && stageInfo.thrust > 0 && stageInfo.fuelAvailable > 0 && throttle > 0.01 {
            // Smooth 0.35s ignition thrust ramp-up per stage
            let stageElapsed = max(0, time - stageIgnitionTime)
            let ramp = min(1.0, max(0.15, stageElapsed / 0.35))
            currentThrust = stageInfo.thrust * ramp * vacuumBonus * throttle
            engineBurning = true

            let effectiveIspAtAlt = stageInfo.effectiveIsp * vacuumBonus
            let burnRate = currentThrust / (effectiveIspAtAlt * StatsCalculator.g0)
            let fuelBurned = min(stageInfo.fuelAvailable, burnRate * dt)
            consumeFuelFromActiveStage(amount: fuelBurned)

            if activeStageFuelRemaining <= 0.001 {
                recordEvent(.fuelDepleted, message: "Stage \(activeStageIndex + 1) propellant depleted.")
            }
        }

        // Rocket orientation vectors (+angle = clockwise toward +X)
        let sinA = sin(angle)
        let cosA = cos(angle)
        let fwdX = sinA
        let fwdY = cosA
        let rightX = cosA
        let rightY = -sinA

        // Relative velocity of rocket through air: v_rel = v_rocket - v_wind
        let windX = windSpeed(atAltitude: y)
        let relVx = vx - windX
        let relVy = vy
        let relSpeed = hypot(relVx, relVy)

        let q = 0.5 * rho * relSpeed * relSpeed
        currentDynamicPressure = q
        if let a = speedOfSound(for: environment.body), a > 0 {
            currentMach = relSpeed / a
        } else {
            currentMach = 0
        }

        if q > maxQSeen { maxQSeen = q }
        if !maxQLogged && maxQSeen > 1500 && q < maxQSeen * 0.92 && vy > 0 {
            maxQLogged = true
            recordEvent(.maxQ, message: String(format: "Passed Max-Q (%.1f kPa).", maxQSeen / 1000.0))
        }

        // Forces
        let thrustX = fwdX * currentThrust
        let thrustY = fwdY * currentThrust
        let gravityY = -mass * environment.body.gravity

        // Aerodynamic drag & normal force
        let refArea = Double.pi * pow(aero.referenceDiameter * 0.5, 2.0)
        var aeroForceX = 0.0
        var aeroForceY = 0.0
        var aeroTorque = 0.0

        if relSpeed > 0.05 && rho > 0 {
            let vAxial = relVx * fwdX + relVy * fwdY
            let vLat = relVx * rightX + relVy * rightY
            let alpha = atan2(vLat, vAxial) // angle of attack
            let sinAlpha = sin(alpha)

            // Axial + crossflow body drag + transonic Mach wave-drag rise
            let machWaveDrag: Double
            if let speedOfSound = speedOfSound(for: environment.body), speedOfSound > 0 {
                let mach = relSpeed / speedOfSound
                let diff = (mach - 1.0) / 0.22
                machWaveDrag = 0.35 * exp(-diff * diff)
            } else {
                machWaveDrag = 0
            }
            let cd = aero.axialCd + machWaveDrag + 1.4 * sinAlpha * sinAlpha
            let bodyDrag = q * refArea * cd
            aeroForceX -= bodyDrag * (relVx / relSpeed)
            aeroForceY -= bodyDrag * (relVy / relSpeed)

            // Normal aerodynamic force
            let normalForceMag = q * refArea * aero.totalCnAlpha * sinAlpha * cos(alpha)
            aeroForceX -= normalForceMag * rightX
            aeroForceY -= normalForceMag * rightY

            // Aerodynamic pitching torque:
            // Stable (CP > CG) + wind from left (v_rel left -> alpha < 0) => negative torque => nose turns LEFT (into wind!)
            // Unstable (CP < CG) => positive feedback torque => rocket tumbles!
            let leverArm = aero.cp - aero.cgWet
            let restoringTorque = q * refArea * aero.totalCnAlpha * sinAlpha * leverArm

            // Aerodynamic pitch damping proportional to omega
            let dampingCoeff = 0.45 * aero.totalCnAlpha * max(1.0, aero.totalHeight * aero.totalHeight)
            let pitchDamping = -dampingCoeff * rho * relSpeed * refArea * angularVelocity * 0.15

            aeroTorque = restoringTorque + pitchDamping
        }

        // Tear check if chute encounters unexpected overspeed
        if chuteState == .deployed && activeChuteDragArea > 0 && rho > 0 && relSpeed > 0.05 {
            if relSpeed > activeChuteMaxSpeed * 1.15 && q > 120.0 {
                chuteState = .torn
                activeChuteDragArea = 0
                activeChuteMaxSpeed = 0
                recordEvent(.chuteTorn, message: "Canopy shredded under aerodynamic load!", isAnomaly: true)
            } else {
                let chuteDrag = q * activeChuteDragArea
                aeroForceX -= chuteDrag * (relVx / relSpeed)
                aeroForceY -= chuteDrag * (relVy / relSpeed)
                // Pendulum righting torque keeps capsule upright under canopy
                aeroTorque += (-angle * 1800.0 - angularVelocity * 650.0)
            }
        }

        let netForceX = thrustX + aeroForceX
        let netForceY = thrustY + gravityY + aeroForceY

        // Pad hold logic before liftoff
        if !hasLiftedOff {
            if netForceY <= 0.1 {
                padWaitTime += dt
                // Keep rocket sitting on launch pad
                vx = 0; vy = 0; x = 0; y = 0; angularVelocity = 0
                let shouldFailPad = (!engineBurning && padWaitTime > 1.5) || padWaitTime > 4.0
                if shouldFailPad {
                    outcome = .failedToLiftOff
                    recordEvent(.crash, message: "Insufficient thrust to leave the launch pad.", isAnomaly: true)
                    captureTelemetryFrame(thrust: currentThrust, accelerationG: 1.0, dynamicPressure: 0, aero: aero, force: true)
                    return
                }
                captureTelemetryFrame(thrust: currentThrust, accelerationG: 1.0, dynamicPressure: 0, aero: aero)
                return
            } else {
                hasLiftedOff = true
                recordEvent(.liftoff, message: "Liftoff! Tower cleared.")
            }
        }

        // Semi-implicit Euler integration
        let ax = netForceX / mass
        let ay = netForceY / mass

        vx += ax * dt
        vy += ay * dt
        x += vx * dt
        y += vy * dt

        // Off-axis engine thrust torque from lateral X offset in the 3D builder
        let thrustTorque = currentThrust * (stageInfo.thrustLineX - aero.cgLateralX)
        let netTorque = aeroTorque + thrustTorque

        // Rotational integration (launch rail guides rocket for first 4 meters)
        if y > 4.0 {
            let angularAccel = netTorque / aero.momentOfInertia
            angularVelocity += angularAccel * dt
            angularVelocity *= 0.9995
            angle += angularVelocity * dt
        } else {
            angularVelocity = 0
        }

        // Normalize angle to [-pi, pi]
        if angle > .pi { angle -= 2 * .pi }
        if angle < -.pi { angle += 2 * .pi }

        // Detect aerodynamic tumble during ascent/powered flight
        if !hasTumbled && !hasPassedApogee && activeChuteDragArea <= 0 && abs(angle) > 1.35 {
            hasTumbled = true
            recordEvent(
                .tumbleDetected,
                message: String(format: "Rocket tumbled out of control at %.0f m!", y),
                isAnomaly: true
            )
        }

        // Track extremes
        let speed = hypot(vx, vy)
        if y > maxAltitude { maxAltitude = y }
        if speed > maxSpeed { maxSpeed = speed }

        // Felt G-load (non-gravitational acceleration magnitude / g0)
        let nonGravAx = (thrustX + aeroForceX) / mass
        let nonGravAy = (thrustY + aeroForceY) / mass
        let accelG = hypot(nonGravAx, nonGravAy) / StatsCalculator.g0
        if accelG > maxAccelerationG { maxAccelerationG = accelG }

        // Detect apogee
        if hasLiftedOff && !hasPassedApogee && vy <= 0 && y > 10.0 {
            hasPassedApogee = true
            recordEvent(.apogee, message: String(format: "Apogee reached at %.0f m.", maxAltitude))
        }

        // Ground contact check
        if y <= 0 && hasLiftedOff {
            y = 0
            landingSpeed = speed
            if landingSpeed <= Self.safeLandingSpeed && !hasTumbled {
                outcome = .landedSafely
                recordEvent(.touchdown, message: String(format: "Safe touchdown at %.1f m/s.", landingSpeed))
            } else {
                outcome = hasTumbled ? .tumbled : .crashed
                recordEvent(.crash, message: String(format: "Hard impact at %.1f m/s.", landingSpeed), isAnomaly: true)
            }
            captureTelemetryFrame(thrust: 0, accelerationG: accelG, dynamicPressure: q, aero: aero, force: true)
            return
        }

        captureTelemetryFrame(thrust: currentThrust, accelerationG: accelG, dynamicPressure: q, aero: aero)
    }

    /// Runs identical 1/120s physics steps until apogee is reached or flight finishes.
    public func skipToApogee(maxSimulatedSeconds: Double = 900.0) {
        let maxSteps = Int(maxSimulatedSeconds / Self.fixedDeltaTime)
        var steps = 0
        while !isFinished && !hasPassedApogee && steps < maxSteps {
            step()
            steps += 1
        }
    }

    /// Runs identical 1/120s physics steps until ground contact or safety cap.
    public func skipToLanding(maxSimulatedSeconds: Double = 1800.0) {
        let maxSteps = Int(maxSimulatedSeconds / Self.fixedDeltaTime)
        var steps = 0
        while !isFinished && steps < maxSteps {
            step()
            steps += 1
        }
    }

    /// Runs a 4-second bolted-down static fire test with realistic startup/tail-off thrust curve.
    public static func runStaticFire(
        design: RocketDesign,
        catalog: PartCatalog = .default
    ) -> [StaticFireSample] {
        let stats = StatsCalculator.calculate(design: design, environment: .earthCalm, catalog: catalog)
        guard let stage1 = stats.stages.first, stage1.thrust > 0 else { return [] }

        let duration = min(4.0, max(1.5, stage1.burnTime))
        let stepDt = 0.05
        var t = 0.0
        var fuel = stage1.fuelMass
        var samples: [StaticFireSample] = []

        while t <= duration {
            let startup = min(1.0, t / 0.30)
            let tailoff = t > duration - 0.35 ? max(0.0, (duration - t) / 0.35) : 1.0
            let ripple = 1.0 + 0.015 * sin(t * 28.0)
            let thrust = fuel > 0 ? stage1.thrust * startup * tailoff * ripple : 0
            let burnRate = stage1.effectiveIsp > 0 ? thrust / (stage1.effectiveIsp * StatsCalculator.g0) : 0
            fuel = max(0, fuel - burnRate * stepDt)
            samples.append(StaticFireSample(time: t, thrust: thrust, fuelRemaining: fuel))
            t += stepDt
        }
        return samples
    }

    public func buildFlightRecord() -> FlightRecord {
        let diagnosis = DiagnosticEngine.diagnose(
            design: design,
            stats: initialStats,
            environment: environment,
            outcome: outcome,
            maxAltitude: maxAltitude,
            landingSpeed: landingSpeed,
            events: events,
            catalog: catalog
        )
        let recordWithoutEval = FlightRecord(
            id: UUID(),
            timestamp: Date(),
            designSnapshot: design,
            environment: environment,
            seed: seed,
            missionId: mission?.id,
            outcome: outcome,
            duration: time,
            maxAltitude: maxAltitude,
            maxSpeed: maxSpeed,
            maxAccelerationG: maxAccelerationG,
            landingSpeed: landingSpeed,
            downrangeDistance: abs(x),
            telemetry: telemetry,
            events: events,
            diagnosis: diagnosis,
            missionEvaluation: nil
        )
        let eval = mission?.evaluate(record: recordWithoutEval, stats: initialStats)
        return FlightRecord(
            id: recordWithoutEval.id,
            timestamp: recordWithoutEval.timestamp,
            designSnapshot: design,
            environment: environment,
            seed: seed,
            missionId: mission?.id,
            outcome: outcome,
            duration: time,
            maxAltitude: maxAltitude,
            maxSpeed: maxSpeed,
            maxAccelerationG: maxAccelerationG,
            landingSpeed: landingSpeed,
            downrangeDistance: abs(x),
            telemetry: telemetry,
            events: events,
            diagnosis: diagnosis,
            missionEvaluation: eval
        )
    }

    // MARK: - Internal Helpers

    private func scheduleSeededFailures() {
        guard environment.randomFailuresEnabled else { return }
        // Engine flameout check
        let engineRate = design.parts.compactMap { catalog.part(id: $0.partId) }
            .filter { $0.category == .engine }
            .map(\.failureRate)
            .max() ?? 0.03
        if rng.nextUnitDouble() < engineRate * 3.5 {
            scheduledFlameoutTime = 2.0 + rng.nextUnitDouble() * 12.0
        }
        if rng.nextUnitDouble() < 0.08 {
            scheduledChuteJam = true
        }
        if rng.nextUnitDouble() < 0.08 {
            scheduledDecouplerJam = true
        }
    }

    private func currentAero() -> StatsCalculator.AeroProperties {
        let indices = activePartIndices
        let resolved: [(index: Int, placed: PlacedPart, def: PartDefinition)] = indices.compactMap { idx in
            guard idx < design.parts.count else { return nil }
            let placed = design.parts[idx]
            guard let def = catalog.part(id: placed.partId) else { return nil }
            return (idx, placed, def)
        }

        var fuelScales: [Int: Double] = [:]
        for item in resolved where item.def.fuelMass > 0 {
            let rem = fuelRemainingByPartIndex[item.index] ?? 0
            fuelScales[item.index] = rem / item.def.fuelMass
        }
        return StatsCalculator.computeMassAndBarrowman(resolved: resolved, fuelScaleByIndex: fuelScales)
    }

    private func windSpeed(atAltitude altitude: Double) -> Double {
        environment.windSpeed * min(1.0, max(0.2, altitude / 30.0))
    }

    private func speedOfSound(for body: CelestialBody) -> Double? {
        switch body {
        case .earth: return 343.0
        case .mars: return 240.0
        case .moon: return nil
        }
    }

    private func activeStageEngineProperties() -> (thrust: Double, effectiveIsp: Double, fuelAvailable: Double, thrustLineX: Double) {
        guard activeStageIndex < stageGroups.count else { return (0, 0, 0, 0) }
        let stageIndices = stageGroups[activeStageIndex]
        var totalThrust = 0.0
        var totalFlow = 0.0
        var fuelAvail = 0.0
        var thrustWeightedX = 0.0

        for idx in stageIndices {
            guard idx < design.parts.count, let def = catalog.part(id: design.parts[idx].partId) else { continue }
            if def.thrust > 0 && def.isp > 0 {
                totalThrust += def.thrust
                totalFlow += def.thrust / (def.isp * StatsCalculator.g0)
                thrustWeightedX += def.thrust * design.parts[idx].offsetX
            }
            fuelAvail += fuelRemainingByPartIndex[idx] ?? 0
        }
        let isp = totalFlow > 0 ? totalThrust / (totalFlow * StatsCalculator.g0) : 0
        let lineX = totalThrust > 0 ? thrustWeightedX / totalThrust : 0
        return (totalThrust, isp, fuelAvail, lineX)
    }

    private func consumeFuelFromActiveStage(amount: Double) {
        guard activeStageIndex < stageGroups.count, amount > 0 else { return }
        var remainingToBurn = amount
        for idx in stageGroups[activeStageIndex] {
            guard let avail = fuelRemainingByPartIndex[idx], avail > 0 else { continue }
            let used = min(avail, remainingToBurn)
            fuelRemainingByPartIndex[idx] = avail - used
            remainingToBurn -= used
            if remainingToBurn <= 0 { break }
        }
    }

    private func availableChutes() -> [PartDefinition] {
        activePartIndices.compactMap { idx -> PartDefinition? in
            guard idx < design.parts.count,
                  let def = catalog.part(id: design.parts[idx].partId),
                  def.category == .chute else { return nil }
            return def
        }
    }

    private func remainingChutes() -> [PartDefinition] {
        availableChutes().filter { !deployedChutePartIds.contains($0.id) }
    }

    private func selectBestChute(from chutes: [PartDefinition]) -> PartDefinition? {
        guard !chutes.isEmpty else { return nil }
        let relSpeed = hypot(vx - windSpeed(atAltitude: y), vy)
        let safeChutes = chutes.filter { relSpeed <= $0.chuteMaxDeploySpeed }
        if let bestSafe = safeChutes.max(by: { $0.chuteDragArea < $1.chuteDragArea }) {
            return bestSafe
        }
        // If all remaining chutes are above limit, deploy the highest-tolerance canopy first
        return chutes.max(by: { $0.chuteMaxDeploySpeed < $1.chuteMaxDeploySpeed })
    }

    private func recordEvent(_ kind: FlightEventKind, message: String, isAnomaly: Bool = false) {
        events.append(FlightEvent(time: time, altitude: y, kind: kind, message: message, isAnomaly: isAnomaly))
    }

    private func captureTelemetryFrame(
        thrust: Double,
        accelerationG: Double,
        dynamicPressure: Double,
        aero: StatsCalculator.AeroProperties,
        force: Bool = false
    ) {
        // Sample at 20 Hz for charts/replay to keep memory compact while physics stays at 120 Hz
        guard force || (time - lastFrameSampleTime >= 0.05) else { return }
        lastFrameSampleTime = time
        telemetry.append(TelemetryFrame(
            time: time,
            x: x,
            y: y,
            vx: vx,
            vy: vy,
            speed: hypot(vx, vy),
            accelerationG: accelerationG,
            angle: angle,
            angularVelocity: angularVelocity,
            thrust: thrust,
            mass: aero.wetMass,
            fuelRemaining: activeStageFuelRemaining,
            activeStageIndex: activeStageIndex,
            dynamicPressure: dynamicPressure,
            chuteState: chuteState,
            engineBurning: thrust > 1.0,
            stabilityMarginCalibers: aero.marginWetCalibers
        ))
    }
}