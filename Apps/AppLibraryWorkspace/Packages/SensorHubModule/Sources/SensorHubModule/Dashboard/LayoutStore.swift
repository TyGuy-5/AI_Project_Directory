import Foundation
import Combine
import SwiftUI

struct InstrumentLayoutConfig: Identifiable, Codable, Equatable, Sendable {
    let id: String
    var isEnabled: Bool
    var isCompact: Bool
}

typealias SensorWidgetConfig = InstrumentLayoutConfig

/// Persistent dashboard layout store (v6) with automatic migration from v3/v4/v5.
/// Legacy merged card IDs fan out through `legacyAliases` so splitting suites preserves order & visibility.
@MainActor
final class DashboardLayoutStore: ObservableObject {
    @Published var widgets: [InstrumentLayoutConfig] = [] {
        didSet {
            if !suppressSave { save() }
        }
    }
    @Published var lastLoadWarning: String? = nil

    static let currentStorageKey = "iPhoneSensorHub.WidgetLayout.v6"
    static let legacyStorageKeys = [
        "iPhoneSensorHub.WidgetLayout.v5",
        "iPhoneSensorHub.WidgetLayout.v4",
        "iPhoneSensorHub.WidgetLayout.v3"
    ]

    /// Alias map: old v3/v4/v5 instrument ID -> new v6 instrument ID(s).
    static let legacyAliases: [String: [String]] = [
        "powerPMU":     ["instrument.powerThermal"],
        "temperature":  ["instrument.powerThermal"],
        "skyMap":       ["instrument.astronomySky"],
        "atomicTime":   ["instrument.atomicTime", "instrument.astronomySky"],
        "powerThermal": ["instrument.powerThermal"],
        "opticalDepth": ["instrument.lidarDepth", "instrument.lightMeter", "instrument.trueDepth"],
        "manualCamera": ["instrument.manualCamera", "instrument.proRAW", "instrument.macroBracket"],
        "gnssLocation": ["instrument.gnssGlobe", "instrument.gpxTrack", "instrument.indoorPDR"],
        "satellite":    ["instrument.satelliteRadar"],
        "level":        ["instrument.spiritLevel"],
        "motionIMU":    ["instrument.imuScope", "instrument.vibFFT", "instrument.emfAnomaly", "instrument.variometer"],
        "headphoneIMU": ["instrument.airpodsIMU"],
        "acousticFFT":  ["instrument.acousticFFT"],
        "tapticLab":    ["instrument.tapticLab"],
        "computeNet":   ["instrument.computeProMotion"],
        "radiosBLE":    ["instrument.cellularIP", "instrument.internetRadio", "instrument.proximity"],
        "nfcRfid":      ["instrument.nfcRfid"],
        "flashlight":   ["instrument.torchStrobe"]
    ]

    private let defaults: UserDefaults
    private var suppressSave = false
    private var knownDescriptors: [InstrumentDescriptor] = []

    init(userDefaults: UserDefaults = .standard) {
        self.defaults = userDefaults
        load()
    }

    var visibleWidgets: [InstrumentLayoutConfig] {
        widgets.filter(\.isEnabled)
    }

    func syncDescriptors(_ descriptors: [InstrumentDescriptor]) {
        knownDescriptors = descriptors
        let validIDs = Set(descriptors.map(\.id))

        var updated = Self.migrateEntries(widgets, validIDs: validIDs)
        var present = Set(updated.map(\.id))

        for desc in descriptors where !present.contains(desc.id) {
            updated.append(InstrumentLayoutConfig(id: desc.id, isEnabled: true, isCompact: true))
            present.insert(desc.id)
        }

        if updated != widgets {
            widgets = updated
        }
    }

    func toggleEnabled(_ id: String) {
        guard let idx = widgets.firstIndex(where: { $0.id == id }) else { return }
        widgets[idx].isEnabled.toggle()
    }

    func setEnabled(_ id: String, isEnabled: Bool) {
        guard let idx = widgets.firstIndex(where: { $0.id == id }) else { return }
        if widgets[idx].isEnabled != isEnabled {
            widgets[idx].isEnabled = isEnabled
        }
    }

    func toggleCompact(_ id: String) {
        guard let idx = widgets.firstIndex(where: { $0.id == id }) else { return }
        widgets[idx].isCompact.toggle()
    }

    func setCompact(_ id: String, isCompact: Bool) {
        guard let idx = widgets.firstIndex(where: { $0.id == id }) else { return }
        if widgets[idx].isCompact != isCompact {
            widgets[idx].isCompact = isCompact
        }
    }

    func isCompact(_ id: String) -> Bool {
        widgets.first(where: { $0.id == id })?.isCompact ?? false
    }

    func moveWidgets(fromOffsets source: IndexSet, toOffset destination: Int) {
        widgets.move(fromOffsets: source, toOffset: destination)
    }

    func moveWidget(_ id: String, direction: Int) {
        guard let idx = widgets.firstIndex(where: { $0.id == id }) else { return }
        let target = idx + direction
        guard target >= 0 && target < widgets.count else { return }
        widgets.swapAt(idx, target)
    }

