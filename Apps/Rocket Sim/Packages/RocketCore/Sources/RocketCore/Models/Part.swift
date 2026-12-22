import Foundation

public enum PartCategory: String, Codable, CaseIterable, Sendable, Identifiable {
    case nose
    case command
    case chute
    case tank
    case decoupler
    case fin
    case landing
    case utility
    case engine

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .nose: return "Nose Cones"
        case .command: return "Pods & Control"
        case .chute: return "Parachutes"
        case .tank: return "Fuel Tanks"
        case .decoupler: return "Stages"
        case .fin: return "Fins"
        case .landing: return "Landing"
        case .utility: return "Utility"
        case .engine: return "Engines"
        }
    }
}

public struct PartDefinition: Codable, Identifiable, Hashable, Sendable {
    public let id: String
    public let name: String
    public let category: PartCategory
    public let description: String
    public let dryMass: Double          // kg (for fins/RCS: mass per unit)
    public let fuelMass: Double         // kg
    public let height: Double           // meters
    public let diameter: Double         // meters
    public let cost: Int                // USD credits
    public let dragCoeff: Double        // axial drag coefficient contribution
    public let thrust: Double           // Newtons (engines only)
    public let isp: Double              // seconds (engines only)
    public let chuteDragArea: Double    // Cd * A in m^2 (chutes only)
    public let chuteMaxDeploySpeed: Double // m/s before canopy tears
    public let finSpan: Double          // meters (fins only)
    public let finRootChord: Double     // meters (fins only)
    public let finTipChord: Double      // meters (fins only)
    public let cnAlpha: Double          // Barrowman CNalpha (nose cones & capsules)
    public let cpRatio: Double          // CP position fraction from leading edge
    public let failureRate: Double      // base random failure probability per flight
    // Spaceflight Simulator-inspired flight & control properties
    public let gimbalDegrees: Double    // Max engine thrust-vectoring gimbal angle (degrees)
    public let controlTorque: Double    // Reaction wheel / avionics torque (N·m)
    public let rcsTorque: Double        // Active RCS thruster torque per unit (N·m)
    public let safeLandingBonus: Double // Extra safe touchdown speed (m/s) when legs deployed
    public let heatTolerance: Double    // Max atmospheric heating threshold (K)
    public let isDeployable: Bool       // Supports deploy/retract toggle in flight

