import SwiftUI
import Foundation
import Combine
import CoreLocation
import CoreMotion
@preconcurrency import AVFoundation
import Photos
import ImageIO
import Accelerate
import Metal
import CoreML
import UIKit

// MARK: - 1. ProRAW DNG & Macro Focus-Bracket Manager (Absorbed into Manual Camera Lab)

struct EXIFMetadataRow: Identifiable, Sendable {
    let id: String
    let section: String
    let key: String
    let value: String
}

@MainActor
final class CameraExtrasManager: NSObject, ObservableObject, AVCapturePhotoCaptureDelegate {
    // ProRAW / DNG Inspector state
    @Published var preferAppleProRAW: Bool = true
    @Published var proRAWSupported: Bool = false
    @Published var saveDNGToPhotos: Bool = false
    @Published var isCapturingRAW: Bool = false
    @Published var rawStatusText: String = "ProRAW / Bayer DNG Inspector Ready"
    @Published var dngFileURL: URL? = nil
    @Published var dngSizeBytes: Int64 = 0
    @Published var bitDepthText: String = "--"
    @Published var metadataRows: [EXIFMetadataRow] = []

    // Macro Focus Bracket state
    @Published var nearPosition: Double = 0.05
    @Published var farPosition: Double = 0.65
    @Published var bracketSteps: Int = 5
    @Published var saveBracketsToPhotos: Bool = false
    @Published var isBracketing: Bool = false
    @Published var currentStep: Int = 0
    @Published var totalSteps: Int = 0
    @Published var bracketStatusText: String = "Ultra Wide Macro Focus Bracket Ready"
    @Published var lastThumbnails: [UIImage] = []
    @Published var savedBracketURLs: [URL] = []

    private enum ActiveOp { case none, raw, bracket }
    private var activeOp: ActiveOp = .none
    private var captureSession: AVCaptureSession?
    private var photoOutput: AVCapturePhotoOutput?
    private var activeDevice: AVCaptureDevice?
    private var pendingPositions: [Float] = []
    private var opGeneration: Int = 0
    weak var sharedContext: SharedSensorContext?

    // MARK: ProRAW DNG Capture

    func captureRAW() {
        guard !isCapturingRAW && !isBracketing else { return }
        opGeneration &+= 1
        let gen = opGeneration
        activeOp = .raw
        isCapturingRAW = true
        rawStatusText = "Requesting camera access..."

        sharedContext?.acquireResources([.camera], ownerID: "core.cameraExtras", label: "ProRAW / Macro") { [weak self] in
            self?.stopAll()
        }

        requestCameraAccess(generation: gen) {
            self.configureAndShootRAW(generation: gen)
        }
    }

