import Foundation

public enum StatsCalculator {
    public static let g0: Double = 9.80665

    /// Splits the top-to-bottom parts array into stages, ordered from Stage 1 (bottom) to top stage.
    /// Every decoupler begins a lower stage beneath it (and the decoupler drops with that lower stage).
    public static func stageGroups(for design: RocketDesign, catalog: PartCatalog) -> [[Int]] {
        guard !design.parts.isEmpty else { return [] }
        var topDownGroups: [[Int]] = [[]]

        for (index, placed) in design.parts.enumerated() {
            let def = catalog.part(id: placed.partId)
            if def?.isDecoupler == true {
                if !topDownGroups[topDownGroups.count - 1].isEmpty {
                    topDownGroups.append([index])
                } else {
                    topDownGroups[topDownGroups.count - 1].append(index)
                }
            } else {
                topDownGroups[topDownGroups.count - 1].append(index)
            }
        }

        // Reverse so index 0 is Stage 1 (bottom launch stage)
        return topDownGroups.reversed()
    }

    /// SFS SolarSystem overload supporting all 13 celestial bodies and Normal/Hard difficulty scaling.
    public static func calculate(
        design: RocketDesign,
        body: CelestialBodySpec,
        catalog: PartCatalog,
        difficulty: DifficultyMode = .normal
    ) -> RocketStats {
        let compatBody: CelestialBody = {
            switch body.id {
            case .moon: return .moon
            case .mars: return .mars
            default: return .earth
            }
        }()
        let env = SimulationEnvironment(
            body: compatBody,
            windSpeed: 0,
            airDensityMultiplier: 1.0,
            randomFailuresEnabled: false,
            orbitalMode: true
        )
        return calculateInternal(
            design: design,
            gravity: body.surfaceGravity,
            rho0: body.airDensity(atAltitude: 0, difficulty: difficulty),
            bodyName: body.name,
            hasAtmosphere: body.baseAirDensity > 0,
            environment: env,
            catalog: catalog
        )
    }

    public static func calculate(
        design: RocketDesign,
        environment: SimulationEnvironment,
        catalog: PartCatalog
    ) -> RocketStats {
        calculateInternal(
            design: design,
            gravity: environment.body.gravity,
            rho0: environment.airDensity(atAltitude: 0),
            bodyName: environment.body.displayName,
            hasAtmosphere: environment.body.baseAirDensity > 0,
            environment: environment,
            catalog: catalog
        )
    }