    public init(
        id: String,
        name: String,
        category: PartCategory,
        description: String,
        dryMass: Double,
        fuelMass: Double = 0,
        height: Double,
        diameter: Double = 1.0,
        cost: Int,
        dragCoeff: Double = 0.05,
        thrust: Double = 0,
        isp: Double = 0,
        chuteDragArea: Double = 0,
        chuteMaxDeploySpeed: Double = 0,
        finSpan: Double = 0,
        finRootChord: Double = 0,
        finTipChord: Double = 0,
        cnAlpha: Double = 0,
        cpRatio: Double = 0.5,
        failureRate: Double = 0.01,
        gimbalDegrees: Double = 0,
        controlTorque: Double = 0,
        rcsTorque: Double = 0,
        safeLandingBonus: Double = 0,
        heatTolerance: Double = 0,
        isDeployable: Bool = false
    ) {
        self.id = id
        self.name = name
        self.category = category
        self.description = description
        self.dryMass = dryMass
        self.fuelMass = fuelMass
        self.height = height
        self.diameter = diameter
        self.cost = cost
        self.dragCoeff = dragCoeff
        self.thrust = thrust
        self.isp = isp
        self.chuteDragArea = chuteDragArea
        self.chuteMaxDeploySpeed = chuteMaxDeploySpeed
        self.finSpan = finSpan
        self.finRootChord = finRootChord
        self.finTipChord = finTipChord
        self.cnAlpha = cnAlpha
        self.cpRatio = cpRatio
        self.failureRate = failureRate
        self.gimbalDegrees = gimbalDegrees
        self.controlTorque = controlTorque
        self.rcsTorque = rcsTorque
        self.safeLandingBonus = safeLandingBonus
        self.heatTolerance = heatTolerance
        self.isDeployable = isDeployable
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decode(String.self, forKey: .id)
        name = try c.decode(String.self, forKey: .name)
        category = try c.decode(PartCategory.self, forKey: .category)
        description = try c.decode(String.self, forKey: .description)
        dryMass = try c.decode(Double.self, forKey: .dryMass)
        fuelMass = try c.decodeIfPresent(Double.self, forKey: .fuelMass) ?? 0
        height = try c.decode(Double.self, forKey: .height)
        diameter = try c.decodeIfPresent(Double.self, forKey: .diameter) ?? 1.0
        cost = try c.decode(Int.self, forKey: .cost)
        dragCoeff = try c.decodeIfPresent(Double.self, forKey: .dragCoeff) ?? 0.05
        thrust = try c.decodeIfPresent(Double.self, forKey: .thrust) ?? 0
        isp = try c.decodeIfPresent(Double.self, forKey: .isp) ?? 0
        chuteDragArea = try c.decodeIfPresent(Double.self, forKey: .chuteDragArea) ?? 0
        chuteMaxDeploySpeed = try c.decodeIfPresent(Double.self, forKey: .chuteMaxDeploySpeed) ?? 0
        finSpan = try c.decodeIfPresent(Double.self, forKey: .finSpan) ?? 0
        finRootChord = try c.decodeIfPresent(Double.self, forKey: .finRootChord) ?? 0
        finTipChord = try c.decodeIfPresent(Double.self, forKey: .finTipChord) ?? 0
        cnAlpha = try c.decodeIfPresent(Double.self, forKey: .cnAlpha) ?? 0
        cpRatio = try c.decodeIfPresent(Double.self, forKey: .cpRatio) ?? 0.5
        failureRate = try c.decodeIfPresent(Double.self, forKey: .failureRate) ?? 0.01
        gimbalDegrees = try c.decodeIfPresent(Double.self, forKey: .gimbalDegrees) ?? 0
        controlTorque = try c.decodeIfPresent(Double.self, forKey: .controlTorque) ?? 0
        rcsTorque = try c.decodeIfPresent(Double.self, forKey: .rcsTorque) ?? 0
        safeLandingBonus = try c.decodeIfPresent(Double.self, forKey: .safeLandingBonus) ?? 0
        heatTolerance = try c.decodeIfPresent(Double.self, forKey: .heatTolerance) ?? 0
        isDeployable = try c.decodeIfPresent(Bool.self, forKey: .isDeployable) ?? false
    }
}

public struct PartCatalog: Sendable {
    public let parts: [PartDefinition]
    private let lookup: [String: PartDefinition]

    public init(parts: [PartDefinition]) {
        self.parts = parts
        self.lookup = Dictionary(uniqueKeysWithValues: parts.map { ($0.id, $0) })
    }

    public func part(id: String) -> PartDefinition? {
        lookup[id]
    }

    public func parts(in category: PartCategory) -> [PartDefinition] {
        parts.filter { $0.category == category }
    }