    private func configureAndShootRAW(generation gen: Int) {
        rawStatusText = "Preparing RAW sensor..."
        let wantProRAW = preferAppleProRAW
        let session = AVCaptureSession()
        let output = AVCapturePhotoOutput()
        captureSession = session
        photoOutput = output

        SharedCameraQueue.queue.async { [weak self] in
            guard let dev = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back) else {
                Task { @MainActor [weak self] in
                    guard let self, self.opGeneration == gen else { return }
                    self.rawStatusText = "Rear wide camera unavailable"
                    self.stopAll()
                }
                return
            }

            session.beginConfiguration()
            session.sessionPreset = .photo
            guard let input = try? AVCaptureDeviceInput(device: dev), session.canAddInput(input), session.canAddOutput(output) else {
                session.commitConfiguration()
                Task { @MainActor [weak self] in
                    guard let self, self.opGeneration == gen else { return }
                    self.rawStatusText = "Failed to configure RAW capture pipeline"
                    self.stopAll()
                }
                return
            }
            session.addInput(input)
            session.addOutput(output)
            let supportsPro = output.isAppleProRAWSupported
            output.isAppleProRAWEnabled = supportsPro && wantProRAW
            session.commitConfiguration()
            session.startRunning()

            // Brief AE/AWB warmup before shooting RAW
            SharedCameraQueue.queue.asyncAfter(deadline: .now() + 0.35) { [weak self] in
                Task { @MainActor [weak self] in
                    guard let self, self.opGeneration == gen, self.activeOp == .raw, self.captureSession === session else { return }
                    self.proRAWSupported = supportsPro
                    self.activeDevice = dev

                    let formats = output.availableRawPhotoPixelFormatTypes
                    let chosenFormat: OSType?
                    if wantProRAW && supportsPro {
                        chosenFormat = formats.first(where: { AVCapturePhotoOutput.isAppleProRAWPixelFormat($0) }) ?? formats.first
                    } else {
                        chosenFormat = formats.first(where: { !AVCapturePhotoOutput.isAppleProRAWPixelFormat($0) }) ?? formats.first
                    }
                    guard let fmt = chosenFormat else {
                        self.rawStatusText = "No RAW/DNG format available on this device"
                        self.stopAll()
                        return
                    }
                    let isPro = AVCapturePhotoOutput.isAppleProRAWPixelFormat(fmt)
                    self.rawStatusText = isPro ? "Capturing Apple ProRAW DNG..." : "Capturing Bayer RAW DNG..."
                    let settings = AVCapturePhotoSettings(rawPixelFormatType: fmt)
                    output.capturePhoto(with: settings, delegate: self)
                }
            }
        }
    }

    // MARK: Macro Focus Bracketing

    func startFocusBracket() {
        guard !isBracketing && !isCapturingRAW else { return }
        let lo = Float(Swift.min(nearPosition, farPosition))
        let hi = Float(Swift.max(nearPosition, farPosition))
        guard hi - lo >= 0.01 else {
            bracketStatusText = "Near and Far focus positions must differ by at least 0.01"
            return
        }
        let steps = Swift.max(2, Swift.min(15, bracketSteps))
        pendingPositions = (0..<steps).map { idx in
            let frac = Float(idx) / Float(steps - 1)
            return lo + (hi - lo) * frac
        }
        totalSteps = steps
        currentStep = 0
        lastThumbnails.removeAll()
        savedBracketURLs.removeAll()
        opGeneration &+= 1
        let gen = opGeneration
        activeOp = .bracket
        isBracketing = true
        bracketStatusText = "Preparing macro lens..."

        sharedContext?.acquireResources([.camera], ownerID: "core.cameraExtras", label: "Focus Bracket") { [weak self] in
            self?.stopAll()
        }

        requestCameraAccess(generation: gen) {
            self.configureAndShootBracket(generation: gen)
        }
    }

    private func configureAndShootBracket(generation gen: Int) {
        let session = AVCaptureSession()
        let output = AVCapturePhotoOutput()
        captureSession = session
        photoOutput = output

        SharedCameraQueue.queue.async { [weak self] in
            let ultra = AVCaptureDevice.default(.builtInUltraWideCamera, for: .video, position: .back)
            let wide = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back)
            guard let dev = ultra ?? wide else {
                Task { @MainActor [weak self] in
                    guard let self, self.opGeneration == gen else { return }
                    self.bracketStatusText = "Rear camera unavailable"
                    self.stopAll()
                }
                return
            }
            let lensName = (dev === ultra) ? "Ultra Wide Macro" : "Main Wide"
            session.beginConfiguration()
            session.sessionPreset = .photo
            guard let input = try? AVCaptureDeviceInput(device: dev), session.canAddInput(input), session.canAddOutput(output) else {
                session.commitConfiguration()
                Task { @MainActor [weak self] in
                    guard let self, self.opGeneration == gen else { return }
                    self.bracketStatusText = "Failed to configure \(lensName)"
                    self.stopAll()
                }
                return
            }
            session.addInput(input)
            session.addOutput(output)
            session.commitConfiguration()
            session.startRunning()

            Task { @MainActor [weak self] in
                guard let self, self.opGeneration == gen, self.activeOp == .bracket else { return }
                self.activeDevice = dev
                self.bracketStatusText = "\(lensName) locked — capturing \(self.totalSteps) focus slices..."
                self.shootNextBracketStep(generation: gen)
            }
        }
    }

    private func shootNextBracketStep(generation gen: Int) {
        guard opGeneration == gen, activeOp == .bracket, isBracketing else { return }
        guard !pendingPositions.isEmpty, let dev = activeDevice, let out = photoOutput, let ses = captureSession else {
            finishBracket()
            return
        }
        let targetPos = pendingPositions.removeFirst()
        currentStep += 1
        let stepNum = currentStep
        let tot = totalSteps
        bracketStatusText = String(format: "Slice %d/%d @ lens %.2f", stepNum, tot, targetPos)

        SharedCameraQueue.queue.async { [weak self] in
            guard ses.isRunning else { return }
            if dev.isFocusModeSupported(.locked), (try? dev.lockForConfiguration()) != nil {
                defer { dev.unlockForConfiguration() }
                dev.setFocusModeLocked(lensPosition: targetPos) { _ in
                    SharedCameraQueue.queue.asyncAfter(deadline: .now() + 0.16) { [weak self] in
                        Task { @MainActor [weak self] in
                            guard let self, self.opGeneration == gen, self.activeOp == .bracket, self.isBracketing, ses.isRunning else { return }
                            let settings = AVCapturePhotoSettings()
                            out.capturePhoto(with: settings, delegate: self)
                        }
                    }
                }
            } else {
                Task { @MainActor [weak self] in
                    guard let self, self.opGeneration == gen, self.activeOp == .bracket, self.isBracketing, ses.isRunning else { return }
                    let settings = AVCapturePhotoSettings()
                    out.capturePhoto(with: settings, delegate: self)
                }
            }
        }
    }

    private func finishBracket() {
        let count = lastThumbnails.count
        stopAll()
        bracketStatusText = "Captured \(count) focus-bracketed slices (saved to SensorLogs)."
    }

    func stopAll() {
        opGeneration &+= 1
        let prevOp = activeOp
        activeOp = .none
        isCapturingRAW = false
        isBracketing = false
        pendingPositions.removeAll()

        if let dev = activeDevice, dev.isFocusModeSupported(.continuousAutoFocus) {
            let device = dev
            SharedCameraQueue.queue.async {
                if (try? device.lockForConfiguration()) != nil {
                    defer { device.unlockForConfiguration() }
                    device.focusMode = .continuousAutoFocus
                }
            }
        }
        activeDevice = nil
        photoOutput = nil
        if let ses = captureSession {
            captureSession = nil
            SharedCameraQueue.queue.async {
                if ses.isRunning { ses.stopRunning() }
            }
        }
        if prevOp == .raw && rawStatusText.contains("Capturing") {
            rawStatusText = "RAW Capture Cancelled"
        }
        sharedContext?.releaseResources(ownerID: "core.cameraExtras")
    }

    private func requestCameraAccess(generation gen: Int, onGranted: @escaping @MainActor () -> Void) {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            onGranted()
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { granted in
                Task { @MainActor [weak self] in
                    guard let self, self.opGeneration == gen, self.activeOp != .none else { return }
                    if granted {
                        onGranted()
                    } else {
                        if self.activeOp == .raw { self.rawStatusText = "Camera permission denied" }
                        else { self.bracketStatusText = "Camera permission denied" }
                        self.stopAll()
                    }
                }
            }
        default:
            if activeOp == .raw { rawStatusText = "Enable Camera access in Settings" }
            else { bracketStatusText = "Enable Camera access in Settings" }
            stopAll()
        }
    }

    // MARK: AVCapturePhotoCaptureDelegate

    nonisolated func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        if let error {
            let msg = error.localizedDescription
            Task { @MainActor [weak self] in
                guard let self else { return }
                if self.activeOp == .raw { self.rawStatusText = "RAW error: \(msg)" }
                else { self.bracketStatusText = "Bracket error: \(msg)" }
                self.stopAll()
            }
            return
        }
        guard let data = photo.fileDataRepresentation() else {
            Task { @MainActor [weak self] in
                self?.stopAll()
            }
            return
        }
        let isRaw = photo.isRawPhoto
        let stamp = Int(Date().timeIntervalSince1970 * 1000)

        Task { @MainActor [weak self] in
            guard let self else { return }
            let gen = self.opGeneration
            if self.activeOp == .raw && isRaw {
                let wantPhotos = self.saveDNGToPhotos
                self.rawStatusText = "Writing DNG & parsing EXIF..."
                self.stopAll()

                Task.detached(priority: .userInitiated) {
                    let url = LocalLogLibraryManager.logsDirectoryURL().appendingPathComponent("sensorhub_raw_\(stamp).dng")
                    var writeErr: String? = nil
                    do {
                        try data.write(to: url, options: .atomic)
                    } catch {
                        writeErr = error.localizedDescription
                    }
                    let parsed = Self.parseEXIF(from: data)
                    if writeErr == nil && wantPhotos {
                        PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
                            if status == .authorized || status == .limited {
                                PHPhotoLibrary.shared().performChanges {
                                    let req = PHAssetCreationRequest.forAsset()
                                    let opts = PHAssetResourceCreationOptions()
                                    opts.originalFilename = url.lastPathComponent
                                    req.addResource(with: .photo, data: data, options: opts)
                                }
                            }
                        }
                    }
                    let writeErrorText = writeErr
                    await MainActor.run {
                        if let writeErrorText {
                            self.rawStatusText = "DNG write failed: \(writeErrorText)"
                        } else {
                            self.dngFileURL = url
                            self.dngSizeBytes = Int64(data.count)
                            self.bitDepthText = parsed.bitDepth
                            self.metadataRows = parsed.rows
                            self.sharedContext?.logLibrary?.refreshFiles()
                            self.rawStatusText = String(format: "Saved %.1f MB DNG (%@ tags)", Double(data.count) / 1_048_576.0, "\(parsed.rows.count)")
                        }
                    }
                }
            } else if self.activeOp == .bracket {
                let stepIdx = self.currentStep
                let wantPhotos = self.saveBracketsToPhotos
                let thumb = Self.makeThumbnail(from: data, maxDimension: 320)
                if let thumb { self.lastThumbnails.append(thumb) }

                let fileURL = LocalLogLibraryManager.logsDirectoryURL().appendingPathComponent("macro_slice_\(stamp)_\(stepIdx).jpg")
                Task.detached(priority: .utility) {
                    do {
                        try data.write(to: fileURL, options: .atomic)
                        await MainActor.run {
                            self.savedBracketURLs.append(fileURL)
                        }
                    } catch {}
                    if wantPhotos {
                        PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
                            if status == .authorized || status == .limited {
                                PHPhotoLibrary.shared().performChanges {
                                    let req = PHAssetCreationRequest.forAsset()
                                    req.addResource(with: .photo, data: data, options: nil)
                                }
                            }
                        }
                    }
                }
                self.shootNextBracketStep(generation: gen)
            }
        }
    }

    nonisolated private static func makeThumbnail(from data: Data, maxDimension: Int) -> UIImage? {
        guard let src = CGImageSourceCreateWithData(data as CFData, nil) else { return nil }
        let opts: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceThumbnailMaxPixelSize: maxDimension,
            kCGImageSourceCreateThumbnailWithTransform: true
        ]
        guard let cg = CGImageSourceCreateThumbnailAtIndex(src, 0, opts as CFDictionary) else { return nil }
        return UIImage(cgImage: cg)
    }

    nonisolated private static func parseEXIF(from data: Data) -> (rows: [EXIFMetadataRow], bitDepth: String) {
        guard let src = CGImageSourceCreateWithData(data as CFData, nil),
              let props = CGImageSourceCopyPropertiesAtIndex(src, 0, nil) as? [CFString: Any] else {
            return ([], "--")
        }
        var out: [EXIFMetadataRow] = []
        let depthVal = (props[kCGImagePropertyDepth] as? NSNumber)?.intValue
        let bitStr = depthVal.map { "\($0)-bit" } ?? "--"

        func formatVal(_ raw: Any) -> String {
            if let arr = raw as? [Any] {
                return arr.prefix(6).map { "\($0)" }.joined(separator: ", ")
            }
            if let num = raw as? NSNumber {
                if CFGetTypeID(num) == CFBooleanGetTypeID() { return num.boolValue ? "true" : "false" }
                return num.stringValue
            }
            return "\(raw)"
        }

        func appendDict(_ section: String, _ dict: [String: Any]?, keys: [String]? = nil) {
            guard let dict else { return }
            let sortedKeys = keys ?? dict.keys.sorted()
            for k in sortedKeys {
                guard let v = dict[k] else { continue }
                let str = formatVal(v)
                out.append(EXIFMetadataRow(id: "\(section):\(k)", section: section, key: k, value: str))
            }
        }

        appendDict("EXIF", props[kCGImagePropertyExifDictionary] as? [String: Any])
        appendDict("TIFF", props[kCGImagePropertyTIFFDictionary] as? [String: Any])
        appendDict("DNG", props[kCGImagePropertyDNGDictionary] as? [String: Any])
        appendDict("MAKER", props[kCGImagePropertyMakerAppleDictionary] as? [String: Any])
        return (out, bitStr)
    }
}

