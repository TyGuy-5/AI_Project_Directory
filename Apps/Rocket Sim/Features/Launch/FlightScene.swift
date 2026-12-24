import SpriteKit
import UIKit
import RocketCore

/// Dual-mode SFS-style SpriteKit renderer for OrbitalSimulator:
/// - Physics View: precision local curved horizon polygon (no mega-ellipse bugs!),
///   rich launch pad complex with lattice tower & swing arms, SFS-shaded rocket parts,
///   Mach-diamond plume, reentry plasma, burn marks, and user-controllable pinch/button zoom.
/// - Map View: Keplerian conic orbit, AP/PE, SOI ring, Apogee Station, satellites,
///   Hohmann transfer window marker, and user zoom + pan.
final class FlightScene: SKScene {
    // Sky & background
    private let skySprite = SKSpriteNode()
    private let starsNode = SKNode()

    // Physics view nodes
    private let physicsRoot = SKNode()
    private let cloudsNode = SKNode()
    private let mountainsNode = SKShapeNode()
    private let atmoBandNode = SKShapeNode()
    private let groundPolygonNode = SKShapeNode()
    private let groundRimNode = SKShapeNode()
    private let padComplexNode = SKNode()
    private let swingArmsNode = SKNode()
    private let ghostTrailNode = SKShapeNode()
    private let trailNode = SKShapeNode()
    private let nearbyVesselNode = SKNode()
    private let rocketNode = SKNode()
    private let rocketBodyNode = SKNode()
    private let burnOverlayNode = SKShapeNode()
    private let flameNode = SKNode()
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
    private var lastBodyId: CelestialBodyID = .earth
    private var trailPoints: [CGPoint] = []
    private var smokeCounter = 0
    private var rcsCounter = 0
    private var rocketHeightPx: CGFloat = 120
    private let pixelsPerMeter: CGFloat = 12.0

    var isMapMode: Bool = false { didSet { updateModeVisibility() } }
    var userZoom: CGFloat = 1.0          // Physics view: >1 zooms IN, <1 zooms OUT
    var mapZoom: CGFloat = 1.0           // Map view: >1 zooms IN, <1 zooms OUT
    var mapPanOffset: CGPoint = .zero    // Map view drag pan in points

    // Cached cylinder textures keyed by skin
    private var skinTextures: [PartSkin: SKTexture] = [:]

    override func didMove(to view: SKView) {
        physicsWorld.gravity = .zero
        physicsWorld.speed = 0
        if physicsRoot.parent == nil {
            setupSceneGraph()
        }
        updateModeVisibility()
    }

    override func didChangeSize(_ oldSize: CGSize) {
        super.didChangeSize(oldSize)
        skySprite.size = CGSize(width: max(800, size.width * 1.4), height: max(800, size.height * 1.4))
    }

    func setMapView(_ enabled: Bool, zoom: CGFloat = 1.0) {
        isMapMode = enabled
        mapZoom = max(0.15, min(16.0, zoom))
        updateModeVisibility()
    }

    private func updateModeVisibility() {
        physicsRoot.isHidden = isMapMode
        mapRoot.isHidden = !isMapMode
        if isMapMode {
            skySprite.isHidden = true
            backgroundColor = UIColor(red: 0.015, green: 0.025, blue: 0.055, alpha: 1)
            physicsCamera.position = .zero
            physicsCamera.setScale(1.0)
            starsNode.alpha = 0.85
            starsNode.setScale(1.0)
        } else {
            skySprite.isHidden = false
        }
    }

