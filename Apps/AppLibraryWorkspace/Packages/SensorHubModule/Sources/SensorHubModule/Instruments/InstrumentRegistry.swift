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
    private let pluginByID: [String: any InstrumentPlugin]
    private let suiteByMemberID: [String: InstrumentSuite]

    init(
        plugins: [any InstrumentPlugin],
        suites: [InstrumentSuite] = InstrumentRegistry.defaultSuites
    ) {
        self.plugins = plugins
        self.suites = suites
        var pMap: [String: any InstrumentPlugin] = [:]
        pMap.reserveCapacity(plugins.count)
        for p in plugins {
            pMap[p.id] = p
        }
        self.pluginByID = pMap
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
            title: "Time, Sky & Satellites",
            subtitle: "SNTP atomic clock, Sun/Moon, star map & orbital radar",
            symbol: "sparkles",
            accentHex: 0x1459C7,
            category: .navigationSky,
            tabIDs: ["instrument.atomicTime", "instrument.astronomySky", "instrument.satelliteRadar"],
            tabLabels: [
                "instrument.atomicTime": "Clock & Sun/Moon",
                "instrument.astronomySky": "Sky Map",
                "instrument.satelliteRadar": "Satellites"
            ]
        ),
        InstrumentSuite(
            id: "suite.gnssTrack",
            title: "GNSS, Tracks & PDR",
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
            title: "Motion, FFT & Haptics",
            subtitle: "Level, 9-axis IMU, Vib FFT, EMF, Vario, Taptic & AirPods",
            symbol: "gyroscope",
            accentHex: 0xB84517,
            category: .motionBody,
            tabIDs: [
                "instrument.spiritLevel",
                "instrument.imuScope",
                "instrument.vibFFT",
                "plugin.batchedVibFFT",
                "instrument.emfAnomaly",
                "instrument.variometer",
                "instrument.tapticLab",
                "instrument.airpodsIMU",
                "plugin.gamepadIMU"
            ],
            tabLabels: [
                "instrument.spiritLevel": "Level",
                "instrument.imuScope": "9-Axis IMU",
                "instrument.vibFFT": "Vib FFT",
                "plugin.batchedVibFFT": "800 Hz FFT",
                "instrument.emfAnomaly": "EMF",
                "instrument.variometer": "Vario / QNH",
                "instrument.tapticLab": "Taptic",
                "instrument.airpodsIMU": "AirPods",
                "plugin.gamepadIMU": "Gamepad"
            ]
        ),
        InstrumentSuite(
            id: "suite.kinematicsBody",
            title: "Kinematics & Biometrics",
            subtitle: "Vehicle G-G, Physics Lab, PPG HR/HRV & HealthKit",
            symbol: "heart.text.square",
            accentHex: 0xB84517,
            category: .motionBody,
            tabIDs: ["plugin.vehicleGG", "plugin.physicsLab", "plugin.ppgHeartRate", "plugin.healthKit"],
            tabLabels: [
                "plugin.vehicleGG": "Vehicle G-G",
                "plugin.physicsLab": "Physics",
                "plugin.ppgHeartRate": "PPG HR/HRV",
                "plugin.healthKit": "HealthKit"
            ]
        ),
        InstrumentSuite(
            id: "suite.cameraLab",
            title: "Visual & Camera Lab",
            subtitle: "Manual cam, ProRAW, Macro, Light Meter, Scopes & Vision",
            symbol: "camera.aperture",
            accentHex: 0x38475E,
            category: .opticsImaging,
            tabIDs: [
                "instrument.manualCamera",
                "instrument.proRAW",
                "instrument.macroBracket",
                "instrument.lightMeter",
                "plugin.opticalFlicker",
                "plugin.scopesColor",
                "plugin.visionOCR"
            ],
            tabLabels: [
                "instrument.manualCamera": "Camera",
                "instrument.proRAW": "ProRAW",
                "instrument.macroBracket": "Macro",
                "instrument.lightMeter": "Light Meter",
                "plugin.opticalFlicker": "Flicker PWM",
                "plugin.scopesColor": "Scopes & Color",
                "plugin.visionOCR": "Vision & Pose"
            ]
        ),
        InstrumentSuite(
            id: "suite.spatial3D",
            title: "3D Depth & Spatial",
            subtitle: "LiDAR depth, AR caliper, TrueDepth, RoomPlan & UWB",
            symbol: "cube.transparent",
            accentHex: 0x0A7D85,
            category: .spatial3D,
            tabIDs: [
                "instrument.lidarDepth",
                "plugin.lidarARMeasure",
                "instrument.trueDepth",
                "plugin.spatialCapture",
                "plugin.uwbRadar"
            ],
            tabLabels: [
                "instrument.lidarDepth": "LiDAR Depth",
                "plugin.lidarARMeasure": "AR Measure",
                "instrument.trueDepth": "TrueDepth",
                "plugin.spatialCapture": "Room / 3D",
                "plugin.uwbRadar": "UWB Radar"
            ]
        ),
        InstrumentSuite(
            id: "suite.acousticAnalysis",
            title: "Audio FFT, Mics & AI",
            subtitle: "Acoustic FFT, Mic Matrix, Sound/Speech AI & IP Radio",
            symbol: "waveform",
            accentHex: 0xB8253E,
            category: .audioAcoustics,
            tabIDs: [
                "instrument.acousticFFT",
                "plugin.spatialMicMatrix",
                "plugin.audioIntel",
                "instrument.internetRadio"
            ],
            tabLabels: [
                "instrument.acousticFFT": "FFT & Tuner",
                "plugin.spatialMicMatrix": "Mic Matrix",
                "plugin.audioIntel": "Audio AI",
                "instrument.internetRadio": "IP Radio"
            ]
        ),
        InstrumentSuite(
            id: "suite.activeAudio",
            title: "Active Audio & Sonar",
            subtitle: "Signal generator, Room RT60 & Ultrasonic sonar",
            symbol: "speaker.wave.3",
            accentHex: 0xB8253E,
            category: .audioAcoustics,
            tabIDs: ["plugin.signalGenerator", "plugin.roomRT60", "plugin.ultrasonicSonar", "plugin.dopplerRadar"],
            tabLabels: [
                "plugin.signalGenerator": "Signal Gen",
                "plugin.roomRT60": "Room RT60",
                "plugin.ultrasonicSonar": "Sonar",
                "plugin.dopplerRadar": "Doppler"
            ]
        ),
        InstrumentSuite(
            id: "suite.morseSignaling",
            title: "Morse, Strobe & Comms",
            subtitle: "Audio DTMF/Morse/FSK modem & Torch/Strobe/Morse light",
            symbol: "flashlight.on.fill",
            accentHex: 0x1459C7,
            category: .opticsImaging,
            tabIDs: ["plugin.dtmfModem", "instrument.torchStrobe"],
            tabLabels: [
                "plugin.dtmfModem": "Morse Audio / Modem",
                "instrument.torchStrobe": "Morse Light / Strobe"
            ]
        ),
        InstrumentSuite(
            id: "suite.wirelessLab",
            title: "Wireless & Radio",
            subtitle: "Cellular/IPv4, Bluetooth/iBeacon, Wi-Fi RSSI Radar & NFC/RFID",
            symbol: "antenna.radiowaves.left.and.right",
            accentHex: 0x1F3B85,
            category: .wirelessNetwork,
            tabIDs: ["instrument.cellularIP", "plugin.bluetoothLab", "plugin.wifiRSSIRadar", "instrument.nfcRfid"],
            tabLabels: [
                "instrument.cellularIP": "Cellular / IP",
                "plugin.bluetoothLab": "BLE & iBeacon",
                "plugin.wifiRSSIRadar": "Wi-Fi Radar",
                "instrument.nfcRfid": "NFC / RFID"
            ]
        ),
        InstrumentSuite(
            id: "suite.networkMesh",
            title: "Network & Mesh",
            subtitle: "Net diagnostics, mDNS LAN & Multi-Device array",
            symbol: "network",
            accentHex: 0x1F3B85,
            category: .wirelessNetwork,
            tabIDs: ["plugin.netDiagnostics", "plugin.mdnsInspector", "plugin.multipeerArray"],
            tabLabels: [
                "plugin.netDiagnostics": "Diagnostics",
                "plugin.mdnsInspector": "mDNS LAN",
                "plugin.multipeerArray": "Multi-Device"
            ]
        ),
        InstrumentSuite(
            id: "suite.siliconSystem",
            title: "Silicon, Power & I/O",
            subtitle: "Power/thermal, CPU/ProMotion, proximity, USB-C, touch & shortcuts",
            symbol: "cpu",
            accentHex: 0x38475E,
            category: .siliconSystem,
            tabIDs: [
                "instrument.powerThermal",
                "instrument.computeProMotion",
                "plugin.displayEDR",
                "instrument.proximity",
                "plugin.usbExternalIO",
                "plugin.touchAuth",
                "plugin.sysIntegrations"
            ],
            tabLabels: [
                "instrument.powerThermal": "Power & Temp",
                "instrument.computeProMotion": "CPU & Hz",
                "plugin.displayEDR": "XDR EDR",
                "instrument.proximity": "Proximity",
                "plugin.usbExternalIO": "USB-C & Disp",
                "plugin.touchAuth": "Touch & ID",
                "plugin.sysIntegrations": "Shortcuts"
            ]
        ),
        InstrumentSuite(
            id: "suite.dataTools",
            title: "Logs & Anomaly Monitor",
            subtitle: "Universal file viewer & anomaly event trigger logger",
            symbol: "folder",
            accentHex: 0x0F8547,
            category: .dataTools,
            tabIDs: ["instrument.localDataViewer", "plugin.anomalyLogger"],
            tabLabels: [
                "instrument.localDataViewer": "File Viewer",
                "plugin.anomalyLogger": "Anomaly Log"
            ]
        )
    ]

    var descriptors: [InstrumentDescriptor] {
        plugins.map(\.descriptor)
    }

    func plugin(for id: String) -> (any InstrumentPlugin)? {
        pluginByID[id]
    }

    func descriptor(for id: String) -> InstrumentDescriptor? {
        pluginByID[id]?.descriptor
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

    func pauseForBackground(rememberPassive: Bool = true, context: SharedSensorContext? = nil) {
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
}
