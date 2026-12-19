import Foundation
import SwiftUI

@MainActor
final class VariometerInstrument: InstrumentPlugin {
    let engine: VariometerEngine

    let descriptor = InstrumentDescriptor(
        id: "instrument.variometer",
        title: "Barometric Variometer & QNH",
        subtitle: "Climb rate VSI, QNH altitude & audio cue",
        symbol: "arrow.up.arrow.down.circle",
        accentHex: 0x1459C7,
        category: .motionBody,
        tags: [.field, .navigation, .audio],
        resources: [.audioPlayback],
        permissions: [.motion],
        requirements: [],
        isPassiveSafe: false,
        infoOverview: "Derives QNH-calibrated barometric altitude and vertical speed (VSI) from the shared CMAltimeter with an optional audio-arbitrated variometer tone.",
        hardwareSource: "MotionHub (CMAltimeter) | AVAudioSourceNode",
        usageTips: "Adjust QNH sea-level pressure to match local METAR for true pressure altitude."
    )

    init(engine: VariometerEngine) { self.engine = engine }
    var isRunning: Bool { engine.varioAudioEnabled }
    func pause() { engine.stopVarioAudio() }
    func resume() {}

    func makeBody(compact: Bool, context: SharedSensorContext) -> AnyView {
        engine.sharedContext = context
        return AnyView(VariometerView(engine: engine, compact: compact))
    }
}
