import RoomPlan
import ARKit
import SceneKit
import CoreImage
import Combine

/// One video frame plus where the camera was when it was taken.
struct Keyframe {
    let pixels: [UInt8]                 // RGBA, top row first
    let width: Int, height: Int
    let transform: simd_float4x4        // camera -> world
    let fx, fy, cx, cy: Float
    var position: SIMD3<Float> {
        let c = transform.columns.3
        return SIMD3(c.x, c.y, c.z)
    }
}

@MainActor
final class Scanner: NSObject, ObservableObject, RoomCaptureViewDelegate {
    @Published var scene: SCNScene?
    @Published var status = "Point at a wall and tap Start"
    @Published var isScanning = false
    @Published var isBusy = false
    @Published var roomCount = 0
    @Published var warning: String?
    private var lastTime: TimeInterval = 0
    private var lastPosition: SIMD3<Float>?
    private var stale = 0
    private let hint = "1 finger: look · 2 fingers: walk"

    private var house = SCNScene()
    private var start0 = SIMD3<Float>.zero
    private let saveURL = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("house.scn")
    var hasSaved: Bool { FileManager.default.fileExists(atPath: saveURL.path) }
    // Rooms only line up if AR tracking carries on between scans (iOS 17+)
    var canAddRoom: Bool {
        if #available(iOS 17.0, *) { return true }
        return roomCount == 0
    }

    let captureView = RoomCaptureView(frame: .zero)
    private var frames: [Keyframe] = []
    private var timer: Timer?
    private let ciContext = CIContext()

    override init() {
        super.init()
        captureView.delegate = self
        NotificationCenter.default.addObserver(self, selector: #selector(interrupted),
            name: UIApplication.didEnterBackgroundNotification, object: nil)
    }
    // RoomCaptureViewDelegate requires NSCoding
    nonisolated required init?(coder: NSCoder) { return nil }
    nonisolated func encode(with coder: NSCoder) {}

