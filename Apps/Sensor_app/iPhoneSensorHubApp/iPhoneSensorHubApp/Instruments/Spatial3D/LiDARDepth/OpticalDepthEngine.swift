import Foundation
import Combine
import ARKit
@preconcurrency import AVFoundation
import UIKit
import simd
import Darwin

enum OpticalMode: String, CaseIterable, Identifiable {
    case lidarAR = "LiDAR"
    case photometerSweep = "4-Lens"
    case lightMeter = "Light Meter"
    case multiCamDual = "Dual Cam"
    case trueDepthFace = "TrueDepth"
    case off = "Off"

    var id: String { rawValue }
}

nonisolated enum PointCloudExportFormat: String, CaseIterable, Identifiable {
    case ply = "PLY"
    case xyz = "XYZ"
    case asc = "ASC"
    case pts = "PTS"

    var id: String { rawValue }
    var fileExtension: String { rawValue.lowercased() }
}

enum LightMeterPriority: String, CaseIterable, Identifiable {
    case aperturePriority = "Av (Solve Shutter)"
    case shutterPriority = "Tv (Solve f-Stop)"
    case isoPriority = "Solve ISO"

    var id: String { rawValue }
}

struct ScannedPoint3D: Sendable {
    let x: Float
    let y: Float
    let z: Float
    let r: UInt8
    let g: UInt8
    let b: UInt8
}

struct CameraPhotometerReading: Identifiable {
    let id: String
    let label: String
    let positionLabel: String
    let lux: Double
    let footCandles: Double
    let ev100: Double
    let iso: Float
    let shutterSeconds: Double
    let aperture: Float
    let kelvin: Float
    let tint: Float
    let mireds: Double
    let redGain: Float
    let greenGain: Float
    let blueGain: Float
    let focusPosition: Float
    let updatedAt: Date
}

struct BlendshapeMetric: Identifiable, Sendable {
    let id: String
    let label: String
    let value: Float
}

private final class DepthRenderThrottle: @unchecked Sendable {
    private nonisolated let lock = NSLock()
    private nonisolated(unsafe) var lastTime: CFTimeInterval = 0

    nonisolated init() {}

    nonisolated func shouldRender(minInterval: CFTimeInterval) -> Bool {
        let now = CACurrentMediaTime()
        lock.lock()
        defer { lock.unlock() }
        if now - lastTime >= minInterval {
            lastTime = now
            return true
        }
        return false
    }
}

private final class PointCloudAccumulator: @unchecked Sendable {
    nonisolated private struct VoxelKey: Hashable, Sendable {
        let x: Int
        let y: Int
        let z: Int
    }

    private nonisolated let lock = NSLock()
    private nonisolated(unsafe) var isRecording: Bool = false
    private nonisolated(unsafe) var points: [ScannedPoint3D] = []
    private nonisolated(unsafe) var occupiedVoxels: Set<VoxelKey> = []
    private nonisolated(unsafe) var lastCaptureTime: CFTimeInterval = 0
    private let maxPoints: Int = 140_000
    private let voxelSizeM: Float = 0.02

    nonisolated init() {}

    nonisolated func setRecording(_ active: Bool) {
        lock.lock()
        isRecording = active
        lock.unlock()
    }

    nonisolated func clear() {
        lock.lock()
        points.removeAll(keepingCapacity: false)
        occupiedVoxels.removeAll(keepingCapacity: false)
        lock.unlock()
    }

    nonisolated func currentCount() -> Int {
        lock.lock()
        defer { lock.unlock() }
        return points.count
    }

    nonisolated func snapshot() -> [ScannedPoint3D] {
        lock.lock()
        defer { lock.unlock() }
        return points
    }

