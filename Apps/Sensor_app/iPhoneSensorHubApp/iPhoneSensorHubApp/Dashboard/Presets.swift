import Foundation

/// Tag-query presets — no hardcoded instrument ID lists.
enum DashboardPreset: String, CaseIterable, Identifiable, Sendable {
    case allSensors = "All Instruments"
    case validatedCore = "Validated Core"
    case fieldNav = "Field & Navigation"
    case opticalPhoto = "Optics, LiDAR & Camera"
    case rfHardware = "RF, Network & Hardware"
    case lowPower = "Low Power Essentials"

    var id: String { rawValue }

    /// An instrument matches when it carries at least one tag in `anyOfTags` (or all if nil).
    var anyOfTags: Set<InstrumentTag>? {
        switch self {
        case .allSensors, .validatedCore: return nil
        case .fieldNav:     return [.field, .navigation]
        case .opticalPhoto: return [.optics, .imaging, .spatial]
        case .rfHardware:   return [.wireless, .network, .audio, .silicon, .hardware]
        case .lowPower:     return [.lowPower]
        }
    }

    var compactTags: Set<InstrumentTag> {
        switch self {
        case .lowPower: return [.sky]
        default:        return []
        }
    }

    func matches(_ descriptor: InstrumentDescriptor) -> Bool {
        if self == .validatedCore {
            return descriptor.validationTier == .validated
        }
        guard let anyOfTags else { return true }
        return !descriptor.tags.isDisjoint(with: anyOfTags)
    }

    func shouldCompact(_ descriptor: InstrumentDescriptor) -> Bool {
        !descriptor.tags.isDisjoint(with: compactTags)
    }
}
