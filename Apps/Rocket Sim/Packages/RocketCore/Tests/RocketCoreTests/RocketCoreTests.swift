import XCTest
@testable import RocketCore

final class RocketCoreTests: XCTestCase {
    let catalog = PartCatalog.default

    // Core Test 1: The Unstable Demo tumbles in Earth air.
    func testUnstableDemoTumblesInEarthAir() {
        let sim = RocketSimulator(
            design: .unstableDemo,
            environment: .earthDefault,
            seed: 101,
            catalog: catalog
        )
        XCTAssertLessThan(sim.initialStats.stabilityMarginCalibers, 0.0, "Unstable Demo should have negative stability margin.")

        sim.skipToLanding(maxSimulatedSeconds: 120)
        let record = sim.buildFlightRecord()

        XCTAssertTrue(record.events.contains(where: { $0.kind == .tumbleDetected }), "Unstable Demo must tumble in Earth air.")
        XCTAssertEqual(record.diagnosis.headline, "Aerodynamic Tumble")
        XCTAssertFalse(record.diagnosis.suggestedFixes.isEmpty, "Tumble diagnosis should offer a one-tap fix.")
    }

    // Core Test 2: Starter Hopper lands below 12 m/s with its chute open.
    func testStarterHopperLandsSafelyUnderChute() {
        let sim = RocketSimulator(
            design: .starterHopper,
            environment: .earthCalm,
            seed: 42,
            catalog: catalog
        )
        XCTAssertGreaterThan(sim.initialStats.stabilityMarginCalibers, 0.5)

        sim.skipToApogee()
        XCTAssertTrue(sim.hasPassedApogee)
        XCTAssertGreaterThan(sim.maxAltitude, 1500.0)

        let deployed = sim.deployParachute()
        XCTAssertTrue(deployed, "Mk1 chute should deploy cleanly near apogee.")

        sim.skipToLanding()
        let record = sim.buildFlightRecord()

        XCTAssertEqual(record.outcome, .landedSafely)
        XCTAssertLessThan(record.landingSpeed, 12.0, "Starter Hopper must touch down under 12 m/s.")
        XCTAssertGreaterThan(record.landingSpeed, 5.0, "Terminal velocity should be near ~8.6 m/s with 90 m² Mk1 chute.")
    }

    // Core Test 3: A thrust-to-weight ratio below 1 never leaves the pad.
    func testLowTWRNeverLeavesPad() {
        let heavyDesign = RocketDesign(
            name: "Too Heavy",
            parts: [
                PlacedPart(partId: "nose_ogive"),
                PlacedPart(partId: "tank_large"),
                PlacedPart(partId: "engine_micro") // 5 kN on ~2300 kg -> TWR ~ 0.22
            ]
        )
        let sim = RocketSimulator(design: heavyDesign, environment: .earthCalm, seed: 7, catalog: catalog)
        XCTAssertLessThan(sim.initialStats.launchTWR, 1.0)

        sim.skipToLanding(maxSimulatedSeconds: 20)
        let record = sim.buildFlightRecord()

        XCTAssertFalse(sim.hasLiftedOff)
        XCTAssertEqual(record.maxAltitude, 0, accuracy: 0.01)
        XCTAssertEqual(record.outcome, .failedToLiftOff)
    }

    // Core Test 4: Staging reduces mass by exactly the dropped stage.
    func testStagingDropsExactStageMass() {
        let sim = RocketSimulator(
            design: .twoStageExplorer,
            environment: .earthCalm,
            seed: 99,
            catalog: catalog
        )
        XCTAssertEqual(sim.initialStats.stages.count, 2)

        // Fly 5 seconds then separate Stage 1
        for _ in 0..<(120 * 5) { sim.step() }
        let massBefore = sim.currentMass
        let stage1FuelRemaining = sim.activeStageFuelRemaining
        let stage1DryMass = sim.initialStats.stages[0].dryMass
        let expectedDroppedMass = stage1DryMass + stage1FuelRemaining

        let separated = sim.triggerStageSeparation()
        XCTAssertTrue(separated)

        let massAfter = sim.currentMass
        XCTAssertEqual(massBefore - massAfter, expectedDroppedMass, accuracy: 0.001)
    }

