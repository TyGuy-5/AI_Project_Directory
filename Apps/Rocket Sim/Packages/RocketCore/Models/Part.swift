{\rtf1\ansi\ansicpg1252\cocoartf2822
\cocoatextscaling0\cocoaplatform0{\fonttbl\f0\fswiss\fcharset0 Helvetica;}
{\colortbl;\red255\green255\blue255;}
{\*\expandedcolortbl;;}
\margl1440\margr1440\vieww11520\viewh8400\viewkind0
\pard\tx566\tx1133\tx1700\tx2267\tx2834\tx3401\tx3968\tx4535\tx5102\tx5669\tx6236\tx6803\pardirnatural\partightenfactor0

\f0\fs24 \cf0 import Foundation\
\
public enum PartCategory: String, Codable, CaseIterable, Sendable, Identifiable \{\
    case nose\
    case chute\
    case tank\
    case decoupler\
    case fin\
    case engine\
\
    public var id: String \{ rawValue \}\
\
    public var displayName: String \{\
        switch self \{\
        case .nose: return "Nose Cones"\
        case .chute: return "Parachutes"\
        case .tank: return "Fuel Tanks"\
        case .decoupler: return "Stages"\
        case .fin: return "Fins"\
        case .engine: return "Engines"\
        \}\
    \}\
\}\
\
public struct PartDefinition: Codable, Identifiable, Hashable, Sendable \{\
    public let id: String\
    public let name: String\
    public let category: PartCategory\
    public let description: String\
    public let dryMass: Double          // kg (for fins: mass per single fin)\
    public let fuelMass: Double         // kg\
    public let height: Double           // meters\
    public let diameter: Double         // meters\
    public let cost: Int                // USD credits\
    public let dragCoeff: Double        // axial drag coefficient contribution\
    public let thrust: Double           // Newtons (engines only)\
    public let isp: Double              // seconds (engines only)\
    public let chuteDragArea: Double    // Cd * A in m^2 (chutes only)\
    public let chuteMaxDeploySpeed: Double // m/s before canopy tears\
    public let finSpan: Double          // meters (fins only)\
    public let finRootChord: Double     // meters (fins only)\
    public let finTipChord: Double      // meters (fins only)\
    public let cnAlpha: Double          // Barrowman CNalpha (nose cones)\
    public let cpRatio: Double          // CP position fraction from leading edge\
    public let failureRate: Double      // base random failure probability per flight\
\
    public init(\
        id: String,\
        name: String,\
        category: PartCategory,\
        description: String,\
        dryMass: Double,\
        fuelMass: Double = 0,\
        height: Double,\
        diameter: Double = 1.0,\
        cost: Int,\
        dragCoeff: Double = 0.05,\
        thrust: Double = 0,\
        isp: Double = 0,\
        chuteDragArea: Double = 0,\
        chuteMaxDeploySpeed: Double = 0,\
        finSpan: Double = 0,\
        finRootChord: Double = 0,\
        finTipChord: Double = 0,\
        cnAlpha: Double = 0,\
        cpRatio: Double = 0.5,\
        failureRate: Double = 0.01\
    ) \{\
        self.id = id\
        self.name = name\
        self.category = category\
        self.description = description\
        self.dryMass = dryMass\
        self.fuelMass = fuelMass\
        self.height = height\
        self.diameter = diameter\
        self.cost = cost\
        self.dragCoeff = dragCoeff\
        self.thrust = thrust\
        self.isp = isp\
        self.chuteDragArea = chuteDragArea\
        self.chuteMaxDeploySpeed = chuteMaxDeploySpeed\
        self.finSpan = finSpan\
        self.finRootChord = finRootChord\
        self.finTipChord = finTipChord\
        self.cnAlpha = cnAlpha\
        self.cpRatio = cpRatio\
        self.failureRate = failureRate\
    \}\
\}\
\
public struct PartCatalog: Sendable \{\
    public let parts: [PartDefinition]\
    private let lookup: [String: PartDefinition]\
\
    public init(parts: [PartDefinition]) \{\
        self.parts = parts\
        self.lookup = Dictionary(uniqueKeysWithValues: parts.map \{ ($0.id, $0) \})\
    \}\
\
    public func part(id: String) -> PartDefinition? \{\
        lookup[id]\
    \}\
\
    public func parts(in category: PartCategory) -> [PartDefinition] \{\
        parts.filter \{ $0.category == category \}\
    \}\
\
    /// Built-in default catalog matching `parts.json` for tests and fallbacks.\
    public static let `default` = PartCatalog(parts: [\
        PartDefinition(\
            id: "nose_ogive", name: "Ogive Nose Cone", category: .nose,\
            description: "Low-drag aerodynamic fairing for sounding rockets.",\
            dryMass: 90, height: 1.4, diameter: 1.0, cost: 200,\
            dragCoeff: 0.24, cnAlpha: 2.0, cpRatio: 0.466, failureRate: 0.002\
        ),\
        PartDefinition(\
            id: "nose_payload", name: "Telemetry Pod Cone", category: .nose,\
            description: "Blunter nose housing heavy avionics. Shifts CoM forward.",\
            dryMass: 145, height: 1.1, diameter: 1.0, cost: 350,\
            dragCoeff: 0.38, cnAlpha: 2.0, cpRatio: 0.50, failureRate: 0.004\
        ),\
        PartDefinition(\
            id: "chute_drogue", name: "Drogue Chute", category: .chute,\
            description: "High-speed stabilization chute. Opens safely up to 240 m/s.",\
            dryMass: 25, height: 0.5, diameter: 1.0, cost: 250,\
            dragCoeff: 0.04, chuteDragArea: 22.0, chuteMaxDeploySpeed: 240.0, failureRate: 0.015\
        ),\
        PartDefinition(\
            id: "chute_mk1", name: "Mk1 Parachute", category: .chute,\
            description: "Main recovery canopy (90 m\'b2 drag area). Tears above 110 m/s.",\
            dryMass: 55, height: 0.65, diameter: 1.0, cost: 400,\
            dragCoeff: 0.05, chuteDragArea: 90.0, chuteMaxDeploySpeed: 110.0, failureRate: 0.02\
        ),\
        PartDefinition(\
            id: "chute_heavy", name: "Mk2 Cargo Chute", category: .chute,\
            description: "Massive 180 m\'b2 canopy for heavy vehicles. Tears above 75 m/s.",\
            dryMass: 95, height: 0.8, diameter: 1.0, cost: 750,\
            dragCoeff: 0.06, chuteDragArea: 180.0, chuteMaxDeploySpeed: 75.0, failureRate: 0.025\
        ),\
        PartDefinition(\
            id: "tank_small", name: "S-360 Fuel Tank", category: .tank,\
            description: "Compact propellant tank for upper stages and hoppers.",\
            dryMass: 110, fuelMass: 360, height: 2.2, diameter: 1.0, cost: 400,\
            dragCoeff: 0.06, failureRate: 0.01\
        ),\
        PartDefinition(\
            id: "tank_medium", name: "M-850 Fuel Tank", category: .tank,\
            description: "Balanced mid-size booster tank.",\
            dryMass: 220, fuelMass: 850, height: 3.6, diameter: 1.0, cost: 850,\
            dragCoeff: 0.08, failureRate: 0.012\
        ),\
        PartDefinition(\
            id: "tank_large", name: "L-1800 Booster Tank", category: .tank,\
            description: "High-capacity first-stage tank for multi-stage climbs.",\
            dryMass: 400, fuelMass: 1800, height: 5.2, diameter: 1.0, cost: 1500,\
            dragCoeff: 0.10, failureRate: 0.015\
        ),\
        PartDefinition(\
            id: "decoupler_mk1", name: "Stage Decoupler", category: .decoupler,\
            description: "Pyrotechnic ring that drops spent lower stages in flight.",\
            dryMass: 55, height: 0.45, diameter: 1.0, cost: 350,\
            dragCoeff: 0.05, failureRate: 0.02\
        ),\
        PartDefinition(\
            id: "fin_small", name: "Delta Fin Set", category: .fin,\
            description: "Lightweight aerodynamic stabilizers. Configurable 2x\'964x symmetry.",\
            dryMass: 16, height: 1.1, diameter: 1.0, cost: 220,\
            dragCoeff: 0.06, finSpan: 1.15, finRootChord: 1.1, finTipChord: 0.45, failureRate: 0.005\
        ),\
        PartDefinition(\
            id: "fin_large", name: "Stabilizer Fin Set", category: .fin,\
            description: "High-authority tail fins for tall multi-stage rockets.",\
            dryMass: 26, height: 1.35, diameter: 1.0, cost: 380,\
            dragCoeff: 0.09, finSpan: 1.45, finRootChord: 1.35, finTipChord: 0.55, failureRate: 0.006\
        ),\
        PartDefinition(\
            id: "engine_micro", name: "Pebble-5 Thruster", category: .engine,\
            description: "Low-thrust precision engine for lunar hops and small upper stages.",\
            dryMass: 65, height: 0.7, diameter: 1.0, cost: 300,\
            dragCoeff: 0.05, thrust: 5000, isp: 220, failureRate: 0.025\
        ),\
        PartDefinition(\
            id: "engine_spark", name: "Spark-18 Engine", category: .engine,\
            description: "Reliable 18 kN sounding-rocket motor.",\
            dryMass: 95, height: 0.85, diameter: 1.0, cost: 650,\
            dragCoeff: 0.06, thrust: 18000, isp: 215, failureRate: 0.03\
        ),\
        PartDefinition(\
            id: "engine_kestrel", name: "Kestrel-45 Engine", category: .engine,\
            description: "Mid-range 45 kN liquid engine with strong sea-level thrust.",\
            dryMass: 220, height: 1.3, diameter: 1.0, cost: 1300,\
            dragCoeff: 0.08, thrust: 45000, isp: 255, failureRate: 0.035\
        ),\
        PartDefinition(\
            id: "engine_titan", name: "Titan-110 Heavy", category: .engine,\
            description: "High-thrust 110 kN booster engine for heavy liftoff.",\
            dryMass: 450, height: 1.8, diameter: 1.0, cost: 2500,\
            dragCoeff: 0.11, thrust: 110000, isp: 285, failureRate: 0.045\
        )\
    ])\
\}}