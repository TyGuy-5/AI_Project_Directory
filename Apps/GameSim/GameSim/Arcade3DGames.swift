import SwiftUI
import SceneKit
import Combine

// MARK: - Shared UI Helpers

private struct HoldButton: View {
    let label: String
    let icon: String
    let color: Color
    @Binding var isPressed: Bool

    var body: some View {
        VStack(spacing: 4) {
            Image(systemName: icon)
                .font(.title2.bold())
            if !label.isEmpty {
                Text(label)
                    .font(.caption2.bold())
            }
        }
        .foregroundStyle(.white)
        .frame(width: 68, height: 64)
        .background(
            RoundedRectangle(cornerRadius: 16)
                .fill(isPressed ? color.opacity(0.85) : Color.black.opacity(0.55))
                .overlay(
                    RoundedRectangle(cornerRadius: 16)
                        .stroke(color, lineWidth: isPressed ? 3 : 1.5)
                )
        )
        .scaleEffect(isPressed ? 0.94 : 1.0)
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { _ in isPressed = true }
                .onEnded { _ in isPressed = false }
        )
    }
}

private struct SceneKitContainer: UIViewRepresentable {
    let scene: SCNScene
    let delegate: SCNSceneRendererDelegate
    let pointOfView: SCNNode?

    func makeUIView(context: Context) -> SCNView {
        let view = SCNView()
        view.scene = scene
        view.delegate = delegate
        view.pointOfView = pointOfView
        view.isPlaying = true
        view.rendersContinuously = true
        view.antialiasingMode = .multisampling2X
        view.backgroundColor = .black
        return view
    }

    func updateUIView(_ uiView: SCNView, context: Context) {
        if uiView.pointOfView !== pointOfView {
            uiView.pointOfView = pointOfView
        }
    }
}

// MARK: - 1. TURBO DRIFT 3D (Open-City Driving + Live Minimap)

struct MapBuilding: Identifiable {
    let id = UUID()
    let x: Float
    let z: Float
    let width: Float
    let depth: Float
    let color: Color
}

struct MapRamp: Identifiable {
    let id = UUID()
    let x: Float
    let z: Float
    let width: Float
    let length: Float
}

struct MapCoin: Identifiable {
    let id = UUID()
    var x: Float
    var z: Float
}

final class TurboDriftController: NSObject, ObservableObject, SCNSceneRendererDelegate, @unchecked Sendable {
    let scene = SCNScene()
    let cameraNode = SCNNode()
    private let carNode = SCNNode()
    private let flameNode = SCNNode()
    private var wheelNodes: [SCNNode] = []
    private var coinNodes: [SCNNode] = []

    var steerLeft = false
    var steerRight = false
    var accelerate = false
    var brakeDrift = false
    var boost = false

    let mapHalfSize: Float = 120
    @Published var buildings: [MapBuilding] = []
    @Published var ramps: [MapRamp] = []
    @Published var coins: [MapCoin] = []

    @Published var playerX: Float = 0
    @Published var playerZ: Float = 0
    @Published var playerYaw: Float = 0
    @Published var speedMPH: Int = 0
    @Published var nitro: Double = 1.0
    @Published var score: Int = 0
    @Published var airtimeBanner: String = ""

    private var px: Float = 0
    private var py: Float = 0.55
    private var pz: Float = 0
    private var vy: Float = 0
    private var yaw: Float = 0
    private var speed: Float = 0
    private var lastTime: TimeInterval = 0
    private var hudTimer: TimeInterval = 0
    private var airborneTime: Float = 0

    override init() {
        super.init()
        setupScene()
    }

    func reset() {
        px = 0; py = 0.55; pz = 0; vy = 0; yaw = 0; speed = 0; airborneTime = 0
        DispatchQueue.main.async {
            self.score = 0
            self.nitro = 1.0
            self.airtimeBanner = ""
        }
    }

