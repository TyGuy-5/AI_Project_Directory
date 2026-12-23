import Foundation

public enum ChuteState: String, Codable, Sendable {
    case stowed
    case deployed
    case torn
    case jammed
}

public enum SASMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case off
    case hold
    case prograde
    case retrograde

    public var id: String { rawValue }

    public var shortLabel: String {
        switch self {
        case .off: return "OFF"
        case .hold: return "HOLD"
        case .prograde: return "PRO"
        case .retrograde: return "RETRO"
        }
    }

    public var displayName: String {
        switch self {
        case .off: return "Manual (No SAS)"
        case .hold: return "Hold Attitude"
        case .prograde: return "Prograde"
        case .retrograde: return "Retrograde"
        }
    }
}

public struct OrbitInfo: Codable, Hashable, Sendable {
    public let apoapsis: Double             // meters above surface
    public let periapsis: Double            // meters above surface
    public let eccentricity: Double
    public let semiMajorAxis: Double        // meters from planet center (negative if hyperbolic)
    public let isOrbiting: Bool             // closed orbit with periapsis above atmosphere cutoff
    public let localVerticalSpeed: Double   // m/s radial outward
    public let localHorizontalSpeed: Double // m/s tangent eastward
    public let surfacePitchDeg: Double      // degrees from local zenith (+ clockwise/east)

    public static let zero = OrbitInfo(
        apoapsis: 0, periapsis: 0, eccentricity: 0, semiMajorAxis: 0,
        isOrbiting: false, localVerticalSpeed: 0, localHorizontalSpeed: 0, surfacePitchDeg: 0
    )
}

public enum FlightOutcome: String, Codable, Sendable {
    case inProgress
    case landedSafely
    case crashed
    case failedToLiftOff
    case tumbled
    case staticFireComplete
    case overheated
}

public enum FlightEventKind: String, Codable, Sendable {
    case ignition
    case liftoff
    case maxQ
    case tumbleDetected
    case flameout
    case manualEngineCutoff
    case fuelDepleted
    case stageSeparated
    case decouplerJam
    case fairingJettisoned
    case apogee
    case orbitAchieved
    case soiTransition
    case docked
    case legsDeployed
    case solarToggled
    case reentryHeating
    case overheated
    case chuteDeployed
    case chuteTorn
    case chuteJam
    case touchdown
    case crash
}

public struct FlightEvent: Codable, Identifiable, Hashable, Sendable {
    public let id: UUID
    public let time: Double
    public let altitude: Double
    public let kind: FlightEventKind
    public let message: String
    public let isAnomaly: Bool

    public init(
        id: UUID = UUID(),
        time: Double,
        altitude: Double,
        kind: FlightEventKind,
        message: String,
        isAnomaly: Bool = false
    ) {
        self.id = id
        self.time = time
        self.altitude = altitude
        self.kind = kind
        self.message = message
        self.isAnomaly = isAnomaly
    }
}

public struct TelemetryFrame: Codable, Hashable, Sendable {
    public let time: Double
    public let x: Double               // horizontal downrange (m)
    public let y: Double               // altitude (m) or orbital Y offset (m)
    public let vx: Double              // m/s
    public let vy: Double              // m/s
    public let speed: Double           // m/s
    public let accelerationG: Double   // felt G-load
    public let angle: Double           // radians from global +Y (+ clockwise/right)
    public let angularVelocity: Double // rad/s
    public let thrust: Double          // Newtons
    public let mass: Double            // kg
    public let fuelRemaining: Double   // kg in active stage
    public let activeStageIndex: Int   // 0-based active stage
    public let dynamicPressure: Double // Pascals
    public let chuteState: ChuteState
    public let engineBurning: Bool
    public let stabilityMarginCalibers: Double
    public let steeringInput: Double
    public let heatTemperature: Double
    public let inOrbit: Bool
    public let apoapsisKm: Double
    public let periapsisKm: Double

    /// Temperature in Celsius for SFS telemetry charts.
    public var heatTempC: Double { max(0, heatTemperature - 273.15) }

