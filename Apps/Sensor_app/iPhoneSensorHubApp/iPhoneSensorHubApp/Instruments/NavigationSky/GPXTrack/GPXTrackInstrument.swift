import Foundation
import SwiftUI

@MainActor
final class GPXTrackInstrument: InstrumentPlugin {
    let navTrack: NavigationTrackManager
    let location: LocationHub
    let logLibrary: LocalLogLibraryManager

    let descriptor = InstrumentDescriptor(
        id: "instrument.gpxTrack",
        title: "GPX / KML Track Recorder",
        subtitle: "Route logging & waypoint bearing compass",
        symbol: "point.topleft.down.curvedto.point.bottomright.up",
        accentHex: 0x0F8547,
        category: .navigationSky,
        tags: [.field, .navigation, .data],
        resources: [],
        permissions: [.locationWhenInUse],
        requirements: [],
        isPassiveSafe: false,
        infoOverview: "Records GNSS tracks to GPX and KML formats with waypoint pins and live great-circle bearing/distance navigation.",
        hardwareSource: "LocationHub | SensorLogStore (GPX/KML)",
        usageTips: "Exported tracks appear immediately in the Local Data Viewer."
    )

    init(navTrack: NavigationTrackManager, location: LocationHub, logLibrary: LocalLogLibraryManager) {
        self.navTrack = navTrack
        self.location = location
        self.logLibrary = logLibrary
    }

    var isRunning: Bool { navTrack.isRecordingTrack }
    func pause() { navTrack.stopRecording() }
    func resume() {}

    func makeBody(compact: Bool, context: SharedSensorContext) -> AnyView {
        AnyView(GPXTrackView(navTrack: navTrack, location: location, logLibrary: logLibrary, compact: compact))
    }
}
