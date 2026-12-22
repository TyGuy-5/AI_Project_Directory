import Foundation

public enum DiagnosticEngine {
    public static func diagnose(
        design: RocketDesign,
        stats: RocketStats,
        environment: SimulationEnvironment,
        outcome: FlightOutcome,
        maxAltitude: Double,
        landingSpeed: Double,
        events: [FlightEvent],
        catalog: PartCatalog
    ) -> Diagnosis {
        let anomaly = events.first(where: \.isAnomaly)

        // 1. Failed to lift off
        if outcome == .failedToLiftOff {
            let fixes = makeThrustFixes(design: design, stats: stats, environment: environment, catalog: catalog)
            let explanation: String
            if stats.launchThrust <= 0 {
                explanation = "Stage 1 had no active engine to produce thrust."
            } else if stats.stages.first?.fuelMass ?? 0 <= 0 {
                explanation = "The launch engine had no fuel tank in Stage 1."
            } else {
                explanation = String(
                    format: "Launch thrust (%.1f kN) was less than the rocket's weight on %@ (TWR %.2f). You need TWR above 1.0 to leave the pad.",
                    stats.launchThrust / 1000.0, environment.body.displayName, stats.launchTWR
                )
            }
            return Diagnosis(
                severity: .failure,
                headline: "Did Not Lift Off",
                explanation: explanation,
                keyMetricSummary: String(format: "TWR %.2f • Mass %.0f kg", stats.launchTWR, stats.wetMass),
                anomalyTime: anomaly?.time ?? 0,
                suggestedFixes: fixes
            )
        }

        // 2. Aerodynamic Tumble
        if let tumble = events.first(where: { $0.kind == .tumbleDetected }) {
            let fixes = makeStabilityFixes(design: design, stats: stats, environment: environment, catalog: catalog)
            let explanation: String
            if stats.stabilityMarginCalibers < 0.2 {
                explanation = String(
                    format: "It tumbled at T+%.1fs because the center of pressure was ahead of the center of mass (margin %.2f calibers). Aerodynamic force amplified every tiny tilt instead of correcting it.",
                    tumble.time, stats.stabilityMarginCalibers
                )
            } else {
                explanation = String(
                    format: "It lost attitude control at T+%.1fs (margin %.2f calibers) under wind and dynamic pressure. Increasing tail fin authority will stabilize the flight.",
                    tumble.time, stats.stabilityMarginCalibers
                )
            }
            return Diagnosis(
                severity: .failure,
                headline: "Aerodynamic Tumble",
                explanation: explanation,
                keyMetricSummary: String(format: "Stability %.2f cal • Max Alt %.0f m", stats.stabilityMarginCalibers, maxAltitude),
                anomalyTime: tumble.time,
                suggestedFixes: fixes
            )
        }

        // 3. Chute Torn
        if outcome == .overheated {
            return Diagnosis(
                severity: .failure,
                headline: "Reentry Overheat",
                explanation: String(
                    format: "Atmospheric entry heating exceeded the vehicle's %.0f K thermal limit. Add an Ablative Heat Shield, use a Crew Capsule, or slow down retrograde before descending.",
                    stats.maxHeatTolerance
                ),
                keyMetricSummary: String(format: "Max Alt %.0f m • Limit %.0f K", maxAltitude, stats.maxHeatTolerance),
                anomalyTime: anomaly?.time,
                suggestedFixes: []
            )
        }

        if let torn = events.first(where: { $0.kind == .chuteTorn }) {
            let fixes = [
                SuggestedFix(
                    id: "fix_add_drogue",
                    buttonTitle: "Add Drogue Chute",
                    previewDetail: "Slows descent safely up to 240 m/s before main canopy opens.",
                    action: .addDrogueChute
                )
            ]
            return Diagnosis(
                severity: .failure,
                headline: "Parachute Shredded",
                explanation: "The parachute deployed while moving too fast at T+\(String(format: "%.1f", torn.time))s, ripping the canopy apart. Wait until closer to apogee or add a high-speed Drogue Chute.",
                keyMetricSummary: String(format: "Impact %.1f m/s • Max Alt %.0f m", landingSpeed, maxAltitude),
                anomalyTime: torn.time,
                suggestedFixes: fixes
            )
        }

        // 4. Random Flameout / Mechanical Failure
        if let flameout = events.first(where: { $0.kind == .flameout }) {
            return Diagnosis(
                severity: outcome == .landedSafely ? .warning : .failure,
                headline: "Engine Flameout",
                explanation: String(
                    format: "A seeded random engine failure cut thrust at T+%.1fs (altitude %.0f m). Replaying with the same seed reproduces this exact failure.",
                    flameout.time, flameout.altitude
                ),
                keyMetricSummary: String(format: "Max Alt %.0f m • Touchdown %.1f m/s", maxAltitude, landingSpeed),
                anomalyTime: flameout.time,
                suggestedFixes: []
            )
        }

        // 5. Hard Impact / Crash
        if outcome == .crashed {
            let hasChute = design.parts.contains { catalog.part(id: $0.partId)?.category == .chute }
            let chuteDeployed = events.contains { $0.kind == .chuteDeployed }
            var fixes: [SuggestedFix] = []
            let explanation: String

            if environment.body == .moon {
                explanation = String(
                    format: "Impacted the lunar surface at %.1f m/s. The Moon has no atmosphere for parachutes; reaching the target apogee window is the primary goal.",
                    landingSpeed
                )
            } else if !hasChute {
                explanation = String(
                    format: "Impacted at %.1f m/s because there is no parachute aboard to slow descent.",
                    landingSpeed
                )
                fixes.append(SuggestedFix(
                    id: "fix_add_mk1",
                    buttonTitle: "Add Mk1 Parachute",
                    previewDetail: "Adds 90 m² canopy to bring descent speed below 12 m/s.",
                    action: .addParachute(partId: "chute_mk1")
                ))
            } else if !chuteDeployed {
                explanation = String(
                    format: "Impacted at %.1f m/s with the parachute still stowed. Deploy the chute after apogee once speed drops below its limit.",
                    landingSpeed
                )
            } else {
                explanation = String(
                    format: "Even with the parachute open, touchdown speed was %.1f m/s (safe limit is 12 m/s). The recovery stage is too heavy for this canopy.",
                    landingSpeed
                )
                fixes.append(SuggestedFix(
                    id: "fix_add_heavy_chute",
                    buttonTitle: "Upgrade to Mk2 Cargo Chute",
                    previewDetail: "Doubles drag area to 180 m² for heavy upper stages.",
                    action: .addParachute(partId: "chute_heavy")
                ))
            }

            return Diagnosis(
                severity: .failure,
                headline: "Hard Landing",
                explanation: explanation,
                keyMetricSummary: String(format: "Impact %.1f m/s • Max Alt %.0f m", landingSpeed, maxAltitude),
                anomalyTime: anomaly?.time,
                suggestedFixes: fixes
            )
        }

        // 6. Clean Flight
        return Diagnosis(
            severity: .success,
            headline: "Nominal Flight & Safe Recovery",
            explanation: String(
                format: "Stable ascent (%.2f calibers) to %.0f m apogee and gentle touchdown at %.1f m/s.",
                stats.stabilityMarginCalibers, maxAltitude, landingSpeed
            ),
            keyMetricSummary: String(format: "Apogee %.0f m • Touchdown %.1f m/s", maxAltitude, landingSpeed),
            anomalyTime: nil,
            suggestedFixes: []
        )
    }

