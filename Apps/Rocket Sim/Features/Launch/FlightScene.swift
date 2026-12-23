import SpriteKit
import UIKit
import RocketCore

/// Dual-mode SpriteKit renderer for OrbitalSimulator:
/// - Physics View: rocket-centered, curved planetary horizon, burn marks, reentry plasma, RCS puffs, nearby station
/// - Map View: Keplerian orbit conic, AP/PE, SOI ring, Apogee Station, satellites, Hohmann transfer window
final class FlightScene: SKScene {
    // Physics view nodes
    private let physicsRoot = SKNode()
    private let starsNode = SKNode()
    private let planetHorizonNode = SKShapeNode()
    private let atmoHorizonNode = SKShapeNode()
    private let padTowerNode = SKShapeNode()
    private let ghostTrailNode = SKShapeNode()
    private let trailNode = SKShapeNode()
    private let nearbyVesselNode = SKNode()
    private let rocketNode = SKNode()
    private let rocketBodyNode = SKNode()
    private let burnOverlayNode = SKShapeNode()
    private let flameNode = SKShapeNode()
    private let flameCoreNode = SKShapeNode()
    private let machConeNode = SKShapeNode()
    private let plasmaGlowNode = SKShapeNode()
    private let chuteNode = SKNode()
    private let physicsCamera = SKCameraNode()

    // Map view nodes
    private let mapRoot = SKNode()
    private let mapSOIRing = SKShapeNode()
    private let mapAtmoRing = SKShapeNode()
    private let mapPlanetNode = SKShapeNode()
    private let mapPadDot = SKShapeNode(circleOfRadius: 4)
    private let mapSatellitesNode = SKNode()
    private let mapTargetOrbitPath = SKShapeNode()
    private let mapOrbitPath = SKShapeNode()
    private let mapRocketDot = SKShapeNode()
    private let mapTargetDot = SKShapeNode(circleOfRadius: 6)
    private let mapTransferMarker = SKShapeNode(circleOfRadius: 7)
    private let mapApLabel = SKLabelNode(fontNamed: "Menlo-Bold")
    private let mapPeLabel = SKLabelNode(fontNamed: "Menlo-Bold")
    private let mapTargetLabel = SKLabelNode(fontNamed: "Menlo-Bold")
    private let mapTransferLabel = SKLabelNode(fontNamed: "Menlo-Bold")

    private var catalog: PartCatalog = .default
    private var lastActiveParts: [Int] = []
    private var lastLegsDeployed = false
    private var lastSolarDeployed = false
    private var lastFairingJettisoned = false
    private var lastChuteIsMain: Bool?
    private var trailPoints: [CGPoint] = []
    private var smokeCounter = 0
    private var rcsCounter = 0
    private var rocketHeightPx: CGFloat = 90
    private let pixelsPerMeter: CGFloat = 12.0

    var isMapMode: Bool = false { didSet { updateModeVisibility() } }
    var mapZoom: CGFloat = 1.0

    override func didMove(to view: SKView) {
        physicsWorld.gravity = .zero
        physicsWorld.speed = 0
        if physicsRoot.parent == nil {
            setupSceneGraph()
        }
        updateModeVisibility()
    }

    func setMapView(_ enabled: Bool, zoom: CGFloat = 1.0) {
        isMapMode = enabled
        mapZoom = max(0.15, min(12.0, zoom))
        updateModeVisibility()
    }

    private func updateModeVisibility() {
        physicsRoot.isHidden = isMapMode
        mapRoot.isHidden = !isMapMode
        if isMapMode {
            backgroundColor = UIColor(red: 0.01, green: 0.02, blue: 0.05, alpha: 1)
            camera?.position = .zero
            camera?.setScale(1.0)
            starsNode.alpha = 0.85
            starsNode.setScale(1.0)
        }
    }