    private static func calculateInternal(
        design: RocketDesign,
        gravity: Double,
        rho0: Double,
        bodyName: String,
        hasAtmosphere: Bool,
        environment: SimulationEnvironment,
        catalog: PartCatalog
    ) -> RocketStats {
        let resolved: [(index: Int, placed: PlacedPart, def: PartDefinition)] = design.parts.enumerated().compactMap { idx, placed in
            guard let def = catalog.part(id: placed.partId) else { return nil }
            return (idx, placed, def)
        }

        guard !resolved.isEmpty else {
            return RocketStats(
                wetMass: 0, dryMass: 0, fuelMass: 0, totalCost: 0,
                totalHeight: 0, referenceDiameter: 1.0, launchThrust: 0,
                launchTWR: 0, totalDeltaV: 0, centerOfMassWet: 0,
                centerOfMassDry: 0, centerOfPressure: 0,
                stabilityMarginCalibers: 0, stabilityMarginDryCalibers: 0,
                estimatedLandingSpeed: nil, stages: [],
                warnings: [
                    PreflightWarning(
                        id: "empty", severity: .critical,
                        title: "No Parts",
                        detail: "Add a nose cone, fuel tank, fins, and an engine to begin."
                    )
                ]
            )
        }

        let aero = computeMassAndBarrowman(resolved: resolved)
        let groups = stageGroups(for: design, catalog: catalog)

        // Compute per-stage summaries from bottom (index 0) up to top
        var stageSummaries: [StageSummary] = []
        var totalDeltaV = 0.0

        for stageIdx in 0..<groups.count {
            let currentIndices = groups[stageIdx]
            let currentItems = currentIndices.compactMap { idx in resolved.first { $0.index == idx } }

            let stageDry = currentItems.reduce(0.0) { $0 + partDryMass($1.placed, $1.def) }
            let stageFuel = currentItems.reduce(0.0) { $0 + $1.def.fuelMass * $1.placed.fuelFillPercent }
            let stageThrust = currentItems.reduce(0.0) { sum, item in
                guard item.def.thrust > 0, !item.def.isRCS, item.placed.engineEnabled else { return sum }
                return sum + item.def.thrust
            }
            let massFlow = currentItems.reduce(0.0) { sum, item in
                guard item.def.thrust > 0, !item.def.isRCS, item.placed.engineEnabled, item.def.isp > 0 else { return sum }
                return sum + item.def.thrust / (item.def.isp * g0)
            }
            let effectiveIsp = massFlow > 0 ? stageThrust / (massFlow * g0) : 0
            let burnTime = massFlow > 0 ? stageFuel / massFlow : 0

            let carriedIndices = groups[stageIdx...].flatMap { $0 }
            let carriedItems = carriedIndices.compactMap { idx in resolved.first { $0.index == idx } }
            let startMass = carriedItems.reduce(0.0) { $0 + partDryMass($1.placed, $1.def) + $1.def.fuelMass * $1.placed.fuelFillPercent }
            let endMass = max(1.0, startMass - stageFuel)

            let dv: Double
            if stageThrust > 0 && effectiveIsp > 0 && stageFuel > 0 && startMass > endMass {
                dv = effectiveIsp * g0 * log(startMass / endMass)
            } else {
                dv = 0
            }
            totalDeltaV += dv

            let stageWeight = startMass * gravity
            let twr = stageWeight > 0 ? stageThrust / stageWeight : 0

            stageSummaries.append(StageSummary(
                stageNumber: stageIdx + 1,
                partIndices: currentIndices,
                dryMass: stageDry,
                fuelMass: stageFuel,
                thrust: stageThrust,
                effectiveIsp: effectiveIsp,
                burnTime: burnTime,
                deltaV: dv,
                initialTWR: twr
            ))
        }

        let launchThrust = stageSummaries.first?.thrust ?? 0
        let launchTWR = stageSummaries.first?.initialTWR ?? 0
        let totalCost = resolved.reduce(0) { $0 + $1.def.cost }

        // Estimate terminal speed of top stage (recovery stage) under its largest chute on current body
        let topStageIndices = Set(groups.last ?? [])
        let topStageItems = resolved.filter { topStageIndices.contains($0.index) }
        let recoveryDryMass = topStageItems.reduce(0.0) { $0 + partDryMass($1.placed, $1.def) }
        let largestChuteArea = topStageItems.map(\.def.chuteDragArea).max() ?? 0
        let estimatedLandingSpeed: Double?
        if largestChuteArea > 0 && rho0 > 0 && recoveryDryMass > 0 {
            estimatedLandingSpeed = sqrt((2.0 * recoveryDryMass * gravity) / (rho0 * largestChuteArea))
        } else {
            estimatedLandingSpeed = nil
        }

        let totalControlTorque = resolved.reduce(0.0) { $0 + $1.def.controlTorque }
        let totalRCSTorque = resolved.reduce(0.0) { sum, item in
            guard item.def.isRCS else { return sum }
            let base = max(item.def.rcsTorque, 1200.0)
            let count = item.def.id == "rcs_block" ? Double(max(2, item.placed.symmetry)) : 1.0
            return sum + base * count
        }
        let landingBonus = resolved.map(\.def.safeLandingBonus).max() ?? 0
        let safeLandingLimit = resolved.contains(where: { $0.def.isRoverWheel }) ? 60.0 : (12.0 + landingBonus)
        let maxHeatTolerance = max(1600.0, resolved.map(\.def.heatTolerance).max() ?? 0)

        let warnings = buildWarnings(
            resolved: resolved,
            stages: stageSummaries,
            aero: aero,
            launchTWR: launchTWR,
            estimatedLandingSpeed: estimatedLandingSpeed,
            bodyName: bodyName,
            hasAtmosphere: hasAtmosphere,
            rho0: rho0
        )

        return RocketStats(
            wetMass: aero.wetMass,
            dryMass: aero.dryMass,
            fuelMass: aero.fuelMass,
            totalCost: totalCost,
            totalHeight: aero.totalHeight,
            referenceDiameter: aero.referenceDiameter,
            launchThrust: launchThrust,
            launchTWR: launchTWR,
            totalDeltaV: totalDeltaV,
            centerOfMassWet: aero.cgWet,
            centerOfMassDry: aero.cgDry,
            centerOfPressure: aero.cp,
            stabilityMarginCalibers: aero.marginWetCalibers,
            stabilityMarginDryCalibers: aero.marginDryCalibers,
            estimatedLandingSpeed: estimatedLandingSpeed,
            stages: stageSummaries,
            warnings: warnings,
            totalControlTorque: totalControlTorque,
            totalRCSTorque: totalRCSTorque,
            safeLandingSpeedLimit: safeLandingLimit,
            maxHeatTolerance: maxHeatTolerance
        )
    }

