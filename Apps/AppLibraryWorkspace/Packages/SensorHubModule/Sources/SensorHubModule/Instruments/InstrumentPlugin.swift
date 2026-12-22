import Foundation
import SwiftUI

extension InstrumentDescriptor {
    var accent: Color { LabTheme.color(hex: accentHex) }
}

extension InstrumentCategory {
    var accent: Color { LabTheme.color(hex: accentHex) }
}

extension InstrumentSuite {
    var accent: Color { LabTheme.color(hex: accentHex) }
}

extension HardwareResource {
    var accent: Color {
        switch self {
        case .camera:             return LabTheme.teal
        case .torch:              return LabTheme.amber
        case .arSession:          return LabTheme.navy
        case .audioRecord:        return LabTheme.crimson
        case .audioPlayback:      return LabTheme.cobalt
        case .audioPlayAndRecord: return LabTheme.copper
        case .nfc:                return LabTheme.navy
        case .bluetooth:          return LabTheme.cobalt
        case .heavyCompute:       return LabTheme.slate
        }
    }
}

/// Unified protocol for ALL instruments (formerly split between 15 core cards and 25 plugins).
@MainActor
protocol InstrumentPlugin: AnyObject {
    var descriptor: InstrumentDescriptor { get }

    /// Current live activity state for dashboard indicator dots & "Live" filter.
    var isRunning: Bool { get }

    func pause()
    func resume()
    func makeBody(compact: Bool, context: SharedSensorContext) -> AnyView
}

extension InstrumentPlugin {
    var id: String { descriptor.id }
    var title: String { descriptor.title }
    var subtitle: String { descriptor.subtitle }
    var icon: String { descriptor.symbol }
    var accent: Color { descriptor.accent }
    var category: InstrumentCategory { descriptor.category }
    var infoOverview: String { descriptor.infoOverview }
    var hardwareSource: String { descriptor.hardwareSource }
    var usageTips: String { descriptor.usageTips }
    var isPassiveSafe: Bool { descriptor.isPassiveSafe }
    var shouldResumeAfterMasterPause: Bool { descriptor.isPassiveSafe }
    var isRunning: Bool { false }
}
