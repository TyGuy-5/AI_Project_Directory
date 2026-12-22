import SpriteKit
import UIKit
import RocketCore

/// Pure visual renderer of RocketSimulator state (with SFS-style Flight View + Orbital Map View).
final class FlightScene: SKScene {
    private let worldNode = SKNode()
    private let mapNode = SKNode()
    private let starsNode = SKNode()
    private let rocketNode = SKNode()
    private let rocketBodyNode = SKNode()
    private let flameNode = SKShapeNode()
    private let flameCoreNode = SKShapeNode()
    private let machConeNode = SKShapeNode()
    private let reentryGlowNode = SKShapeNode()
    private let chuteNode = SKNode()
    private let apogeeMarkerNode = SKNode()
    private let groundNode = SKShapeNode()
    private let horizonGlowNode = SKShapeNode()
    private let padTowerNode = SKShapeNode()
    private let trailNode = SKShapeNode()
    private let ghostTrailNode = SKShapeNode()
    private let altitudeMarkersNode = SKNode()
    private let cameraNode = SKCameraNode()

    // Orbital Map View nodes
    private let mapPlanetNode = SKShapeNode()
    private let mapAtmoNode = SKShapeNode()
    private let mapPadPinNode = SKShapeNode()
    private let mapOrbitPathNode = SKShapeNode()
    private let mapRocketNode = SKShapeNode()
    private let mapVelocityLineNode = SKShapeNode()
    private let mapApLabel = SKLabelNode(fontNamed: "Menlo-Bold")
    private let mapPeLabel = SKLabelNode(fontNamed: "Menlo-Bold")

    private var catalog: PartCatalog = .default
    private var lastRenderedPartIndices: [Int] = []
    private var lastLegsDeployed = false
    private var lastSolarDeployed = false
    private var lastChuteIsMain: Bool?
    private var trailPoints: [CGPoint] = []
    private let pixelsPerMeter: CGFloat = 14.0
    private var currentBody: CelestialBody = .earth
    private var rocketHeightPx: CGFloat = 90
    private var smokeCounter = 0
    private var rcsPuffCounter = 0
    private var apogeeMarkerPlaced = false
    private var isMapView = false
    private var mapZoom: CGFloat = 1.0

    override func didMove(to view: SKView) {
        physicsWorld.gravity = .zero
        physicsWorld.speed = 0
        backgroundColor = skyColor(for: currentBody, altitude: 0)

        if worldNode.parent == nil {
            setupSceneGraph()
        }
    }

    func setMapView(_ enabled: Bool, zoom: CGFloat = 1.0) {
        isMapView = enabled
        mapZoom = max(0.35, min(6.0, zoom))
        worldNode.isHidden = enabled
        mapNode.isHidden = !enabled
        if enabled {
            backgroundColor = UIColor(red: 0.01, green: 0.02, blue: 0.05, alpha: 1)
            starsNode.alpha = 0.85
            cameraNode.position = .zero
            cameraNode.setScale(1.0)
            starsNode.setScale(1.0)
        }
    }