    public struct AeroProperties: Sendable {
        public let wetMass: Double
        public let dryMass: Double
        public let fuelMass: Double
        public let totalHeight: Double
        public let referenceDiameter: Double
        public let cgWet: Double
        public let cgDry: Double
        public let cgLateralX: Double
        public let cp: Double
        public let totalCnAlpha: Double
        public let axialCd: Double
        public let momentOfInertia: Double

        public var marginWetCalibers: Double {
            guard referenceDiameter > 0 else { return 0 }
            return (cp - cgWet) / referenceDiameter
        }

        public var marginDryCalibers: Double {
            guard referenceDiameter > 0 else { return 0 }
            return (cp - cgDry) / referenceDiameter
        }
    }

    public static func partDryMass(_ placed: PlacedPart, _ def: PartDefinition) -> Double {
        if def.finSpan > 0 || def.id == "rcs_block" {
            return def.dryMass * Double(max(2, placed.symmetry))
        }
        return def.dryMass
    }

    /// Fast vertical-flight estimate (m) for pre-flight mission planning (auto-stages cleanly at burnout).
    public static func estimateApogee(
        design: RocketDesign,
        environment: SimulationEnvironment,
        catalog: PartCatalog
    ) -> Double {
        let calmEnv = SimulationEnvironment(
            body: environment.body,
            windSpeed: 0,
            airDensityMultiplier: environment.airDensityMultiplier,
            randomFailuresEnabled: false
        )
        let sim = RocketSimulator(design: design, environment: calmEnv, seed: 42, catalog: catalog)
        let maxSteps = Int(180.0 / RocketSimulator.fixedDeltaTime)
        var steps = 0
        while !sim.isFinished && !sim.hasPassedApogee && steps < maxSteps {
            if sim.activeStageFuelRemaining <= 0.001 && sim.canStage {
                sim.triggerStageSeparation()
            }
            sim.step()
            steps += 1
        }
        return sim.maxAltitude
    }