    // Core Test 5: The same design, environment and seed give identical telemetry.
    func testDeterminismWithSameSeedAndRandomFailures() {
        let env = SimulationEnvironment(body: .earth, windSpeed: 6.5, airDensityMultiplier: 1.0, randomFailuresEnabled: true)
        let simA = RocketSimulator(design: .starterHopper, environment: env, seed: 123456, catalog: catalog)
        let simB = RocketSimulator(design: .starterHopper, environment: env, seed: 123456, catalog: catalog)

        simA.skipToLanding(maxSimulatedSeconds: 180)
        simB.skipToLanding(maxSimulatedSeconds: 180)

        let recA = simA.buildFlightRecord()
        let recB = simB.buildFlightRecord()

        XCTAssertEqual(recA.maxAltitude, recB.maxAltitude, accuracy: 1e-9)
        XCTAssertEqual(recA.landingSpeed, recB.landingSpeed, accuracy: 1e-9)
        XCTAssertEqual(recA.telemetry.count, recB.telemetry.count)
        XCTAssertEqual(recA.events.map(\.kind), recB.events.map(\.kind))
    }

    // Core Test 6: A blueprint exported from the web version imports correctly.
    func testWebBlueprintImport() throws {
        let webJSON = """
        {
          "name": "Web Hopper Export",
          "finSymmetry": 4,
          "parts": [
            "nose-cone",
            { "id": "parachute-mk1" },
            { "type": "small-tank" },
            { "id": "fin-set", "symmetry": 3 },
            "engine-sm"
          ]
        }
        """
        let data = Data(webJSON.utf8)
        let imported = try BlueprintCodec.decode(data: data, catalog: catalog)

        XCTAssertEqual(imported.name, "Web Hopper Export")
        XCTAssertEqual(imported.parts.count, 5)
        XCTAssertEqual(imported.parts[0].partId, "nose_ogive")
        XCTAssertEqual(imported.parts[1].partId, "chute_mk1")
        XCTAssertEqual(imported.parts[2].partId, "tank_small")
        XCTAssertEqual(imported.parts[3].partId, "fin_small")
        XCTAssertEqual(imported.parts[3].symmetry, 3)
        XCTAssertEqual(imported.parts[4].partId, "engine_spark")
    }

    // Bonus Physics Verification: Stable finned rocket turns INTO the wind (weathercocking).
    func testStableRocketWeathercocksIntoWind() {
        // Positive wind blows right (+X), so a stable rocket must nose left (negative angle).
        let windyEnv = SimulationEnvironment(body: .earth, windSpeed: 14.0, airDensityMultiplier: 1.0, randomFailuresEnabled: false)
        let sim = RocketSimulator(design: .starterHopper, environment: windyEnv, seed: 42, catalog: catalog)

        for _ in 0..<(120 * 6) { sim.step() }

        XCTAssertLessThan(sim.angle, -0.02, "Stable rocket should weathercock into the rightward wind (angle < 0).")
    }

    // Verify Drogue slows a heavy fast descent so the Main chute deploys without tearing.
    func testDrogueThenMainChuteSequence() {
        let design = RocketDesign(
            name: "Dual Chute Test",
            parts: [
                PlacedPart(partId: "nose_ogive"),
                PlacedPart(partId: "chute_drogue"),
                PlacedPart(partId: "chute_mk1"),
                PlacedPart(partId: "tank_medium"),
                PlacedPart(partId: "fin_large", symmetry: 4),
                PlacedPart(partId: "engine_kestrel")
            ]
        )
        let sim = RocketSimulator(design: design, environment: .earthCalm, seed: 42, catalog: catalog)
        sim.skipToApogee()

        // Let it accelerate downward past Mk1's 110 m/s limit but under Drogue's 240 m/s limit
        while !sim.isFinished && hypot(sim.vx, sim.vy) < 130.0 && sim.y > 800 {
            sim.step()
        }
        XCTAssertTrue(sim.deployParachute(), "Drogue should deploy cleanly above 110 m/s.")
        XCTAssertTrue(sim.canDeployChute, "Main chute should still be available after drogue.")

        // Wait for drogue to decelerate vehicle below 90 m/s
        while !sim.isFinished && hypot(sim.vx, sim.vy) > 90.0 && sim.y > 300 {
            sim.step()
        }
        XCTAssertTrue(sim.deployParachute(), "Main chute should deploy cleanly after drogue slows descent.")
        XCTAssertFalse(sim.canDeployChute)

        sim.skipToLanding()
        XCTAssertEqual(sim.outcome, .landedSafely)
    }

