import Foundation
import RoomPlan
import ARKit
import SceneKit
import CoreImage
import ImageIO
import AVFoundation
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

    var isLost: Bool {
        if case .lost = self { return true }
        return false
    }
}

struct ScannedRoomEntry: Identifiable {
    let id: UUID
    let room: CapturedRoom
    let startPosition: SIMD3<Float>
    let startYaw: Float
    let frames: [KeyframeRecord]
    let meshChunks: [CapturedMeshChunk]
    var displayName: String
    let previewSegments: [WallSegment2D]
}

/// On-disk checkpoint so a multi-room scan survives app termination or memory pressure.
private struct SavedDraftManifest: Codable {
    struct RoomItem: Codable {
        let id: UUID
        let displayName: String
        let roomFilename: String
        let startX: Float
        let startY: Float
        let startZ: Float
        let startYaw: Float
        let frames: [KeyframeRecord]
        let meshChunks: [CapturedMeshChunk]?

        init(
            id: UUID,
            displayName: String,
            roomFilename: String,
            startX: Float,
            startY: Float,
            startZ: Float,
            startYaw: Float,
            frames: [KeyframeRecord],
            meshChunks: [CapturedMeshChunk]
        ) {
            self.id = id
            self.displayName = displayName
            self.roomFilename = roomFilename
            self.startX = startX
            self.startY = startY
            self.startZ = startZ
            self.startYaw = startYaw
            self.frames = frames
            self.meshChunks = meshChunks
        }
    }
    let updatedAt: Date
    let rooms: [RoomItem]
}

@MainActor
final class HouseScanner: NSObject, ObservableObject {
    @Published var isScanning = false
    @Published var isAwaitingCaptureStop = false
    @Published var processingRoomCount = 0
    @Published var isBuildingHouse = false
    @Published var buildProgress: Double = 0
    @Published var buildStage: String = ""
    @Published var status = "Point at a wall and tap Start Room"
    @Published var coachingHint: String?
    @Published var trackingHealth: TrackingHealth = .good
    @Published var warning: String?
    @Published var scannedRooms: [ScannedRoomEntry] = []
    @Published var liveFrameCount = 0
    @Published var canRelocalize = false
    @Published var hasSavedDraft = false
    @Published var savedDraftRoomCount = 0
    @Published var cameraAuthorized: Bool
    @Published var roomQuality = RoomScanQuality()
    @Published var pendingQualityCheckAction: PostFinishAction? = nil
    @Published var liveSharpnessOK = true

    // Live scanner minimap pose & breadcrumb trail (updated at ~10 Hz)
    @Published var liveCameraPosition: SIMD3<Float> = .zero
    @Published var liveCameraYaw: Float = 0
    @Published var liveTrail: [SIMD2<Float>] = []

    let captureView: RoomCaptureView

    private let arSession = ARSession()
    private let ciContext = CIContext(options: [.useSoftwareRenderer: false])
    private let srgbSpace = CGColorSpace(name: CGColorSpace.sRGB) ?? CGColorSpaceCreateDeviceRGB()
    private let captureQueue = DispatchQueue(label: "com.housescan.keyframe", qos: .userInitiated)

    private var timer: Timer?
    private let draftRootDir: URL
    private let framesDir: URL
    private let meshesDir: URL
    private var currentRoomFrames: [KeyframeRecord] = []
    private var currentRoomStartPos: SIMD3<Float>?
    private var currentRoomStartYaw: Float?
    private var isEncodingFrame = false
    private var frameIndex = 0
    private var nextRoomNumber = 1
    private var recentSharpnessWindow: [Float] = []

    // Snapshot captured at finishRoom() to prevent cross-room frame races
    private var pendingStopFrames: [KeyframeRecord] = []
    private var pendingStopMeshChunks: [CapturedMeshChunk] = []
    private var pendingStopStartPos: SIMD3<Float> = .zero
    private var pendingStopStartYaw: Float = 0
    private var pendingAutoAction: PostFinishAction = .idle
    private var shouldPromptBuildWhenDone = false

    // Guards against stale delegate callbacks & tracking blips
    private var sessionGeneration = 0
    private var isARRunning = false
    private var lastTimestamp: TimeInterval = 0
    private var lastCameraPosition: SIMD3<Float>?
    private var lastCameraForward: SIMD3<Float>?
    private var staleTicks = 0
    private var consecutiveGoodTicks = 0
    private var trackingWarningActive = false
    private var lastWorldMap: ARWorldMap?
    private var lastTickWallTime: TimeInterval = 0

    private let maxFramesPerRoom = 260
    private let targetFrameWidth = 960

    private let impactFeedback = UIImpactFeedbackGenerator(style: .medium)
    private let notifyFeedback = UINotificationFeedbackGenerator()

    enum PostFinishAction {
        case idle
        case startNextRoom
        case promptBuild
    }

    /// Callback invoked when the user taps "Finish & Build" and all rooms finish processing.
    var onReadyToPromptBuild: (() -> Void)?

    var isBusyFinalizing: Bool {
        isAwaitingCaptureStop || processingRoomCount > 0
    }

    var allPreviewWallSegments: [WallSegment2D] {
        scannedRooms.flatMap(\.previewSegments)
    }

    override init() {
        self.cameraAuthorized = AVCaptureDevice.authorizationStatus(for: .video) == .authorized
        self.captureView = RoomCaptureView(frame: .zero, arSession: arSession)
        let appSupport = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        self.draftRootDir = appSupport.appendingPathComponent("HouseScanDraft", isDirectory: true)
        self.framesDir = draftRootDir.appendingPathComponent("frames", isDirectory: true)
        self.meshesDir = draftRootDir.appendingPathComponent("meshes", isDirectory: true)
        super.init()

        try? FileManager.default.createDirectory(at: framesDir, withIntermediateDirectories: true)
        try? FileManager.default.createDirectory(at: meshesDir, withIntermediateDirectories: true)
        captureView.delegate = self
        refreshDraftStatus()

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
    }

    // Required by RoomCaptureViewDelegate : NSCoding
    nonisolated required init?(coder: NSCoder) { nil }
    nonisolated func encode(with coder: NSCoder) {}

    // MARK: - Camera Permissions