    nonisolated func ingestFrame(_ frame: ARFrame, maxRangeM: Float) -> Int? {
        let now = CACurrentMediaTime()
        lock.lock()
        let active = isRecording
        let canCapture = active && (now - lastCaptureTime >= 0.20) && (points.count < maxPoints)
        if canCapture { lastCaptureTime = now }
        lock.unlock()

        guard canCapture, let depthData = frame.smoothedSceneDepth ?? frame.sceneDepth else { return nil }
        let depthMap = depthData.depthMap
        let capturedImg = frame.capturedImage

        CVPixelBufferLockBaseAddress(depthMap, .readOnly)
        CVPixelBufferLockBaseAddress(capturedImg, .readOnly)
        defer {
            CVPixelBufferUnlockBaseAddress(depthMap, .readOnly)
            CVPixelBufferUnlockBaseAddress(capturedImg, .readOnly)
        }

        let dWidth = CVPixelBufferGetWidth(depthMap)
        let dHeight = CVPixelBufferGetHeight(depthMap)
        let dStride = CVPixelBufferGetBytesPerRow(depthMap) / MemoryLayout<Float32>.size
        guard let dBase = CVPixelBufferGetBaseAddress(depthMap) else { return nil }
        let dPtr = dBase.assumingMemoryBound(to: Float32.self)

        let yWidth = CVPixelBufferGetWidthOfPlane(capturedImg, 0)
        let yHeight = CVPixelBufferGetHeightOfPlane(capturedImg, 0)
        let yStride = CVPixelBufferGetBytesPerRowOfPlane(capturedImg, 0)
        let uvWidth = CVPixelBufferGetWidthOfPlane(capturedImg, 1)
        let uvHeight = CVPixelBufferGetHeightOfPlane(capturedImg, 1)
        let uvStride = CVPixelBufferGetBytesPerRowOfPlane(capturedImg, 1)
        let yBase = CVPixelBufferGetBaseAddressOfPlane(capturedImg, 0)?.assumingMemoryBound(to: UInt8.self)
        let uvBase = CVPixelBufferGetBaseAddressOfPlane(capturedImg, 1)?.assumingMemoryBound(to: UInt8.self)

        let imgRes = frame.camera.imageResolution
        let intrinsics = frame.camera.intrinsics
        let scaleX = Float(imgRes.width) / Float(dWidth)
        let scaleY = Float(imgRes.height) / Float(dHeight)
        let fx = intrinsics.columns.0.x / scaleX
        let fy = intrinsics.columns.1.y / scaleY
        let cx = intrinsics.columns.2.x / scaleX
        let cy = intrinsics.columns.2.y / scaleY
        let camTransform = frame.camera.transform

        var batch: [(VoxelKey, ScannedPoint3D)] = []
        var frameVoxels: Set<VoxelKey> = []
        batch.reserveCapacity(1600)
        frameVoxels.reserveCapacity(1600)
        let invVoxel: Float = 1.0 / voxelSizeM
        let step = 4

        for v in stride(from: 0, to: dHeight, by: step) {
            let rowStart = v * dStride
            for u in stride(from: 0, to: dWidth, by: step) {
                let z = dPtr[rowStart + u]
                guard z.isFinite, z >= 0.15, z <= maxRangeM else { continue }

                // ARKit camera coordinates: +X right, +Y up, -Z forward
                let camX = (Float(u) - cx) * z / fx
                let camY = -((Float(v) - cy) * z / fy)
                let camZ = -z

                let worldPos = camTransform * SIMD4<Float>(camX, camY, camZ, 1.0)
                guard worldPos.x.isFinite, worldPos.y.isFinite, worldPos.z.isFinite else { continue }
                let voxel = VoxelKey(
                    x: Int(floor(worldPos.x * invVoxel)),
                    y: Int(floor(worldPos.y * invVoxel)),
                    z: Int(floor(worldPos.z * invVoxel))
                )
                guard frameVoxels.insert(voxel).inserted else { continue }

                var rVal: UInt8 = 180
                var gVal: UInt8 = 190
                var bVal: UInt8 = 200

                if let yBase, let uvBase, yWidth > 0, yHeight > 0, uvWidth > 0, uvHeight > 0 {
                    let imgU = Swift.min(yWidth - 1, Swift.max(0, Int(Float(u) * Float(yWidth) / Float(dWidth))))
                    let imgV = Swift.min(yHeight - 1, Swift.max(0, Int(Float(v) * Float(yHeight) / Float(dHeight))))
                    let ySample = Float(yBase[imgV * yStride + imgU])
                    let uvU = Swift.min(uvWidth - 1, imgU / 2)
                    let uvV = Swift.min(uvHeight - 1, imgV / 2)
                    let cb = Float(uvBase[uvV * uvStride + uvU * 2]) - 128.0
                    let cr = Float(uvBase[uvV * uvStride + uvU * 2 + 1]) - 128.0

                    let rF = ySample + 1.402 * cr
                    let gF = ySample - 0.344136 * cb - 0.714136 * cr
                    let bF = ySample + 1.772 * cb
                    rVal = UInt8(Swift.max(0, Swift.min(255, Int(rF))))
                    gVal = UInt8(Swift.max(0, Swift.min(255, Int(gF))))
                    bVal = UInt8(Swift.max(0, Swift.min(255, Int(bF))))
                }

                batch.append((voxel, ScannedPoint3D(x: worldPos.x, y: worldPos.y, z: worldPos.z, r: rVal, g: gVal, b: bVal)))
            }
        }

        lock.lock()
        if isRecording {
            for (voxel, pt) in batch {
                guard points.count < maxPoints else { break }
                if occupiedVoxels.insert(voxel).inserted {
                    points.append(pt)
                }
            }
        }
        let total = points.count
        lock.unlock()
        return total
    }
}

@MainActor
final class OpticalDepthManager: NSObject, ObservableObject, ARSessionDelegate {
    @Published var mode: OpticalMode = .off
    @Published var statusText: String = "Select an Optical Mode to engage camera or LiDAR"