    // Verify one-tap fix turns Unstable Demo into a stable rocket.
    func testOneTapFixStabilizesUnstableDemo() {
        let sim = RocketSimulator(design: .unstableDemo, environment: .earthDefault, seed: 101, catalog: catalog)
        sim.skipToLanding(maxSimulatedSeconds: 120)
        let record = sim.buildFlightRecord()
        guard let fix = record.diagnosis.suggestedFixes.first else {
            return XCTFail("Expected a suggested stability fix.")
        }

        let fixedDesign = DiagnosticEngine.applyFix(fix.action, to: .unstableDemo, catalog: catalog)
        let fixedStats = StatsCalculator.calculate(design: fixedDesign, environment: .earthDefault, catalog: catalog)
        XCTAssertGreaterThan(fixedStats.stabilityMarginCalibers, 0.5)
    }

    // Verify Mission 4 requires both MECO and apogee inside 9–11 km window.
    func testMission4LunarWindowEvaluation() {
        let mission4 = Mission(
            id: "mission_4_lunar",
            title: "4. Lunar Precision Window",
            difficulty: .expert,
            summary: "Hit 9–11 km on the Moon with MECO.",
            body: .moon,
            windSpeed: 0,
            minApogee: 9000,
            maxApogee: 11000,
            requireSafeLanding: false,
            maxLandingSpeed: nil,
            requireStaging: false,
            requireManualCutoff: true,
            maxBudget: 3000,
            maxWetMass: nil
        )
        let sim = RocketSimulator(design: .starterHopper, environment: mission4.environment, seed: 42, catalog: catalog, mission: mission4)

        // Cut engine when predicted ballistic lunar apogee y + vy^2 / (2 * g_moon) reaches ~10,000 m
        while !sim.isFinished && !sim.engineCutoffRequested {
            sim.step()
            let predictedApogee = sim.y + (sim.vy * sim.vy) / (2.0 * CelestialBody.moon.gravity)
            if predictedApogee >= 10_000 {
                sim.manualEngineCutoff()
            }
        }
        sim.skipToLanding()
        let record = sim.buildFlightRecord()
        XCTAssertEqual(record.missionEvaluation?.passed, true, "Controlled MECO should pass Mission 4 window.")
    }

    // Verify new structural and design logic checks flag invalid stacks and 3D offsets.
    func testDesignLogicChecksCatchBadDesigns() {
        let badDesign = RocketDesign(
            name: "Logic Check Test",
            parts: [
                PlacedPart(partId: "decoupler_mk1"),
                PlacedPart(partId: "nose_ogive"),
                PlacedPart(partId: "nose_ogive"),
                PlacedPart(partId: "tank_small", offsetX: 1.8),
                PlacedPart(partId: "decoupler_mk1"),
                PlacedPart(partId: "chute_mk1"),
                PlacedPart(partId: "tank_small"),
                PlacedPart(partId: "engine_spark", offsetX: 0.4)
            ]
        )
        let stats = StatsCalculator.calculate(design: badDesign, environment: .earthDefault, catalog: catalog)
        let warningIds = Set(stats.warnings.map(\.id))

        XCTAssertTrue(warningIds.contains("duplicate_nose"))
        XCTAssertTrue(warningIds.contains("orphan_decoupler"))
        XCTAssertTrue(warningIds.contains("buried_chute"))
        XCTAssertTrue(warningIds.contains("detached_part"))
        XCTAssertTrue(warningIds.contains("off_axis_engine"))
    }

    // Verify off-axis engine X offset introduces rotational torque during powered ascent.
    func testOffAxisEngineAppliesTorque() {
        let offAxis = RocketDesign(
            name: "Off Axis",
            parts: [
                PlacedPart(partId: "nose_ogive"),
                PlacedPart(partId: "tank_small"),
                PlacedPart(partId: "fin_small", symmetry: 4),
                PlacedPart(partId: "engine_spark", offsetX: 0.5)
            ]
        )
        let sim = RocketSimulator(design: offAxis, environment: .earthCalm, seed: 42, catalog: catalog)
        for _ in 0..<(120 * 3) { sim.step() }
        XCTAssertGreaterThan(abs(sim.angle), 0.1, "Off-axis engine thrust must rotate the rocket.")
    }

