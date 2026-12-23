import Foundation

public struct PlacedPart: Codable, Identifiable, Hashable, Sendable {
    public var id: UUID
    public var partId: String
    /// Used for fins and RCS blocks (2, 3, or 4). Ignored (1) for inline stack parts.
    public var symmetry: Int
    /// Optional 3D builder offset in meters relative to the stacked centerline position.
    public var offsetX: Double
    public var offsetY: Double
    public var offsetZ: Double
    /// 2D Build Grid coordinates (gridX = 0 is centerline; gridY increases downward from nose).
    public var gridX: Int
    public var gridY: Int
    /// Rotation in 90-degree increments (0, 90, 180, 270).
    public var rotationDeg: Int
    /// Pre-flight fuel percentage (0.0 ... 1.0).
    public var fuelFillPercent: Double
    /// Visual skin texture.
    public var skin: PartSkin
    /// Pre-flight deploy toggle (landing legs / solar panels).
    public var preDeployed: Bool
    /// Pre-flight engine armed state.
    public var engineEnabled: Bool
    /// Optional explicit stage assignment (nil = auto-assigned by decouplers).
    public var stageGroup: Int?

    public var hasCustomOffset: Bool {
        abs(offsetX) > 0.0001 || abs(offsetY) > 0.0001 || abs(offsetZ) > 0.0001
    }

    public init(
        id: UUID = UUID(),
        partId: String,
        symmetry: Int = 1,
        offsetX: Double = 0,
        offsetY: Double = 0,
        offsetZ: Double = 0,
        gridX: Int = 0,
        gridY: Int = 0,
        rotationDeg: Int = 0,
        fuelFillPercent: Double = 1.0,
        skin: PartSkin = .standard,
        preDeployed: Bool = false,
        engineEnabled: Bool = true,
        stageGroup: Int? = nil
    ) {
        self.id = id
        self.partId = partId
        self.symmetry = max(1, min(4, symmetry))
        self.offsetX = offsetX
        self.offsetY = offsetY
        self.offsetZ = offsetZ
        self.gridX = gridX
        self.gridY = gridY
        self.rotationDeg = rotationDeg
        self.fuelFillPercent = max(0, min(1, fuelFillPercent))
        self.skin = skin
        self.preDeployed = preDeployed
        self.engineEnabled = engineEnabled
        self.stageGroup = stageGroup
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.id = try container.decode(UUID.self, forKey: .id)
        self.partId = try container.decode(String.self, forKey: .partId)
        let rawSym = try container.decodeIfPresent(Int.self, forKey: .symmetry) ?? 1
        self.symmetry = max(1, min(4, rawSym))
        self.offsetX = try container.decodeIfPresent(Double.self, forKey: .offsetX) ?? 0
        self.offsetY = try container.decodeIfPresent(Double.self, forKey: .offsetY) ?? 0
        self.offsetZ = try container.decodeIfPresent(Double.self, forKey: .offsetZ) ?? 0
        self.gridX = try container.decodeIfPresent(Int.self, forKey: .gridX) ?? 0
        self.gridY = try container.decodeIfPresent(Int.self, forKey: .gridY) ?? 0
        self.rotationDeg = try container.decodeIfPresent(Int.self, forKey: .rotationDeg) ?? 0
        self.fuelFillPercent = max(0, min(1, try container.decodeIfPresent(Double.self, forKey: .fuelFillPercent) ?? 1.0))
        self.skin = try container.decodeIfPresent(PartSkin.self, forKey: .skin) ?? .standard
        self.preDeployed = try container.decodeIfPresent(Bool.self, forKey: .preDeployed) ?? false
        self.engineEnabled = try container.decodeIfPresent(Bool.self, forKey: .engineEnabled) ?? true
        self.stageGroup = try container.decodeIfPresent(Int.self, forKey: .stageGroup)
    }
}

public struct RocketDesign: Codable, Identifiable, Hashable, Sendable {
    public var id: UUID
    public var name: String
    /// Ordered from top (nose = index 0) to bottom (engine = last index).
    public var parts: [PlacedPart]
    public var createdAt: Date

    public init(
        id: UUID = UUID(),
        name: String,
        parts: [PlacedPart],
        createdAt: Date = Date()
    ) {
        self.id = id
        self.name = name
        self.parts = parts
        self.createdAt = createdAt
    }

