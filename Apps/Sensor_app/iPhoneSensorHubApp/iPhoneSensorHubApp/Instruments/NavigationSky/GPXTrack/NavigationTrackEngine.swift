import Foundation
import Combine
import CoreGraphics
import CoreLocation
import CoreMotion
import Darwin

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
    private var smoothedAltM: Double? = nil
    private var gainAnchorAltM: Double? = nil
    private let waypointsKey = "iPhoneSensorHub.NavWaypoints.v1"
    weak var sharedContext: SharedSensorContext?

    init() {
        loadWaypoints()
        syncNavTimer()
    }

    deinit {
        recordTimer?.invalidate()
        navTimer?.invalidate()
    }

    func toggleRecording() {
        if isRecordingTrack { stopRecording() } else { startRecording() }
    }

    private func syncNavTimer() {
        if activeWaypointID != nil {
            guard navTimer == nil else { return }
            navTimer = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.refreshWaypointGuidance()
                }
            }
        } else {
            navTimer?.invalidate()
            navTimer = nil
        }
    }

    func startRecording() {
        guard !isRecordingTrack else { return }
        sharedContext?.location?.requestLocation(ownerID: "instrument.gpxTrack", needsHeading: true)
        trackPoints.removeAll()
        totalDistanceM = 0
        elevationGainM = 0
        smoothedAltM = nil
        gainAnchorAltM = nil
        exportURL = nil
        isRecordingTrack = true
        gpxStatusText = "Recording GPS track (foreground only · 2s, >= 1 m move)..."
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
        sharedContext?.location?.releaseLocation(ownerID: "instrument.gpxTrack")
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
        }
        // EMA-smoothed altitude with 1.5 m hysteresis captures gentle climbs while rejecting GPS vertical jitter.
        if loc.verticalAccuracy > 0 && loc.verticalAccuracy <= 25.0 {
            let smoothed = smoothedAltM.map { $0 * 0.75 + loc.altitude * 0.25 } ?? loc.altitude
            smoothedAltM = smoothed
            if let anchor = gainAnchorAltM {
                if smoothed - anchor >= 1.5 {
                    elevationGainM += smoothed - anchor
                    gainAnchorAltM = smoothed
                } else if anchor - smoothed >= 1.5 {
                    gainAnchorAltM = smoothed
                }
            } else {
                gainAnchorAltM = smoothed
            }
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
        syncNavTimer()
        refreshWaypointGuidance()
        gpxStatusText = "Dropped \(label)"
    }

    func selectWaypoint(_ id: UUID) {
        activeWaypointID = id
        syncNavTimer()
        refreshWaypointGuidance()
    }

    func deleteWaypoint(_ id: UUID) {
        waypoints.removeAll { $0.id == id }
        if activeWaypointID == id { activeWaypointID = waypoints.first?.id }
        saveWaypoints()
        syncNavTimer()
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
        xml += "  <metadata><desc>\(xmlEscape(CalibrationStore.shared.stampHeaderComment()))</desc></metadata>\n"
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

    // MARK: Indoor PDR (uses shared MotionHub pedometer — no duplicate CMPedometer!)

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
        navTimer?.invalidate()
        navTimer = nil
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