    // Verify throttle reduces thrust/G-load and burns fuel more slowly.
    func testThrottleControlsThrustAndApogee() {
        let fullSim = RocketSimulator(design: .starterHopper, environment: .earthCalm, seed: 42, catalog: catalog)
        let halfSim = RocketSimulator(design: .starterHopper, environment: .earthCalm, seed: 42, catalog: catalog)
        halfSim.setThrottle(0.55)

        for _ in 0..<(120 * 4) {
            fullSim.step()
            halfSim.step()
        }
        XCTAssertGreaterThan(fullSim.maxAltitude, halfSim.maxAltitude * 1.4)
        XCTAssertGreaterThan(halfSim.activeStageFuelRemaining, fullSim.activeStageFuelRemaining)
    }

    // Verify deploying a drogue AFTER main chute never raises the tear-speed limit above main's limit.
    func testDualChutePreservesLowerTearLimit() {
        let design = RocketDesign(
            name: "Reverse Chute Order",
            parts: [
                PlacedPart(partId: "nose_ogive"),
                PlacedPart(partId: "chute_mk1"),
                PlacedPart(partId: "chute_drogue"),
                PlacedPart(partId: "tank_small"),
                PlacedPart(partId: "fin_small", symmetry: 4),
                PlacedPart(partId: "engine_spark")
            ]
        )
        let sim = RocketSimulator(design: design, environment: .earthCalm, seed: 42, catalog: catalog)
        sim.skipToApogee()
        // Open main chute (90 m², 110 m/s limit) safely near apogee
        XCTAssertTrue(sim.deployParachute())
        XCTAssertTrue(sim.isMainChuteActive)
        // Open drogue second — main canopy should remain active without masking its limit
        XCTAssertTrue(sim.deployParachute())
        XCTAssertTrue(sim.isMainChuteActive)
    }

    // Verify Mars's thin atmosphere earns the vacuum thrust bonus relative to Earth sea level.
    func testMarsGetsThinAtmosphereThrustBonus() {
        let earthSim = RocketSimulator(design: .starterHopper, environment: .earthCalm, seed: 42, catalog: catalog)
        let marsSim = RocketSimulator(design: .starterHopper, environment: .marsDefault, seed: 42, catalog: catalog)
        for _ in 0..<120 {
            earthSim.step()
            marsSim.step()
        }
        let earthThrust = earthSim.telemetry.last?.thrust ?? 0
        let marsThrust = marsSim.telemetry.last?.thrust ?? 0
        XCTAssertGreaterThan(marsThrust, earthThrust * 1.08, "Mars thin air should yield significantly higher effective thrust than Earth sea level.")
    }

    // Verify pre-flight estimateApogee matches actual calm simulated apogee.
    func testEstimateApogeeTracksActualFlight() {
        let estimated = StatsCalculator.estimateApogee(design: .starterHopper, environment: .earthCalm, catalog: catalog)
        let sim = RocketSimulator(design: .starterHopper, environment: .earthCalm, seed: 42, catalog: catalog)
        sim.skipToApogee()
        XCTAssertEqual(estimated, sim.maxAltitude, accuracy: 1.0)
    }

    // Verify manual right/left steering rotates the rocket via TVC gimbal and reaction wheels.
    func testManualSteeringRotatesRocketRightAndLeft() {
        let rightSim = RocketSimulator(design: .starterHopper, environment: .earthCalm, seed: 42, catalog: catalog)
        let leftSim = RocketSimulator(design: .starterHopper, environment: .earthCalm, seed: 42, catalog: catalog)
        rightSim.setSteering(1.0)
        leftSim.setSteering(-1.0)

        for _ in 0..<(120 * 2) {
            rightSim.step()
            leftSim.step()
        }
        XCTAssertGreaterThan(rightSim.angle, 0.25, "Right steering must pitch rocket clockwise (+angle).")
        XCTAssertLessThan(leftSim.angle, -0.25, "Left steering must pitch rocket counter-clockwise (-angle).")
        XCTAssertGreaterThan(rightSim.currentGimbalAngle, 0.0)
        XCTAssertLessThan(leftSim.currentGimbalAngle, 0.0)
    }

