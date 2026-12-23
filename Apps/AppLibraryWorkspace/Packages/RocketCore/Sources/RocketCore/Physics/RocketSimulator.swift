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
    /// In flat mode: horizontal downrange (m). In orbital mode: planet-centered X offset from launch zenith (m).
    public private(set) var x: Double = 0
    /// In flat mode: altitude above ground (m). In orbital mode: radial altitude above planet surface (m).
    public private(set) var y: Double = 0
    /// World coordinates relative to planet center (0, -R) when in orbital mode.
    public private(set) var worldX: Double = 0
    public private(set) var worldY: Double = 0
    public private(set) var vx: Double = 0
    public private(set) var vy: Double = 0
    public private(set) var angle: Double = 0            // radians from global +Y (+ clockwise/right)
    public private(set) var angularVelocity: Double = 0
    public private(set) var chuteState: ChuteState = .stowed
    public private(set) var outcome: FlightOutcome = .inProgress
    public private(set) var engineCutoffRequested: Bool = false
    public private(set) var throttle: Double = 1.0
    public private(set) var activeStageIndex: Int = 0
    public private(set) var events: [FlightEvent] = []
    public private(set) var telemetry: [TelemetryFrame] = []

    // Steering, SAS, RCS & SFS deployable systems
    public private(set) var steeringInput: Double = 0      // -1 left (CCW) ... +1 right (CW)
    public private(set) var effectiveSteering: Double = 0  // actual actuator command (manual or SAS)
    public private(set) var currentGimbalAngle: Double = 0 // radians, for nozzle/flame animation
    public private(set) var rcsEnabled: Bool = false
    public private(set) var rcsFiringDirection: Int = 0    // -1 CCW jets, 0 off, +1 CW jets
    public private(set) var sasMode: SASMode = .off
    public private(set) var sasTargetAngle: Double = 0
    public private(set) var legsDeployed: Bool = false
    public private(set) var solarDeployed: Bool = false
    private var hasEverSteered: Bool = false

    // Heating & orbital telemetry
    public private(set) var heatTemperature: Double = 300.0 // Kelvin
    public private(set) var orbitInfo: OrbitInfo = .zero
    public private(set) var hasAchievedOrbit: Bool = false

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
    private var reentryWarningLogged: Bool = false
    private var padWaitTime: Double = 0
    private var lastRadialVy: Double = 0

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

        self.worldX = 0
        self.worldY = environment.body.planetRadius

        // Tiny deterministic pad-release imperfection (0.004 rad) so unstable rockets visibly diverge
        let jitter = (rng.nextUnitDouble() - 0.5) * 0.008
        self.angle = jitter == 0 ? 0.003 : jitter
        self.sasTargetAngle = self.angle

        scheduleSeededFailures()
        recordEvent(.ignition, message: "Main engine ignition sequence started.")
        updateOrbitInfo()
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

    public var hasLandingLegs: Bool {
        activePartIndices.contains { idx in
            guard idx < design.parts.count, let def = catalog.part(id: design.parts[idx].partId) else { return false }
            return def.safeLandingBonus > 0
        }
    }

    public var hasSolarPanels: Bool {
        activePartIndices.contains { idx in
            guard idx < design.parts.count, let def = catalog.part(id: design.parts[idx].partId) else { return false }
            return def.id == "solar_panel"
        }
    }

    public var currentSafeLandingSpeed: Double {
        guard legsDeployed else { return Self.safeLandingSpeed }
        let bonus = activePartIndices.compactMap { idx -> Double? in
            guard idx < design.parts.count, let def = catalog.part(id: design.parts[idx].partId) else { return nil }
            return def.safeLandingBonus
        }.max() ?? 0
        return Self.safeLandingSpeed + bonus
    }

    public var currentHeatTolerance: Double {
        let maxTol = activePartIndices.compactMap { idx -> Double? in
            guard idx < design.parts.count, let def = catalog.part(id: design.parts[idx].partId) else { return nil }
            return def.heatTolerance
        }.max() ?? 0
        return max(1600.0, maxTol)
    }

    public var reentryHeatRatio: Double {
        max(0.0, min(1.0, (heatTemperature - 350.0) / max(1.0, currentHeatTolerance - 350.0)))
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

    public var activeStageFuelCapacity: Double {
        guard activeStageIndex < stageGroups.count else { return 0 }
        return stageGroups[activeStageIndex].reduce(0.0) { sum, idx in
            guard idx < design.parts.count, let def = catalog.part(id: design.parts[idx].partId) else { return sum }
            return sum + def.fuelMass
        }
    }

    /// Ballistic or orbital predicted apogee (meters above surface).
    public var predictedApogee: Double {
        if environment.orbitalMode {
            return max(y, orbitInfo.apoapsis)
        }
        guard vy > 0 else { return max(y, maxAltitude) }
        let g = environment.body.gravity
        return y + (vy * vy) / (2.0 * g)
    }

    /// Current surface-relative pitch angle in degrees (0° = straight up, +90° = east/right, -90° = west/left).
    public var pitchDegreesFromUp: Double {
        let deg: Double
        if environment.orbitalMode {
            deg = orbitInfo.surfacePitchDeg
        } else {
            deg = angle * 180.0 / .pi
        }
        return deg
    }

    // MARK: - Flight Controls

    public func setThrottle(_ value: Double) {
        throttle = min(1.0, max(0.0, value))
    }

    public func setSteering(_ value: Double) {
        let clamped = min(1.0, max(-1.0, value))
        if abs(clamped) > 0.04 {
            hasEverSteered = true
        }
        // When user releases manual steering while in Hold mode, lock onto the new attitude
        if abs(steeringInput) > 0.05 && abs(clamped) <= 0.05 && sasMode == .hold {
            sasTargetAngle = angle
        }
        steeringInput = clamped
    }

    public func setRCS(_ enabled: Bool) {
        rcsEnabled = enabled
    }

    public func toggleRCS() {
        rcsEnabled.toggle()
    }

    public func setSASMode(_ mode: SASMode) {
        sasMode = mode
        if mode == .hold {
            sasTargetAngle = angle
        }
    }

    public func cycleSASMode() {
        let all = SASMode.allCases
        if let idx = all.firstIndex(of: sasMode) {
            setSASMode(all[(idx + 1) % all.count])
        }
    }

    @discardableResult
    public func toggleLandingLegs() -> Bool {
        guard hasLandingLegs, !isFinished else { return false }
        legsDeployed.toggle()
        recordEvent(.legsDeployed, message: legsDeployed ? "Landing legs deployed." : "Landing legs retracted.")
        return legsDeployed
    }

    @discardableResult
    public func deployLandingLegs() -> Bool {
        guard hasLandingLegs, !legsDeployed, !isFinished else { return false }
        legsDeployed = true
        recordEvent(.legsDeployed, message: "Landing legs deployed.")
        return true
    }

    @discardableResult
    public func toggleSolarPanels() -> Bool {
        guard hasSolarPanels, !isFinished else { return false }
        solarDeployed.toggle()
        recordEvent(.solarToggled, message: solarDeployed ? "Solar arrays deployed." : "Solar arrays retracted.")
        return solarDeployed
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
        let relSpeed = currentAirspeed()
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
        let ambientPressureRatio = min(1.0, rho / CelestialBody.earth.baseAirDensity)
        let vacuumBonus = 1.0 + 0.14 * (1.0 - ambientPressureRatio)

        // Local surface basis vectors (flat: up=(0,1), right=(1,0); orbital: radial from planet center)
        let upX: Double
        let upY: Double
        let tangentX: Double
        let tangentY: Double
        let radiusNow: Double
        if environment.orbitalMode {
            radiusNow = max(1.0, hypot(worldX, worldY))
            upX = worldX / radiusNow
            upY = worldY / radiusNow
            tangentX = upY
            tangentY = -upX
        } else {
            radiusNow = environment.body.planetRadius
            upX = 0
            upY = 1
            tangentX = 1
            tangentY = 0
        }

        // Compute active stage thrust & propellant burn
        let stageInfo = activeStageEngineProperties()
        var currentThrust = 0.0
        var engineBurning = false

        if !engineCutoffRequested && !flameoutOccurred && stageInfo.thrust > 0 && stageInfo.fuelAvailable > 0 && throttle > 0.01 {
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

        // Steering command (manual overrides SAS; SAS acts when steeringInput ≈ 0)
        let steerCmd = computeEffectiveSteering(upX: upX, upY: upY, tangentX: tangentX, tangentY: tangentY)
        effectiveSteering = steerCmd
        let maxGimbalRad = stageInfo.maxGimbalDegrees * .pi / 180.0
        let gimbalAngle = engineBurning ? (steerCmd * maxGimbalRad) : 0.0
        currentGimbalAngle = gimbalAngle

        // Rocket orientation vectors (+angle = clockwise toward +X)
        let sinA = sin(angle)
        let cosA = cos(angle)
        let fwdX = sinA
        let fwdY = cosA
        let rightX = cosA
        let rightY = -sinA

        // Thrust direction tilted by gimbal deflection
        let sinThrust = sin(angle - gimbalAngle * 0.4)
        let cosThrust = cos(angle - gimbalAngle * 0.4)
        let thrustX = sinThrust * currentThrust
        let thrustY = cosThrust * currentThrust

        // Relative velocity of rocket through air: wind blows along local tangent
        let windMag = windSpeed(atAltitude: y)
        let relVx = vx - tangentX * windMag
        let relVy = vy - tangentY * windMag
        let relSpeed = hypot(relVx, relVy)

        let q = 0.5 * rho * relSpeed * relSpeed
        currentDynamicPressure = q
        if let a = speedOfSound(for: environment.body), a > 0 {
            currentMach = relSpeed / a
        } else {
            currentMach = 0
        }

        if q > maxQSeen { maxQSeen = q }
        if !maxQLogged && maxQSeen > 1500 && q < maxQSeen * 0.92 && (vx * upX + vy * upY) > 0 {
            maxQLogged = true
            recordEvent(.maxQ, message: String(format: "Passed Max-Q (%.1f kPa).", maxQSeen / 1000.0))
        }

        // Gravity force (constant down in flat mode, inverse-square radial in orbital mode)
        let gMag: Double
        if environment.orbitalMode {
            gMag = environment.body.mu / (radiusNow * radiusNow)
        } else {
            gMag = environment.body.gravity
        }
        let gravityX = -mass * gMag * upX
        let gravityY = -mass * gMag * upY

        // Aerodynamic drag & normal force
        let refArea = Double.pi * pow(aero.referenceDiameter * 0.5, 2.0)
        var aeroForceX = 0.0
        var aeroForceY = 0.0
        var aeroTorque = 0.0

        if relSpeed > 0.05 && rho > 0 {
            let vAxial = relVx * fwdX + relVy * fwdY
            let vLat = relVx * rightX + relVy * rightY
            let alpha = atan2(vLat, vAxial)
            let sinAlpha = sin(alpha)

            let machWaveDrag: Double
            if let speedOfSound = speedOfSound(for: environment.body), speedOfSound > 0 {
                let mach = relSpeed / speedOfSound
                let diff = (mach - 1.0) / 0.22
                machWaveDrag = 0.35 * exp(-diff * diff)
            } else {
                machWaveDrag = 0
            }
            let solarDrag = solarDeployed ? 0.35 : 0.0
            let legsDrag = legsDeployed ? 0.14 : 0.0
            let cd = aero.axialCd + machWaveDrag + solarDrag + legsDrag + 1.4 * sinAlpha * sinAlpha
            let bodyDrag = q * refArea * cd
            aeroForceX -= bodyDrag * (relVx / relSpeed)
            aeroForceY -= bodyDrag * (relVy / relSpeed)

            let normalForceMag = q * refArea * aero.totalCnAlpha * sinAlpha * cos(alpha)
            aeroForceX -= normalForceMag * rightX
            aeroForceY -= normalForceMag * rightY

            let leverArm = aero.cp - aero.cgWet
            let restoringTorque = q * refArea * aero.totalCnAlpha * sinAlpha * leverArm

            let dampingCoeff = 0.45 * aero.totalCnAlpha * max(1.0, aero.totalHeight * aero.totalHeight)
            let pitchDamping = -dampingCoeff * rho * relSpeed * refArea * angularVelocity * 0.15

            aeroTorque = restoringTorque + pitchDamping
        }

        // Reentry convective heating model (only noticeable at high speed in atmosphere)
        if rho > 0.0001 && relSpeed > 320.0 {
            let heatFlux = 2.6e-5 * sqrt(rho) * pow(relSpeed, 2.55)
            let cooling = 0.28 * max(0.0, heatTemperature - 300.0)
            heatTemperature = max(300.0, heatTemperature + (heatFlux - cooling) * dt)
            if !reentryWarningLogged && reentryHeatRatio > 0.55 {
                reentryWarningLogged = true
                recordEvent(.reentryHeating, message: "Reentry plasma heating detected!")
            }
            if heatTemperature >= currentHeatTolerance && !isFinished {
                outcome = .overheated
                recordEvent(.overheated, message: String(format: "Thermal breakup at %.0f K!", heatTemperature), isAnomaly: true)
                captureTelemetryFrame(thrust: 0, accelerationG: hypot(aeroForceX, aeroForceY) / (mass * StatsCalculator.g0), dynamicPressure: q, aero: aero, force: true)
                return
            }
        } else {
            let cooling = 0.18 * max(0.0, heatTemperature - 300.0)
            heatTemperature = max(300.0, heatTemperature - cooling * dt)
        }

        // Parachute drag & overspeed tear check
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
                let upAngle = atan2(upX, upY)
                let deltaUp = Self.wrapAngle(angle - upAngle)
                aeroTorque += (-deltaUp * 1800.0 - angularVelocity * 650.0)
            }
        }

        let netForceX = thrustX + gravityX + aeroForceX
        let netForceY = thrustY + gravityY + aeroForceY
        let netRadialForce = netForceX * upX + netForceY * upY

        // Pad hold logic before liftoff
        if !hasLiftedOff {
            if netRadialForce <= 0.1 {
                padWaitTime += dt
                vx = 0; vy = 0; x = 0; y = 0; angularVelocity = 0
                worldX = 0; worldY = environment.body.planetRadius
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

        // Semi-implicit Euler translational integration
        let ax = netForceX / mass
        let ay = netForceY / mass
        vx += ax * dt
        vy += ay * dt

        if environment.orbitalMode {
            worldX += vx * dt
            worldY += vy * dt
            let newR = hypot(worldX, worldY)
            x = worldX
            y = newR - environment.body.planetRadius
        } else {
            x += vx * dt
            y += vy * dt
        }

        // Off-axis engine thrust torque from lateral X offset in the 3D builder
        let offAxisTorque = currentThrust * (stageInfo.thrustLineX - aero.cgLateralX)

        // Steering torques: TVC gimbal + command reaction wheel + RCS thrusters (responsive manual authority even in dense air)
        let gimbalLever = min(6.0, max(1.2, (aero.totalHeight - aero.cgWet) * 0.75))
        let gimbalTorque = engineBurning ? (currentThrust * sin(gimbalAngle) * gimbalLever) : 0.0
        let controlAuthority = activeControlTorque()
        let reactionWheelTorque = steerCmd * controlAuthority * 1.15

        var rcsTorqueApplied = 0.0
        rcsFiringDirection = 0
        if rcsEnabled && abs(steerCmd) > 0.04 {
            let rcsAuthority = activeRCSTorque()
            if rcsAuthority > 0 {
                let fuelAvail = activeStageFuelRemaining
                if fuelAvail > 0.001 {
                    consumeFuelFromActiveStage(amount: min(fuelAvail, 0.12 * abs(steerCmd) * dt))
                }
                rcsTorqueApplied = steerCmd * rcsAuthority * 0.85
                rcsFiringDirection = steerCmd > 0 ? 1 : -1
            }
        }

        // Smooth rate damping when steering input is released (never interferes with untouched unstable demos)
        var activeDampingTorque = 0.0
        if abs(steeringInput) <= 0.04 && (sasMode != .off || rcsEnabled || hasEverSteered) {
            let dampScale = max(400.0, aero.momentOfInertia * (rcsEnabled ? 2.8 : 1.8))
            activeDampingTorque = -angularVelocity * dampScale
        }

        let netTorque = aeroTorque + offAxisTorque + gimbalTorque + reactionWheelTorque + rcsTorqueApplied + activeDampingTorque

        // Rotational integration (launch rail guides rocket for first 4 meters)
        if y > 4.0 {
            let angularAccel = netTorque / aero.momentOfInertia
            angularVelocity += angularAccel * dt
            let maxOmega = (hasEverSteered || sasMode != .off || rcsEnabled) ? 2.6 : 6.0
            angularVelocity = max(-maxOmega, min(maxOmega, angularVelocity))
            angularVelocity *= 0.9995
            angle += angularVelocity * dt
        } else {
            angularVelocity = 0
        }

        angle = Self.wrapAngle(angle)

        // Update orbital elements
        updateOrbitInfo()

        // Detect orbit achievement (orbital mode only)
        if environment.orbitalMode && !hasAchievedOrbit && orbitInfo.isOrbiting {
            hasAchievedOrbit = true
            let minPe = mission?.minPeriapsis ?? environment.body.atmosphereTop
            if orbitInfo.periapsis >= minPe || minPe <= 0 {
                recordEvent(
                    .orbitAchieved,
                    message: String(format: "Orbit achieved! Ap %.1f km / Pe %.1f km", orbitInfo.apoapsis / 1000.0, orbitInfo.periapsis / 1000.0)
                )
            }
        }

        // Detect aerodynamic tumble during ascent/powered flight (only in meaningful atmosphere)
        let localUpAngle = atan2(upX, upY)
        let angleFromLocalUp = abs(Self.wrapAngle(angle - localUpAngle))
        if !hasTumbled && !hasPassedApogee && activeChuteDragArea <= 0 && abs(steeringInput) < 0.05 && sasMode == .off && rho > 0.005 && angleFromLocalUp > 1.35 {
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

        let nonGravAx = (thrustX + aeroForceX) / mass
        let nonGravAy = (thrustY + aeroForceY) / mass
        let accelG = hypot(nonGravAx, nonGravAy) / StatsCalculator.g0
        if accelG > maxAccelerationG { maxAccelerationG = accelG }

        // Detect apogee (radial vertical speed crossing zero downward)
        let radialVy = environment.orbitalMode ? (vx * upX + vy * upY) : vy
        if hasLiftedOff && !hasPassedApogee && lastRadialVy > 0 && radialVy <= 0 && y > 10.0 {
            hasPassedApogee = true
            recordEvent(.apogee, message: String(format: "Apogee reached at %.0f m.", maxAltitude))
        }
        lastRadialVy = radialVy

        // Ground contact check
        if y <= 0 && hasLiftedOff {
            y = 0
            if environment.orbitalMode {
                let rNow = max(1.0, hypot(worldX, worldY))
                let s = environment.body.planetRadius / rNow
                worldX *= s
                worldY *= s
                x = worldX
            }
            landingSpeed = speed
            let safeLimit = currentSafeLandingSpeed
            let landedSafely = landingSpeed <= safeLimit && (!hasTumbled || legsDeployed)
            if landedSafely {
                outcome = .landedSafely
                let legNote = legsDeployed ? " on landing legs" : ""
                recordEvent(.touchdown, message: String(format: "Safe touchdown%@ at %.1f m/s.", legNote, landingSpeed))
            } else {
                outcome = hasTumbled ? .tumbled : .crashed
                recordEvent(.crash, message: String(format: "Hard impact at %.1f m/s (limit %.0f m/s).", landingSpeed, safeLimit), isAnomaly: true)
            }
            captureTelemetryFrame(thrust: 0, accelerationG: accelG, dynamicPressure: q, aero: aero, force: true)
            return
        }

        captureTelemetryFrame(thrust: currentThrust, accelerationG: accelG, dynamicPressure: q, aero: aero)
    }

    /// Finalizes a flight cleanly once a stable orbit has been achieved (e.g., Mission 5 LEO).
    public func completeFlightInOrbit() {
        guard !isFinished, hasAchievedOrbit else { return }
        outcome = .landedSafely
        landingSpeed = 0
        captureTelemetryFrame(
            thrust: 0,
            accelerationG: 0,
            dynamicPressure: currentDynamicPressure,
            aero: currentAero(),
            force: true
        )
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

    /// Runs identical 1/120s physics steps until ground contact, stable orbit, or safety cap.
    public func skipToLanding(maxSimulatedSeconds: Double = 1800.0) {
        let maxSteps = Int(maxSimulatedSeconds / Self.fixedDeltaTime)
        var steps = 0
        while !isFinished && steps < maxSteps {
            if environment.orbitalMode && orbitInfo.isOrbiting {
                break
            }
            step()
            steps += 1
        }
    }

    /// Predicts future trajectory positions (world coords relative to planet center) for Map View.
    public func predictTrajectoryPoints(steps: Int = 90) -> [(x: Double, y: Double)] {
        guard environment.orbitalMode else { return [] }
        let mu = environment.body.mu
        let rPlanet = environment.body.planetRadius
        var px = worldX
        var py = worldY
        var pvx = vx
        var pvy = vy
        var points: [(Double, Double)] = [(px, py)]

        let r0 = max(1.0, hypot(px, py))
        let v0 = hypot(pvx, pvy)
        let energy = 0.5 * v0 * v0 - mu / r0
        let period: Double
        if energy < 0 {
            let a = -mu / (2.0 * energy)
            period = min(3600.0, 2.0 * .pi * sqrt(max(1.0, a * a * a) / mu))
        } else {
            period = 900.0
        }

        let dt = max(0.5, period / Double(steps))
        for _ in 0..<steps {
            let r = max(1.0, hypot(px, py))
            let aMag = mu / (r * r)
            pvx += (-aMag * (px / r)) * dt
            pvy += (-aMag * (py / r)) * dt
            px += pvx * dt
            py += pvy * dt
            points.append((px, py))
            if hypot(px, py) < rPlanet {
                break
            }
        }
        return points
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

    private func computeEffectiveSteering(upX: Double, upY: Double, tangentX: Double, tangentY: Double) -> Double {
        if abs(steeringInput) > 0.04 {
            return steeringInput
        }
        guard sasMode != .off, hasLiftedOff else { return 0 }

        let target: Double
        switch sasMode {
        case .off:
            return 0
        case .hold:
            target = sasTargetAngle
        case .prograde:
            let spd = hypot(vx, vy)
            guard spd > 1.5 else { return 0 }
            target = atan2(vx, vy)
        case .retrograde:
            let spd = hypot(vx, vy)
            guard spd > 1.5 else { return 0 }
            target = atan2(-vx, -vy)
        }

        let err = Self.wrapAngle(target - angle)
        // Smooth PD attitude controller producing [-1, 1] actuator command
        let command = err * 3.0 - angularVelocity * 1.4
        return max(-1.0, min(1.0, command))
    }

    private func updateOrbitInfo() {
        let mu = environment.body.mu
        let rPlanet = environment.body.planetRadius

        if !environment.orbitalMode {
            let ap = vy > 0 ? y + (vy * vy) / (2.0 * environment.body.gravity) : max(y, maxAltitude)
            orbitInfo = OrbitInfo(
                apoapsis: ap,
                periapsis: 0,
                eccentricity: 0,
                semiMajorAxis: 0,
                isOrbiting: false,
                localVerticalSpeed: vy,
                localHorizontalSpeed: vx,
                surfacePitchDeg: angle * 180.0 / .pi
            )
            return
        }

        let r = max(1.0, hypot(worldX, worldY))
        let upX = worldX / r
        let upY = worldY / r
        let tangentX = upY
        let tangentY = -upX
        let localVert = vx * upX + vy * upY
        let localHoriz = vx * tangentX + vy * tangentY
        let upAngle = atan2(upX, upY)
        let pitchDeg = Self.wrapAngle(angle - upAngle) * 180.0 / .pi

        let v2 = vx * vx + vy * vy
        let energy = 0.5 * v2 - mu / r
        let h = worldX * vy - worldY * vx
        let eSq = max(0.0, 1.0 + (2.0 * energy * h * h) / (mu * mu))
        let e = sqrt(eSq)

        let a: Double
        let apoapsis: Double
        let periapsis: Double
        if abs(energy) > 1e-6 {
            a = -mu / (2.0 * energy)
            if energy < 0 {
                apoapsis = a * (1.0 + e) - rPlanet
                periapsis = a * (1.0 - e) - rPlanet
            } else {
                apoapsis = .infinity
                periapsis = a * (1.0 - e) - rPlanet
            }
        } else {
            a = .infinity
            apoapsis = .infinity
            periapsis = (h * h) / (2.0 * mu) - rPlanet
        }

        let isClosed = energy < 0 && e < 1.0
        let atmoCutoff = max(500.0, environment.body.atmosphereTop)
        let inOrbit = isClosed && periapsis > atmoCutoff

        orbitInfo = OrbitInfo(
            apoapsis: apoapsis.isFinite ? max(y, apoapsis) : 999_999_000,
            periapsis: periapsis,
            eccentricity: e,
            semiMajorAxis: a.isFinite ? a : 0,
            isOrbiting: inOrbit,
            localVerticalSpeed: localVert,
            localHorizontalSpeed: localHoriz,
            surfacePitchDeg: pitchDeg
        )
    }

    private func activeControlTorque() -> Double {
        let sum = activePartIndices.reduce(0.0) { total, idx in
            guard idx < design.parts.count, let def = catalog.part(id: design.parts[idx].partId) else { return total }
            return total + def.controlTorque
        }
        // Always retain crisp probe torque (900 N·m) so rockets remain controllable even without nose cones or gimbal
        return max(900.0, sum)
    }

    private func activeRCSTorque() -> Double {
        let explicit = activePartIndices.reduce(0.0) { total, idx in
            guard idx < design.parts.count, let def = catalog.part(id: design.parts[idx].partId) else { return total }
            if def.rcsTorque > 0 {
                let count = def.id == "rcs_block" ? Double(max(2, design.parts[idx].symmetry)) : 1.0
                return total + def.rcsTorque * count
            }
            return total
        }
        // Built-in miniature cold-gas RCS reserve on every craft when player toggles RCS ON
        return max(2600.0, explicit)
    }

    private func currentAirspeed() -> Double {
        let upX: Double
        let upY: Double
        if environment.orbitalMode {
            let r = max(1.0, hypot(worldX, worldY))
            upX = worldX / r
            upY = worldY / r
        } else {
            upX = 0
            upY = 1
        }
        let tangentX = upY
        let tangentY = -upX
        let windMag = windSpeed(atAltitude: y)
        return hypot(vx - tangentX * windMag, vy - tangentY * windMag)
    }

    private func scheduleSeededFailures() {
        guard environment.randomFailuresEnabled else { return }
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
        if environment.orbitalMode && altitude > environment.body.atmosphereTop {
            return 0
        }
        return environment.windSpeed * min(1.0, max(0.2, altitude / 30.0))
    }

    private func speedOfSound(for body: CelestialBody) -> Double? {
        switch body {
        case .earth: return 343.0
        case .mars: return 240.0
        case .moon: return nil
        }
    }

    private func activeStageEngineProperties() -> (thrust: Double, effectiveIsp: Double, fuelAvailable: Double, thrustLineX: Double, maxGimbalDegrees: Double) {
        guard activeStageIndex < stageGroups.count else { return (0, 0, 0, 0, 0) }
        let stageIndices = stageGroups[activeStageIndex]
        var totalThrust = 0.0
        var totalFlow = 0.0
        var fuelAvail = 0.0
        var thrustWeightedX = 0.0
        var weightedGimbal = 0.0

        for idx in stageIndices {
            guard idx < design.parts.count, let def = catalog.part(id: design.parts[idx].partId) else { continue }
            if def.thrust > 0 && def.isp > 0 {
                totalThrust += def.thrust
                totalFlow += def.thrust / (def.isp * StatsCalculator.g0)
                thrustWeightedX += def.thrust * design.parts[idx].offsetX
                weightedGimbal += def.thrust * def.gimbalDegrees
            }
            fuelAvail += fuelRemainingByPartIndex[idx] ?? 0
        }
        let isp = totalFlow > 0 ? totalThrust / (totalFlow * StatsCalculator.g0) : 0
        let lineX = totalThrust > 0 ? thrustWeightedX / totalThrust : 0
        let gimbal = totalThrust > 0 ? weightedGimbal / totalThrust : 0
        return (totalThrust, isp, fuelAvail, lineX, gimbal)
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
        let relSpeed = currentAirspeed()
        let safeChutes = chutes.filter { relSpeed <= $0.chuteMaxDeploySpeed }
        if let bestSafe = safeChutes.max(by: { $0.chuteDragArea < $1.chuteDragArea }) {
            return bestSafe
        }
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
            stabilityMarginCalibers: aero.marginWetCalibers,
            steeringInput: steeringInput,
            heatTemperature: heatTemperature,
            inOrbit: orbitInfo.isOrbiting
        ))
    }

    private static func wrapAngle(_ a: Double) -> Double {
        var r = a.truncatingRemainder(dividingBy: 2.0 * .pi)
        if r > .pi { r -= 2.0 * .pi }
        if r < -.pi { r += 2.0 * .pi }
        return r
    }
}