    private func setupSceneGraph() {
        camera = physicsCamera
        addChild(physicsCamera)
        setupStarfield()
        physicsCamera.addChild(starsNode)

        addChild(physicsRoot)
        addChild(mapRoot)

        // Curved planet & atmosphere horizon
        atmoHorizonNode.strokeColor = .clear
        atmoHorizonNode.zPosition = -3
        physicsRoot.addChild(atmoHorizonNode)

        planetHorizonNode.lineWidth = 2.5
        planetHorizonNode.zPosition = -2
        physicsRoot.addChild(planetHorizonNode)

        // Pad gantry tower
        let towerPath = CGMutablePath()
        towerPath.addRect(CGRect(x: -44, y: 0, width: 88, height: 10))
        towerPath.addRect(CGRect(x: -24, y: 10, width: 7, height: 130))
        towerPath.addRect(CGRect(x: -17, y: 55, width: 16, height: 4))
        towerPath.addRect(CGRect(x: -17, y: 105, width: 16, height: 4))
        padTowerNode.path = towerPath
        padTowerNode.fillColor = UIColor(white: 0.36, alpha: 1)
        padTowerNode.strokeColor = UIColor.cyan.withAlphaComponent(0.55)
        padTowerNode.lineWidth = 1.4
        padTowerNode.zPosition = 1
        physicsRoot.addChild(padTowerNode)

        ghostTrailNode.strokeColor = UIColor.white.withAlphaComponent(0.28)
        ghostTrailNode.lineWidth = 2.0
        ghostTrailNode.zPosition = 2
        physicsRoot.addChild(ghostTrailNode)

        trailNode.strokeColor = UIColor.cyan.withAlphaComponent(0.8)
        trailNode.lineWidth = 2.8
        trailNode.zPosition = 3
        physicsRoot.addChild(trailNode)

        // Nearby station proxy for orbital rendezvous & docking
        let stBody = SKShapeNode(rectOf: CGSize(width: 22, height: 46), cornerRadius: 3)
        stBody.fillColor = UIColor(white: 0.85, alpha: 1)
        stBody.strokeColor = UIColor.systemYellow
        stBody.lineWidth = 1.5
        nearbyVesselNode.addChild(stBody)
        for side: CGFloat in [-1, 1] {
            let panel = SKShapeNode(rectOf: CGSize(width: 48, height: 14))
            panel.fillColor = UIColor(red: 0.1, green: 0.38, blue: 0.85, alpha: 1)
            panel.strokeColor = .cyan
            panel.position = CGPoint(x: side * 38, y: 0)
            nearbyVesselNode.addChild(panel)
        }
        let stLbl = SKLabelNode(fontNamed: "Menlo-Bold")
        stLbl.text = "STATION"
        stLbl.fontSize = 11
        stLbl.fontColor = .systemYellow
        stLbl.position = CGPoint(x: 0, y: 30)
        nearbyVesselNode.addChild(stLbl)
        nearbyVesselNode.isHidden = true
        nearbyVesselNode.zPosition = 8
        physicsRoot.addChild(nearbyVesselNode)

        // Rocket assembly
        rocketNode.zPosition = 10
        physicsRoot.addChild(rocketNode)
        rocketNode.addChild(chuteNode)
        rocketNode.addChild(flameNode)
        rocketNode.addChild(rocketBodyNode)
        rocketNode.addChild(burnOverlayNode)
        rocketNode.addChild(machConeNode)
        rocketNode.addChild(plasmaGlowNode)

        buildFlameGraphic()
        buildMachConeGraphic()
        buildPlasmaGraphic()
        setupMapGraph()
    }

    private func setupMapGraph() {
        mapSOIRing.fillColor = .clear
        mapSOIRing.strokeColor = UIColor.white.withAlphaComponent(0.18)
        mapSOIRing.lineWidth = 1.2
        mapRoot.addChild(mapSOIRing)

        mapAtmoRing.strokeColor = UIColor.cyan.withAlphaComponent(0.32)
        mapAtmoRing.lineWidth = 1.4
        mapRoot.addChild(mapAtmoRing)

        mapPlanetNode.strokeColor = UIColor.white.withAlphaComponent(0.4)
        mapPlanetNode.lineWidth = 2.0
        mapRoot.addChild(mapPlanetNode)

        mapPadDot.fillColor = .systemGreen
        mapPadDot.strokeColor = .black
        mapPadDot.lineWidth = 1.2
        mapRoot.addChild(mapPadDot)

        mapRoot.addChild(mapSatellitesNode)

        mapTargetOrbitPath.strokeColor = UIColor.systemYellow.withAlphaComponent(0.45)
        mapTargetOrbitPath.lineWidth = 1.4
        mapRoot.addChild(mapTargetOrbitPath)

        mapOrbitPath.lineWidth = 2.2
        mapRoot.addChild(mapOrbitPath)

        let chevron = CGMutablePath()
        chevron.move(to: CGPoint(x: 0, y: 12))
        chevron.addLine(to: CGPoint(x: -7, y: -9))
        chevron.addLine(to: CGPoint(x: 0, y: -4))
        chevron.addLine(to: CGPoint(x: 7, y: -9))
        chevron.closeSubpath()
        mapRocketDot.path = chevron
        mapRocketDot.fillColor = .cyan
        mapRocketDot.strokeColor = .white
        mapRocketDot.lineWidth = 1.2
        mapRocketDot.zPosition = 20
        mapRoot.addChild(mapRocketDot)

        mapTargetDot.fillColor = .systemYellow
        mapTargetDot.strokeColor = .black
        mapTargetDot.lineWidth = 1.2
        mapTargetDot.zPosition = 18
        mapRoot.addChild(mapTargetDot)

        mapTransferMarker.fillColor = UIColor.systemOrange.withAlphaComponent(0.3)
        mapTransferMarker.strokeColor = .systemOrange
        mapTransferMarker.lineWidth = 2
        mapTransferMarker.zPosition = 17
        mapRoot.addChild(mapTransferMarker)

        for lbl in [mapApLabel, mapPeLabel, mapTargetLabel, mapTransferLabel] {
            lbl.fontSize = 11
            lbl.horizontalAlignmentMode = .center
            lbl.zPosition = 25
            mapRoot.addChild(lbl)
        }
        mapApLabel.fontColor = .systemYellow
        mapPeLabel.fontColor = .cyan
        mapTargetLabel.fontColor = .systemYellow
        mapTransferLabel.fontColor = .systemOrange
    }

    private func setupStarfield() {
        starsNode.removeAllChildren()
        starsNode.zPosition = -20
        var seed: UInt64 = 0x5EED_CAFE
        func rand() -> CGFloat {
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            return CGFloat((seed >> 33) & 0xFFFF) / CGFloat(0xFFFF)
        }
        for _ in 0..<120 {
            let dot = SKShapeNode(circleOfRadius: rand() * 1.5 + 0.5)
            dot.fillColor = UIColor.white.withAlphaComponent(rand() * 0.65 + 0.35)
            dot.strokeColor = .clear
            dot.position = CGPoint(x: (rand() - 0.5) * 1400, y: (rand() - 0.5) * 1800)
            starsNode.addChild(dot)
        }
    }