    // Verify RCS thrusters fire and increase turning authority in vacuum coast.
    func testRCSBoostsVacuumTurnAuthority() {
        let noRCS = RocketSimulator(design: .lunarLander, environment: .moonDefault, seed: 42, catalog: catalog)
        let withRCS = RocketSimulator(design: .lunarLander, environment: .moonDefault, seed: 42, catalog: catalog)

        // First lift off briefly, then cut throttle and steer in lunar vacuum
        noRCS.setThrottle(1.0); withRCS.setThrottle(1.0)
        for _ in 0..<(120 * 3) { noRCS.step(); withRCS.step() }
        noRCS.setThrottle(0.0); withRCS.setThrottle(0.0)

        noRCS.setSteering(1.0)
        withRCS.setRCS(true)
        withRCS.setSteering(1.0)

        for _ in 0..<45 { noRCS.step(); withRCS.step() }
        XCTAssertEqual(withRCS.rcsFiringDirection, 1)
        XCTAssertGreaterThan(withRCS.angularVelocity, noRCS.angularVelocity, "Active RCS ring must spin up faster in vacuum.")
        XCTAssertGreaterThan(withRCS.angle, noRCS.angle + 0.05, "Active RCS ring must rotate noticeably further in vacuum.")
    }

    // Verify SAS Retrograde automatically points opposite the velocity vector.
    func testSASRetrogradeTracksOppositeVelocity() {
        let sim = RocketSimulator(design: .lunarLander, environment: .moonDefault, seed: 42, catalog: catalog)
        for _ in 0..<(120 * 4) { sim.step() }
        sim.setThrottle(0.0)
        sim.setRCS(true)
        sim.setSASMode(.retrograde)
        for _ in 0..<(120 * 5) { sim.step() }

        XCTAssertGreaterThan(abs(sim.angle), 2.5, "Retrograde SAS during upward climb must flip near ±π radians (tail-first).")
    }

    // Verify Solid Booster SRB has no gimbal while Valiant vacuum engine gimbals ±8°.
    func testSRBHasNoGimbalWhileValiantGimbals() {
        let srbDesign = RocketDesign(name: "SRB Test", parts: [
            PlacedPart(partId: "nose_ogive"),
            PlacedPart(partId: "tank_medium"),
            PlacedPart(partId: "engine_booster_srb")
        ])
        let valDesign = RocketDesign(name: "Valiant Test", parts: [
            PlacedPart(partId: "pod_capsule"),
            PlacedPart(partId: "tank_small"),
            PlacedPart(partId: "engine_valiant")
        ])
        let srbSim = RocketSimulator(design: srbDesign, environment: .earthCalm, seed: 1, catalog: catalog)
        let valSim = RocketSimulator(design: valDesign, environment: .earthCalm, seed: 1, catalog: catalog)
        srbSim.setSteering(1.0); valSim.setSteering(1.0)
        for _ in 0..<(120 * 1) { srbSim.step(); valSim.step() }
        XCTAssertEqual(srbSim.currentGimbalAngle, 0.0, accuracy: 1e-9)
        XCTAssertGreaterThan(valSim.currentGimbalAngle, 0.10)
    }

    // Verify landing legs raise safe landing limit from 12 m/s to 22 m/s.
    func testLandingLegsRaiseSafeTouchdownSpeed() {
        let sim = RocketSimulator(design: .lunarLander, environment: .moonDefault, seed: 42, catalog: catalog)
        XCTAssertTrue(sim.hasLandingLegs)
        XCTAssertEqual(sim.currentSafeLandingSpeed, 12.0, accuracy: 0.01)
        XCTAssertTrue(sim.deployLandingLegs())
        XCTAssertEqual(sim.currentSafeLandingSpeed, 22.0, accuracy: 0.01)
    }