    func checkCameraPermission() async {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            cameraAuthorized = true
        case .notDetermined:
            let granted = await AVCaptureDevice.requestAccess(for: .video)
            cameraAuthorized = granted
        default:
            cameraAuthorized = false
        }
    }

    // MARK: - Session Control

    /// Starts or resumes the live AR camera feed when entering the scan screen.
    func prepareCamera(resetTracking: Bool, initialWorldMap: ARWorldMap? = nil) {
        guard cameraAuthorized else { return }
        if resetTracking || !isARRunning || initialWorldMap != nil {
            let config = ARWorldTrackingConfiguration()
            config.planeDetection = [.horizontal, .vertical]
            if ARWorldTrackingConfiguration.supportsFrameSemantics(.smoothedSceneDepth) {
                config.frameSemantics.insert(.smoothedSceneDepth)
            } else if ARWorldTrackingConfiguration.supportsFrameSemantics(.sceneDepth) {
                config.frameSemantics.insert(.sceneDepth)
            }
            if ARWorldTrackingConfiguration.supportsSceneReconstruction(.meshWithClassification) {
                config.sceneReconstruction = .meshWithClassification
            } else if ARWorldTrackingConfiguration.supportsSceneReconstruction(.mesh) {
                config.sceneReconstruction = .mesh
            }
            config.initialWorldMap = initialWorldMap
            var options: ARSession.RunOptions = []
            if resetTracking || initialWorldMap != nil {
                options = [.resetTracking, .removeExistingAnchors]
            }
            arSession.run(config, options: options)
            isARRunning = true
            lastTimestamp = 0
            lastCameraForward = nil
            staleTicks = 0
        }
        startMonitorTimer()
    }

    func pauseCamera() {
        stopMonitorTimer()
        sessionGeneration += 1
        if isScanning {
            captureView.captureSession.stop(pauseARSession: true)
            isScanning = false
        } else if isARRunning {
            arSession.pause()
        }
        isARRunning = false
        isAwaitingCaptureStop = false
        pendingAutoAction = .idle
        shouldPromptBuildWhenDone = false
        coachingHint = nil
    }

    func startRoom() {
        guard !isScanning, !isAwaitingCaptureStop, !isBuildingHouse else { return }
        currentRoomFrames = []
        currentRoomStartPos = nil
        currentRoomStartYaw = nil
        recentSharpnessWindow = []
        roomQuality = RoomScanQuality()
        pendingQualityCheckAction = nil
        liveSharpnessOK = true
        lastTickWallTime = 0
        liveFrameCount = 0
        liveTrail = []
        isScanning = true
        isARRunning = true
        pendingAutoAction = .idle
        shouldPromptBuildWhenDone = false
        status = "Pan slowly — turn full 360° & hold still on each wall"
        impactFeedback.impactOccurred()

        var config = RoomCaptureSession.Configuration()
        config.isCoachingEnabled = true
        captureView.captureSession.run(configuration: config)
        startMonitorTimer()
    }

    /// Checks live room scan quality before stopping. If gaps/blur exist and `force == false`,
    /// sets `pendingQualityCheckAction` so the UI offers a "Keep Scanning" vs "Save Anyway" check.
    func requestFinishRoom(then action: PostFinishAction = .idle, force: Bool = false) {
        guard isScanning else { return }
        if !force && action != .idle && !roomQuality.isReady {
            pendingQualityCheckAction = action
            notifyFeedback.notificationOccurred(.warning)
            return
        }
        pendingQualityCheckAction = nil
        finishRoom(then: action)
    }

    func dismissQualityCheck() {
        pendingQualityCheckAction = nil
    }

    /// Stops scanning the current room while keeping the shared ARSession running so
    /// you can walk straight into the next room in the same coordinate space.
    func finishRoom(then action: PostFinishAction = .idle) {
        guard isScanning else { return }
        isScanning = false
        isAwaitingCaptureStop = true
        pendingAutoAction = action
        pendingQualityCheckAction = nil
        if action == .promptBuild {
            shouldPromptBuildWhenDone = true
        }
        pendingStopFrames = currentRoomFrames
        pendingStopMeshChunks = snapshotCurrentMeshAnchors()
        pendingStopStartPos = currentRoomStartPos ?? lastCameraPosition ?? .zero
        pendingStopStartYaw = currentRoomStartYaw ?? liveCameraYaw
        currentRoomFrames = []
        liveFrameCount = 0
        liveTrail = []
        coachingHint = nil

        switch action {
        case .startNextRoom:
            status = "Saving room & starting next…"
        case .promptBuild:
            status = "Finishing final room…"
        case .idle:
            status = "Saving room — walk toward the next room…"
        }
        impactFeedback.impactOccurred()

        // Keep ARSession alive so the next room shares the exact same coordinate origin
        captureView.captureSession.stop(pauseARSession: false)
    }

    /// Saves any live ARKit `ARMeshAnchor`s currently available on the session for real furniture geometry.
    private func snapshotCurrentMeshAnchors() -> [CapturedMeshChunk] {
        guard let anchors = arSession.currentFrame?.anchors else { return [] }
        let meshAnchors = anchors.compactMap { $0 as? ARMeshAnchor }
        guard !meshAnchors.isEmpty else { return [] }
        var chunks: [CapturedMeshChunk] = []
        for anchor in meshAnchors {
            if let saved = MeshChunkIO.saveAnchor(anchor, to: meshesDir) {
                chunks.append(saved)
            }
        }
        return chunks
    }

    func relocalizeFromCheckpoint() {
        guard !isScanning, !isAwaitingCaptureStop, !isBuildingHouse else { return }
        guard let map = lastWorldMap ?? loadSavedWorldMap() else {
            warning = "No tracking checkpoint available yet."
            return
        }
        trackingWarningActive = false
        warning = nil
        status = "Point back at your last scanned room to relocalize…"
        prepareCamera(resetTracking: true, initialWorldMap: map)
    }

    func renameRoom(id: UUID, to newName: String) {
        let trimmed = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              let idx = scannedRooms.firstIndex(where: { $0.id == id }) else { return }
        scannedRooms[idx].displayName = trimmed
        persistDraftManifest()
    }

    func deleteRoom(id: UUID) {
        guard !isScanning, !isAwaitingCaptureStop, !isBuildingHouse,
              let idx = scannedRooms.firstIndex(where: { $0.id == id }) else { return }
        let removed = scannedRooms.remove(at: idx)
        for rec in removed.frames {
            removeFrameFiles(for: rec)
        }
        for chunk in removed.meshChunks {
            try? FileManager.default.removeItem(at: chunk.fileURL(in: meshesDir))
        }
        let roomFile = draftRootDir.appendingPathComponent("room_\(removed.id.uuidString).json")
        try? FileManager.default.removeItem(at: roomFile)
        persistDraftManifest()
        status = scannedRooms.isEmpty
            ? "Point at a wall and tap Start Room"
            : "\(scannedRooms.count) room(s) ready — walk to the next room or Build House"
    }

    func undoLastRoom() {
        guard let last = scannedRooms.last else { return }
        deleteRoom(id: last.id)
    }

    func resetSession(clearSavedDraft: Bool = true, restartCamera: Bool = false) {
        stopMonitorTimer()
        sessionGeneration += 1
        if isScanning {
            captureView.captureSession.stop(pauseARSession: true)
        } else if isARRunning {
            arSession.pause()
        }
        isARRunning = false
        isScanning = false
        isAwaitingCaptureStop = false
        processingRoomCount = 0
        isBuildingHouse = false
        buildProgress = 0
        buildStage = ""
        warning = nil
        coachingHint = nil
        trackingWarningActive = false
        scannedRooms = []
        currentRoomFrames = []
        pendingStopFrames = []
        pendingStopMeshChunks = []
        pendingAutoAction = .idle
        pendingQualityCheckAction = nil
        shouldPromptBuildWhenDone = false
        recentSharpnessWindow = []
        roomQuality = RoomScanQuality()
        liveSharpnessOK = true
        liveFrameCount = 0
        liveTrail = []
        nextRoomNumber = 1
        lastCameraPosition = nil
        lastCameraForward = nil
        lastTimestamp = 0
        staleTicks = 0
        lastWorldMap = nil
        canRelocalize = false

        if clearSavedDraft {
            clearDraftOnDisk()
        }

        status = "Point at a wall and tap Start Room"
        if restartCamera && cameraAuthorized {
            prepareCamera(resetTracking: true)
        }
    }

    private func removeFrameFiles(for rec: KeyframeRecord) {
        try? FileManager.default.removeItem(at: rec.imageURL(in: framesDir))
        if let dURL = rec.depthURL(in: framesDir) {
            try? FileManager.default.removeItem(at: dURL)
        }
    }

    // MARK: - Draft Persistence (Crash & Interruption Safety)

    func refreshDraftStatus() {
        let manifestURL = draftRootDir.appendingPathComponent("draft.json")
        guard let data = try? Data(contentsOf: manifestURL),
              let manifest = try? JSONDecoder().decode(SavedDraftManifest.self, from: data),
              !manifest.rooms.isEmpty else {
            hasSavedDraft = false
            savedDraftRoomCount = 0
            return
        }
        hasSavedDraft = true
        savedDraftRoomCount = manifest.rooms.count
    }

    /// Loads an unfinished draft from disk and attempts ARWorldMap relocalization so you can keep scanning or build.
    func resumeSavedDraft() -> Bool {
        let manifestURL = draftRootDir.appendingPathComponent("draft.json")
        guard let data = try? Data(contentsOf: manifestURL),
              let manifest = try? JSONDecoder().decode(SavedDraftManifest.self, from: data),
              !manifest.rooms.isEmpty else {
            return false
        }

        let decoder = JSONDecoder()
        var loaded: [ScannedRoomEntry] = []
        var maxIdx = 0

        for item in manifest.rooms {
            let roomURL = draftRootDir.appendingPathComponent(item.roomFilename)
            guard let roomData = try? Data(contentsOf: roomURL),
                  let room = try? decoder.decode(CapturedRoom.self, from: roomData) else { continue }
            let validFrames = item.frames.filter {
                FileManager.default.fileExists(atPath: $0.imageURL(in: framesDir).path)
            }
            for rec in validFrames {
                if let num = Int(rec.imageFilename.replacingOccurrences(of: "f_", with: "").replacingOccurrences(of: ".jpg", with: "")) {
                    maxIdx = max(maxIdx, num + 1)
                }
            }
            loaded.append(ScannedRoomEntry(
                id: item.id,
                room: room,
                startPosition: SIMD3(item.startX, item.startY, item.startZ),
                startYaw: item.startYaw,
                frames: validFrames,
                meshChunks: (item.meshChunks ?? []).filter {
                    FileManager.default.fileExists(atPath: $0.fileURL(in: meshesDir).path)
                },
                displayName: item.displayName,
                previewSegments: Self.extractPreviewSegments(from: room)
            ))
        }

        guard !loaded.isEmpty else { return false }
        sessionGeneration += 1
        scannedRooms = loaded
        nextRoomNumber = loaded.count + 1
        frameIndex = max(frameIndex, maxIdx)
        lastWorldMap = loadSavedWorldMap()
        canRelocalize = lastWorldMap != nil
        status = canRelocalize
            ? "Resumed \(loaded.count) room(s). Point at a scanned room to relocalize, or tap Build."
            : "Resumed \(loaded.count) room(s). Tap Build to create your walkthrough."
        if cameraAuthorized {
            prepareCamera(resetTracking: true, initialWorldMap: lastWorldMap)
        }
        return true
    }

    func discardSavedDraft() {
        clearDraftOnDisk()
    }

    private func clearDraftOnDisk() {
        try? FileManager.default.removeItem(at: draftRootDir)
        try? FileManager.default.createDirectory(at: framesDir, withIntermediateDirectories: true)
        try? FileManager.default.createDirectory(at: meshesDir, withIntermediateDirectories: true)
        hasSavedDraft = false
        savedDraftRoomCount = 0
    }

    private func persistRoomToDraft(_ entry: ScannedRoomEntry) {
        let roomURL = draftRootDir.appendingPathComponent("room_\(entry.id.uuidString).json")
        if let data = try? JSONEncoder().encode(entry.room) {
            try? data.write(to: roomURL, options: .atomic)
        }
        persistDraftManifest()
    }

    private func persistDraftManifest() {
        if scannedRooms.isEmpty {
            let manifestURL = draftRootDir.appendingPathComponent("draft.json")
            try? FileManager.default.removeItem(at: manifestURL)
            refreshDraftStatus()
            return
        }
        let items = scannedRooms.map { entry in
            SavedDraftManifest.RoomItem(
                id: entry.id,
                displayName: entry.displayName,
                roomFilename: "room_\(entry.id.uuidString).json",
                startX: entry.startPosition.x,
                startY: entry.startPosition.y,
                startZ: entry.startPosition.z,
                startYaw: entry.startYaw,
                frames: entry.frames,
                meshChunks: entry.meshChunks
            )
        }
        let manifest = SavedDraftManifest(updatedAt: Date(), rooms: items)
        let manifestURL = draftRootDir.appendingPathComponent("draft.json")
        if let data = try? JSONEncoder().encode(manifest) {
            try? data.write(to: manifestURL, options: .atomic)
        }
        refreshDraftStatus()
    }

    private func captureWorldMapCheckpoint() {
        guard isARRunning else { return }
        let mapURL = draftRootDir.appendingPathComponent("checkpoint.arworldmap")
        arSession.getCurrentWorldMap { [weak self] map, _ in
            guard let map else { return }
            let archived = try? NSKeyedArchiver.archivedData(withRootObject: map, requiringSecureCoding: true)
            if let archived {
                try? archived.write(to: mapURL, options: .atomic)
            }
            Task { @MainActor [weak self] in
                self?.lastWorldMap = map
                self?.canRelocalize = true
            }
        }
    }

    private func loadSavedWorldMap() -> ARWorldMap? {
        let mapURL = draftRootDir.appendingPathComponent("checkpoint.arworldmap")
        guard let data = try? Data(contentsOf: mapURL) else { return nil }
        return try? NSKeyedUnarchiver.unarchivedObject(ofClass: ARWorldMap.self, from: data)
    }

    // MARK: - Final Merge & Texture Bake

    func buildHouse(
        name: String,
        store: HouseStore
    ) async -> HouseMetadata? {
        guard !scannedRooms.isEmpty, !isScanning, !isBusyFinalizing, !isBuildingHouse else { return nil }

        isBuildingHouse = true
        buildProgress = 0.05
        buildStage = "Merging rooms into one floorplan…"
        warning = nil
        coachingHint = nil
        stopMonitorTimer()
        if isARRunning {
            arSession.pause()
            isARRunning = false
        }

        let entries = scannedRooms
        let rooms = entries.map(\.room)
        let framesFolder = framesDir
        let meshesFolder = meshesDir
        let houseID = UUID()
        let folderURL = store.folderURL(for: houseID)
        let scnURL = store.sceneURL(for: houseID)
        let texturesURL = store.texturesFolderURL(for: houseID)
        let thumbURL = store.thumbnailURL(for: houseID)
        let usdzURL = store.usdzURL(for: houseID)

        do {
            try FileManager.default.createDirectory(at: folderURL, withIntermediateDirectories: true)
            try FileManager.default.createDirectory(at: texturesURL, withIntermediateDirectories: true)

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
                    mergedData = HouseGeometry(combiningRooms: rooms)
                }
            } else {
                mergedData = HouseGeometry(room: rooms[0])
            }

            // 2. Transform each room's camera keyframes, mesh chunks & start pose into the merged StructureBuilder frame
            var alignedRecords: [KeyframeRecord] = []
            var alignedMeshChunks: [CapturedMeshChunk] = []
            var alignedRoomStarts: [(String, SIMD3<Float>, Float)] = []
            for entry in entries {
                if mergedStructure != nil {
                    let (alignedFrames, alignedMeshes, alignedPos, alignedYaw) = Self.alignRoomToMerged(
                        room: entry.room,
                        merged: mergedData,
                        frames: entry.frames,
                        meshChunks: entry.meshChunks,
                        startPos: entry.startPosition,
                        startYaw: entry.startYaw
                    )
                    alignedRecords.append(contentsOf: alignedFrames)
                    alignedMeshChunks.append(contentsOf: alignedMeshes)
                    alignedRoomStarts.append((entry.displayName, alignedPos, alignedYaw))
                } else {
                    alignedRecords.append(contentsOf: entry.frames)
                    alignedMeshChunks.append(contentsOf: entry.meshChunks)
                    alignedRoomStarts.append((entry.displayName, entry.startPosition, entry.startYaw))
                }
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

            let houseName = name.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? "House Scan (\(rooms.count) \(rooms.count == 1 ? "room" : "rooms"))"
                : name

            // 3. Bake textures, reconstruct real furniture meshes, save external JPEGs + thumbnail + SceneKit file
            let meta = try await Task.detached(priority: .userInitiated) { () throws -> HouseMetadata in
                try TextureBaker.bakeAndSave(
                    id: houseID,
                    name: houseName,
                    roomCount: rooms.count,
                    geometry: mergedData,
                    roomStarts: alignedRoomStarts,
                    frameRecords: alignedRecords,
                    framesFolder: framesFolder,
                    meshChunks: alignedMeshChunks,
                    meshesFolder: meshesFolder,
                    sceneOutputURL: scnURL,
                    texturesOutputFolder: texturesURL,
                    thumbnailOutputURL: thumbURL,
                    onProgress: progressUpdate
                )
            }.value

            try store.saveMetadata(meta)
            clearDraftOnDisk()
            scannedRooms = []
            nextRoomNumber = 1
            isBuildingHouse = false
            buildProgress = 1.0
            buildStage = "Done"
            notifyFeedback.notificationOccurred(.success)
            return meta
        } catch {
            isBuildingHouse = false
            warning = "Build failed: \(error.localizedDescription)"
            notifyFeedback.notificationOccurred(.error)
            prepareCamera(resetTracking: false)
            return nil
        }
    }

    /// Computes the rigid Y-up transform (yaw + 3D translation) that StructureBuilder applied to a room
    /// using outlier-trimmed element matching so one resized wall cannot skew or break alignment.
    private static func alignRoomToMerged(
        room: CapturedRoom,
        merged: HouseGeometry,
        frames: [KeyframeRecord],
        meshChunks: [CapturedMeshChunk],
        startPos: SIMD3<Float>,
        startYaw: Float
    ) -> ([KeyframeRecord], [CapturedMeshChunk], SIMD3<Float>, Float) {
        struct RigidPair {
            let oldT: simd_float4x4
            let newT: simd_float4x4
            let weight: Float
        }

        func pos(_ t: simd_float4x4) -> SIMD3<Float> {
            SIMD3(t.columns.3.x, t.columns.3.y, t.columns.3.z)
        }

        var pairs: [RigidPair] = []

        func collectSurfacePairs(_ oldList: [CapturedRoom.Surface], _ newList: [CapturedRoom.Surface], baseWeight: Float) {
            let byID = Dictionary(uniqueKeysWithValues: newList.map { ($0.identifier, $0) })
            for o in oldList {
                guard let n = byID[o.identifier] else { continue }
                if abs(o.dimensions.x - n.dimensions.x) > 0.14 || abs(o.dimensions.y - n.dimensions.y) > 0.14 {
                    continue
                }
                let areaWeight = max(0.3, min(4.0, o.dimensions.x * o.dimensions.y))
                pairs.append(RigidPair(oldT: o.transform, newT: n.transform, weight: baseWeight * areaWeight))
            }
        }

        collectSurfacePairs(room.walls, merged.walls, baseWeight: 1.0)
        collectSurfacePairs(room.doors, merged.doors, baseWeight: 1.6)
        collectSurfacePairs(room.windows, merged.windows, baseWeight: 1.6)
        collectSurfacePairs(room.openings, merged.openings, baseWeight: 1.6)

        let mergedObjByID = Dictionary(uniqueKeysWithValues: merged.objects.map { ($0.identifier, $0) })
        for o in room.objects {
            guard let n = mergedObjByID[o.identifier] else { continue }
            pairs.append(RigidPair(oldT: o.transform, newT: n.transform, weight: 1.3))
        }

        guard !pairs.isEmpty else { return (frames, meshChunks, startPos, startYaw) }

        func fitRigidYaw(subset: [RigidPair]) -> (simd_float4x4, Float) {
            var wSum: Float = 0
            var meanOld = SIMD3<Float>.zero
            var meanNew = SIMD3<Float>.zero
            for p in subset {
                meanOld += pos(p.oldT) * p.weight
                meanNew += pos(p.newT) * p.weight
                wSum += p.weight
            }
            meanOld /= wSum
            meanNew /= wSum

            var cosSum: Float = 0
            var sinSum: Float = 0
            for p in subset {
                let ao = pos(p.oldT) - meanOld
                let bn = pos(p.newT) - meanNew
                cosSum += p.weight * (ao.x * bn.x + ao.z * bn.z)
                sinSum += p.weight * (ao.z * bn.x - ao.x * bn.z)
            }

            let theta = atan2(sinSum, cosSum)
            let c = cos(theta), s = sin(theta)
            var rot = simd_float4x4(columns: (
                SIMD4( c, 0, -s, 0),
                SIMD4( 0, 1,  0, 0),
                SIMD4( s, 0,  c, 0),
                SIMD4( 0, 0,  0, 1)
            ))
            let rotatedOld = rot * SIMD4<Float>(meanOld, 1)
            rot.columns.3 = SIMD4<Float>(
                meanNew.x - rotatedOld.x,
                meanNew.y - rotatedOld.y,
                meanNew.z - rotatedOld.z,
                1
            )

            var rmsErrSq: Float = 0
            for p in subset {
                let mapped = rot * SIMD4<Float>(pos(p.oldT), 1)
                rmsErrSq += simd_length_squared(SIMD3(mapped.x, mapped.y, mapped.z) - pos(p.newT))
            }
            return (rot, sqrt(rmsErrSq / Float(subset.count)))
        }

        let delta: simd_float4x4
        if pairs.count >= 2 {
            var (bestRot, bestRMS) = fitRigidYaw(subset: pairs)
            // One outlier-trimming pass rejects any single shifted wall/object from spoiling room alignment
            if bestRMS > 0.08 && pairs.count >= 4 {
                let errors = pairs.map { p -> Float in
                    let mapped = bestRot * SIMD4<Float>(pos(p.oldT), 1)
                    return simd_distance(SIMD3(mapped.x, mapped.y, mapped.z), pos(p.newT))
                }
                let sortedErrs = errors.sorted()
                let cutoff = max(0.08, sortedErrs[sortedErrs.count * 3 / 4] * 1.4)
                let inliers = zip(pairs, errors).filter { $0.1 <= cutoff }.map(\.0)
                if inliers.count >= 2 {
                    let (trimmedRot, trimmedRMS) = fitRigidYaw(subset: inliers)
                    if trimmedRMS < bestRMS {
                        bestRot = trimmedRot
                        bestRMS = trimmedRMS
                    }
                }
            }
            guard bestRMS < 0.30 else { return (frames, meshChunks, startPos, startYaw) }
            delta = bestRot
        } else {
            let p = pairs[0]
            var newT = p.newT
            let oldN = SIMD3(p.oldT.columns.2.x, p.oldT.columns.2.y, p.oldT.columns.2.z)
            let newN = SIMD3(p.newT.columns.2.x, p.newT.columns.2.y, p.newT.columns.2.z)
            if simd_dot(oldN, newN) < 0 {
                newT.columns.0 = -newT.columns.0
                newT.columns.2 = -newT.columns.2
            }
            delta = newT * p.oldT.inverse
        }

        let alignedFrames = frames.map { $0.withTransform(delta * $0.transform) }
        let alignedMeshes = meshChunks.map { $0.withTransform(delta * $0.transform) }
        let sp = delta * SIMD4<Float>(startPos, 1)
        let oldFwd = SIMD4<Float>(-sin(startYaw), 0, -cos(startYaw), 0)
        let newFwd = delta * oldFwd
        let alignedYaw = atan2(-newFwd.x, -newFwd.z)
        return (alignedFrames, alignedMeshes, SIMD3(sp.x, sp.y, sp.z), alignedYaw)
    }

    // MARK: - Monitoring & Smart Keyframe Capture

    private func startMonitorTimer() {
        guard timer == nil else { return }
        lastTickWallTime = CACurrentMediaTime()
        timer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in self?.monitorTick() }
        }
    }

    private func stopMonitorTimer() {
        timer?.invalidate()
        timer = nil
    }

    @objc private func handleBackground() {
        if !scannedRooms.isEmpty {
            trackingWarningActive = true
            warning = "App went to background — tap Relocalize and point at your last room before scanning the next."
        }
    }

    private func monitorTick() {
        guard isARRunning, let frame = arSession.currentFrame else { return }

        let transform = frame.camera.transform
        let col3 = transform.columns.3
        let pos = SIMD3<Float>(col3.x, col3.y, col3.z)
        let currFwd3D = simd_normalize(SIMD3<Float>(-transform.columns.2.x, -transform.columns.2.y, -transform.columns.2.z))
        let fwdXZ = SIMD3<Float>(-transform.columns.2.x, 0, -transform.columns.2.z)
        let yaw = atan2(-fwdXZ.x, -fwdXZ.z)

        liveCameraPosition = pos
        liveCameraYaw = yaw

        let dt = frame.timestamp - lastTimestamp
        staleTicks = (frame.timestamp == lastTimestamp) ? (staleTicks + 1) : 0
        var trackingLost = staleTicks > 12

        switch frame.camera.trackingState {
        case .normal:
            trackingHealth = .good
            consecutiveGoodTicks += 1
            if trackingWarningActive && consecutiveGoodTicks >= 10 {
                trackingWarningActive = false
                warning = nil
            }
        case .limited(.excessiveMotion):
            trackingHealth = .limited("Slow down")
            consecutiveGoodTicks = 0
        case .limited(.insufficientFeatures):
            trackingHealth = .limited("Point at textured surfaces")
            consecutiveGoodTicks = 0
        case .limited(.initializing):
            trackingHealth = .limited("Initializing…")
            consecutiveGoodTicks = 0
        case .limited(.relocalizing):
            trackingHealth = .lost("Relocalizing…")
            consecutiveGoodTicks = 0
            trackingLost = true
        case .limited:
            trackingHealth = .limited("Limited tracking")
            consecutiveGoodTicks = 0
        case .notAvailable:
            trackingHealth = .lost("Tracking unavailable")
            consecutiveGoodTicks = 0
            trackingLost = true
        }

        // Detect linear + angular velocity (for blur rejection and tracking jump detection)
        var speed: Float = 0
        var angularSpeed: Float = 0
        if staleTicks == 0, dt > 0.01 {
            if let prev = lastCameraPosition {
                let dist = simd_distance(prev, pos)
                speed = dist / Float(dt)
                if dist > 1.8 { trackingLost = true }
            }
            if let prevFwd = lastCameraForward {
                let cosAngle = max(-1, min(1, simd_dot(prevFwd, currFwd3D)))
                angularSpeed = acos(cosAngle) / Float(dt)
            }
        }

        lastTimestamp = frame.timestamp
        lastCameraPosition = pos
        lastCameraForward = currFwd3D

        if trackingLost && !scannedRooms.isEmpty && !trackingWarningActive {
            trackingWarningActive = true
            warning = canRelocalize
                ? "Tracking interrupted — step back into the doorway or tap Relocalize."
                : "Tracking interrupted — step back into the doorway briefly to relocalize."
            notifyFeedback.notificationOccurred(.warning)
        }

        // Live coaching hints + 8-sector coverage & dwell-time check while scanning
        let nowWall = CACurrentMediaTime()
        let wallDT = lastTickWallTime > 0 ? min(0.25, max(0.0, nowWall - lastTickWallTime)) : 0.1
        lastTickWallTime = nowWall

        let pitch = asin(max(-1.0, min(1.0, currFwd3D.y)))
        let isSteady = (speed < 0.26 && angularSpeed < 0.30)

        if isScanning {
            if currentRoomStartPos == nil {
                currentRoomStartPos = pos
                currentRoomStartYaw = yaw
            }
            let baseYaw = currentRoomStartYaw ?? yaw
            var relYaw = baseYaw - yaw
            while relYaw < 0 { relYaw += 2 * .pi }
            while relYaw >= 2 * .pi { relYaw -= 2 * .pi }
            let sectorIdx = Int((relYaw / (2 * .pi) * Float(RoomScanQuality.sectorCount)).rounded(.down)) % RoomScanQuality.sectorCount

            var q = roomQuality
            q.activeSectorIndex = sectorIdx
            q.isHoldingStill = isSteady

            if case .normal = frame.camera.trackingState {
                if isSteady {
                    q.currentHoldSeconds += wallDT
                    q.steadyDwellSeconds += wallDT
                    q.sectors[sectorIdx].steadySeconds += wallDT
                } else {
                    q.currentHoldSeconds = 0
                }
            } else {
                q.currentHoldSeconds = 0
            }

            let activeLevel = q.sectors[sectorIdx].level
            q.needsHoldPrompt = (activeLevel < 2) && (!isSteady || q.currentHoldSeconds < 0.6)
            roomQuality = q

            let ambient = frame.lightEstimate?.ambientIntensity ?? 1000
            if speed > 0.55 || angularSpeed > 0.55 {
                coachingHint = "Slow down — pan gently for crisp walls"
            } else if ambient < 220 {
                coachingHint = "Low light — turn on lights to prevent smear"
            } else if let dirHint = q.nextDirectionHint, activeLevel < 2 {
                coachingHint = dirHint
            } else {
                coachingHint = nil
            }

            // Record breadcrumb trail for live minimap feedback
            let pt2D = SIMD2<Float>(pos.x, pos.z)
            if let lastPt = liveTrail.last {
                if simd_distance(lastPt, pt2D) > 0.15 {
                    liveTrail.append(pt2D)
                    if liveTrail.count > 300 { liveTrail.removeFirst() }
                }
            } else {
                liveTrail.append(pt2D)
            }
        } else {
            coachingHint = nil
        }

        // Capture sharp keyframes only while scanning with good tracking, low motion/rotation blur, and short shutter
        let needsBootstrap = currentRoomFrames.count < 8
        let maxLinearSpeed: Float = needsBootstrap ? 0.65 : 0.42
        let maxAngularSpeed: Float = needsBootstrap ? 0.62 : 0.38
        let maxExposure: TimeInterval = needsBootstrap ? (1.0 / 28.0) : (1.0 / 45.0)

        guard isScanning,
              case .normal = frame.camera.trackingState else { return }

        if speed >= maxLinearSpeed || angularSpeed >= maxAngularSpeed {
            if staleTicks == 0 {
                roomQuality.skippedMotionFrames += 1
            }
            return
        }

        if frame.camera.exposureDuration > maxExposure {
            if staleTicks == 0 {
                roomQuality.skippedBlurFrames += 1
            }
            return
        }

        guard !isEncodingFrame else { return }

        // Spatial + angular diversity check against recent frames (relaxed slightly if a sector still needs a sharp frame)
        let activeSector = roomQuality.activeSectorIndex ?? 0
        let sectorNeedsFrames = roomQuality.sectors[activeSector].level < 2
        let minDist: Float = sectorNeedsFrames ? 0.14 : 0.22
        let minAngleCos: Float = sectorNeedsFrames ? cos(Float.pi / 22) : cos(Float.pi / 15) // ~8° vs ~12°
        let recentWindow = currentRoomFrames.suffix(16)
        let isTooCloseToRecent = recentWindow.contains { existing in
            let moved = simd_distance(existing.position, pos)
            let dot = simd_dot(existing.forward, currFwd3D)
            return moved < minDist && dot > minAngleCos
        }
        if isTooCloseToRecent { return }

        // Fast zero-allocation Laplacian sharpness check on the Y luma plane (~0.1 ms)
        let rawSharpness = Self.computeSharpness(from: frame.capturedImage)
        let minFloor: Float = needsBootstrap ? 2.5 : 4.2
        let adaptiveFloor: Float
        if recentSharpnessWindow.count >= 6 {
            let sorted = recentSharpnessWindow.sorted()
            let median = sorted[sorted.count / 2]
            adaptiveFloor = max(minFloor, median * 0.45)
        } else {
            adaptiveFloor = minFloor
        }

        // Reject motion-blurred / defocused frames before encoding (still allow low-contrast white walls once steady)
        let verySteadyLowContrast = isSteady && roomQuality.currentHoldSeconds >= 0.9 && rawSharpness >= 1.6
        if rawSharpness < adaptiveFloor && !verySteadyLowContrast {
            liveSharpnessOK = false
            roomQuality.skippedBlurFrames += 1
            return
        }
        liveSharpnessOK = true

        // Synchronously copy tiny LiDAR depth map (~96 KB) so we never retain ARDepthData off-thread
        let depthSnapshot = Self.extractDepthMM(from: frame.smoothedSceneDepth?.depthMap ?? frame.sceneDepth?.depthMap)
        let hasDepth = depthSnapshot != nil
        let capturedExposure = frame.camera.exposureDuration
        let capturedPitch = pitch
        let capturedSector = activeSector
        let normalizedSharpness = max(0.3, min(3.0, rawSharpness / 14.0))

        let pixelBox = UncheckedBox(value: frame.capturedImage)
        let intrinsics = frame.camera.intrinsics
        let idx = frameIndex
        frameIndex += 1
        let filename = String(format: "f_%05d.jpg", idx)
        let depthFilename = String(format: "d_%05d.bin", idx)
        let fileURL = framesDir.appendingPathComponent(filename)
        let depthFileURL = framesDir.appendingPathComponent(depthFilename)
        let targetW = targetFrameWidth
        let context = ciContext
        let colorSpace = srgbSpace
        let gen = sessionGeneration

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

            let scaled = ciImage
                .transformed(by: CGAffineTransform(scaleX: CGFloat(sx), y: CGFloat(sy)))
                .cropped(to: CGRect(x: 0, y: 0, width: outW, height: outH))

            var savedDepthFilename: String? = nil
            var dW = 0, dH = 0
            if let depthSnapshot {
                let wrote: Bool = depthSnapshot.data.withUnsafeBytes { raw in
                    (try? Data(raw).write(to: depthFileURL, options: .atomic)) != nil
                }
                if wrote {
                    savedDepthFilename = depthFilename
                    dW = depthSnapshot.width
                    dH = depthSnapshot.height
                }
            }

            var record: KeyframeRecord? = nil
            if let jpeg = context.jpegRepresentation(
                of: scaled,
                colorSpace: colorSpace,
                options: [kCGImageDestinationLossyCompressionQuality as CIImageRepresentationOption: 0.88]
            ) {
                if (try? jpeg.write(to: fileURL, options: .atomic)) != nil {
                    record = KeyframeRecord(
                        imageFilename: filename,
                        depthFilename: savedDepthFilename,
                        width: outW,
                        height: outH,
                        depthWidth: dW,
                        depthHeight: dH,
                        encodedTransform: CodableMatrix4(transform),
                        fx: intrinsics[0][0] * sx,
                        fy: intrinsics[1][1] * sy,
                        cx: intrinsics[2][0] * sx,
                        cy: intrinsics[2][1] * sy,
                        sharpness: normalizedSharpness,
                        exposureDuration: capturedExposure
                    )
                }
            }

            if record == nil, savedDepthFilename != nil {
                try? FileManager.default.removeItem(at: depthFileURL)
            }

            Task { @MainActor [weak self] in
                guard let self else { return }
                self.isEncodingFrame = false
                guard let record else { return }

                if self.isScanning && self.sessionGeneration == gen {
                    if self.currentRoomFrames.count >= self.maxFramesPerRoom {
                        self.evictMostRedundantFrame()
                    }
                    self.currentRoomFrames.append(record)
                    self.liveFrameCount = self.currentRoomFrames.count

                    self.recentSharpnessWindow.append(rawSharpness)
                    if self.recentSharpnessWindow.count > 24 {
                        self.recentSharpnessWindow.removeFirst()
                    }

                    // Update live room coverage & quality metrics
                    var q = self.roomQuality
                    let prevTotal = q.sharpFrames
                    q.sharpFrames += 1
                    q.meanSharpness = (q.meanSharpness * Float(prevTotal) + normalizedSharpness) / Float(q.sharpFrames)
                    if capturedSector < q.sectors.count {
                        let bonus = hasDepth ? 1 : 0
                        q.sectors[capturedSector].sharpFrames += max(1, bonus)
                        q.sectors[capturedSector].bestSharpness = max(q.sectors[capturedSector].bestSharpness, normalizedSharpness)
                    }
                    if capturedPitch < -0.32 { q.hasFloorView = true }
                    if capturedPitch > 0.28 { q.hasCeilingOrUpperView = true }
                    self.roomQuality = q
                } else {
                    self.removeFrameFiles(for: record)
                }
            }
        }
    }

    /// Computes a fast mean absolute Laplacian sharpness score directly on the Y (luma) plane.
    private static func computeSharpness(from pixelBuffer: CVPixelBuffer) -> Float {
        guard CVPixelBufferGetPlaneCount(pixelBuffer) >= 1 else { return 10.0 }
        CVPixelBufferLockBaseAddress(pixelBuffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(pixelBuffer, .readOnly) }

        guard let base = CVPixelBufferGetBaseAddressOfPlane(pixelBuffer, 0) else { return 10.0 }
        let w = CVPixelBufferGetWidthOfPlane(pixelBuffer, 0)
        let h = CVPixelBufferGetHeightOfPlane(pixelBuffer, 0)
        let stride = CVPixelBufferGetBytesPerRowOfPlane(pixelBuffer, 0)
        guard w > 32, h > 32 else { return 10.0 }

        let yPtr = base.assumingMemoryBound(to: UInt8.self)
        let stepX = max(4, w / 64)
        let stepY = max(4, h / 48)
        let xStart = w / 8
        let xEnd = w - xStart - stepX
        let yStart = h / 8
        let yEnd = h - yStart - stepY

        var sum: Float = 0
        var count = 0
        var y = yStart
        while y < yEnd {
            let row = y * stride
            let rowUp = (y - 2) * stride
            let rowDn = (y + 2) * stride
            var x = xStart
            while x < xEnd {
                let c = Float(yPtr[row + x])
                let lap = abs(4 * c - Float(yPtr[row + x - 2]) - Float(yPtr[row + x + 2]) - Float(yPtr[rowUp + x]) - Float(yPtr[rowDn + x]))
                sum += lap
                count += 1
                x += stepX
            }
            y += stepY
        }
        return count > 0 ? (sum / Float(count)) : 10.0
    }

    private static func extractDepthMM(from pixelBuffer: CVPixelBuffer?) -> (data: [UInt16], width: Int, height: Int)? {
        guard let pixelBuffer,
              CVPixelBufferGetPixelFormatType(pixelBuffer) == kCVPixelFormatType_DepthFloat32 else { return nil }
        CVPixelBufferLockBaseAddress(pixelBuffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(pixelBuffer, .readOnly) }

        guard let base = CVPixelBufferGetBaseAddress(pixelBuffer) else { return nil }
        let w = CVPixelBufferGetWidth(pixelBuffer)
        let h = CVPixelBufferGetHeight(pixelBuffer)
        let floatsPerRow = CVPixelBufferGetBytesPerRow(pixelBuffer) / MemoryLayout<Float32>.stride
        let src = base.assumingMemoryBound(to: Float32.self)

        var out = [UInt16](repeating: 0, count: w * h)
        for y in 0..<h {
            let srcRow = y * floatsPerRow
            let dstRow = y * w
            for x in 0..<w {
                let m = src[srcRow + x]
                if m.isFinite && m > 0.08 && m < 12.0 {
                    out[dstRow + x] = UInt16(min(65535, Int((m * 1000.0).rounded())))
                }
            }
        }
        return (out, w, h)
    }

    /// Evicts the least-sharp frame inside the most crowded spatial/angular pair so coverage stays even on long scans.
    private func evictMostRedundantFrame() {
        guard currentRoomFrames.count > 4 else { return }
        var bestIdx = 1
        var minScore: Float = .greatestFiniteMagnitude
        let count = currentRoomFrames.count

        for i in 1..<(count - 1) {
            let cur = currentRoomFrames[i]
            var nearestGap: Float = .greatestFiniteMagnitude
            // Compare against a strided neighborhood across the whole room (catches loop revisits too)
            let startJ = max(0, i - 40)
            let endJ = min(count, i + 40)
            for j in startJ..<endJ where j != i {
                let other = currentRoomFrames[j]
                let posGap = simd_distance(cur.position, other.position)
                let angGap = 1.0 - max(-1, min(1, simd_dot(cur.forward, other.forward)))
                let combined = posGap + angGap * 1.6
                if combined < nearestGap { nearestGap = combined }
            }
            // Prefer keeping sharper frames when two views overlap closely
            let keepValue = nearestGap * (0.65 + 0.35 * min(2.0, cur.sharpness))
            if keepValue < minScore {
                minScore = keepValue
                bestIdx = i
            }
        }
        let evicted = currentRoomFrames.remove(at: bestIdx)
        removeFrameFiles(for: evicted)
    }

    private func handleCapturedRoomData(_ data: CapturedRoomData?, error: Error?, generation: Int) {
        guard generation == sessionGeneration else { return }

        let capturedFrames = pendingStopFrames
        let capturedMeshes = pendingStopMeshChunks
        let startPos = pendingStopStartPos
        let startYaw = pendingStopStartYaw
        let postAction = pendingAutoAction
        pendingStopFrames = []
        pendingStopMeshChunks = []
        pendingAutoAction = .idle
        isAwaitingCaptureStop = false

        guard error == nil, let data else {
            for f in capturedFrames { removeFrameFiles(for: f) }
            for m in capturedMeshes { try? FileManager.default.removeItem(at: m.fileURL(in: meshesDir)) }
            shouldPromptBuildWhenDone = false
            status = "Room scan didn't complete — try again."
            return
        }

        // Capture a world-map checkpoint immediately while AR tracking is hot
        captureWorldMapCheckpoint()

        let assignedRoomNumber = nextRoomNumber
        nextRoomNumber += 1
        processingRoomCount += 1

        // Seamless 1-tap chaining: start scanning the next room immediately while this one builds in the background
        if postAction == .startNextRoom {
            startRoom()
        }

        Task {
            defer {
                if self.sessionGeneration == generation {
                    self.processingRoomCount = max(0, self.processingRoomCount - 1)
                    if self.processingRoomCount == 0 && self.shouldPromptBuildWhenDone && !self.isScanning {
                        self.shouldPromptBuildWhenDone = false
                        if !self.scannedRooms.isEmpty {
                            self.onReadyToPromptBuild?()
                        }
                    }
                }
            }

            do {
                let builder = RoomBuilder(options: [.beautifyObjects])
                let room = try await builder.capturedRoom(from: data)
                guard self.sessionGeneration == generation else { return }

                guard !room.walls.isEmpty, !capturedFrames.isEmpty else {
                    for f in capturedFrames { self.removeFrameFiles(for: f) }
                    for m in capturedMeshes { try? FileManager.default.removeItem(at: m.fileURL(in: self.meshesDir)) }
                    if !self.isScanning {
                        self.status = "Not enough walls captured — try scanning this room again."
                    }
                    return
                }

                let labelName = Self.bestName(for: room, fallbackIndex: assignedRoomNumber)
                let entry = ScannedRoomEntry(
                    id: UUID(),
                    room: room,
                    startPosition: startPos,
                    startYaw: startYaw,
                    frames: capturedFrames,
                    meshChunks: capturedMeshes,
                    displayName: labelName,
                    previewSegments: Self.extractPreviewSegments(from: room)
                )
                self.scannedRooms.append(entry)
                self.persistRoomToDraft(entry)
                self.notifyFeedback.notificationOccurred(.success)

                if !self.isScanning {
                    self.status = "Added \(labelName). Walk into the next room or tap Build."
                }
            } catch {
                guard self.sessionGeneration == generation else { return }
                for f in capturedFrames { self.removeFrameFiles(for: f) }
                if !self.isScanning {
                    self.status = "Couldn't process room: \(error.localizedDescription)"
                }
            }
        }
    }

    static func extractPreviewSegments(from room: CapturedRoom) -> [WallSegment2D] {
        room.walls.compactMap { wall in
            let w = wall.dimensions.x
            let h = wall.dimensions.y
            guard w > 0.05 else { return nil }
            let c = SIMD3<Float>(wall.transform.columns.3.x, wall.transform.columns.3.y, wall.transform.columns.3.z)
            let r = SIMD3<Float>(wall.transform.columns.0.x, wall.transform.columns.0.y, wall.transform.columns.0.z)
            let a = c - r * (w * 0.5)
            let b = c + r * (w * 0.5)
            return WallSegment2D(ax: a.x, az: a.z, bx: b.x, bz: b.z, minY: c.y - h * 0.5, maxY: c.y + h * 0.5)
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
            guard let self else { return }
            self.handleCapturedRoomData(roomDataForProcessing, error: error, generation: self.sessionGeneration)
        }
        return false
    }

    nonisolated func captureView(didPresent processedResult: CapturedRoom, error: Error?) {}
}