    // LiDAR Depth Heatmap & 3D Object Scanner
    @Published var depthBitmap: UIImage? = nil
    @Published var centerDistanceM: Float? = nil
    @Published var minDistanceM: Float? = nil
    @Published var maxDistanceM: Float? = nil
    @Published var arAmbientLumens: Double? = nil
    @Published var arColorTempKelvin: Double? = nil

    @Published var isScanning3D: Bool = false
    @Published var scanMaxRangeM: Float = 2.5 {
        didSet {
            scanRangeLock.lock()
            scanMaxRangeMirror = scanMaxRangeM
            scanRangeLock.unlock()
        }
    }
    @Published var scannedPointCount: Int = 0
    @Published var selectedExportFormat: PointCloudExportFormat = .ply
    @Published var exportedScanURL: URL? = nil
    @Published var scanStatusText: String = "Ready to scan object point cloud"

    // 4-Lens & Dual MultiCam Photometer outputs
    @Published var lensReadings: [String: CameraPhotometerReading] = [:]
    @Published var activeSweepLensName: String = "--"

    // Light Meter Calculator (driven by live Lux / EV100)
    @Published var lightMeterPriority: LightMeterPriority = .aperturePriority
    @Published var meterISO: Double = 100.0
    @Published var meterAperture: Double = 2.8
    @Published var meterShutterSeconds: Double = 1.0 / 125.0
    @Published var meterEVComp: Double = 0.0
    @Published var meterUseManualLux: Bool = false
    @Published var meterManualLux: Double = 320.0

    // TrueDepth Front Face Telemetry
    @Published var faceDetected: Bool = false
    @Published var faceDistanceMM: Float? = nil
    @Published var gazeVector: SIMD3<Float> = .zero
    @Published var blendshapes: [BlendshapeMetric] = []

    static let standardISOs: [Double] = [50, 100, 200, 400, 800, 1600, 3200, 6400, 12800]
    static let standardApertures: [Double] = [1.4, 1.8, 2.0, 2.8, 4.0, 5.6, 8.0, 11.0, 16.0, 22.0]
    static let standardShutters: [Double] = [30, 15, 8, 4, 2, 1, 0.5, 0.25, 1/8, 1/15, 1/30, 1/60, 1/125, 1/250, 1/500, 1/1000, 1/2000, 1/4000, 1/8000]

    private var arSession: ARSession?
    private var captureSession: AVCaptureSession?
    private var activeDevices: [(id: String, label: String, posLabel: String, device: AVCaptureDevice)] = []
    private var sampleTimer: Timer?
    private var sweepTimer: Timer?
    private var sweepIndex: Int = 0
    private var pipelineGeneration: Int = 0
    private nonisolated let depthThrottle = DepthRenderThrottle()
    private nonisolated let pointCloudStore = PointCloudAccumulator()
    private nonisolated let scanRangeLock = NSLock()
    private nonisolated(unsafe) var scanMaxRangeMirror: Float = 2.5
    weak var sharedContext: SharedSensorContext?

    private let sweepDefinitions: [(id: String, label: String, posLabel: String, type: AVCaptureDevice.DeviceType, pos: AVCaptureDevice.Position)] = [
        ("back-wide", "Main 48MP", "REAR", .builtInWideAngleCamera, .back),
        ("back-ultra", "Ultra Wide", "REAR", .builtInUltraWideCamera, .back),
        ("back-tele", "Telephoto", "REAR", .builtInTelephotoCamera, .back),
        ("front-true", "TrueDepth", "FRONT", .builtInWideAngleCamera, .front)
    ]

    var activeLuxForLightMeter: Double {
        if meterUseManualLux { return Swift.max(0.1, meterManualLux) }
        if let main = lensReadings["back-wide"]?.lux { return Swift.max(0.1, main) }
        if let any = lensReadings.values.first?.lux { return Swift.max(0.1, any) }
        if let lm = arAmbientLumens { return Swift.max(0.1, lm) }
        return Swift.max(0.1, meterManualLux)
    }

    var activeEV100ForLightMeter: Double {
        let lux = activeLuxForLightMeter
        return Darwin.log2(Swift.max(lux, 0.05) / 2.5) + meterEVComp
    }

    func computedExposureResult() -> (iso: Double, aperture: Double, shutter: Double, ev100: Double) {
        let ev100 = activeEV100ForLightMeter
        switch lightMeterPriority {
        case .aperturePriority:
            // EV100 = log2(N^2 / t) - log2(ISO / 100) => t = N^2 / (2^EV100 * (ISO/100))
            let denom = Darwin.pow(2.0, ev100) * (meterISO / 100.0)
            let t = (meterAperture * meterAperture) / Swift.max(denom, 1e-6)
            return (meterISO, meterAperture, Swift.max(1.0 / 16000.0, Swift.min(60.0, t)), ev100)
        case .shutterPriority:
            // N = sqrt(t * 2^EV100 * (ISO/100))
            let nSq = meterShutterSeconds * Darwin.pow(2.0, ev100) * (meterISO / 100.0)
            let n = Darwin.sqrt(Swift.max(0.5, nSq))
            return (meterISO, Swift.max(1.0, Swift.min(64.0, n)), meterShutterSeconds, ev100)
        case .isoPriority:
            // ISO = 100 * (N^2 / t) / 2^EV100
            let reqISO = 100.0 * ((meterAperture * meterAperture) / Swift.max(meterShutterSeconds, 1e-6)) / Swift.max(Darwin.pow(2.0, ev100), 1e-6)
            return (Swift.max(25.0, Swift.min(51200.0, reqISO)), meterAperture, meterShutterSeconds, ev100)
        }
    }

