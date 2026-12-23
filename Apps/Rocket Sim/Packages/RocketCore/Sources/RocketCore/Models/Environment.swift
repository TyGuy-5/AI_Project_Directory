import Foundation

public enum CelestialBody: String, Codable, CaseIterable, Identifiable, Sendable {
    case earth
    case mars
    case moon

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .earth: return "Earth"
        case .mars: return "Mars"
        case .moon: return "Moon"
        }
    }

    /// Surface gravity (m/s^2)
    public var gravity: Double {
        switch self {
        case .earth: return 9.80665
        case .mars: return 3.721
        case .moon: return 1.62
        }
    }

    /// Sea-level atmospheric density (kg/m^3)
    public var baseAirDensity: Double {
        switch self {
        case .earth: return 1.225
        case .mars: return 0.020
        case .moon: return 0.0
        }
    }

    /// Atmospheric scale height (meters)
    public var scaleHeight: Double {
        switch self {
        case .earth: return 8500.0
        case .mars: return 11100.0
        case .moon: return 1.0
        }
    }

    /// SFS-scaled planet radius (meters) so orbital flight is achievable in minutes.
    public var planetRadius: Double {
        switch self {
        case .earth: return 315_000.0
        case .mars: return 200_000.0
        case .moon: return 100_000.0
        }
    }

    /// Effective atmosphere / Karman cutoff altitude for orbital classification (meters).
    public var atmosphereTop: Double {
        switch self {
        case .earth: return 35_000.0
        case .mars: return 25_000.0
        case .moon: return 0.0
        }
    }

    /// Standard gravitational parameter mu = g0 * R^2 (m^3/s^2).
    public var mu: Double {
        gravity * planetRadius * planetRadius
    }

    public var bodyID: CelestialBodyID {
        switch self {
        case .earth: return .earth
        case .mars: return .mars
        case .moon: return .moon
        }
    }
}

public struct SimulationEnvironment: Codable, Hashable, Sendable {
    public var body: CelestialBody
    /// Horizontal wind speed in m/s (+ blows right, - blows left).
    public var windSpeed: Double
    /// Multiplier applied to body's base air density (0.0 ... 2.0).
    public var airDensityMultiplier: Double
    /// Enables deterministic seeded part failures (flameout, chute jam, decoupler hang).
    public var randomFailuresEnabled: Bool
    /// Enables curved-planet central-gravity orbital mechanics (Spaceflight Simulator style).
    public var orbitalMode: Bool

    public init(
        body: CelestialBody = .earth,
        windSpeed: Double = 3.0,
        airDensityMultiplier: Double = 1.0,
        randomFailuresEnabled: Bool = false,
        orbitalMode: Bool = false
    ) {
        self.body = body
        self.windSpeed = windSpeed
        self.airDensityMultiplier = airDensityMultiplier
        self.randomFailuresEnabled = randomFailuresEnabled
        self.orbitalMode = orbitalMode
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        body = try c.decode(CelestialBody.self, forKey: .body)
        windSpeed = try c.decode(Double.self, forKey: .windSpeed)
        airDensityMultiplier = try c.decode(Double.self, forKey: .airDensityMultiplier)
        randomFailuresEnabled = try c.decode(Bool.self, forKey: .randomFailuresEnabled)
        orbitalMode = try c.decodeIfPresent(Bool.self, forKey: .orbitalMode) ?? false
    }

    public func airDensity(atAltitude altitude: Double) -> Double {
        guard body.baseAirDensity > 0, airDensityMultiplier > 0 else { return 0 }
        let clampedAlt = max(0, altitude)
        if orbitalMode && clampedAlt > body.atmosphereTop {
            return 0
        }
        return body.baseAirDensity * airDensityMultiplier * exp(-clampedAlt / body.scaleHeight)
    }

    public static let earthDefault = SimulationEnvironment(body: .earth, windSpeed: 2.0, airDensityMultiplier: 1.0, randomFailuresEnabled: false)
    public static let earthOrbital = SimulationEnvironment(body: .earth, windSpeed: 1.0, airDensityMultiplier: 1.0, randomFailuresEnabled: false, orbitalMode: true)
    public static let earthCalm = SimulationEnvironment(body: .earth, windSpeed: 0.0, airDensityMultiplier: 1.0, randomFailuresEnabled: false)
    public static let marsDefault = SimulationEnvironment(body: .mars, windSpeed: 4.0, airDensityMultiplier: 1.0, randomFailuresEnabled: false)
    public static let moonDefault = SimulationEnvironment(body: .moon, windSpeed: 0.0, airDensityMultiplier: 1.0, randomFailuresEnabled: false)
}
