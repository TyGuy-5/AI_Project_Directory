import Foundation

public enum GameMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case sandbox   = "Sandbox"
    case challenge = "Challenge"
    case career    = "Career"

    public var id: String { rawValue }
}

public struct CheatSettings: Codable, Hashable, Sendable {
    public var infiniteBuildArea: Bool = false
    public var infiniteFuel: Bool = false
    public var noAtmosphericDrag: Bool = false
    public var noGravity: Bool = false
    public var noCollisionDamage: Bool = false
    public var noHeatDamage: Bool = false
    public var noBurnMarks: Bool = false
    public var partClipping: Bool = false

    public var anyActive: Bool {
        infiniteBuildArea || infiniteFuel || noAtmosphericDrag || noGravity ||
        noCollisionDamage || noHeatDamage || noBurnMarks || partClipping
    }

    public init() {}
}

public enum MilestoneKind: String, Codable, Hashable, Sendable {
    case reachedLowerAtmosphere = "Reached Lower Atmosphere (5 km)"
    case reachedUpperAtmosphere = "Reached Upper Atmosphere (15 km)"
    case enteredSpace           = "Entered Space (>30 km)"
    case lowOrbit               = "Entered Low Orbit"
    case highOrbit              = "Entered High Orbit"
    case moonEncounter          = "Entered Lunar SOI"
    case dockedInOrbit          = "Completed Orbital Docking"
    case survivedReentry        = "Survived Atmospheric Reentry"
    case landedSafely           = "Landed Safely"
    case returnedToEarth        = "Returned Safely to Earth"
}

public struct AchievedMilestone: Codable, Identifiable, Hashable, Sendable {
    public var id: String { "\(bodyId.rawValue)_\(kind.rawValue)" }
    public let bodyId: CelestialBodyID
    public let kind: MilestoneKind
    public let achievedAt: Date

    public init(bodyId: CelestialBodyID, kind: MilestoneKind, achievedAt: Date = Date()) {
        self.bodyId = bodyId
        self.kind = kind
        self.achievedAt = achievedAt
    }
}

/// Persistent spacecraft, space station, lander, or debris orbiting in a World
public struct WorldVessel: Codable, Identifiable, Hashable, Sendable {
    public var id: UUID
    public var name: String
    public var bodyId: CelestialBodyID
    public var px: Double
    public var py: Double
    public var vx: Double
    public var vy: Double
    public var angle: Double
    public var hasDockingPort: Bool
    public var isDebris: Bool
    public var design: RocketDesign

    public init(
        id: UUID = UUID(),
        name: String,
        bodyId: CelestialBodyID,
        px: Double,
        py: Double,
        vx: Double,
        vy: Double,
        angle: Double = 0,
        hasDockingPort: Bool,
        isDebris: Bool,
        design: RocketDesign
    ) {
        self.id = id
        self.name = name
        self.bodyId = bodyId
        self.px = px
        self.py = py
        self.vx = vx
        self.vy = vy
        self.angle = angle
        self.hasDockingPort = hasDockingPort
        self.isDebris = isDebris
        self.design = design
    }

    public static func defaultApogeeStation(difficulty: DifficultyMode = .normal) -> WorldVessel {
        let earth = SolarSystem.sfsStandard.body(.earth)
        let r = earth.radius(for: difficulty) + 120_000.0
        let v = OrbitMechanics.circularVelocity(radius: r, mu: earth.mu(for: difficulty))
        // Place ~28 degrees ahead of launchpad (launchpad is at +Y, pi/2)
        let theta = .pi / 2.0 + 0.49
        return WorldVessel(
            id: UUID(),
            name: "Apogee Orbital Station",
            bodyId: .earth,
            px: r * cos(theta),
            py: r * sin(theta),
            vx: -v * sin(theta),
            vy: v * cos(theta),
            angle: 0,
            hasDockingPort: true,
            isDebris: false,
            design: RocketDesign(name: "Apogee Orbital Station", parts: [
                PlacedPart(partId: "docking_port", gridY: 0),
                PlacedPart(partId: "probe_core", gridY: 1),
                PlacedPart(partId: "solar_panel", gridX: -3, gridY: 2, preDeployed: true),
                PlacedPart(partId: "solar_panel", gridX: 3, gridY: 2, preDeployed: true),
                PlacedPart(partId: "tank_6x4", gridY: 3),
                PlacedPart(partId: "docking_port", gridY: 9)
            ])
        )
    }
}

public struct QuicksaveSlot: Codable, Identifiable, Hashable, Sendable {
    public let id: UUID
    public let label: String
    public let savedAt: Date
    public let worldTime: Double
    public let bodyId: CelestialBodyID
    public let px: Double
    public let py: Double
    public let vx: Double
    public let vy: Double
    public let angle: Double
    public let angularVelocity: Double
    public let activeStageIndex: Int
    public let stageFuelRemaining: [Double]
    public let throttle: Double
    public let engineOn: Bool
    public let rcsOn: Bool

    public init(
        id: UUID = UUID(),
        label: String,
        savedAt: Date = Date(),
        worldTime: Double,
        bodyId: CelestialBodyID,
        px: Double,
        py: Double,
        vx: Double,
        vy: Double,
        angle: Double,
        angularVelocity: Double,
        activeStageIndex: Int,
        stageFuelRemaining: [Double],
        throttle: Double,
        engineOn: Bool,
        rcsOn: Bool
    ) {
        self.id = id
        self.label = label
        self.savedAt = savedAt
        self.worldTime = worldTime
        self.bodyId = bodyId
        self.px = px
        self.py = py
        self.vx = vx
        self.vy = vy
        self.angle = angle
        self.angularVelocity = angularVelocity
        self.activeStageIndex = activeStageIndex
        self.stageFuelRemaining = stageFuelRemaining
        self.throttle = throttle
        self.engineOn = engineOn
        self.rcsOn = rcsOn
    }
}