    func configure(design: RocketDesign, body: CelestialBodySpec, catalog: PartCatalog, ghostRecord: FlightRecord?) {
        self.catalog = catalog
        self.trailPoints.removeAll()
        self.trailNode.path = nil
        self.lastActiveParts.removeAll()
        self.lastLegsDeployed = false
        self.lastSolarDeployed = false
        self.lastFairingJettisoned = false
        self.lastChuteIsMain = nil

        if let ghost = ghostRecord, !ghost.telemetry.isEmpty {
            let p = CGMutablePath()
            for (i, f) in ghost.telemetry.enumerated() {
                let pt = CGPoint(x: CGFloat(f.x) * pixelsPerMeter, y: CGFloat(f.y) * pixelsPerMeter)
                if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
            }
            ghostTrailNode.path = p.copy(dashingWithPhase: 0, lengths: [10, 8])
        } else {
            ghostTrailNode.path = nil
        }

        rebuildRocketVisual(
            design: design,
            activeIndices: Array(design.parts.indices),
            legsDeployed: design.parts.contains(where: { $0.preDeployed && catalog.part(id: $0.partId)?.isLandingLeg == true }),
            solarDeployed: design.parts.contains(where: { $0.preDeployed && catalog.part(id: $0.partId)?.id == "solar_panel" }),
            fairingsJettisoned: false
        )
        rocketNode.position = CGPoint(x: 0, y: 10)
        rocketNode.zRotation = 0
        flameNode.isHidden = true
        plasmaGlowNode.isHidden = true
        machConeNode.isHidden = true
        chuteNode.isHidden = true
        burnOverlayNode.alpha = 0
        physicsCamera.position = CGPoint(x: 0, y: 110)
        physicsCamera.setScale(1.0)
        backgroundColor = skyColor(for: body, altitude: 0)
    }