    private func setupSceneGraph() {
        addChild(worldNode)
        addChild(mapNode)
        mapNode.isHidden = true
        camera = cameraNode
        addChild(cameraNode)

        setupStarfield()
        cameraNode.addChild(starsNode)

        // Subtle atmospheric horizon glow
        horizonGlowNode.path = CGPath(rect: CGRect(x: -40000, y: 0, width: 80000, height: 1800), transform: nil)
        horizonGlowNode.fillColor = UIColor.cyan.withAlphaComponent(0.06)
        horizonGlowNode.strokeColor = .clear
        horizonGlowNode.zPosition = -2
        worldNode.addChild(horizonGlowNode)

        // Ground plane
        groundNode.path = CGPath(rect: CGRect(x: -40000, y: -400, width: 80000, height: 400), transform: nil)
        groundNode.fillColor = groundColor(for: currentBody)
        groundNode.strokeColor = .cyan.withAlphaComponent(0.45)
        groundNode.lineWidth = 2.5
        worldNode.addChild(groundNode)

        // Launch pad & gantry tower
        let towerPath = CGMutablePath()
        towerPath.addRect(CGRect(x: -48, y: 0, width: 96, height: 10))
        towerPath.addRect(CGRect(x: -26, y: 10, width: 7, height: 135))
        towerPath.addRect(CGRect(x: -19, y: 55, width: 16, height: 4))
        towerPath.addRect(CGRect(x: -19, y: 110, width: 16, height: 4))
        padTowerNode.path = towerPath
        padTowerNode.fillColor = UIColor(white: 0.36, alpha: 1)
        padTowerNode.strokeColor = UIColor.cyan.withAlphaComponent(0.55)
        padTowerNode.lineWidth = 1.5
        worldNode.addChild(padTowerNode)

        // Altitude markers every 500 m up to 40 km
        for meters in stride(from: 500, through: 40000, by: 500) {
            let yPx = CGFloat(meters) * pixelsPerMeter
            let line = SKShapeNode(rectOf: CGSize(width: 28000, height: 1))
            line.fillColor = UIColor.cyan.withAlphaComponent(meters % 2000 == 0 ? 0.14 : 0.06)
            line.strokeColor = .clear
            line.position = CGPoint(x: 0, y: yPx)
            altitudeMarkersNode.addChild(line)

            let label = SKLabelNode(fontNamed: "Menlo-Bold")
            label.fontSize = 18
            label.fontColor = UIColor.cyan.withAlphaComponent(0.40)
            label.text = meters >= 1000 ? String(format: "%.1f km", Double(meters) / 1000.0) : "\(meters) m"
            label.horizontalAlignmentMode = .left
            label.position = CGPoint(x: 90, y: yPx + 6)
            altitudeMarkersNode.addChild(label)
        }
        worldNode.addChild(altitudeMarkersNode)

        // Ghost & Active flight paths
        ghostTrailNode.strokeColor = UIColor.white.withAlphaComponent(0.28)
        ghostTrailNode.lineWidth = 2.5
        ghostTrailNode.zPosition = 2
        worldNode.addChild(ghostTrailNode)

        trailNode.strokeColor = UIColor.cyan.withAlphaComponent(0.82)
        trailNode.lineWidth = 3.2
        trailNode.zPosition = 3
        worldNode.addChild(trailNode)

        // Apogee marker pin
        let pinDot = SKShapeNode(circleOfRadius: 10)
        pinDot.fillColor = UIColor.systemYellow
        pinDot.strokeColor = .black
        pinDot.lineWidth = 2
        apogeeMarkerNode.addChild(pinDot)
        let pinLabel = SKLabelNode(fontNamed: "Menlo-Bold")
        pinLabel.name = "apogeeLabel"
        pinLabel.fontSize = 18
        pinLabel.fontColor = UIColor.systemYellow
        pinLabel.horizontalAlignmentMode = .left
        pinLabel.position = CGPoint(x: 16, y: -6)
        apogeeMarkerNode.addChild(pinLabel)
        apogeeMarkerNode.isHidden = true
        apogeeMarkerNode.zPosition = 8
        worldNode.addChild(apogeeMarkerNode)

        // Rocket assembly node
        rocketNode.zPosition = 10
        worldNode.addChild(rocketNode)
        rocketNode.addChild(chuteNode)
        rocketNode.addChild(flameNode)
        rocketNode.addChild(rocketBodyNode)
        rocketNode.addChild(machConeNode)
        rocketNode.addChild(reentryGlowNode)

        buildFlameGraphic()
        buildMachConeGraphic()
        buildReentryGlowGraphic()
        setupMapGraph()
        cameraNode.position = CGPoint(x: 0, y: 120)
    }

    private func setupMapGraph() {
        mapAtmoNode.fillColor = UIColor.cyan.withAlphaComponent(0.10)
        mapAtmoNode.strokeColor = UIColor.cyan.withAlphaComponent(0.32)
        mapAtmoNode.lineWidth = 1.5
        mapNode.addChild(mapAtmoNode)

        mapPlanetNode.strokeColor = UIColor.white.withAlphaComponent(0.35)
        mapPlanetNode.lineWidth = 2
        mapNode.addChild(mapPlanetNode)

        mapPadPinNode.path = CGPath(ellipseIn: CGRect(x: -5, y: -5, width: 10, height: 10), transform: nil)
        mapPadPinNode.fillColor = UIColor.systemGreen
        mapPadPinNode.strokeColor = .black
        mapPadPinNode.lineWidth = 1.5
        mapNode.addChild(mapPadPinNode)

        mapOrbitPathNode.strokeColor = UIColor.white.withAlphaComponent(0.75)
        mapOrbitPathNode.lineWidth = 2.0
        mapNode.addChild(mapOrbitPathNode)

        mapVelocityLineNode.strokeColor = UIColor.systemYellow.withAlphaComponent(0.85)
        mapVelocityLineNode.lineWidth = 2.0
        mapNode.addChild(mapVelocityLineNode)

        let chevron = CGMutablePath()
        chevron.move(to: CGPoint(x: 0, y: 14))
        chevron.addLine(to: CGPoint(x: -9, y: -10))
        chevron.addLine(to: CGPoint(x: 0, y: -5))
        chevron.addLine(to: CGPoint(x: 9, y: -10))
        chevron.closeSubpath()
        mapRocketNode.path = chevron
        mapRocketNode.fillColor = UIColor.cyan
        mapRocketNode.strokeColor = .white
        mapRocketNode.lineWidth = 1.2
        mapRocketNode.zPosition = 20
        mapNode.addChild(mapRocketNode)

        mapApLabel.fontSize = 14
        mapApLabel.fontColor = UIColor.systemYellow
        mapApLabel.horizontalAlignmentMode = .center
        mapNode.addChild(mapApLabel)

        mapPeLabel.fontSize = 14
        mapPeLabel.fontColor = UIColor.cyan
        mapPeLabel.horizontalAlignmentMode = .center
        mapNode.addChild(mapPeLabel)
    }

    private func setupStarfield() {
        starsNode.removeAllChildren()
        starsNode.zPosition = -10
        var seed: UInt64 = 0x5EED_1234
        func nextRand() -> CGFloat {
            seed = seed &* 6364136223846793005 &+ 1442695040888963407
            return CGFloat((seed >> 33) & 0xFFFF) / CGFloat(0xFFFF)
        }
        for _ in 0..<110 {
            let star = SKShapeNode(circleOfRadius: nextRand() * 1.6 + 0.6)
            star.fillColor = UIColor.white.withAlphaComponent(nextRand() * 0.65 + 0.35)
            star.strokeColor = .clear
            star.position = CGPoint(
                x: (nextRand() - 0.5) * 1400,
                y: (nextRand() - 0.5) * 1800
            )
            starsNode.addChild(star)
        }
        starsNode.alpha = 0
    }