    static func formatShutter(_ sec: Double) -> String {
        if sec >= 0.75 {
            return sec >= 10 ? String(format: "%.0fs", sec) : String(format: "%.1fs", sec)
        }
        let denom = Swift.max(1.0, (1.0 / Swift.max(sec, 1e-6)).rounded())
        return "1/\(Int(denom))s"
    }

    func setMode(_ newMode: OpticalMode, keepScanning: Bool = false) {
        if mode == newMode {
            if newMode == .off {
                stopAllPipelines()
            }
            return
        }
        stopAllPipelines()
        // Release any previous optical tab lease BEFORE acquiring the new tab lease
        // so switching modes (e.g., TrueDepth -> LiDAR) never self-revokes to .off.
        releaseAllOpticalLeases()
        mode = newMode
        let gen = pipelineGeneration

        switch newMode {
        case .off:
            statusText = "Optical pipeline paused"
        case .lidarAR:
            sharedContext?.acquireResources([.arSession], ownerID: "instrument.lidarDepth", label: "LiDAR / Optical") { [weak self] in
                self?.setMode(.off)
            }
            requestCameraAndRun(generation: gen) {
                self.startLiDARSession(generation: gen)
                if keepScanning { self.begin3DPointCapture() }
            }
        case .photometerSweep:
            sharedContext?.acquireResources([.camera], ownerID: "instrument.lightMeter", label: "4-Lens Photometer") { [weak self] in
                self?.setMode(.off)
            }
            requestCameraAndRun(generation: gen) { self.startPhotometerSweep(generation: gen) }
        case .lightMeter:
            sharedContext?.acquireResources([.camera], ownerID: "instrument.lightMeter", label: "Light Meter") { [weak self] in
                self?.setMode(.off)
            }
            requestCameraAndRun(generation: gen) { self.startSingleLensMeter(generation: gen) }
        case .multiCamDual:
            sharedContext?.acquireResources([.camera], ownerID: "instrument.lidarDepth", label: "Dual MultiCam") { [weak self] in
                self?.setMode(.off)
            }
            requestCameraAndRun(generation: gen) { self.startDualMultiCam(generation: gen) }
        case .trueDepthFace:
            sharedContext?.acquireResources([.arSession], ownerID: "instrument.trueDepth", label: "TrueDepth Face") { [weak self] in
                self?.setMode(.off)
            }
            requestCameraAndRun(generation: gen) { self.startTrueDepthFaceSession(generation: gen) }
        }
    }

    private func releaseAllOpticalLeases() {
        sharedContext?.releaseResources(ownerID: "instrument.lidarDepth")
        sharedContext?.releaseResources(ownerID: "instrument.trueDepth")
        sharedContext?.releaseResources(ownerID: "instrument.lightMeter")
    }

