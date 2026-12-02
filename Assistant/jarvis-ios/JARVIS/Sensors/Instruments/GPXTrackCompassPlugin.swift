import SwiftUI
import Combine
import Foundation
import CoreLocation
import Darwin

struct GPXTrackPoint {
    let lat: Double
    let lon: Double
    let ele: Double
    let speedMps: Double
    let date: Date
}

struct SavedWaypoint: Identifiable {
    let id = UUID()
    let name: String
    let lat: Double
    let lon: Double
}

@MainActor
final class GPXTrackCompassPlugin: InstrumentPlugin, ObservableObject {
    let id = "plugin.gpxCompass"
    let title = "GPX / KML Track & Waypoint Compass"
    let subtitle = "GPS breadcrumb logger, .gpx/.kml export & return bearing compass"
    let icon = "map.circle"
    let accent = LabTheme.teal
    let category = InstrumentCategory.motionPhysics

    let infoOverview = "Records live GNSS breadcrumbs (latitude, longitude, MSL elevation, speed, ISO timestamp) into standard GPX 1.1 or KML files for sharing to mapping apps, and computes real-time Haversine distance and true bearing back to any saved waypoint."
    let hardwareSource = "CoreLocation GNSS | GPX 1.1 / KML XML Serializer | Great-Circle Navigation"
    let usageTips = "Tap Drop Waypoint to mark your car, camp, or trailhead, and Start Track to log breadcrumbs. Export GPX or KML anytime."

    @Published var isRecording: Bool = false
    @Published var trackPoints: [GPXTrackPoint] = []
    @Published var totalTrackDistanceM: Double = 0
    @Published var waypoints: [SavedWaypoint] = []
    @Published var activeWaypointID: UUID? = nil
    @Published var waypointDistanceM: Double? = nil
    @Published var waypointBearingDeg: Double? = nil
    @Published var exportedURL: URL? = nil
    @Published var statusText: String = "GPX Recorder Standby"

    private var timer: Timer?
    private weak var boundContext: SharedSensorContext?

    func toggleRecording(context: SharedSensorContext) {
        boundContext = context
        if isRecording { stopRecording() } else { startRecording(context: context) }
    }

    func startRecording(context: SharedSensorContext) {
        boundContext = context
        trackPoints.removeAll()
        totalTrackDistanceM = 0
        exportedURL = nil
        isRecording = true
        statusText = "Recording GPS track..."
        samplePoint()
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.samplePoint()
            }
        }
    }

    func stopRecording() {
        timer?.invalidate(); timer = nil
        isRecording = false
        statusText = "Track Stopped (\(trackPoints.count) pts)"
    }

    private func samplePoint() {
        guard let loc = boundContext?.location?.lastLocation else { return }
        let pt = GPXTrackPoint(
            lat: loc.coordinate.latitude,
            lon: loc.coordinate.longitude,
            ele: loc.altitude,
            speedMps: max(0, loc.speed),
            date: Date()
        )
        if let prev = trackPoints.last {
            let pLoc = CLLocation(latitude: prev.lat, longitude: prev.lon)
            let d = loc.distance(from: pLoc)
            if d >= 1.0 {
                totalTrackDistanceM += d
                trackPoints.append(pt)
            }
        } else {
            trackPoints.append(pt)
        }
        updateWaypointNav(from: loc)
    }

    func dropWaypoint(context: SharedSensorContext) {
        boundContext = context
        guard let loc = context.location?.lastLocation else {
            statusText = "Waiting for GPS lock..."
            return
        }
        let wp = SavedWaypoint(name: "WP-\(waypoints.count + 1)", lat: loc.coordinate.latitude, lon: loc.coordinate.longitude)
        waypoints.append(wp)
        activeWaypointID = wp.id
        updateWaypointNav(from: loc)
        statusText = "Saved \(wp.name)"
    }

    func updateWaypointNav(from current: CLLocation) {
        guard let wpID = activeWaypointID,
              let wp = waypoints.first(where: { $0.id == wpID }) else { return }
        let target = CLLocation(latitude: wp.lat, longitude: wp.lon)
        waypointDistanceM = current.distance(from: target)

        let lat1 = current.coordinate.latitude * .pi / 180.0
        let lon1 = current.coordinate.longitude * .pi / 180.0
        let lat2 = wp.lat * .pi / 180.0
        let lon2 = wp.lon * .pi / 180.0
        let dLon = lon2 - lon1
        let y = sin(dLon) * cos(lat2)
        let x = cos(lat1) * sin(lat2) - sin(lat1) * cos(lat2) * cos(dLon)
        var brg = atan2(y, x) * 180.0 / .pi
        if brg < 0 { brg += 360.0 }
        waypointBearingDeg = brg
    }

    func exportGPX() {
        guard !trackPoints.isEmpty else { return }
        let iso = ISO8601DateFormatter()
        var xml = """
        <?xml version="1.0" encoding="UTF-8"?>
        <gpx version="1.1" creator="iPhoneSensorHub" xmlns="http://www.topografix.com/GPX/1/1">
        <trk><name>SensorHub Track</name><trkseg>
        """
        for pt in trackPoints {
            xml += String(format: "\n  <trkpt lat=\"%.6f\" lon=\"%.6f\"><ele>%.1f</ele><time>%@</time></trkpt>", pt.lat, pt.lon, pt.ele, iso.string(from: pt.date))
        }
        xml += "\n</trkseg></trk>\n</gpx>\n"
        let url = LocalLogLibraryManager.logsDirectoryURL().appendingPathComponent("track_\(Int(Date().timeIntervalSince1970)).gpx")
        if (try? xml.write(to: url, atomically: true, encoding: .utf8)) != nil {
            exportedURL = url
            statusText = "Exported \(url.lastPathComponent)"
        }
    }

    func exportKML() {
        guard !trackPoints.isEmpty else { return }
        let coords = trackPoints.map { String(format: "%.6f,%.6f,%.1f", $0.lon, $0.lat, $0.ele) }.joined(separator: " ")
        let kml = """
        <?xml version="1.0" encoding="UTF-8"?>
        <kml xmlns="http://www.opengis.net/kml/2.2"><Document><name>SensorHub Track</name>
        <Placemark><LineString><coordinates>\(coords)</coordinates></LineString></Placemark>
        </Document></kml>
        """
        let url = LocalLogLibraryManager.logsDirectoryURL().appendingPathComponent("track_\(Int(Date().timeIntervalSince1970)).kml")
        if (try? kml.write(to: url, atomically: true, encoding: .utf8)) != nil {
            exportedURL = url
            statusText = "Exported \(url.lastPathComponent)"
        }
    }

    func pause() { stopRecording() }
    func resume() {}

    func makeBody(compact: Bool, context: SharedSensorContext) -> AnyView {
        AnyView(GPXTrackCompassView(plugin: self, context: context, compact: compact))
    }
}

