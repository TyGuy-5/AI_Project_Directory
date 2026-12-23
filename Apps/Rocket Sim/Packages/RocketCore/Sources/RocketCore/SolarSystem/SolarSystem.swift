import Foundation

public enum DifficultyMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case normal   // 1:20 SFS Standard Scale
    case hard     // 2x radii, atmospheres, and higher orbital velocities

    public var id: String { rawValue }
    public var radiusScale: Double { self == .hard ? 2.0 : 1.0 }
    public var atmosphereScale: Double { self == .hard ? 1.5 : 1.0 }
    public var displayName: String { self == .hard ? "Hard (2x)" : "Normal (1:20)" }
}

public enum CelestialBodyID: String, Codable, CaseIterable, Identifiable, Sendable {
    case sun, mercury, venus, earth, moon, mars, phobos, deimos
    case jupiter, io, europa, ganymede, callisto

    public var id: String { rawValue }
}

public struct CelestialBodySpec: Codable, Identifiable, Hashable, Sendable {
    public let id: CelestialBodyID
    public let name: String
    public let parentId: CelestialBodyID?
    /// Base radius in meters (1:20 SFS standard)
    public let baseRadius: Double
    /// Surface gravity (m/s^2)
    public let surfaceGravity: Double
    /// Sea-level atmospheric density (kg/m^3), 0 if airless
    public let baseAirDensity: Double
    /// Atmosphere ceiling in meters (30,000 m on SFS Earth)
    public let baseAtmosphereHeight: Double
    /// Exponential scale height (m)
    public let scaleHeight: Double
    /// Circular orbit radius around parent (m)
    public let orbitRadius: Double
    /// Sphere of Influence radius (m)
    public let soiRadius: Double
    /// Initial orbital phase angle (rad)
    public let initialPhase: Double
    /// RGB tint for rendering
    public let colorHex: String
    public let atmosphereHex: String?

    public func radius(for difficulty: DifficultyMode) -> Double {
        baseRadius * difficulty.radiusScale
    }

    public func atmosphereHeight(for difficulty: DifficultyMode) -> Double {
        baseAtmosphereHeight * difficulty.atmosphereScale
    }

    /// Standard gravitational parameter mu = g0 * R^2 (m^3/s^2)
    public func mu(for difficulty: DifficultyMode) -> Double {
        let r = radius(for: difficulty)
        return surfaceGravity * r * r
    }

    public func airDensity(atAltitude altitude: Double, difficulty: DifficultyMode, multiplier: Double = 1.0) -> Double {
        let maxAlt = atmosphereHeight(for: difficulty)
        guard baseAirDensity > 0, multiplier > 0, altitude < maxAlt else { return 0 }
        let clamped = max(0, altitude)
        let taper = max(0, 1.0 - pow(clamped / maxAlt, 6.0))
        return baseAirDensity * multiplier * exp(-clamped / (scaleHeight * difficulty.atmosphereScale)) * taper
    }

    /// Deterministic subtle terrain elevation (meters) around circumference
    public func terrainHeight(atAngle theta: Double) -> Double {
        // Keep launchpad zone near theta = pi/2 flat
        let padDist = abs(atan2(sin(theta - .pi / 2), cos(theta - .pi / 2)))
        if id == .earth && padDist < 0.012 { return 0 }
        let roughness: Double = (id == .moon || id == .mercury || id == .callisto) ? 140.0 : 45.0
        return max(0, roughness * (0.5 + 0.3 * sin(theta * 37.0) + 0.2 * cos(theta * 113.0)))
    }
}

public struct SolarSystem: Sendable {
    public let bodies: [CelestialBodyID: CelestialBodySpec]

