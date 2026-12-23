import Foundation

public struct GuidanceSolution: Codable, Hashable, Sendable {
    public let circularizeDeltaV: Double    // m/s needed at apoapsis to circularize
    public let circularizeBurnSec: Double   // s at 100% throttle (Tsiolkovsky)
    public let suicideBurnAltM: Double?     // altitude (m) to start full-throttle landing burn
    public let suicideBurnMarginM: Double?  // current altitude minus required burn altitude
    public let maxVerticalAccel: Double     // m/s^2 net upward deceleration capability
}

public struct AutopilotConfig: Codable, Hashable, Sendable {
    public var enabled: Bool
    public var targetOrbitAltM: Double
    public var gravityTurnStartM: Double
    public var gravityTurnEndM: Double
    public var autoStage: Bool

    public init(
        enabled: Bool = false,
        targetOrbitAltM: Double = 50_000,
        gravityTurnStartM: Double = 1_200,
        gravityTurnEndM: Double = 32_000,
        autoStage: Bool = true
    ) {
        self.enabled = enabled
        self.targetOrbitAltM = targetOrbitAltM
        self.gravityTurnStartM = gravityTurnStartM
        self.gravityTurnEndM = gravityTurnEndM
        self.autoStage = autoStage
    }
}

public enum GuidanceComputer {
    public static func compute(for sim: RocketSimulator) -> GuidanceSolution {
        let body = sim.environment.body
        let mu = body.mu
        let rPlanet = body.planetRadius
        let mass = max(1.0, sim.currentMass)

        let stageIdx = min(sim.activeStageIndex, max(0, sim.initialStats.stages.count - 1))
        let stage = sim.initialStats.stages.indices.contains(stageIdx) ? sim.initialStats.stages[stageIdx] : nil
        let thrust = stage?.thrust ?? 0
        let isp = stage?.effectiveIsp ?? 0
        let ve = isp * StatsCalculator.g0

        // 1. Apoapsis circularization Delta-V (vis-viva equation)
        let rAp = rPlanet + max(0, sim.orbitInfo.apoapsis)
        let vCirc = sqrt(mu / max(1.0, rAp))
        let a = sim.orbitInfo.semiMajorAxis
        let vAtAp: Double
        if a > 0 && sim.orbitInfo.apoapsis.isFinite {
            let term = max(0.0, mu * (2.0 / rAp - 1.0 / a))
            vAtAp = sqrt(term)
        } else {
            vAtAp = sim.orbitInfo.localHorizontalSpeed
        }
        let dvCirc = max(0.0, vCirc - vAtAp)
        let burnSec: Double
        if thrust > 1.0 && ve > 1.0 && dvCirc > 0.1 {
            burnSec = (mass * ve / thrust) * (1.0 - exp(-dvCirc / ve))
        } else {
            burnSec = 0
        }

        // 2. Suicide-burn altitude for propulsive descent (vertical speed < -2 m/s)
        let rNow = rPlanet + max(0, sim.y)
        let gLocal = sim.environment.orbitalMode ? (mu / (rNow * rNow)) : body.gravity
        let netUpAccel = (thrust / mass) - gLocal
        let vDown = -(sim.environment.orbitalMode ? sim.orbitInfo.localVerticalSpeed : sim.vy)
        let burnAlt: Double?
        let margin: Double?
        if vDown > 2.0 && netUpAccel > 0.25 && sim.activeStageFuelRemaining > 0.1 {
            // 1.08 safety factor accounts for engine spool-up ramp
            let hReq = (vDown * vDown) / (2.0 * netUpAccel) * 1.08
            burnAlt = hReq
            margin = sim.y - hReq
        } else {
            burnAlt = nil
            margin = nil
        }

        return GuidanceSolution(
            circularizeDeltaV: dvCirc,
            circularizeBurnSec: burnSec,
            suicideBurnAltM: burnAlt,
            suicideBurnMarginM: margin,
            maxVerticalAccel: netUpAccel
        )
    }

