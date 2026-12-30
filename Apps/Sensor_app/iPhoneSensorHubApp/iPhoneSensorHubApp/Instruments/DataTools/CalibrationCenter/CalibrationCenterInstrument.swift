import Foundation
import SwiftUI

@MainActor
final class CalibrationCenterPlugin: InstrumentPlugin {
    let id = "plugin.calibrationCenter"
    var isRunning: Bool { CalibrationStore.shared.hasActiveCalibration() }

    var descriptor: InstrumentDescriptor {
        InstrumentDescriptor(
            id: id,
            title: "Calibration Center",
            subtitle: "SPL, lux, level & barometer offsets stamped in exports",
            symbol: "slider.horizontal.2.square.on.square",
            accentHex: 0x1459C7,
            category: .dataTools,
            tags: [.tools, .data, .lowPower, .passive],
            resources: [],
            permissions: [],
            requirements: [],
            isPassiveSafe: true,
            infoOverview: "Stores device-specific calibration offsets for microphone SPL (dB), camera lux (scale & offset), spirit level (roll/pitch zero), and barometer (hPa). Every CSV, JSON, GPX, and Notebook export stamps the active calibration header automatically.",
            hardwareSource: "CalibrationStore (UserDefaults) | Live Reference Capture",
            usageTips: "Place the phone on a known flat surface to zero the level, or compare against a reference SPL meter, lux meter, or local airport QNH pressure reading."
        )
    }

    func makeBody(compact: Bool, context: SharedSensorContext) -> AnyView {
        AnyView(CalibrationCenterView(store: CalibrationStore.shared, context: context, compact: compact))
    }

    func pause() {}
    func resume() {}
}