    public static let sfsStandard: SolarSystem = {
        let list: [CelestialBodySpec] = [
            CelestialBodySpec(id: .sun, name: "Sun", parentId: nil, baseRadius: 3_481_700, surfaceGravity: 274.0, baseAirDensity: 0, baseAtmosphereHeight: 0, scaleHeight: 1, orbitRadius: 0, soiRadius: 1e14, initialPhase: 0, colorHex: "#FDB813", atmosphereHex: "#FF9900"),
            CelestialBodySpec(id: .mercury, name: "Mercury", parentId: .sun, baseRadius: 122_000, surfaceGravity: 3.7, baseAirDensity: 0, baseAtmosphereHeight: 0, scaleHeight: 1, orbitRadius: 2_895_000_000, soiRadius: 15_000_000, initialPhase: 0.4, colorHex: "#9A938A", atmosphereHex: nil),
            CelestialBodySpec(id: .venus, name: "Venus", parentId: .sun, baseRadius: 302_600, surfaceGravity: 8.87, baseAirDensity: 3.8, baseAtmosphereHeight: 40_000, scaleHeight: 7_200, orbitRadius: 5_410_000_000, soiRadius: 32_000_000, initialPhase: 1.8, colorHex: "#D9A86C", atmosphereHex: "#E8C688"),
            CelestialBodySpec(id: .earth, name: "Earth", parentId: .sun, baseRadius: 314_970, surfaceGravity: 9.8, baseAirDensity: 1.225, baseAtmosphereHeight: 30_000, scaleHeight: 4_800, orbitRadius: 7_480_000_000, soiRadius: 45_000_000, initialPhase: 0.0, colorHex: "#2E6F40", atmosphereHex: "#5BB8FF"),
            CelestialBodySpec(id: .moon, name: "Moon", parentId: .earth, baseRadius: 86_850, surfaceGravity: 1.62, baseAirDensity: 0, baseAtmosphereHeight: 0, scaleHeight: 1, orbitRadius: 19_220_000, soiRadius: 3_300_000, initialPhase: 0.65, colorHex: "#A6A8AC", atmosphereHex: nil),
            CelestialBodySpec(id: .mars, name: "Mars", parentId: .sun, baseRadius: 169_450, surfaceGravity: 3.72, baseAirDensity: 0.045, baseAtmosphereHeight: 20_000, scaleHeight: 5_500, orbitRadius: 11_395_000_000, soiRadius: 30_000_000, initialPhase: 0.9, colorHex: "#B5553A", atmosphereHex: "#D97F5E"),
            CelestialBodySpec(id: .phobos, name: "Phobos", parentId: .mars, baseRadius: 4_500, surfaceGravity: 0.05, baseAirDensity: 0, baseAtmosphereHeight: 0, scaleHeight: 1, orbitRadius: 938_000, soiRadius: 120_000, initialPhase: 0.2, colorHex: "#8C8078", atmosphereHex: nil),
            CelestialBodySpec(id: .deimos, name: "Deimos", parentId: .mars, baseRadius: 2_800, surfaceGravity: 0.03, baseAirDensity: 0, baseAtmosphereHeight: 0, scaleHeight: 1, orbitRadius: 2_346_000, soiRadius: 90_000, initialPhase: 2.1, colorHex: "#7A7068", atmosphereHex: nil),
            CelestialBodySpec(id: .jupiter, name: "Jupiter", parentId: .sun, baseRadius: 3_495_500, surfaceGravity: 24.79, baseAirDensity: 2.4, baseAtmosphereHeight: 80_000, scaleHeight: 14_000, orbitRadius: 38_925_000_000, soiRadius: 240_000_000, initialPhase: 2.8, colorHex: "#C99A6B", atmosphereHex: "#DFB88C"),
            CelestialBodySpec(id: .io, name: "Io", parentId: .jupiter, baseRadius: 91_050, surfaceGravity: 1.796, baseAirDensity: 0, baseAtmosphereHeight: 0, scaleHeight: 1, orbitRadius: 21_085_000, soiRadius: 1_800_000, initialPhase: 0.3, colorHex: "#E3C956", atmosphereHex: nil),
            CelestialBodySpec(id: .europa, name: "Europa", parentId: .jupiter, baseRadius: 78_050, surfaceGravity: 1.315, baseAirDensity: 0, baseAtmosphereHeight: 0, scaleHeight: 1, orbitRadius: 33_550_000, soiRadius: 1_900_000, initialPhase: 1.5, colorHex: "#C9D3DC", atmosphereHex: nil),
            CelestialBodySpec(id: .ganymede, name: "Ganymede", parentId: .jupiter, baseRadius: 131_550, surfaceGravity: 1.428, baseAirDensity: 0, baseAtmosphereHeight: 0, scaleHeight: 1, orbitRadius: 53_520_000, soiRadius: 3_100_000, initialPhase: 3.2, colorHex: "#958E84", atmosphereHex: nil),
            CelestialBodySpec(id: .callisto, name: "Callisto", parentId: .jupiter, baseRadius: 120_500, surfaceGravity: 1.235, baseAirDensity: 0, baseAtmosphereHeight: 0, scaleHeight: 1, orbitRadius: 94_135_000, soiRadius: 3_400_000, initialPhase: 4.9, colorHex: "#6D6760", atmosphereHex: nil)
        ]
        return SolarSystem(bodies: Dictionary(uniqueKeysWithValues: list.map { ($0.id, $0) }))
    }()

    public func body(_ id: CelestialBodyID) -> CelestialBodySpec {
        bodies[id] ?? bodies[.earth]!
    }

    public func satellites(of parentId: CelestialBodyID) -> [CelestialBodySpec] {
        bodies.values.filter { $0.parentId == parentId }.sorted { $0.orbitRadius < $1.orbitRadius }
    }