    private func setupScene() {
        scene.background.contents = UIColor(red: 0.03, green: 0.04, blue: 0.10, alpha: 1)
        scene.fogStartDistance = 65
        scene.fogEndDistance = 175
        scene.fogColor = UIColor(red: 0.03, green: 0.04, blue: 0.10, alpha: 1)

        let ambient = SCNNode()
        ambient.light = SCNLight()
        ambient.light?.type = .ambient
        ambient.light?.intensity = 650
        ambient.light?.color = UIColor(red: 0.55, green: 0.65, blue: 1.0, alpha: 1)
        scene.rootNode.addChildNode(ambient)

        let sun = SCNNode()
        sun.light = SCNLight()
        sun.light?.type = .directional
        sun.light?.intensity = 1100
        sun.eulerAngles = SCNVector3(-Float.pi / 3, Float.pi / 4, 0)
        scene.rootNode.addChildNode(sun)

        let floorGeo = SCNBox(width: CGFloat(mapHalfSize * 2 + 40), height: 1, length: CGFloat(mapHalfSize * 2 + 40), chamferRadius: 0)
        let floorMat = SCNMaterial()
        floorMat.diffuse.contents = UIColor(red: 0.07, green: 0.08, blue: 0.13, alpha: 1)
        floorGeo.materials = [floorMat]
        let floorNode = SCNNode(geometry: floorGeo)
        floorNode.position = SCNVector3(0, -0.5, 0)
        scene.rootNode.addChildNode(floorNode)

        for offset in stride(from: -120, through: 120, by: 40) {
            addRoadStrip(x: Float(offset), z: 0, width: 10, length: mapHalfSize * 2)
            addRoadStrip(x: 0, z: Float(offset), width: mapHalfSize * 2, length: 10)
        }

        let neonPalette: [UIColor] = [.systemCyan, .systemPink, .systemPurple, .systemIndigo, .systemTeal]
        var builtBuildings: [MapBuilding] = []
        let centers: [Float] = [-100, -60, -20, 20, 60, 100]
        for bx in centers {
            for bz in centers {
                if abs(bx) <= 20 && abs(bz) <= 20 { continue }
                let w = Float.random(in: 12...18)
                let d = Float.random(in: 12...18)
                let h = Float.random(in: 12...42)
                let accent = neonPalette.randomElement()!

                let box = SCNBox(width: CGFloat(w), height: CGFloat(h), length: CGFloat(d), chamferRadius: 0.4)
                let mat = SCNMaterial()
                mat.diffuse.contents = UIColor(red: 0.10, green: 0.11, blue: 0.18, alpha: 1)
                mat.emission.contents = accent.withAlphaComponent(0.22)
                box.materials = [mat]

                let node = SCNNode(geometry: box)
                node.position = SCNVector3(bx, h / 2, bz)
                scene.rootNode.addChildNode(node)

                let trim = SCNBox(width: CGFloat(w + 0.3), height: 0.5, length: CGFloat(d + 0.3), chamferRadius: 0)
                let trimMat = SCNMaterial()
                trimMat.emission.contents = accent
                trim.materials = [trimMat]
                let trimNode = SCNNode(geometry: trim)
                trimNode.position = SCNVector3(bx, h + 0.25, bz)
                scene.rootNode.addChildNode(trimNode)

                builtBuildings.append(MapBuilding(x: bx, z: bz, width: w, depth: d, color: Color(accent)))
            }
        }
        self.buildings = builtBuildings

        let rampCoords: [(Float, Float)] = [
            (0, -35), (0, 35), (-40, 0), (40, 0),
            (-80, -40), (80, 40), (-40, 80), (40, -80)
        ]
        var builtRamps: [MapRamp] = []
        for (rx, rz) in rampCoords {
            let rampGeo = SCNBox(width: 7, height: 1.8, length: 11, chamferRadius: 0.2)
            let rMat = SCNMaterial()
            rMat.diffuse.contents = UIColor.systemOrange
            rMat.emission.contents = UIColor.systemYellow.withAlphaComponent(0.55)
            rampGeo.materials = [rMat]

            let rampNode = SCNNode(geometry: rampGeo)
            rampNode.position = SCNVector3(rx, 0.5, rz)
            rampNode.eulerAngles.x = -0.18
            scene.rootNode.addChildNode(rampNode)

            builtRamps.append(MapRamp(x: rx, z: rz, width: 7, length: 11))
        }
        self.ramps = builtRamps

        var initialCoins: [MapCoin] = []
        for _ in 0..<18 {
            let pos = randomRoadPosition()
            let coinGeo = SCNCylinder(radius: 1.1, height: 0.35)
            let cMat = SCNMaterial()
            cMat.diffuse.contents = UIColor.systemYellow
            cMat.emission.contents = UIColor.systemOrange
            coinGeo.materials = [cMat]

            let cNode = SCNNode(geometry: coinGeo)
            cNode.position = SCNVector3(pos.x, 1.4, pos.z)
            cNode.eulerAngles.z = .pi / 2
            cNode.runAction(.repeatForever(.rotateBy(x: 0, y: .pi * 2, z: 0, duration: 1.6)))
            scene.rootNode.addChildNode(cNode)
            coinNodes.append(cNode)
            initialCoins.append(MapCoin(x: pos.x, z: pos.z))
        }
        self.coins = initialCoins

        buildPlayerCar()

        cameraNode.camera = SCNCamera()
        cameraNode.camera?.zFar = 300
        cameraNode.camera?.fieldOfView = 68
        cameraNode.position = SCNVector3(0, 5.5, 11)
        scene.rootNode.addChildNode(cameraNode)
    }

    private func addRoadStrip(x: Float, z: Float, width: Float, length: Float) {
        let road = SCNBox(width: CGFloat(width), height: 0.08, length: CGFloat(length), chamferRadius: 0)
        let mat = SCNMaterial()
        mat.diffuse.contents = UIColor(red: 0.14, green: 0.15, blue: 0.22, alpha: 1)
        road.materials = [mat]
        let node = SCNNode(geometry: road)
        node.position = SCNVector3(x, 0.02, z)
        scene.rootNode.addChildNode(node)

        let isVertical = length > width
        let stripe = SCNBox(
            width: isVertical ? 0.3 : CGFloat(width),
            height: 0.1,
            length: isVertical ? CGFloat(length) : 0.3,
            chamferRadius: 0
        )
        let sMat = SCNMaterial()
        sMat.emission.contents = UIColor.systemCyan.withAlphaComponent(0.7)
        stripe.materials = [sMat]
        let sNode = SCNNode(geometry: stripe)
        sNode.position = SCNVector3(x, 0.04, z)
        scene.rootNode.addChildNode(sNode)
    }

    private func buildPlayerCar() {
        let bodyGeo = SCNBox(width: 2.1, height: 0.7, length: 4.4, chamferRadius: 0.25)
        let bodyMat = SCNMaterial()
        bodyMat.diffuse.contents = UIColor.systemPink
        bodyMat.emission.contents = UIColor.systemPink.withAlphaComponent(0.35)
        bodyMat.specular.contents = UIColor.white
        bodyGeo.materials = [bodyMat]
        carNode.addChildNode(SCNNode(geometry: bodyGeo))

        let cabinGeo = SCNBox(width: 1.65, height: 0.55, length: 2.0, chamferRadius: 0.2)
        let cabinMat = SCNMaterial()
        cabinMat.diffuse.contents = UIColor(red: 0.1, green: 0.85, blue: 1.0, alpha: 0.85)
        cabinMat.emission.contents = UIColor.cyan.withAlphaComponent(0.25)
        cabinGeo.materials = [cabinMat]
        let cabin = SCNNode(geometry: cabinGeo)
        cabin.position = SCNVector3(0, 0.55, 0.15)
        carNode.addChildNode(cabin)

        let spoilerGeo = SCNBox(width: 2.2, height: 0.12, length: 0.5, chamferRadius: 0.05)
        let spoilerMat = SCNMaterial()
        spoilerMat.emission.contents = UIColor.cyan
        spoilerGeo.materials = [spoilerMat]
        let spoiler = SCNNode(geometry: spoilerGeo)
        spoiler.position = SCNVector3(0, 0.72, 1.9)
        carNode.addChildNode(spoiler)

        let wheelCoords: [(Float, Float)] = [(-1.1, -1.35), (1.1, -1.35), (-1.1, 1.35), (1.1, 1.35)]
        for (wx, wz) in wheelCoords {
            let wGeo = SCNCylinder(radius: 0.45, height: 0.35)
            let wMat = SCNMaterial()
            wMat.diffuse.contents = UIColor.darkGray
            wMat.emission.contents = UIColor.cyan.withAlphaComponent(0.3)
            wGeo.materials = [wMat]
            let wNode = SCNNode(geometry: wGeo)
            wNode.eulerAngles.z = .pi / 2
            wNode.position = SCNVector3(wx, -0.2, wz)
            carNode.addChildNode(wNode)
            wheelNodes.append(wNode)
        }

        let flameGeo = SCNCone(topRadius: 0.02, bottomRadius: 0.38, height: 1.8)
        let fMat = SCNMaterial()
        fMat.emission.contents = UIColor.systemCyan
        flameGeo.materials = [fMat]
        flameNode.geometry = flameGeo
        flameNode.eulerAngles.x = .pi / 2
        flameNode.position = SCNVector3(0, -0.05, 2.9)
        flameNode.isHidden = true
        carNode.addChildNode(flameNode)

        carNode.position = SCNVector3(px, py, pz)
        scene.rootNode.addChildNode(carNode)
    }

