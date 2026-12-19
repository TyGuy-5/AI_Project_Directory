import Foundation
import Combine

/// Unified central registry for ALL instruments (formerly split between 15 core cards and 25 plugins)
/// plus tabbed `InstrumentSuite` groupings so the dashboard preserves tabbed cards while each tab
/// remains its own file, engine, descriptor, and lifecycle.
@MainActor
final class InstrumentRegistry: ObservableObject {
    let plugins: [any InstrumentPlugin]
    let suites: [InstrumentSuite]

    private var pausedPassivePluginIDs: Set<String> = []
    private let suiteByMemberID: [String: InstrumentSuite]

    init(
        plugins: [any InstrumentPlugin],
        suites: [InstrumentSuite] = InstrumentRegistry.defaultSuites
    ) {
        self.plugins = plugins
        self.suites = suites
        var map: [String: InstrumentSuite] = [:]
        for suite in suites {
            for tabID in suite.tabIDs {
                map[tabID] = suite
            }
        }
        self.suiteByMemberID = map
    }

    nonisolated static let defaultSuites: [InstrumentSuite] = [
        InstrumentSuite(
            id: "suite.atomicSky",
            title: "Atomic Time, Sun, Moon & Sky",
            subtitle: "SNTP clock, Solar/Lunar ephemeris & planetarium",
            symbol: "clock.badge.checkmark",
            accentHex: 0x1459C7,
            category: .navigationSky,
            tabIDs: ["instrument.atomicTime", "instrument.astronomySky"],
            tabLabels: [
                "instrument.atomicTime": "Clock & Ephemeris",
                "instrument.astronomySky": "Sky Map"
            ]
        ),
        InstrumentSuite(
            id: "suite.gnssTrack",
            title: "GNSS, Globe, GPX & PDR",
            subtitle: "L1+L5 GPS, 3D globe, GPX/KML tracks & Indoor PDR",
            symbol: "globe",
            accentHex: 0x1459C7,
            category: .navigationSky,
            tabIDs: ["instrument.gnssGlobe", "instrument.gpxTrack", "instrument.indoorPDR"],
            tabLabels: [
                "instrument.gnssGlobe": "Globe & Fix",
                "instrument.gpxTrack": "GPX & Waypts",
                "instrument.indoorPDR": "Indoor PDR"
            ]
        ),
        InstrumentSuite(
            id: "suite.motionLab",
            title: "Motion, Vib FFT, EMF & Vario",
            subtitle: "9-axis IMU, 100 Hz FFT, EMF anomaly & QNH vario",
            symbol: "gyroscope",
            accentHex: 0xB84517,
            category: .motionBody,
            tabIDs: ["instrument.imuScope", "instrument.vibFFT", "instrument.emfAnomaly", "instrument.variometer"],
            tabLabels: [
                "instrument.imuScope": "Overview",
                "instrument.vibFFT": "Vib FFT",
                "instrument.emfAnomaly": "EMF Scope",
                "instrument.variometer": "Vario / QNH"
            ]
        ),
        InstrumentSuite(
            id: "suite.cameraLab",
            title: "Manual Camera & ProRAW Lab",
            subtitle: "Photonic Engine, Long Exp, ProRAW DNG & Macro stack",
            symbol: "camera.aperture",
            accentHex: 0x38475E,
            category: .opticsImaging,
            tabIDs: ["instrument.manualCamera", "instrument.proRAW", "instrument.macroBracket"],
            tabLabels: [
                "instrument.manualCamera": "Photo / Long Exp",
                "instrument.proRAW": "ProRAW DNG",
                "instrument.macroBracket": "Macro Bracket"
            ]
        )
    ]

    var descriptors: [InstrumentDescriptor] {
        plugins.map(\.descriptor)
    }

    func plugin(for id: String) -> (any InstrumentPlugin)? {
        plugins.first(where: { $0.id == id })
    }

    func descriptor(for id: String) -> InstrumentDescriptor? {
        plugin(for: id)?.descriptor
    }

    func suite(containing memberID: String) -> InstrumentSuite? {
        suiteByMemberID[memberID]
    }

    /// Pauses every registered instrument. When `rememberPassive` is true, records only
    /// instruments whose descriptor declares `isPassiveSafe == true` and that were running.
    func pauseAll(rememberPassive: Bool = true, context: SharedSensorContext? = nil) {
        if rememberPassive {
            pausedPassivePluginIDs = Set(
                plugins
                    .filter { $0.isRunning && $0.descriptor.isPassiveSafe }
                    .map(\.id)
            )
        }
        for plugin in plugins {
            plugin.pause()
            context?.setPluginActive(plugin.id, isActive: false)
        }
    }

    func resumeAll(context: SharedSensorContext? = nil) {
        let toRestore = pausedPassivePluginIDs
        pausedPassivePluginIDs.removeAll()
        for plugin in plugins where toRestore.contains(plugin.id) {
            plugin.resume()
            context?.setPluginActive(plugin.id, isActive: plugin.isRunning)
        }
    }

    func pauseForBackground(context: SharedSensorContext? = nil) {
        for plugin in plugins {
            plugin.pause()
            context?.setPluginActive(plugin.id, isActive: false)
        }
    }
}