// MARK: - 2. Navigation Track (GPX/KML + Waypoints + Indoor PDR) (Absorbed into GNSS Card)

struct TrackPoint: Identifiable, Codable, Sendable {
    let id: UUID
    let lat: Double
    let lon: Double
    let altM: Double
    let timestamp: Date
}

struct NavWaypoint: Identifiable, Codable, Sendable {
    let id: UUID
    let name: String
    let lat: Double
    let lon: Double
    let altM: Double
    let createdAt: Date
}

@MainActor
final class NavigationTrackManager: ObservableObject {
    // GPX / KML Track & Waypoints
    @Published var isRecordingTrack: Bool = false
    @Published var trackPoints: [TrackPoint] = []
    @Published var totalDistanceM: Double = 0
    @Published var elevationGainM: Double = 0
    @Published var waypoints: [NavWaypoint] = []
    @Published var activeWaypointID: UUID? = nil
    @Published var waypointDistanceM: Double? = nil
    @Published var waypointBearingDeg: Double? = nil
    @Published var exportURL: URL? = nil
    @Published var gpxStatusText: String = "GPX / KML Track Standby"

    // Indoor PDR Dead Reckoning
    @Published var isPDRActive: Bool = false
    @Published var strideLengthM: Double = 0.72
    @Published var pdrSteps: Int = 0
    @Published var pdrDistanceM: Double = 0
    @Published var pdrPath: [CGPoint] = [CGPoint(x: 0, y: 0)]
    @Published var pdrHeadingDeg: Double = 0
    @Published var pdrStatusText: String = "Indoor PDR Standby"

    private var recordTimer: Timer?
    private var navTimer: Timer?
    private var lastPedometerSteps: Int? = nil
    private let waypointsKey = "iPhoneSensorHub.NavWaypoints.v1"
    weak var sharedContext: SharedSensorContext?