    /// Moves a group of instrument IDs (e.g. an entire InstrumentSuite) across an adjacent visible block
    /// so suite reordering always produces visible movement past singles or other multi-tab suites.
    func moveBlock(_ memberIDs: [String], before anchorIDs: [String]) {
        let movingSet = Set(memberIDs)
        let anchorSet = Set(anchorIDs)
        guard !movingSet.isEmpty, !anchorSet.isEmpty, movingSet.isDisjoint(with: anchorSet) else { return }
        let movingItems = widgets.filter { movingSet.contains($0.id) }
        guard !movingItems.isEmpty else { return }
        var remaining = widgets.filter { !movingSet.contains($0.id) }
        guard let insertAt = remaining.firstIndex(where: { anchorSet.contains($0.id) }) else { return }
        remaining.insert(contentsOf: movingItems, at: insertAt)
        if remaining != widgets { widgets = remaining }
    }

    func moveBlock(_ memberIDs: [String], after anchorIDs: [String]) {
        let movingSet = Set(memberIDs)
        let anchorSet = Set(anchorIDs)
        guard !movingSet.isEmpty, !anchorSet.isEmpty, movingSet.isDisjoint(with: anchorSet) else { return }
        let movingItems = widgets.filter { movingSet.contains($0.id) }
        guard !movingItems.isEmpty else { return }
        var remaining = widgets.filter { !movingSet.contains($0.id) }
        guard let lastIdx = remaining.lastIndex(where: { anchorSet.contains($0.id) }) else { return }
        remaining.insert(contentsOf: movingItems, at: lastIdx + 1)
        if remaining != widgets { widgets = remaining }
    }

    func applyPreset(_ preset: DashboardPreset, descriptors: [InstrumentDescriptor]? = nil) {
        let active = descriptors ?? knownDescriptors
        let descByID = Dictionary(uniqueKeysWithValues: active.map { ($0.id, $0) })
        var seen = Set<String>()
        var updated: [InstrumentLayoutConfig] = []

        // Preserve the user's existing custom order for known instruments.
        for cfg in widgets {
            guard let desc = descByID[cfg.id], !seen.contains(cfg.id) else { continue }
            seen.insert(cfg.id)
            updated.append(InstrumentLayoutConfig(
                id: cfg.id,
                isEnabled: preset.matches(desc),
                isCompact: preset.shouldCompact(desc)
            ))
        }
        // Append any newly added instruments in descriptor order.
        for desc in active where !seen.contains(desc.id) {
            seen.insert(desc.id)
            updated.append(InstrumentLayoutConfig(
                id: desc.id,
                isEnabled: preset.matches(desc),
                isCompact: preset.shouldCompact(desc)
            ))
        }
        widgets = updated
    }

    func resetToDefault(descriptors: [InstrumentDescriptor]? = nil) {
        applyPreset(.allSensors, descriptors: descriptors)
    }

    /// Pure migration helper so unit tests can verify v3/v4/v5 -> v6 mapping deterministically.
    static func migrateEntries(
        _ entries: [InstrumentLayoutConfig],
        validIDs: Set<String>? = nil
    ) -> [InstrumentLayoutConfig] {
        var result: [InstrumentLayoutConfig] = []
        var seen = Set<String>()

        for cfg in entries {
            let targets = legacyAliases[cfg.id] ?? [cfg.id]
            for targetID in targets {
                guard !seen.contains(targetID) else { continue }
                if let validIDs, !validIDs.contains(targetID) { continue }
                if validIDs == nil && !targetID.hasPrefix("instrument.") && !targetID.hasPrefix("plugin.") {
                    continue
                }
                seen.insert(targetID)
                result.append(InstrumentLayoutConfig(id: targetID, isEnabled: cfg.isEnabled, isCompact: cfg.isCompact))
            }
        }
        return result
    }

    private func load() {
        let rawData: Data? = {
            if let d = defaults.data(forKey: Self.currentStorageKey) { return d }
            for key in Self.legacyStorageKeys {
                if let d = defaults.data(forKey: key) { return d }
            }
            return nil
        }()

        suppressSave = true
        defer { suppressSave = false }

        if let data = rawData {
            do {
                let decoded = try JSONDecoder().decode([InstrumentLayoutConfig].self, from: data)
                if !decoded.isEmpty {
                    let hadLegacy = defaults.data(forKey: Self.currentStorageKey) == nil
                    widgets = Self.migrateEntries(decoded, validIDs: nil)
                    if hadLegacy {
                        save()
                    }
                } else {
                    widgets = []
                }
            } catch {
                widgets = []
                lastLoadWarning = "Saved layout could not be read and was reset to defaults."
            }
        } else {
            widgets = []
        }
    }

    private func save() {
        if let encoded = try? JSONEncoder().encode(widgets) {
            defaults.set(encoded, forKey: Self.currentStorageKey)
        }
    }
}