    func configure(
        design: RocketDesign,
        environment: SimulationEnvironment,
        catalog: PartCatalog,
        ghostRecord: FlightRecord?
    ) {
        self.catalog = catalog
        self.currentBody = environment.body
        self.trailPoints.removeAll()
        self.trailNode.path = nil
        self.lastRenderedPartIndices.removeAll()
        self.lastLegsDeployed = false
        self.lastSolarDeployed = false
        self.lastChuteIsMain = nil
        self.apogeeMarkerPlaced = false
        self.apogeeMarkerNode.isHidden = true

        groundNode.fillColor = groundColor(for: environment.body)
        horizonGlowNode.isHidden = (environment.body == .moon)
        horizonGlowNode.fillColor = environment.body == .mars
            ? UIColor(red: 0.72, green: 0.32, blue: 0.20, alpha: 0.08)
            : UIColor.cyan.withAlphaComponent(0.06)
        backgroundColor = skyColor(for: environment.body, altitude: 0)
        starsNode.alpha = environment.body == .moon ? 0.9 : 0.0

        if let ghost = ghostRecord, !ghost.telemetry.isEmpty {
            let path = CGMutablePath()
            for (idx, frame) in ghost.telemetry.enumerated() {
                let pt = CGPoint(x: CGFloat(frame.x) * pixelsPerMeter, y: CGFloat(frame.y) * pixelsPerMeter)
                if idx == 0 { path.move(to: pt) } else { path.addLine(to: pt) }
            }
            ghostTrailNode.path = path.copy(dashingWithPhase: 0, lengths: [10, 8])
        } else {
            ghostTrailNode.path = nil
        }

        rebuildRocketVisual(design: design, activeIndices: Array(design.parts.indices), legsDeployed: false, solarDeployed: false)
        rocketNode.position = CGPoint(x: 0, y: 10)
        rocketNode.zRotation = 0
        flameNode.isHidden = true
        flameNode.zRotation = 0
        machConeNode.isHidden = true
        reentryGlowNode.isHidden = true
        chuteNode.isHidden = true
        cameraNode.position = CGPoint(x: 0, y: 120)
        cameraNode.setScale(1.0)
    }