    private func randomRoadPosition() -> (x: Float, z: Float) {
        let roads: [Float] = [-80, -40, 0, 40, 80]
        if Bool.random() {
            return (roads.randomElement()!, Float.random(in: -105...105))
        } else {
            return (Float.random(in: -105...105), roads.randomElement()!)
        }
    }

    nonisolated func renderer(_ renderer: SCNSceneRenderer, updateAtTime time: TimeInterval) {
        if lastTime == 0 { lastTime = time; return }
        let dt = Float(min(time - lastTime, 0.05))
        lastTime = time

        let currentNitro = nitro
        let usingBoost = boost && currentNitro > 0.02
        let maxSpeed: Float = usingBoost ? 74 : 46
        let accelRate: Float = usingBoost ? 60 : 32

        if accelerate || usingBoost {
            speed = min(speed + accelRate * dt, maxSpeed)
        } else if brakeDrift {
            speed = max(speed - 45 * dt, -18)
        } else {
            speed *= (1.0 - 1.4 * dt)
            if abs(speed) < 0.2 { speed = 0 }
        }

        let turnFactor: Float = brakeDrift ? 3.1 : 2.15
        let speedRatio = min(abs(speed) / 14.0, 1.0)
        let dirSign: Float = speed >= 0 ? 1 : -1
        if steerLeft { yaw += turnFactor * speedRatio * dt * dirSign }
        if steerRight { yaw -= turnFactor * speedRatio * dt * dirSign }

        let nextX = px - sin(yaw) * speed * dt
        let nextZ = pz - cos(yaw) * speed * dt

        var blocked = abs(nextX) > mapHalfSize - 2 || abs(nextZ) > mapHalfSize - 2
        if !blocked && py < 4.0 {
            for b in buildings {
                if abs(nextX - b.x) < (b.width / 2 + 1.3) && abs(nextZ - b.z) < (b.depth / 2 + 1.3) {
                    blocked = true
                    break
                }
            }
        }

        if blocked {
            speed = -speed * 0.45
        } else {
            px = nextX
            pz = nextZ
        }

        for r in ramps {
            if py <= 0.7 && abs(speed) > 18 &&
                abs(px - r.x) < r.width / 2 && abs(pz - r.z) < r.length / 2 {
                vy = min(abs(speed) * 0.42, 24)
            }
        }

        if py > 0.55 || vy > 0 {
            py += vy * dt
            vy -= 28 * dt
            airborneTime += dt
            if py <= 0.55 {
                py = 0.55
                vy = 0
                if airborneTime > 0.65 {
                    let bonus = Int(airborneTime * 250)
                    DispatchQueue.main.async {
                        self.score += bonus
                        self.airtimeBanner = "STUNT AIR +\(bonus)!"
                    }
                }
                airborneTime = 0
            }
        }

        var newNitro = currentNitro
        if usingBoost {
            newNitro = max(0, currentNitro - Double(dt) * 0.35)
        } else {
            newNitro = min(1.0, currentNitro + Double(dt) * (brakeDrift && abs(speed) > 12 ? 0.25 : 0.08))
        }

        var updatedCoins: [(Int, Float, Float)] = []
        var earnedPoints = 0
        for (idx, cNode) in coinNodes.enumerated() {
            let dx = px - cNode.position.x
            let dz = pz - cNode.position.z
            if dx * dx + dz * dz < 6.5 {
                earnedPoints += 150
                newNitro = min(1.0, newNitro + 0.25)
                let newPos = randomRoadPosition()
                cNode.position = SCNVector3(newPos.x, 1.4, newPos.z)
                updatedCoins.append((idx, newPos.x, newPos.z))
            }
        }

        carNode.position = SCNVector3(px, py, pz)
        let driftRoll: Float = (steerLeft ? 0.10 : (steerRight ? -0.10 : 0)) * (brakeDrift ? 1.6 : 0.8)
        let pitch: Float = py > 0.6 ? max(min(vy * 0.025, 0.35), -0.35) : 0
        carNode.eulerAngles = SCNVector3(pitch, yaw, driftRoll)
        flameNode.isHidden = !usingBoost
        if usingBoost {
            flameNode.scale = SCNVector3(1, Float.random(in: 0.8...1.45), 1)
        }
        for w in wheelNodes { w.eulerAngles.x -= speed * dt * 0.6 }

        let camDist: Float = usingBoost ? 13.5 : 10.5
        let targetCamX = px + sin(yaw) * camDist
        let targetCamZ = pz + cos(yaw) * camDist
        let targetCamY = py + 4.8
        cameraNode.position.x += (targetCamX - cameraNode.position.x) * min(dt * 7, 1)
        cameraNode.position.y += (targetCamY - cameraNode.position.y) * min(dt * 7, 1)
        cameraNode.position.z += (targetCamZ - cameraNode.position.z) * min(dt * 7, 1)
        cameraNode.look(at: SCNVector3(px - sin(yaw) * 6, py + 1.0, pz - cos(yaw) * 6))

        hudTimer += TimeInterval(dt)
        if hudTimer >= 0.033 || earnedPoints > 0 {
            hudTimer = 0
            let snapX = px, snapZ = pz, snapYaw = yaw
            let mph = Int(abs(speed) * 2.6)
            DispatchQueue.main.async {
                self.playerX = snapX
                self.playerZ = snapZ
                self.playerYaw = snapYaw
                self.speedMPH = mph
                self.nitro = newNitro
                if earnedPoints > 0 {
                    self.score += earnedPoints
                }
                for (i, nx, nz) in updatedCoins where i < self.coins.count {
                    self.coins[i].x = nx
                    self.coins[i].z = nz
                }
            }
        }
    }
}

