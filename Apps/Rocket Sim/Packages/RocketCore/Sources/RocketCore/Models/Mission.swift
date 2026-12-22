import Foundation

public struct Mission: Codable, Identifiable, Hashable, Sendable {
    public enum Difficulty: String, Codable, Sendable {
        case easy, medium, hard, expert
    }

    public let id: String
    public let title: String
    public let difficulty: Difficulty
    public let summary: String
    public let body: CelestialBody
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

    public init(
        id: String,
        title: String,
        difficulty: Difficulty,
        summary: String,
        body: CelestialBody,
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
        forbidParachute: Bool = false
    ) {
        self.id = id
        self.title = title
        self.difficulty = difficulty
        self.summary = summary
        self.body = body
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
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        title = try c.decode(String.self, forKey: .title)
        difficulty = try c.decode(Difficulty.self, forKey: .difficulty)
        summary = try c.decode(String.self, forKey: .summary)
        body = try c.decode(CelestialBody.self, forKey: .body)
        windSpeed = try c.decode(Double.self, forKey: .windSpeed)
        minApogee = try c.decode(Double.self, forKey: .minApogee)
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