    private func requestCameraAndRun(generation gen: Int, _ action: @escaping @MainActor () -> Void) {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            guard pipelineGeneration == gen, mode != .off else { return }
            action()
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { granted in
                Task { @MainActor [weak self] in
                    guard let self, self.pipelineGeneration == gen, self.mode != .off else { return }
                    if granted {
                        action()
                    } else {
                        self.statusText = "Camera Permission Denied"
                        self.mode = .off
                        self.sharedContext?.releaseResources(ownerID: "instrument.lidarDepth"); sharedContext?.releaseResources(ownerID: "instrument.trueDepth"); sharedContext?.releaseResources(ownerID: "instrument.lightMeter")
                    }
                }
            }
        default:
            statusText = "Enable Camera access in Settings"
            mode = .off
            sharedContext?.releaseResources(ownerID: "instrument.lidarDepth"); sharedContext?.releaseResources(ownerID: "instrument.trueDepth"); sharedContext?.releaseResources(ownerID: "instrument.lightMeter")
        }
    }

    func stopAllPipelines() {
        pipelineGeneration &+= 1
        stop3DObjectScan()
        sampleTimer?.invalidate(); sampleTimer = nil
        sweepTimer?.invalidate(); sweepTimer = nil
        arSession?.pause()
        arSession?.delegate = nil
        arSession = nil
        activeDevices.removeAll()

        if let sessionToStop = captureSession {
            captureSession = nil
            SharedCameraQueue.queue.async {
                if sessionToStop.isRunning { sessionToStop.stopRunning() }
            }
        }
    }

    // MARK: LiDAR 3D Object Scan & Point Cloud Export (ASC / XYZ / PTS / PLY)

    func start3DObjectScan() {
        if mode != .lidarAR {
            setMode(.lidarAR, keepScanning: true)
            return
        }
        begin3DPointCapture()
    }

    private func begin3DPointCapture() {
        exportedScanURL = nil
        pointCloudStore.clear()
        scannedPointCount = 0
        pointCloudStore.setRecording(true)
        isScanning3D = true
        scanStatusText = "Scanning 3D points... Move steadily around object"
    }

    func stop3DObjectScan() {
        pointCloudStore.setRecording(false)
        isScanning3D = false
        scannedPointCount = pointCloudStore.currentCount()
        if scannedPointCount > 0 {
            scanStatusText = "Captured \(scannedPointCount) 3D points. Choose format to export."
        }
    }

    func clear3DScan() {
        stop3DObjectScan()
        pointCloudStore.clear()
        scannedPointCount = 0
        exportedScanURL = nil
        scanStatusText = "Point cloud buffer cleared"
    }

    func exportPointCloud(format: PointCloudExportFormat) {
        let pts = pointCloudStore.snapshot()
        guard !pts.isEmpty else {
            scanStatusText = "No points captured yet. Run a 3D scan first."
            return
        }
        selectedExportFormat = format
        scanStatusText = "Exporting \(pts.count) points to .\(format.fileExtension)..."

        Task.detached(priority: .userInitiated) {
            let stamp = Int(Date().timeIntervalSince1970)
            let dir = LocalLogLibraryManager.logsDirectoryURL()
            let fileURL = dir.appendingPathComponent("lidar_scan_\(stamp).\(format.fileExtension)")

            var out = String()
            out.reserveCapacity(pts.count * 44)

            switch format {
            case .ply:
                out += "ply\n"
                out += "format ascii 1.0\n"
                out += "comment Generated by iPhone Sensor Hub LiDAR Scanner\n"
                out += "element vertex \(pts.count)\n"
                out += "property float x\nproperty float y\nproperty float z\n"
                out += "property uchar red\nproperty uchar green\nproperty uchar blue\n"
                out += "end_header\n"
                for p in pts {
                    out += String(format: "%.4f %.4f %.4f %d %d %d\n", p.x, p.y, p.z, p.r, p.g, p.b)
                }
            case .xyz:
                for p in pts {
                    out += String(format: "%.4f %.4f %.4f\n", p.x, p.y, p.z)
                }
            case .asc:
                for p in pts {
                    out += String(format: "%.4f %.4f %.4f %d %d %d\n", p.x, p.y, p.z, p.r, p.g, p.b)
                }
            case .pts:
                out += "\(pts.count)\n"
                for p in pts {
                    // Leica PTS format: X Y Z Intensity R G B
                    out += String(format: "%.4f %.4f %.4f 255 %d %d %d\n", p.x, p.y, p.z, p.r, p.g, p.b)
                }
            }

            do {
                try out.write(to: fileURL, atomically: true, encoding: .utf8)
                await MainActor.run {
                    self.exportedScanURL = fileURL
                    self.sharedContext?.logLibrary?.refreshFiles()
                    self.scanStatusText = "Exported \(pts.count) pts -> \(fileURL.lastPathComponent)"
                }
            } catch {
                await MainActor.run {
                    self.scanStatusText = "Export failed: \(error.localizedDescription)"
                }
            }
        }
    }

    private func startLiDARSession(generation gen: Int) {
        guard ARWorldTrackingConfiguration.supportsFrameSemantics(.sceneDepth) else {
            statusText = "LiDAR Scanner unavailable (Requires iPhone Pro)"
            mode = .off
            sharedContext?.releaseResources(ownerID: "instrument.lidarDepth"); sharedContext?.releaseResources(ownerID: "instrument.trueDepth"); sharedContext?.releaseResources(ownerID: "instrument.lightMeter")
            return
        }
        // Wait for any previous AVCaptureSession stop queued on SharedCameraQueue to finish before starting ARKit.
        SharedCameraQueue.queue.async { [weak self] in
            Task { @MainActor [weak self] in
                guard let self, self.pipelineGeneration == gen, self.mode == .lidarAR else { return }
                let session = ARSession()
                session.delegate = self
                let config = ARWorldTrackingConfiguration()
                config.frameSemantics = ARWorldTrackingConfiguration.supportsFrameSemantics(.smoothedSceneDepth)
                    ? .smoothedSceneDepth
                    : .sceneDepth
                config.isLightEstimationEnabled = true
                session.run(config, options: [.resetTracking])
                self.arSession = session
                self.statusText = "Streaming Float32 LiDAR Depth & 3D Point Engine"
            }
        }
    }

    private func startTrueDepthFaceSession(generation gen: Int) {
        guard ARFaceTrackingConfiguration.isSupported else {
            statusText = "TrueDepth Face Tracking unavailable"
            mode = .off
            sharedContext?.releaseResources(ownerID: "instrument.lidarDepth"); sharedContext?.releaseResources(ownerID: "instrument.trueDepth"); sharedContext?.releaseResources(ownerID: "instrument.lightMeter")
            return
        }
        SharedCameraQueue.queue.async { [weak self] in
            Task { @MainActor [weak self] in
                guard let self, self.pipelineGeneration == gen, self.mode == .trueDepthFace else { return }
                let session = ARSession()
                session.delegate = self
                let config = ARFaceTrackingConfiguration()
                config.isLightEstimationEnabled = true
                session.run(config, options: [.resetTracking])
                self.arSession = session
                self.statusText = "Tracking Front TrueDepth Face & Gaze (Mirror-Corrected)"
            }
        }
    }

    private func startSingleLensMeter(generation gen: Int) {
        statusText = "Live Light Meter (Rear Main 48MP Photometry)"
        activateSweepLens(at: 0, generation: gen)
        sampleTimer = Timer.scheduledTimer(withTimeInterval: 0.20, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, self.pipelineGeneration == gen, self.mode == .lightMeter else { return }
                self.sampleActiveDevices()
            }
        }
    }

    private func startPhotometerSweep(generation gen: Int) {
        statusText = "Sweeping all 4 lenses (1.3s per lens)..."
        sweepIndex = 0
        activateSweepLens(at: 0, generation: gen)
        sweepTimer = Timer.scheduledTimer(withTimeInterval: 1.3, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, self.pipelineGeneration == gen, self.mode == .photometerSweep else { return }
                self.sweepIndex = (self.sweepIndex + 1) % self.sweepDefinitions.count
                self.activateSweepLens(at: self.sweepIndex, generation: gen)
            }
        }
        sampleTimer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, self.pipelineGeneration == gen, self.mode == .photometerSweep else { return }
                self.sampleActiveDevices()
            }
        }
    }

    private func activateSweepLens(at index: Int, generation gen: Int) {
        let def = sweepDefinitions[index]
        guard let device = AVCaptureDevice.default(def.type, for: .video, position: def.pos) else {
            activeSweepLensName = "\(def.label) (N/A)"
            return
        }
        activeSweepLensName = def.label
        activeDevices = [(def.id, def.label, def.posLabel, device)]

        let oldSession = captureSession
        let newSession = AVCaptureSession()
        captureSession = newSession

        SharedCameraQueue.queue.async { [weak self] in
            if let oldSession, oldSession.isRunning { oldSession.stopRunning() }
            newSession.beginConfiguration()
            newSession.sessionPreset = .low
            if let input = try? AVCaptureDeviceInput(device: device), newSession.canAddInput(input) {
                newSession.addInput(input)
            }
            let output = AVCaptureVideoDataOutput()
            if newSession.canAddOutput(output) { newSession.addOutput(output) }
            newSession.commitConfiguration()
            Task { @MainActor [weak self] in
                guard let self, self.pipelineGeneration == gen, self.captureSession === newSession else { return }
                SharedCameraQueue.queue.async {
                    newSession.startRunning()
                }
            }
        }
    }

    private func startDualMultiCam(generation gen: Int) {
        guard AVCaptureMultiCamSession.isMultiCamSupported else {
            statusText = "MultiCam unavailable — switching to 4-Lens Sweep"
            setMode(.photometerSweep)
            return
        }
        guard let backDevice = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
              let frontDevice = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front) else {
            statusText = "Dual cameras unavailable"
            mode = .off
            sharedContext?.releaseResources(ownerID: "instrument.lidarDepth"); sharedContext?.releaseResources(ownerID: "instrument.trueDepth"); sharedContext?.releaseResources(ownerID: "instrument.lightMeter")
            return
        }

        statusText = "Live Dual MultiCam (Rear Main + Front TrueDepth)"
        activeSweepLensName = "Main + Front Simultaneous"
        activeDevices = [
            ("back-wide", "Main 48MP", "REAR", backDevice),
            ("front-true", "TrueDepth", "FRONT", frontDevice)
        ]

        let multiSession = AVCaptureMultiCamSession()
        captureSession = multiSession

        SharedCameraQueue.queue.async { [weak self] in
            multiSession.beginConfiguration()
            for dev in [backDevice, frontDevice] {
                if let input = try? AVCaptureDeviceInput(device: dev), multiSession.canAddInput(input) {
                    multiSession.addInputWithNoConnections(input)
                    let out = AVCaptureVideoDataOutput()
                    if multiSession.canAddOutput(out) {
                        multiSession.addOutputWithNoConnections(out)
                        if let port = input.ports(for: .video, sourceDeviceType: dev.deviceType, sourceDevicePosition: dev.position).first {
                            let conn = AVCaptureConnection(inputPorts: [port], output: out)
                            if multiSession.canAddConnection(conn) { multiSession.addConnection(conn) }
                        }
                    }
                }
            }
            multiSession.commitConfiguration()
            Task { @MainActor [weak self] in
                guard let self, self.pipelineGeneration == gen, self.captureSession === multiSession else { return }
                SharedCameraQueue.queue.async {
                    multiSession.startRunning()
                }
            }
        }

        sampleTimer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, self.pipelineGeneration == gen, self.mode == .multiCamDual else { return }
                self.sampleActiveDevices()
            }
        }
    }

    private func sampleActiveDevices() {
        for item in activeDevices {
            let dev = item.device
            let duration = CMTimeGetSeconds(dev.exposureDuration)
            guard duration > 0, dev.iso > 0, dev.lensAperture > 0 else { continue }

            let nSq = Double(dev.lensAperture * dev.lensAperture)
            let ev100 = Darwin.log2(nSq / duration) - Darwin.log2(Double(dev.iso) / 100.0)
            let lux = 2.5 * Darwin.pow(2.0, ev100)

            let rawGains = dev.deviceWhiteBalanceGains
            let maxG = dev.maxWhiteBalanceGain
            let safeGains = AVCaptureDevice.WhiteBalanceGains(
                redGain: Swift.max(1.0, Swift.min(rawGains.redGain, maxG)),
                greenGain: Swift.max(1.0, Swift.min(rawGains.greenGain, maxG)),
                blueGain: Swift.max(1.0, Swift.min(rawGains.blueGain, maxG))
            )
            let tempTint = dev.temperatureAndTintValues(for: safeGains)
            let safeKelvin = Swift.max(Double(tempTint.temperature), 1000.0)
            let mireds = 1_000_000.0 / safeKelvin
            let footCandles = lux / 10.7639

            lensReadings[item.id] = CameraPhotometerReading(
                id: item.id,
                label: item.label,
                positionLabel: item.posLabel,
                lux: lux,
                footCandles: footCandles,
                ev100: ev100,
                iso: dev.iso,
                shutterSeconds: duration,
                aperture: dev.lensAperture,
                kelvin: tempTint.temperature,
                tint: tempTint.tint,
                mireds: mireds,
                redGain: safeGains.redGain,
                greenGain: safeGains.greenGain,
                blueGain: safeGains.blueGain,
                focusPosition: dev.lensPosition,
                updatedAt: Date()
            )
        }
    }

    nonisolated func session(_ session: ARSession, didFailWithError error: Error) {
        let msg = error.localizedDescription
        Task { @MainActor [weak self] in
            guard let self, self.arSession === session else { return }
            self.statusText = "AR Session Error: \(msg)"
            self.stopAllPipelines()
            self.mode = .off
            self.sharedContext?.releaseResources(ownerID: "instrument.lidarDepth"); sharedContext?.releaseResources(ownerID: "instrument.trueDepth"); sharedContext?.releaseResources(ownerID: "instrument.lightMeter")
        }
    }

    nonisolated func session(_ session: ARSession, didUpdate frame: ARFrame) {
        // Accumulate 3D LiDAR point cloud using user-selected max range
        scanRangeLock.lock()
        let rangeM = scanMaxRangeMirror
        scanRangeLock.unlock()
        if let newCount = pointCloudStore.ingestFrame(frame, maxRangeM: Swift.max(0.5, rangeM)) {
            Task { @MainActor [weak self] in
                guard let self, self.arSession === session else { return }
                self.scannedPointCount = newCount
            }
        }

        guard depthThrottle.shouldRender(minInterval: 1.0 / 15.0) else { return }

        let lumens = frame.lightEstimate.map { Double($0.ambientIntensity) }
        let kelvin = frame.lightEstimate.map { Double($0.ambientColorTemperature) }

        if let faceAnchor = frame.anchors.compactMap({ $0 as? ARFaceAnchor }).first {
            let camPos = simd_make_float3(frame.camera.transform.columns.3)
            let facePos = simd_make_float3(faceAnchor.transform.columns.3)
            let distMM = simd_distance(camPos, facePos) * 1000.0
            let rawGaze = faceAnchor.lookAtPoint
            let gaze = SIMD3<Float>(-rawGaze.x, rawGaze.y, rawGaze.z)

            let trackedShapes: [(ARFaceAnchor.BlendShapeLocation, String)] = [
                (.eyeBlinkRight, "Left Eye Blink"),
                (.eyeBlinkLeft, "Right Eye Blink"),
                (.eyeSquintRight, "Left Squint"),
                (.eyeSquintLeft, "Right Squint"),
                (.jawOpen, "Jaw Open"),
                (.mouthSmileRight, "Smile")
            ]
            let metrics: [BlendshapeMetric] = trackedShapes.map { loc, title in
                BlendshapeMetric(id: loc.rawValue, label: title, value: faceAnchor.blendShapes[loc]?.floatValue ?? 0)
            }

            Task { @MainActor [weak self] in
                guard let self, self.arSession === session, self.mode == .trueDepthFace else { return }
                self.faceDetected = true
                self.faceDistanceMM = distMM
                self.gazeVector = gaze
                self.blendshapes = metrics
                self.arAmbientLumens = lumens
                self.arColorTempKelvin = kelvin
            }
            return
        }

        if let depthData = frame.smoothedSceneDepth ?? frame.sceneDepth {
            let rendered = Self.renderDepthHeatmap(pixelBuffer: depthData.depthMap)
            Task { @MainActor [weak self] in
                guard let self, self.arSession === session, self.mode == .lidarAR else { return }
                self.depthBitmap = rendered.image
                self.centerDistanceM = rendered.centerM
                self.minDistanceM = rendered.minM
                self.maxDistanceM = rendered.maxM
                self.arAmbientLumens = lumens
                self.arColorTempKelvin = kelvin
            }
        } else {
            Task { @MainActor [weak self] in
                guard let self, self.arSession === session else { return }
                if self.mode == .trueDepthFace { self.faceDetected = false }
                self.arAmbientLumens = lumens
                self.arColorTempKelvin = kelvin
            }
        }
    }

    nonisolated private static func renderDepthHeatmap(pixelBuffer: CVPixelBuffer) -> (image: UIImage?, centerM: Float?, minM: Float?, maxM: Float?) {
        CVPixelBufferLockBaseAddress(pixelBuffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(pixelBuffer, .readOnly) }

        let width = CVPixelBufferGetWidth(pixelBuffer)
        let height = CVPixelBufferGetHeight(pixelBuffer)
        let bytesPerRow = CVPixelBufferGetBytesPerRow(pixelBuffer)
        guard let base = CVPixelBufferGetBaseAddress(pixelBuffer) else {
            return (nil, nil, nil, nil)
        }

        let floatStride = bytesPerRow / MemoryLayout<Float32>.size
        let ptr = base.assumingMemoryBound(to: Float32.self)

        var minD: Float = 99.0
        var maxD: Float = 0.0
        let centerVal = ptr[(height / 2) * floatStride + (width / 2)]

        var rgba = [UInt8](repeating: 255, count: width * height * 4)
        for y in 0..<height {
            let rowStart = y * floatStride
            for x in 0..<width {
                let d = ptr[rowStart + x]
                if d.isFinite && d > 0.05 && d < 12.0 {
                    if d < minD { minD = d }
                    if d > maxD { maxD = d }
                }
                let norm = Swift.max(0.0, Swift.min(1.0, (d - 0.25) / 4.25))
                let (r, g, b) = scientificViridisColor(t: 1.0 - norm)
                let outIdx = (y * width + x) * 4
                rgba[outIdx] = r
                rgba[outIdx + 1] = g
                rgba[outIdx + 2] = b
                rgba[outIdx + 3] = 255
            }
        }

        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue)
        guard let provider = CGDataProvider(data: Data(rgba) as CFData),
              let cgImage = CGImage(
                width: width,
                height: height,
                bitsPerComponent: 8,
                bitsPerPixel: 32,
                bytesPerRow: width * 4,
                space: colorSpace,
                bitmapInfo: bitmapInfo,
                provider: provider,
                decode: nil,
                shouldInterpolate: true,
                intent: .defaultIntent
              ) else {
            return (nil, centerVal.isFinite ? centerVal : nil, nil, nil)
        }

        let uiImage = UIImage(cgImage: cgImage, scale: 1.0, orientation: .right)
        return (
            uiImage,
            centerVal.isFinite ? centerVal : nil,
            minD < 90.0 ? minD : nil,
            maxD > 0.0 ? maxD : nil
        )
    }

    nonisolated private static func scientificViridisColor(t: Float) -> (UInt8, UInt8, UInt8) {
        // Perceptually uniform scientific heatmap (deep navy -> teal -> emerald -> amber)
        let v = Swift.max(0.0, Swift.min(1.0, t))
        let r: Float
        let g: Float
        let b: Float
        if v < 0.33 {
            let k = v / 0.33
            r = 0.08 + 0.02 * k
            g = 0.14 + 0.36 * k
            b = 0.34 + 0.22 * k
        } else if v < 0.66 {
            let k = (v - 0.33) / 0.33
            r = 0.10 + 0.35 * k
            g = 0.50 + 0.28 * k
            b = 0.56 - 0.24 * k
        } else {
            let k = (v - 0.66) / 0.34
            r = 0.45 + 0.52 * k
            g = 0.78 - 0.04 * k
            b = 0.32 - 0.22 * k
        }
        return (UInt8(r * 255.0), UInt8(g * 255.0), UInt8(b * 255.0))
    }
}
