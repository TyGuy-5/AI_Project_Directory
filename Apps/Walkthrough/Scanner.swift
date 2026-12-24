import Foundation
import RoomPlan
import ARKit
import SceneKit
import CoreImage
import UIKit
import Combine

private struct UncheckedBox<T>: @unchecked Sendable {
    let value: T
}

enum TrackingHealth: Equatable {
    case good
    case limited(String)
    case lost(String)

    var label: String {
        switch self {
        case .good: return "Tracking Ready"
        case .limited(let msg): return msg
        case .lost(let msg): return msg
        }
    }
}

struct ScannedRoomEntry: Identifiable {
    let id = UUID()
    let room: CapturedRoom
    let startPosition: SIMD3<Float>
    let frameURLs: [URL]
    let displayName: String
}

@MainActor
final class HouseScanner: NSObject, ObservableObject {
    @Published var isScanning = false
    @Published var isFinalizingRoom = false
    @Published var isBuildingHouse = false
    @Published var buildProgress: Double = 0
    @Published var buildStage: String = ""
    @Published var status = "Point at a wall and tap Start Room"
    @Published var trackingHealth: TrackingHealth = .good
    @Published var warning: String?
    @Published var scannedRooms: [ScannedRoomEntry] = []
    @Published var liveFrameCount = 0

    let captureView: RoomCaptureView

    private let arSession = ARSession()
    private let ciContext = CIContext(options: [.useSoftwareRenderer: false])
    private let captureQueue = DispatchQueue(label: "com.housescan.keyframe", qos: .utility)

    private var timer: Timer?
    private var sessionTempDir: URL
    private var currentRoomFrames: [KeyframeRecord] = []
    private var allFramesByRoom: [UUID: [KeyframeRecord]] = [:]
    private var currentRoomStartPos: SIMD3<Float>?
    private var isEncodingFrame = false
    private var frameIndex = 0

    // Tracking continuity & motion-blur guards
    private var lastTimestamp: TimeInterval = 0
    private var lastCameraPosition: SIMD3<Float>?
    private var staleTicks = 0
    private var hasStartedAROnce = false

    private let maxFramesPerRoom = 120
    private let targetFrameWidth = 640

