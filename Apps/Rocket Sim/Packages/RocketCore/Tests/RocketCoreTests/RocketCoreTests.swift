{\rtf1\ansi\ansicpg1252\cocoartf2822
\cocoatextscaling0\cocoaplatform0{\fonttbl\f0\fswiss\fcharset0 Helvetica;}
{\colortbl;\red255\green255\blue255;}
{\*\expandedcolortbl;;}
\margl1440\margr1440\vieww11520\viewh8400\viewkind0
\pard\tx566\tx1133\tx1700\tx2267\tx2834\tx3401\tx3968\tx4535\tx5102\tx5669\tx6236\tx6803\pardirnatural\partightenfactor0

\f0\fs24 \cf0 import XCTest\
@testable import RocketCore\
\
final class RocketCoreTests: XCTestCase \{\
    let catalog = PartCatalog.default\
\
    // Core Test 1: The Unstable Demo tumbles in Earth air.\
    func testUnstableDemoTumblesInEarthAir() \{\
        let sim = RocketSimulator(\
            design: .unstableDemo,\
            environment: .earthDefault,\
            seed: 101,\
            catalog: catalog\
        )\
        XCTAssertLessThan(sim.initialStats.stabilityMarginCalibers, 0.0, "Unstable Demo should have negative stability margin.")\
\
        sim.skipToLanding(maxSimulatedSeconds: 120)\
        let record = sim.buildFlightRecord()\
\
        XCTAssertTrue(record.events.contains(where: \{ $0.kind == .tumbleDetected \}), "Unstable Demo must tumble in Earth air.")\
        XCTAssertEqual(record.diagnosis.headline, "Aerodynamic Tumble")\
        XCTAssertFalse(record.diagnosis.suggestedFixes.isEmpty, "Tumble diagnosis should offer a one-tap fix.")\
    \}\
\
    // Core Test 2: Starter Hopper lands below 12 m/s with its chute open.\
    func testStarterHopperLandsSafelyUnderChute() \{\
        let sim = RocketSimulator(\
            design: .starterHopper,\
            environment: .earthCalm,\
            seed: 42,\
            catalog: catalog\
        )\
        XCTAssertGreaterThan(sim.initialStats.stabilityMarginCalibers, 0.5)\
\
        sim.skipToApogee()\
        XCTAssertTrue(sim.hasPassedApogee)\
        XCTAssertGreaterThan(sim.maxAltitude, 1500.0)\
\
        let deployed = sim.deployParachute()\
        XCTAssertTrue(deployed, "Mk1 chute should deploy cleanly near apogee.")\
\
        sim.skipToLanding()\
        let record = sim.buildFlightRecord()\
\
        XCTAssertEqual(record.outcome, .landedSafely)\
        XCTAssertLessThan(record.landingSpeed, 12.0, "Starter Hopper must touch down under 12 m/s.")\
        XCTAssertGreaterThan(record.landingSpeed, 5.0, "Terminal velocity should be near ~8.6 m/s with 90 m\'b2 Mk1 chute.")\
    \}\
\
    // Core Test 3: A thrust-to-weight ratio below 1 never leaves the pad.\
    func testLowTWRNeverLeavesPad() \{\
        let heavyDesign = RocketDesign(\
            name: "Too Heavy",\
            parts: [\
                PlacedPart(partId: "nose_ogive"),\
                PlacedPart(partId: "tank_large"),\
                PlacedPart(partId: "engine_micro") // 5 kN on ~2300 kg -> TWR ~ 0.22\
            ]\
        )\
        let sim = RocketSimulator(design: heavyDesign, environment: .earthCalm, seed: 7, catalog: catalog)\
        XCTAssertLessThan(sim.initialStats.launchTWR, 1.0)\
\
        sim.skipToLanding(maxSimulatedSeconds: 20)\
        let record = sim.buildFlightRecord()\
\
        XCTAssertFalse(sim.hasLiftedOff)\
        XCTAssertEqual(record.maxAltitude, 0, accuracy: 0.01)\
        XCTAssertEqual(record.outcome, .failedToLiftOff)\
    \}\
\
    // Core Test 4: Staging reduces mass by exactly the dropped stage.\
    func testStagingDropsExactStageMass() \{\
        let sim = RocketSimulator(\
            design: .twoStageExplorer,\
            environment: .earthCalm,\
            seed: 99,\
            catalog: catalog\
        )\
        XCTAssertEqual(sim.initialStats.stages.count, 2)\
\
        // Fly 5 seconds then separate Stage 1\
        for _ in 0..<(120 * 5) \{ sim.step() \}\
        let massBefore = sim.currentMass\
        let stage1FuelRemaining = sim.activeStageFuelRemaining\
        let stage1DryMass = sim.initialStats.stages[0].dryMass\
        let expectedDroppedMass = stage1DryMass + stage1FuelRemaining\
\
        let separated = sim.triggerStageSeparation()\
        XCTAssertTrue(separated)\
\
        let massAfter = sim.currentMass\
        XCTAssertEqual(massBefore - massAfter, expectedDroppedMass, accuracy: 0.001)\
    \}\
\
    // Core Test 5: The same design, environment and seed give identical telemetry.\
    func testDeterminismWithSameSeedAndRandomFailures() \{\
        let env = SimulationEnvironment(body: .earth, windSpeed: 6.5, airDensityMultiplier: 1.0, randomFailuresEnabled: true)\
        let simA = RocketSimulator(design: .starterHopper, environment: env, seed: 123456, catalog: catalog)\
        let simB = RocketSimulator(design: .starterHopper, environment: env, seed: 123456, catalog: catalog)\
\
        simA.skipToLanding(maxSimulatedSeconds: 180)\
        simB.skipToLanding(maxSimulatedSeconds: 180)\
\
        let recA = simA.buildFlightRecord()\
        let recB = simB.buildFlightRecord()\
\
        XCTAssertEqual(recA.maxAltitude, recB.maxAltitude, accuracy: 1e-9)\
        XCTAssertEqual(recA.landingSpeed, recB.landingSpeed, accuracy: 1e-9)\
        XCTAssertEqual(recA.telemetry.count, recB.telemetry.count)\
        XCTAssertEqual(recA.events.map(\\.kind), recB.events.map(\\.kind))\
    \}\
\
    // Core Test 6: A blueprint exported from the web version imports correctly.\
    func testWebBlueprintImport() throws \{\
        let webJSON = """\
        \{\
          "name": "Web Hopper Export",\
          "finSymmetry": 4,\
          "parts": [\
            "nose-cone",\
            \{ "id": "parachute-mk1" \},\
            \{ "type": "small-tank" \},\
            \{ "id": "fin-set", "symmetry": 3 \},\
            "engine-sm"\
          ]\
        \}\
        """\
        let data = Data(webJSON.utf8)\
        let imported = try BlueprintCodec.decode(data: data, catalog: catalog)\
\
        XCTAssertEqual(imported.name, "Web Hopper Export")\
        XCTAssertEqual(imported.parts.count, 5)\
        XCTAssertEqual(imported.parts[0].partId, "nose_ogive")\
        XCTAssertEqual(imported.parts[1].partId, "chute_mk1")\
        XCTAssertEqual(imported.parts[2].partId, "tank_small")\
        XCTAssertEqual(imported.parts[3].partId, "fin_small")\
        XCTAssertEqual(imported.parts[3].symmetry, 3)\
        XCTAssertEqual(imported.parts[4].partId, "engine_spark")\
    \}\
\
    // Bonus Physics Verification: Stable finned rocket turns INTO the wind (weathercocking).\
    func testStableRocketWeathercocksIntoWind() \{\
        // Positive wind blows right (+X), so a stable rocket must nose left (negative angle).\
        let windyEnv = SimulationEnvironment(body: .earth, windSpeed: 14.0, airDensityMultiplier: 1.0, randomFailuresEnabled: false)\
        let sim = RocketSimulator(design: .starterHopper, environment: windyEnv, seed: 42, catalog: catalog)\
\
        for _ in 0..<(120 * 6) \{ sim.step() \}\
\
        XCTAssertLessThan(sim.angle, -0.02, "Stable rocket should weathercock into the rightward wind (angle < 0).")\
    \}\
\}}