    func render(simulator: RocketSimulator, isStaticFiring: Bool = false) {
        if isMapView {
            renderMapView(simulator: simulator)
            return
        }

        let activeIndices = simulator.activePartIndices
        if activeIndices != lastRenderedPartIndices
            || simulator.legsDeployed != lastLegsDeployed
            || simulator.solarDeployed != lastSolarDeployed {
            if activeIndices != lastRenderedPartIndices {
                spawnSeparatedDebris(at: rocketNode.position, angle: rocketNode.zRotation)
            }
            rebuildRocketVisual(
                design: simulator.design,
                activeIndices: activeIndices,
                legsDeployed: simulator.legsDeployed,
                solarDeployed: simulator.solarDeployed
            )
        }

        let pos = CGPoint(
            x: CGFloat(simulator.x) * pixelsPerMeter,
            y: max(10, CGFloat(simulator.y) * pixelsPerMeter + 10)
        )
        rocketNode.position = pos
        // SpriteKit +zRotation is counter-clockwise; simulator +angle is clockwise
        rocketNode.zRotation = -CGFloat(simulator.angle)

        let reduceMotion = UIAccessibility.isReduceMotionEnabled

        // Flame state scaled by throttle + visible gimbal vectoring tilt
        let burning = isStaticFiring || (simulator.telemetry.last?.engineBurning ?? false)
        flameNode.isHidden = !burning
        if burning {
            let throttleScale = CGFloat(max(0.25, isStaticFiring ? 1.0 : simulator.throttle))
            let flicker = reduceMotion ? 1.0 : CGFloat.random(in: 0.86...1.22)
            flameNode.yScale = throttleScale * flicker
            flameNode.xScale = 0.72 + 0.30 * throttleScale
            // Exaggerate engine gimbal angle slightly for clear visual feedback
            flameNode.zRotation = CGFloat(simulator.currentGimbalAngle) * 2.4

            if !reduceMotion && simulator.environment.body != .moon && simulator.y < 1400 {
                smokeCounter += 1
                if smokeCounter % 3 == 0 {
                    spawnSmokePuff(at: pos, angle: rocketNode.zRotation)
                }
            }
        } else {
            flameNode.zRotation = 0
        }

        // Visible RCS puff jets when steering with RCS enabled
        if !reduceMotion && simulator.rcsFiringDirection != 0 {
            rcsPuffCounter += 1
            if rcsPuffCounter % 2 == 0 {
                spawnRCSPuffs(at: pos, angle: rocketNode.zRotation, dir: simulator.rcsFiringDirection)
            }
        }

        // Transonic Mach vapor cone around Mach 0.88 ... 1.14
        let showMach = simulator.environment.body != .moon
            && simulator.currentDynamicPressure > 500
            && simulator.currentMach >= 0.88
            && simulator.currentMach <= 1.14
        machConeNode.isHidden = !showMach
        if showMach {
            let intensity = max(0.0, 1.0 - abs(simulator.currentMach - 1.0) / 0.14)
            machConeNode.alpha = CGFloat(intensity * 0.65)
            machConeNode.position = CGPoint(x: 0, y: rocketHeightPx * 0.62)
        }

        // Reentry heating plasma envelope
        let heatRatio = simulator.reentryHeatRatio
        reentryGlowNode.isHidden = heatRatio < 0.12
        if heatRatio >= 0.12 {
            reentryGlowNode.alpha = CGFloat(min(0.95, heatRatio * 1.1))
            reentryGlowNode.position = CGPoint(x: 0, y: rocketHeightPx * 0.55)
            reentryGlowNode.setScale(CGFloat(0.9 + heatRatio * 0.35))
        }

        // Parachute canopy state (distinct visual for Drogue vs Main)
        let chuteDeployed = (simulator.chuteState == .deployed)
        chuteNode.isHidden = !chuteDeployed
        if chuteDeployed {
            let isMain = simulator.isMainChuteActive
            if lastChuteIsMain != isMain {
                lastChuteIsMain = isMain
                buildChuteGraphic(isMain: isMain)
            }
            chuteNode.zRotation = -rocketNode.zRotation * 0.6
        }

        // Trail update
        if simulator.hasLiftedOff {
            if let last = trailPoints.last {
                if hypot(pos.x - last.x, pos.y - last.y) > 8 {
                    trailPoints.append(pos)
                }
            } else {
                trailPoints.append(pos)
            }
            if trailPoints.count > 1 {
                let path = CGMutablePath()
                path.addLines(between: trailPoints)
                trailNode.path = path
            }
        }

        // Drop apogee marker pin once apogee is passed
        if simulator.hasPassedApogee && !apogeeMarkerPlaced && simulator.maxAltitude > 20 {
            apogeeMarkerPlaced = true
            apogeeMarkerNode.position = pos
            if let label = apogeeMarkerNode.childNode(withName: "apogeeLabel") as? SKLabelNode {
                label.text = simulator.maxAltitude >= 1000
                    ? String(format: "APOGEE %.2f km", simulator.maxAltitude / 1000.0)
                    : "APOGEE \(Int(simulator.maxAltitude)) m"
            }
            apogeeMarkerNode.isHidden = false
        }

        // Dynamic sky color, starfield fade-in, & smooth zoom-out at altitude
        backgroundColor = skyColor(for: simulator.environment.body, altitude: simulator.y)
        starsNode.alpha = starOpacity(for: simulator.environment.body, altitude: simulator.y)
        let targetScale = CGFloat(min(7.5, max(1.0, 1.0 + simulator.y / 2500.0)))
        cameraNode.setScale(cameraNode.xScale + (targetScale - cameraNode.xScale) * 0.08)
        starsNode.setScale(cameraNode.xScale)
        let targetCam = CGPoint(x: pos.x, y: max(120 * targetScale, pos.y + 40 * targetScale))
        cameraNode.position = CGPoint(
            x: cameraNode.position.x + (targetCam.x - cameraNode.position.x) * 0.25,
            y: cameraNode.position.y + (targetCam.y - cameraNode.position.y) * 0.25
        )
    }