    public static var starterHopper: RocketDesign {
        RocketDesign(
            name: "Starter Hopper",
            parts: [
                PlacedPart(partId: "nose_ogive", gridY: 0),
                PlacedPart(partId: "chute_mk1", gridY: 3),
                PlacedPart(partId: "tank_small", gridY: 4),
                PlacedPart(partId: "fin_small", symmetry: 4, gridY: 8),
                PlacedPart(partId: "engine_spark", gridY: 10)
            ]
        )
    }

    public static var unstableDemo: RocketDesign {
        RocketDesign(
            name: "Unstable Demo",
            parts: [
                PlacedPart(partId: "nose_ogive", gridY: 0),
                PlacedPart(partId: "chute_mk1", gridY: 3),
                PlacedPart(partId: "tank_small", gridY: 4),
                PlacedPart(partId: "engine_spark", gridY: 8)
            ]
        )
    }

    public static var twoStageExplorer: RocketDesign {
        RocketDesign(
            name: "Two-Stage Explorer",
            parts: [
                PlacedPart(partId: "nose_ogive", gridY: 0),
                PlacedPart(partId: "chute_mk1", gridY: 3),
                PlacedPart(partId: "tank_small", gridY: 4),
                PlacedPart(partId: "fin_small", symmetry: 4, gridY: 8),
                PlacedPart(partId: "engine_spark", gridY: 10),
                PlacedPart(partId: "decoupler_mk1", gridY: 12),
                PlacedPart(partId: "tank_medium", gridY: 13),
                PlacedPart(partId: "fin_large", symmetry: 4, gridY: 20),
                PlacedPart(partId: "engine_kestrel", gridY: 23)
            ]
        )
    }

    public static var orbitalFalcon: RocketDesign {
        RocketDesign(
            name: "Orbital Falcon",
            parts: [
                PlacedPart(partId: "pod_capsule", gridY: 0),
                PlacedPart(partId: "chute_mk1", gridY: 3),
                PlacedPart(partId: "heat_shield", gridY: 4),
                PlacedPart(partId: "reaction_wheel", gridY: 5),
                PlacedPart(partId: "rcs_block", symmetry: 4, gridY: 6),
                PlacedPart(partId: "solar_panel", gridY: 7),
                PlacedPart(partId: "tank_medium", gridY: 8),
                PlacedPart(partId: "engine_valiant", gridY: 15),
                PlacedPart(partId: "decoupler_mk1", gridY: 17),
                PlacedPart(partId: "tank_large", gridY: 18),
                PlacedPart(partId: "tank_medium", gridY: 28),
                PlacedPart(partId: "fin_large", symmetry: 4, gridY: 35),
                PlacedPart(partId: "engine_titan", gridY: 38)
            ]
        )
    }

    public static var lunarLander: RocketDesign {
        RocketDesign(
            name: "Lunar Lander",
            parts: [
                PlacedPart(partId: "pod_capsule", gridY: 0),
                PlacedPart(partId: "reaction_wheel", gridY: 3),
                PlacedPart(partId: "rcs_block", symmetry: 4, gridY: 4),
                PlacedPart(partId: "solar_panel", gridY: 5),
                PlacedPart(partId: "tank_small", gridY: 6),
                PlacedPart(partId: "landing_legs", gridY: 10),
                PlacedPart(partId: "engine_micro", gridY: 12)
            ]
        )
    }

    /// Worked Two-Stage SFS Orbital Rocket (Hawk 120 tf + Valiant 40 tf -> >4,400 m/s Δv, TWR > 1.35)
    public static var sfsTwoStageOrbital: RocketDesign {
        RocketDesign(
            name: "SFS Two-Stage Orbital",
            parts: [
                PlacedPart(partId: "chute_heavy", gridY: 0),
                PlacedPart(partId: "capsule_mk1", gridY: 2),
                PlacedPart(partId: "docking_port", gridY: 6),
                PlacedPart(partId: "decoupler_mk1", gridY: 7),
                PlacedPart(partId: "tank_6x4", gridY: 8, skin: .standard),
                PlacedPart(partId: "engine_rcs", gridX: -3, gridY: 10),
                PlacedPart(partId: "engine_rcs", gridX: 3, gridY: 10),
                PlacedPart(partId: "engine_valiant_sfs", gridY: 14),
                PlacedPart(partId: "decoupler_mk1", gridY: 17),
                PlacedPart(partId: "tank_6x8", gridY: 18, skin: .orange),
                PlacedPart(partId: "fin_large", symmetry: 4, gridY: 28),
                PlacedPart(partId: "engine_hawk", gridY: 30)
            ]
        )
    }