private struct MiniMapView: View {
    let mapHalfSize: Float
    let buildings: [MapBuilding]
    let ramps: [MapRamp]
    let coins: [MapCoin]
    let playerX: Float
    let playerZ: Float
    let playerYaw: Float

    var body: some View {
        Canvas { context, size in
            let w = size.width
            let h = size.height
            let scaleX = w / CGFloat(mapHalfSize * 2)
            let scaleY = h / CGFloat(mapHalfSize * 2)

            func mapPt(_ x: Float, _ z: Float) -> CGPoint {
                CGPoint(
                    x: (CGFloat(x) + CGFloat(mapHalfSize)) * scaleX,
                    y: (CGFloat(z) + CGFloat(mapHalfSize)) * scaleY
                )
            }

            for offset in stride(from: -120, through: 120, by: 40) {
                let p1 = mapPt(Float(offset), -mapHalfSize)
                let p2 = mapPt(Float(offset), mapHalfSize)
                var vPath = Path()
                vPath.move(to: p1); vPath.addLine(to: p2)
                context.stroke(vPath, with: .color(.cyan.opacity(0.3)), lineWidth: 2)

                let p3 = mapPt(-mapHalfSize, Float(offset))
                let p4 = mapPt(mapHalfSize, Float(offset))
                var hPath = Path()
                hPath.move(to: p3); hPath.addLine(to: p4)
                context.stroke(hPath, with: .color(.cyan.opacity(0.3)), lineWidth: 2)
            }

            for b in buildings {
                let center = mapPt(b.x, b.z)
                let rect = CGRect(
                    x: center.x - CGFloat(b.width) * scaleX / 2,
                    y: center.y - CGFloat(b.depth) * scaleY / 2,
                    width: CGFloat(b.width) * scaleX,
                    height: CGFloat(b.depth) * scaleY
                )
                context.fill(Path(rect), with: .color(b.color.opacity(0.45)))
            }

            for r in ramps {
                let pt = mapPt(r.x, r.z)
                let rect = CGRect(x: pt.x - 2.5, y: pt.y - 2.5, width: 5, height: 5)
                context.fill(Path(rect), with: .color(.orange))
            }

            for c in coins {
                let pt = mapPt(c.x, c.z)
                let dot = CGRect(x: pt.x - 2, y: pt.y - 2, width: 4, height: 4)
                context.fill(Path(ellipseIn: dot), with: .color(.yellow))
            }

            let p = mapPt(playerX, playerZ)
            var arrow = Path()
            let angle = CGFloat(-playerYaw) - .pi / 2
            let tip = CGPoint(x: p.x + cos(angle) * 7, y: p.y + sin(angle) * 7)
            let left = CGPoint(x: p.x + cos(angle + 2.4) * 5, y: p.y + sin(angle + 2.4) * 5)
            let right = CGPoint(x: p.x + cos(angle - 2.4) * 5, y: p.y + sin(angle - 2.4) * 5)
            arrow.move(to: tip); arrow.addLine(to: left); arrow.addLine(to: right); arrow.closeSubpath()
            context.fill(arrow, with: .color(.pink))
        }
        .frame(width: 126, height: 126)
        .background(Color.black.opacity(0.75))
        .clipShape(RoundedRectangle(cornerRadius: 16))
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .stroke(Color.cyan.opacity(0.8), lineWidth: 2)
        )
    }
}

struct TurboDrift3DView: View {
    @Environment(\.dismiss) private var dismiss
    @StateObject private var ctrl = TurboDriftController()

    @State private var left = false
    @State private var right = false
    @State private var gas = false
    @State private var drift = false
    @State private var boost = false

    var body: some View {
        ZStack {
            SceneKitContainer(scene: ctrl.scene, delegate: ctrl, pointOfView: ctrl.cameraNode)
                .ignoresSafeArea()

            VStack {
                HStack(alignment: .top) {
                    VStack(alignment: .leading, spacing: 6) {
                        Button { dismiss() } label: {
                            Label("HUB", systemImage: "chevron.left")
                                .font(.caption.bold())
                                .foregroundStyle(.white)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(.black.opacity(0.65), in: Capsule())
                        }
                        Text("SCORE \(ctrl.score)")
                            .font(.headline.monospaced().bold())
                            .foregroundStyle(.yellow)
                        Text("\(ctrl.speedMPH) MPH")
                            .font(.title2.monospaced().bold())
                            .foregroundStyle(.cyan)
                        VStack(alignment: .leading, spacing: 2) {
                            Text("NITRO")
                                .font(.caption2.bold())
                                .foregroundStyle(.white.opacity(0.7))
                            ProgressView(value: ctrl.nitro)
                                .tint(.pink)
                                .frame(width: 110)
                        }
                    }
                    .padding(10)
                    .background(.black.opacity(0.55), in: RoundedRectangle(cornerRadius: 14))

                    Spacer()

                    MiniMapView(
                        mapHalfSize: ctrl.mapHalfSize,
                        buildings: ctrl.buildings,
                        ramps: ctrl.ramps,
                        coins: ctrl.coins,
                        playerX: ctrl.playerX,
                        playerZ: ctrl.playerZ,
                        playerYaw: ctrl.playerYaw
                    )
                }
                .padding(.horizontal)
                .padding(.top, 8)

                if !ctrl.airtimeBanner.isEmpty {
                    Text(ctrl.airtimeBanner)
                        .font(.headline.bold())
                        .foregroundStyle(.yellow)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 6)
                        .background(.black.opacity(0.7), in: Capsule())
                        .transition(.scale)
                }

                Spacer()

                HStack(alignment: .bottom) {
                    HStack(spacing: 12) {
                        HoldButton(label: "LEFT", icon: "arrow.left", color: .cyan, isPressed: $left)
                        HoldButton(label: "RIGHT", icon: "arrow.right", color: .cyan, isPressed: $right)
                    }
                    Spacer()
                    HStack(spacing: 12) {
                        HoldButton(label: "DRIFT", icon: "wind", color: .orange, isPressed: $drift)
                        HoldButton(label: "NITRO", icon: "flame.fill", color: .pink, isPressed: $boost)
                        HoldButton(label: "GAS", icon: "arrow.up", color: .green, isPressed: $gas)
                    }
                }
                .padding(.horizontal)
                .padding(.bottom, 14)
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .onChange(of: left) { _, v in ctrl.steerLeft = v }
        .onChange(of: right) { _, v in ctrl.steerRight = v }
        .onChange(of: gas) { _, v in ctrl.accelerate = v }
        .onChange(of: drift) { _, v in ctrl.brakeDrift = v }
        .onChange(of: boost) { _, v in ctrl.boost = v }
        .onChange(of: ctrl.score) { _, newScore in
            ScoreStore.recordHighScore(newScore, forKey: "hs_turboDrift")
        }
    }
}

// MARK: - 2. STARBLAZER 3D (Space Tunnel Shooter)

final class StarblazerController: NSObject, ObservableObject, SCNSceneRendererDelegate, @unchecked Sendable {
    let scene = SCNScene()
    let cameraNode = SCNNode()
    private let shipNode = SCNNode()
    private var lasers: [SCNNode] = []
    private var enemies: [SCNNode] = []