    private func renderMapView(simulator: RocketSimulator) {
        let minDim = max(240.0, min(size.width, size.height))
        let basePlanetPx = minDim * 0.27 * mapZoom

        let rPlanet = simulator.environment.body.planetRadius
        let scale: CGFloat
        if simulator.environment.orbitalMode {
            let maxOrbitR = max(rPlanet * 1.25, rPlanet + min(rPlanet * 2.5, max(simulator.y, simulator.orbitInfo.apoapsis.isFinite ? simulator.orbitInfo.apoapsis : simulator.y)))
            let targetPx = minDim * 0.40 * mapZoom
            scale = min(basePlanetPx / CGFloat(rPlanet), targetPx / CGFloat(maxOrbitR))
        } else {
            scale = basePlanetPx / CGFloat(rPlanet)
        }

        let drawPlanetR = CGFloat(rPlanet) * scale
        mapPlanetNode.path = CGPath(ellipseIn: CGRect(x: -drawPlanetR, y: -drawPlanetR, width: drawPlanetR * 2, height: drawPlanetR * 2), transform: nil)
        mapPlanetNode.fillColor = groundColor(for: simulator.environment.body)

        let atmoTop = simulator.environment.body.atmosphereTop
        mapAtmoNode.isHidden = atmoTop <= 0
        if atmoTop > 0 {
            let atmoR = CGFloat(rPlanet + atmoTop) * scale
            mapAtmoNode.path = CGPath(ellipseIn: CGRect(x: -atmoR, y: -atmoR, width: atmoR * 2, height: atmoR * 2), transform: nil)
            mapAtmoNode.fillColor = simulator.environment.body == .mars
                ? UIColor(red: 0.72, green: 0.32, blue: 0.20, alpha: 0.14)
                : UIColor.cyan.withAlphaComponent(0.12)
        }

        mapPadPinNode.position = CGPoint(x: 0, y: drawPlanetR)

        let rocketMapPos = simulator.environment.orbitalMode
            ? CGPoint(x: CGFloat(simulator.worldX) * scale, y: CGFloat(simulator.worldY) * scale)
            : CGPoint(x: CGFloat(simulator.x) * scale * 8.0, y: drawPlanetR + max(4, CGFloat(simulator.y) * scale * 8.0))
        mapRocketNode.position = rocketMapPos
        mapRocketNode.zRotation = -CGFloat(simulator.angle)

        // Velocity vector indicator
        let spd = hypot(simulator.vx, simulator.vy)
        if spd > 1.0 {
            let vPath = CGMutablePath()
            vPath.move(to: rocketMapPos)
            let len: CGFloat = 34
            vPath.addLine(to: CGPoint(
                x: rocketMapPos.x + CGFloat(simulator.vx / spd) * len,
                y: rocketMapPos.y + CGFloat(simulator.vy / spd) * len
            ))
            mapVelocityLineNode.path = vPath
        } else {
            mapVelocityLineNode.path = nil
        }

        // Predicted Keplerian trajectory arc
        if simulator.environment.orbitalMode {
            let pts = simulator.predictTrajectoryPoints(steps: 100)
            if pts.count > 1 {
                let p = CGMutablePath()
                for (i, pt) in pts.enumerated() {
                    let mp = CGPoint(x: CGFloat(pt.x) * scale, y: CGFloat(pt.y) * scale)
                    if i == 0 { p.move(to: mp) } else { p.addLine(to: mp) }
                }
                mapOrbitPathNode.path = p.copy(dashingWithPhase: 0, lengths: [6, 5])
                mapOrbitPathNode.strokeColor = simulator.orbitInfo.isOrbiting
                    ? UIColor.systemGreen.withAlphaComponent(0.9)
                    : UIColor.white.withAlphaComponent(0.72)

                // Find highest point along predicted arc for AP marker
                if let maxPt = pts.max(by: { hypot($0.x, $0.y) < hypot($1.x, $1.y) }) {
                    mapApLabel.position = CGPoint(x: CGFloat(maxPt.x) * scale, y: CGFloat(maxPt.y) * scale + 12)
                    mapApLabel.text = simulator.orbitInfo.apoapsis < 900_000_000
                        ? String(format: "AP %.1f km", simulator.orbitInfo.apoapsis / 1000.0)
                        : "ESCAPE"
                }
                if simulator.orbitInfo.periapsis > 0,
                   let minPt = pts.min(by: { hypot($0.x, $0.y) < hypot($1.x, $1.y) }) {
                    mapPeLabel.isHidden = false
                    mapPeLabel.position = CGPoint(x: CGFloat(minPt.x) * scale, y: CGFloat(minPt.y) * scale - 18)
                    mapPeLabel.text = String(format: "PE %.1f km", simulator.orbitInfo.periapsis / 1000.0)
                } else {
                    mapPeLabel.isHidden = true
                }
            }
        } else {
            mapOrbitPathNode.path = nil
            mapApLabel.text = String(format: "AP %.1f km", simulator.predictedApogee / 1000.0)
            mapApLabel.position = CGPoint(x: rocketMapPos.x, y: rocketMapPos.y + 24)
            mapPeLabel.isHidden = true
        }
    }

