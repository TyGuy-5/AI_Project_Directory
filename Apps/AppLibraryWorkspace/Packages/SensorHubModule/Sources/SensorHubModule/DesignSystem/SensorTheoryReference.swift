import Foundation
import SwiftUI

// MARK: - Sensor Theory Reference (Loaded from Resources/sensor_theory_reference.json)

struct SensorTheoryDocument: Codable, Sendable {
    let title: String
    let subtitle: String
    let howToRead: String
    let vendorNote: String
    let conventions: String
    let domains: [SensorTheoryDomain]
    let samplingTable: [SamplingRow]
    let accuracyTable: [AccuracyRow]
    let sharedResourceLessons: [String]
    let furtherReading: [String]

    var allEntries: [SensorTheoryEntry] {
        domains.flatMap(\.entries)
    }
}

struct SensorTheoryDomain: Codable, Identifiable, Sendable {
    let id: String
    let title: String
    let part: String
    let symbol: String
    let entries: [SensorTheoryEntry]

    var accent: Color {
        switch id {
        case "inertial":    return LabTheme.copper
        case "positioning": return LabTheme.cobalt
        case "optics":      return LabTheme.teal
        case "audio":       return LabTheme.crimson
        case "radios":      return LabTheme.navy
        case "silicon":     return LabTheme.slate
        default:            return LabTheme.cobalt
        }
    }
}

struct SensorTheoryEntry: Codable, Identifiable, Hashable, Sendable {
    var id: Int { number }
    let number: Int
    let title: String
    let whatItIs: String
    let theoryIntro: String
    let theoryBullets: [String]
    let theoryParagraphs: [String]
    let designDecisions: String
    let history: String
    let useCases: String
    let inThisApp: String

    enum CodingKeys: String, CodingKey {
        case number, title, whatItIs, theoryIntro, theoryBullets, theoryParagraphs, designDecisions, history, useCases, inThisApp
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        number = try c.decode(Int.self, forKey: .number)
        title = try c.decode(String.self, forKey: .title)
        whatItIs = try c.decode(String.self, forKey: .whatItIs)
        theoryIntro = (try? c.decode(String.self, forKey: .theoryIntro)) ?? ""
        theoryBullets = (try? c.decode([String].self, forKey: .theoryBullets)) ?? []
        theoryParagraphs = (try? c.decode([String].self, forKey: .theoryParagraphs)) ?? []
        designDecisions = (try? c.decode(String.self, forKey: .designDecisions)) ?? ""
        history = try c.decode(String.self, forKey: .history)
        useCases = try c.decode(String.self, forKey: .useCases)
        inThisApp = try c.decode(String.self, forKey: .inThisApp)
    }

    func matches(query: String) -> Bool {
        let q = query.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !q.isEmpty else { return true }
        return title.lowercased().contains(q)
            || whatItIs.lowercased().contains(q)
            || theoryIntro.lowercased().contains(q)
            || theoryBullets.contains { $0.lowercased().contains(q) }
            || theoryParagraphs.contains { $0.lowercased().contains(q) }
            || designDecisions.lowercased().contains(q)
            || history.lowercased().contains(q)
            || useCases.lowercased().contains(q)
            || inThisApp.lowercased().contains(q)
    }
}

struct SamplingRow: Codable, Identifiable, Sendable {
    var id: String { signal }
    let signal: String
    let rate: String
    let nyquist: String
    let note: String
}

struct AccuracyRow: Codable, Identifiable, Sendable {
    var id: String { measurement }
    let measurement: String
    let performance: String
    let errorSource: String
}

// MARK: - Per-Instrument Design Guide (Loaded from Resources/instrument_design_guide.json)

struct InstrumentDesignNote: Codable, Identifiable, Sendable {
    let id: String
    let overview: [String]
    let designDecisions: [String]
    let hardwareAndArchitecture: [String]
    let calibrationAndLimits: [String]
}

