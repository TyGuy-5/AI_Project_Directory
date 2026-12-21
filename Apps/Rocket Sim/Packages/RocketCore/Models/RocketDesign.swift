{\rtf1\ansi\ansicpg1252\cocoartf2822
\cocoatextscaling0\cocoaplatform0{\fonttbl\f0\fswiss\fcharset0 Helvetica;}
{\colortbl;\red255\green255\blue255;}
{\*\expandedcolortbl;;}
\margl1440\margr1440\vieww11520\viewh8400\viewkind0
\pard\tx566\tx1133\tx1700\tx2267\tx2834\tx3401\tx3968\tx4535\tx5102\tx5669\tx6236\tx6803\pardirnatural\partightenfactor0

\f0\fs24 \cf0 import Foundation\
\
public struct PlacedPart: Codable, Identifiable, Hashable, Sendable \{\
    public var id: UUID\
    public var partId: String\
    /// Used for fins (2, 3, or 4). Ignored (1) for inline stack parts.\
    public var symmetry: Int\
\
    public init(id: UUID = UUID(), partId: String, symmetry: Int = 1) \{\
        self.id = id\
        self.partId = partId\
        self.symmetry = max(1, min(4, symmetry))\
    \}\
\}\
\
public struct RocketDesign: Codable, Identifiable, Hashable, Sendable \{\
    public var id: UUID\
    public var name: String\
    /// Ordered from top (nose = index 0) to bottom (engine = last index).\
    public var parts: [PlacedPart]\
    public var createdAt: Date\
\
    public init(\
        id: UUID = UUID(),\
        name: String,\
        parts: [PlacedPart],\
        createdAt: Date = Date()\
    ) \{\
        self.id = id\
        self.name = name\
        self.parts = parts\
        self.createdAt = createdAt\
    \}\
\
    public static var starterHopper: RocketDesign \{\
        RocketDesign(\
            name: "Starter Hopper",\
            parts: [\
                PlacedPart(partId: "nose_ogive"),\
                PlacedPart(partId: "chute_mk1"),\
                PlacedPart(partId: "tank_small"),\
                PlacedPart(partId: "fin_small", symmetry: 4),\
                PlacedPart(partId: "engine_spark")\
            ]\
        )\
    \}\
\
    public static var unstableDemo: RocketDesign \{\
        RocketDesign(\
            name: "Unstable Demo",\
            parts: [\
                PlacedPart(partId: "nose_ogive"),\
                PlacedPart(partId: "chute_mk1"),\
                PlacedPart(partId: "tank_small"),\
                PlacedPart(partId: "engine_spark")\
            ]\
        )\
    \}\
\
    public static var twoStageExplorer: RocketDesign \{\
        RocketDesign(\
            name: "Two-Stage Explorer",\
            parts: [\
                PlacedPart(partId: "nose_ogive"),\
                PlacedPart(partId: "chute_mk1"),\
                PlacedPart(partId: "tank_small"),\
                PlacedPart(partId: "fin_small", symmetry: 4),\
                PlacedPart(partId: "engine_spark"),\
                PlacedPart(partId: "decoupler_mk1"),\
                PlacedPart(partId: "tank_medium"),\
                PlacedPart(partId: "fin_large", symmetry: 4),\
                PlacedPart(partId: "engine_kestrel")\
            ]\
        )\
    \}\
\}\
\
public struct StageSummary: Codable, Identifiable, Hashable, Sendable \{\
    /// 1-based stage number (Stage 1 = bottom booster, Stage N = top payload stage).\
    public let stageNumber: Int\
    public let partIndices: [Int]\
    public let dryMass: Double\
    public let fuelMass: Double\
    public let thrust: Double\
    public let effectiveIsp: Double\
    public let burnTime: Double\
    public let deltaV: Double\
    public let initialTWR: Double\
\
    public var id: Int \{ stageNumber \}\
    public var wetMass: Double \{ dryMass + fuelMass \}\
\}\
\
public struct PreflightWarning: Codable, Identifiable, Hashable, Sendable \{\
    public enum Severity: String, Codable, Sendable \{\
        case critical\
        case caution\
        case info\
    \}\
\
    public let id: String\
    public let severity: Severity\
    public let title: String\
    public let detail: String\
\
    public init(id: String, severity: Severity, title: String, detail: String) \{\
        self.id = id\
        self.severity = severity\
        self.title = title\
        self.detail = detail\
    \}\
\}\
\
public struct RocketStats: Codable, Hashable, Sendable \{\
    public let wetMass: Double\
    public let dryMass: Double\
    public let fuelMass: Double\
    public let totalCost: Int\
    public let totalHeight: Double\
    public let referenceDiameter: Double\
    public let launchThrust: Double\
    public let launchTWR: Double\
    public let totalDeltaV: Double\
    /// Center of mass measured from nose tip (meters).\
    public let centerOfMassWet: Double\
    public let centerOfMassDry: Double\
    /// Center of pressure measured from nose tip (meters) via Barrowman method.\
    public let centerOfPressure: Double\
    /// Stability margin in body diameters (calibers): (CP - CG_wet) / D.\
    public let stabilityMarginCalibers: Double\
    public let stabilityMarginDryCalibers: Double\
    /// Estimated sea-level terminal speed under largest chute (m/s), nil if no chute.\
    public let estimatedLandingSpeed: Double?\
    public let stages: [StageSummary]\
    public let warnings: [PreflightWarning]\
\}}