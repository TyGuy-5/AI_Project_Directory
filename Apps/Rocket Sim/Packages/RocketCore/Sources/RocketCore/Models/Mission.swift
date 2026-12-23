import Foundation

public struct Mission: Codable, Identifiable, Hashable, Sendable {
    public enum Difficulty: String, Codable, Sendable {
        case easy, medium, hard, expert, orbital
    }

    public let id: String
    public let title: String
    public let difficulty: Difficulty
    public let summary: String
    public let body: CelestialBody
    public let bodyId: CelestialBodyID
    public let windSpeed: Double
    public let minApogee: Double
    public let maxApogee: Double?
    public let requireSafeLanding: Bool
    public let maxLandingSpeed: Double?
    public let requireStaging: Bool
    public let requireManualCutoff: Bool
    public let maxBudget: Int?
    public let maxWetMass: Double?
    // SFS-inspired mission options
    public let orbitalMode: Bool
    public let requireOrbit: Bool
    public let minPeriapsis: Double?
    public let forbidParachute: Bool
    public let requireDocking: Bool
    public let requireReentrySurvival: Bool
    public let requireMoonLanding: Bool

    public init(
        id: String,
        title: String,
        difficulty: Difficulty,
        summary: String,
        body: CelestialBody,
        bodyId: CelestialBodyID? = nil,
        windSpeed: Double,
        minApogee: Double,
        maxApogee: Double? = nil,
        requireSafeLanding: Bool = false,
        maxLandingSpeed: Double? = nil,
        requireStaging: Bool = false,
        requireManualCutoff: Bool = false,
        maxBudget: Int? = nil,
        maxWetMass: Double? = nil,
        orbitalMode: Bool = false,
        requireOrbit: Bool = false,
        minPeriapsis: Double? = nil,
        forbidParachute: Bool = false,
        requireDocking: Bool = false,
        requireReentrySurvival: Bool = false,
        requireMoonLanding: Bool = false
    ) {
        self.id = id
        self.title = title
        self.difficulty = difficulty
        self.summary = summary
        self.body = body
        self.bodyId = bodyId ?? body.bodyID
        self.windSpeed = windSpeed
        self.minApogee = minApogee
        self.maxApogee = maxApogee
        self.requireSafeLanding = requireSafeLanding
        self.maxLandingSpeed = maxLandingSpeed
        self.requireStaging = requireStaging
        self.requireManualCutoff = requireManualCutoff
        self.maxBudget = maxBudget
        self.maxWetMass = maxWetMass
        self.orbitalMode = orbitalMode
        self.requireOrbit = requireOrbit
        self.minPeriapsis = minPeriapsis
        self.forbidParachute = forbidParachute
        self.requireDocking = requireDocking
        self.requireReentrySurvival = requireReentrySurvival
        self.requireMoonLanding = requireMoonLanding
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        title = try c.decode(String.self, forKey: .title)
        difficulty = try c.decode(Difficulty.self, forKey: .difficulty)
        summary = try c.decode(String.self, forKey: .summary)
        let decodedBodyId = try c.decodeIfPresent(CelestialBodyID.self, forKey: .bodyId)
        let decodedBody = try c.decodeIfPresent(CelestialBody.self, forKey: .body)
        if let decodedBodyId {
            bodyId = decodedBodyId
            switch decodedBodyId {
            case .moon: body = .moon
            case .mars: body = .mars
            default: body = decodedBody ?? .earth
            }
        } else if let decodedBody {
            body = decodedBody
            bodyId = decodedBody.bodyID
        } else {
            body = .earth
            bodyId = .earth
        }
        windSpeed = try c.decodeIfPresent(Double.self, forKey: .windSpeed) ?? 0
        minApogee = try c.decodeIfPresent(Double.self, forKey: .minApogee) ?? 0
        maxApogee = try c.decodeIfPresent(Double.self, forKey: .maxApogee)
        requireSafeLanding = try c.decodeIfPresent(Bool.self, forKey: .requireSafeLanding) ?? false
        maxLandingSpeed = try c.decodeIfPresent(Double.self, forKey: .maxLandingSpeed)
        requireStaging = try c.decodeIfPresent(Bool.self, forKey: .requireStaging) ?? false
        requireManualCutoff = try c.decodeIfPresent(Bool.self, forKey: .requireManualCutoff) ?? false
        maxBudget = try c.decodeIfPresent(Int.self, forKey: .maxBudget)
        maxWetMass = try c.decodeIfPresent(Double.self, forKey: .maxWetMass)
        orbitalMode = try c.decodeIfPresent(Bool.self, forKey: .orbitalMode) ?? false
        requireOrbit = try c.decodeIfPresent(Bool.self, forKey: .requireOrbit) ?? false
        minPeriapsis = try c.decodeIfPresent(Double.self, forKey: .minPeriapsis)
        forbidParachute = try c.decodeIfPresent(Bool.self, forKey: .forbidParachute) ?? false
        requireDocking = try c.decodeIfPresent(Bool.self, forKey: .requireDocking) ?? false
        requireReentrySurvival = try c.decodeIfPresent(Bool.self, forKey: .requireReentrySurvival) ?? false
        requireMoonLanding = try c.decodeIfPresent(Bool.self, forKey: .requireMoonLanding) ?? false
    }