    var targetX: Float = 0
    var targetY: Float = 0

    @Published var score = 0
    @Published var shields = 3
    @Published var gameOver = false

    private var lastTime: TimeInterval = 0
    private var fireCooldown: Float = 0
    private var spawnCooldown: Float = 0

    override init() {
        super.init()
        setupScene()
    }

    func reset() {
        lasers.forEach { $0.removeFromParentNode() }; lasers.removeAll()
        enemies.forEach { $0.removeFromParentNode() }; enemies.removeAll()
        targetX = 0; targetY = 0
        shipNode.position = SCNVector3(0, 0, 0)
        DispatchQueue.main.async {
            self.score = 0; self.shields = 3; self.gameOver = false
        }
    }

    private func setupScene() {
        scene.background.contents = UIColor(red: 0.02, green: 0.01, blue: 0.07, alpha: 1)

        let light = SCNNode()
        light.light = SCNLight()
        light.light?.type = .omni
        light.position = SCNVector3(0, 10, 10)
        scene.rootNode.addChildNode(light)

        let nose = SCNNode(geometry: SCNCone(topRadius: 0.05, bottomRadius: 0.55, height: 2.2))
        nose.geometry?.firstMaterial?.emission.contents = UIColor.cyan
        nose.eulerAngles.x = -.pi / 2
        shipNode.addChildNode(nose)

        let wings = SCNNode(geometry: SCNBox(width: 2.8, height: 0.12, length: 0.8, chamferRadius: 0.05))
        wings.geometry?.firstMaterial?.emission.contents = UIColor.systemPink
        wings.position = SCNVector3(0, 0, 0.4)
        shipNode.addChildNode(wings)

        scene.rootNode.addChildNode(shipNode)

        for _ in 0..<80 {
            let star = SCNNode(geometry: SCNSphere(radius: 0.08))
            star.geometry?.firstMaterial?.emission.contents = UIColor.white
            star.position = SCNVector3(Float.random(in: -22...22), Float.random(in: -14...14), Float.random(in: -90...5))
            scene.rootNode.addChildNode(star)
        }

        cameraNode.camera = SCNCamera()
        cameraNode.position = SCNVector3(0, 2.2, 8.5)
        cameraNode.look(at: SCNVector3(0, 0, -15))
        scene.rootNode.addChildNode(cameraNode)
    }

    nonisolated func renderer(_ renderer: SCNSceneRenderer, updateAtTime time: TimeInterval) {
        if lastTime == 0 { lastTime = time; return }
        let dt = Float(min(time - lastTime, 0.05))
        lastTime = time
        if gameOver { return }

        shipNode.position.x += (targetX - shipNode.position.x) * min(dt * 10, 1)
        shipNode.position.y += (targetY - shipNode.position.y) * min(dt * 10, 1)
        shipNode.eulerAngles.z = -(targetX - shipNode.position.x) * 0.28

        fireCooldown -= dt
        if fireCooldown <= 0 {
            fireCooldown = 0.18
            let bolt = SCNNode(geometry: SCNCylinder(radius: 0.08, height: 1.4))
            bolt.geometry?.firstMaterial?.emission.contents = UIColor.cyan
            bolt.eulerAngles.x = .pi / 2
            bolt.position = SCNVector3(shipNode.position.x, shipNode.position.y, -1.5)
            scene.rootNode.addChildNode(bolt)
            lasers.append(bolt)
        }

        spawnCooldown -= dt
        if spawnCooldown <= 0 {
            spawnCooldown = max(0.28, 0.72 - Float(score) * 0.0002)
            let enemy = SCNNode(geometry: SCNBox(width: 1.4, height: 1.4, length: 1.4, chamferRadius: 0.25))
            enemy.geometry?.firstMaterial?.diffuse.contents = UIColor.systemPink
            enemy.geometry?.firstMaterial?.emission.contents = UIColor.systemOrange.withAlphaComponent(0.6)
            enemy.position = SCNVector3(Float.random(in: -5.5...5.5), Float.random(in: -3.2...3.2), -75)
            enemy.runAction(.repeatForever(.rotateBy(x: 2, y: 3, z: 1, duration: 1.2)))
            scene.rootNode.addChildNode(enemy)
            enemies.append(enemy)
        }

        for i in stride(from: lasers.count - 1, through: 0, by: -1) {
            let l = lasers[i]
            l.position.z -= 70 * dt
            if l.position.z < -85 {
                l.removeFromParentNode()
                lasers.remove(at: i)
            }
        }

        var gained = 0
        var hitPlayer = false
        for i in stride(from: enemies.count - 1, through: 0, by: -1) {
            let e = enemies[i]
            e.position.z += 36 * dt

            var destroyed = false
            for j in stride(from: lasers.count - 1, through: 0, by: -1) {
                let l = lasers[j]
                if hypot(l.position.x - e.position.x, l.position.y - e.position.y) < 1.25 &&
                    abs(l.position.z - e.position.z) < 2.2 {
                    l.removeFromParentNode(); lasers.remove(at: j)
                    e.removeFromParentNode(); enemies.remove(at: i)
                    gained += 50
                    destroyed = true
                    break
                }
            }
            if destroyed { continue }

            if hypot(shipNode.position.x - e.position.x, shipNode.position.y - e.position.y) < 1.4 &&
                abs(e.position.z) < 1.5 {
                e.removeFromParentNode(); enemies.remove(at: i)
                hitPlayer = true
                continue
            }

            if e.position.z > 8 {
                e.removeFromParentNode()
                enemies.remove(at: i)
            }
        }

        if gained > 0 || hitPlayer {
            DispatchQueue.main.async {
                self.score += gained
                if hitPlayer {
                    self.shields -= 1
                    if self.shields <= 0 { self.gameOver = true }
                }
            }
        }
    }
}

struct Starblazer3DView: View {
    @Environment(\.dismiss) private var dismiss
    @StateObject private var ctrl = StarblazerController()