    func render(simulator: OrbitalSimulator) {
        if isMapMode {
            renderMapView(simulator: simulator)
            return
        }

        let active = simulator.activePartIndices
        if active != lastActiveParts
            || simulator.legsDeployed != lastLegsDeployed
            || simulator.solarDeployed != lastSolarDeployed
            || simulator.fairingsJettisoned != lastFairingJettisoned {
            if !lastActiveParts.isEmpty && active != lastActiveParts {
                spawnDebris(at: rocketNode.position, angle: rocketNode.zRotation)
            }
            rebuildRocketVisual(
                design: simulator.design,
                activeIndices: active,
                legsDeployed: simulator.legsDeployed,
                solarDeployed: simulator.solarDeployed,
                fairingsJettisoned: simulator.fairingsJettisoned
            )
        }

        let alt = simulator.altitude
        let xMeters = simulator.downrangeX
        let rocketPos = CGPoint(x: CGFloat(xMeters) * pixelsPerMeter, y: max(10, CGFloat(alt) * pixelsPerMeter + 10))
        rocketNode.position = rocketPos
        // SpriteKit +zRotation is CCW; simulator +angle is CW
        rocketNode.zRotation = -CGFloat(simulator.angle)

        // Dynamic curved planetary horizon centered beneath the rocket
        let spec = simulator.currentBody
        let bodyRpx = CGFloat(spec.radius(for: simulator.difficulty)) * pixelsPerMeter
        let visualR = min(bodyRpx, 2_500_000) // Cap float32 precision while maintaining crisp curvature
        let planetCenter = CGPoint(x: rocketPos.x, y: rocketPos.y - CGFloat(alt) * pixelsPerMeter - visualR)
        planetHorizonNode.path = CGPath(ellipseIn: CGRect(x: planetCenter.x - visualR, y: planetCenter.y - visualR, width: visualR * 2, height: visualR * 2), transform: nil)
        planetHorizonNode.fillColor = hexColor(spec.colorHex).withAlphaComponent(0.95)
        planetHorizonNode.strokeColor = hexColor(spec.atmosphereHex ?? "#88AACC").withAlphaComponent(0.65)

        if let atmoHex = spec.atmosphereHex, spec.baseAtmosphereHeight > 0 {
            let atmoPx = visualR + CGFloat(spec.atmosphereHeight(for: simulator.difficulty)) * pixelsPerMeter
            atmoHorizonNode.isHidden = false
            atmoHorizonNode.path = CGPath(ellipseIn: CGRect(x: planetCenter.x - atmoPx, y: planetCenter.y - atmoPx, width: atmoPx * 2, height: atmoPx * 2), transform: nil)
            atmoHorizonNode.fillColor = hexColor(atmoHex).withAlphaComponent(0.11)
        } else {
            atmoHorizonNode.isHidden = true
        }

        // Pad tower only visible near pad
        padTowerNode.isHidden = abs(xMeters) > 600 || alt > 1200

        // Nearby orbital target (e.g. Apogee Orbital Station within 4 km)
        if let vessel = simulator.worldVessels.first(where: { $0.bodyId == simulator.bodyId && ($0.id == simulator.targetVesselId || hypot($0.px - simulator.px, $0.py - simulator.py) < 4000) }) {
            let dx = vessel.px - simulator.px
            let dy = vessel.py - simulator.py
            let dist = hypot(dx, dy)
            if dist < 4000 {
                nearbyVesselNode.isHidden = false
                let up = simulator.localUp
                let rx = up.y, ry = -up.x
                let localRight = dx * rx + dy * ry
                let localUpM = dx * up.x + dy * up.y
                nearbyVesselNode.position = CGPoint(x: rocketPos.x + CGFloat(localRight) * pixelsPerMeter, y: rocketPos.y + CGFloat(localUpM) * pixelsPerMeter)
            } else {
                nearbyVesselNode.isHidden = true
            }
        } else {
            nearbyVesselNode.isHidden = true
        }

        // Flame & gimbal feedback
        let burning = simulator.isEngineBurning
        flameNode.isHidden = !burning
        if burning {
            let throttleScale = CGFloat(max(0.28, simulator.isSolidBoosterLit ? 1.0 : simulator.controls.throttle))
            let flicker = UIAccessibility.isReduceMotionEnabled ? 1.0 : CGFloat.random(in: 0.86...1.22)
            flameNode.yScale = throttleScale * flicker
            flameNode.xScale = 0.72 + 0.30 * throttleScale
            flameNode.zRotation = CGFloat(simulator.currentGimbalAngle) * 2.4
            if !UIAccessibility.isReduceMotionEnabled && spec.baseAirDensity > 0 && alt < 1800 {
                smokeCounter += 1
                if smokeCounter % 3 == 0 { spawnSmoke(at: rocketPos, angle: rocketNode.zRotation) }
            }
        } else {
            flameNode.zRotation = 0
        }

        // RCS puffs (rotation + translation)
        if !UIAccessibility.isReduceMotionEnabled && simulator.controls.rcsOn && simulator.hasRCS &&
            (simulator.rcsFiringDirection != 0 || abs(simulator.controls.rcsTranslateX) > 0.05 || abs(simulator.controls.rcsTranslateY) > 0.05) {
            rcsCounter += 1
            if rcsCounter % 2 == 0 {
                spawnRCSPuff(at: rocketPos, angle: rocketNode.zRotation, dir: simulator.rcsFiringDirection != 0 ? simulator.rcsFiringDirection : 1)
            }
        }

        // Transonic Mach cone
        let showMach = spec.baseAirDensity > 0 && simulator.currentDynamicPressure > 500 && simulator.currentMach >= 0.88 && simulator.currentMach <= 1.14
        machConeNode.isHidden = !showMach
        if showMach {
            machConeNode.position = CGPoint(x: 0, y: rocketHeightPx * 0.62)
            machConeNode.alpha = CGFloat(max(0, 1.0 - abs(simulator.currentMach - 1.0) / 0.14) * 0.65)
        }

        // Reentry plasma envelope & burn marks
        let heatRatio = simulator.reentryHeatRatio
        plasmaGlowNode.isHidden = heatRatio < 0.08
        if heatRatio >= 0.08 {
            plasmaGlowNode.position = CGPoint(x: 0, y: rocketHeightPx * 0.5)
            plasmaGlowNode.alpha = CGFloat(min(0.95, heatRatio * 1.15))
            plasmaGlowNode.setScale(CGFloat(0.9 + heatRatio * 0.45))
        }
        burnOverlayNode.alpha = CGFloat(simulator.burnMarkIntensity * 0.55)

        // Parachute canopy
        let chuteDeployed = simulator.chuteState == .deployed
        chuteNode.isHidden = !chuteDeployed
        if chuteDeployed {
            let isMain = simulator.isMainChuteActive
            if lastChuteIsMain != isMain {
                lastChuteIsMain = isMain
                buildChuteGraphic(isMain: isMain)
            }
            chuteNode.zRotation = -rocketNode.zRotation * 0.6
        }

        // Trail
        if simulator.hasLiftedOff && alt < 120_000 {
            if let last = trailPoints.last {
                if hypot(rocketPos.x - last.x, rocketPos.y - last.y) > 10 {
                    trailPoints.append(rocketPos)
                    if trailPoints.count > 260 { trailPoints.removeFirst() }
                }
            } else {
                trailPoints.append(rocketPos)
            }
            if trailPoints.count > 1 {
                let path = CGMutablePath()
                path.addLines(between: trailPoints)
                trailNode.path = path
            }
        }

        // Sky fade, starfield, and camera tracking
        backgroundColor = skyColor(for: spec, altitude: alt)
        starsNode.alpha = starOpacity(for: spec, altitude: alt)
        let targetScale = CGFloat(min(6.0, max(1.0, 1.0 + alt / 3000.0)))
        physicsCamera.setScale(physicsCamera.xScale + (targetScale - physicsCamera.xScale) * 0.1)
        starsNode.setScale(physicsCamera.xScale)
        let targetCam = CGPoint(x: rocketPos.x, y: max(100 * targetScale, rocketPos.y + 35 * targetScale))
        physicsCamera.position = CGPoint(
            x: physicsCamera.position.x + (targetCam.x - physicsCamera.position.x) * 0.25,
            y: physicsCamera.position.y + (targetCam.y - physicsCamera.position.y) * 0.25
        )
    }