    public init(
        time: Double,
        x: Double,
        y: Double,
        vx: Double,
        vy: Double,
        speed: Double,
        accelerationG: Double,
        angle: Double,
        angularVelocity: Double,
        thrust: Double,
        mass: Double,
        fuelRemaining: Double,
        activeStageIndex: Int,
        dynamicPressure: Double,
        chuteState: ChuteState,
        engineBurning: Bool,
        stabilityMarginCalibers: Double,
        steeringInput: Double = 0,
        heatTemperature: Double = 300,
        inOrbit: Bool = false,
        apoapsisKm: Double = 0,
        periapsisKm: Double = 0
    ) {
        self.time = time
        self.x = x
        self.y = y
        self.vx = vx
        self.vy = vy
        self.speed = speed
        self.accelerationG = accelerationG
        self.angle = angle
        self.angularVelocity = angularVelocity
        self.thrust = thrust
        self.mass = mass
        self.fuelRemaining = fuelRemaining
        self.activeStageIndex = activeStageIndex
        self.dynamicPressure = dynamicPressure
        self.chuteState = chuteState
        self.engineBurning = engineBurning
        self.stabilityMarginCalibers = stabilityMarginCalibers
        self.steeringInput = steeringInput
        self.heatTemperature = heatTemperature
        self.inOrbit = inOrbit
        self.apoapsisKm = apoapsisKm
        self.periapsisKm = periapsisKm
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        time = try c.decode(Double.self, forKey: .time)
        x = try c.decode(Double.self, forKey: .x)
        y = try c.decode(Double.self, forKey: .y)
        vx = try c.decode(Double.self, forKey: .vx)
        vy = try c.decode(Double.self, forKey: .vy)
        speed = try c.decode(Double.self, forKey: .speed)
        accelerationG = try c.decode(Double.self, forKey: .accelerationG)
        angle = try c.decode(Double.self, forKey: .angle)
        angularVelocity = try c.decode(Double.self, forKey: .angularVelocity)
        thrust = try c.decode(Double.self, forKey: .thrust)
        mass = try c.decode(Double.self, forKey: .mass)
        fuelRemaining = try c.decode(Double.self, forKey: .fuelRemaining)
        activeStageIndex = try c.decode(Int.self, forKey: .activeStageIndex)
        dynamicPressure = try c.decode(Double.self, forKey: .dynamicPressure)
        chuteState = try c.decode(ChuteState.self, forKey: .chuteState)
        engineBurning = try c.decode(Bool.self, forKey: .engineBurning)
        stabilityMarginCalibers = try c.decode(Double.self, forKey: .stabilityMarginCalibers)
        steeringInput = try c.decodeIfPresent(Double.self, forKey: .steeringInput) ?? 0
        heatTemperature = try c.decodeIfPresent(Double.self, forKey: .heatTemperature) ?? 300
        inOrbit = try c.decodeIfPresent(Bool.self, forKey: .inOrbit) ?? false
        apoapsisKm = try c.decodeIfPresent(Double.self, forKey: .apoapsisKm) ?? 0
        periapsisKm = try c.decodeIfPresent(Double.self, forKey: .periapsisKm) ?? 0
    }
}

public struct StaticFireSample: Codable, Hashable, Sendable {
    public let time: Double
    public let thrust: Double
    public let fuelRemaining: Double
}

public struct FlightRecord: Codable, Identifiable, Hashable, Sendable {
    public let id: UUID
    public let timestamp: Date
    public let designSnapshot: RocketDesign
    public let environment: SimulationEnvironment
    public let seed: UInt64
    public let missionId: String?
    public let outcome: FlightOutcome
    public let duration: Double
    public let maxAltitude: Double
    public let maxSpeed: Double
    public let maxAccelerationG: Double
    public let landingSpeed: Double
    public let downrangeDistance: Double
    public let telemetry: [TelemetryFrame]
    public let events: [FlightEvent]
    public let diagnosis: Diagnosis
    public let missionEvaluation: MissionEvaluation?
    public let bodyId: CelestialBodyID?
    public let maxTempC: Double
    public let dockedWithTarget: Bool
    public let milestonesEarned: [AchievedMilestone]