    override init() {
        self.captureView = RoomCaptureView(frame: .zero, arSession: arSession)
        self.sessionTempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("HouseScanSession-\(UUID().uuidString)", isDirectory: true)
        super.init()

        try? FileManager.default.createDirectory(at: sessionTempDir, withIntermediateDirectories: true)
        captureView.delegate = self

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleBackground),
            name: UIApplication.didEnterBackgroundNotification,
            object: nil
        )
    }

    deinit {
        timer?.invalidate()
        NotificationCenter.default.removeObserver(self)
        let dir = sessionTempDir
        try? FileManager.default.removeItem(at: dir)
    }

    // Required by RoomCaptureViewDelegate : NSCoding
    nonisolated required init?(coder: NSCoder) { nil }
    nonisolated func encode(with coder: NSCoder) {}

    // MARK: - Session Control

    /// Starts or resets the live AR camera feed when entering the scan screen.
    func prepareCamera(resetTracking: Bool) {
        if resetTracking || !hasStartedAROnce {
            let config = ARWorldTrackingConfiguration()
            config.planeDetection = [.horizontal, .vertical]
            let options: ARSession.RunOptions = resetTracking ? [.resetTracking, .removeExistingAnchors] : []
            arSession.run(config, options: options)
            hasStartedAROnce = true
        }
        startMonitorTimer()
    }

    func pauseCamera() {
        stopMonitorTimer()
        if isScanning {
            captureView.captureSession.stop(pauseARSession: true)
            isScanning = false
        } else {
            arSession.pause()
        }
    }

    func startRoom() {
        guard !isScanning, !isFinalizingRoom, !isBuildingHouse else { return }
        currentRoomFrames = []
        currentRoomStartPos = nil
        liveFrameCount = 0
        isScanning = true
        status = "Pan slowly across walls, doorways, and floor"

        var config = RoomCaptureSession.Configuration()
        config.isCoachingEnabled = true
        captureView.captureSession.run(configuration: config)
        startMonitorTimer()
    }

    func finishRoom() {
        guard isScanning else { return }
        isScanning = false
        isFinalizingRoom = true
        status = "Finalizing room layout…"
        // Keep ARSession running so the next room stays in the exact same coordinate space
        captureView.captureSession.stop(pauseARSession: false)
    }

    func undoLastRoom() {
        guard !isScanning, !isFinalizingRoom, !isBuildingHouse,
              let removed = scannedRooms.popLast() else { return }
        allFramesByRoom.removeValue(forKey: removed.id)
        for url in removed.frameURLs {
            try? FileManager.default.removeItem(at: url)
        }
        status = scannedRooms.isEmpty
            ? "Point at a wall and tap Start Room"
            : "\(scannedRooms.count) room(s) ready — walk to the next room or Build House"
    }

    func resetSession() {
        stopMonitorTimer()
        if isScanning {
            captureView.captureSession.stop(pauseARSession: true)
        }
        isScanning = false
        isFinalizingRoom = false
        isBuildingHouse = false
        buildProgress = 0
        buildStage = ""
        warning = nil
        scannedRooms = []
        currentRoomFrames = []
        allFramesByRoom = [:]
        liveFrameCount = 0
        lastCameraPosition = nil
        lastTimestamp = 0
        staleTicks = 0

        try? FileManager.default.removeItem(at: sessionTempDir)
        sessionTempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("HouseScanSession-\(UUID().uuidString)", isDirectory: true)
        try? FileManager.default.createDirectory(at: sessionTempDir, withIntermediateDirectories: true)

        status = "Point at a wall and tap Start Room"
        prepareCamera(resetTracking: true)
    }

    // MARK: - Final Merge & Texture Bake

    func buildHouse(
        name: String,
        store: HouseStore
    ) async -> HouseMetadata? {
        guard !scannedRooms.isEmpty, !isScanning, !isFinalizingRoom, !isBuildingHouse else { return nil }

        isBuildingHouse = true
        buildProgress = 0.05
        buildStage = "Merging rooms into one floorplan…"
        stopMonitorTimer()
        arSession.pause()

        let rooms = scannedRooms.map(\.room)
        let roomStarts = scannedRooms.map { ($0.displayName, $0.startPosition) }
        let allRecords = scannedRooms.flatMap { allFramesByRoom[$0.id] ?? [] }
        let houseID = UUID()
        let folderURL = store.folderURL(for: houseID)
        let scnURL = store.sceneURL(for: houseID)
        let usdzURL = store.usdzURL(for: houseID)

        do {
            try FileManager.default.createDirectory(at: folderURL, withIntermediateDirectories: true)

            // 1. Merge rooms with StructureBuilder (deduplicates shared walls & aligns openings)
            let mergedData: HouseGeometry
            var mergedStructure: CapturedStructure? = nil

            if rooms.count > 1 {
                do {
                    let builder = StructureBuilder(options: [.beautifyObjects])
                    let structure = try await builder.capturedStructure(from: rooms)
                    mergedStructure = structure
                    mergedData = HouseGeometry(structure: structure)
                } catch {
                    // Graceful fallback if AR drift prevented automatic structure merging
                    mergedData = HouseGeometry(combiningRooms: rooms)
                }
            } else {
                mergedData = HouseGeometry(room: rooms[0])
            }

            // Optional USDZ export for AirDrop / QuickLook / Blender
            if let structure = mergedStructure {
                try? structure.export(to: usdzURL)
            } else {
                try? rooms[0].export(to: usdzURL)
            }

            let progressUpdate: @Sendable (Double, String) -> Void = { [weak self] pct, stage in
                Task { @MainActor [weak self] in
                    self?.buildProgress = pct
                    self?.buildStage = stage
                }
            }

            // 2. Bake textures & write SceneKit file off the main thread
            let houseName = name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? "House Scan (\(rooms.count) \(rooms.count == 1 ? "room" : "rooms"))"
                : name

            let meta = try await Task.detached(priority: .userInitiated) { () throws -> HouseMetadata in
                let baked = try TextureBaker.bakeAndSave(
                    id: houseID,
                    name: houseName,
                    roomCount: rooms.count,
                    geometry: mergedData,
                    roomStarts: roomStarts,
                    frameRecords: allRecords,
                    sceneOutputURL: scnURL,
                    onProgress: progressUpdate
                )
                return baked
            }.value

            try store.saveMetadata(meta)
            isBuildingHouse = false
            buildProgress = 1.0
            buildStage = "Done"
            return meta
        } catch {
            isBuildingHouse = false
            warning = "Build failed: \(error.localizedDescription)"
            prepareCamera(resetTracking: false)
            return nil
        }
    }

    // MARK: - Monitoring & Keyframe Capture

    private func startMonitorTimer() {
        guard timer == nil else { return }
        timer = Timer.scheduledTimer(withTimeInterval: 0.2, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in self?.monitorTick() }
        }
    }

    private func stopMonitorTimer() {
        timer?.invalidate()
        timer = nil
    }

    @objc private func handleBackground() {
        if !scannedRooms.isEmpty {
            warning = "App went to background — tracking may be misaligned for the next room."
        }
    }

    private func monitorTick() {
        guard let frame = arSession.currentFrame else { return }

        let col3 = frame.camera.transform.columns.3
        let pos = SIMD3<Float>(col3.x, col3.y, col3.z)
        let dt = frame.timestamp - lastTimestamp

        staleTicks = (frame.timestamp == lastTimestamp) ? (staleTicks + 1) : 0
        var trackingLost = staleTicks > 10

        switch frame.camera.trackingState {
        case .normal:
            trackingHealth = .good
        case .limited(.excessiveMotion):
            trackingHealth = .limited("Slow down")
        case .limited(.insufficientFeatures):
            trackingHealth = .limited("Point at textured surfaces")
        case .limited(.initializing):
            trackingHealth = .limited("Initializing…")
        case .limited(.relocalizing):
            trackingHealth = .lost("Relocalizing…")
            trackingLost = true
        case .limited:
            trackingHealth = .limited("Limited tracking")
        case .notAvailable:
            trackingHealth = .lost("Tracking unavailable")
            trackingLost = true
        }

        // Detect sudden world-origin jump (indicates tracking reset)
        var speed: Float = 0
        if staleTicks == 0, let prev = lastCameraPosition, dt > 0.01 {
            let dist = simd_distance(prev, pos)
            speed = dist / Float(dt)
            if dist > 1.5 { trackingLost = true }
        }

        lastTimestamp = frame.timestamp
        lastCameraPosition = pos

        if trackingLost && !scannedRooms.isEmpty {
            warning = "Tracking interrupted — step back into the doorway briefly to relocalize."
        }

        // Capture sharp keyframes only while scanning with good tracking and low motion blur
        guard isScanning,
              case .normal = frame.camera.trackingState,
              speed < 1.2,
              !isEncodingFrame,
              currentRoomFrames.count < maxFramesPerRoom else { return }

        let transform = frame.camera.transform
        if currentRoomStartPos == nil {
            currentRoomStartPos = pos
        }

        if let last = currentRoomFrames.last {
            let moved = simd_distance(last.position, pos)
            let prevFwd = SIMD3(last.transform.columns.2.x, last.transform.columns.2.y, last.transform.columns.2.z)
            let currFwd = SIMD3(transform.columns.2.x, transform.columns.2.y, transform.columns.2.z)
            let turned = simd_dot(prevFwd, currFwd) < cos(Float.pi / 15) // ~12 degrees
            if moved < 0.22 && !turned { return }
        }

        // Copy lightweight values and encode JPEG on background queue (never hold ARFrame)
        let pixelBox = UncheckedBox(value: frame.capturedImage)
        let intrinsics = frame.camera.intrinsics
        let idx = frameIndex
        frameIndex += 1
        let fileURL = sessionTempDir.appendingPathComponent(String(format: "f_%05d.jpg", idx))
        let targetW = targetFrameWidth
        let context = ciContext

        isEncodingFrame = true
        captureQueue.async { [weak self] in
            let ciImage = CIImage(cvPixelBuffer: pixelBox.value)
            let srcW = ciImage.extent.width
            let srcH = ciImage.extent.height
            let scale = CGFloat(targetW) / srcW
            let outW = targetW
            let outH = max(1, Int((srcH * scale).rounded()))
            let sx = Float(outW) / Float(srcW)
            let sy = Float(outH) / Float(srcH)

            let scaled = ciImage.transformed(by: CGAffineTransform(scaleX: CGFloat(sx), y: CGFloat(sy)))
            let rect = CGRect(x: 0, y: 0, width: outW, height: outH)

            var record: KeyframeRecord? = nil
            if let cgImage = context.createCGImage(scaled, from: rect),
               let jpeg = UIImage(cgImage: cgImage).jpegData(compressionQuality: 0.82) {
                if (try? jpeg.write(to: fileURL, options: .atomic)) != nil {
                    record = KeyframeRecord(
                        imageURL: fileURL,
                        width: outW,
                        height: outH,
                        transform: transform,
                        fx: intrinsics[0][0] * sx,
                        fy: intrinsics[1][1] * sy,
                        cx: intrinsics[2][0] * sx,
                        cy: intrinsics[2][1] * sy
                    )
                }
            }

            Task { @MainActor [weak self] in
                guard let self else { return }
                self.isEncodingFrame = false
                if let record, self.isScanning {
                    self.currentRoomFrames.append(record)
                    self.liveFrameCount = self.currentRoomFrames.count
                } else if let record {
                    try? FileManager.default.removeItem(at: record.imageURL)
                }
            }
        }
    }

    private func handleCapturedRoomData(_ data: CapturedRoomData?, error: Error?) {
        guard error == nil, let data else {
            isFinalizingRoom = false
            status = "Room scan failed — try again."
            return
        }

        let capturedFrames = currentRoomFrames
        let startPos = currentRoomStartPos ?? lastCameraPosition ?? .zero
        let nextIndex = scannedRooms.count + 1

        Task {
            do {
                let builder = RoomBuilder(options: [.beautifyObjects])
                let room = try await builder.capturedRoom(from: data)

                guard !room.walls.isEmpty, !capturedFrames.isEmpty else {
                    self.isFinalizingRoom = false
                    self.status = "Not enough walls captured. Try scanning this room again."
                    return
                }

                let labelName = Self.bestName(for: room, fallbackIndex: nextIndex)
                let entry = ScannedRoomEntry(
                    room: room,
                    startPosition: startPos,
                    frameURLs: capturedFrames.map(\.imageURL),
                    displayName: labelName
                )
                self.scannedRooms.append(entry)
                self.allFramesByRoom[entry.id] = capturedFrames
                self.currentRoomFrames = []
                self.liveFrameCount = 0
                self.isFinalizingRoom = false
                self.status = "Added \(labelName). Walk into the next room or tap Build House."
            } catch {
                self.isFinalizingRoom = false
                self.status = "Couldn't process room: \(error.localizedDescription)"
            }
        }
    }

    static func bestName(for room: CapturedRoom, fallbackIndex: Int) -> String {
        if let firstLabel = room.sections.first?.label {
            let raw = firstLabel.rawValue
            if raw != "undefined" && !raw.isEmpty {
                return formatCamelCase(raw)
            }
        }
        return "Room \(fallbackIndex)"
    }

    nonisolated static func formatCamelCase(_ text: String) -> String {
        let spaced = text.replacingOccurrences(
            of: "([a-z])([A-Z])",
            with: "$1 $2",
            options: .regularExpression
        )
        return spaced.prefix(1).uppercased() + spaced.dropFirst()
    }
}

// MARK: - RoomCaptureViewDelegate

extension HouseScanner: RoomCaptureViewDelegate {
    /// Return `false` so RoomCaptureView never hijacks the screen with its modal 3D preview
    /// while the user is walking from room to room.
    nonisolated func captureView(
        shouldPresent roomDataForProcessing: CapturedRoomData,
        error: Error?
    ) -> Bool {
        Task { @MainActor [weak self] in
            self?.handleCapturedRoomData(roomDataForProcessing, error: error)
        }
        return false
    }

    nonisolated func captureView(didPresent processedResult: CapturedRoom, error: Error?) {}
}
