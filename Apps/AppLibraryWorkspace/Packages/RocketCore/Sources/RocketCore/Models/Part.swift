import Foundation

public enum PartCategory: String, Codable, CaseIterable, Sendable, Identifiable {
    case nose
    case command
    case chute
    case tank
    case decoupler
    case staging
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
        case .staging: return "Docking"
        case .fin: return "Fins"
        case .landing: return "Landing & Rover"
        case .utility: return "Thermal & Utility"
        case .engine: return "Engines"
        }
    }
}

public enum PartSkin: String, Codable, CaseIterable, Identifiable, Sendable {
    case standard = "White"
    case metallic = "Silver"
    case orange   = "SLS Orange"
    case black    = "Carbon"
    case striped  = "Checkered"

    public var id: String { rawValue }
}

public struct PartDefinition: Codable, Identifiable, Hashable, Sendable {
    public let id: String
    public let name: String
    public let category: PartCategory
    public let description: String
    public let dryMass: Double          // kg (for fins/RCS: mass per unit)
    public let fuelMass: Double         // kg
    public let widthUnits: Int          // SFS grid units (1 cell = 0.5 m)
    public let heightUnits: Int
    public let height: Double           // meters
    public let diameter: Double         // meters
    public let cost: Int                // USD credits
    public let dragCoeff: Double        // axial drag coefficient contribution
    public let thrust: Double           // Newtons (engines only; 1 tf = 9,800 N)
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
    public let isRCS: Bool
    public let isSolidBooster: Bool
    public let lockedInChallenge: Bool
    public let maxTempC: Double
    public let isHeatShield: Bool
    public let impactTolerance: Double
    public let isDockingPort: Bool
    public let isLandingLeg: Bool
    public let isRoverWheel: Bool
    public let isFairing: Bool
    public let isDecoupler: Bool
    public let isCommand: Bool

    public var thrustTonnes: Double { thrust / 9_800.0 }
    public var wetMassTonnes: Double { (dryMass + fuelMass) / 1_000.0 }
    public var burnRateKgPerSec: Double {
        guard thrust > 0, isp > 0 else { return 0 }
        return thrust / (isp * 9.8)
    }

