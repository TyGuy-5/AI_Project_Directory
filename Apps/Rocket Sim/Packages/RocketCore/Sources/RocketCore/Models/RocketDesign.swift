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

    public var hasCustomOffset: Bool {
        abs(offsetX) > 0.0001 || abs(offsetY) > 0.0001 || abs(offsetZ) > 0.0001
    }

    public init(
        id: UUID = UUID(),
        partId: String,
        symmetry: Int = 1,
        offsetX: Double = 0,
        offsetY: Double = 0,
        offsetZ: Double = 0
    ) {
        self.id = id
        self.partId = partId
        self.symmetry = max(1, min(4, symmetry))
        self.offsetX = offsetX
        self.offsetY = offsetY
        self.offsetZ = offsetZ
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
                PlacedPart(partId: "nose_ogive"),
                PlacedPart(partId: "chute_mk1"),
                PlacedPart(partId: "tank_small"),
                PlacedPart(partId: "fin_small", symmetry: 4),
                PlacedPart(partId: "engine_spark")
            ]
        )
    }

    public static var unstableDemo: RocketDesign {
        RocketDesign(
            name: "Unstable Demo",
            parts: [
                PlacedPart(partId: "nose_ogive"),
                PlacedPart(partId: "chute_mk1"),
                PlacedPart(partId: "tank_small"),
                PlacedPart(partId: "engine_spark")
            ]
        )
    }

    public static var twoStageExplorer: RocketDesign {
        RocketDesign(
            name: "Two-Stage Explorer",
            parts: [
                PlacedPart(partId: "nose_ogive"),
                PlacedPart(partId: "chute_mk1"),
                PlacedPart(partId: "tank_small"),
                PlacedPart(partId: "fin_small", symmetry: 4),
                PlacedPart(partId: "engine_spark"),
                PlacedPart(partId: "decoupler_mk1"),
                PlacedPart(partId: "tank_medium"),
                PlacedPart(partId: "fin_large", symmetry: 4),
                PlacedPart(partId: "engine_kestrel")
            ]
        )
    }

    public static var orbitalFalcon: RocketDesign {
        RocketDesign(
            name: "Orbital Falcon",
            parts: [
                PlacedPart(partId: "pod_capsule"),
                PlacedPart(partId: "chute_mk1"),
                PlacedPart(partId: "heat_shield"),
                PlacedPart(partId: "reaction_wheel"),
                PlacedPart(partId: "rcs_block", symmetry: 4),
                PlacedPart(partId: "solar_panel"),
                PlacedPart(partId: "tank_medium"),
                PlacedPart(partId: "engine_valiant"),
                PlacedPart(partId: "decoupler_mk1"),
                PlacedPart(partId: "tank_large"),
                PlacedPart(partId: "tank_medium"),
                PlacedPart(partId: "fin_large", symmetry: 4),
                PlacedPart(partId: "engine_titan")
            ]
        )
    }

    public static var lunarLander: RocketDesign {
        RocketDesign(
            name: "Lunar Lander",
            parts: [
                PlacedPart(partId: "pod_capsule"),
                PlacedPart(partId: "reaction_wheel"),
                PlacedPart(partId: "rcs_block", symmetry: 4),
                PlacedPart(partId: "solar_panel"),
                PlacedPart(partId: "tank_small"),
                PlacedPart(partId: "landing_legs"),
                PlacedPart(partId: "engine_micro")
            ]
        )
    }
}

public struct StageSummary: Codable, Identifiable, Hashable, Sendable {
    /// 1-based stage number (Stage 1 = bottom booster, Stage N = top payload stage).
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
    /// Center of mass measured from nose tip (meters).
    public let centerOfMassWet: Double
    public let centerOfMassDry: Double
    /// Center of pressure measured from nose tip (meters) via Barrowman method.
    public let centerOfPressure: Double
    /// Stability margin in body diameters (calibers): (CP - CG_wet) / D.
    public let stabilityMarginCalibers: Double
    public let stabilityMarginDryCalibers: Double
    /// Estimated sea-level terminal speed under largest chute (m/s), nil if no chute.
    public let estimatedLandingSpeed: Double?
    public let stages: [StageSummary]
    public let warnings: [PreflightWarning]
    // SFS control & survival metrics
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