    private func renderMapView(simulator: OrbitalSimulator) {
        let minDim = max(240.0, min(size.width, size.height))
        let spec = simulator.currentBody
        let rPlanet = spec.radius(for: simulator.difficulty)
        let maxAp = simulator.currentOrbit.isEscape ? rPlanet * 2.5 : max(rPlanet * 1.3, rPlanet + min(rPlanet * 4.0, simulator.currentOrbit.apoapsisAltitude))
        let baseScale = (minDim * 0.36) / CGFloat(max(rPlanet * 1.25, maxAp))
        let scale = baseScale * mapZoom

        let drawR = CGFloat(rPlanet) * scale
        mapPlanetNode.path = CGPath(ellipseIn: CGRect(x: -drawR, y: -drawR, width: drawR * 2, height: drawR * 2), transform: nil)
        mapPlanetNode.fillColor = hexColor(spec.colorHex)

        if let atmoHex = spec.atmosphereHex, spec.baseAtmosphereHeight > 0 {
            let atmoR = CGFloat(rPlanet + spec.atmosphereHeight(for: simulator.difficulty)) * scale
            mapAtmoRing.isHidden = false
            mapAtmoRing.path = CGPath(ellipseIn: CGRect(x: -atmoR, y: -atmoR, width: atmoR * 2, height: atmoR * 2), transform: nil)
            mapAtmoRing.fillColor = hexColor(atmoHex).withAlphaComponent(0.14)
        } else {
            mapAtmoRing.isHidden = true
        }

        let soiR = CGFloat(spec.soiRadius * simulator.difficulty.radiusScale) * scale
        mapSOIRing.isHidden = soiR > minDim * 4
        if !mapSOIRing.isHidden {
            mapSOIRing.path = CGPath(ellipseIn: CGRect(x: -soiR, y: -soiR, width: soiR * 2, height: soiR * 2), transform: nil)
        }

        mapPadDot.position = CGPoint(x: 0, y: drawR)

        // Satellites (e.g., Moon around Earth)
        mapSatellitesNode.removeAllChildren()
        for sat in simulator.solarSystem.satellites(of: simulator.bodyId) {
            let satR = CGFloat(sat.orbitRadius * simulator.difficulty.radiusScale) * scale
            if satR < minDim * 5 {
                let ring = SKShapeNode(circleOfRadius: satR)
                ring.fillColor = .clear
                ring.strokeColor = UIColor.white.withAlphaComponent(0.14)
                ring.lineWidth = 1
                mapSatellitesNode.addChild(ring)

                let st = simulator.solarSystem.bodyState(id: sat.id, at: simulator.time, difficulty: simulator.difficulty)
                let dot = SKShapeNode(circleOfRadius: max(4, CGFloat(sat.radius(for: simulator.difficulty)) * scale))
                dot.fillColor = hexColor(sat.colorHex)
                dot.strokeColor = simulator.targetBodyId == sat.id ? .systemOrange : .white.withAlphaComponent(0.5)
                dot.position = CGPoint(x: CGFloat(st.x) * scale, y: CGFloat(st.y) * scale)
                mapSatellitesNode.addChild(dot)

                let lbl = SKLabelNode(fontNamed: "Menlo-Bold")
                lbl.text = sat.name
                lbl.fontSize = 10
                lbl.fontColor = .white.withAlphaComponent(0.75)
                lbl.position = CGPoint(x: dot.position.x, y: dot.position.y + 10)
                mapSatellitesNode.addChild(lbl)
            }
        }

        // Player rocket position & heading
        let rocketPos = CGPoint(x: CGFloat(simulator.px) * scale, y: CGFloat(simulator.py) * scale)
        mapRocketDot.position = rocketPos
        mapRocketDot.zRotation = -CGFloat(simulator.angle)

        // Orbit conic curve
        let orb = simulator.currentOrbit
        let path = CGMutablePath()
        let samples = 120
        var started = false
        for i in 0...samples {
            let nu: Double = orb.isEscape
                ? (-1.8 + 3.6 * Double(i) / Double(samples))
                : (-.pi + 2.0 * .pi * Double(i) / Double(samples))
            let pt = orb.point(atTrueAnomaly: nu)
            let dist = hypot(pt.x, pt.y)
            if !dist.isFinite || dist > rPlanet * 40 { continue }
            let mp = CGPoint(x: CGFloat(pt.x) * scale, y: CGFloat(pt.y) * scale)
            if !started { path.move(to: mp); started = true } else { path.addLine(to: mp) }
        }
        mapOrbitPath.path = orb.isStableOrbit ? path : path.copy(dashingWithPhase: 0, lengths: [6, 5])
        mapOrbitPath.strokeColor = orb.isEscape
            ? UIColor.systemOrange
            : (orb.isStableOrbit ? UIColor.systemGreen : UIColor.white.withAlphaComponent(0.78))

        // AP / PE labels
        if !orb.isEscape && orb.apoapsisAltitude > 1000 {
            let apPt = orb.point(atTrueAnomaly: .pi)
            mapApLabel.isHidden = false
            mapApLabel.position = CGPoint(x: CGFloat(apPt.x) * scale, y: CGFloat(apPt.y) * scale + 10)
            mapApLabel.text = String(format: "AP %.1f km", orb.apoapsisAltitude / 1000.0)
        } else {
            mapApLabel.isHidden = true
        }
        if orb.periapsisAltitude > 0 {
            let pePt = orb.point(atTrueAnomaly: 0)
            mapPeLabel.isHidden = false
            mapPeLabel.position = CGPoint(x: CGFloat(pePt.x) * scale, y: CGFloat(pePt.y) * scale - 14)
            mapPeLabel.text = String(format: "PE %.1f km", orb.periapsisAltitude / 1000.0)
        } else {
            mapPeLabel.isHidden = true
        }

        // Target vessel orbit (e.g., Apogee Orbital Station)
        if let target = simulator.worldVessels.first(where: { $0.bodyId == simulator.bodyId && ($0.id == simulator.targetVesselId || simulator.targetVesselId == nil) }) {
            let tOrb = OrbitMechanics.solve(px: target.px, py: target.py, vx: target.vx, vy: target.vy, body: spec, difficulty: simulator.difficulty)
            let tp = CGMutablePath()
            for i in 0...90 {
                let nu = -.pi + 2.0 * .pi * Double(i) / 90.0
                let pt = tOrb.point(atTrueAnomaly: nu)
                let mp = CGPoint(x: CGFloat(pt.x) * scale, y: CGFloat(pt.y) * scale)
                if i == 0 { tp.move(to: mp) } else { tp.addLine(to: mp) }
            }
            mapTargetOrbitPath.path = tp
            mapTargetDot.isHidden = false
            mapTargetLabel.isHidden = false
            mapTargetDot.position = CGPoint(x: CGFloat(target.px) * scale, y: CGFloat(target.py) * scale)
            mapTargetLabel.position = CGPoint(x: mapTargetDot.position.x, y: mapTargetDot.position.y + 10)
            mapTargetLabel.text = target.name
        } else {
            mapTargetOrbitPath.path = nil
            mapTargetDot.isHidden = true
            mapTargetLabel.isHidden = true
        }

        // Hohmann Transfer Window marker
        if let plan = simulator.activeTransferPlan() {
            let rNow = max(rPlanet * 1.05, hypot(simulator.px, simulator.py))
            let angle = atan2(simulator.py, simulator.px) + OrbitMechanics.normalizeAngle(plan.currentPhaseAngleRad - plan.transferWindowAngleRad)
            let mp = CGPoint(x: CGFloat(rNow * cos(angle)) * scale, y: CGFloat(rNow * sin(angle)) * scale)
            mapTransferMarker.isHidden = false
            mapTransferLabel.isHidden = false
            mapTransferMarker.position = mp
            mapTransferLabel.position = CGPoint(x: mp.x, y: mp.y - 18)
            mapTransferLabel.text = plan.isInWindow
                ? String(format: "WINDOW OPEN · Δv %.0f", abs(plan.burn1DeltaV))
                : String(format: "TRANSFER Δv %.0f", abs(plan.burn1DeltaV))
        } else {
            mapTransferMarker.isHidden = true
            mapTransferLabel.isHidden = true
        }
    }