    private func rebuildRocketVisual(design: RocketDesign, activeIndices: [Int], legsDeployed: Bool, solarDeployed: Bool) {
        lastRenderedPartIndices = activeIndices
        lastLegsDeployed = legsDeployed
        lastSolarDeployed = solarDeployed
        rocketBodyNode.removeAllChildren()

        let items: [(PlacedPart, PartDefinition)] = activeIndices.compactMap { idx in
            guard idx < design.parts.count,
                  let def = catalog.part(id: design.parts[idx].partId) else { return nil }
            return (design.parts[idx], def)
        }

        let totalHeightPx = items.reduce(CGFloat(0)) { $0 + CGFloat($1.1.height) * pixelsPerMeter }
        rocketHeightPx = max(40, totalHeightPx)
        var cursorY = totalHeightPx

        for (placed, def) in items {
            let h = CGFloat(def.height) * pixelsPerMeter
            let w = CGFloat(def.diameter) * pixelsPerMeter
            let offsetX = CGFloat(placed.offsetX) * pixelsPerMeter
            let offsetY = CGFloat(placed.offsetY) * pixelsPerMeter
            let bottomY = cursorY - h + offsetY
            let topY = cursorY + offsetY

            let partGroup = SKNode()
            partGroup.position = CGPoint(x: offsetX, y: 0)
            let partShape = SKShapeNode()

            switch def.category {
            case .nose:
                let p = CGMutablePath()
                p.move(to: CGPoint(x: 0, y: topY))
                p.addQuadCurve(to: CGPoint(x: w / 2, y: bottomY), control: CGPoint(x: w / 2, y: topY - h * 0.35))
                p.addLine(to: CGPoint(x: -w / 2, y: bottomY))
                p.addQuadCurve(to: CGPoint(x: 0, y: topY), control: CGPoint(x: -w / 2, y: topY - h * 0.35))
                p.closeSubpath()
                partShape.path = p
                partShape.fillColor = UIColor(red: 0.88, green: 0.94, blue: 1.0, alpha: 1)

            case .command:
                if def.id == "pod_capsule" {
                    let p = CGMutablePath()
                    p.move(to: CGPoint(x: -w * 0.24, y: topY))
                    p.addLine(to: CGPoint(x: w * 0.24, y: topY))
                    p.addLine(to: CGPoint(x: w * 0.52, y: bottomY))
                    p.addLine(to: CGPoint(x: -w * 0.52, y: bottomY))
                    p.closeSubpath()
                    partShape.path = p
                    partShape.fillColor = UIColor(red: 0.88, green: 0.92, blue: 0.96, alpha: 1)
                    let porthole = SKShapeNode(circleOfRadius: w * 0.16)
                    porthole.fillColor = UIColor(red: 0.15, green: 0.72, blue: 0.98, alpha: 1)
                    porthole.strokeColor = UIColor(white: 0.15, alpha: 1)
                    porthole.lineWidth = 1.5
                    porthole.position = CGPoint(x: 0, y: bottomY + h * 0.5)
                    partGroup.addChild(porthole)
                } else if def.id == "rcs_block" {
                    partShape.path = CGPath(rect: CGRect(x: -w / 2, y: bottomY, width: w, height: h), transform: nil)
                    partShape.fillColor = UIColor(red: 0.22, green: 0.28, blue: 0.36, alpha: 1)
                    for side: CGFloat in [-1, 1] {
                        let pod = SKShapeNode(rect: CGRect(x: side * (w * 0.5) - (side < 0 ? 4 : 0), y: bottomY + h * 0.2, width: 4, height: h * 0.6))
                        pod.fillColor = .white
                        pod.strokeColor = .clear
                        partGroup.addChild(pod)
                    }
                } else {
                    partShape.path = CGPath(rect: CGRect(x: -w / 2, y: bottomY, width: w, height: h), transform: nil)
                    partShape.fillColor = UIColor(red: 0.18, green: 0.45, blue: 0.62, alpha: 1)
                }

            case .landing:
                partShape.path = CGPath(rect: CGRect(x: -w / 2, y: bottomY, width: w, height: h), transform: nil)
                partShape.fillColor = UIColor(red: 0.22, green: 0.28, blue: 0.36, alpha: 1)
                let legPath = CGMutablePath()
                if legsDeployed {
                    let spread = w * 1.15
                    let drop = h * 1.4
                    legPath.move(to: CGPoint(x: -w * 0.5, y: bottomY + h * 0.7))
                    legPath.addLine(to: CGPoint(x: -spread, y: bottomY - drop))
                    legPath.move(to: CGPoint(x: w * 0.5, y: bottomY + h * 0.7))
                    legPath.addLine(to: CGPoint(x: spread, y: bottomY - drop))
                } else {
                    legPath.move(to: CGPoint(x: -w * 0.55, y: bottomY + h * 0.85))
                    legPath.addLine(to: CGPoint(x: -w * 0.55, y: bottomY))
                    legPath.move(to: CGPoint(x: w * 0.55, y: bottomY + h * 0.85))
                    legPath.addLine(to: CGPoint(x: w * 0.55, y: bottomY))
                }
                let legsNode = SKShapeNode(path: legPath)
                legsNode.strokeColor = UIColor.systemOrange
                legsNode.lineWidth = 3.2
                legsNode.lineCap = .round
                partGroup.addChild(legsNode)

            case .utility:
                if def.id == "heat_shield" {
                    partShape.path = CGPath(roundedRect: CGRect(x: -w * 0.56, y: bottomY, width: w * 1.12, height: h), cornerWidth: 3, cornerHeight: 3, transform: nil)
                    partShape.fillColor = UIColor(red: 0.62, green: 0.24, blue: 0.14, alpha: 1)
                } else {
                    partShape.path = CGPath(rect: CGRect(x: -w / 2, y: bottomY, width: w, height: h), transform: nil)
                    partShape.fillColor = UIColor(white: 0.28, alpha: 1)
                    if solarDeployed {
                        for side: CGFloat in [-1, 1] {
                            let panelW = w * 1.5
                            let rectX = side < 0 ? (-w * 0.5 - panelW) : (w * 0.5)
                            let panel = SKShapeNode(rect: CGRect(x: rectX, y: bottomY + h * 0.15, width: panelW, height: h * 0.7))
                            panel.fillColor = UIColor(red: 0.08, green: 0.34, blue: 0.78, alpha: 1)
                            panel.strokeColor = UIColor.cyan.withAlphaComponent(0.8)
                            panel.lineWidth = 1.0
                            partGroup.addChild(panel)
                        }
                    }
                }

            case .chute:
                partShape.path = CGPath(rect: CGRect(x: -w / 2, y: bottomY, width: w, height: h), transform: nil)
                partShape.fillColor = UIColor.systemOrange
                let stripe = SKShapeNode(rect: CGRect(x: -w / 2, y: bottomY + h * 0.38, width: w, height: h * 0.24))
                stripe.fillColor = .white
                stripe.strokeColor = .clear
                partGroup.addChild(stripe)

            case .tank:
                partShape.path = CGPath(rect: CGRect(x: -w / 2, y: bottomY, width: w, height: h), transform: nil)
                partShape.fillColor = UIColor(red: 0.74, green: 0.84, blue: 0.94, alpha: 1)
                let bandTop = SKShapeNode(rect: CGRect(x: -w / 2, y: topY - 3, width: w, height: 3))
                bandTop.fillColor = UIColor(red: 0.16, green: 0.26, blue: 0.38, alpha: 1)
                bandTop.strokeColor = .clear
                partGroup.addChild(bandTop)
                let bandBot = SKShapeNode(rect: CGRect(x: -w / 2, y: bottomY, width: w, height: 3))
                bandBot.fillColor = UIColor(red: 0.16, green: 0.26, blue: 0.38, alpha: 1)
                bandBot.strokeColor = .clear
                partGroup.addChild(bandBot)

            case .decoupler:
                partShape.path = CGPath(rect: CGRect(x: -w * 0.54, y: bottomY, width: w * 1.08, height: h), transform: nil)
                partShape.fillColor = UIColor(red: 0.98, green: 0.78, blue: 0.18, alpha: 1)

            case .fin:
                let spanPx = max(w * 0.5, CGFloat(def.finSpan) * pixelsPerMeter)
                let rootPx = min(h, max(h * 0.4, CGFloat(def.finRootChord) * pixelsPerMeter))
                let tipPx = min(rootPx, max(h * 0.2, CGFloat(def.finTipChord) * pixelsPerMeter))
                let p = CGMutablePath()
                p.addRect(CGRect(x: -w / 2, y: bottomY, width: w, height: h))
                p.move(to: CGPoint(x: -w / 2, y: bottomY + rootPx))
                p.addLine(to: CGPoint(x: -w / 2 - spanPx, y: bottomY + tipPx))
                p.addLine(to: CGPoint(x: -w / 2 - spanPx, y: bottomY))
                p.addLine(to: CGPoint(x: -w / 2, y: bottomY))
                p.closeSubpath()
                p.move(to: CGPoint(x: w / 2, y: bottomY + rootPx))
                p.addLine(to: CGPoint(x: w / 2 + spanPx, y: bottomY + tipPx))
                p.addLine(to: CGPoint(x: w / 2 + spanPx, y: bottomY))
                p.addLine(to: CGPoint(x: w / 2, y: bottomY))
                p.closeSubpath()
                partShape.path = p
                partShape.fillColor = UIColor(red: 0.20, green: 0.72, blue: 0.95, alpha: 1)

            case .engine:
                let p = CGMutablePath()
                p.move(to: CGPoint(x: -w * 0.24, y: topY))
                p.addLine(to: CGPoint(x: w * 0.24, y: topY))
                p.addLine(to: CGPoint(x: w * 0.46, y: bottomY))
                p.addLine(to: CGPoint(x: -w * 0.46, y: bottomY))
                p.closeSubpath()
                partShape.path = p
                partShape.fillColor = UIColor(white: 0.30, alpha: 1)
            }

            partShape.strokeColor = UIColor(red: 0.06, green: 0.12, blue: 0.20, alpha: 1)
            partShape.lineWidth = 1.2
            partGroup.addChild(partShape)
            rocketBodyNode.addChild(partGroup)
            cursorY -= h
        }

        chuteNode.position = CGPoint(x: 0, y: totalHeightPx)
        flameNode.position = CGPoint(x: 0, y: 0)
    }

