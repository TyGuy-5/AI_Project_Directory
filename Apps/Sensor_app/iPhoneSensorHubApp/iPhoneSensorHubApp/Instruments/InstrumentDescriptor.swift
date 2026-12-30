import Foundation

/// Instrument domain grouping used for dashboard filter chips, guides, and organization.
enum InstrumentCategory: String, CaseIterable, Identifiable, Sendable {
    case navigationSky   = "Navigation & Sky"
    case motionBody      = "Motion & Body"
    case optics3D        = "Optics & 3D"
    case audioAcoustics  = "Audio & Acoustics"
    case wirelessNetwork = "Wireless & Network"
    case siliconSystem   = "Silicon & System"
    case dataTools       = "Data & Tools"

    var id: String { rawValue }

    var shortTitle: String {
        switch self {
        case .navigationSky:   return "Nav & Sky"
        case .motionBody:      return "Motion"
        case .optics3D:        return "Optics & 3D"
        case .audioAcoustics:  return "Audio"
        case .wirelessNetwork: return "Wireless"
        case .siliconSystem:   return "System"
        case .dataTools:       return "Data & Tools"
        }
    }

    var icon: String {
        switch self {
        case .navigationSky:   return "globe"
        case .motionBody:      return "gyroscope"
        case .optics3D:        return "camera.aperture"
        case .audioAcoustics:  return "waveform"
        case .wirelessNetwork: return "dot.radiowaves.left.and.right"
        case .siliconSystem:   return "cpu"
        case .dataTools:       return "wrench.and.screwdriver"
        }
    }

    var accentHex: UInt32 {
        switch self {
        case .navigationSky:   return 0x1459C7 // cobalt
        case .motionBody:      return 0xB84517 // copper
        case .optics3D:        return 0x0A7D85 // teal
        case .audioAcoustics:  return 0xBF2126 // crimson
        case .wirelessNetwork: return 0x1459C7 // cobalt
        case .siliconSystem:   return 0x38475E // slate
        case .dataTools:       return 0x0F8547 // emerald
        }
    }
}

/// Tag vocabulary driving tag-query DashboardPresets without hardcoded instrument ID lists.
enum InstrumentTag: String, CaseIterable, Hashable, Sendable {
    case field
    case navigation
    case sky
    case optics
    case imaging
    case spatial
    case audio
    case dsp
    case wireless
    case network
    case silicon
    case system
    case tools
    case data
    case lowPower
    case passive
    case body
    case camera
    case torch
    case hardware
}

/// Trust tier distinguishing reference-checked core instruments from experimental or simulated ones.
enum ValidationTier: String, Sendable {
    case validated = "Validated"
    case experimental = "Experimental"
    case simulation = "Simulation"

    static let validatedIDs: Set<String> = [
        "plugin.spiritLevel",
        "plugin.imuEmf",
        "plugin.vibrationFFT",
        "plugin.acousticFFT",
        "plugin.atomicTime",
        "plugin.gnssGlobe",
        "plugin.gpxTrack",
        "plugin.lightMeter",
        "plugin.opticalFlicker",
        "plugin.dspSelfTest"
    ]

    static let simulationIDs: Set<String> = [
        "plugin.satelliteRadar"
    ]

    static func tier(for id: String) -> ValidationTier {
        if simulationIDs.contains(id) { return .simulation }
        if validatedIDs.contains(id) { return .validated }
        return .experimental
    }
}

/// Pure-Foundation metadata describing an instrument plugin.
struct InstrumentDescriptor: Identifiable, Sendable {
    let id: String                       // stable, used by LayoutStore v6
    let title: String
    let subtitle: String
    let symbol: String
    let accentHex: UInt32
    let category: InstrumentCategory
    let tags: Set<InstrumentTag>
    let resources: Set<HardwareResource>
    let permissions: [Permission]
    let requirements: [DeviceRequirement]
    let isPassiveSafe: Bool
    let infoOverview: String
    let hardwareSource: String
    let usageTips: String

    var validationTier: ValidationTier {
        ValidationTier.tier(for: id)
    }
}

/// Groups multiple independent InstrumentPlugins into a single tabbed dashboard card.
struct InstrumentSuite: Identifiable, Sendable {
    let id: String
    let title: String
    let subtitle: String
    let symbol: String
    let accentHex: UInt32
    let category: InstrumentCategory
    let tabIDs: [String]
    let tabLabels: [String: String]
}