    private func rebuildRocketVisual(design: RocketDesign, activeIndices: [Int], legsDeployed: Bool, solarDeployed: Bool, fairingsJettisoned: Bool) {
        lastActiveParts = activeIndices
        lastLegsDeployed = legsDeployed
        lastSolarDeployed = solarDeployed
        lastFairingJettisoned = fairingsJettisoned
        rocketBodyNode.removeAllChildren()

        let items = activeIndices.compactMap { idx -> (PlacedPart, PartDefinition)? in
            guard idx < design.parts.count, let def = catalog.part(id: design.parts[idx].partId) else { return nil }
            if def.isFairing && fairingsJettisoned { return nil }
            return (design.parts[idx], def)
        }

        let totalH = items.filter { $0.0.gridX == 0 }.reduce(CGFloat(0)) { $0 + CGFloat($1.1.height) * pixelsPerMeter }
        rocketHeightPx = max(40, totalH)
        var cursorY = rocketHeightPx

        for (placed, def) in items {
            let h = max(8, CGFloat(def.height) * pixelsPerMeter)
            let w = max(8, CGFloat(def.diameter) * pixelsPerMeter)
            let isSide = placed.gridX != 0
            let gridXpx = CGFloat(placed.gridX) * (pixelsPerMeter * 0.5)
            let bottomY = isSide ? max(0, rocketHeightPx - CGFloat(placed.gridY) * (pixelsPerMeter * 0.5) - h) : (cursorY - h)
            if !isSide { cursorY -= h }

            let grp = SKNode()
            grp.position = CGPoint(x: gridXpx + CGFloat(placed.offsetX) * pixelsPerMeter, y: 0)
            let shape = SKShapeNode()

            switch def.category {
            case .nose:
                let p = CGMutablePath()
                p.move(to: CGPoint(x: 0, y: bottomY + h))
                p.addQuadCurve(to: CGPoint(x: w / 2, y: bottomY), control: CGPoint(x: w / 2, y: bottomY + h * 0.65))
                p.addLine(to: CGPoint(x: -w / 2, y: bottomY))
                p.addQuadCurve(to: CGPoint(x: 0, y: bottomY + h), control: CGPoint(x: -w / 2, y: bottomY + h * 0.65))
                p.closeSubpath()
                shape.path = p
                shape.fillColor = skinUIColor(placed.skin)
            case .staging:
                shape.path = CGPath(rect: CGRect(x: -w / 2, y: bottomY, width: w, height: h), transform: nil)
                shape.fillColor = UIColor.systemYellow
            case .tank:
                shape.path = CGPath(rect: CGRect(x: -w / 2, y: bottomY, width: w, height: h), transform: nil)
                shape.fillColor = skinUIColor(placed.skin)
            case .decoupler:
                shape.path = CGPath(rect: CGRect(x: -w * 0.54, y: bottomY, width: w * 1.08, height: h), transform: nil)
                shape.fillColor = UIColor(red: 0.98, green: 0.78, blue: 0.18, alpha: 1)
            case .chute:
                shape.path = CGPath(rect: CGRect(x: -w / 2, y: bottomY, width: w, height: h), transform: nil)
                shape.fillColor = .systemOrange
            case .command:
                shape.path = CGPath(rect: CGRect(x: -w / 2, y: bottomY, width: w, height: h), transform: nil)
                shape.fillColor = def.isCommand ? skinUIColor(placed.skin) : UIColor(red: 0.22, green: 0.36, blue: 0.52, alpha: 1)
            case .landing:
                shape.path = CGPath(rect: CGRect(x: -w / 2, y: bottomY, width: w, height: h), transform: nil)
                shape.fillColor = def.isRoverWheel ? UIColor(white: 0.22, alpha: 1) : UIColor.systemOrange
                if def.isLandingLeg && legsDeployed {
                    let leg = CGMutablePath()
                    leg.move(to: CGPoint(x: 0, y: bottomY + h * 0.7))
                    leg.addLine(to: CGPoint(x: placed.gridX < 0 ? -w * 1.3 : w * 1.3, y: bottomY - h * 0.9))
                    let lNode = SKShapeNode(path: leg)
                    lNode.strokeColor = .systemOrange
                    lNode.lineWidth = 3
                    grp.addChild(lNode)
                }
            case .utility:
                shape.path = CGPath(rect: CGRect(x: -w / 2, y: bottomY, width: w, height: h), transform: nil)
                shape.fillColor = def.isHeatShield ? UIColor(red: 0.62, green: 0.24, blue: 0.14, alpha: 1) : (def.isFairing ? UIColor(white: 0.92, alpha: 0.85) : UIColor(white: 0.3, alpha: 1))
                if def.id == "solar_panel" && solarDeployed {
                    let wing = SKShapeNode(rect: CGRect(x: placed.gridX < 0 ? -w * 2.2 : w * 0.5, y: bottomY + h * 0.15, width: w * 1.7, height: h * 0.7))
                    wing.fillColor = UIColor(red: 0.08, green: 0.36, blue: 0.82, alpha: 1)
                    wing.strokeColor = .cyan
                    grp.addChild(wing)
                }
            case .fin:
                let spanPx = max(w * 0.5, CGFloat(def.finSpan) * pixelsPerMeter)
                let p = CGMutablePath()
                p.addRect(CGRect(x: -w / 2, y: bottomY, width: w, height: h))
                p.move(to: CGPoint(x: -w / 2, y: bottomY + h))
                p.addLine(to: CGPoint(x: -w / 2 - spanPx, y: bottomY))
                p.addLine(to: CGPoint(x: -w / 2, y: bottomY))
                p.move(to: CGPoint(x: w / 2, y: bottomY + h))
                p.addLine(to: CGPoint(x: w / 2 + spanPx, y: bottomY))
                p.addLine(to: CGPoint(x: w / 2, y: bottomY))
                shape.path = p
                shape.fillColor = UIColor(red: 0.20, green: 0.72, blue: 0.95, alpha: 1)
            case .engine:
                let p = CGMutablePath()
                p.move(to: CGPoint(x: -w * 0.24, y: bottomY + h))
                p.addLine(to: CGPoint(x: w * 0.24, y: bottomY + h))
                p.addLine(to: CGPoint(x: w * 0.46, y: bottomY))
                p.addLine(to: CGPoint(x: -w * 0.46, y: bottomY))
                p.closeSubpath()
                shape.path = p
                shape.fillColor = def.isSolidBooster ? .systemOrange : UIColor(white: 0.32, alpha: 1)
            }

            shape.strokeColor = UIColor(red: 0.06, green: 0.12, blue: 0.20, alpha: 1)
            shape.lineWidth = 1.2
            grp.addChild(shape)
            rocketBodyNode.addChild(grp)
        }

        // Burn mark darkening overlay synced to rocket height
        burnOverlayNode.path = CGPath(roundedRect: CGRect(x: -18, y: 0, width: 36, height: rocketHeightPx), cornerWidth: 6, cornerHeight: 6, transform: nil)
        burnOverlayNode.fillColor = UIColor.black
        burnOverlayNode.strokeColor = .clear
        burnOverlayNode.alpha = 0

        chuteNode.position = CGPoint(x: 0, y: rocketHeightPx)
        flameNode.position = CGPoint(x: 0, y: 0)
    }

