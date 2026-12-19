import Foundation
import SwiftUI

@MainActor
final class InternetRadioInstrument: InstrumentPlugin {
    let radioScanner: RadioStationManager
    let location: LocationHub

    let descriptor = InstrumentDescriptor(
        id: "instrument.internetRadio",
        title: "Local Broadcast IP Radio",
        subtitle: "GPS-matched live internet radio streams",
        symbol: "radio",
        accentHex: 0x1459C7,
        category: .audioAcoustics,
        tags: [.audio, .network, .field],
        resources: [.audioPlayback],
        permissions: [.locationWhenInUse],
        requirements: [],
        isPassiveSafe: false,
        infoOverview: "Queries nearby broadcast radio stations using live GPS coordinates and streams audio playback via AVPlayer under an arbitrated .audioPlayback lease.",
        hardwareSource: "Radio Browser API | LocationHub | AVPlayer",
        usageTips: "Moved out of the Cellular/IP card into Audio & Acoustics."
    )

    init(radioScanner: RadioStationManager, location: LocationHub) {
        self.radioScanner = radioScanner
        self.location = location
    }

    var isRunning: Bool { radioScanner.playingStationID != nil }
    func pause() { radioScanner.stopPlayback() }
    func resume() {}

    func makeBody(compact: Bool, context: SharedSensorContext) -> AnyView {
        radioScanner.sharedContext = context
        return AnyView(InternetRadioView(radioScanner: radioScanner, location: location, compact: compact))
    }
}