    init() {
        loadWaypoints()
        // Periodically refresh active waypoint distance/bearing even when not recording.
        navTimer = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.refreshWaypointGuidance()
            }
        }
    }

    deinit {
        recordTimer?.invalidate()
        navTimer?.invalidate()
    }

    func toggleRecording() {
        if isRecordingTrack { stopRecording() } else { startRecording() }
    }

    func startRecording() {
        guard !isRecordingTrack else { return }
        if sharedContext?.location?.isActive == false {
            sharedContext?.location?.start()
        }
        trackPoints.removeAll()
        totalDistanceM = 0
        elevationGainM = 0
        exportURL = nil
        isRecordingTrack = true
        gpxStatusText = "Recording GPS track (every 2s, >= 1 m move)..."
        sampleTrackPoint()
        recordTimer?.invalidate()
        recordTimer = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.sampleTrackPoint()
            }
        }
    }

    func stopRecording() {
        recordTimer?.invalidate()
        recordTimer = nil
        isRecordingTrack = false
        gpxStatusText = trackPoints.isEmpty
            ? "Track stopped (no points recorded)"
            : String(format: "Stopped | %d pts | %.0f m", trackPoints.count, totalDistanceM)
    }

    private func sampleTrackPoint() {
        guard let loc = sharedContext?.location?.lastLocation, loc.horizontalAccuracy > 0, loc.horizontalAccuracy <= 80 else {
            return
        }
        if let prev = trackPoints.last {
            let prevLoc = CLLocation(latitude: prev.lat, longitude: prev.lon)
            let d = loc.distance(from: prevLoc)
            guard d >= 1.0 else {
                refreshWaypointGuidance()
                return
            }
            totalDistanceM += d
            let dAlt = loc.altitude - prev.altM
            if dAlt > 0.5 && dAlt < 50 { elevationGainM += dAlt }
        }
        trackPoints.append(TrackPoint(
            id: UUID(),
            lat: loc.coordinate.latitude,
            lon: loc.coordinate.longitude,
            altM: loc.altitude,
            timestamp: loc.timestamp
        ))
        refreshWaypointGuidance()
    }

    func dropWaypoint(name: String? = nil) {
        guard let loc = sharedContext?.location?.lastLocation else {
            gpxStatusText = "Awaiting GPS fix to drop waypoint"
            return
        }
        let label = name ?? "WP-\(waypoints.count + 1)"
        let wp = NavWaypoint(id: UUID(), name: label, lat: loc.coordinate.latitude, lon: loc.coordinate.longitude, altM: loc.altitude, createdAt: Date())
        waypoints.insert(wp, at: 0)
        activeWaypointID = wp.id
        saveWaypoints()
        refreshWaypointGuidance()
        gpxStatusText = "Dropped \(label)"
    }

    func selectWaypoint(_ id: UUID) {
        activeWaypointID = id
        refreshWaypointGuidance()
    }

    func deleteWaypoint(_ id: UUID) {
        waypoints.removeAll { $0.id == id }
        if activeWaypointID == id { activeWaypointID = waypoints.first?.id }
        saveWaypoints()
        refreshWaypointGuidance()
    }

    func refreshWaypointGuidance() {
        guard let wp = waypoints.first(where: { $0.id == activeWaypointID }),
              let loc = sharedContext?.location?.lastLocation else {
            waypointDistanceM = nil
            waypointBearingDeg = nil
            return
        }
        let wpLoc = CLLocation(latitude: wp.lat, longitude: wp.lon)
        waypointDistanceM = loc.distance(from: wpLoc)
        waypointBearingDeg = Self.bearingDeg(from: loc.coordinate, to: wpLoc.coordinate)
    }

    func exportGPX() {
        guard !trackPoints.isEmpty || !waypoints.isEmpty else {
            gpxStatusText = "Record a track or drop a waypoint first"
            return
        }
        let iso = ISO8601DateFormatter()
        var xml = "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n"
        xml += "<gpx version=\"1.1\" creator=\"iPhoneSensorHub\" xmlns=\"http://www.topografix.com/GPX/1/1\">\n"
        for wp in waypoints {
            xml += String(format: "  <wpt lat=\"%.6f\" lon=\"%.6f\"><ele>%.1f</ele><name>%@</name><time>%@</time></wpt>\n", wp.lat, wp.lon, wp.altM, xmlEscape(wp.name), iso.string(from: wp.createdAt))
        }
        if !trackPoints.isEmpty {
            xml += "  <trk><name>SensorHub Track</name><trkseg>\n"
            for pt in trackPoints {
                xml += String(format: "    <trkpt lat=\"%.6f\" lon=\"%.6f\"><ele>%.1f</ele><time>%@</time></trkpt>\n", pt.lat, pt.lon, pt.altM, iso.string(from: pt.timestamp))
            }
            xml += "  </trkseg></trk>\n"
        }
        xml += "</gpx>\n"
        let url = LocalLogLibraryManager.logsDirectoryURL().appendingPathComponent("track_\(Int(Date().timeIntervalSince1970 * 1000)).gpx")
        do {
            try xml.write(to: url, atomically: true, encoding: .utf8)
            exportURL = url
            sharedContext?.logLibrary?.refreshFiles()
            gpxStatusText = "Exported \(url.lastPathComponent)"
        } catch {
            gpxStatusText = "GPX export failed: \(error.localizedDescription)"
        }
    }

    func exportKML() {
        guard !trackPoints.isEmpty || !waypoints.isEmpty else {
            gpxStatusText = "Record a track or drop a waypoint first"
            return
        }
        var xml = "<?xml version=\"1.0\" encoding=\"UTF-8\"?>\n<kml xmlns=\"http://www.opengis.net/kml/2.2\"><Document><name>SensorHub Track</name>\n"
        for wp in waypoints {
            xml += String(format: "  <Placemark><name>%@</name><Point><coordinates>%.6f,%.6f,%.1f</coordinates></Point></Placemark>\n", xmlEscape(wp.name), wp.lon, wp.lat, wp.altM)
        }
        if !trackPoints.isEmpty {
            xml += "  <Placemark><name>Recorded Path</name><LineString><tessellate>1</tessellate><coordinates>\n"
            for pt in trackPoints {
                xml += String(format: "    %.6f,%.6f,%.1f\n", pt.lon, pt.lat, pt.altM)
            }
            xml += "  </coordinates></LineString></Placemark>\n"
        }
        xml += "</Document></kml>\n"
        let url = LocalLogLibraryManager.logsDirectoryURL().appendingPathComponent("track_\(Int(Date().timeIntervalSince1970 * 1000)).kml")
        do {
            try xml.write(to: url, atomically: true, encoding: .utf8)
            exportURL = url
            sharedContext?.logLibrary?.refreshFiles()
            gpxStatusText = "Exported \(url.lastPathComponent)"
        } catch {
            gpxStatusText = "KML export failed: \(error.localizedDescription)"
        }
    }

    // MARK: Indoor PDR (uses shared MotionSensorManager pedometer — no duplicate CMPedometer!)

    func togglePDR() {
        if isPDRActive { stopPDR() } else { startPDR() }
    }

    func startPDR() {
        guard CMPedometer.isStepCountingAvailable() else {
            pdrStatusText = "Pedometer unavailable on this device"
            return
        }
        guard let motion = sharedContext?.motion else { return }
        if !motion.isActive { motion.start() }
        lastPedometerSteps = nil
        isPDRActive = true
        pdrStatusText = "Tracking indoor path (shared pedometer)..."
        motion.subscribePedometer(ownerID: "core.indoorPDR") { [weak self] steps, dist, _, _ in
            guard let self, self.isPDRActive else { return }
            self.ingestPedometerUpdate(cumulativeSteps: steps, reportedDistance: dist)
        }
    }

    func stopPDR() {
        isPDRActive = false
        sharedContext?.motion?.unsubscribePedometer(ownerID: "core.indoorPDR")
        lastPedometerSteps = nil
        pdrStatusText = "Indoor PDR Standby"
    }

    func resetPDRPath() {
        pdrSteps = 0
        pdrDistanceM = 0
        pdrPath = [CGPoint(x: 0, y: 0)]
        // Re-baseline to current cumulative step count instead of 0 to avoid jump bug.
        lastPedometerSteps = sharedContext?.motion?.stepCount
        pdrStatusText = isPDRActive ? "Origin reset — walk forward" : "Path cleared"
    }

    private func ingestPedometerUpdate(cumulativeSteps: Int, reportedDistance: Double?) {
        _ = reportedDistance
        guard let prev = lastPedometerSteps else {
            lastPedometerSteps = cumulativeSteps
            return
        }
        let delta = cumulativeSteps - prev
        guard delta > 0 else { return }
        lastPedometerSteps = cumulativeSteps

        let headingDeg: Double
        if let trueH = sharedContext?.location?.trueHeadingDeg {
            headingDeg = trueH
        } else if let magH = sharedContext?.location?.magneticHeadingDeg {
            headingDeg = magH
        } else {
            headingDeg = -(sharedContext?.motion?.yawDeg ?? 0)
        }
        pdrHeadingDeg = (headingDeg.truncatingRemainder(dividingBy: 360.0) + 360.0).truncatingRemainder(dividingBy: 360.0)
        let rad = pdrHeadingDeg * .pi / 180.0
        let stepDist = Double(delta) * strideLengthM
        let last = pdrPath.last ?? .zero
        let next = CGPoint(x: last.x + CGFloat(Darwin.sin(rad) * stepDist), y: last.y + CGFloat(Darwin.cos(rad) * stepDist))
        pdrPath.append(next)
        if pdrPath.count > 400 { pdrPath.removeFirst() }
        pdrSteps += delta
        pdrDistanceM += stepDist
        pdrStatusText = String(format: "%d steps | %.1f m | Hdg %.0f°", pdrSteps, pdrDistanceM, pdrHeadingDeg)
    }

    func stopAll() {
        stopRecording()
        stopPDR()
    }

    private func saveWaypoints() {
        if let data = try? JSONEncoder().encode(waypoints) {
            UserDefaults.standard.set(data, forKey: waypointsKey)
        }
    }

    private func loadWaypoints() {
        if let data = UserDefaults.standard.data(forKey: waypointsKey),
           let decoded = try? JSONDecoder().decode([NavWaypoint].self, from: data) {
            waypoints = decoded
            activeWaypointID = decoded.first?.id
        }
    }

    private func xmlEscape(_ s: String) -> String {
        s.replacingOccurrences(of: "&", with: "&amp;")
            .replacingOccurrences(of: "<", with: "&lt;")
            .replacingOccurrences(of: ">", with: "&gt;")
    }

    private static func bearingDeg(from: CLLocationCoordinate2D, to: CLLocationCoordinate2D) -> Double {
        let d2r = Double.pi / 180.0
        let r2d = 180.0 / Double.pi
        let lat1 = from.latitude * d2r
        let lat2 = to.latitude * d2r
        let dLon = (to.longitude - from.longitude) * d2r
        let y = Darwin.sin(dLon) * Darwin.cos(lat2)
        let x = Darwin.cos(lat1) * Darwin.sin(lat2) - Darwin.sin(lat1) * Darwin.cos(lat2) * Darwin.cos(dLon)
        let b = Darwin.atan2(y, x) * r2d
        return (b + 360.0).truncatingRemainder(dividingBy: 360.0)
    }
}