    public var environment: SimulationEnvironment {
        SimulationEnvironment(
            body: body,
            windSpeed: windSpeed,
            airDensityMultiplier: 1.0,
            randomFailuresEnabled: false,
            orbitalMode: orbitalMode
        )
    }

    public func evaluate(record: FlightRecord, stats: RocketStats) -> MissionEvaluation {
        var checks: [MissionCheck] = []

        if let maxBudget {
            checks.append(MissionCheck(
                label: "Budget ≤ $\(maxBudget)",
                passed: stats.totalCost <= maxBudget,
                actual: "$\(stats.totalCost)"
            ))
        }

        if let maxWetMass {
            checks.append(MissionCheck(
                label: "Launch Mass ≤ \(Int(maxWetMass)) kg",
                passed: stats.wetMass <= maxWetMass,
                actual: "\(Int(stats.wetMass)) kg"
            ))
        }

        if let maxApogee {
            let inWindow = record.maxAltitude >= minApogee && record.maxAltitude <= maxApogee
            checks.append(MissionCheck(
                label: "Apogee \(Int(minApogee))–\(Int(maxApogee)) m",
                passed: inWindow,
                actual: "\(Int(record.maxAltitude)) m"
            ))
        } else if minApogee > 0 {
            checks.append(MissionCheck(
                label: "Apogee ≥ \(Int(minApogee)) m",
                passed: record.maxAltitude >= minApogee,
                actual: "\(Int(record.maxAltitude)) m"
            ))
        }

        if requireOrbit {
            let inOrbit = record.achievedOrbit
            let targetText = minPeriapsis.map { "Periapsis > \(Int($0 / 1000)) km" } ?? "Stable Orbit"
            checks.append(MissionCheck(
                label: "Achieve Orbit (\(targetText))",
                passed: inOrbit,
                actual: inOrbit ? "Orbit Achieved" : "Suborbital"
            ))
        }

        if requireStaging {
            let staged = record.events.contains { $0.kind == .stageSeparated }
            checks.append(MissionCheck(
                label: "Separate a stage in flight",
                passed: staged,
                actual: staged ? "Staged" : "No separation"
            ))
        }

        if requireManualCutoff {
            let cut = record.events.contains { $0.kind == .manualEngineCutoff }
            checks.append(MissionCheck(
                label: "Manual engine cutoff (MECO)",
                passed: cut,
                actual: cut ? "MECO executed" : "Burned to depletion"
            ))
        }

        if forbidParachute {
            let usedChute = record.events.contains { $0.kind == .chuteDeployed }
            checks.append(MissionCheck(
                label: "Powered landing (no chute)",
                passed: !usedChute,
                actual: usedChute ? "Chute deployed" : "Propulsive only"
            ))
        }

        if requireDocking {
            checks.append(MissionCheck(
                label: "Dock with Orbital Station",
                passed: record.dockedWithTarget,
                actual: record.dockedWithTarget ? "Docked" : "Not Docked"
            ))
        }

        if requireReentrySurvival {
            let ok = record.milestonesEarned.contains { $0.kind == .survivedReentry }
            checks.append(MissionCheck(
                label: "Survive Reentry Plasma",
                passed: ok,
                actual: String(format: "%.0f °C", record.maxTempC)
            ))
        }

        if requireMoonLanding {
            let ok = record.milestonesEarned.contains { $0.bodyId == .moon && $0.kind == .landedSafely }
            checks.append(MissionCheck(
                label: "Land Safely on Moon",
                passed: ok,
                actual: ok ? "Landed" : "Pending"
            ))
        }

        if requireSafeLanding {
            let limit = maxLandingSpeed ?? 12.0
            let landedSafely = record.outcome == .landedSafely && record.landingSpeed <= limit
            checks.append(MissionCheck(
                label: "Touchdown ≤ \(Int(limit)) m/s",
                passed: landedSafely,
                actual: String(format: "%.1f m/s", record.landingSpeed)
            ))
        }

        return MissionEvaluation(missionId: id, passed: checks.allSatisfy(\.passed), checks: checks)
    }
}

public struct MissionCheck: Codable, Identifiable, Hashable, Sendable {
    public var id: String { label }
    public let label: String
    public let passed: Bool
    public let actual: String
}

public struct MissionEvaluation: Codable, Hashable, Sendable {
    public let missionId: String
    public let passed: Bool
    public let checks: [MissionCheck]
}