    /// Computes child body's (x, y) and (vx, vy) relative to its parent at world time t
    public func bodyState(id: CelestialBodyID, at time: Double, difficulty: DifficultyMode) -> (x: Double, y: Double, vx: Double, vy: Double) {
        let spec = body(id)
        guard let parentId = spec.parentId, spec.orbitRadius > 0 else { return (0, 0, 0, 0) }
        let parentMu = body(parentId).mu(for: difficulty)
        let r = spec.orbitRadius * difficulty.radiusScale
        let omega = sqrt(parentMu / (r * r * r))
        let angle = spec.initialPhase + omega * time
        let speed = omega * r
        return (r * cos(angle), r * sin(angle), -speed * sin(angle), speed * cos(angle))
    }
}

public struct OrbitSolution: Codable, Hashable, Sendable {
    public let semiMajorAxis: Double
    public let eccentricity: Double
    public let argumentOfPeriapsis: Double
    public let trueAnomaly: Double
    public let angularMomentum: Double
    public let apoapsisRadius: Double
    public let periapsisRadius: Double
    public let apoapsisAltitude: Double
    public let periapsisAltitude: Double
    public let period: Double?
    public let isEscape: Bool
    public let isStableOrbit: Bool
    public let isProgradeCCW: Bool

    /// Returns a 2D point on the conic at true anomaly nu (body-centered meters)
    public func point(atTrueAnomaly nu: Double) -> (x: Double, y: Double) {
        let p = (angularMomentum * angularMomentum) > 1e-6
            ? semiMajorAxis * (1.0 - eccentricity * eccentricity)
            : 0
        let denom = max(1e-5, 1.0 + eccentricity * cos(nu))
        let r = abs(p) / denom
        let theta = argumentOfPeriapsis + nu
        return (r * cos(theta), r * sin(theta))
    }
}

public struct TransferPlan: Codable, Hashable, Sendable {
    public let targetName: String
    public let transferWindowAngleRad: Double
    public let currentPhaseAngleRad: Double
    public let burn1DeltaV: Double
    public let burn2DeltaV: Double
    public let transferDurationSec: Double
    public let isInWindow: Bool
}

public enum OrbitMechanics {
    public static func solve(
        px: Double, py: Double,
        vx: Double, vy: Double,
        body: CelestialBodySpec,
        difficulty: DifficultyMode
    ) -> OrbitSolution {
        let mu = body.mu(for: difficulty)
        let bodyR = body.radius(for: difficulty)
        let atmoH = body.atmosphereHeight(for: difficulty)

        let r = max(1.0, hypot(px, py))
        let v2 = vx * vx + vy * vy
        let h = px * vy - py * vx // > 0 is CCW
        let energy = 0.5 * v2 - mu / r

        // Nearly vertical suborbital fallback
        if abs(h) < 1e-2 {
            let a = abs(energy) > 1e-9 ? -mu / (2.0 * energy) : r
            let rAp = energy < 0 ? max(r, 2.0 * a) : .infinity
            return OrbitSolution(
                semiMajorAxis: a,
                eccentricity: 1.0,
                argumentOfPeriapsis: atan2(py, px) + .pi,
                trueAnomaly: .pi,
                angularMomentum: h,
                apoapsisRadius: rAp,
                periapsisRadius: 0,
                apoapsisAltitude: rAp - bodyR,
                periapsisAltitude: -bodyR,
                period: nil,
                isEscape: energy >= 0,
                isStableOrbit: false,
                isProgradeCCW: true
            )
        }

        let ex = (vy * h) / mu - px / r
        let ey = (-vx * h) / mu - py / r
        let e = hypot(ex, ey)
        let omega = atan2(ey, ex)
        let p = (h * h) / mu
        let a = abs(energy) > 1e-9 ? -mu / (2.0 * energy) : 1e12

        let rPer = p / (1.0 + e)
        let isEscape = e >= 1.0 || energy >= 0
        let rAp = isEscape ? .infinity : p / max(1e-6, 1.0 - e)

        let theta = atan2(py, px)
        let nu = normalizeAngle(theta - omega)
        let period: Double? = (!isEscape && a > 0) ? (2.0 * .pi * sqrt((a * a * a) / mu)) : nil
        let stable = !isEscape && (rPer - bodyR) > max(1000.0, atmoH)

        return OrbitSolution(
            semiMajorAxis: a,
            eccentricity: e,
            argumentOfPeriapsis: omega,
            trueAnomaly: nu,
            angularMomentum: h,
            apoapsisRadius: rAp,
            periapsisRadius: rPer,
            apoapsisAltitude: rAp - bodyR,
            periapsisAltitude: rPer - bodyR,
            period: period,
            isEscape: isEscape,
            isStableOrbit: stable,
            isProgradeCCW: h >= 0
        )
    }