    private func setupSceneGraph() {
        camera = physicsCamera
        addChild(physicsCamera)

        skySprite.size = CGSize(width: 2400, height: 2400)
        skySprite.zPosition = -30
        physicsCamera.addChild(skySprite)

        setupStarfield()
        physicsCamera.addChild(starsNode)

        addChild(physicsRoot)
        addChild(mapRoot)

        // Atmosphere soft horizon glow, distant mountains, clouds, curved ground polygon
        atmoBandNode.strokeColor = .clear
        atmoBandNode.zPosition = -6
        physicsRoot.addChild(atmoBandNode)

        mountainsNode.strokeColor = .clear
        mountainsNode.zPosition = -5
        physicsRoot.addChild(mountainsNode)

        cloudsNode.zPosition = -4
        setupClouds()
        physicsRoot.addChild(cloudsNode)

        groundPolygonNode.strokeColor = .clear
        groundPolygonNode.zPosition = -2
        physicsRoot.addChild(groundPolygonNode)

        groundRimNode.fillColor = .clear
        groundRimNode.lineWidth = 2.5
        groundRimNode.zPosition = -1
        physicsRoot.addChild(groundRimNode)

        buildLaunchPadComplex(towerHeight: 220)
        physicsRoot.addChild(padComplexNode)

        ghostTrailNode.strokeColor = UIColor.white.withAlphaComponent(0.28)
        ghostTrailNode.lineWidth = 2.0
        ghostTrailNode.zPosition = 2
        physicsRoot.addChild(ghostTrailNode)

        trailNode.strokeColor = UIColor.cyan.withAlphaComponent(0.85)
        trailNode.lineWidth = 2.6
        trailNode.zPosition = 3
        physicsRoot.addChild(trailNode)

        buildNearbyStationNode()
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

    private func setupClouds() {
        cloudsNode.removeAllChildren()
        let cloudConfigs: [(CGFloat, CGFloat, CGFloat, CGFloat)] = [
            (-520, 420, 170, 32), (-220, 560, 120, 24), (260, 490, 190, 36),
            (620, 380, 150, 28), (-380, 920, 210, 40), (340, 1080, 180, 34),
            (-120, 1480, 240, 36), (480, 1650, 200, 30)
        ]
        for (x, y, w, h) in cloudConfigs {
            let puff = SKShapeNode(rectOf: CGSize(width: w, height: h), cornerRadius: h * 0.5)
            puff.fillColor = UIColor.white.withAlphaComponent(0.22)
            puff.strokeColor = .clear
            puff.position = CGPoint(x: x, y: y)
            cloudsNode.addChild(puff)
        }
    }

    private func buildLaunchPadComplex(towerHeight: CGFloat) {
        padComplexNode.removeAllChildren()
        swingArmsNode.removeAllChildren()
        padComplexNode.zPosition = 5

        // Wide reinforced concrete foundation apron (flush at y = 0)
        let deck = SKShapeNode(rect: CGRect(x: -145, y: -18, width: 290, height: 18), cornerRadius: 2)
        deck.fillColor = UIColor(red: 0.34, green: 0.37, blue: 0.40, alpha: 1)
        deck.strokeColor = UIColor(white: 0.16, alpha: 1)
        deck.lineWidth = 1.5
        padComplexNode.addChild(deck)

        // Elevated launch mount pedestal & flame trench
        let leftPillar = SKShapeNode(rect: CGRect(x: -54, y: 0, width: 28, height: 14))
        leftPillar.fillColor = UIColor(white: 0.28, alpha: 1)
        leftPillar.strokeColor = UIColor(white: 0.14, alpha: 1)
        padComplexNode.addChild(leftPillar)

        let rightPillar = SKShapeNode(rect: CGRect(x: 26, y: 0, width: 28, height: 14))
        rightPillar.fillColor = UIColor(white: 0.28, alpha: 1)
        rightPillar.strokeColor = UIColor(white: 0.14, alpha: 1)
        padComplexNode.addChild(rightPillar)

        // Flame deflector cone underneath engine nozzle
        let trench = SKShapeNode(rect: CGRect(x: -26, y: -12, width: 52, height: 14))
        trench.fillColor = UIColor(white: 0.11, alpha: 1)
        trench.strokeColor = .clear
        padComplexNode.addChild(trench)

        // Launch deck hazard stripe curbing (yellow & black)
        for i in 0..<12 {
            let stripe = SKShapeNode(rect: CGRect(x: -120 + CGFloat(i) * 20, y: -4, width: 10, height: 4))
            stripe.fillColor = (i % 2 == 0) ? UIColor(red: 0.96, green: 0.78, blue: 0.12, alpha: 1) : UIColor(white: 0.12, alpha: 1)
            stripe.strokeColor = .clear
            padComplexNode.addChild(stripe)
        }

        // Multi-story red/white lattice Launch Umbilical Tower
        let towerX: CGFloat = -78
        let towerW: CGFloat = 24
        let levels = max(4, Int(towerHeight / 34))
        let levelH = towerHeight / CGFloat(levels)

        let leftCol = SKShapeNode(rect: CGRect(x: towerX, y: 0, width: 4, height: towerHeight))
        leftCol.fillColor = UIColor(red: 0.78, green: 0.20, blue: 0.16, alpha: 1)
        leftCol.strokeColor = .clear
        padComplexNode.addChild(leftCol)

        let rightCol = SKShapeNode(rect: CGRect(x: towerX + towerW - 4, y: 0, width: 4, height: towerHeight))
        rightCol.fillColor = UIColor(red: 0.78, green: 0.20, blue: 0.16, alpha: 1)
        rightCol.strokeColor = .clear
        padComplexNode.addChild(rightCol)

        let bracePath = CGMutablePath()
        for lvl in 0..<levels {
            let y0 = CGFloat(lvl) * levelH
            let y1 = y0 + levelH
            bracePath.move(to: CGPoint(x: towerX + 2, y: y0))
            bracePath.addLine(to: CGPoint(x: towerX + towerW - 2, y: y0))
            bracePath.move(to: CGPoint(x: towerX + 2, y: y0))
            bracePath.addLine(to: CGPoint(x: towerX + towerW - 2, y: y1))
            bracePath.move(to: CGPoint(x: towerX + towerW - 2, y: y0))
            bracePath.addLine(to: CGPoint(x: towerX + 2, y: y1))
        }
        let braces = SKShapeNode(path: bracePath)
        braces.strokeColor = UIColor(white: 0.85, alpha: 0.82)
        braces.lineWidth = 1.6
        padComplexNode.addChild(braces)

        // Top red aviation warning beacon & mast
        let lightningMast = SKShapeNode(rect: CGRect(x: towerX + towerW * 0.5 - 1.2, y: towerHeight, width: 2.4, height: 22))
        lightningMast.fillColor = UIColor(white: 0.8, alpha: 1)
        lightningMast.strokeColor = .clear
        padComplexNode.addChild(lightningMast)

        let beacon = SKShapeNode(circleOfRadius: 3.5)
        beacon.fillColor = .systemRed
        beacon.strokeColor = .clear
        beacon.position = CGPoint(x: towerX + towerW * 0.5, y: towerHeight + 23)
        padComplexNode.addChild(beacon)

        // Retractable umbilical swing arms
        for frac: CGFloat in [0.32, 0.58, 0.82] {
            let arm = SKShapeNode(rect: CGRect(x: 0, y: -2.5, width: 42, height: 5), cornerRadius: 1)
            arm.fillColor = UIColor(white: 0.72, alpha: 1)
            arm.strokeColor = UIColor(white: 0.25, alpha: 1)
            arm.position = CGPoint(x: towerX + towerW, y: towerHeight * frac)
            swingArmsNode.addChild(arm)
        }
        padComplexNode.addChild(swingArmsNode)

        // Twin floodlight masts
        for mx: CGFloat in [-128, 128] {
            let pole = SKShapeNode(rect: CGRect(x: mx - 1.5, y: 0, width: 3, height: 48))
            pole.fillColor = UIColor(white: 0.52, alpha: 1)
            pole.strokeColor = .clear
            padComplexNode.addChild(pole)
            let head = SKShapeNode(rect: CGRect(x: mx - 6, y: 46, width: 12, height: 5), cornerRadius: 1)
            head.fillColor = UIColor(red: 1.0, green: 0.96, blue: 0.76, alpha: 1)
            head.strokeColor = .clear
            padComplexNode.addChild(head)
        }
    }

    private func buildNearbyStationNode() {
        nearbyVesselNode.removeAllChildren()
        let core = SKSpriteNode(texture: cylinderTexture(for: .standard), size: CGSize(width: 24, height: 58))
        nearbyVesselNode.addChild(core)
        for side: CGFloat in [-1, 1] {
            let boom = SKShapeNode(rectOf: CGSize(width: 14, height: 3))
            boom.fillColor = UIColor(white: 0.7, alpha: 1)
            boom.position = CGPoint(x: side * 19, y: 0)
            nearbyVesselNode.addChild(boom)
            let panel = SKShapeNode(rectOf: CGSize(width: 52, height: 18))
            panel.fillColor = UIColor(red: 0.08, green: 0.34, blue: 0.80, alpha: 1)
            panel.strokeColor = UIColor.white.withAlphaComponent(0.65)
            panel.lineWidth = 1.0
            panel.position = CGPoint(x: side * 50, y: 0)
            nearbyVesselNode.addChild(panel)
        }
        let dockTop = SKShapeNode(rectOf: CGSize(width: 18, height: 6))
        dockTop.fillColor = .systemYellow
        dockTop.position = CGPoint(x: 0, y: 32)
        nearbyVesselNode.addChild(dockTop)
        let dockBot = SKShapeNode(rectOf: CGSize(width: 18, height: 6))
        dockBot.fillColor = .systemYellow
        dockBot.position = CGPoint(x: 0, y: -32)
        nearbyVesselNode.addChild(dockBot)
        let lbl = SKLabelNode(fontNamed: "Menlo-Bold")
        lbl.text = "STATION"
        lbl.fontSize = 11
        lbl.fontColor = .systemYellow
        lbl.position = CGPoint(x: 0, y: 42)
        nearbyVesselNode.addChild(lbl)
        nearbyVesselNode.isHidden = true
        nearbyVesselNode.zPosition = 8
    }

    private func setupMapGraph() {
        mapSOIRing.fillColor = .clear
        mapSOIRing.strokeColor = UIColor.white.withAlphaComponent(0.18)
        mapSOIRing.lineWidth = 1.2
        mapRoot.addChild(mapSOIRing)

        mapAtmoRing.strokeColor = UIColor.cyan.withAlphaComponent(0.32)
        mapAtmoRing.lineWidth = 1.4
        mapRoot.addChild(mapAtmoRing)

        mapPlanetNode.strokeColor = UIColor.white.withAlphaComponent(0.45)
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
        starsNode.zPosition = -25
        var seed: UInt64 = 0x5EED_CAFE
        func rand() -> CGFloat {
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            return CGFloat((seed >> 33) & 0xFFFF) / CGFloat(0xFFFF)
        }
        for _ in 0..<140 {
            let dot = SKShapeNode(circleOfRadius: rand() * 1.4 + 0.5)
            dot.fillColor = UIColor.white.withAlphaComponent(rand() * 0.65 + 0.35)
            dot.strokeColor = .clear
            dot.position = CGPoint(x: (rand() - 0.5) * 1400, y: (rand() - 0.5) * 1800)
            starsNode.addChild(dot)
        }
    }

    func configure(design: RocketDesign, body: CelestialBodySpec, catalog: PartCatalog, ghostRecord: FlightRecord?) {
        self.catalog = catalog
        self.lastBodyId = body.id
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
                let pt = CGPoint(x: CGFloat(f.x) * pixelsPerMeter, y: CGFloat(f.y) * pixelsPerMeter + 14)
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

        buildLaunchPadComplex(towerHeight: max(180, rocketHeightPx * 0.96))
        swingArmsNode.zRotation = 0
        rocketNode.position = CGPoint(x: 0, y: 14)
        rocketNode.zRotation = 0
        flameNode.isHidden = true
        plasmaGlowNode.isHidden = true
        machConeNode.isHidden = true
        chuteNode.isHidden = true
        burnOverlayNode.alpha = 0
        skySprite.texture = makeSkyGradientTexture(for: body)
        skySprite.size = CGSize(width: max(1000, size.width * 1.4), height: max(1000, size.height * 1.4))
        updateCameraFraming(for: rocketNode.position, altitude: 0, hasLiftedOff: false, instant: true)
        drawLocalCurvedHorizon(centerX: 0, altitude: 0, body: body, difficulty: .normal)
    }

    func render(simulator: OrbitalSimulator) {
        if isMapMode {
            renderMapView(simulator: simulator)
            return
        }

        let spec = simulator.currentBody
        if spec.id != lastBodyId {
            lastBodyId = spec.id
            skySprite.texture = makeSkyGradientTexture(for: spec)
        }

        let active = simulator.activePartIndices
        if active != lastActiveParts
            || simulator.legsDeployed != lastLegsDeployed
            || simulator.solarDeployed != lastSolarDeployed
            || simulator.fairingsJettisoned != lastFairingJettisoned {
            if !lastActiveParts.isEmpty && active != lastActiveParts {
                spawnDebris(at: rocketNode.position, angle: rocketNode.zRotation)
            }
            if simulator.fairingsJettisoned && !lastFairingJettisoned {
                spawnFairingDebris(at: rocketNode.position, angle: rocketNode.zRotation)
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
        let rocketPos = CGPoint(x: CGFloat(xMeters) * pixelsPerMeter, y: max(14, CGFloat(alt) * pixelsPerMeter + 14))
        rocketNode.position = rocketPos
        rocketNode.zRotation = -CGFloat(simulator.angle)

        // Retract umbilical swing arms softly at liftoff
        let targetArmAngle: CGFloat = simulator.hasLiftedOff ? 0.55 : 0.0
        swingArmsNode.zRotation += (targetArmAngle - swingArmsNode.zRotation) * 0.15

        // Camera framing with dynamic pad fit + user pinch/button zoom!
        updateCameraFraming(for: rocketPos, altitude: alt, hasLiftedOff: simulator.hasLiftedOff, instant: false)

        // Local curved horizon polygon (NEVER uses a 2.5M pt ellipse!)
        drawLocalCurvedHorizon(centerX: physicsCamera.position.x, altitude: alt, body: spec, difficulty: simulator.difficulty)

        // Show clouds & mountains on bodies with atmospheres when near surface
        cloudsNode.isHidden = spec.baseAirDensity <= 0 || alt > 8_000
        mountainsNode.isHidden = alt > 15_000
        padComplexNode.isHidden = abs(xMeters) > 2500 || alt > 4000

        // Nearby orbital target (e.g., Apogee Orbital Station within 4 km)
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

        // Flame & gimbal feedback (multi-layer Mach-diamond plume!)
        let burning = simulator.isEngineBurning
        flameNode.isHidden = !burning
        if burning {
            let throttleScale = CGFloat(max(0.28, simulator.isSolidBoosterLit ? 1.0 : simulator.controls.throttle))
            let flicker = UIAccessibility.isReduceMotionEnabled ? 1.0 : CGFloat.random(in: 0.86...1.20)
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

        // RCS puffs
        if !UIAccessibility.isReduceMotionEnabled && simulator.controls.rcsOn && simulator.hasRCS &&
            (simulator.rcsFiringDirection != 0 || abs(simulator.controls.rcsTranslateX) > 0.05 || abs(simulator.controls.rcsTranslateY) > 0.05) {
            rcsCounter += 1
            if rcsCounter % 2 == 0 {
                spawnRCSPuff(at: rocketPos, angle: rocketNode.zRotation, dir: simulator.rcsFiringDirection != 0 ? simulator.rcsFiringDirection : 1)
            }
        }

        // Mach cone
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

        // Flight trail
        if simulator.hasLiftedOff && alt < 150_000 {
            if let last = trailPoints.last {
                if hypot(rocketPos.x - last.x, rocketPos.y - last.y) > 12 {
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

        // Sky fade into star-filled space
        let skyFade = spec.baseAirDensity > 0 ? min(1.0, alt / max(1000, spec.baseAtmosphereHeight * 0.85)) : 1.0
        skySprite.alpha = CGFloat(max(0, 1.0 - skyFade))
        skySprite.setScale(physicsCamera.xScale)
        starsNode.alpha = starOpacity(for: spec, altitude: alt)
        starsNode.setScale(physicsCamera.xScale)
        backgroundColor = UIColor(red: 0.015, green: 0.025, blue: 0.055, alpha: 1)
    }

    private func updateCameraFraming(for rocketPos: CGPoint, altitude: Double, hasLiftedOff: Bool, instant: Bool) {
        let viewH = max(480.0, size.height)
        // Frame the entire rocket + pad nicely between top HUD and bottom launch controls!
        let desiredVisibleH = max(320.0, rocketHeightPx * 2.15)
        let padFitScale = desiredVisibleH / viewH
        let flightBaseScale = max(0.55, padFitScale * (hasLiftedOff ? min(1.35, 1.0 + CGFloat(altitude) / 22_000.0) : 1.0))
        let targetScale = max(0.28, min(5.0, flightBaseScale / max(0.25, min(4.5, userZoom))))

        let camOffsetY: CGFloat = hasLiftedOff ? (rocketHeightPx * 0.45) : (rocketHeightPx * 0.42 - 18)
        let targetPos = CGPoint(x: rocketPos.x, y: rocketPos.y + camOffsetY)

        if instant {
            physicsCamera.setScale(targetScale)
            physicsCamera.position = targetPos
        } else {
            physicsCamera.setScale(physicsCamera.xScale + (targetScale - physicsCamera.xScale) * 0.14)
            physicsCamera.position = CGPoint(
                x: physicsCamera.position.x + (targetPos.x - physicsCamera.position.x) * 0.28,
                y: physicsCamera.position.y + (targetPos.y - physicsCamera.position.y) * 0.28
            )
        }
    }

    /// Safe local curved planet horizon polygon — mathematically accurate without huge SpriteKit rects!
    private func drawLocalCurvedHorizon(centerX: CGFloat, altitude: Double, body: CelestialBodySpec, difficulty: DifficultyMode) {
        let camScale = max(0.3, physicsCamera.xScale)
        let halfW = max(900, size.width * 0.85 * camScale)
        let leftX = centerX - halfW
        let rightX = centerX + halfW
        let steps = 48
        let rPx = max(80_000.0, CGFloat(body.radius(for: difficulty)) * pixelsPerMeter)
        let depth: CGFloat = max(900, size.height * 2.2 * camScale)

        let groundPath = CGMutablePath()
        let rimPath = CGMutablePath()
        let mountainPath = CGMutablePath()
        let atmoPath = CGMutablePath()

        for i in 0...steps {
            let frac = CGFloat(i) / CGFloat(steps)
            let x = leftX + (rightX - leftX) * frac
            let drop = (x * x) / (2.0 * rPx) // Exact parabolic sagitta approximation of a sphere
            let y = -drop
            if i == 0 {
                groundPath.move(to: CGPoint(x: x, y: y - depth))
                groundPath.addLine(to: CGPoint(x: x, y: y))
                rimPath.move(to: CGPoint(x: x, y: y))
                mountainPath.move(to: CGPoint(x: x, y: y - 40))
                atmoPath.move(to: CGPoint(x: x, y: y))
            } else {
                groundPath.addLine(to: CGPoint(x: x, y: y))
                rimPath.addLine(to: CGPoint(x: x, y: y))
            }

            // Gentle distant mountain silhouette keeping launchpad flat!
            let padDist = abs(x)
            let hillFade = min(1.0, max(0.0, (padDist - 220) / 300))
            let hillH = hillFade * (52 + 34 * sin(x * 0.008) + 22 * cos(x * 0.019))
            mountainPath.addLine(to: CGPoint(x: x, y: y + hillH))
            atmoPath.addLine(to: CGPoint(x: x, y: y + 160 * camScale))
        }
        groundPath.addLine(to: CGPoint(x: rightX, y: -depth))
        groundPath.closeSubpath()

        mountainPath.addLine(to: CGPoint(x: rightX, y: -40))
        mountainPath.closeSubpath()

        for i in stride(from: steps, through: 0, by: -1) {
            let frac = CGFloat(i) / CGFloat(steps)
            let x = leftX + (rightX - leftX) * frac
            let drop = (x * x) / (2.0 * rPx)
            atmoPath.addLine(to: CGPoint(x: x, y: -drop))
        }
        atmoPath.closeSubpath()

        let baseColor = hexColor(body.colorHex)
        groundPolygonNode.path = groundPath
        groundPolygonNode.fillColor = baseColor

        var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 1
        baseColor.getRed(&r, green: &g, blue: &b, alpha: &a)
        mountainsNode.path = mountainPath
        mountainsNode.fillColor = UIColor(red: r * 0.65 + 0.12, green: g * 0.65 + 0.14, blue: b * 0.72 + 0.18, alpha: 0.55)

        groundRimNode.path = rimPath
        groundRimNode.strokeColor = UIColor(red: min(1, r + 0.25), green: min(1, g + 0.25), blue: min(1, b + 0.22), alpha: 0.9)

        if let atmoHex = body.atmosphereHex, body.baseAirDensity > 0 {
            atmoBandNode.isHidden = false
            atmoBandNode.path = atmoPath
            atmoBandNode.fillColor = hexColor(atmoHex).withAlphaComponent(0.18 * max(0, 1.0 - CGFloat(altitude / 25_000.0)))
        } else {
            atmoBandNode.isHidden = true
        }
    }

    private func renderMapView(simulator: OrbitalSimulator) {
        let minDim = max(240.0, min(size.width, size.height))
        let spec = simulator.currentBody
        let rPlanet = spec.radius(for: simulator.difficulty)
        let maxAp = simulator.currentOrbit.isEscape ? rPlanet * 2.5 : max(rPlanet * 1.3, rPlanet + min(rPlanet * 4.0, simulator.currentOrbit.apoapsisAltitude))
        let baseScale = (minDim * 0.36) / CGFloat(max(rPlanet * 1.25, maxAp))
        let scale = baseScale * mapZoom
        physicsCamera.position = CGPoint(x: -mapPanOffset.x, y: mapPanOffset.y)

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
        mapSOIRing.isHidden = soiR > minDim * 6
        if !mapSOIRing.isHidden {
            mapSOIRing.path = CGPath(ellipseIn: CGRect(x: -soiR, y: -soiR, width: soiR * 2, height: soiR * 2), transform: nil)
        }

        mapPadDot.position = CGPoint(x: 0, y: drawR)

        // Satellites (e.g., Moon around Earth)
        mapSatellitesNode.removeAllChildren()
        for sat in simulator.solarSystem.satellites(of: simulator.bodyId) {
            let satR = CGFloat(sat.orbitRadius * simulator.difficulty.radiusScale) * scale
            if satR < minDim * 8 {
                let ring = SKShapeNode(circleOfRadius: satR)
                ring.fillColor = .clear
                ring.strokeColor = UIColor.white.withAlphaComponent(0.15)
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

        let rocketPos = CGPoint(x: CGFloat(simulator.px) * scale, y: CGFloat(simulator.py) * scale)
        mapRocketDot.position = rocketPos
        mapRocketDot.zRotation = -CGFloat(simulator.angle)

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

    // MARK: - SFS Shaded Rocket Builder in SpriteKit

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
        rocketHeightPx = max(48, totalH)
        var cursorY = rocketHeightPx

        // Auto-width tapered adapters between adjacent centerline parts of different widths
        let centerItems = items.filter { $0.0.gridX == 0 }
        var seamCursor = rocketHeightPx
        for i in 0..<max(0, centerItems.count - 1) {
            let upperDef = centerItems[i].1
            let lowerDef = centerItems[i + 1].1
            let hTop = max(8, CGFloat(upperDef.height) * pixelsPerMeter)
            seamCursor -= hTop
            let wTop = max(8, CGFloat(upperDef.diameter) * pixelsPerMeter)
            let wBot = max(8, CGFloat(lowerDef.diameter) * pixelsPerMeter)
            if abs(wTop - wBot) > 4, upperDef.category != .engine, lowerDef.category != .engine {
                let ah = max(5, min(14, abs(wTop - wBot) * 0.38))
                let p = CGMutablePath()
                p.move(to: CGPoint(x: -wTop * 0.5, y: seamCursor + ah * 0.5))
                p.addLine(to: CGPoint(x: wTop * 0.5, y: seamCursor + ah * 0.5))
                p.addLine(to: CGPoint(x: wBot * 0.5, y: seamCursor - ah * 0.5))
                p.addLine(to: CGPoint(x: -wBot * 0.5, y: seamCursor - ah * 0.5))
                p.closeSubpath()
                let skirt = SKShapeNode(path: p)
                skirt.fillColor = UIColor(white: 0.62, alpha: 1)
                skirt.strokeColor = UIColor(white: 0.16, alpha: 1)
                skirt.lineWidth = 0.9
                rocketBodyNode.addChild(skirt)
            }
        }

        for (placed, def) in items {
            let h = max(8, CGFloat(def.height) * pixelsPerMeter)
            let w = max(8, CGFloat(def.diameter) * pixelsPerMeter)
            let isSide = placed.gridX != 0
            let gridXpx = CGFloat(placed.gridX) * (pixelsPerMeter * 0.5)
            let bottomY = isSide ? max(0, rocketHeightPx - CGFloat(placed.gridY) * (pixelsPerMeter * 0.5) - h) : (cursorY - h)
            if !isSide { cursorY -= h }

            let grp = SKNode()
            grp.position = CGPoint(x: gridXpx + CGFloat(placed.offsetX) * pixelsPerMeter, y: 0)
            let midY = bottomY + h * 0.5

            switch def.category {
            case .nose:
                let p = CGMutablePath()
                p.move(to: CGPoint(x: 0, y: bottomY + h))
                p.addQuadCurve(to: CGPoint(x: w / 2, y: bottomY), control: CGPoint(x: w / 2, y: bottomY + h * 0.55))
                p.addLine(to: CGPoint(x: -w / 2, y: bottomY))
                p.addQuadCurve(to: CGPoint(x: 0, y: bottomY + h), control: CGPoint(x: -w / 2, y: bottomY + h * 0.55))
                p.closeSubpath()
                let s = SKShapeNode(path: p)
                s.fillColor = skinBaseUIColor(placed.skin)
                s.strokeColor = UIColor(white: 0.14, alpha: 1)
                s.lineWidth = 1.1
                grp.addChild(s)

            case .tank:
                let tex = cylinderTexture(for: placed.skin)
                let body = SKSpriteNode(texture: tex, size: CGSize(width: w, height: h))
                body.position = CGPoint(x: 0, y: midY)
                grp.addChild(body)
                let rim = SKShapeNode(rectOf: CGSize(width: w, height: h))
                rim.fillColor = .clear
                rim.strokeColor = UIColor(white: 0.12, alpha: 0.85)
                rim.lineWidth = 1.0
                rim.position = CGPoint(x: 0, y: midY)
                grp.addChild(rim)

                if placed.skin != .striped {
                    for bandY in [bottomY + 2, bottomY + h - 2] {
                        let band = SKShapeNode(rectOf: CGSize(width: w, height: 3.5))
                        band.fillColor = UIColor(white: 0.22, alpha: 0.85)
                        band.strokeColor = .clear
                        band.position = CGPoint(x: 0, y: bandY)
                        grp.addChild(band)
                    }
                }

            case .decoupler:
                let body = SKSpriteNode(texture: cylinderTexture(for: .metallic), size: CGSize(width: w * 1.04, height: h))
                body.position = CGPoint(x: 0, y: midY)
                grp.addChild(body)
                let count = 6
                let segW = (w * 1.04) / CGFloat(count)
                for i in 0..<count {
                    let sq = SKShapeNode(rectOf: CGSize(width: segW, height: h * 0.45))
                    sq.fillColor = (i % 2 == 0) ? UIColor(white: 0.12, alpha: 1) : UIColor(red: 0.98, green: 0.78, blue: 0.18, alpha: 1)
                    sq.strokeColor = .clear
                    sq.position = CGPoint(x: -w * 0.52 + segW * (CGFloat(i) + 0.5), y: midY)
                    grp.addChild(sq)
                }

            case .staging:
                let body = SKSpriteNode(texture: cylinderTexture(for: .metallic), size: CGSize(width: w, height: h))
                body.position = CGPoint(x: 0, y: midY)
                grp.addChild(body)
                for side: CGFloat in [-1, 1] {
                    let lug = SKShapeNode(rectOf: CGSize(width: w * 0.14, height: h * 0.85))
                    lug.fillColor = .systemYellow
                    lug.strokeColor = .clear
                    lug.position = CGPoint(x: side * w * 0.42, y: midY)
                    grp.addChild(lug)
                }

            case .chute:
                let p = CGMutablePath()
                p.move(to: CGPoint(x: 0, y: bottomY + h))
                p.addQuadCurve(to: CGPoint(x: w / 2, y: bottomY), control: CGPoint(x: w / 2, y: bottomY + h * 0.65))
                p.addLine(to: CGPoint(x: -w / 2, y: bottomY))
                p.addQuadCurve(to: CGPoint(x: 0, y: bottomY + h), control: CGPoint(x: -w / 2, y: bottomY + h * 0.65))
                p.closeSubpath()
                let s = SKShapeNode(path: p)
                s.fillColor = UIColor(red: 0.94, green: 0.46, blue: 0.10, alpha: 1)
                s.strokeColor = UIColor(white: 0.16, alpha: 1)
                grp.addChild(s)
                let stripe = SKShapeNode(rectOf: CGSize(width: w * 0.86, height: h * 0.22))
                stripe.fillColor = .white
                stripe.strokeColor = .clear
                stripe.position = CGPoint(x: 0, y: bottomY + h * 0.34)
                grp.addChild(stripe)

            case .command:
                if def.id == "pod_capsule" || def.id == "capsule_mk1" {
                    let p = CGMutablePath()
                    p.move(to: CGPoint(x: -w * 0.24, y: bottomY + h))
                    p.addLine(to: CGPoint(x: w * 0.24, y: bottomY + h))
                    p.addLine(to: CGPoint(x: w * 0.52, y: bottomY))
                    p.addLine(to: CGPoint(x: -w * 0.52, y: bottomY))
                    p.closeSubpath()
                    let pod = SKShapeNode(path: p)
                    pod.fillColor = UIColor(white: 0.20, alpha: 1)
                    pod.strokeColor = UIColor(white: 0.08, alpha: 1)
                    pod.lineWidth = 1.2
                    grp.addChild(pod)

                    let win = SKShapeNode(circleOfRadius: w * 0.14)
                    win.fillColor = UIColor(red: 0.32, green: 0.78, blue: 0.98, alpha: 1)
                    win.strokeColor = UIColor(white: 0.82, alpha: 1)
                    win.lineWidth = 1.0
                    win.position = CGPoint(x: 0, y: bottomY + h * 0.52)
                    grp.addChild(win)

                    let base = SKShapeNode(rectOf: CGSize(width: w * 1.06, height: max(4, h * 0.16)), cornerRadius: 2)
                    base.fillColor = UIColor(red: 0.68, green: 0.32, blue: 0.14, alpha: 1)
                    base.strokeColor = .clear
                    base.position = CGPoint(x: 0, y: bottomY + h * 0.08)
                    grp.addChild(base)
                } else if def.isRCS {
                    let box = SKSpriteNode(texture: cylinderTexture(for: .standard), size: CGSize(width: w, height: h))
                    box.position = CGPoint(x: 0, y: midY)
                    grp.addChild(box)
                    for side: CGFloat in [-1, 1] {
                        let cone = SKShapeNode(rectOf: CGSize(width: 4.5, height: h * 0.45))
                        cone.fillColor = UIColor(white: 0.25, alpha: 1)
                        cone.strokeColor = .clear
                        cone.position = CGPoint(x: side * w * 0.52, y: midY)
                        grp.addChild(cone)
                    }
                } else if def.id == "probe_core" {
                    let foil = SKShapeNode(rectOf: CGSize(width: w, height: h))
                    foil.fillColor = UIColor(red: 0.88, green: 0.72, blue: 0.20, alpha: 1)
                    foil.strokeColor = UIColor(white: 0.2, alpha: 1)
                    foil.position = CGPoint(x: 0, y: midY)
                    grp.addChild(foil)
                } else {
                    let body = SKSpriteNode(texture: cylinderTexture(for: .metallic), size: CGSize(width: w, height: h))
                    body.position = CGPoint(x: 0, y: midY)
                    grp.addChild(body)
                }

            case .landing:
                if def.isRoverWheel {
                    let tire = SKShapeNode(circleOfRadius: min(w, h) * 0.45)
                    tire.fillColor = UIColor(white: 0.15, alpha: 1)
                    tire.strokeColor = UIColor(white: 0.55, alpha: 1)
                    tire.lineWidth = 2.0
                    tire.position = CGPoint(x: 0, y: midY)
                    grp.addChild(tire)
                } else {
                    let housing = SKShapeNode(rectOf: CGSize(width: max(6, w * 0.45), height: h * 0.9), cornerRadius: 2)
                    housing.fillColor = UIColor(white: 0.18, alpha: 1)
                    housing.strokeColor = UIColor(white: 0.4, alpha: 1)
                    housing.position = CGPoint(x: 0, y: midY)
                    grp.addChild(housing)
                    if legsDeployed {
                        let leg = CGMutablePath()
                        leg.move(to: CGPoint(x: 0, y: bottomY + h * 0.75))
                        leg.addLine(to: CGPoint(x: placed.gridX < 0 ? -w * 1.45 : w * 1.45, y: bottomY - h * 0.85))
                        let lNode = SKShapeNode(path: leg)
                        lNode.strokeColor = UIColor(white: 0.25, alpha: 1)
                        lNode.lineWidth = 4.0
                        lNode.lineCap = .round
                        grp.addChild(lNode)
                    }
                }

            case .utility:
                if def.isHeatShield {
                    let shield = SKShapeNode(rectOf: CGSize(width: w * 1.08, height: max(5, h)), cornerRadius: 3)
                    shield.fillColor = UIColor(red: 0.70, green: 0.30, blue: 0.12, alpha: 1)
                    shield.strokeColor = UIColor(white: 0.16, alpha: 1)
                    shield.position = CGPoint(x: 0, y: midY)
                    grp.addChild(shield)
                } else if def.isFairing {
                    let p = CGMutablePath()
                    p.move(to: CGPoint(x: 0, y: bottomY + h))
                    p.addQuadCurve(to: CGPoint(x: w * 0.52, y: bottomY), control: CGPoint(x: w * 0.52, y: bottomY + h * 0.6))
                    p.addLine(to: CGPoint(x: -w * 0.52, y: bottomY))
                    p.addQuadCurve(to: CGPoint(x: 0, y: bottomY + h), control: CGPoint(x: -w * 0.52, y: bottomY + h * 0.6))
                    p.closeSubpath()
                    let f = SKShapeNode(path: p)
                    f.fillColor = skinBaseUIColor(placed.skin)
                    f.strokeColor = UIColor(white: 0.18, alpha: 1)
                    grp.addChild(f)
                } else {
                    let box = SKSpriteNode(texture: cylinderTexture(for: .metallic), size: CGSize(width: w, height: h))
                    box.position = CGPoint(x: 0, y: midY)
                    grp.addChild(box)
                    if solarDeployed {
                        for side: CGFloat in [-1, 1] {
                            let wing = SKShapeNode(rectOf: CGSize(width: w * 1.9, height: h * 0.72))
                            wing.fillColor = UIColor(red: 0.08, green: 0.34, blue: 0.80, alpha: 1)
                            wing.strokeColor = UIColor(white: 0.82, alpha: 1)
                            wing.lineWidth = 1.0
                            wing.position = CGPoint(x: side * (w * 0.5 + w * 0.98), y: midY)
                            grp.addChild(wing)
                        }
                    }
                }

            case .fin:
                let body = SKSpriteNode(texture: cylinderTexture(for: placed.skin), size: CGSize(width: w, height: h))
                body.position = CGPoint(x: 0, y: midY)
                grp.addChild(body)
                let spanPx = max(w * 0.55, CGFloat(def.finSpan) * pixelsPerMeter * 0.85)
                let p = CGMutablePath()
                p.move(to: CGPoint(x: -w / 2, y: bottomY + h))
                p.addLine(to: CGPoint(x: -w / 2 - spanPx, y: bottomY + h * 0.25))
                p.addLine(to: CGPoint(x: -w / 2 - spanPx, y: bottomY))
                p.addLine(to: CGPoint(x: -w / 2, y: bottomY))
                p.closeSubpath()
                p.move(to: CGPoint(x: w / 2, y: bottomY + h))
                p.addLine(to: CGPoint(x: w / 2 + spanPx, y: bottomY + h * 0.25))
                p.addLine(to: CGPoint(x: w / 2 + spanPx, y: bottomY))
                p.addLine(to: CGPoint(x: w / 2, y: bottomY))
                p.closeSubpath()
                let fins = SKShapeNode(path: p)
                fins.fillColor = UIColor(white: 0.78, alpha: 1)
                fins.strokeColor = UIColor(white: 0.16, alpha: 1)
                fins.lineWidth = 1.0
                grp.addChild(fins)

            case .engine:
                if def.isSolidBooster {
                    let srb = SKSpriteNode(texture: cylinderTexture(for: .standard), size: CGSize(width: w, height: h * 0.82))
                    srb.position = CGPoint(x: 0, y: bottomY + h * 0.59)
                    grp.addChild(srb)
                    let orangeBand = SKShapeNode(rectOf: CGSize(width: w, height: h * 0.12))
                    orangeBand.fillColor = UIColor(red: 0.90, green: 0.36, blue: 0.12, alpha: 1)
                    orangeBand.strokeColor = .clear
                    orangeBand.position = CGPoint(x: 0, y: bottomY + h * 0.90)
                    grp.addChild(orangeBand)
                } else {
                    let pump = SKShapeNode(rectOf: CGSize(width: w * 0.85, height: h * 0.28), cornerRadius: 1.5)
                    pump.fillColor = UIColor(white: 0.24, alpha: 1)
                    pump.strokeColor = UIColor(white: 0.1, alpha: 1)
                    pump.position = CGPoint(x: 0, y: bottomY + h * 0.86)
                    grp.addChild(pump)
                }
                let bellH = def.isSolidBooster ? h * 0.18 : h * 0.72
                let bellW = def.id.contains("titan") ? w * 0.96 : w * 0.78
                let bp = CGMutablePath()
                bp.move(to: CGPoint(x: -bellW * 0.24, y: bottomY + bellH))
                bp.addLine(to: CGPoint(x: bellW * 0.24, y: bottomY + bellH))
                bp.addQuadCurve(to: CGPoint(x: bellW * 0.5, y: bottomY), control: CGPoint(x: bellW * 0.45, y: bottomY + bellH * 0.45))
                bp.addLine(to: CGPoint(x: -bellW * 0.5, y: bottomY))
                bp.addQuadCurve(to: CGPoint(x: -bellW * 0.24, y: bottomY + bellH), control: CGPoint(x: -bellW * 0.45, y: bottomY + bellH * 0.45))
                bp.closeSubpath()
                let bell = SKShapeNode(path: bp)
                bell.fillColor = def.id == "engine_ion" ? UIColor(red: 0.22, green: 0.78, blue: 0.98, alpha: 0.85) : UIColor(white: 0.44, alpha: 1)
                bell.strokeColor = UIColor(white: 0.12, alpha: 1)
                bell.lineWidth = 1.0
                grp.addChild(bell)
            }

            rocketBodyNode.addChild(grp)
        }

        burnOverlayNode.path = CGPath(roundedRect: CGRect(x: -20, y: 0, width: 40, height: rocketHeightPx), cornerWidth: 6, cornerHeight: 6, transform: nil)
        burnOverlayNode.fillColor = .black
        burnOverlayNode.strokeColor = .clear
        burnOverlayNode.alpha = 0

        chuteNode.position = CGPoint(x: 0, y: rocketHeightPx)
        flameNode.position = CGPoint(x: 0, y: 0)
    }

    private func buildChuteGraphic(isMain: Bool) {
        chuteNode.removeAllChildren()
        let r: CGFloat = isMain ? 48 : 26
        let h: CGFloat = isMain ? 72 : 46
        let lines = CGMutablePath()
        lines.move(to: .zero); lines.addLine(to: CGPoint(x: -r * 0.9, y: h))
        lines.move(to: .zero); lines.addLine(to: CGPoint(x: 0, y: h + r * 0.12))
        lines.move(to: .zero); lines.addLine(to: CGPoint(x: r * 0.9, y: h))
        let cords = SKShapeNode(path: lines)
        cords.strokeColor = .white.withAlphaComponent(0.75)
        cords.lineWidth = 1.2
        chuteNode.addChild(cords)
        let dome = CGMutablePath()
        dome.addArc(center: CGPoint(x: 0, y: h), radius: r, startAngle: 0, endAngle: .pi, clockwise: false)
        dome.closeSubpath()
        let canopy = SKShapeNode(path: dome)
        canopy.fillColor = isMain ? UIColor(red: 0.95, green: 0.45, blue: 0.10, alpha: 1) : .systemYellow
        canopy.strokeColor = .white
        canopy.lineWidth = 1.6
        chuteNode.addChild(canopy)
    }

    /// Multi-layer SFS exhaust plume with orange glow, yellow cone, and bright white shock diamonds!
    private func buildFlameGraphic() {
        flameNode.removeAllChildren()
        let outerPath = CGMutablePath()
        outerPath.move(to: CGPoint(x: -11, y: 0))
        outerPath.addQuadCurve(to: CGPoint(x: 0, y: -68), control: CGPoint(x: -13, y: -32))
        outerPath.addQuadCurve(to: CGPoint(x: 11, y: 0), control: CGPoint(x: 13, y: -32))
        outerPath.closeSubpath()
        let outer = SKShapeNode(path: outerPath)
        outer.fillColor = UIColor(red: 1.0, green: 0.42, blue: 0.08, alpha: 0.92)
        outer.strokeColor = .clear
        outer.glowWidth = 6
        flameNode.addChild(outer)

        let midPath = CGMutablePath()
        midPath.move(to: CGPoint(x: -7, y: 0))
        midPath.addLine(to: CGPoint(x: 0, y: -48))
        midPath.addLine(to: CGPoint(x: 7, y: 0))
        midPath.closeSubpath()
        let mid = SKShapeNode(path: midPath)
        mid.fillColor = UIColor(red: 1.0, green: 0.86, blue: 0.24, alpha: 1)
        mid.strokeColor = .clear
        flameNode.addChild(mid)

        let corePath = CGMutablePath()
        corePath.move(to: CGPoint(x: -4, y: 0))
        corePath.addLine(to: CGPoint(x: 0, y: -26))
        corePath.addLine(to: CGPoint(x: 4, y: 0))
        corePath.closeSubpath()
        let core = SKShapeNode(path: corePath)
        core.fillColor = .white
        core.strokeColor = .clear
        flameNode.addChild(core)
    }

    private func buildMachConeGraphic() {
        let p = CGMutablePath()
        p.move(to: CGPoint(x: -38, y: -26)); p.addLine(to: CGPoint(x: 0, y: 22)); p.addLine(to: CGPoint(x: 38, y: -26))
        p.closeSubpath()
        machConeNode.path = p
        machConeNode.fillColor = UIColor.white.withAlphaComponent(0.28)
        machConeNode.strokeColor = UIColor.cyan.withAlphaComponent(0.55)
        machConeNode.isHidden = true
    }

    private func buildPlasmaGraphic() {
        let p = CGMutablePath()
        p.addArc(center: .zero, radius: 38, startAngle: 0, endAngle: .pi, clockwise: false)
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
        puff.fillColor = UIColor(white: 0.92, alpha: 0.28)
        puff.strokeColor = .clear
        puff.position = CGPoint(x: position.x - sin(angle) * 10, y: position.y - cos(angle) * 10)
        puff.zPosition = 4
        physicsRoot.addChild(puff)
        puff.run(SKAction.sequence([SKAction.group([SKAction.scale(to: 3.0, duration: 0.9), SKAction.fadeOut(withDuration: 0.9), SKAction.moveBy(x: CGFloat.random(in: -14...14), y: -18, duration: 0.9)]), .removeFromParent()]))
    }

    private func spawnDebris(at position: CGPoint, angle: CGFloat) {
        guard position.y > 20 else { return }
        let d = SKShapeNode(rectOf: CGSize(width: 16, height: 34))
        d.fillColor = .lightGray; d.strokeColor = .orange
        d.position = position; d.zRotation = angle
        physicsRoot.addChild(d)
        d.run(SKAction.sequence([SKAction.group([SKAction.moveBy(x: CGFloat.random(in: -40...40), y: -140, duration: 1.5), SKAction.rotate(byAngle: 2.4, duration: 1.5), SKAction.fadeOut(withDuration: 1.5)]), .removeFromParent()]))
    }

    private func spawnFairingDebris(at position: CGPoint, angle: CGFloat) {
        guard position.y > 20 else { return }
        for side: CGFloat in [-1, 1] {
            let shell = SKShapeNode(rectOf: CGSize(width: 10, height: 28), cornerRadius: 4)
            shell.fillColor = .white
            shell.strokeColor = .cyan
            shell.lineWidth = 1.2
            shell.position = CGPoint(x: position.x + side * 8, y: position.y + 12)
            shell.zRotation = angle
            physicsRoot.addChild(shell)
            let dx = side * 65
            let dy: CGFloat = -90
            shell.run(SKAction.sequence([
                SKAction.group([
                    SKAction.moveBy(x: dx, y: dy, duration: 1.6),
                    SKAction.rotate(byAngle: -side * 3.1, duration: 1.6),
                    SKAction.fadeOut(withDuration: 1.6)
                ]),
                .removeFromParent()
            ]))
        }
    }

    // MARK: - Procedural Cylindrical Shading & Sky Textures

    private func cylinderTexture(for skin: PartSkin) -> SKTexture {
        if let cached = skinTextures[skin] { return cached }
        let sz = CGSize(width: 64, height: 64)
        let renderer = UIGraphicsImageRenderer(size: sz)
        let img = renderer.image { ctx in
            let cg = ctx.cgContext
            let stops: [UIColor]
            switch skin {
            case .standard: stops = [UIColor(white: 0.62, alpha: 1), UIColor(white: 0.96, alpha: 1), UIColor(white: 0.88, alpha: 1), UIColor(white: 0.54, alpha: 1)]
            case .metallic: stops = [UIColor(red: 0.42, green: 0.48, blue: 0.55, alpha: 1), UIColor(red: 0.86, green: 0.90, blue: 0.95, alpha: 1), UIColor(red: 0.64, green: 0.70, blue: 0.76, alpha: 1), UIColor(red: 0.34, green: 0.39, blue: 0.45, alpha: 1)]
            case .orange:   stops = [UIColor(red: 0.56, green: 0.24, blue: 0.06, alpha: 1), UIColor(red: 0.96, green: 0.52, blue: 0.16, alpha: 1), UIColor(red: 0.85, green: 0.40, blue: 0.11, alpha: 1), UIColor(red: 0.48, green: 0.19, blue: 0.04, alpha: 1)]
            case .black:    stops = [UIColor(white: 0.08, alpha: 1), UIColor(white: 0.34, alpha: 1), UIColor(white: 0.19, alpha: 1), UIColor(white: 0.06, alpha: 1)]
            case .striped:  stops = [UIColor(white: 0.58, alpha: 1), UIColor(white: 0.98, alpha: 1), UIColor(white: 0.86, alpha: 1), UIColor(white: 0.52, alpha: 1)]
            }
            let colors = stops.map(\.cgColor) as CFArray
            let locs: [CGFloat] = [0.0, 0.30, 0.65, 1.0]
            if let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: colors, locations: locs) {
                cg.drawLinearGradient(grad, start: .zero, end: CGPoint(x: sz.width, y: 0), options: [])
            }
            if skin == .striped {
                cg.setFillColor(UIColor.black.withAlphaComponent(0.84).cgColor)
                cg.fill(CGRect(x: 0, y: 0, width: sz.width * 0.33, height: 14))
                cg.fill(CGRect(x: sz.width * 0.67, y: 0, width: sz.width * 0.33, height: 14))
                cg.fill(CGRect(x: sz.width * 0.33, y: sz.height - 14, width: sz.width * 0.34, height: 14))
            }
        }
        let tex = SKTexture(image: img)
        skinTextures[skin] = tex
        return tex
    }

    private func makeSkyGradientTexture(for body: CelestialBodySpec) -> SKTexture {
        let sz = CGSize(width: 4, height: 256)
        let renderer = UIGraphicsImageRenderer(size: sz)
        let img = renderer.image { ctx in
            let cg = ctx.cgContext
            let topColor: UIColor
            let botColor: UIColor
            if body.baseAirDensity <= 0 {
                topColor = UIColor(red: 0.015, green: 0.025, blue: 0.055, alpha: 1)
                botColor = topColor
            } else {
                let atmo = hexColor(body.atmosphereHex ?? "#5BB8FF")
                var r: CGFloat = 0, g: CGFloat = 0, b: CGFloat = 0, a: CGFloat = 1
                atmo.getRed(&r, green: &g, blue: &b, alpha: &a)
                topColor = UIColor(red: r * 0.16, green: g * 0.24, blue: b * 0.42, alpha: 1)
                botColor = UIColor(red: min(1, r * 0.85 + 0.10), green: min(1, g * 0.85 + 0.12), blue: min(1, b * 0.90 + 0.10), alpha: 1)
            }
            if let grad = CGGradient(colorsSpace: CGColorSpaceCreateDeviceRGB(), colors: [topColor.cgColor, botColor.cgColor] as CFArray, locations: [0, 1]) {
                cg.drawLinearGradient(grad, start: .zero, end: CGPoint(x: 0, y: sz.height), options: [])
            }
        }
        return SKTexture(image: img)
    }

    private func skinBaseUIColor(_ skin: PartSkin) -> UIColor {
        switch skin {
        case .standard: return UIColor(white: 0.90, alpha: 1)
        case .metallic: return UIColor(red: 0.72, green: 0.78, blue: 0.84, alpha: 1)
        case .orange:   return UIColor(red: 0.88, green: 0.45, blue: 0.16, alpha: 1)
        case .black:    return UIColor(white: 0.22, alpha: 1)
        case .striped:  return UIColor(white: 0.92, alpha: 1)
        }
    }

    private func starOpacity(for body: CelestialBodySpec, altitude: Double) -> CGFloat {
        if body.baseAirDensity <= 0 { return 0.92 }
        let maxH = max(1000, body.baseAtmosphereHeight)
        return CGFloat(min(0.92, max(0.0, (altitude - maxH * 0.18) / (maxH * 0.6))))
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