    /// Computes mass properties and simplified Barrowman Center of Pressure (in meters from nose tip).
    public static func computeMassAndBarrowman(
        resolved: [(index: Int, placed: PlacedPart, def: PartDefinition)],
        fuelScaleByIndex: [Int: Double]? = nil
    ) -> AeroProperties {
        let centerlineDiameter = resolved.filter { $0.placed.gridX == 0 }.map(\.def.diameter).max()
        let refDiameter = centerlineDiameter ?? resolved.map(\.def.diameter).max() ?? 1.0
        let radius = refDiameter * 0.5

        var cursorY = 0.0
        var wetMass = 0.0
        var dryMass = 0.0
        var fuelMass = 0.0
        var wetMoment = 0.0
        var dryMoment = 0.0
        var lateralMomentX = 0.0

        var sumCnAlpha = 0.0
        var sumCnX = 0.0
        var axialCd = 0.0

        var partCentroids: [(mass: Double, y: Double, x: Double, h: Double)] = []

        for item in resolved {
            let def = item.def
            let h = def.height
            let isSideMounted = item.placed.gridX != 0
            // Centerline parts advance the stack cursor; side-mounted parts sit at gridY*0.5.
            let leadingEdge: Double
            if isSideMounted {
                leadingEdge = max(0, Double(item.placed.gridY) * 0.5) - item.placed.offsetY
            } else {
                leadingEdge = cursorY - item.placed.offsetY
            }
            let center = leadingEdge + h * 0.5
            let latX = item.placed.offsetX + Double(item.placed.gridX) * 0.5
            let latDist = hypot(item.placed.offsetX, item.placed.offsetZ)

            let dMass = partDryMass(item.placed, def)
            let fuelFactor = fuelScaleByIndex?[item.index] ?? item.placed.fuelFillPercent
            let fMass = def.fuelMass * max(0, min(1, fuelFactor))
            let totalPartMass = dMass + fMass

            dryMass += dMass
            fuelMass += fMass
            wetMass += totalPartMass
            dryMoment += dMass * center
            wetMoment += totalPartMass * center
            lateralMomentX += totalPartMass * latX
            partCentroids.append((totalPartMass, center, latX, h))

            let protrusionDrag = latDist > refDiameter * 0.15 ? min(0.65, (latDist / refDiameter) * 0.32) : 0
            axialCd += def.dragCoeff + protrusionDrag

            // Barrowman aerodynamic lifting surfaces (nose cones, capsules, fairings)
            if def.category == .nose || (def.isCommand && def.cnAlpha > 0) || def.isFairing {
                let cn = max(def.cnAlpha, 2.0)
                let xcp = leadingEdge + def.cpRatio * h
                sumCnAlpha += cn
                sumCnX += cn * xcp
            } else if def.finSpan > 0 {
                let nFins = Double(max(2, item.placed.symmetry))
                let s = def.finSpan
                let cr = def.finRootChord
                let ct = def.finTipChord
                let sweepMid = (cr - ct) * 0.5
                let lf = sqrt(s * s + sweepMid * sweepMid)
                let kfb = 1.0 + radius / max(0.01, s + radius)
                let denom = 1.0 + sqrt(1.0 + pow((2.0 * lf) / max(0.01, cr + ct), 2.0))
                let cnFins = kfb * (4.0 * nFins * pow(s / refDiameter, 2.0)) / denom

                let xRootToMid = (cr - ct) * 0.5
                let term1 = (xRootToMid / 3.0) * ((cr + 2.0 * ct) / max(0.01, cr + ct))
                let term2 = (1.0 / 6.0) * (cr + ct - (cr * ct) / max(0.01, cr + ct))
                let xcp = leadingEdge + term1 + term2

                sumCnAlpha += cnFins
                sumCnX += cnFins * xcp
            }

            if !isSideMounted {
                cursorY += h
            }
        }

        if sumCnAlpha < 0.01 {
            sumCnAlpha = 2.0
            sumCnX = 2.0 * min(0.5, max(1.0, cursorY) * 0.25)
            axialCd += 0.55
        }

        let totalHeight = max(1.0, cursorY)
        let cgWet = wetMass > 0 ? wetMoment / wetMass : totalHeight * 0.5
        let cgDry = dryMass > 0 ? dryMoment / dryMass : totalHeight * 0.5
        let cgLateralX = wetMass > 0 ? lateralMomentX / wetMass : 0
        let cp = sumCnX / sumCnAlpha

        let inertia = max(50.0, partCentroids.reduce(0.0) { acc, p in
            let distY = p.y - cgWet
            let distX = p.x - cgLateralX
            return acc + p.mass * (distY * distY + distX * distX + (p.h * p.h) / 12.0 + (radius * radius) / 4.0)
        })

        return AeroProperties(
            wetMass: wetMass,
            dryMass: dryMass,
            fuelMass: fuelMass,
            totalHeight: totalHeight,
            referenceDiameter: refDiameter,
            cgWet: cgWet,
            cgDry: cgDry,
            cgLateralX: cgLateralX,
            cp: cp,
            totalCnAlpha: sumCnAlpha,
            axialCd: max(0.20, axialCd),
            momentOfInertia: inertia
        )
    }