    public static func applyFix(
        _ action: SuggestedFixAction,
        to design: RocketDesign,
        catalog: PartCatalog
    ) -> RocketDesign {
        var updated = design
        switch action {
        case .addFins(let partId, let symmetry):
            let insertIndex = max(0, updated.parts.count - 1)
            updated.parts.insert(PlacedPart(partId: partId, symmetry: symmetry), at: insertIndex)

        case .moveFinsToTail:
            let finParts = updated.parts.filter { catalog.part(id: $0.partId)?.category == .fin }
            updated.parts.removeAll { catalog.part(id: $0.partId)?.category == .fin }
            let insertIndex = max(0, updated.parts.count - 1)
            updated.parts.insert(contentsOf: finParts, at: insertIndex)

        case .upgradeEngine(let fromId, let toId):
            if let fromId, let idx = updated.parts.lastIndex(where: { $0.partId == fromId }) {
                updated.parts[idx].partId = toId
            } else if let idx = updated.parts.lastIndex(where: { catalog.part(id: $0.partId)?.category == .engine }) {
                updated.parts[idx].partId = toId
            } else {
                updated.parts.append(PlacedPart(partId: toId))
            }

        case .addParachute(let partId):
            if let idx = updated.parts.firstIndex(where: { catalog.part(id: $0.partId)?.category == .chute }) {
                updated.parts[idx].partId = partId
            } else {
                let insertIdx = updated.parts.first.flatMap {
                    let cat = catalog.part(id: $0.partId)?.category
                    return (cat == .nose || cat == .command) ? 1 : 0
                } ?? 0
                updated.parts.insert(PlacedPart(partId: partId), at: min(insertIdx, updated.parts.count))
            }

        case .addDrogueChute:
            let insertIdx = updated.parts.first.flatMap {
                let cat = catalog.part(id: $0.partId)?.category
                return (cat == .nose || cat == .command) ? 1 : 0
            } ?? 0
            updated.parts.insert(PlacedPart(partId: "chute_drogue"), at: min(insertIdx, updated.parts.count))

        case .reduceFuelMass:
            if let idx = updated.parts.lastIndex(where: { $0.partId == "tank_large" }) {
                updated.parts[idx].partId = "tank_medium"
            } else if let idx = updated.parts.lastIndex(where: { $0.partId == "tank_medium" }) {
                updated.parts[idx].partId = "tank_small"
            }
        }
        return updated
    }