    private func buildChuteGraphic(isMain: Bool) {
        chuteNode.removeAllChildren()
        let r: CGFloat = isMain ? 44 : 24
        let h: CGFloat = isMain ? 66 : 42
        let lines = CGMutablePath()
        lines.move(to: .zero); lines.addLine(to: CGPoint(x: -r * 0.9, y: h))
        lines.move(to: .zero); lines.addLine(to: CGPoint(x: r * 0.9, y: h))
        let cords = SKShapeNode(path: lines)
        cords.strokeColor = .white.withAlphaComponent(0.75)
        cords.lineWidth = 1.2
        chuteNode.addChild(cords)
        let dome = CGMutablePath()
        dome.addArc(center: CGPoint(x: 0, y: h), radius: r, startAngle: 0, endAngle: .pi, clockwise: false)
        dome.closeSubpath()
        let canopy = SKShapeNode(path: dome)
        canopy.fillColor = isMain ? .systemOrange : .systemYellow
        canopy.strokeColor = .white
        canopy.lineWidth = 1.5
        chuteNode.addChild(canopy)
    }

    private func buildFlameGraphic() {
        let p = CGMutablePath()
        p.move(to: CGPoint(x: -8, y: 0))
        p.addLine(to: CGPoint(x: 8, y: 0))
        p.addLine(to: CGPoint(x: 0, y: -56))
        p.closeSubpath()
        flameNode.path = p
        flameNode.fillColor = .systemOrange
        flameNode.strokeColor = .systemYellow
        flameNode.lineWidth = 2

        let core = CGMutablePath()
        core.move(to: CGPoint(x: -4, y: 0))
        core.addLine(to: CGPoint(x: 4, y: 0))
        core.addLine(to: CGPoint(x: 0, y: -30))
        core.closeSubpath()
        flameCoreNode.path = core
        flameCoreNode.fillColor = .white
        flameCoreNode.strokeColor = .clear
        flameNode.addChild(flameCoreNode)
    }

