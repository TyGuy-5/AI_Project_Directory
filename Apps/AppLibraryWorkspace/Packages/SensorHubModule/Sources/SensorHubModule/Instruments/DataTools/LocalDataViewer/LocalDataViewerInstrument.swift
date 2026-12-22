import Foundation
import SwiftUI

@MainActor
final class LocalDataViewerInstrument: InstrumentPlugin {
    let logLibrary: LocalLogLibraryManager

    let descriptor = InstrumentDescriptor(
        id: "instrument.localDataViewer",
        title: "Local Data Viewer",
        subtitle: "Interactive CSV, JSON, GPX & KML graph inspector",
        symbol: "chart.xyaxis.line",
        accentHex: 0x0F8547,
        category: .dataTools,
        tags: [.data, .tools, .lowPower, .passive],
        resources: [],
        permissions: [],
        requirements: [],
        isPassiveSafe: true,
        infoOverview: "Inspect recorded IMU (10 Hz), Audio (10 Hz), Black-Box Multi-Sensor (2 Hz), GPX/KML tracks, or imported files with finger-scrubbing graphs and min/mean/max statistics.",
        hardwareSource: "SensorLogStore (Documents/SensorLogs)",
        usageTips: "Tap Refresh inside the viewer after stopping a recording or running a Script Workbench export."
    )

    init(logLibrary: LocalLogLibraryManager) { self.logLibrary = logLibrary }
    var isRunning: Bool { false }
    func pause() {}
    func resume() {}

    func makeBody(compact: Bool, context: SharedSensorContext) -> AnyView {
        AnyView(LocalDataViewerView(logLibrary: logLibrary, compact: compact))
    }
}