    /// Three-stage SFS Moon Lander & Return Vehicle
    public static var sfsMoonLander: RocketDesign {
        RocketDesign(
            name: "SFS Moon Lander",
            parts: [
                PlacedPart(partId: "chute_heavy", gridY: 0),
                PlacedPart(partId: "capsule_mk1", gridY: 2),
                PlacedPart(partId: "tank_6x4", gridY: 6, fuelFillPercent: 0.75),
                PlacedPart(partId: "landing_legs", gridX: -3, gridY: 10),
                PlacedPart(partId: "landing_legs", gridX: 3, gridY: 10),
                PlacedPart(partId: "engine_kolibri", gridY: 12),
                PlacedPart(partId: "decoupler_mk1", gridY: 14),
                PlacedPart(partId: "tank_6x8", gridY: 15, skin: .metallic),
                PlacedPart(partId: "engine_valiant_sfs", gridY: 27),
                PlacedPart(partId: "decoupler_mk1", gridY: 30),
                PlacedPart(partId: "tank_8x8", gridY: 31, skin: .orange),
                PlacedPart(partId: "fin_large", symmetry: 4, gridY: 41),
                PlacedPart(partId: "engine_titan_sfs", gridY: 43)
            ]
        )
    }
}

public struct StageSummary: Codable, Identifiable, Hashable, Sendable {
    public let stageNumber: Int
    public let partIndices: [Int]
    public let dryMass: Double
    public let fuelMass: Double
    public let thrust: Double
    public let effectiveIsp: Double
    public let burnTime: Double
    public let deltaV: Double
    public let initialTWR: Double

    public var id: Int { stageNumber }
    public var wetMass: Double { dryMass + fuelMass }
}

public struct PreflightWarning: Codable, Identifiable, Hashable, Sendable {
    public enum Severity: String, Codable, Sendable {
        case critical
        case caution
        case info
    }

    public let id: String
    public let severity: Severity
    public let title: String
    public let detail: String

    public init(id: String, severity: Severity, title: String, detail: String) {
        self.id = id
        self.severity = severity
        self.title = title
        self.detail = detail
    }
}

public struct RocketStats: Codable, Hashable, Sendable {
    public let wetMass: Double
    public let dryMass: Double
    public let fuelMass: Double
    public let totalCost: Int
    public let totalHeight: Double
    public let referenceDiameter: Double
    public let launchThrust: Double
    public let launchTWR: Double
    public let totalDeltaV: Double
    public let centerOfMassWet: Double
    public let centerOfMassDry: Double
    public let centerOfPressure: Double
    public let stabilityMarginCalibers: Double
    public let stabilityMarginDryCalibers: Double
    public let estimatedLandingSpeed: Double?
    public let stages: [StageSummary]
    public let warnings: [PreflightWarning]
    public let totalControlTorque: Double
    public let totalRCSTorque: Double
    public let safeLandingSpeedLimit: Double
    public let maxHeatTolerance: Double

    public init(
        wetMass: Double,
        dryMass: Double,
        fuelMass: Double,
        totalCost: Int,
        totalHeight: Double,
        referenceDiameter: Double,
        launchThrust: Double,
        launchTWR: Double,
        totalDeltaV: Double,
        centerOfMassWet: Double,
        centerOfMassDry: Double,
        centerOfPressure: Double,
        stabilityMarginCalibers: Double,
        stabilityMarginDryCalibers: Double,
        estimatedLandingSpeed: Double?,
        stages: [StageSummary],
        warnings: [PreflightWarning],
        totalControlTorque: Double = 0,
        totalRCSTorque: Double = 0,
        safeLandingSpeedLimit: Double = 12.0,
        maxHeatTolerance: Double = 1600.0
    ) {
        self.wetMass = wetMass
        self.dryMass = dryMass
        self.fuelMass = fuelMass
        self.totalCost = totalCost
        self.totalHeight = totalHeight
        self.referenceDiameter = referenceDiameter
        self.launchThrust = launchThrust
        self.launchTWR = launchTWR
        self.totalDeltaV = totalDeltaV
        self.centerOfMassWet = centerOfMassWet
        self.centerOfMassDry = centerOfMassDry
        self.centerOfPressure = centerOfPressure
        self.stabilityMarginCalibers = stabilityMarginCalibers
        self.stabilityMarginDryCalibers = stabilityMarginDryCalibers
        self.estimatedLandingSpeed = estimatedLandingSpeed
        self.stages = stages
        self.warnings = warnings
        self.totalControlTorque = totalControlTorque
        self.totalRCSTorque = totalRCSTorque
        self.safeLandingSpeedLimit = safeLandingSpeedLimit
        self.maxHeatTolerance = maxHeatTolerance
    }
}