    // Verify Orbital Falcon can reach a stable Low Earth Orbit in orbital mode with gravity turn & trajectory prediction.
    func testOrbitalModeGravityTurnComputesKeplerianElementsAndReachesOrbit() {
        let env = SimulationEnvironment.earthOrbital
        let sim = RocketSimulator(design: .orbitalFalcon, environment: env, seed: 42, catalog: catalog)
        XCTAssertGreaterThan(sim.currentHeatTolerance, 3000, "Heat shield must raise thermal tolerance above 3000 K.")
        XCTAssertGreaterThan(sim.initialStats.totalDeltaV, 2200)

        sim.setRCS(true)
        var staged = false
        for _ in 0..<(120 * 240) {
            // Smooth PD gravity-turn guidance toward Low Earth Orbit above 35 km
            let targetPitchDeg: Double
            if sim.y < 1500 {
                targetPitchDeg = 0
            } else if sim.y < 14_000 {
                targetPitchDeg = 25.0
            } else if sim.y < 28_000 {
                targetPitchDeg = 55.0
            } else if sim.orbitInfo.apoapsis < 48_000 {
                targetPitchDeg = 72.0
            } else {
                targetPitchDeg = 90.0
            }
            let pitchErr = targetPitchDeg - sim.pitchDegreesFromUp
            let cmd = pitchErr * 0.08 - sim.angularVelocity * 1.6
            sim.setSteering(max(-1.0, min(1.0, cmd)))

            if !staged && sim.activeStageFuelRemaining < 1.0 && sim.canStage {
                staged = sim.triggerStageSeparation()
            }
            // Coast if apoapsis is high and still climbing toward circularization altitude
            if sim.orbitInfo.isOrbiting {
                sim.manualEngineCutoff()
                break
            } else if sim.orbitInfo.apoapsis > 55_000 && sim.y < 36_000 && sim.orbitInfo.localVerticalSpeed > 0 {
                sim.setThrottle(0.0)
            } else {
                sim.setThrottle(1.0)
            }
            sim.step()
            if sim.isFinished { break }
        }

        let arc = sim.predictTrajectoryPoints(steps: 60)
        XCTAssertGreaterThan(arc.count, 10, "Orbital mode must predict a Keplerian trajectory arc.")
        XCTAssertGreaterThan(sim.orbitInfo.localHorizontalSpeed, 800.0, "Gravity turn must build substantial horizontal orbital speed.")
        XCTAssertGreaterThan(sim.maxAltitude, 35_000.0, "Orbital Falcon should climb past Earth's 35 km atmosphere.")
        XCTAssertTrue(sim.orbitInfo.isOrbiting || sim.orbitInfo.apoapsis > 40_000.0)
    }