    var body: some View {
        GeometryReader { geo in
            ZStack {
                SceneKitContainer(scene: ctrl.scene, delegate: ctrl, pointOfView: ctrl.cameraNode)
                    .ignoresSafeArea()
                    .gesture(
                        DragGesture(minimumDistance: 0)
                            .onChanged { val in
                                let w = max(geo.size.width, 1)
                                let h = max(geo.size.height, 1)
                                let nx = Float((val.location.x / w - 0.5) * 11.0)
                                let ny = Float((0.5 - val.location.y / h) * 6.5)
                                ctrl.targetX = max(min(nx, 5.5), -5.5)
                                ctrl.targetY = max(min(ny, 3.2), -3.2)
                            }
                    )

                VStack {
                    HStack {
                        Button { dismiss() } label: {
                            Label("HUB", systemImage: "chevron.left")
                                .font(.caption.bold())
                                .foregroundStyle(.white)
                                .padding(.horizontal, 12).padding(.vertical, 8)
                                .background(.black.opacity(0.65), in: Capsule())
                        }
                        Spacer()
                        Text("SCORE \(ctrl.score)")
                            .font(.headline.monospaced().bold())
                            .foregroundStyle(.cyan)
                        Spacer()
                        HStack(spacing: 4) {
                            ForEach(0..<max(ctrl.shields, 0), id: \.self) { _ in
                                Image(systemName: "shield.fill").foregroundStyle(.pink)
                            }
                        }
                    }
                    .padding()
                    Spacer()
                    Text("DRAG ANYWHERE TO FLY • AUTO-FIRE ACTIVE")
                        .font(.caption2.bold())
                        .foregroundStyle(.white.opacity(0.6))
                        .padding(.bottom, 16)
                }

                if ctrl.gameOver {
                    VStack(spacing: 14) {
                        Text("SHIP DESTROYED").font(.title.bold()).foregroundStyle(.pink)
                        Text("SCORE: \(ctrl.score)").font(.title3.monospaced()).foregroundStyle(.white)
                        Button("PLAY AGAIN") { ctrl.reset() }
                            .buttonStyle(.borderedProminent).tint(.cyan)
                    }
                    .padding(28)
                    .background(.black.opacity(0.85), in: RoundedRectangle(cornerRadius: 20))
                }
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .onChange(of: ctrl.score) { _, newScore in
            ScoreStore.recordHighScore(newScore, forKey: "hs_starblazer")
        }
    }
}

// MARK: - 3. NEON RUNNER 3D (3-Lane Endless Dash)

final class NeonRunnerController: NSObject, ObservableObject, SCNSceneRendererDelegate, @unchecked Sendable {
    let scene = SCNScene()
    let cameraNode = SCNNode()
    private let playerNode = SCNNode()
    private var obstacles: [SCNNode] = []

    private var lane: Int = 0
    private var py: Float = 0.6
    private var vy: Float = 0
    private var speed: Float = 30
    private var lastTime: TimeInterval = 0
    private var spawnTimer: Float = 0

    @Published var score = 0
    @Published var gameOver = false

    override init() {
        super.init()
        setupScene()
    }

    func moveLane(_ delta: Int) {
        lane = max(-1, min(1, lane + delta))
    }

    func jump() {
        if py <= 0.65 { vy = 15.5 }
    }

    func reset() {
        obstacles.forEach { $0.removeFromParentNode() }; obstacles.removeAll()
        lane = 0; py = 0.6; vy = 0; speed = 30
        DispatchQueue.main.async { self.score = 0; self.gameOver = false }
    }

    private func setupScene() {
        scene.background.contents = UIColor(red: 0.02, green: 0.07, blue: 0.06, alpha: 1)

        let light = SCNNode()
        light.light = SCNLight()
        light.light?.type = .directional
        light.eulerAngles = SCNVector3(-Float.pi / 3, 0.3, 0)
        scene.rootNode.addChildNode(light)

        let track = SCNNode(geometry: SCNBox(width: 9, height: 0.4, length: 160, chamferRadius: 0))
        track.geometry?.firstMaterial?.diffuse.contents = UIColor(red: 0.08, green: 0.12, blue: 0.14, alpha: 1)
        track.position = SCNVector3(0, -0.2, -65)
        scene.rootNode.addChildNode(track)

        for lx: Float in [-4.4, -1.5, 1.5, 4.4] {
            let line = SCNNode(geometry: SCNBox(width: 0.12, height: 0.42, length: 160, chamferRadius: 0))
            line.geometry?.firstMaterial?.emission.contents = UIColor.systemGreen
            line.position = SCNVector3(lx, -0.18, -65)
            scene.rootNode.addChildNode(line)
        }

        let pGeo = SCNBox(width: 1.1, height: 1.1, length: 1.1, chamferRadius: 0.2)
        pGeo.firstMaterial?.emission.contents = UIColor.cyan
        playerNode.geometry = pGeo
        playerNode.position = SCNVector3(0, 0.6, 0)
        scene.rootNode.addChildNode(playerNode)

        cameraNode.camera = SCNCamera()
        cameraNode.position = SCNVector3(0, 5.2, 9.5)
        cameraNode.look(at: SCNVector3(0, 1, -12))
        scene.rootNode.addChildNode(cameraNode)
    }

    nonisolated func renderer(_ renderer: SCNSceneRenderer, updateAtTime time: TimeInterval) {
        if lastTime == 0 { lastTime = time; return }
        let dt = Float(min(time - lastTime, 0.05))
        lastTime = time
        if gameOver { return }

        speed = min(speed + dt * 0.65, 62)

        let targetX = Float(lane) * 2.9
        playerNode.position.x += (targetX - playerNode.position.x) * min(dt * 14, 1)

        if py > 0.6 || vy > 0 {
            py += vy * dt
            vy -= 36 * dt
            if py < 0.6 { py = 0.6; vy = 0 }
        }
        playerNode.position.y = py
        playerNode.eulerAngles.x -= speed * dt * 0.2

        spawnTimer -= dt
        if spawnTimer <= 0 {
            spawnTimer = max(0.38, 0.95 - (speed - 30) * 0.015)
            let obsLane = Int.random(in: -1...1)
            let isLowBarrier = Bool.random()
            let h: CGFloat = isLowBarrier ? 1.1 : 3.2
            let obs = SCNNode(geometry: SCNBox(width: 2.2, height: h, length: 1.2, chamferRadius: 0.15))
            obs.geometry?.firstMaterial?.emission.contents = isLowBarrier ? UIColor.systemYellow : UIColor.systemPink
            obs.position = SCNVector3(Float(obsLane) * 2.9, Float(h / 2), -90)
            obs.name = isLowBarrier ? "low" : "tall"
            scene.rootNode.addChildNode(obs)
            obstacles.append(obs)
        }

        var passed = 0
        var crashed = false
        for i in stride(from: obstacles.count - 1, through: 0, by: -1) {
            let o = obstacles[i]
            o.position.z += speed * dt
            let obsHeight: Float = (o.name == "low") ? 1.15 : 3.2

            if abs(o.position.z) < 1.0 && abs(o.position.x - playerNode.position.x) < 1.4 && (py - 0.5) < obsHeight {
                crashed = true
            }
            if o.position.z > 8 {
                o.removeFromParentNode()
                obstacles.remove(at: i)
                passed += 10
            }
        }

        if passed > 0 || crashed {
            DispatchQueue.main.async {
                self.score += passed
                if crashed { self.gameOver = true }
            }
        }
    }
}

struct NeonRunner3DView: View {
    @Environment(\.dismiss) private var dismiss
    @StateObject private var ctrl = NeonRunnerController()

    var body: some View {
        ZStack {
            SceneKitContainer(scene: ctrl.scene, delegate: ctrl, pointOfView: ctrl.cameraNode)
                .ignoresSafeArea()

            VStack {
                HStack {
                    Button { dismiss() } label: {
                        Label("HUB", systemImage: "chevron.left")
                            .font(.caption.bold())
                            .foregroundStyle(.white)
                            .padding(.horizontal, 12).padding(.vertical, 8)
                            .background(.black.opacity(0.65), in: Capsule())
                    }
                    Spacer()
                    Text("SCORE \(ctrl.score)")
                        .font(.headline.monospaced().bold())
                        .foregroundStyle(.green)
                }
                .padding()
                Spacer()

                HStack(spacing: 18) {
                    Button { ctrl.moveLane(-1) } label: {
                        Image(systemName: "arrow.left").font(.title.bold())
                            .frame(width: 84, height: 64)
                            .background(.black.opacity(0.6), in: RoundedRectangle(cornerRadius: 16))
                    }
                    Button { ctrl.jump() } label: {
                        Text("JUMP").font(.headline.bold())
                            .frame(width: 110, height: 64)
                            .background(.green.opacity(0.75), in: RoundedRectangle(cornerRadius: 16))
                    }
                    Button { ctrl.moveLane(1) } label: {
                        Image(systemName: "arrow.right").font(.title.bold())
                            .frame(width: 84, height: 64)
                            .background(.black.opacity(0.6), in: RoundedRectangle(cornerRadius: 16))
                    }
                }
                .foregroundStyle(.white)
                .padding(.bottom, 18)
            }

            if ctrl.gameOver {
                VStack(spacing: 14) {
                    Text("CRASHED").font(.title.bold()).foregroundStyle(.pink)
                    Text("SCORE: \(ctrl.score)").font(.title3.monospaced()).foregroundStyle(.white)
                    Button("RETRY") { ctrl.reset() }
                        .buttonStyle(.borderedProminent).tint(.green)
                }
                .padding(28)
                .background(.black.opacity(0.85), in: RoundedRectangle(cornerRadius: 20))
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .onChange(of: ctrl.score) { _, newScore in
            ScoreStore.recordHighScore(newScore, forKey: "hs_neonRunner")
        }
    }
}

// MARK: - 4. CYBER STACK 3D (3D Precision Tower Builder)

final class CyberStackController: NSObject, ObservableObject, SCNSceneRendererDelegate, @unchecked Sendable {
    let scene = SCNScene()
    let cameraNode = SCNNode()

    private var stackNodes: [SCNNode] = []
    private var activeNode: SCNNode?
    private var currentWidth: Float = 4.0
    private var currentDepth: Float = 4.0
    private var topX: Float = 0
    private var topZ: Float = 0
    private var moveAlongX = true
    private var direction: Float = 1
    private var level: Int = 1
    private var lastTime: TimeInterval = 0

    @Published var score = 0
    @Published var gameOver = false

    override init() {
        super.init()
        setupScene()
    }

    func reset() {
        stackNodes.forEach { $0.removeFromParentNode() }; stackNodes.removeAll()
        activeNode?.removeFromParentNode(); activeNode = nil
        currentWidth = 4.0; currentDepth = 4.0; topX = 0; topZ = 0; level = 1; moveAlongX = true
        DispatchQueue.main.async { self.score = 0; self.gameOver = false }
        spawnBaseAndNext()
    }

    private func setupScene() {
        scene.background.contents = UIColor(red: 0.06, green: 0.03, blue: 0.10, alpha: 1)

        let light = SCNNode()
        light.light = SCNLight()
        light.light?.type = .directional
        light.eulerAngles = SCNVector3(-Float.pi / 3, Float.pi / 4, 0)
        scene.rootNode.addChildNode(light)

        cameraNode.camera = SCNCamera()
        cameraNode.position = SCNVector3(8, 8, 8)
        cameraNode.look(at: SCNVector3(0, 1, 0))
        scene.rootNode.addChildNode(cameraNode)

        spawnBaseAndNext()
    }

    private func colorForLevel(_ lvl: Int) -> UIColor {
        UIColor(hue: CGFloat((lvl * 18) % 360) / 360.0, saturation: 0.85, brightness: 0.95, alpha: 1)
    }

    private func spawnBaseAndNext() {
        let base = SCNNode(geometry: SCNBox(width: 4, height: 1.0, length: 4, chamferRadius: 0.06))
        base.geometry?.firstMaterial?.diffuse.contents = colorForLevel(0)
        base.position = SCNVector3(0, 0, 0)
        scene.rootNode.addChildNode(base)
        stackNodes.append(base)
        spawnNextSlab()
    }

    private func spawnNextSlab() {
        let slab = SCNNode(geometry: SCNBox(width: CGFloat(currentWidth), height: 0.65, length: CGFloat(currentDepth), chamferRadius: 0.05))
        let col = colorForLevel(level)
        slab.geometry?.firstMaterial?.diffuse.contents = col
        slab.geometry?.firstMaterial?.emission.contents = col.withAlphaComponent(0.3)

        let y = Float(level) * 0.65 + 0.18
        slab.position = SCNVector3(moveAlongX ? -5.5 : topX, y, moveAlongX ? topZ : -5.5)
        direction = 1
        scene.rootNode.addChildNode(slab)
        activeNode = slab
    }

    func dropSlab() {
        guard !gameOver, let slab = activeNode else { return }

        if moveAlongX {
            let delta = slab.position.x - topX
            let overlap = currentWidth - abs(delta)
            if overlap <= 0.12 {
                DispatchQueue.main.async { self.gameOver = true }
                return
            }
            if abs(delta) > 0.15 {
                currentWidth = overlap
                topX += delta / 2
            }
        } else {
            let delta = slab.position.z - topZ
            let overlap = currentDepth - abs(delta)
            if overlap <= 0.12 {
                DispatchQueue.main.async { self.gameOver = true }
                return
            }
            if abs(delta) > 0.15 {
                currentDepth = overlap
                topZ += delta / 2
            }
        }

        let y = slab.position.y
        slab.removeFromParentNode()
        let locked = SCNNode(geometry: SCNBox(width: CGFloat(currentWidth), height: 0.65, length: CGFloat(currentDepth), chamferRadius: 0.05))
        let col = colorForLevel(level)
        locked.geometry?.firstMaterial?.diffuse.contents = col
        locked.geometry?.firstMaterial?.emission.contents = col.withAlphaComponent(0.25)
        locked.position = SCNVector3(topX, y, topZ)
        scene.rootNode.addChildNode(locked)
        stackNodes.append(locked)

        level += 1
        moveAlongX.toggle()
        DispatchQueue.main.async { self.score += 1 }
        spawnNextSlab()
    }

    nonisolated func renderer(_ renderer: SCNSceneRenderer, updateAtTime time: TimeInterval) {
        if lastTime == 0 { lastTime = time; return }
        let dt = Float(min(time - lastTime, 0.05))
        lastTime = time
        if gameOver { return }

        if let slab = activeNode {
            let speed = min(6.5 + Float(level) * 0.22, 13.5)
            if moveAlongX {
                slab.position.x += direction * speed * dt
                if slab.position.x > 5.5 { direction = -1 }
                if slab.position.x < -5.5 { direction = 1 }
            } else {
                slab.position.z += direction * speed * dt
                if slab.position.z > 5.5 { direction = -1 }
                if slab.position.z < -5.5 { direction = 1 }
            }
        }

        let targetY = Float(level) * 0.65 + 7.2
        cameraNode.position.y += (targetY - cameraNode.position.y) * min(dt * 4, 1)
        cameraNode.look(at: SCNVector3(topX, Float(level) * 0.65, topZ))
    }
}

struct CyberStack3DView: View {
    @Environment(\.dismiss) private var dismiss
    @StateObject private var ctrl = CyberStackController()

    var body: some View {
        ZStack {
            SceneKitContainer(scene: ctrl.scene, delegate: ctrl, pointOfView: ctrl.cameraNode)
                .ignoresSafeArea()
                .contentShape(Rectangle())
                .onTapGesture { ctrl.dropSlab() }

            VStack {
                HStack {
                    Button { dismiss() } label: {
                        Label("HUB", systemImage: "chevron.left")
                            .font(.caption.bold())
                            .foregroundStyle(.white)
                            .padding(.horizontal, 12).padding(.vertical, 8)
                            .background(.black.opacity(0.65), in: Capsule())
                    }
                    Spacer()
                    Text("FLOOR \(ctrl.score)")
                        .font(.title2.monospaced().bold())
                        .foregroundStyle(.orange)
                }
                .padding()
                Spacer()
                Text("TAP ANYWHERE TO DROP SLAB")
                    .font(.caption.bold())
                    .foregroundStyle(.white.opacity(0.7))
                    .padding(.bottom, 22)
            }

            if ctrl.gameOver {
                VStack(spacing: 14) {
                    Text("TOWER COLLAPSED").font(.title2.bold()).foregroundStyle(.orange)
                    Text("FLOORS: \(ctrl.score)").font(.title3.monospaced()).foregroundStyle(.white)
                    Button("PLAY AGAIN") { ctrl.reset() }
                        .buttonStyle(.borderedProminent).tint(.orange)
                }
                .padding(28)
                .background(.black.opacity(0.85), in: RoundedRectangle(cornerRadius: 20))
            }
        }
        .toolbar(.hidden, for: .navigationBar)
        .onChange(of: ctrl.score) { _, newScore in
            ScoreStore.recordHighScore(newScore, forKey: "hs_cyberStack")
        }
    }
}