enum InstrumentDesignStore {
    private static let notesByID: [String: InstrumentDesignNote] = {
        guard let url = Bundle.module.url(forResource: "instrument_design_guide", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode([InstrumentDesignNote].self, from: data) else {
            return [:]
        }
        return Dictionary(uniqueKeysWithValues: decoded.map { ($0.id, $0) })
    }()

    static func note(for instrumentID: String) -> InstrumentDesignNote? {
        notesByID[instrumentID]
    }
}

enum SensorTheoryStore {
    static let document: SensorTheoryDocument? = {
        guard let url = Bundle.module.url(forResource: "sensor_theory_reference", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let decoded = try? JSONDecoder().decode(SensorTheoryDocument.self, from: data) else {
            return nil
        }
        return decoded
    }()

    static func domain(for entry: SensorTheoryEntry) -> SensorTheoryDomain? {
        document?.domains.first { $0.entries.contains(where: { $0.number == entry.number }) }
    }

    static func relatedEntries(for instrumentID: String) -> [SensorTheoryEntry] {
        guard let doc = document else { return [] }
        let numbers = relatedEntryNumbers(for: instrumentID)
        let byNum = Dictionary(uniqueKeysWithValues: doc.allEntries.map { ($0.number, $0) })
        return numbers.compactMap { byNum[$0] }
    }

    private static func relatedEntryNumbers(for id: String) -> [Int] {
        switch id {
        // Navigation & Sky
        case "instrument.atomicTime":         return [8]
        case "instrument.astronomySky":       return [8, 2, 3]
        case "instrument.gnssGlobe":          return [7, 3]
        case "instrument.gpxTrack":           return [7, 5]
        case "instrument.indoorPDR":          return [5, 2, 1]
        case "instrument.satelliteRadar":     return [9, 7]
        // Motion & Body
        case "instrument.spiritLevel":        return [1, 2]
        case "instrument.imuScope":           return [1, 2, 3, 4]
        case "instrument.vibFFT":             return [1]
        case "plugin.batchedVibFFT":          return [1]
        case "plugin.gamepadIMU":             return [1, 2]
        case "plugin.opticalFlicker":         return [10, 11]
        case "plugin.dopplerRadar":           return [18, 17]
        case "plugin.displayEDR":             return [26, 16]
        case "instrument.emfAnomaly":         return [3]
        case "instrument.variometer":         return [4]
        case "instrument.airpodsIMU":         return [6, 2]
        case "instrument.tapticLab":          return [19, 1]
        case "plugin.vehicleGG":              return [1, 7]
        case "plugin.physicsLab":             return [1, 2]
        case "plugin.healthKit":              return [5, 15]
        case "plugin.ppgHeartRate":           return [15, 10]
        // Optics & 3D (Imaging)
        case "instrument.manualCamera":       return [10]
        case "instrument.proRAW":             return [10]
        case "instrument.macroBracket":       return [10]
        case "instrument.lightMeter":         return [11, 10]
        case "instrument.torchStrobe":        return [14]
        case "plugin.scopesColor":            return [11, 10]
        case "plugin.visionOCR":              return [10]
        // Optics & 3D (Spatial & Depth)
        case "instrument.lidarDepth":         return [12]
        case "instrument.trueDepth":          return [13]
        case "plugin.lidarARMeasure":         return [12]
        case "plugin.spatialCapture":         return [12, 10]
        case "plugin.uwbRadar":               return [21]
        // Audio & Acoustics
        case "instrument.acousticFFT":        return [17]
        case "instrument.internetRadio":      return [24]
        case "plugin.signalGenerator":        return [18]
        case "plugin.roomRT60":               return [18, 17]
        case "plugin.ultrasonicSonar":        return [18, 17]
        case "plugin.dtmfModem":              return [18]
        case "plugin.spatialMicMatrix":       return [17]
        case "plugin.audioIntel":             return [17]
        // Wireless & Network
        case "instrument.cellularIP":         return [24, 23]
        case "instrument.nfcRfid":            return [20]
        case "plugin.bluetoothLab":           return [22]
        case "plugin.netDiagnostics":         return [23]
        case "plugin.mdnsInspector":          return [23]
        case "plugin.multipeerArray":         return [23, 8]
        // Silicon & System
        case "instrument.powerThermal":       return [25]
        case "instrument.computeProMotion":   return [26, 25]
        case "instrument.proximity":          return [16]
        case "plugin.usbExternalIO":          return [26]
        case "plugin.touchAuth":              return [27, 13]
        case "plugin.sysIntegrations":        return [26]
        // Data & Tools
        case "plugin.telemetryStreamer":      return [23]
        case "plugin.anomalyLogger":          return [1, 3, 17]
        case "instrument.localDataViewer":    return [26]
        case "plugin.scriptWorkbench":        return [26]
        default:                              return []
        }
    }
}