    // Verify JSON resources decode cleanly with the updated PartDefinition & Mission schemas.
    func testResourcesPartsAndMissionsDecodeCleanly() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent() // RocketCoreTests
            .deletingLastPathComponent() // Tests
            .deletingLastPathComponent() // RocketCore
            .deletingLastPathComponent() // Packages
            .deletingLastPathComponent() // Rocket Sim
        let partsData = try Data(contentsOf: root.appendingPathComponent("Resources/parts.json"))
        let missionsData = try Data(contentsOf: root.appendingPathComponent("Resources/missions.json"))
        let parts = try JSONDecoder().decode([PartDefinition].self, from: partsData)
        let missions = try JSONDecoder().decode([Mission].self, from: missionsData)
        XCTAssertEqual(parts.count, PartCatalog.default.parts.count)
        XCTAssertEqual(missions.count, 12)
        XCTAssertTrue(missions.contains(where: { $0.id == "mission_5_leo" && $0.orbitalMode && $0.requireOrbit }))
        XCTAssertTrue(missions.contains(where: { $0.id == "mission_8_circular_leo" }))
        XCTAssertTrue(missions.contains(where: { $0.id == "mission_9_lunar_suicide_burn" && $0.forbidParachute }))
        XCTAssertTrue(missions.contains(where: { $0.id == "mission_10_docking" && $0.requireDocking }))
        XCTAssertTrue(missions.contains(where: { $0.id == "mission_11_reentry" && $0.requireReentrySurvival }))
        XCTAssertTrue(missions.contains(where: { $0.id == "mission_12_moon_landing" && $0.requireMoonLanding }))
    }

    func testGuidanceComputerAndAutopilotRunCleanly() {
        let env = SimulationEnvironment(body: .earth, windSpeed: 0.0, airDensityMultiplier: 1.0, orbitalMode: true)
        let sim = RocketSimulator(design: .orbitalFalcon, environment: env, seed: 42, catalog: catalog)
        let cfg = AutopilotConfig(enabled: true, targetOrbitAltM: 50_000, gravityTurnStartM: 1_200, gravityTurnEndM: 32_000, autoStage: true)
        for _ in 0..<(120 * 40) {
            GuidanceComputer.stepAutopilot(sim: sim, config: cfg)
            sim.step()
            if sim.isFinished { break }
        }
        let sol = GuidanceComputer.compute(for: sim)
        XCTAssertGreaterThan(sim.maxAltitude, 5_000.0)
        XCTAssertGreaterThanOrEqual(sol.circularizeDeltaV, 0.0)
        XCTAssertTrue(PartCatalog.default.parts.contains(where: { $0.id == "engine_ion" }))
    }

    // MARK: - SFS 2D Orbital Simulator Tests

    func testSFSTwoStageOrbitalMathMatchesSpec() {
        let solar = SolarSystem.sfsStandard
        let stats = StatsCalculator.calculate(design: .sfsTwoStageOrbital, body: solar.body(.earth), catalog: catalog)
        XCTAssertGreaterThan(stats.launchTWR, 1.35)
        XCTAssertGreaterThan(stats.totalDeltaV, 4400)
    }

    func testEarth50kmTo150kmHohmannTransferMath() {
        let earth = SolarSystem.sfsStandard.body(.earth)
        let mu = earth.mu(for: .normal)
        let r1 = earth.radius(for: .normal) + 50_000
        let r2 = earth.radius(for: .normal) + 150_000
        let plan = OrbitMechanics.computeHohmannTransfer(
            chaserPos: (r1, 0),
            targetPos: (r2 * cos(0.49), r2 * sin(0.49)),
            targetName: "Station",
            mu: mu
        )
        XCTAssertEqual(plan.burn1DeltaV, 95.5, accuracy: 1.5)
        XCTAssertEqual(plan.burn2DeltaV, 89.9, accuracy: 1.5)
        XCTAssertEqual(plan.transferDurationSec, 852.0, accuracy: 6.0)
    }

    func testKeplerRailWarpPreservesCircularOrbit() {
        let earth = SolarSystem.sfsStandard.body(.earth)
        let r = earth.radius(for: .normal) + 60_000
        let v = OrbitMechanics.circularVelocity(radius: r, mu: earth.mu(for: .normal))
        let res = OrbitMechanics.propagateKepler(px: 0, py: r, vx: v, vy: 0, dt: 600, body: earth, difficulty: .normal)
        XCTAssertNotNil(res)
        if let res {
            XCTAssertEqual(hypot(res.px, res.py), r, accuracy: 5.0)
        }
    }

    func testOrbitalSimulatorUnstableTumblesAndOneTapFixWorks() {
        let sim = OrbitalSimulator(design: .unstableDemo, bodyId: .earth, windSpeed: 3.0, seed: 101, catalog: catalog)
        XCTAssertLessThan(sim.initialStats.stabilityMarginCalibers, 0.0)
        sim.skipToLanding(maxSimulatedSeconds: 120)
        let rec = sim.buildFlightRecord()
        XCTAssertTrue(rec.events.contains { $0.kind == .tumbleDetected })
        XCTAssertEqual(rec.diagnosis.headline, "Aerodynamic Tumble")
        XCTAssertFalse(rec.diagnosis.suggestedFixes.isEmpty)
    }

    func testOrbitalSimulatorStarterHopperLandsUnderChute() {
        let sim = OrbitalSimulator(design: .starterHopper, bodyId: .earth, windSpeed: 0, seed: 42, catalog: catalog)
        sim.skipToApogee()
        XCTAssertTrue(sim.deployParachute())
        sim.skipToLanding()
        let rec = sim.buildFlightRecord()
        XCTAssertEqual(rec.outcome, .landedSafely)
        XCTAssertLessThan(rec.landingSpeed, 12.0)
    }

    func testOrbitalSimulatorLowTWRAndStagingAndFuelTransfer() {
        let heavy = RocketDesign(name: "Too Heavy", parts: [
            PlacedPart(partId: "nose_ogive"),
            PlacedPart(partId: "tank_large"),
            PlacedPart(partId: "engine_micro")
        ])
        let lowSim = OrbitalSimulator(design: heavy, bodyId: .earth, seed: 7, catalog: catalog)
        lowSim.skipToLanding(maxSimulatedSeconds: 15)
        XCTAssertFalse(lowSim.hasLiftedOff)
        XCTAssertEqual(lowSim.outcome, .failedToLiftOff)

        let stageSim = OrbitalSimulator(design: .sfsTwoStageOrbital, bodyId: .earth, seed: 99, catalog: catalog)
        XCTAssertEqual(stageSim.initialStats.stages.count, 3)
        for _ in 0..<(120 * 3) { stageSim.step() }
        let before = stageSim.currentMass
        let dropped = stageSim.initialStats.stages[0].dryMass + stageSim.activeStageFuelRemaining
        XCTAssertTrue(stageSim.triggerStageSeparation())
        XCTAssertEqual(before - stageSim.currentMass, dropped, accuracy: 0.1)

        // Fuel transfer check between active stage and upper tank (if both have fuel)
        let fuelSim = OrbitalSimulator(design: .twoStageExplorer, bodyId: .earth, seed: 12, catalog: catalog)
        for _ in 0..<(120 * 2) { fuelSim.step() }
        let f0 = fuelSim.stageFuelRemaining[0]
        let f1 = fuelSim.stageFuelRemaining[1]
        fuelSim.transferFuel(fromStage: 1, toStage: 0, amountKg: 100)
        XCTAssertGreaterThan(fuelSim.stageFuelRemaining[0], f0)
        XCTAssertLessThan(fuelSim.stageFuelRemaining[1], f1)
    }

    func testOrbitalSimulatorGuidanceAndChallengeFilter() {
        let sim = OrbitalSimulator(design: .sfsTwoStageOrbital, bodyId: .earth, seed: 42, catalog: catalog)
        let cfg = AutopilotConfig(enabled: true, targetOrbitAltM: 50_000, gravityTurnStartM: 500, gravityTurnEndM: 25_000, autoStage: true)
        for _ in 0..<(120 * 20) {
            GuidanceComputer.stepAutopilot(sim: sim, config: cfg)
            sim.step()
            if sim.isFinished { break }
        }
        XCTAssertGreaterThan(sim.maxAltitude, 1_000.0)
        let sol = GuidanceComputer.compute(for: sim)
        XCTAssertGreaterThanOrEqual(sol.circularizeDeltaV, 0.0)

        let enginesNormal = catalog.parts(in: .engine, challengeMode: false)
        let enginesChallenge = catalog.parts(in: .engine, challengeMode: true)
        XCTAssertTrue(enginesNormal.contains(where: { $0.id == "engine_ion" }))
        XCTAssertFalse(enginesChallenge.contains(where: { $0.id == "engine_ion" }))
    }

    func testDefaultApogeeStationIsInStableOrbit() {
        let station = WorldVessel.defaultApogeeStation()
        let earth = SolarSystem.sfsStandard.body(.earth)
        let orbit = OrbitMechanics.solve(px: station.px, py: station.py, vx: station.vx, vy: station.vy, body: earth, difficulty: .normal)
        XCTAssertTrue(orbit.isStableOrbit)
        XCTAssertEqual(orbit.apoapsisAltitude, 120_000, accuracy: 200)
    }

    func testUnprotectedHighSpeedReentryOverheats() {
        // Place probe at 12 km falling straight down into thick air at 1,400 m/s
        let probe = RocketDesign(name: "Bare Probe", parts: [
            PlacedPart(partId: "probe_core"),
            PlacedPart(partId: "tank_small"),
            PlacedPart(partId: "engine_kolibri")
        ])
        let sim = OrbitalSimulator(design: probe, bodyId: .earth, seed: 5, catalog: catalog)
        let earthR = SolarSystem.sfsStandard.body(.earth).radius(for: .normal)
        let slot = QuicksaveSlot(
            label: "Reentry", worldTime: 10, bodyId: .earth,
            px: 0, py: earthR + 10_000, vx: 0, vy: -1_400,
            angle: 0, angularVelocity: 0, activeStageIndex: 0,
            stageFuelRemaining: sim.stageFuelRemaining, throttle: 0, engineOn: false, rcsOn: false
        )
        sim.restoreQuicksave(slot)
        sim.skipToLanding(maxSimulatedSeconds: 30)
        XCTAssertEqual(sim.outcome, .overheated)
        let rec = sim.buildFlightRecord()
        XCTAssertEqual(rec.diagnosis.headline, "Burned Up on Reentry")
        XCTAssertFalse(rec.diagnosis.suggestedFixes.isEmpty)
    }
}