    /// Built-in default catalog matching `parts.json` for tests and fallbacks.
    public static let `default` = PartCatalog(parts: [
        PartDefinition(
            id: "nose_ogive", name: "Ogive Nose Cone", category: .nose,
            description: "Low-drag aerodynamic fairing with light guidance gyros.",
            dryMass: 90, height: 1.4, diameter: 1.0, cost: 200,
            dragCoeff: 0.24, cnAlpha: 2.0, cpRatio: 0.466, failureRate: 0.002,
            controlTorque: 900
        ),
        PartDefinition(
            id: "nose_payload", name: "Telemetry Pod Cone", category: .nose,
            description: "Heavy avionics nose cone with built-in SAS reaction wheel.",
            dryMass: 145, height: 1.1, diameter: 1.0, cost: 350,
            dragCoeff: 0.38, cnAlpha: 2.0, cpRatio: 0.50, failureRate: 0.004,
            controlTorque: 1600
        ),
        PartDefinition(
            id: "pod_capsule", name: "Crew Capsule", category: .command,
            description: "Pressurized command pod with strong SAS torque and reentry protection.",
            dryMass: 240, height: 1.35, diameter: 1.1, cost: 900,
            dragCoeff: 0.32, cnAlpha: 2.1, cpRatio: 0.52, failureRate: 0.002,
            controlTorque: 2800, heatTolerance: 2400
        ),
        PartDefinition(
            id: "reaction_wheel", name: "Gyro Reaction Wheel", category: .command,
            description: "High-authority fuel-free attitude stabilizer for orbital maneuvers.",
            dryMass: 45, height: 0.42, diameter: 1.0, cost: 450,
            dragCoeff: 0.04, failureRate: 0.008,
            controlTorque: 5200
        ),
        PartDefinition(
            id: "rcs_block", name: "RCS Thruster Ring", category: .command,
            description: "Gas-jet attitude thrusters for crisp vacuum steering. Configurable 2x–4x symmetry.",
            dryMass: 14, height: 0.36, diameter: 1.0, cost: 320,
            dragCoeff: 0.03, failureRate: 0.008,
            rcsTorque: 3200
        ),
        PartDefinition(
            id: "chute_drogue", name: "Drogue Chute", category: .chute,
            description: "High-speed stabilization chute. Opens safely up to 240 m/s.",
            dryMass: 25, height: 0.5, diameter: 1.0, cost: 250,
            dragCoeff: 0.04, chuteDragArea: 22.0, chuteMaxDeploySpeed: 240.0, failureRate: 0.015
        ),
        PartDefinition(
            id: "chute_mk1", name: "Mk1 Parachute", category: .chute,
            description: "Main recovery canopy (90 m² drag area). Tears above 110 m/s.",
            dryMass: 55, height: 0.65, diameter: 1.0, cost: 400,
            dragCoeff: 0.05, chuteDragArea: 90.0, chuteMaxDeploySpeed: 110.0, failureRate: 0.02
        ),
        PartDefinition(
            id: "chute_heavy", name: "Mk2 Cargo Chute", category: .chute,
            description: "Massive 180 m² canopy for heavy vehicles. Tears above 75 m/s.",
            dryMass: 95, height: 0.8, diameter: 1.0, cost: 750,
            dragCoeff: 0.06, chuteDragArea: 180.0, chuteMaxDeploySpeed: 75.0, failureRate: 0.025
        ),
        PartDefinition(
            id: "tank_small", name: "S-360 Fuel Tank", category: .tank,
            description: "Compact propellant tank for upper stages and hoppers.",
            dryMass: 110, fuelMass: 360, height: 2.2, diameter: 1.0, cost: 400,
            dragCoeff: 0.06, failureRate: 0.01
        ),
        PartDefinition(
            id: "tank_medium", name: "M-850 Fuel Tank", category: .tank,
            description: "Balanced mid-size booster tank.",
            dryMass: 220, fuelMass: 850, height: 3.6, diameter: 1.0, cost: 850,
            dragCoeff: 0.08, failureRate: 0.012
        ),
        PartDefinition(
            id: "tank_large", name: "L-1800 Booster Tank", category: .tank,
            description: "High-capacity first-stage tank for multi-stage climbs.",
            dryMass: 400, fuelMass: 1800, height: 5.2, diameter: 1.0, cost: 1500,
            dragCoeff: 0.10, failureRate: 0.015
        ),
        PartDefinition(
            id: "decoupler_mk1", name: "Stage Decoupler", category: .decoupler,
            description: "Pyrotechnic ring that drops spent lower stages in flight.",
            dryMass: 55, height: 0.45, diameter: 1.0, cost: 350,
            dragCoeff: 0.05, failureRate: 0.02
        ),
        PartDefinition(
            id: "fin_small", name: "Delta Fin Set", category: .fin,
            description: "Lightweight aerodynamic stabilizers. Configurable 2x–4x symmetry.",
            dryMass: 16, height: 1.1, diameter: 1.0, cost: 220,
            dragCoeff: 0.06, finSpan: 1.15, finRootChord: 1.1, finTipChord: 0.45, failureRate: 0.005
        ),
        PartDefinition(
            id: "fin_large", name: "Stabilizer Fin Set", category: .fin,
            description: "High-authority tail fins for tall multi-stage rockets.",
            dryMass: 26, height: 1.35, diameter: 1.0, cost: 380,
            dragCoeff: 0.09, finSpan: 1.45, finRootChord: 1.35, finTipChord: 0.55, failureRate: 0.006
        ),
        PartDefinition(
            id: "landing_legs", name: "Landing Legs", category: .landing,
            description: "Shock-absorbing struts. Raises safe touchdown limit by +10 m/s when deployed.",
            dryMass: 70, height: 0.65, diameter: 1.0, cost: 480,
            dragCoeff: 0.06, failureRate: 0.01,
            safeLandingBonus: 10.0, isDeployable: true
        ),
        PartDefinition(
            id: "heat_shield", name: "Ablative Heat Shield", category: .utility,
            description: "Protects capsules during high-speed atmospheric reentry (3200 K limit).",
            dryMass: 65, height: 0.35, diameter: 1.12, cost: 420,
            dragCoeff: 0.09, failureRate: 0.005,
            heatTolerance: 3200
        ),
        PartDefinition(
            id: "solar_panel", name: "Solar Array", category: .utility,
            description: "Deployable photovoltaic wings for orbital missions.",
            dryMass: 32, height: 0.40, diameter: 1.0, cost: 380,
            dragCoeff: 0.04, failureRate: 0.008,
            isDeployable: true
        ),
        PartDefinition(
            id: "engine_micro", name: "Pebble-5 Thruster", category: .engine,
            description: "Low-thrust gimbaled engine for lunar hops and landers.",
            dryMass: 65, height: 0.7, diameter: 1.0, cost: 300,
            dragCoeff: 0.05, thrust: 5000, isp: 220, failureRate: 0.025,
            gimbalDegrees: 5.0
        ),
        PartDefinition(
            id: "engine_spark", name: "Spark-18 Engine", category: .engine,
            description: "Reliable 18 kN gimbaled sounding-rocket motor.",
            dryMass: 95, height: 0.85, diameter: 1.0, cost: 650,
            dragCoeff: 0.06, thrust: 18000, isp: 215, failureRate: 0.03,
            gimbalDegrees: 4.5
        ),
        PartDefinition(
            id: "engine_valiant", name: "Valiant-30 Vacuum", category: .engine,
            description: "High-Isp (340 s) orbital insertion engine with wide ±8° gimbal.",
            dryMass: 135, height: 1.1, diameter: 1.0, cost: 1150,
            dragCoeff: 0.06, thrust: 30000, isp: 340, failureRate: 0.022,
            gimbalDegrees: 8.0
        ),
        PartDefinition(
            id: "engine_kestrel", name: "Kestrel-45 Engine", category: .engine,
            description: "Mid-range 45 kN liquid engine with strong sea-level thrust and TVC.",
            dryMass: 220, height: 1.3, diameter: 1.0, cost: 1300,
            dragCoeff: 0.08, thrust: 45000, isp: 255, failureRate: 0.035,
            gimbalDegrees: 5.5
        ),
        PartDefinition(
            id: "engine_booster_srb", name: "SRB-95 Solid Booster", category: .engine,
            description: "Raw 95 kN solid liftoff thrust. No gimbal — rely on fins or RCS.",
            dryMass: 280, height: 1.55, diameter: 1.0, cost: 1200,
            dragCoeff: 0.10, thrust: 95000, isp: 210, failureRate: 0.028,
            gimbalDegrees: 0.0
        ),
        PartDefinition(
            id: "engine_titan", name: "Titan-110 Heavy", category: .engine,
            description: "High-thrust 110 kN gimbaled booster engine for heavy orbital launches.",
            dryMass: 450, height: 1.8, diameter: 1.0, cost: 2500,
            dragCoeff: 0.11, thrust: 110000, isp: 285, failureRate: 0.045,
            gimbalDegrees: 6.0
        ),
        PartDefinition(
            id: "engine_ion", name: "Dawn-X Ion Thruster", category: .engine,
            description: "Ultra-high-efficiency 1.2 kN electric xenon thruster for deep orbital transfers.",
            dryMass: 85, height: 0.9, diameter: 0.8, cost: 3400,
            dragCoeff: 0.07, thrust: 1200, isp: 1850, failureRate: 0.01,
            gimbalDegrees: 3.0
        )
    ])
}