    /// Call once per simulation tick when AutopilotConfig.enabled == true.
    public static func stepAutopilot(sim: RocketSimulator, config: AutopilotConfig) {
        guard config.enabled, !sim.isFinished else { return }
        if config.autoStage && sim.activeStageFuelRemaining <= 0.1 && sim.canStage {
            _ = sim.triggerStageSeparation()
        }
        if sim.orbitInfo.isOrbiting {
            sim.setThrottle(0.0)
            sim.setSASMode(.prograde)
            return
        }
        let targetPitch: Double
        if sim.y < config.gravityTurnStartM {
            targetPitch = 0.0
        } else if sim.y < config.gravityTurnEndM {
            let t = (sim.y - config.gravityTurnStartM) / max(1.0, config.gravityTurnEndM - config.gravityTurnStartM)
            targetPitch = 78.0 * pow(min(1.0, max(0.0, t)), 0.85)
        } else {
            targetPitch = 90.0
        }
        let errDeg = targetPitch - sim.pitchDegreesFromUp
        let cmd = max(-1.0, min(1.0, errDeg * 0.08 - sim.angularVelocity * 1.5))
        sim.setSteering(cmd)

        if sim.orbitInfo.apoapsis >= config.targetOrbitAltM &&
            sim.y < config.targetOrbitAltM * 0.88 &&
            sim.orbitInfo.localVerticalSpeed > 5.0 {
            sim.setThrottle(0.0)
        } else {
            sim.setThrottle(1.0)
        }
    }

    // MARK: - OrbitalSimulator Overloads (SFS 2D Solar System)

    public static func compute(for sim: OrbitalSimulator) -> GuidanceSolution {
        let body = sim.currentBody
        let mu = body.mu(for: sim.difficulty)
        let rPlanet = body.radius(for: sim.difficulty)
        let mass = max(1.0, sim.currentMass)

        let stageIdx = min(sim.activeStageIndex, max(0, sim.initialStats.stages.count - 1))
        let stage = sim.initialStats.stages.indices.contains(stageIdx) ? sim.initialStats.stages[stageIdx] : nil
        let thrust = stage?.thrust ?? 0
        let isp = stage?.effectiveIsp ?? 0
        let ve = isp * StatsCalculator.g0

        let apAlt = max(0, sim.currentOrbit.apoapsisAltitude.isFinite ? sim.currentOrbit.apoapsisAltitude : sim.altitude)
        let rAp = rPlanet + apAlt
        let vCirc = sqrt(mu / max(1.0, rAp))
        let a = sim.currentOrbit.semiMajorAxis
        let vAtAp: Double
        if !sim.currentOrbit.isEscape && a > 0 {
            vAtAp = sqrt(max(0.0, mu * (2.0 / rAp - 1.0 / a)))
        } else {
            vAtAp = sim.localHorizontalSpeed
        }
        let dvCirc = max(0.0, vCirc - vAtAp)
        let burnSec = (thrust > 1.0 && ve > 1.0 && dvCirc > 0.1)
            ? (mass * ve / thrust) * (1.0 - exp(-dvCirc / ve))
            : 0

        let rNow = max(1.0, hypot(sim.px, sim.py))
        let gLocal = mu / (rNow * rNow)
        let netUpAccel = (thrust / mass) - gLocal
        let vDown = -sim.localVerticalSpeed
        let burnAlt: Double?
        let margin: Double?
        if vDown > 2.0 && netUpAccel > 0.25 && sim.activeStageFuelRemaining > 0.1 {
            let hReq = (vDown * vDown) / (2.0 * netUpAccel) * 1.08
            burnAlt = hReq
            margin = sim.altitude - hReq
        } else {
            burnAlt = nil
            margin = nil
        }

        return GuidanceSolution(
            circularizeDeltaV: dvCirc,
            circularizeBurnSec: burnSec,
            suicideBurnAltM: burnAlt,
            suicideBurnMarginM: margin,
            maxVerticalAccel: netUpAccel
        )
    }

    public static func stepAutopilot(sim: OrbitalSimulator, config: AutopilotConfig) {
        guard config.enabled, !sim.isFinished else { return }
        if config.autoStage && sim.activeStageFuelRemaining <= 0.1 && sim.canStage {
            _ = sim.triggerStageSeparation()
        }
        if sim.currentOrbit.isStableOrbit {
            sim.controls.throttle = 0.0
            sim.controls.rotateInput = 0.0
            return
        }
        let targetPitch: Double = sim.recommendedGravityTurnDeg
        let errDeg = targetPitch - sim.pitchFromVerticalDeg
        let cmd = max(-1.0, min(1.0, errDeg * 0.08 - sim.angularVelocity * 1.5))
        sim.controls.rotateInput = cmd

        if sim.currentOrbit.apoapsisAltitude >= config.targetOrbitAltM &&
            sim.altitude < config.targetOrbitAltM * 0.88 &&
            sim.localVerticalSpeed > 5.0 {
            sim.controls.throttle = 0.0
        } else {
            sim.controls.throttle = 1.0
        }
    }
}