    private func buildChuteGraphic(isMain: Bool) {
        chuteNode.removeAllChildren()
        let radius: CGFloat = isMain ? 44 : 24
        let height: CGFloat = isMain ? 68 : 44

        let lines = CGMutablePath()
        lines.move(to: .zero)
        lines.addLine(to: CGPoint(x: -radius * 0.92, y: height))
        lines.move(to: .zero)
        lines.addLine(to: CGPoint(x: 0, y: height + radius * 0.15))
        lines.move(to: .zero)
        lines.addLine(to: CGPoint(x: radius * 0.92, y: height))
        let cords = SKShapeNode(path: lines)
        cords.strokeColor = .white.withAlphaComponent(0.75)
        cords.lineWidth = 1.2
        chuteNode.addChild(cords)

        let dome = CGMutablePath()
        dome.addArc(center: CGPoint(x: 0, y: height), radius: radius, startAngle: 0, endAngle: .pi, clockwise: false)
        dome.closeSubpath()
        let canopy = SKShapeNode(path: dome)
        canopy.fillColor = isMain ? UIColor.systemOrange : UIColor(red: 0.98, green: 0.78, blue: 0.18, alpha: 1)
        canopy.strokeColor = .white
        canopy.lineWidth = 1.6
        chuteNode.addChild(canopy)
    }

    private func buildFlameGraphic() {
        let p = CGMutablePath()
        p.move(to: CGPoint(x: -8, y: 0))
        p.addLine(to: CGPoint(x: 8, y: 0))
        p.addLine(to: CGPoint(x: 0, y: -52))
        p.closeSubpath()
        flameNode.path = p
        flameNode.fillColor = UIColor.systemOrange
        flameNode.strokeColor = UIColor.systemYellow
        flameNode.lineWidth = 2

        let core = CGMutablePath()
        core.move(to: CGPoint(x: -4, y: 0))
        core.addLine(to: CGPoint(x: 4, y: 0))
        core.addLine(to: CGPoint(x: 0, y: -28))
        core.closeSubpath()
        flameCoreNode.path = core
        flameCoreNode.fillColor = UIColor.white
        flameCoreNode.strokeColor = .clear
        flameNode.addChild(flameCoreNode)
    }