    public var bodyDisplayName: String {
        if let bodyId {
            return SolarSystem.sfsStandard.body(bodyId).name
        }
        return environment.body.displayName
    }

    public init(
        id: UUID = UUID(),
        timestamp: Date = Date(),
        designSnapshot: RocketDesign,
        environment: SimulationEnvironment,
        seed: UInt64,
        missionId: String?,
        outcome: FlightOutcome,
        duration: Double,
        maxAltitude: Double,
        maxSpeed: Double,
        maxAccelerationG: Double,
        landingSpeed: Double,
        downrangeDistance: Double,
        telemetry: [TelemetryFrame],
        events: [FlightEvent],
        diagnosis: Diagnosis,
        missionEvaluation: MissionEvaluation?,
        bodyId: CelestialBodyID? = nil,
        maxTempC: Double = 22.0,
        dockedWithTarget: Bool = false,
        milestonesEarned: [AchievedMilestone] = []
    ) {
        self.id = id
        self.timestamp = timestamp
        self.designSnapshot = designSnapshot
        self.environment = environment
        self.seed = seed
        self.missionId = missionId
        self.outcome = outcome
        self.duration = duration
        self.maxAltitude = maxAltitude
        self.maxSpeed = maxSpeed
        self.maxAccelerationG = maxAccelerationG
        self.landingSpeed = landingSpeed
        self.downrangeDistance = downrangeDistance
        self.telemetry = telemetry
        self.events = events
        self.diagnosis = diagnosis
        self.missionEvaluation = missionEvaluation
        self.bodyId = bodyId ?? environment.body.bodyID
        self.maxTempC = maxTempC
        self.dockedWithTarget = dockedWithTarget
        self.milestonesEarned = milestonesEarned
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(UUID.self, forKey: .id)
        timestamp = try c.decode(Date.self, forKey: .timestamp)
        designSnapshot = try c.decode(RocketDesign.self, forKey: .designSnapshot)
        environment = try c.decode(SimulationEnvironment.self, forKey: .environment)
        seed = try c.decode(UInt64.self, forKey: .seed)
        missionId = try c.decodeIfPresent(String.self, forKey: .missionId)
        outcome = try c.decode(FlightOutcome.self, forKey: .outcome)
        duration = try c.decode(Double.self, forKey: .duration)
        maxAltitude = try c.decode(Double.self, forKey: .maxAltitude)
        maxSpeed = try c.decode(Double.self, forKey: .maxSpeed)
        maxAccelerationG = try c.decode(Double.self, forKey: .maxAccelerationG)
        landingSpeed = try c.decode(Double.self, forKey: .landingSpeed)
        downrangeDistance = try c.decode(Double.self, forKey: .downrangeDistance)
        telemetry = try c.decode([TelemetryFrame].self, forKey: .telemetry)
        events = try c.decode([FlightEvent].self, forKey: .events)
        diagnosis = try c.decode(Diagnosis.self, forKey: .diagnosis)
        missionEvaluation = try c.decodeIfPresent(MissionEvaluation.self, forKey: .missionEvaluation)
        bodyId = try c.decodeIfPresent(CelestialBodyID.self, forKey: .bodyId)
        maxTempC = try c.decodeIfPresent(Double.self, forKey: .maxTempC) ?? (telemetry.map(\.heatTempC).max() ?? 22.0)
        dockedWithTarget = try c.decodeIfPresent(Bool.self, forKey: .dockedWithTarget) ?? events.contains { $0.kind == .docked }
        milestonesEarned = try c.decodeIfPresent([AchievedMilestone].self, forKey: .milestonesEarned) ?? []
    }

    public var firstAnomalyEvent: FlightEvent? {
        events.first(where: \.isAnomaly)
    }

    public var achievedOrbit: Bool {
        events.contains { $0.kind == .orbitAchieved } || milestonesEarned.contains { $0.kind == .lowOrbit || $0.kind == .highOrbit }
    }
}