// MARK: - 3. Motion Lab Analyzers (Vibration FFT + EMF Anomaly + Variometer QNH — ZERO duplicate CoreMotion!)

private final class VibFFTBuffer: @unchecked Sendable {
    private nonisolated let lock = NSLock()
    private let n = 256
    private let log2n = vDSP_Length(8)
    private nonisolated(unsafe) var xs: [Float] = []
    private nonisolated(unsafe) var ys: [Float] = []
    private nonisolated(unsafe) var zs: [Float] = []
    private nonisolated(unsafe) var timestamps: [TimeInterval] = []
    private nonisolated(unsafe) var lastCompute: CFTimeInterval = 0
    private nonisolated(unsafe) let fftSetup: FFTSetup?
    private nonisolated let hann: [Float]

    nonisolated init() {
        fftSetup = vDSP_create_fftsetup(vDSP_Length(8), FFTRadix(kFFTRadix2))
        var w = [Float](repeating: 0, count: 256)
        vDSP_hann_window(&w, vDSP_Length(256), Int32(vDSP_HANN_NORM))
        hann = w
    }

    deinit {
        if let fftSetup { vDSP_destroy_fftsetup(fftSetup) }
    }

    nonisolated func reset() {
        lock.lock()
        xs.removeAll(); ys.removeAll(); zs.removeAll(); timestamps.removeAll()
        lastCompute = 0
        lock.unlock()
    }

    nonisolated func ingest(x: Double, y: Double, z: Double, ts: TimeInterval) -> (progress: Double, result: (px: Double, py: Double, pz: Double, dom: Double, amp: Double, bins: [Float])?) {
        lock.lock()
        xs.append(Float(x)); ys.append(Float(y)); zs.append(Float(z)); timestamps.append(ts)
        if xs.count > n { xs.removeFirst(); ys.removeFirst(); zs.removeFirst(); timestamps.removeFirst() }
        let count = xs.count
        let now = CACurrentMediaTime()
        guard count == n, now - lastCompute >= 0.16 else {
            lock.unlock()
            return (Double(count) / Double(n), nil)
        }
        lastCompute = now
        let xBuf = xs, yBuf = ys, zBuf = zs
        let span = Swift.max(0.5, timestamps.last! - timestamps.first!)
        let actualFs = Double(n - 1) / span
        lock.unlock()

        func axisSpectrum(_ arr: [Float]) -> (peakHz: Double, peakG: Double, mags: [Float]) {
            var mean: Float = 0
            vDSP_meanv(arr, 1, &mean, vDSP_Length(n))
            var centered = [Float](repeating: 0, count: n)
            var negMean = -mean
            vDSP_vsadd(arr, 1, &negMean, &centered, 1, vDSP_Length(n))
            vDSP_vmul(centered, 1, hann, 1, &centered, 1, vDSP_Length(n))

            let half = n / 2
            var real = [Float](repeating: 0, count: half)
            var imag = [Float](repeating: 0, count: half)
            var mags = [Float](repeating: 0, count: half)
            if let fftSetup {
                real.withUnsafeMutableBufferPointer { rp in
                    imag.withUnsafeMutableBufferPointer { ip in
                        var split = DSPSplitComplex(realp: rp.baseAddress!, imagp: ip.baseAddress!)
                        centered.withUnsafeBufferPointer { sp in
                            sp.baseAddress?.withMemoryRebound(to: DSPComplex.self, capacity: half) { cp in
                                vDSP_ctoz(cp, 2, &split, 1, vDSP_Length(half))
                            }
                        }
                        vDSP_fft_zrip(fftSetup, &split, 1, log2n, FFTDirection(FFT_FORWARD))
                        vDSP_zvabs(&split, 1, &mags, 1, vDSP_Length(half))
                    }
                }
            }
            // Correct 2/N scale for vDSP_fft_zrip (2x) * vDSP_HANN_NORM (0.5)
            let scale = 2.0 / Float(n)
            var s = scale
            vDSP_vsmul(mags, 1, &s, &mags, 1, vDSP_Length(half))
            mags[0] = 0

            var bestK = 1
            var bestV: Float = 0
            for k in 1..<half where mags[k] > bestV {
                bestV = mags[k]; bestK = k
            }
            let freq = bestV > 0.002 ? Double(bestK) * actualFs / Double(n) : 0.0
            return (freq, Double(bestV), mags)
        }

        let rx = axisSpectrum(xBuf)
        let ry = axisSpectrum(yBuf)
        let rz = axisSpectrum(zBuf)
        let domPair = [(rx.peakHz, rx.peakG), (ry.peakHz, ry.peakG), (rz.peakHz, rz.peakG)].max(by: { $0.1 < $1.1 }) ?? (0, 0)

        // Max-pool all 126 bins into 48 display bars so narrowband peaks are never skipped.
        let half = n / 2
        let bars = 48
        var outBins = [Float](repeating: 0, count: bars)
        for b in 0..<bars {
            let k0 = 1 + (b * (half - 2)) / bars
            let k1 = Swift.max(k0 + 1, 1 + ((b + 1) * (half - 2)) / bars)
            var peakVal: Float = 0
            for k in k0..<Swift.min(k1, half) {
                let m = Swift.max(rx.mags[k], Swift.max(ry.mags[k], rz.mags[k]))
                if m > peakVal { peakVal = m }
            }
            outBins[b] = Swift.min(1.0, peakVal * 4.0)
        }
        return (1.0, (rx.peakHz, ry.peakHz, rz.peakHz, domPair.0, domPair.1, outBins))
    }
}