    public init(
        id: String,
        name: String,
        category: PartCategory,
        description: String,
        dryMass: Double,
        fuelMass: Double = 0,
        widthUnits: Int? = nil,
        heightUnits: Int? = nil,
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
        isDeployable: Bool = false,
        isRCS: Bool? = nil,
        isSolidBooster: Bool? = nil,
        lockedInChallenge: Bool = false,
        maxTempC: Double? = nil,
        isHeatShield: Bool? = nil,
        impactTolerance: Double = 10.0,
        isDockingPort: Bool = false,
        isLandingLeg: Bool? = nil,
        isRoverWheel: Bool = false,
        isFairing: Bool = false,
        isDecoupler: Bool? = nil,
        isCommand: Bool? = nil
    ) {
        self.id = id
        self.name = name
        self.category = category
        self.description = description
        self.dryMass = dryMass
        self.fuelMass = fuelMass
        self.widthUnits = widthUnits ?? max(1, Int((diameter * 2.0).rounded()))
        self.heightUnits = heightUnits ?? max(1, Int((height * 2.0).rounded()))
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
        self.isRCS = isRCS ?? (rcsTorque > 0 || id == "rcs_block" || id == "engine_rcs")
        self.isSolidBooster = isSolidBooster ?? (id == "engine_booster_srb" || id == "engine_srb")
        self.lockedInChallenge = lockedInChallenge
        self.maxTempC = maxTempC ?? (heatTolerance > 0 ? max(1100, heatTolerance - 273.15) : 1200.0)
        self.isHeatShield = isHeatShield ?? (id.contains("heat_shield") || id == "pod_capsule" || id == "capsule_mk1")
        self.impactTolerance = impactTolerance
        self.isDockingPort = isDockingPort
        self.isLandingLeg = isLandingLeg ?? (id == "landing_legs")
        self.isRoverWheel = isRoverWheel
        self.isFairing = isFairing
        self.isDecoupler = isDecoupler ?? (category == .decoupler)
        self.isCommand = isCommand ?? (category == .command && (id == "pod_capsule" || id == "capsule_mk1" || id == "probe_core"))
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let id = try c.decode(String.self, forKey: .id)
        let category = try c.decode(PartCategory.self, forKey: .category)
        let height = try c.decode(Double.self, forKey: .height)
        let diameter = try c.decodeIfPresent(Double.self, forKey: .diameter) ?? 1.0
        let rcsTorque = try c.decodeIfPresent(Double.self, forKey: .rcsTorque) ?? 0
        let heatTolerance = try c.decodeIfPresent(Double.self, forKey: .heatTolerance) ?? 0

        self.init(
            id: id,
            name: try c.decode(String.self, forKey: .name),
            category: category,
            description: try c.decode(String.self, forKey: .description),
            dryMass: try c.decode(Double.self, forKey: .dryMass),
            fuelMass: try c.decodeIfPresent(Double.self, forKey: .fuelMass) ?? 0,
            widthUnits: try c.decodeIfPresent(Int.self, forKey: .widthUnits),
            heightUnits: try c.decodeIfPresent(Int.self, forKey: .heightUnits),
            height: height,
            diameter: diameter,
            cost: try c.decode(Int.self, forKey: .cost),
            dragCoeff: try c.decodeIfPresent(Double.self, forKey: .dragCoeff) ?? 0.05,
            thrust: try c.decodeIfPresent(Double.self, forKey: .thrust) ?? 0,
            isp: try c.decodeIfPresent(Double.self, forKey: .isp) ?? 0,
            chuteDragArea: try c.decodeIfPresent(Double.self, forKey: .chuteDragArea) ?? 0,
            chuteMaxDeploySpeed: try c.decodeIfPresent(Double.self, forKey: .chuteMaxDeploySpeed) ?? 0,
            finSpan: try c.decodeIfPresent(Double.self, forKey: .finSpan) ?? 0,
            finRootChord: try c.decodeIfPresent(Double.self, forKey: .finRootChord) ?? 0,
            finTipChord: try c.decodeIfPresent(Double.self, forKey: .finTipChord) ?? 0,
            cnAlpha: try c.decodeIfPresent(Double.self, forKey: .cnAlpha) ?? 0,
            cpRatio: try c.decodeIfPresent(Double.self, forKey: .cpRatio) ?? 0.5,
            failureRate: try c.decodeIfPresent(Double.self, forKey: .failureRate) ?? 0.01,
            gimbalDegrees: try c.decodeIfPresent(Double.self, forKey: .gimbalDegrees) ?? 0,
            controlTorque: try c.decodeIfPresent(Double.self, forKey: .controlTorque) ?? 0,
            rcsTorque: rcsTorque,
            safeLandingBonus: try c.decodeIfPresent(Double.self, forKey: .safeLandingBonus) ?? 0,
            heatTolerance: heatTolerance,
            isDeployable: try c.decodeIfPresent(Bool.self, forKey: .isDeployable) ?? false,
            isRCS: try c.decodeIfPresent(Bool.self, forKey: .isRCS),
            isSolidBooster: try c.decodeIfPresent(Bool.self, forKey: .isSolidBooster),
            lockedInChallenge: try c.decodeIfPresent(Bool.self, forKey: .lockedInChallenge) ?? false,
            maxTempC: try c.decodeIfPresent(Double.self, forKey: .maxTempC),
            isHeatShield: try c.decodeIfPresent(Bool.self, forKey: .isHeatShield),
            impactTolerance: try c.decodeIfPresent(Double.self, forKey: .impactTolerance) ?? 10.0,
            isDockingPort: try c.decodeIfPresent(Bool.self, forKey: .isDockingPort) ?? false,
            isLandingLeg: try c.decodeIfPresent(Bool.self, forKey: .isLandingLeg),
            isRoverWheel: try c.decodeIfPresent(Bool.self, forKey: .isRoverWheel) ?? false,
            isFairing: try c.decodeIfPresent(Bool.self, forKey: .isFairing) ?? false,
            isDecoupler: try c.decodeIfPresent(Bool.self, forKey: .isDecoupler),
            isCommand: try c.decodeIfPresent(Bool.self, forKey: .isCommand)
        )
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

    public func parts(in category: PartCategory, challengeMode: Bool = false) -> [PartDefinition] {
        parts.filter { $0.category == category && (!challengeMode || !$0.lockedInChallenge) }
    }

    /// Complete built-in catalog combining Apogee Lab sounding rockets & SFS orbital hardware.
    public static let `default` = PartCatalog(parts: [
        // MARK: Nose Cones
        PartDefinition(
            id: "nose_ogive", name: "Ogive Nose Cone", category: .nose,
            description: "Low-drag aerodynamic fairing with light guidance gyros.",
            dryMass: 90, height: 1.4, diameter: 1.0, cost: 200,
            dragCoeff: 0.24, cnAlpha: 2.0, cpRatio: 0.466, failureRate: 0.002,
            controlTorque: 900, maxTempC: 1500, impactTolerance: 11
        ),
        PartDefinition(
            id: "nose_payload", name: "Telemetry Pod Cone", category: .nose,
            description: "Heavy avionics nose cone with built-in SAS reaction wheel.",
            dryMass: 145, height: 1.1, diameter: 1.0, cost: 350,
            dragCoeff: 0.38, cnAlpha: 2.0, cpRatio: 0.50, failureRate: 0.004,
            controlTorque: 1600, maxTempC: 1500, impactTolerance: 11
        ),

        // MARK: Pods & Control
        PartDefinition(
            id: "pod_capsule", name: "Crew Capsule", category: .command,
            description: "Pressurized command pod with strong SAS torque and reentry protection.",
            dryMass: 240, height: 1.35, diameter: 1.1, cost: 900,
            dragCoeff: 0.32, cnAlpha: 2.1, cpRatio: 0.52, failureRate: 0.002,
            controlTorque: 2800, heatTolerance: 2400, maxTempC: 2400, isHeatShield: true, impactTolerance: 14, isCommand: true
        ),
        PartDefinition(
            id: "capsule_mk1", name: "Crewed Capsule (SFS)", category: .command,
            description: "4 t heavy orbital command pod with integrated 4,200 °C heat shield and reaction wheels.",
            dryMass: 4000, widthUnits: 4, heightUnits: 4, height: 2.0, diameter: 2.0, cost: 1200,
            dragCoeff: 0.25, cnAlpha: 2.0, cpRatio: 0.48, failureRate: 0.002,
            controlTorque: 18_000, heatTolerance: 4473, maxTempC: 4200, isHeatShield: true, impactTolerance: 14, isCommand: true
        ),
        PartDefinition(
            id: "probe_core", name: "Unmanned Probe", category: .command,
            description: "Lightweight autonomous avionics unit for orbital stations, satellites, and rovers.",
            dryMass: 500, widthUnits: 4, heightUnits: 2, height: 1.0, diameter: 2.0, cost: 650,
            dragCoeff: 0.45, cnAlpha: 1.2, cpRatio: 0.50, failureRate: 0.005,
            controlTorque: 8_000, maxTempC: 1100, isHeatShield: false, impactTolerance: 10, isCommand: true
        ),
        PartDefinition(
            id: "reaction_wheel", name: "Gyro Reaction Wheel", category: .command,
            description: "High-authority fuel-free attitude stabilizer for orbital maneuvers.",
            dryMass: 45, height: 0.42, diameter: 1.0, cost: 450,
            dragCoeff: 0.04, failureRate: 0.008, controlTorque: 5200
        ),
        PartDefinition(
            id: "rcs_block", name: "RCS Thruster Ring", category: .command,
            description: "Gas-jet attitude & docking thrusters for crisp vacuum control. Configurable 2x–4x symmetry.",
            dryMass: 14, height: 0.36, diameter: 1.0, cost: 320,
            dragCoeff: 0.03, failureRate: 0.008, rcsTorque: 3200, isRCS: true
        ),
        PartDefinition(
            id: "engine_rcs", name: "RCS Thruster Pod (SFS)", category: .command,
            description: "1.5 t directional cold-gas thrusters for orbital docking & fine attitude.",
            dryMass: 50, widthUnits: 1, heightUnits: 1, height: 0.5, diameter: 0.5, cost: 250,
            dragCoeff: 0.02, thrust: 1.5 * 9800, isp: 120, failureRate: 0.01,
            controlTorque: 6_000, rcsTorque: 6_000, isRCS: true, maxTempC: 1100, impactTolerance: 8
        ),

        // MARK: Parachutes
        PartDefinition(
            id: "chute_drogue", name: "Drogue Chute", category: .chute,
            description: "High-speed stabilization chute. Opens safely up to 240 m/s.",
            dryMass: 25, height: 0.5, diameter: 1.0, cost: 250,
            dragCoeff: 0.04, chuteDragArea: 22.0, chuteMaxDeploySpeed: 240.0, failureRate: 0.015, maxTempC: 900
        ),
        PartDefinition(
            id: "chute_mk1", name: "Mk1 Parachute", category: .chute,
            description: "Main recovery canopy (90 m² drag area). Tears above 110 m/s.",
            dryMass: 55, height: 0.65, diameter: 1.0, cost: 400,
            dragCoeff: 0.05, chuteDragArea: 90.0, chuteMaxDeploySpeed: 110.0, failureRate: 0.02, maxTempC: 900
        ),
        PartDefinition(
            id: "chute_heavy", name: "Mk2 Cargo / Orbital Chute", category: .chute,
            description: "Heavy recovery canopy (600 m²) for orbital capsules and cargo stages.",
            dryMass: 95, height: 0.8, diameter: 1.5, cost: 750,
            dragCoeff: 0.06, chuteDragArea: 600.0, chuteMaxDeploySpeed: 120.0, failureRate: 0.02, maxTempC: 1000
        ),

        // MARK: Fuel Tanks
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
            id: "tank_6x4", name: "6-Wide Tank (20 t)", category: .tank,
            description: "SFS orbital stage tank: 18 t fuel, 2 t dry mass (90% fuel fraction).",
            dryMass: 2000, fuelMass: 18000, widthUnits: 6, heightUnits: 6, height: 3.0, diameter: 3.0, cost: 1100,
            dragCoeff: 0.07, failureRate: 0.01, maxTempC: 1100, impactTolerance: 10
        ),
        PartDefinition(
            id: "tank_6x8", name: "6-Wide Booster (45 t)", category: .tank,
            description: "SFS first-stage core tank: 40.5 t fuel, 4.5 t dry mass.",
            dryMass: 4500, fuelMass: 40500, widthUnits: 6, heightUnits: 12, height: 6.0, diameter: 3.0, cost: 2100,
            dragCoeff: 0.09, failureRate: 0.012, maxTempC: 1100, impactTolerance: 10
        ),
        PartDefinition(
            id: "tank_8x8", name: "8-Wide Heavy (80 t)", category: .tank,
            description: "Heavy-lift tank for Titan/Frontier cores: 72 t fuel, 8 t dry.",
            dryMass: 8000, fuelMass: 72000, widthUnits: 8, heightUnits: 12, height: 6.0, diameter: 4.0, cost: 3400,
            dragCoeff: 0.11, failureRate: 0.015, maxTempC: 1100, impactTolerance: 10
        ),

        // MARK: Staging & Docking
        PartDefinition(
            id: "decoupler_mk1", name: "Stage Decoupler", category: .decoupler,
            description: "Pyrotechnic ring that drops spent lower stages in flight.",
            dryMass: 55, height: 0.45, diameter: 1.0, cost: 350,
            dragCoeff: 0.05, failureRate: 0.02, isDecoupler: true
        ),
        PartDefinition(
            id: "docking_port", name: "Docking Port", category: .staging,
            description: "Magnetic capture ring to join spacecraft & stations in orbit.",
            dryMass: 250, widthUnits: 4, heightUnits: 1, height: 0.4, diameter: 2.0, cost: 700,
            dragCoeff: 0.08, failureRate: 0.01, maxTempC: 1200, impactTolerance: 10, isDockingPort: true
        ),

        // MARK: Fins
        PartDefinition(
            id: "fin_small", name: "Delta Fin Set", category: .fin,
            description: "Lightweight aerodynamic stabilizers. Configurable 2x–4x symmetry.",
            dryMass: 16, height: 1.1, diameter: 1.0, cost: 220,
            dragCoeff: 0.06, finSpan: 1.15, finRootChord: 1.1, finTipChord: 0.45, failureRate: 0.005, maxTempC: 1400
        ),
        PartDefinition(
            id: "fin_large", name: "Stabilizer Fin Set", category: .fin,
            description: "High-authority tail fins for tall multi-stage rockets.",
            dryMass: 26, height: 1.35, diameter: 1.0, cost: 380,
            dragCoeff: 0.09, finSpan: 1.45, finRootChord: 1.35, finTipChord: 0.55, failureRate: 0.006, maxTempC: 1500
        ),

        // MARK: Landing & Rover
        PartDefinition(
            id: "landing_legs", name: "Landing Legs", category: .landing,
            description: "Shock-absorbing struts. Raises safe touchdown limit when deployed.",
            dryMass: 70, height: 0.65, diameter: 1.0, cost: 480,
            dragCoeff: 0.06, failureRate: 0.01, safeLandingBonus: 10.0, isDeployable: true,
            maxTempC: 1200, impactTolerance: 12.5, isLandingLeg: true
        ),
        PartDefinition(
            id: "rover_wheels", name: "Rover Wheels", category: .landing,
            description: "Powered surface wheels surviving impacts up to 60 m/s.",
            dryMass: 350, widthUnits: 2, heightUnits: 2, height: 1.0, diameter: 1.0, cost: 500,
            dragCoeff: 0.06, failureRate: 0.01, maxTempC: 1100, impactTolerance: 60.0, isRoverWheel: true
        ),

        // MARK: Thermal & Utility
        PartDefinition(
            id: "heat_shield", name: "Ablative Heat Shield", category: .utility,
            description: "Protects capsules during high-speed atmospheric reentry (3200 K limit).",
            dryMass: 65, height: 0.35, diameter: 1.12, cost: 420,
            dragCoeff: 0.09, failureRate: 0.005, heatTolerance: 3200, maxTempC: 2927, isHeatShield: true, impactTolerance: 14
        ),
        PartDefinition(
            id: "heat_shield_6", name: "6-Wide Heat Shield", category: .utility,
            description: "Heavy ablative shield surviving 4,500 °C orbital reentry plasma.",
            dryMass: 400, widthUnits: 6, heightUnits: 1, height: 0.4, diameter: 3.0, cost: 550,
            dragCoeff: 0.12, failureRate: 0.004, heatTolerance: 4773, maxTempC: 4500, isHeatShield: true, impactTolerance: 14
        ),
        PartDefinition(
            id: "fairing_6", name: "Payload Fairing", category: .utility,
            description: "Clamshell shroud that shields orbital payloads and splits cleanly in vacuum.",
            dryMass: 450, widthUnits: 6, heightUnits: 6, height: 3.0, diameter: 3.0, cost: 600,
            dragCoeff: 0.18, cnAlpha: 1.5, cpRatio: 0.45, failureRate: 0.01, maxTempC: 1600, isFairing: true
        ),
        PartDefinition(
            id: "solar_panel", name: "Solar Array", category: .utility,
            description: "Deployable photovoltaic wings for orbital stations and probes.",
            dryMass: 32, height: 0.40, diameter: 1.0, cost: 380,
            dragCoeff: 0.04, failureRate: 0.008, isDeployable: true, maxTempC: 900, impactTolerance: 6
        ),

        // MARK: Engines (Apogee Lab + Full SFS Lineup)
        PartDefinition(
            id: "engine_micro", name: "Pebble-5 Thruster", category: .engine,
            description: "Low-thrust gimbaled engine for lunar hops and landers.",
            dryMass: 65, height: 0.7, diameter: 1.0, cost: 300,
            dragCoeff: 0.05, thrust: 5000, isp: 220, failureRate: 0.025, gimbalDegrees: 5.0
        ),
        PartDefinition(
            id: "engine_spark", name: "Spark-18 Engine", category: .engine,
            description: "Reliable 18 kN gimbaled sounding-rocket motor.",
            dryMass: 95, height: 0.85, diameter: 1.0, cost: 650,
            dragCoeff: 0.06, thrust: 18000, isp: 215, failureRate: 0.03, gimbalDegrees: 4.5
        ),
        PartDefinition(
            id: "engine_kestrel", name: "Kestrel-45 Engine", category: .engine,
            description: "Mid-range 45 kN liquid engine with strong sea-level thrust and TVC.",
            dryMass: 220, height: 1.3, diameter: 1.0, cost: 1300,
            dragCoeff: 0.08, thrust: 45000, isp: 255, failureRate: 0.035, gimbalDegrees: 5.5
        ),
        PartDefinition(
            id: "engine_booster_srb", name: "SRB-95 Solid Booster", category: .engine,
            description: "Raw 95 kN solid liftoff thrust. No gimbal — rely on fins or RCS.",
            dryMass: 280, height: 1.55, diameter: 1.0, cost: 1200,
            dragCoeff: 0.10, thrust: 95000, isp: 210, failureRate: 0.028, gimbalDegrees: 0.0, isSolidBooster: true
        ),
        PartDefinition(
            id: "engine_titan", name: "Titan-110 Heavy", category: .engine,
            description: "High-thrust 110 kN gimbaled booster engine for heavy orbital launches.",
            dryMass: 450, height: 1.8, diameter: 1.0, cost: 2500,
            dragCoeff: 0.11, thrust: 110000, isp: 285, failureRate: 0.045, gimbalDegrees: 6.0
        ),
        PartDefinition(
            id: "engine_valiant", name: "Valiant-30 Vacuum", category: .engine,
            description: "High-Isp (340 s) orbital insertion engine with wide ±8° gimbal.",
            dryMass: 135, height: 1.1, diameter: 1.0, cost: 1150,
            dragCoeff: 0.06, thrust: 30000, isp: 340, failureRate: 0.022, gimbalDegrees: 8.0
        ),
        PartDefinition(
            id: "engine_hawk", name: "Hawk Engine (120 t)", category: .engine,
            description: "SFS 120 tf workhorse first-stage booster (Isp 240 s, 3° gimbal).",
            dryMass: 3500, widthUnits: 4, heightUnits: 4, height: 2.0, diameter: 2.0, cost: 1800,
            dragCoeff: 0.08, thrust: 120 * 9800, isp: 240, failureRate: 0.025, gimbalDegrees: 3.0, maxTempC: 1600, impactTolerance: 8
        ),
        PartDefinition(
            id: "engine_kolibri", name: "Kolibri Engine (15 t)", category: .engine,
            description: "SFS 15 tf ultra-light vacuum & lunar lander thruster (Isp 260 s).",
            dryMass: 500, widthUnits: 2, heightUnits: 2, height: 1.0, diameter: 1.0, cost: 850,
            dragCoeff: 0.05, thrust: 15 * 9800, isp: 260, failureRate: 0.02, gimbalDegrees: 4.0, maxTempC: 1400, impactTolerance: 8
        ),
        PartDefinition(
            id: "engine_frontier", name: "Frontier Engine (100 t)", category: .engine,
            description: "SFS 100 tf heavy vacuum transfer engine (Isp 290 s).",
            dryMass: 6000, widthUnits: 6, heightUnits: 4, height: 2.0, diameter: 3.0, cost: 3100,
            dragCoeff: 0.09, thrust: 100 * 9800, isp: 290, failureRate: 0.025, gimbalDegrees: 3.5, maxTempC: 1600, impactTolerance: 8
        ),
        PartDefinition(
            id: "engine_titan_sfs", name: "Titan Engine (400 t)", category: .engine,
            description: "SFS 400 tf super-heavy first-stage engine (Isp 240 s).",
            dryMass: 12000, widthUnits: 8, heightUnits: 6, height: 3.0, diameter: 4.0, cost: 4200,
            dragCoeff: 0.12, thrust: 400 * 9800, isp: 240, failureRate: 0.03, gimbalDegrees: 3.0, maxTempC: 1700, impactTolerance: 9
        ),
        PartDefinition(
            id: "engine_valiant_sfs", name: "Valiant Engine (40 t)", category: .engine,
            description: "SFS 40 tf efficient upper-stage & lander engine (Isp 280 s, 4° gimbal).",
            dryMass: 2000, widthUnits: 4, heightUnits: 3, height: 1.5, diameter: 2.0, cost: 1400,
            dragCoeff: 0.06, thrust: 40 * 9800, isp: 280, failureRate: 0.02, gimbalDegrees: 4.0, maxTempC: 1500, impactTolerance: 8
        ),
        PartDefinition(
            id: "engine_srb", name: "Solid Rocket Booster (50 t)", category: .engine,
            description: "SFS 50 tf strap-on solid kick motor (8.5 t fuel). Cannot throttle or shut off.",
            dryMass: 1500, fuelMass: 8500, widthUnits: 4, heightUnits: 8, height: 4.0, diameter: 2.0, cost: 900,
            dragCoeff: 0.10, thrust: 50 * 9800, isp: 180, failureRate: 0.02, gimbalDegrees: 0.0, isSolidBooster: true, maxTempC: 1500, impactTolerance: 10
        ),
        PartDefinition(
            id: "engine_ion", name: "Dawn-X Ion Thruster", category: .engine,
            description: "Ultra-high-efficiency xenon drive (1,850 s Isp). Locked in Challenge Mode.",
            dryMass: 85, height: 0.9, diameter: 0.8, cost: 3400,
            dragCoeff: 0.07, thrust: 1200, isp: 1850, failureRate: 0.01, gimbalDegrees: 3.0, lockedInChallenge: true
        )
    ])
}