    /// Circular orbital velocity sqrt(mu / r)
    public static func circularVelocity(radius: Double, mu: Double) -> Double {
        sqrt(mu / max(1.0, radius))
    }

    /// Hohmann Transfer Window + delta-v computation between two circular/near-circular orbits around same parent
    public static func computeHohmannTransfer(
        chaserPos: (x: Double, y: Double),
        targetPos: (x: Double, y: Double),
        targetName: String,
        mu: Double
    ) -> TransferPlan {
        let r1 = max(1.0, hypot(chaserPos.x, chaserPos.y))
        let r2 = max(1.0, hypot(targetPos.x, targetPos.y))
        let aTransfer = 0.5 * (r1 + r2)
        let tTransfer = .pi * sqrt((aTransfer * aTransfer * aTransfer) / mu)

        let v1 = sqrt(mu / r1)
        let v2 = sqrt(mu / r2)
        let vTransfer1 = sqrt(max(0, mu * (2.0 / r1 - 1.0 / aTransfer)))
        let vTransfer2 = sqrt(max(0, mu * (2.0 / r2 - 1.0 / aTransfer)))

        let dv1 = vTransfer1 - v1
        let dv2 = v2 - vTransfer2

        // Target angular velocity
        let omega2 = sqrt(mu / (r2 * r2 * r2))
        let targetSweep = omega2 * tTransfer
        let requiredPhase = normalizeAngle(.pi - targetSweep)

        let chaserAngle = atan2(chaserPos.y, chaserPos.x)
        let targetAngle = atan2(targetPos.y, targetPos.x)
        let currentPhase = normalizeAngle(targetAngle - chaserAngle)
        let phaseDiff = abs(normalizeAngle(currentPhase - requiredPhase))

        return TransferPlan(
            targetName: targetName,
            transferWindowAngleRad: requiredPhase,
            currentPhaseAngleRad: currentPhase,
            burn1DeltaV: dv1,
            burn2DeltaV: dv2,
            transferDurationSec: tTransfer,
            isInWindow: phaseDiff < 0.08 // within ~4.5 degrees
        )
    }

    /// Analytical Keplerian propagation for drift-free Rail Timewarp in space
    public static func propagateKepler(
        px: Double, py: Double,
        vx: Double, vy: Double,
        dt: Double,
        body: CelestialBodySpec,
        difficulty: DifficultyMode
    ) -> (px: Double, py: Double, vx: Double, vy: Double)? {
        let orbit = solve(px: px, py: py, vx: vx, vy: vy, body: body, difficulty: difficulty)
        guard !orbit.isEscape, orbit.eccentricity < 0.99, orbit.semiMajorAxis > 0 else { return nil }

        let mu = body.mu(for: difficulty)
        let a = orbit.semiMajorAxis
        let e = orbit.eccentricity
        let dir = orbit.isProgradeCCW ? 1.0 : -1.0

        // Current eccentric anomaly E0
        let cosNu = cos(orbit.trueAnomaly)
        let sinNu = sin(orbit.trueAnomaly)
        let E0 = atan2(sqrt(1.0 - e * e) * sinNu, e + cosNu)
        let M0 = E0 - e * sin(E0)
        let n = sqrt(mu / (a * a * a))
        let M1 = normalizeAngle(M0 + dir * n * dt)

        // Solve Kepler's equation M1 = E - e sin(E) via Newton-Raphson
        var E = M1
        for _ in 0..<8 {
            let f = E - e * sin(E) - M1
            let fp = 1.0 - e * cos(E)
            E -= f / max(1e-9, fp)
        }

        let cosE = cos(E)
        let sinE = sin(E)
        let r = a * (1.0 - e * cosE)
        let xOrb = a * (cosE - e)
        let yOrb = a * sqrt(1.0 - e * e) * sinE

        let factor = sqrt(mu * a) / max(1.0, r)
        let vxOrb = -factor * sinE * dir
        let vyOrb = factor * sqrt(1.0 - e * e) * cosE * dir

        let cosW = cos(orbit.argumentOfPeriapsis)
        let sinW = sin(orbit.argumentOfPeriapsis)

        let newPx = xOrb * cosW - yOrb * sinW
        let newPy = xOrb * sinW + yOrb * cosW
        let newVx = vxOrb * cosW - vyOrb * sinW
        let newVy = vxOrb * sinW + vyOrb * cosW
        return (newPx, newPy, newVx, newVy)
    }

    public static func normalizeAngle(_ angle: Double) -> Double {
        var a = angle.truncatingRemainder(dividingBy: 2.0 * .pi)
        if a > .pi { a -= 2.0 * .pi }
        if a < -.pi { a += 2.0 * .pi }
        return a
    }
}
