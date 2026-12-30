import Foundation
import Combine

/// Persistent calibration offsets applied to sensor readouts and stamped into every exported CSV/JSON/GPX/report.
@MainActor
final class CalibrationStore: ObservableObject {
    static let shared = CalibrationStore()

    private let defaultsKey = "iPhoneSensorHub.CalibrationOffsets.v1"

    struct Offsets: Codable, Equatable, Sendable {
        var splOffsetDB: Double = 0.0
        var luxScale: Double = 1.0
        var luxOffset: Double = 0.0
        var levelRollOffsetDeg: Double = 0.0
        var levelPitchOffsetDeg: Double = 0.0
        var barometerOffsetHPa: Double = 0.0
        var updatedAtISO: String = ""
        var notes: String = ""
    }

    @Published var offsets: Offsets {
        didSet { save() }
    }

    init() {
        if let data = UserDefaults.standard.data(forKey: defaultsKey),
           let decoded = try? JSONDecoder().decode(Offsets.self, from: data) {
            self.offsets = decoded
        } else {
            self.offsets = Offsets()
        }
    }

    func applySPL(_ rawDB: Float) -> Float {
        rawDB + Float(offsets.splOffsetDB)
    }

    func applyLux(_ rawLux: Double) -> Double {
        Swift.max(0.0, rawLux * offsets.luxScale + offsets.luxOffset)
    }

    func applyLevel(rollDeg: Double, pitchDeg: Double) -> (rollDeg: Double, pitchDeg: Double) {
        (rollDeg - offsets.levelRollOffsetDeg, pitchDeg - offsets.levelPitchOffsetDeg)
    }

    func applyBarometer(_ rawHPa: Double) -> Double {
        rawHPa + offsets.barometerOffsetHPa
    }

    func zeroLevel(currentRollDeg: Double, currentPitchDeg: Double) {
        offsets.levelRollOffsetDeg = currentRollDeg
        offsets.levelPitchOffsetDeg = currentPitchDeg
        stampUpdated()
    }

    func calibrateBarometer(currentRawHPa: Double, referenceHPa: Double) {
        offsets.barometerOffsetHPa = referenceHPa - currentRawHPa
        stampUpdated()
    }

    func calibrateSPL(currentRawDB: Double, referenceDB: Double) {
        offsets.splOffsetDB = referenceDB - currentRawDB
        stampUpdated()
    }

    func calibrateLuxOffset(currentRawLux: Double, referenceLux: Double) {
        offsets.luxOffset = referenceLux - (currentRawLux * offsets.luxScale)
        stampUpdated()
    }

    func resetAll() {
        offsets = Offsets()
    }

    func hasActiveCalibration() -> Bool {
        offsets.splOffsetDB != 0
            || offsets.luxScale != 1.0
            || offsets.luxOffset != 0
            || offsets.levelRollOffsetDeg != 0
            || offsets.levelPitchOffsetDeg != 0
            || offsets.barometerOffsetHPa != 0
    }

    func stampHeaderComment() -> String {
        let o = offsets
        let updated = o.updatedAtISO.isEmpty ? "default" : o.updatedAtISO
        return String(
            format: "# calibration: spl_offset_db=%.2f lux_scale=%.4f lux_offset=%.2f level_roll_deg=%.3f level_pitch_deg=%.3f baro_offset_hpa=%.2f updated=%@",
            o.splOffsetDB, o.luxScale, o.luxOffset, o.levelRollOffsetDeg, o.levelPitchOffsetDeg, o.barometerOffsetHPa, updated
        )
    }

    func metadataDictionary() -> [String: Any] {
        [
            "spl_offset_db": offsets.splOffsetDB,
            "lux_scale": offsets.luxScale,
            "lux_offset": offsets.luxOffset,
            "level_roll_offset_deg": offsets.levelRollOffsetDeg,
            "level_pitch_offset_deg": offsets.levelPitchOffsetDeg,
            "barometer_offset_hpa": offsets.barometerOffsetHPa,
            "updated_at": offsets.updatedAtISO.isEmpty ? "default" : offsets.updatedAtISO,
            "notes": offsets.notes
        ]
    }

    private func stampUpdated() {
        offsets.updatedAtISO = LocalLogLibraryManager.isoFormatter.string(from: Date())
    }

    private func save() {
        if let data = try? JSONEncoder().encode(offsets) {
            UserDefaults.standard.set(data, forKey: defaultsKey)
        }
    }
}
