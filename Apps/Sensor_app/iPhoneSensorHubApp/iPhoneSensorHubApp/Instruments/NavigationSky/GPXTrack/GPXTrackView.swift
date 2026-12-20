import SwiftUI

struct GPXTrackView: View {
    @ObservedObject var navTrack: NavigationTrackManager
    @ObservedObject var location: LocationHub
    @ObservedObject var logLibrary: LocalLogLibraryManager
    let compact: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if compact {
                HStack(spacing: 8) {
                    MetricCell(label: "POINTS", value: "\(navTrack.trackPoints.count)")
                    MetricCell(label: "WAYPTS", value: "\(navTrack.waypoints.count)")
                    MetricCell(label: "TRACK", value: navTrack.isRecordingTrack ? "REC" : "IDLE", accent: navTrack.isRecordingTrack ? LabTheme.crimson : LabTheme.secondaryText)
                }
            } else {
                gpxTrackSection
            }
        }
    }

private var gpxTrackSection: some View {
    VStack(alignment: .leading, spacing: 10) {
        HStack {
            Text(navTrack.gpxStatusText)
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(LabTheme.secondaryText)
                .lineLimit(1)
            Spacer()
            Button(navTrack.isRecordingTrack ? "Stop" : "Record Track") { navTrack.toggleRecording() }
                .buttonStyle(LabActionButtonStyle(color: navTrack.isRecordingTrack ? LabTheme.crimson : LabTheme.cobalt, isActive: navTrack.isRecordingTrack, filledWhenInactive: true))
        }
        HStack(spacing: 8) {
            MetricCell(label: "POINTS", value: "\(navTrack.trackPoints.count)")
            MetricCell(label: "DISTANCE", value: String(format: "%.0f m", navTrack.totalDistanceM))
            MetricCell(label: "ELEV GAIN", value: String(format: "+%.0f m", navTrack.elevationGainM))
        }
        Text("Foreground only: locking the screen pauses location updates.")
            .font(.caption)
            .foregroundStyle(LabTheme.secondaryText)
        if let wpDist = navTrack.waypointDistanceM, let wpBrg = navTrack.waypointBearingDeg {
            let relAngle = wpBrg - (location.trueHeadingDeg ?? location.magneticHeadingDeg ?? 0)
            HStack(spacing: 12) {
                Image(systemName: "location.north.fill")
                    .font(.system(size: 22))
                    .foregroundStyle(LabTheme.cobalt)
                    .rotationEffect(.degrees(relAngle))
                    .frame(width: 40, height: 40)
                    .background(LabTheme.cobalt.opacity(0.12))
                    .clipShape(Circle())
                VStack(alignment: .leading, spacing: 2) {
                    Text(navTrack.waypoints.first(where: { $0.id == navTrack.activeWaypointID })?.name ?? "Waypoint")
                        .font(.system(size: 13, weight: .bold))
                    Text(String(format: "%.0f m away · True Brg %.0f°", wpDist, wpBrg))
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(LabTheme.secondaryText)
                }
                Spacer()
            }
            .padding(10).background(LabTheme.wellSurface).clipShape(RoundedRectangle(cornerRadius: 10))
        }
        HStack(spacing: 8) {
            Button("Drop Waypoint") { navTrack.dropWaypoint() }
                .buttonStyle(LabActionButtonStyle(color: LabTheme.teal))
                .frame(maxWidth: .infinity)
            Button("Export GPX") { navTrack.exportGPX() }
                .buttonStyle(LabActionButtonStyle(color: LabTheme.cobalt))
            Button("Export KML") { navTrack.exportKML() }
                .buttonStyle(LabActionButtonStyle(color: LabTheme.slate))
        }
        if let url = navTrack.exportURL {
            ShareLink(item: url) {
                Label("Share \(url.lastPathComponent)", systemImage: "square.and.arrow.up").frame(maxWidth: .infinity)
            }
            .buttonStyle(LabActionButtonStyle(color: LabTheme.emerald, isActive: true))
        }
        if !navTrack.waypoints.isEmpty {
            ScrollView {
                VStack(spacing: 5) {
                    ForEach(navTrack.waypoints) { wp in
                        HStack {
                            Button {
                                navTrack.selectWaypoint(wp.id)
                            } label: {
                                HStack {
                                    Image(systemName: navTrack.activeWaypointID == wp.id ? "mappin.circle.fill" : "mappin.circle")
                                        .foregroundStyle(navTrack.activeWaypointID == wp.id ? LabTheme.cobalt : LabTheme.secondaryText)
                                    Text(wp.name).font(.system(size: 12, weight: .bold)).foregroundStyle(LabTheme.primaryText)
                                    Spacer()
                                    Text(String(format: "%.4f, %.4f", wp.lat, wp.lon)).font(.system(size: 10, design: .monospaced)).foregroundStyle(LabTheme.secondaryText)
                                }
                            }
                            .buttonStyle(.plain)
                            Button(role: .destructive) { navTrack.deleteWaypoint(wp.id) } label: {
                                Image(systemName: "trash").font(.system(size: 12)).foregroundStyle(LabTheme.crimson)
                            }
                        }
                        .padding(.horizontal, 10).padding(.vertical, 6)
                        .background(LabTheme.wellSurface).clipShape(RoundedRectangle(cornerRadius: 8))
                    }
                }
            }
            .frame(maxHeight: 110)
        }
    }
}
}