private final class VarioToneState: @unchecked Sendable {
    private nonisolated let lock = NSLock()
    private nonisolated(unsafe) var vsi: Double = 0.0
    private nonisolated(unsafe) var phase: Double = 0.0
    private nonisolated(unsafe) var beepClock: Double = 0.0
    private nonisolated(unsafe) var env: Double = 0.0

    nonisolated init() {}
    nonisolated func setVSI(_ v: Double) { lock.lock(); vsi = v; lock.unlock() }
    nonisolated func reset() { lock.lock(); vsi = 0; phase = 0; beepClock = 0; env = 0; lock.unlock() }

    nonisolated func nextSample(sampleRate: Double) -> Float {
        lock.lock()
        let v = vsi
        var ph = phase
        var clk = beepClock
        var e = env
        lock.unlock()

        let target: Double
        let freq: Double
        if v > 0.25 {
            freq = Swift.min(1400.0, 560.0 + v * 150.0)
            let period = Swift.max(0.18, 0.72 - v * 0.11)
            clk += 1.0 / sampleRate
            if clk >= period { clk -= period }
            target = (clk < period * 0.45) ? 0.18 : 0.0
        } else if v < -1.0 {
            freq = Swift.max(180.0, 320.0 + v * 28.0)
            target = 0.12
        } else {
            freq = 440.0
            target = 0.0
        }
        // Smooth envelope (~4 ms ramp) prevents clicks on beep edges.
        e += (target - e) * 0.008
        ph += 2.0 * Double.pi * freq / sampleRate
        if ph >= 2.0 * Double.pi { ph -= 2.0 * Double.pi }

        lock.lock()
        phase = ph; beepClock = clk; env = e
        lock.unlock()
        return Float(Darwin.sin(ph) * e)
    }
}

@MainActor
final class MotionLabAnalyzers: ObservableObject {
    // 1. Vibration FFT (100 Hz from shared MotionSensorManager)
    @Published var isVibFFTActive: Bool = false
    @Published var vibBufferProgress: Double = 0
    @Published var vibPeakXHz: Double = 0
    @Published var vibPeakYHz: Double = 0
    @Published var vibPeakZHz: Double = 0
    @Published var vibDominantHz: Double = 0
    @Published var vibPeakAmplitudeG: Double = 0
    @Published var vibSpectrumBins: [Float] = Array(repeating: 0, count: 48)
    private nonisolated let vibBuffer = VibFFTBuffer()

    // 2. Magnetic Anomaly Scope (calibrated ΔX, ΔY, ΔZ from shared MotionSensorManager)
    @Published var isMagScopeActive: Bool = false
    @Published var magBaseX: Double = 0
    @Published var magBaseY: Double = 0
    @Published var magBaseZ: Double = 0
    @Published var magDeltaX: Double = 0
    @Published var magDeltaY: Double = 0
    @Published var magDeltaZ: Double = 0
    @Published var magAnomalyUT: Double = 0
    @Published var magHistory: [Double] = Array(repeating: 0, count: 60)
    @Published var magStatusText: String = "EMF Baseline Scope Standby"
    private var hasMagBaseline: Bool = false
    private var lastMagHapticTime: TimeInterval = 0
    private let magHaptic = UIImpactFeedbackGenerator(style: .light)

    // 3. Barometric Variometer & QNH (shared CMAltimeter + audio-arbitrated cue)
    @Published var qnhHPa: Double = 1013.25 {
        didSet { recomputeVarioAltitude(resetBaseline: true) }
    }
    @Published var rawPressureHPa: Double = 1013.25
    @Published var calibratedAltM: Double = 0
    @Published var verticalSpeedMps: Double = 0
    @Published var varioHistory: [Double] = Array(repeating: 0, count: 60)
    @Published var varioAudioEnabled: Bool = false
    @Published var varioStatusText: String = "Barometric Variometer Active"
    private var prevVarioAltM: Double? = nil
    private var prevVarioTS: TimeInterval? = nil
    private var varioAudioEngine: AVAudioEngine?
    private nonisolated let varioTone = VarioToneState()
    private var isVarioSubscribed: Bool = false

    weak var sharedContext: SharedSensorContext?

    // MARK: Vibration FFT

    func toggleVibFFT() {
        if isVibFFTActive { stopVibFFT() } else { startVibFFT() }
    }

    func startVibFFT() {
        guard let motion = sharedContext?.motion else { return }
        if !motion.isActive { motion.start() }
        vibBuffer.reset()
        vibBufferProgress = 0
        isVibFFTActive = true
        motion.requestRate(100.0, ownerID: "core.vibFFT")
        motion.subscribeRawAccel(ownerID: "core.vibFFT") { [weak self] ax, ay, az, ts in
            guard let self else { return }
            let out = self.vibBuffer.ingest(x: ax, y: ay, z: az, ts: ts)
            Task { @MainActor [weak self] in
                guard let self, self.isVibFFTActive else { return }
                self.vibBufferProgress = out.progress
                if let r = out.result {
                    self.vibPeakXHz = r.px
                    self.vibPeakYHz = r.py
                    self.vibPeakZHz = r.pz
                    self.vibDominantHz = r.dom
                    self.vibPeakAmplitudeG = r.amp
                    self.vibSpectrumBins = r.bins
                }
            }
        }
    }