    func start() {
        frames = []
        isScanning = true
        status = "Move slowly and face every wall"
        captureView.captureSession.run(configuration: RoomCaptureSession.Configuration())
        if timer != nil { return }
        timer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
            Task { @MainActor in self?.tick() }
        }
    }

    func stop() {
        isScanning = false
        isBusy = true
        status = "Processing room…"
        if #available(iOS 17.0, *) {
            captureView.captureSession.stop(pauseARSession: false)
        } else {
            captureView.captureSession.stop()
        }
    }

    private func grabFrame() {
        guard isScanning,
              let frame = captureView.captureSession.arSession.currentFrame,
              case .normal = frame.camera.trackingState else { return }
        let t = frame.camera.transform
        if let last = frames.last {
            let moved = simd_distance(last.position, SIMD3(t.columns.3.x, t.columns.3.y, t.columns.3.z))
            let a = last.transform.columns.2, b = t.columns.2
            let turned = simd_dot(a, b) < cos(Float.pi / 12)   // 15 degrees
            if moved < 0.25 && !turned { return }
        }

        let image = CIImage(cvPixelBuffer: frame.capturedImage)
        let s = 640 / image.extent.width
        let small = image.transformed(by: CGAffineTransform(scaleX: s, y: s))
        let w = 640, h = Int(image.extent.height * s)
        var pixels = [UInt8](repeating: 0, count: w * h * 4)
        ciContext.render(small, toBitmap: &pixels, rowBytes: w * 4,
                         bounds: CGRect(x: 0, y: 0, width: w, height: h),
                         format: .RGBA8, colorSpace: CGColorSpace(name: CGColorSpace.sRGB))
        let k = frame.camera.intrinsics, f = Float(s)
        frames.append(Keyframe(pixels: pixels, width: w, height: h, transform: t,
                               fx: k[0][0] * f, fy: k[1][1] * f,
                               cx: k[2][0] * f, cy: k[2][1] * f))
        if frames.count > 150 { dropMostRedundantFrame() }
    }

    // Remove the frame whose viewpoint is most nearly duplicated by a later one
    private func dropMostRedundantFrame() {
        var best = Float.greatestFiniteMagnitude, index = 0
        for i in frames.indices {
            for j in (i + 1)..<frames.count {
                let turn = 1 - simd_dot(frames[i].transform.columns.2, frames[j].transform.columns.2)
                let gap = simd_distance(frames[i].position, frames[j].position) + 2 * turn
                if gap < best { best = gap; index = i }
            }
        }
        frames.remove(at: index)
    }

    // Runs from the first scan until the house is finished
    private func tick() {
        guard let frame = captureView.captureSession.arSession.currentFrame else { return }
        let c = frame.camera.transform.columns.3
        let position = SIMD3<Float>(c.x, c.y, c.z)
        stale = frame.timestamp == lastTime ? stale + 1 : 0
        var lost = stale > 8    // no new camera frames for about 2 s
        switch frame.camera.trackingState {
        case .notAvailable, .limited(.relocalizing): lost = true
        default: break
        }
        if stale == 0, let p = lastPosition, simd_distance(p, position) > 1.5 { lost = true }
        lastTime = frame.timestamp
        lastPosition = position
        if lost { interrupted() }
        grabFrame()
    }

    @objc private func interrupted() {
        if roomCount > 0 && canAddRoom {
            warning = "Tracking was interrupted. The next room may not line up."
        }
    }

    private func stopMonitor() {
        timer?.invalidate()
        timer = nil
        lastPosition = nil
        warning = nil
    }

    func captureView(shouldPresent roomDataForProcessing: CapturedRoomData, error: Error?) -> Bool {
        isScanning = false
        isBusy = true
        status = "Processing room…"
        return true
    }

    func captureView(didPresent processedResult: CapturedRoom, error: Error?) {
        isScanning = false
        guard error == nil, !processedResult.walls.isEmpty, !frames.isEmpty else {
            isBusy = false
            status = "Scan failed. Try again."
            return
        }
        status = "Painting room. Stay where you are…"
        let captured = frames
        DispatchQueue.global(qos: .userInitiated).async {
            let result = TextureBaker.node(room: processedResult, frames: captured)
            DispatchQueue.main.async { self.add(result, first: captured[0].position) }
        }
    }

    private func add(_ result: (node: SCNNode, floorY: Float), first: SIMD3<Float>) {
        if roomCount == 0 { start0 = SIMD3(first.x, result.floorY + 1.5, first.z) }
        house.rootNode.addChildNode(result.node)
        roomCount += 1
        frames = []
        isBusy = false
        status = canAddRoom ? "Walk to the next room, then scan, or finish" : "Room ready"
    }

    func finishHouse() {
        stopMonitor()
        captureView.captureSession.arSession.pause()
        house.background.contents = UIColor.black
        let camera = SCNNode()
        camera.name = "camera"
        camera.camera = SCNCamera()
        camera.camera?.fieldOfView = 75
        camera.camera?.zNear = 0.05
        camera.simdPosition = start0
        house.rootNode.addChildNode(camera)
        isBusy = true
        status = "Saving house…"
        let finished = house, url = saveURL
        DispatchQueue.global(qos: .userInitiated).async {
            let saved = finished.write(to: url, options: nil, delegate: nil, progressHandler: nil)
            DispatchQueue.main.async {
                self.isBusy = false
                self.status = saved ? self.hint : "Not saved! This house is lost if you tap New scan."
                self.scene = finished
            }
        }
    }

    func loadSaved() {
        stopMonitor()
        captureView.captureSession.arSession.pause()
        scene = try? SCNScene(url: saveURL)
        if scene != nil { status = hint }
        if scene == nil { status = "Could not open the saved house" }
    }

    func reset() {
        stopMonitor()
        house = SCNScene()
        roomCount = 0
        scene = nil
        status = "Point at a wall and tap Start"
    }
}