    private func buildMachConeGraphic() {
        let p = CGMutablePath()
        p.move(to: CGPoint(x: -36, y: -24)); p.addLine(to: CGPoint(x: 0, y: 20)); p.addLine(to: CGPoint(x: 36, y: -24))
        p.closeSubpath()
        machConeNode.path = p
        machConeNode.fillColor = UIColor.white.withAlphaComponent(0.28)
        machConeNode.strokeColor = UIColor.cyan.withAlphaComponent(0.55)
        machConeNode.isHidden = true
    }

    private func buildPlasmaGraphic() {
        let p = CGMutablePath()
        p.addArc(center: .zero, radius: 36, startAngle: 0, endAngle: .pi, clockwise: false)
        plasmaGlowNode.path = p
        plasmaGlowNode.fillColor = .clear
        plasmaGlowNode.strokeColor = UIColor(red: 1.0, green: 0.42, blue: 0.10, alpha: 0.92)
        plasmaGlowNode.lineWidth = 10
        plasmaGlowNode.glowWidth = 9
        plasmaGlowNode.isHidden = true
    }

    private func spawnRCSPuff(at position: CGPoint, angle: CGFloat, dir: Int) {
        let sign = CGFloat(dir)
        let cosA = cos(angle), sinA = sin(angle)
        let puff = SKShapeNode(circleOfRadius: 4)
        puff.fillColor = UIColor.white.withAlphaComponent(0.75)
        puff.strokeColor = .clear
        puff.position = CGPoint(x: position.x - sinA * rocketHeightPx * 0.8 - cosA * sign * 8, y: position.y + cosA * rocketHeightPx * 0.8 - sinA * sign * 8)
        puff.zPosition = 9
        physicsRoot.addChild(puff)
        puff.run(SKAction.sequence([SKAction.group([SKAction.moveBy(x: -cosA * sign * 28, y: -sinA * sign * 28, duration: 0.25), SKAction.fadeOut(withDuration: 0.25)]), .removeFromParent()]))
    }

    private func spawnSmoke(at position: CGPoint, angle: CGFloat) {
        let puff = SKShapeNode(circleOfRadius: CGFloat.random(in: 5...9))
        puff.fillColor = UIColor(white: 0.9, alpha: 0.24)
        puff.strokeColor = .clear
        puff.position = CGPoint(x: position.x - sin(angle) * 10, y: position.y - cos(angle) * 10)
        puff.zPosition = 4
        physicsRoot.addChild(puff)
        puff.run(SKAction.sequence([SKAction.group([SKAction.scale(to: 2.8, duration: 0.9), SKAction.fadeOut(withDuration: 0.9), SKAction.moveBy(x: CGFloat.random(in: -14...14), y: -18, duration: 0.9)]), .removeFromParent()]))
    }

    private func spawnDebris(at position: CGPoint, angle: CGFloat) {
        guard position.y > 20 else { return }
        let d = SKShapeNode(rectOf: CGSize(width: 16, height: 34))
        d.fillColor = .lightGray; d.strokeColor = .orange
        d.position = position; d.zRotation = angle
        physicsRoot.addChild(d)
        d.run(SKAction.sequence([SKAction.group([SKAction.moveBy(x: CGFloat.random(in: -40...40), y: -140, duration: 1.5), SKAction.rotate(byAngle: 2.4, duration: 1.5), SKAction.fadeOut(withDuration: 1.5)]), .removeFromParent()]))
    }

    private func skinUIColor(_ skin: PartSkin) -> UIColor {
        switch skin {
        case .standard: return UIColor(white: 0.88, alpha: 1)
        case .metallic: return UIColor(red: 0.72, green: 0.78, blue: 0.84, alpha: 1)
        case .orange:   return UIColor(red: 0.88, green: 0.45, blue: 0.16, alpha: 1)
        case .black:    return UIColor(white: 0.22, alpha: 1)
        case .striped:  return UIColor(red: 0.75, green: 0.86, blue: 0.94, alpha: 1)
        }
    }

    private func starOpacity(for body: CelestialBodySpec, altitude: Double) -> CGFloat {
        if body.baseAirDensity <= 0 { return 0.92 }
        let maxH = max(1000, body.baseAtmosphereHeight)
        return CGFloat(min(0.92, max(0.0, (altitude - maxH * 0.18) / (maxH * 0.6))))
    }

    private func skyColor(for body: CelestialBodySpec, altitude: Double) -> UIColor {
        if body.baseAirDensity <= 0 { return UIColor(red: 0.01, green: 0.02, blue: 0.05, alpha: 1) }
        let fade = min(1.0, altitude / max(1000, body.baseAtmosphereHeight * 0.85))
        let base = hexColor(body.atmosphereHex ?? "#1E4B8A")
        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 1
        base.getRed(&r, green: &g, blue: &b, alpha: &a)
        return UIColor(
            red: r * 0.35 * (1 - fade) + 0.01,
            green: g * 0.35 * (1 - fade) + 0.02,
            blue: b * 0.45 * (1 - fade) + 0.05,
            alpha: 1
        )
    }

    private func hexColor(_ hex: String) -> UIColor {
        let cleaned = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var val: UInt64 = 0
        Scanner(string: cleaned).scanHexInt64(&val)
        return UIColor(
            red: CGFloat((val >> 16) & 0xFF) / 255.0,
            green: CGFloat((val >> 8) & 0xFF) / 255.0,
            blue: CGFloat(val & 0xFF) / 255.0,
            alpha: 1
        )
    }
}