    func stopVibFFT() {
        isVibFFTActive = false
        sharedContext?.motion?.unsubscribeRawAccel(ownerID: "core.vibFFT")
        sharedContext?.motion?.releaseRate(ownerID: "core.vibFFT")
    }

    // MARK: EMF Anomaly Scope

    func toggleMagScope() {
        if isMagScopeActive { stopMagScope() } else { startMagScope() }
    }

    func startMagScope() {
        guard let motion = sharedContext?.motion else { return }
        if !motion.isActive { motion.start() }
        hasMagBaseline = false
        isMagScopeActive = true
        magStatusText = "Locking baseline field..."
        magHaptic.prepare()
        motion.subscribeDeviceMotion(ownerID: "core.magScope") { [weak self] data in
            guard let self, self.isMagScopeActive else { return }
            let x = data.magneticField.field.x
            let y = data.magneticField.field.y
            let z = data.magneticField.field.z
            if !self.hasMagBaseline {
                self.magBaseX = x; self.magBaseY = y; self.magBaseZ = z
                self.hasMagBaseline = true
                self.magStatusText = "Baseline locked — scan for anomalies"
            }
            let dx = x - self.magBaseX
            let dy = y - self.magBaseY
            let dz = z - self.magBaseZ
            let mag = Darwin.sqrt(dx * dx + dy * dy + dz * dz)
            self.magDeltaX = dx; self.magDeltaY = dy; self.magDeltaZ = dz
            self.magAnomalyUT = mag
            self.magHistory.append(mag)
            if self.magHistory.count > 60 { self.magHistory.removeFirst() }

            if mag > 80.0 {
                self.magStatusText = String(format: "Strong Anomaly (%.1f uT)", mag)
                let now = CACurrentMediaTime()
                if now - self.lastMagHapticTime >= 0.45 {
                    self.lastMagHapticTime = now
                    self.magHaptic.impactOccurred()
                }
            } else if mag > 25.0 {
                self.magStatusText = String(format: "Elevated Field (%.1f uT)", mag)
            } else {
                self.magStatusText = "Nominal Baseline"
            }
        }
    }

    func zeroMagBaseline() {
        guard let m = sharedContext?.motion else { return }
        magBaseX = m.magX; magBaseY = m.magY; magBaseZ = m.magZ
        hasMagBaseline = true
        magDeltaX = 0; magDeltaY = 0; magDeltaZ = 0; magAnomalyUT = 0
        magHistory = Array(repeating: 0, count: 60)
        magStatusText = "Baseline Re-Zeroed"
    }

    func stopMagScope() {
        isMagScopeActive = false
        sharedContext?.motion?.unsubscribeDeviceMotion(ownerID: "core.magScope")
        magStatusText = "EMF Baseline Scope Standby"
    }

    // MARK: Barometric Variometer & QNH

    func ensureVarioSubscribed() {
        guard !isVarioSubscribed, let motion = sharedContext?.motion else { return }
        isVarioSubscribed = true
        if !CMAltimeter.isRelativeAltitudeAvailable() {
            varioStatusText = "Barometer unavailable on this device"
            return
        }
        if let pKPa = motion.pressureKPa {
            rawPressureHPa = pKPa * 10.0
            recomputeVarioAltitude(resetBaseline: true)
        }
        motion.subscribeAltimeter(ownerID: "core.vario") { [weak self] pKPa, _, ts in
            guard let self else { return }
            self.rawPressureHPa = pKPa * 10.0
            self.recomputeVarioAltitude(sampleTS: ts, resetBaseline: false)
        }
        varioStatusText = "Live QNH Altimeter (Shared Barometer)"
    }

    private func recomputeVarioAltitude(sampleTS: TimeInterval? = nil, resetBaseline: Bool) {
        let ratio = Swift.max(0.01, rawPressureHPa / Swift.max(850.0, qnhHPa))
        let alt = 44330.0 * (1.0 - Darwin.pow(ratio, 1.0 / 5.255))
        calibratedAltM = alt
        if resetBaseline {
            // Prevent bogus VSI spikes when the user drags the QNH slider!
            prevVarioAltM = alt
            verticalSpeedMps = 0
            varioTone.setVSI(0)
            return
        }
        if let ts = sampleTS {
            if let prevA = prevVarioAltM, let prevT = prevVarioTS, ts - prevT >= 0.15 {
                let rawVSI = (alt - prevA) / (ts - prevT)
                verticalSpeedMps = verticalSpeedMps * 0.65 + rawVSI * 0.35
                varioHistory.append(verticalSpeedMps)
                if varioHistory.count > 60 { varioHistory.removeFirst() }
                varioTone.setVSI(verticalSpeedMps)
                prevVarioAltM = alt
                prevVarioTS = ts
            } else if prevVarioAltM == nil {
                prevVarioAltM = alt
                prevVarioTS = ts
            }
        }
    }

    func toggleVarioAudio() {
        if varioAudioEnabled { stopVarioAudio() } else { startVarioAudio() }
    }

    private func startVarioAudio() {
        stopVarioAudio()
        varioTone.reset()
        sharedContext?.acquireResources([.audioOutput], ownerID: "core.varioAudio", label: "Vario Tone") { [weak self] in
            self?.stopVarioAudio()
        }
        do {
            try SharedAudioSessionHelper.configure(category: .playback, mode: .default)
            let engine = AVAudioEngine()
            let sr = AVAudioSession.sharedInstance().sampleRate > 0 ? AVAudioSession.sharedInstance().sampleRate : 44100.0
            guard let fmt = AVAudioFormat(standardFormatWithSampleRate: sr, channels: 1) else {
                sharedContext?.releaseResources(ownerID: "core.varioAudio")
                return
            }
            let tone = varioTone
            let node = AVAudioSourceNode(format: fmt) { _, _, frameCount, audioBufferList -> OSStatus in
                let abl = UnsafeMutableAudioBufferListPointer(audioBufferList)
                guard let buf = abl.first, let ptr = buf.mData?.assumingMemoryBound(to: Float.self) else { return noErr }
                for i in 0..<Int(frameCount) { ptr[i] = tone.nextSample(sampleRate: sr) }
                return noErr
            }
            engine.attach(node)
            engine.connect(node, to: engine.mainMixerNode, format: fmt)
            try engine.start()
            varioAudioEngine = engine
            varioAudioEnabled = true
        } catch {
            varioStatusText = "Audio tone error: \(error.localizedDescription)"
            sharedContext?.releaseResources(ownerID: "core.varioAudio")
        }
    }