    private static func buildWarnings(
        resolved: [(index: Int, placed: PlacedPart, def: PartDefinition)],
        stages: [StageSummary],
        aero: AeroProperties,
        launchTWR: Double,
        estimatedLandingSpeed: Double?,
        bodyName: String,
        hasAtmosphere: Bool,
        rho0: Double
    ) -> [PreflightWarning] {
        var warnings: [PreflightWarning] = []

        if (stages.first?.thrust ?? 0) <= 0 {
            warnings.append(PreflightWarning(
                id: "no_engine", severity: .critical,
                title: "No Launch Engine",
                detail: "Stage 1 needs an armed engine at the bottom of the stack."
            ))
        } else if launchTWR < 1.0 {
            warnings.append(PreflightWarning(
                id: "low_twr", severity: .critical,
                title: "Too Heavy to Lift Off",
                detail: String(format: "TWR is %.2f on %@. Needs > 1.0 to leave the pad.", launchTWR, bodyName)
            ))
        } else if launchTWR < 1.25 {
            warnings.append(PreflightWarning(
                id: "sluggish_twr", severity: .caution,
                title: "Sluggish Liftoff",
                detail: String(format: "TWR %.2f will accelerate slowly and drift in wind.", launchTWR)
            ))
        }

        if (stages.first?.fuelMass ?? 0) <= 0 {
            warnings.append(PreflightWarning(
                id: "no_fuel", severity: .critical,
                title: "No Propellant in Stage 1",
                detail: "Add a fuel tank to the launch stage."
            ))
        }

        if hasAtmosphere && rho0 > 0.05 {
            if aero.marginWetCalibers < 0.0 {
                warnings.append(PreflightWarning(
                    id: "unstable", severity: .critical,
                    title: "Aerodynamically Unstable",
                    detail: String(format: "Stability margin is %.2f cal (CP ahead of CoM). Add tail fins.", aero.marginWetCalibers)
                ))
            } else if aero.marginWetCalibers < 0.5 {
                warnings.append(PreflightWarning(
                    id: "marginal_stability", severity: .caution,
                    title: "Marginal Stability",
                    detail: String(format: "Stability margin is %.2f cal. Add larger fins for wind safety.", aero.marginWetCalibers)
                ))
            } else if aero.marginWetCalibers > 3.5 {
                warnings.append(PreflightWarning(
                    id: "overstable", severity: .info,
                    title: "Overstable",
                    detail: String(format: "Margin %.2f cal will weathercock aggressively into crosswinds.", aero.marginWetCalibers)
                ))
            }
        }

        let hasChute = resolved.contains { $0.def.chuteDragArea > 0 }
        if !hasChute && hasAtmosphere && rho0 > 0.5 {
            warnings.append(PreflightWarning(
                id: "no_chute", severity: .caution,
                title: "No Parachute",
                detail: "Without a parachute, the rocket will impact at high speed."
            ))
        } else if let vLand = estimatedLandingSpeed, vLand > 12.0 {
            warnings.append(PreflightWarning(
                id: "fast_landing", severity: .caution,
                title: "Hard Landing Expected",
                detail: String(format: "Est. descent %.1f m/s exceeds safe 12 m/s touchdown.", vLand)
            ))
        }

        let firstDef = resolved.first?.def
        if firstDef?.category != .nose && firstDef?.isCommand != true && firstDef?.chuteDragArea == 0 {
            warnings.append(PreflightWarning(
                id: "no_nose", severity: .info,
                title: "Missing Nose Cone / Pod",
                detail: "Adding a nose cone or crew capsule lowers drag and helps stabilize flight."
            ))
        }

        let noseCount = resolved.filter { $0.def.category == .nose || $0.def.id == "pod_capsule" || $0.def.id == "capsule_mk1" }.count
        if noseCount > 1 {
            warnings.append(PreflightWarning(
                id: "duplicate_nose", severity: .caution,
                title: "Multiple Nose Cones",
                detail: "Found \(noseCount) nose cones/capsules. Extra noses add dead mass and drag."
            ))
        }

        if resolved.first?.def.isDecoupler == true || resolved.last?.def.isDecoupler == true {
            warnings.append(PreflightWarning(
                id: "orphan_decoupler", severity: .caution,
                title: "Orphan Decoupler",
                detail: "A decoupler should sit between two stages, not at the tip or tail."
            ))
        }

        if hasChute && stages.count > 1 {
            let topStageIndices = Set(stages.last?.partIndices ?? [])
            let topHasChute = resolved.contains { topStageIndices.contains($0.index) && $0.def.chuteDragArea > 0 }
            if !topHasChute {
                warnings.append(PreflightWarning(
                    id: "buried_chute", severity: .critical,
                    title: "Chute in Dropped Stage",
                    detail: "Move your parachute above the decoupler so it stays with the recovery stage."
                ))
            }
        }

        for stage in stages {
            let stageItems = stage.partIndices.compactMap { idx in resolved.first { $0.index == idx } }
            let hasEngine = stageItems.contains { $0.def.category == .engine }
            let hasFuel = stageItems.contains { $0.def.fuelMass > 0 }
            if hasEngine && !hasFuel && stage.stageNumber > 1 {
                warnings.append(PreflightWarning(
                    id: "upper_no_fuel_\(stage.stageNumber)", severity: .caution,
                    title: "Stage \(stage.stageNumber) Missing Fuel",
                    detail: "Stage \(stage.stageNumber) has an engine but no fuel tank."
                ))
            }
            if hasFuel && !hasEngine && stage.stageNumber > 1 {
                warnings.append(PreflightWarning(
                    id: "upper_no_engine_\(stage.stageNumber)", severity: .info,
                    title: "Stage \(stage.stageNumber) Fuel Unused",
                    detail: "Stage \(stage.stageNumber) carries a tank with no engine."
                ))
            }
            let centerlineItems = stageItems.filter { $0.placed.gridX == 0 }
            if let firstEnginePos = centerlineItems.firstIndex(where: { $0.def.category == .engine }),
               let lastTankPos = centerlineItems.lastIndex(where: { $0.def.category == .tank }),
               firstEnginePos < lastTankPos {
                warnings.append(PreflightWarning(
                    id: "engine_above_tank_\(stage.stageNumber)", severity: .caution,
                    title: "Engine Above Tank (Stage \(stage.stageNumber))",
                    detail: "Place fuel tanks above the engine for proper inline stacking."
                ))
            }
        }

        // Only flag 3D offset detachment (intentional 2D gridX mounts for RCS/legs/SRBs/solar are expected)
        let detachedParts = resolved.filter { item in
            hypot(item.placed.offsetX, item.placed.offsetZ) > aero.referenceDiameter * 0.75
                || abs(item.placed.offsetY) > 0.45
        }
        if !detachedParts.isEmpty {
            warnings.append(PreflightWarning(
                id: "detached_part", severity: .caution,
                title: "Detached Part (\(detachedParts.count))",
                detail: "One or more parts are offset far from the rocket stack. Use Snap Stack if unintended."
            ))
        }

        let offAxisEngines = resolved.filter { item in
            item.def.category == .engine && item.placed.gridX == 0 && hypot(item.placed.offsetX, item.placed.offsetZ) > 0.08
        }
        if !offAxisEngines.isEmpty {
            warnings.append(PreflightWarning(
                id: "off_axis_engine", severity: .critical,
                title: "Off-Axis Engine Torque",
                detail: "Engine is shifted off-centerline (X/Z), which induces spin/flip torque during thrust."
            ))
        }

        return warnings
    }
}