    private func buildMachConeGraphic() {
        let p = CGMutablePath()
        p.move(to: CGPoint(x: -36, y: -24))
        p.addLine(to: CGPoint(x: 0, y: 20))
        p.addLine(to: CGPoint(x: 36, y: -24))
        p.closeSubpath()
        machConeNode.path = p
        machConeNode.fillColor = UIColor.white.withAlphaComponent(0.28)
        machConeNode.strokeColor = UIColor.cyan.withAlphaComponent(0.55)
        machConeNode.lineWidth = 1.5
        machConeNode.isHidden = true
    }

    private func buildReentryGlowGraphic() {
        let p = CGMutablePath()
        p.addArc(center: .zero, radius: 34, startAngle: 0, endAngle: .pi, clockwise: false)
        reentryGlowNode.path = p
        reentryGlowNode.fillColor = .clear
        reentryGlowNode.strokeColor = UIColor(red: 1.0, green: 0.45, blue: 0.12, alpha: 0.9)
        reentryGlowNode.lineWidth = 10
        reentryGlowNode.glowWidth = 8
        reentryGlowNode.isHidden = true
    }

    private func spawnRCSPuffs(at position: CGPoint, angle: CGFloat, dir: Int) {
        // CW turn (dir > 0): upper-left fires left, lower-right fires right
        let sign = CGFloat(dir)
        let cosA = cos(angle)
        let sinA = sin(angle)
        let topOffset = CGPoint(x: -sinA * rocketHeightPx * 0.85, y: cosA * rocketHeightPx * 0.85)
        let puffTop = SKShapeNode(circleOfRadius: 4)
        puffTop.fillColor = UIColor.white.withAlphaComponent(0.75)
        puffTop.strokeColor = .clear
        puffTop.position = CGPoint(x: position.x + topOffset.x - cosA * sign * 8, y: position.y + topOffset.y - sinA * sign * 8)
        puffTop.zPosition = 9
        worldNode.addChild(puffTop)
        puffTop.run(SKAction.sequence([
            SKAction.group([
                SKAction.moveBy(x: -cosA * sign * 28, y: -sinA * sign * 28, duration: 0.25),
                SKAction.fadeOut(withDuration: 0.25),
                SKAction.scale(to: 2.0, duration: 0.25)
            ]),
            .removeFromParent()
        ]))
    }

    private func spawnSmokePuff(at position: CGPoint, angle: CGFloat) {
        let puff = SKShapeNode(circleOfRadius: CGFloat.random(in: 5...9))
        puff.fillColor = UIColor(white: 0.9, alpha: 0.25)
        puff.strokeColor = .clear
        puff.position = CGPoint(x: position.x - sin(angle) * 10, y: position.y - cos(angle) * 10)
        puff.zPosition = 4
        worldNode.addChild(puff)
        let action = SKAction.group([
            SKAction.scale(to: 2.8, duration: 1.0),
            SKAction.fadeOut(withDuration: 1.0),
            SKAction.moveBy(x: CGFloat.random(in: -14...14), y: -18, duration: 1.0)
        ])
        puff.run(SKAction.sequence([action, .removeFromParent()]))
    }

    private func spawnSeparatedDebris(at position: CGPoint, angle: CGFloat) {
        guard position.y > 20 else { return }
        let debris = SKShapeNode(rectOf: CGSize(width: 16, height: 34))
        debris.fillColor = UIColor.lightGray
        debris.strokeColor = .orange
        debris.position = position
        debris.zRotation = angle
        worldNode.addChild(debris)

        let reduceMotion = UIAccessibility.isReduceMotionEnabled
        var actions: [SKAction] = [
            SKAction.moveBy(x: reduceMotion ? 0 : CGFloat.random(in: -45...45), y: -140, duration: 1.6),
            SKAction.fadeOut(withDuration: 1.6)
        ]
        if !reduceMotion {
            actions.append(SKAction.rotate(byAngle: 2.5, duration: 1.6))
        }
        debris.run(SKAction.sequence([SKAction.group(actions), .removeFromParent()]))
    }

    private func starOpacity(for body: CelestialBody, altitude: Double) -> CGFloat {
        switch body {
        case .moon: return 0.92
        case .mars: return CGFloat(min(0.88, max(0.0, (altitude - 3000.0) / 10000.0)))
        case .earth: return CGFloat(min(0.92, max(0.0, (altitude - 5000.0) / 12000.0)))
        }
    }

    private func skyColor(for body: CelestialBody, altitude: Double) -> UIColor {
        switch body {
        case .moon:
            return UIColor(red: 0.02, green: 0.03, blue: 0.06, alpha: 1)
        case .mars:
            let fade = min(1.0, altitude / 14000.0)
            return UIColor(red: 0.24 * (1 - fade) + 0.03, green: 0.11 * (1 - fade) + 0.03, blue: 0.09 * (1 - fade) + 0.06, alpha: 1)
        case .earth:
            let fade = min(1.0, altitude / 16000.0)
            return UIColor(
                red: 0.04 * (1 - fade) + 0.01,
                green: 0.14 * (1 - fade) + 0.02,
                blue: 0.28 * (1 - fade) + 0.06,
                alpha: 1
            )
        }
    }

    private func groundColor(for body: CelestialBody) -> UIColor {
        switch body {
        case .earth: return UIColor(red: 0.10, green: 0.22, blue: 0.18, alpha: 1)
        case .mars: return UIColor(red: 0.42, green: 0.20, blue: 0.14, alpha: 1)
        case .moon: return UIColor(red: 0.28, green: 0.29, blue: 0.32, alpha: 1)
        }
    }
}