    func stopVarioAudio() {
        varioAudioEngine?.stop()
        varioAudioEngine = nil
        varioAudioEnabled = false
        varioTone.reset()
        sharedContext?.releaseResources(ownerID: "core.varioAudio")
    }

    func stopAll() {
        stopVibFFT()
        stopMagScope()
        stopVarioAudio()
    }
}

// MARK: - 4. Metal GPU, Accelerate vDSP & CoreML Compute Inspector (Absorbed into Compute Card)

private struct ComputeBenchResult: Sendable {
    let gpuName: String
    let gpuGflops: Double
    let metalLatencyMs: Double
    let matrixGflops: Double
    let computeDevicesSummary: String
}

@MainActor
final class ComputeBenchManager: ObservableObject {
    @Published var isRunning: Bool = false
    @Published var gpuDeviceName: String = "--"
    @Published var gpuGFLOPS: Double = 0
    @Published var matrixGFLOPS: Double = 0
    @Published var metalLatencyMs: Double = 0
    @Published var computeDevicesSummary: String = "--"
    @Published var statusText: String = "Tap Run Benchmark to profile GPU & Accelerate"

    private var benchTask: Task<Void, Never>? = nil

    func cancel() {
        benchTask?.cancel()
        benchTask = nil
        isRunning = false
    }

    func runBenchmark() {
        guard !isRunning else { return }
        isRunning = true
        statusText = "Compiling Metal kernel & warming up CPU/GPU..."

        benchTask = Task.detached(priority: .userInitiated) { [weak self] in
            let result = Self.executeBenchmark()
            await MainActor.run { [weak self] in
                guard let self else { return }
                self.benchTask = nil
                self.isRunning = false
                guard let result else {
                    self.statusText = "Benchmark cancelled"
                    return
                }
                self.gpuDeviceName = result.gpuName
                self.gpuGFLOPS = result.gpuGflops
                self.metalLatencyMs = result.metalLatencyMs
                self.matrixGFLOPS = result.matrixGflops
                self.computeDevicesSummary = result.computeDevicesSummary
                self.statusText = result.gpuGflops > 0
                    ? String(format: "%@ | GPU %.0f GF | vDSP %.0f GF", result.gpuName, result.gpuGflops, result.matrixGflops)
                    : String(format: "Metal unavailable | vDSP %.0f GF", result.matrixGflops)
            }
        }
    }

    nonisolated private static func executeBenchmark() -> ComputeBenchResult? {
        // CoreML device enumeration (honest: reports available accelerators without claiming fake ANE GFLOPS)
        let devs = MLModel.availableComputeDevices
        let names = devs.map { d -> String in
            switch d {
            case .cpu: return "CPU"
            case .gpu: return "GPU"
            case .neuralEngine: return "Neural Engine"
            @unknown default: return "Other"
            }
        }
        let devSummary = names.isEmpty ? "Unknown" : names.joined(separator: " + ")

        var gpuName = "Unavailable"
        var gpuGflops = 0.0
        var gpuMs = 0.0

        if let mtl = MTLCreateSystemDefaultDevice(), let queue = mtl.makeCommandQueue() {
            gpuName = mtl.name
            let shader = """
            #include <metal_stdlib>
            using namespace metal;
            kernel void fma_bench(device float *out [[buffer(0)]], uint id [[thread_position_in_grid]]) {
                float x = float(id) * 0.0001f + 1.0f;
                float y = 1.00001f;
                for (int i = 0; i < 512; ++i) { x = fma(x, y, 0.0001f); y = fma(y, 0.99999f, 0.0002f); }
                out[id] = x + y;
            }
            """
            let threadCount = 1_048_576
            if let lib = try? mtl.makeLibrary(source: shader, options: nil),
               let fn = lib.makeFunction(name: "fma_bench"),
               let pipe = try? mtl.makeComputePipelineState(function: fn),
               let buf = mtl.makeBuffer(length: threadCount * MemoryLayout<Float>.size, options: .storageModeShared) {
                let tgSize = Swift.min(pipe.maxTotalThreadsPerThreadgroup, 256)
                let tg = MTLSize(width: tgSize, height: 1, depth: 1)
                let grid = MTLSize(width: threadCount, height: 1, depth: 1)

                // Warmup pass
                if let warm = queue.makeCommandBuffer(), let enc = warm.makeComputeCommandEncoder() {
                    enc.setComputePipelineState(pipe)
                    enc.setBuffer(buf, offset: 0, index: 0)
                    enc.dispatchThreads(grid, threadsPerThreadgroup: tg)
                    enc.endEncoding()
                    warm.commit()
                    warm.waitUntilCompleted()
                }
                if Task.isCancelled { return nil }

                // Timed GPU pass using hardware gpuStartTime / gpuEndTime when available
                if let cmd = queue.makeCommandBuffer(), let enc = cmd.makeComputeCommandEncoder() {
                    enc.setComputePipelineState(pipe)
                    enc.setBuffer(buf, offset: 0, index: 0)
                    enc.dispatchThreads(grid, threadsPerThreadgroup: tg)
                    enc.endEncoding()
                    let hostT0 = CACurrentMediaTime()
                    cmd.commit()
                    cmd.waitUntilCompleted()
                    let hostDt = CACurrentMediaTime() - hostT0
                    if cmd.status == .completed {
                        let gpuDt = cmd.gpuEndTime > cmd.gpuStartTime ? (cmd.gpuEndTime - cmd.gpuStartTime) : hostDt
                        gpuMs = gpuDt * 1000.0
                        // 2 FMAs/iter * 2 FLOPs/FMA * 512 iters = 2048 FLOPs/thread
                        let totalFlops = Double(threadCount) * 2048.0
                        gpuGflops = (totalFlops / Swift.max(gpuDt, 1e-6)) / 1e9
                    }
                }
            }
        }

        if Task.isCancelled { return nil }

        // Accelerate vDSP_mmul 512x512 FP32 with warmup + 3 timed runs
        let m = 512
        let a = [Float](repeating: 1.001, count: m * m)
        let b = [Float](repeating: 0.999, count: m * m)
        var c = [Float](repeating: 0, count: m * m)
        vDSP_mmul(a, 1, b, 1, &c, 1, vDSP_Length(m), vDSP_Length(m), vDSP_Length(m))
        let t0 = CACurrentMediaTime()
        for _ in 0..<3 {
            vDSP_mmul(a, 1, b, 1, &c, 1, vDSP_Length(m), vDSP_Length(m), vDSP_Length(m))
        }
        let matDt = (CACurrentMediaTime() - t0) / 3.0
        let matGflops = (2.0 * Double(m) * Double(m) * Double(m) / Swift.max(matDt, 1e-6)) / 1e9

        return ComputeBenchResult(
            gpuName: gpuName,
            gpuGflops: gpuGflops,
            metalLatencyMs: gpuMs,
            matrixGflops: matGflops,
            computeDevicesSummary: devSummary
        )
    }
}