    private static func makeStabilityFixes(
        design: RocketDesign,
        stats: RocketStats,
        environment: SimulationEnvironment,
        catalog: PartCatalog
    ) -> [SuggestedFix] {
        var fixes: [SuggestedFix] = []
        let hasFins = design.parts.contains { catalog.part(id: $0.partId)?.category == .fin }

        // If the design already has fins, first check if moving them to the tail improves stability
        if hasFins {
            let movedDesign = applyFix(.moveFinsToTail, to: design, catalog: catalog)
            let movedStats = StatsCalculator.calculate(design: movedDesign, environment: environment, catalog: catalog)
            if movedStats.stabilityMarginCalibers > stats.stabilityMarginCalibers + 0.1 {
                fixes.append(SuggestedFix(
                    id: "fix_move_fins_tail",
                    buttonTitle: "Move Fins to Tail",
                    previewDetail: String(
                        format: "Margin: %.2f cal → %.2f cal",
                        stats.stabilityMarginCalibers,
                        movedStats.stabilityMarginCalibers
                    ),
                    action: .moveFinsToTail
                ))
            }
        }

        let finId = hasFins ? "fin_large" : "fin_small"
        let action: SuggestedFixAction = .addFins(partId: finId, symmetry: 4)
        let previewDesign = applyFix(action, to: design, catalog: catalog)
        let afterStats = StatsCalculator.calculate(design: previewDesign, environment: environment, catalog: catalog)

        fixes.append(SuggestedFix(
            id: "fix_add_fins",
            buttonTitle: hasFins ? "Add Stabilizer Fins (4x)" : "Add Delta Fins (4x)",
            previewDetail: String(
                format: "Margin: %.2f cal → %.2f cal",
                stats.stabilityMarginCalibers,
                afterStats.stabilityMarginCalibers
            ),
            action: action
        ))

        return fixes
    }

    private static func makeThrustFixes(
        design: RocketDesign,
        stats: RocketStats,
        environment: SimulationEnvironment,
        catalog: PartCatalog
    ) -> [SuggestedFix] {
        var fixes: [SuggestedFix] = []
        let bottomEngine = design.parts.last(where: { catalog.part(id: $0.partId)?.category == .engine })?.partId
        let nextEngine: String
        switch bottomEngine {
        case "engine_micro": nextEngine = "engine_spark"
        case "engine_spark": nextEngine = "engine_kestrel"
        case "engine_kestrel": nextEngine = "engine_titan"
        default: nextEngine = "engine_kestrel"
        }

        let action = SuggestedFixAction.upgradeEngine(fromPartId: bottomEngine, toPartId: nextEngine)
        let previewDesign = applyFix(action, to: design, catalog: catalog)
        let afterStats = StatsCalculator.calculate(design: previewDesign, environment: environment, catalog: catalog)
        let engineName = catalog.part(id: nextEngine)?.name ?? "Stronger Engine"

        fixes.append(SuggestedFix(
            id: "fix_upgrade_engine",
            buttonTitle: "Swap to \(engineName)",
            previewDetail: String(format: "TWR: %.2f → %.2f", stats.launchTWR, afterStats.launchTWR),
            action: action
        ))
        return fixes
    }
}