private struct GPXTrackCompassView: View {
    @ObservedObject var plugin: GPXTrackCompassPlugin
    @ObservedObject var context: SharedSensorContext
    let compact: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(String(format: "%.0f m | %d pts", plugin.totalTrackDistanceM, plugin.trackPoints.count))
                        .font(.system(size: 16, weight: .bold, design: .monospaced))
                        .foregroundStyle(LabTheme.primaryText)
                    Text(plugin.statusText)
                        .font(.system(size: 11))
                        .foregroundStyle(LabTheme.secondaryText)
                }
                Spacer()
                Button(plugin.isRecording ? "Stop" : "Record GPX") {
                    plugin.toggleRecording(context: context)
                }
                .font(.system(size: 12, weight: .bold))
                .padding(.horizontal, 10)
                .frame(minHeight: 38)
                .background(plugin.isRecording ? LabTheme.crimson.opacity(0.14) : LabTheme.teal.opacity(0.14))
                .foregroundStyle(plugin.isRecording ? LabTheme.crimson : LabTheme.teal)
                .clipShape(RoundedRectangle(cornerRadius: 8))
            }

            HStack(spacing: 10) {
                MetricCell(label: "WP DIST", value: plugin.waypointDistanceM.map { String(format: "%.0f m", $0) } ?? "--")
                MetricCell(label: "WP BEARING", value: plugin.waypointBearingDeg.map { String(format: "%.0f°", $0) } ?? "--")
                MetricCell(label: "WAYPOINTS", value: "\(plugin.waypoints.count)")
            }

            if !compact {
                HStack(spacing: 8) {
                    Button("Drop Waypoint") { plugin.dropWaypoint(context: context) }
                        .font(.system(size: 11, weight: .bold))
                        .frame(maxWidth: .infinity, minHeight: 36)
                        .background(LabTheme.cobalt.opacity(0.14))
                        .foregroundStyle(LabTheme.cobalt)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                    Button("Export GPX") { plugin.exportGPX() }
                        .font(.system(size: 11, weight: .bold))
                        .padding(.horizontal, 10)
                        .frame(minHeight: 36)
                        .background(LabTheme.wellSurface)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                    Button("Export KML") { plugin.exportKML() }
                        .font(.system(size: 11, weight: .bold))
                        .padding(.horizontal, 10)
                        .frame(minHeight: 36)
                        .background(LabTheme.wellSurface)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                    if let url = plugin.exportedURL {
                        ShareLink(item: url) {
                            Image(systemName: "square.and.arrow.up")
                                .frame(width: 36, height: 36)
                                .background(LabTheme.emerald.opacity(0.14))
                                .foregroundStyle(LabTheme.emerald)
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                        }
                    }
                }
            }
        }
    }
}
