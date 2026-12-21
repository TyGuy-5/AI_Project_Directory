import SpriteKit
import UIKit
import RocketCore

/// Pure visual renderer of RocketSimulator state. SpriteKit's built-in physics stay disabled.
final class FlightScene: SKScene {
    private let worldNode = SKNode()
    private let rocketNode = SKNode()
    private let rocketBodyNode = SKNode()
    private let flameNode = SKShapeNode()
    private let chuteNode = SKNode()
    private let groundNode = SKShapeNode()
    private let padTowerNode = SKShapeNode()
    private let trailNode = SKShapeNode()
    private let ghostTrailNode = SKShapeNode()
    private let altitudeMarkersNode = SKNode()
    private let cameraNode = SKCameraNode()

    private var catalog: PartCatalog = .default
    private var lastRenderedPartIndices: [Int] = []
    private var trailPoints: [CGPoint] = []
    private let pixelsPerMeter: CGFloat = 14.0
    private var currentBody: CelestialBody = .earth

    override func didMove(to view: SKView) {
        physicsWorld.gravity = .zero
        physicsWorld.speed = 0
        backgroundColor = skyColor(for: currentBody, altitude: 0)

        if worldNode.parent == nil {
            setupSceneGraph()
        }
    }

    private func setupSceneGraph() {
        addChild(worldNode)
        camera = cameraNode
        addChild(cameraNode)

        // Ground plane
        groundNode.path = CGPath(rect: CGRect(x: -40000, y: -400, width: 80000, height: 400), transform: nil)
        groundNode.fillColor = groundColor(for: currentBody)
        groundNode.strokeColor = .cyan.withAlphaComponent(0.35)
        groundNode.lineWidth = 2
        worldNode.addChild(groundNode)

        // Launch pad & rail
        let towerPath = CGMutablePath()
        towerPath.addRect(CGRect(x: -42, y: 0, width: 84, height: 10))
        towerPath.addRect(CGRect(x: -24, y: 10, width: 6, height: 120))
        padTowerNode.path = towerPath
        padTowerNode.fillColor = UIColor(white: 0.35, alpha: 1)
        padTowerNode.strokeColor = UIColor.cyan.withAlphaComponent(0.5)
        padTowerNode.lineWidth = 1.5
        worldNode.addChild(padTowerNode)

        // Altitude markers every 500 m up to 25 km
        for meters in stride(from: 500, through: 25000, by: 500) {
            let yPx = CGFloat(meters) * pixelsPerMeter
            let line = SKShapeNode(rectOf: CGSize(width: 24000, height: 1))
            line.fillColor = UIColor.cyan.withAlphaComponent(0.08)
            line.strokeColor = .clear
            line.position = CGPoint(x: 0, y: yPx)
            altitudeMarkersNode.addChild(line)

            let label = SKLabelNode(fontNamed: "Menlo-Bold")
            label.fontSize = 18
            label.fontColor = UIColor.cyan.withAlphaComponent(0.35)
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

        trailNode.strokeColor = UIColor.cyan.withAlphaComponent(0.75)
        trailNode.lineWidth = 3.0
        trailNode.zPosition = 3
        worldNode.addChild(trailNode)

        // Rocket assembly node
        rocketNode.zPosition = 10
        worldNode.addChild(rocketNode)
        rocketNode.addChild(chuteNode)
        rocketNode.addChild(flameNode)
        rocketNode.addChild(rocketBodyNode)

        buildChuteGraphic()
        buildFlameGraphic()
        cameraNode.position = CGPoint(x: 0, y: 120)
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

        groundNode.fillColor = groundColor(for: environment.body)
        backgroundColor = skyColor(for: environment.body, altitude: 0)

        // Draw Ghost trajectory if available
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

        rebuildRocketVisual(design: design, activeIndices: Array(design.parts.indices))
        rocketNode.position = CGPoint(x: 0, y: 10)
        rocketNode.zRotation = 0
        flameNode.isHidden = true
        chuteNode.isHidden = true
        cameraNode.position = CGPoint(x: 0, y: 120)
        cameraNode.setScale(1.0)
    }

    func render(simulator: RocketSimulator, isStaticFiring: Bool = false) {
        let activeIndices = simulator.activePartIndices
        if activeIndices != lastRenderedPartIndices {
            spawnSeparatedDebris(at: rocketNode.position, angle: rocketNode.zRotation)
            rebuildRocketVisual(design: simulator.design, activeIndices: activeIndices)
        }

        let pos = CGPoint(
            x: CGFloat(simulator.x) * pixelsPerMeter,
            y: max(10, CGFloat(simulator.y) * pixelsPerMeter + 10)
        )
        rocketNode.position = pos
        // SpriteKit +zRotation is counter-clockwise; simulator +angle is clockwise
        rocketNode.zRotation = -CGFloat(simulator.angle)

        // Flame state (respect Reduce Motion by disabling flicker jitter)
        let burning = isStaticFiring || (simulator.telemetry.last?.engineBurning ?? false)
        flameNode.isHidden = !burning
        if burning {
            flameNode.yScale = UIAccessibility.isReduceMotionEnabled
                ? 1.0
                : CGFloat.random(in: 0.85...1.25)
        }

        // Parachute canopy state
        chuteNode.isHidden = (simulator.chuteState != .deployed)
        if simulator.chuteState == .deployed {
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

        // Dynamic sky color & smooth zoom-out at altitude
        backgroundColor = skyColor(for: simulator.environment.body, altitude: simulator.y)
        let targetScale = CGFloat(min(4.2, max(1.0, 1.0 + simulator.y / 2500.0)))
        cameraNode.setScale(cameraNode.xScale + (targetScale - cameraNode.xScale) * 0.08)
        let targetCam = CGPoint(x: pos.x, y: max(120 * targetScale, pos.y + 40 * targetScale))
        cameraNode.position = CGPoint(
            x: cameraNode.position.x + (targetCam.x - cameraNode.position.x) * 0.25,
            y: cameraNode.position.y + (targetCam.y - cameraNode.position.y) * 0.25
        )
    }

    private func rebuildRocketVisual(design: RocketDesign, activeIndices: [Int]) {
        lastRenderedPartIndices = activeIndices
        rocketBodyNode.removeAllChildren()

        let items: [(PlacedPart, PartDefinition)] = activeIndices.compactMap { idx in
            guard idx < design.parts.count,
                  let def = catalog.part(id: design.parts[idx].partId) else { return nil }
            return (design.parts[idx], def)
        }

        let totalHeightPx = items.reduce(CGFloat(0)) { $0 + CGFloat($1.1.height) * pixelsPerMeter }
        var cursorY = totalHeightPx

        for (_, def) in items {
            let h = CGFloat(def.height) * pixelsPerMeter
            let w = CGFloat(def.diameter) * pixelsPerMeter
            let bottomY = cursorY - h
            let partShape = SKShapeNode()

            switch def.category {
            case .nose:
                let p = CGMutablePath()
                p.move(to: CGPoint(x: 0, y: cursorY))
                p.addLine(to: CGPoint(x: w / 2, y: bottomY))
                p.addLine(to: CGPoint(x: -w / 2, y: bottomY))
                p.closeSubpath()
                partShape.path = p
                partShape.fillColor = UIColor(red: 0.85, green: 0.92, blue: 0.98, alpha: 1)

            case .chute:
                partShape.path = CGPath(rect: CGRect(x: -w / 2, y: bottomY, width: w, height: h), transform: nil)
                partShape.fillColor = UIColor.systemOrange

            case .tank:
                partShape.path = CGPath(rect: CGRect(x: -w / 2, y: bottomY, width: w, height: h), transform: nil)
                partShape.fillColor = UIColor(red: 0.72, green: 0.82, blue: 0.92, alpha: 1)

            case .decoupler:
                partShape.path = CGPath(rect: CGRect(x: -w * 0.54, y: bottomY, width: w * 1.08, height: h), transform: nil)
                partShape.fillColor = UIColor.systemYellow

            case .fin:
                let p = CGMutablePath()
                p.addRect(CGRect(x: -w / 2, y: bottomY, width: w, height: h))
                // Left fin
                p.move(to: CGPoint(x: -w / 2, y: cursorY))
                p.addLine(to: CGPoint(x: -w * 1.35, y: bottomY))
                p.addLine(to: CGPoint(x: -w / 2, y: bottomY))
                p.closeSubpath()
                // Right fin
                p.move(to: CGPoint(x: w / 2, y: cursorY))
                p.addLine(to: CGPoint(x: w * 1.35, y: bottomY))
                p.addLine(to: CGPoint(x: w / 2, y: bottomY))
                p.closeSubpath()
                partShape.path = p
                partShape.fillColor = UIColor(red: 0.18, green: 0.65, blue: 0.90, alpha: 1)

            case .engine:
                let p = CGMutablePath()
                p.move(to: CGPoint(x: -w * 0.25, y: cursorY))
                p.addLine(to: CGPoint(x: w * 0.25, y: cursorY))
                p.addLine(to: CGPoint(x: w * 0.45, y: bottomY))
                p.addLine(to: CGPoint(x: -w * 0.45, y: bottomY))
                p.closeSubpath()
                partShape.path = p
                partShape.fillColor = UIColor.darkGray
            }

            partShape.strokeColor = UIColor(red: 0.06, green: 0.12, blue: 0.20, alpha: 1)
            partShape.lineWidth = 1.2
            rocketBodyNode.addChild(partShape)
            cursorY = bottomY
        }

        chuteNode.position = CGPoint(x: 0, y: totalHeightPx)
        flameNode.position = CGPoint(x: 0, y: 0)
    }

    private func buildChuteGraphic() {
        chuteNode.removeAllChildren()
        let lines = CGMutablePath()
        lines.move(to: .zero)
        lines.addLine(to: CGPoint(x: -34, y: 58))
        lines.move(to: .zero)
        lines.addLine(to: CGPoint(x: 34, y: 58))
        let cords = SKShapeNode(path: lines)
        cords.strokeColor = .white.withAlphaComponent(0.75)
        cords.lineWidth = 1.2
        chuteNode.addChild(cords)

        let dome = CGMutablePath()
        dome.addArc(center: CGPoint(x: 0, y: 58), radius: 36, startAngle: 0, endAngle: .pi, clockwise: false)
        dome.closeSubpath()
        let canopy = SKShapeNode(path: dome)
        canopy.fillColor = UIColor.systemOrange
        canopy.strokeColor = .white
        canopy.lineWidth = 1.5
        chuteNode.addChild(canopy)
    }

    private func buildFlameGraphic() {
        let p = CGMutablePath()
        p.move(to: CGPoint(x: -7, y: 0))
        p.addLine(to: CGPoint(x: 7, y: 0))
        p.addLine(to: CGPoint(x: 0, y: -42))
        p.closeSubpath()
        flameNode.path = p
        flameNode.fillColor = UIColor.systemOrange
        flameNode.strokeColor = UIColor.systemYellow
        flameNode.lineWidth = 2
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
        let drift = SKAction.group(actions)
        debris.run(SKAction.sequence([drift, .removeFromParent()]))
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
