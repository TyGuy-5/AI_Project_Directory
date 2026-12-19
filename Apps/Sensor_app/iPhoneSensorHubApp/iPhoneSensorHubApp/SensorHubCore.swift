import SwiftUI
import Foundation
import Combine
import CoreLocation
import CoreMotion
@preconcurrency import AVFoundation
import ARKit
import CoreImage
import CoreBluetooth
import CoreHaptics
import CoreTelephony
@preconcurrency import CoreNFC
import Photos
import ImageIO
import Accelerate
import Network
import Darwin
import UIKit
import simd
import UniformTypeIdentifiers

// MARK: - Scientific Light Theme Design Tokens (No Gradients, No Emojis)

enum LabTheme {
    static let canvas = Color(red: 0.949, green: 0.957, blue: 0.973)
    static let cardSurface = Color.white
    static let wellSurface = Color(red: 0.941, green: 0.949, blue: 0.965)
    static let hairline = Color(red: 0.855, green: 0.878, blue: 0.914)
    static let primaryText = Color(red: 0.075, green: 0.106, blue: 0.165)
    static let secondaryText = Color(red: 0.376, green: 0.431, blue: 0.514)

    // Scientific Instrumentation Accents
    static let cobalt = Color(red: 0.08, green: 0.35, blue: 0.78)
    static let teal = Color(red: 0.04, green: 0.49, blue: 0.52)
    static let emerald = Color(red: 0.06, green: 0.52, blue: 0.28)
    static let amber = Color(red: 0.74, green: 0.38, blue: 0.04)
    static let crimson = Color(red: 0.75, green: 0.13, blue: 0.15)
    static let slate = Color(red: 0.22, green: 0.28, blue: 0.37)
    static let navy = Color(red: 0.12, green: 0.23, blue: 0.52)
    static let copper = Color(red: 0.72, green: 0.27, blue: 0.09)

    static let minTap: CGFloat = 44.0
}

// MARK: - Widget Customization & Persistence Store

enum SensorWidgetID: String, CaseIterable, Identifiable, Codable {
    case atomicTime
    case powerThermal
    case opticalDepth
    case manualCamera
    case gnssLocation
    case satellite
    case level
    case motionIMU
    case headphoneIMU
    case acousticFFT
    case tapticLab
    case computeNet
    case radiosBLE
    case nfcRfid
    case flashlight

    var id: String { rawValue }

    var category: InstrumentCategory {
        switch self {
        case .atomicTime, .gnssLocation, .level, .motionIMU, .headphoneIMU:
            return .motionPhysics
        case .powerThermal, .tapticLab, .computeNet:
            return .siliconSystem
        case .opticalDepth, .manualCamera, .flashlight:
            return .opticsVision
        case .acousticFFT:
            return .acousticsDSP
        case .satellite, .radiosBLE, .nfcRfid:
            return .rfConnectivity
        }
    }

    var title: String {
        switch self {
        case .atomicTime:   return "Atomic Time, Sun, Moon & Sky"
        case .powerThermal: return "Power, PMU & Thermal"
        case .opticalDepth: return "LiDAR Depth, Lux & Light Meter"
        case .manualCamera: return "Manual Camera & ProRAW Lab"
        case .gnssLocation: return "GNSS, Globe, GPX & PDR"
        case .satellite:    return "Satellite Link & Orbital Radar"
        case .level:        return "Dual-Axis Spirit Level"
        case .motionIMU:    return "Motion, Vib FFT, EMF & Vario"
        case .headphoneIMU: return "AirPods Spatial IMU"
        case .acousticFFT:  return "Acoustic FFT, Waterfall & Tuner"
        case .tapticLab:    return "Taptic Resonance Lab"
        case .computeNet:   return "CPU, GPU Bench & ProMotion"
        case .radiosBLE:    return "Cellular, Local Radio & Proximity"
        case .nfcRfid:      return "NFC & 13.56 MHz RFID Lab"
        case .flashlight:   return "Torch, Strobe RPM & Morse Lab"
        }
    }

    var subtitle: String {
        switch self {
        case .atomicTime:   return "SNTP clock, Solar/Lunar ephemeris, Sky Map"
        case .powerThermal: return "Battery wattage, PMU, thermal & local air temp"
        case .opticalDepth: return "LiDAR heatmap, 3D point cloud, 4-lens, Light Meter"
        case .manualCamera: return "Photonic Engine, Long Exp, ProRAW DNG, Macro stack"
        case .gnssLocation: return "L1+L5 GPS, 3D globe, GPX/KML tracks, Indoor PDR"
        case .satellite:    return "Off-grid readiness, orbital sky-azimuth radar"
        case .level:        return "2-axis bullseye bubble, incline, zero calibration"
        case .motionIMU:    return "9-axis IMU, 100 Hz FFT, EMF anomaly, QNH vario"
        case .headphoneIMU: return "Head pitch, roll, yaw via AirPods IMU"
        case .acousticFFT:  return "48-band FFT, waterfall, lock-in amp, tuner"
        case .tapticLab:    return "Continuous drive, resonance sweeps, BPM"
        case .computeNet:   return "Per-core CPU, Metal/vDSP bench, OLED Hz, RAM"
        case .radiosBLE:    return "Cellular tech, local IP, GPS broadcast radio, IR"
        case .nfcRfid:      return "13.56 MHz RFID/NFC read/write & APDU builder"
        case .flashlight:   return "Dimmer, 1–60 Hz RPM strobe, Morse TX, Lightbox"
        }
    }

    var icon: String {
        switch self {
        case .atomicTime:   return "clock.badge.checkmark"
        case .powerThermal: return "bolt.batteryblock"
        case .opticalDepth: return "camera.metering.matrix"
        case .manualCamera: return "camera.aperture"
        case .gnssLocation: return "globe"
        case .satellite:    return "antenna.radiowaves.left.and.right.circle"
        case .level:        return "level"
        case .motionIMU:    return "gyroscope"
        case .headphoneIMU: return "airpodspro"
        case .acousticFFT:  return "waveform.path.ecg"
        case .tapticLab:    return "iphone.radiowaves.left.and.right"
        case .computeNet:   return "cpu"
        case .radiosBLE:    return "dot.radiowaves.left.and.right"
        case .nfcRfid:      return "wave.3.right.circle"
        case .flashlight:   return "flashlight.on.fill"
        }
    }

    var accent: Color {
        switch self {
        case .atomicTime:   return LabTheme.cobalt
        case .powerThermal: return LabTheme.emerald
        case .opticalDepth: return LabTheme.teal
        case .manualCamera: return LabTheme.slate
        case .gnssLocation: return LabTheme.cobalt
        case .satellite:    return LabTheme.navy
        case .level:        return LabTheme.emerald
        case .motionIMU:    return LabTheme.copper
        case .headphoneIMU: return LabTheme.slate
        case .acousticFFT:  return LabTheme.crimson
        case .tapticLab:    return LabTheme.amber
        case .computeNet:   return LabTheme.teal
        case .radiosBLE:    return LabTheme.cobalt
        case .nfcRfid:      return LabTheme.navy
        case .flashlight:   return LabTheme.amber
        }
    }

    var infoOverview: String {
        switch self {
        case .atomicTime:
            return "Synchronizes with Stratum-1/2 NTP atomic time servers over UDP anchored to the monotonic clock for 20 Hz readouts, paired with Solar/Lunar ephemeris and the fullscreen Celestial Sky Planetarium."
        case .powerThermal:
            return "Unified battery, PMU wattage probe / 5%-step estimator, silicon thermal state envelope, internal battery probe (when accessible), and on-demand GPS-matched meteorological air temperature, dew point, and humidity."
        case .opticalDepth:
            return "Centered and full-screen ARKit LiDAR depth imaging, 3D LiDAR point-cloud object scanning with ASC/XYZ/PTS/PLY export, 4-lens Lux/Kelvin/Mired photometry, an ISO/Shutter/f-stop Light Meter, Dual MultiCam, and Front TrueDepth tracking."
        case .manualCamera:
            return "Unified capture bench combining Photonic Engine & multi-frame long exposure, Apple ProRAW / Bayer DNG capture with full EXIF/DNG/MakerApple inspection, and automated macro focus-bracket sequencing."
        case .gnssLocation:
            return "Dual-frequency GNSS receiver (L1+L5) with 3D orthographic wireframe globe, compass & solar azimuth alignment, GPX/KML track & waypoint navigation, and Indoor PDR dead-reckoning using the shared pedometer."
        case .satellite:
            return "Monitors off-grid cellular loss and hardware satellite eligibility (iPhone 14+), paired with a polar sky-azimuth aiming radar displaying modeled Globalstar LEO and GPS/Galileo MEO orbital geometry."
        case .level:
            return "High-precision 2-axis surface bubble level and single-axis inclinometer driven by the shared 20 Hz fused IMU with zero-point calibration and haptic lock feedback."
        case .motionIMU:
            return "Unified inertial & environmental hub backed by a single shared CMMotionManager/CMAltimeter: 9-axis overview & 10 Hz logger, 100 Hz 3-axis vibration FFT, calibrated EMF anomaly vector scope, and QNH barometric variometer with optional audio tone."
        case .headphoneIMU:
            return "Connects to the independent 9-axis spatial IMU inside paired AirPods Pro, AirPods Max, or AirPods (3rd gen+) to measure head orientation and relative yaw."
        case .acousticFFT:
            return "Single-engine AVAudioEngine acoustic suite: 4096-pt 48-band Hann vDSP FFT with harmonics, configurable 10–30 s scrolling waterfall spectrogram, quadrature Lock-In Amplifier, chromatic tuner, and 10 Hz CSV/JSON logger."
        case .tapticLab:
            return "Drives the linear resonant Taptic Engine via CoreHaptics with transient pulses, continuous modulation, resonance frequency sweeps with closed-loop accelerometer peak detection, pattern presets, and BPM metronome."
        case .computeNet:
            return "Darwin kernel telemetry for per-core CPU load, live BSD network throughput, adaptive ProMotion OLED refresh rate, RAM/storage/uptime, plus an on-demand Metal GPU, Accelerate vDSP matrix, and CoreML device inspector."
        case .radiosBLE:
            return "Cellular radio tech, active interface, local IPv4, GPS-matched broadcast IP radio player (Radio Browser), and opt-in IR proximity sensor test. Dedicated BLE GATT/iBeacon and mDNS tools live in their own focused cards."
        case .nfcRfid:
            return "13.56 MHz HF NFC/RFID reader and writer using CoreNFC (ISO 14443, ISO 15693, MIFARE, FeliCa, NDEF) plus custom APDU / HCE payload formatter."
        case .flashlight:
            return "Unified Rear True Tone LED torch controller combining stepless dimmer (5–100%), calibrated 1–60 Hz optical strobe tachometer with RPM/duty-cycle & x2/div2 harmonics, Morse optical TX with SOS, and color-temperature screen lightbox."
        }
    }

    var hardwareSource: String {
        switch self {
        case .atomicTime:   return "Network.framework UDP SNTP | CACurrentMediaTime | Meeus | Sky Map"
        case .powerThermal: return "IOKit AppleSmartBattery | UIDevice | ThermalState | Open-Meteo"
        case .opticalDepth: return "ARKit LiDAR SceneDepth | PointCloud Exporter | AVFoundation Lux"
        case .manualCamera: return "AVCapturePhotoOutput | ProRAW DNG | Focus Bracket | ImageIO EXIF"
        case .gnssLocation: return "Dual-Frequency GNSS | Magnetometer | GPX/KML | Shared Pedometer"
        case .satellite:    return "NWPathMonitor | CoreTelephony | Modeled Orbital Polar Radar"
        case .level:        return "Shared CoreMotion Gravity Vector | Taptic Level Lock"
        case .motionIMU:    return "Shared CMMotionManager (20/100 Hz) | vDSP FFT | CMAltimeter QNH"
        case .headphoneIMU: return "CMHeadphoneMotionManager | Paired AirPods 9-Axis IMU"
        case .acousticFFT:  return "Single AVAudioEngine | vDSP 4096-pt FFT | Waterfall | Lock-In"
        case .tapticLab:    return "CoreHaptics Dynamic Engine | Closed-Loop Accelerometer"
        case .computeNet:   return "Darwin host_processor_info | Metal GPU | Accelerate vDSP | CoreML"
        case .radiosBLE:    return "NWPathMonitor | CoreTelephony | Radio Browser IP | IR Proximity"
        case .nfcRfid:      return "CoreNFC NFCTagReaderSession | NFCNDEFReaderSession | 13.56 MHz"
        case .flashlight:   return "AVCaptureDevice Torch | 1–60 Hz RPM Strobe | Morse | Lightbox"
        }
    }

    var usageTips: String {
        switch self {
        case .atomicTime:   return "Tap Sync after changing networks to re-measure NTP drift. Launch the Celestial Sky Map directly from this card once GPS locks."
        case .powerThermal: return "Switch between Power/PMU and Thermal/Air tabs. On iOS 18+, direct IOKit PMU access is sandboxed; leave the app open across a 5% battery tick to lock in estimated wattage."
        case .opticalDepth: return "Tap Fullscreen for an unobstructed LiDAR viewfinder, or Start 3D Scan to export ASC, XYZ, PTS, or PLY point clouds. Starting any camera tool cleanly pauses competing camera/torch instruments."
        case .manualCamera: return "Switch cleanly between Photo/Long Exp, ProRAW DNG, and Macro Focus Bracket tabs. iPhone lenses have fixed physical apertures."
        case .gnssLocation: return "Use Globe & Fix for live coordinates, GPX Track to record/export routes & navigate back to waypoints, or Indoor PDR for dead-reckoning."
        case .satellite:    return "Orbital positions use representative Globalstar LEO / GNSS MEO seeds (not live TLE feeds). Apple restricts direct RF satellite transmission to iOS system services."
        case .level:        return "Lay the iPhone flat on a reference surface and tap Zero Cal to calibrate relative slope measurements."
        case .motionIMU:    return "Opening the Vib FFT tab automatically requests 100 Hz sampling from the single shared IMU; switching away restores 20 Hz to save power."
        case .headphoneIMU: return "Ensure compatible AirPods or Beats are worn and connected before tapping Start."
        case .acousticFFT:  return "All four modes (FFT, Waterfall, Lock-In, Tuner) share a single 4096-pt audio engine. Adjusting the Waterfall window changes scrolling duration (10–30 s)."
        case .tapticLab:    return "Place the phone flat on a desk and run a Resonance Sweep to measure structural peak vibration."
        case .computeNet:   return "Use the Benchmark tab to run GPU + matrix benchmarks; for internet speed tests, use the Network Diagnostics card."
        case .radiosBLE:    return "Use the dedicated Bluetooth Lab and mDNS Inspector cards for GATT exploration, iBeacon TX, and LAN TXT inspection."
        case .nfcRfid:      return "iPhone hardware operates exclusively at 13.56 MHz HF NFC/RFID. Arbitrary card emulation (HCE) requires Apple's restricted entitlement."
        case .flashlight:   return "Toggle Strobe and use x2 / div2 to lock onto rotating fan/motor harmonics. Avoid prolonged 100% strobe to prevent LED thermal throttling."
        }
    }
}

struct SensorWidgetConfig: Identifiable, Codable, Equatable {
    let id: String
    var isEnabled: Bool
    var isCompact: Bool
}

enum DashboardPreset: String, CaseIterable, Identifiable {
    case allSensors = "All Instruments"
    case fieldNav = "Field & Navigation"
    case opticalPhoto = "Optics, LiDAR & Camera"
    case rfHardware = "RF, Network & Hardware"
    case lowPower = "Low Power Essentials"

    var id: String { rawValue }
}

@MainActor
final class DashboardLayoutStore: ObservableObject {
    @Published var widgets: [SensorWidgetConfig] = [] {
        didSet { save() }
    }

    private let storageKey = "iPhoneSensorHub.WidgetLayout.v5"
    private let legacyStorageKeys = ["iPhoneSensorHub.WidgetLayout.v4", "iPhoneSensorHub.WidgetLayout.v3"]
    private var knownPlugins: [any InstrumentPlugin] = []

    init() {
        load()
    }

    var visibleWidgets: [SensorWidgetConfig] {
        widgets.filter { $0.isEnabled }
    }

    func syncPlugins(_ plugins: [any InstrumentPlugin]) {
        knownPlugins = plugins
        let builtInIDs = Set(SensorWidgetID.allCases.map(\.rawValue))
        let pluginIDs = Set(plugins.map(\.id))
        let validIDs = builtInIDs.union(pluginIDs)

        var updated = widgets.filter { validIDs.contains($0.id) }
        var present = Set(updated.map(\.id))

        for builtIn in SensorWidgetID.allCases where !present.contains(builtIn.rawValue) {
            updated.append(SensorWidgetConfig(id: builtIn.rawValue, isEnabled: true, isCompact: false))
            present.insert(builtIn.rawValue)
        }
        for plugin in plugins where !present.contains(plugin.id) {
            updated.append(SensorWidgetConfig(id: plugin.id, isEnabled: true, isCompact: false))
            present.insert(plugin.id)
        }

        if updated != widgets {
            widgets = updated
        }
    }

    func toggleEnabled(_ id: String) {
        guard let idx = widgets.firstIndex(where: { $0.id == id }) else { return }
        widgets[idx].isEnabled.toggle()
    }

    func toggleEnabled(_ id: SensorWidgetID) {
        toggleEnabled(id.rawValue)
    }

    func toggleCompact(_ id: String) {
        guard let idx = widgets.firstIndex(where: { $0.id == id }) else { return }
        widgets[idx].isCompact.toggle()
    }

    func toggleCompact(_ id: SensorWidgetID) {
        toggleCompact(id.rawValue)
    }

    func isCompact(_ id: String) -> Bool {
        widgets.first(where: { $0.id == id })?.isCompact ?? false
    }

    func isCompact(_ id: SensorWidgetID) -> Bool {
        isCompact(id.rawValue)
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

    func moveWidget(_ id: SensorWidgetID, direction: Int) {
        moveWidget(id.rawValue, direction: direction)
    }

    func applyPreset(_ preset: DashboardPreset, plugins: [any InstrumentPlugin]? = nil) {
        let activePlugins = plugins ?? knownPlugins
        let enabledSet: Set<SensorWidgetID>
        let compactSet: Set<SensorWidgetID>
        let enabledPluginCategories: Set<InstrumentCategory>

        switch preset {
        case .allSensors:
            enabledSet = Set(SensorWidgetID.allCases)
            compactSet = []
            enabledPluginCategories = Set(InstrumentCategory.allCases)
        case .fieldNav:
            enabledSet = [.atomicTime, .gnssLocation, .satellite, .level, .powerThermal, .flashlight, .motionIMU]
            compactSet = []
            enabledPluginCategories = [.motionPhysics]
        case .opticalPhoto:
            enabledSet = [.opticalDepth, .manualCamera, .level, .flashlight, .gnssLocation]
            compactSet = []
            enabledPluginCategories = [.opticsVision]
        case .rfHardware:
            enabledSet = [.computeNet, .radiosBLE, .nfcRfid, .powerThermal, .acousticFFT, .tapticLab]
            compactSet = []
            enabledPluginCategories = [.rfConnectivity, .acousticsDSP, .siliconSystem]
        case .lowPower:
            enabledSet = [.atomicTime, .powerThermal, .level]
            compactSet = [.atomicTime]
            enabledPluginCategories = []
        }

        var next = SensorWidgetID.allCases.map { id in
            SensorWidgetConfig(id: id.rawValue, isEnabled: enabledSet.contains(id), isCompact: compactSet.contains(id))
        }
        for plugin in activePlugins {
            next.append(
                SensorWidgetConfig(
                    id: plugin.id,
                    isEnabled: enabledPluginCategories.contains(plugin.category),
                    isCompact: false
                )
            )
        }
        widgets = next
    }

    func resetToDefault(plugins: [any InstrumentPlugin]? = nil) {
        applyPreset(.allSensors, plugins: plugins)
    }

    private func load() {
        let rawData: Data? = {
            if let d = UserDefaults.standard.data(forKey: storageKey) { return d }
            for key in legacyStorageKeys {
                if let d = UserDefaults.standard.data(forKey: key) { return d }
            }
            return nil
        }()

        if let data = rawData,
           let decoded = try? JSONDecoder().decode([SensorWidgetConfig].self, from: data),
           !decoded.isEmpty {
            let builtInIDs = Set(SensorWidgetID.allCases.map(\.rawValue))
            let remapped: [String: String] = [
                "powerPMU": "powerThermal",
                "temperature": "powerThermal",
                "skyMap": "atomicTime"
            ]
            var merged: [SensorWidgetConfig] = []
            var seen = Set<String>()
            for cfg in decoded {
                let targetID = remapped[cfg.id] ?? cfg.id
                guard !seen.contains(targetID) else { continue }
                // Keep known built-ins and plugin.* IDs (syncPlugins prunes retired plugins)
                guard builtInIDs.contains(targetID) || targetID.hasPrefix("plugin.") else { continue }
                seen.insert(targetID)
                merged.append(SensorWidgetConfig(id: targetID, isEnabled: cfg.isEnabled, isCompact: cfg.isCompact))
            }
            for id in SensorWidgetID.allCases where !seen.contains(id.rawValue) {
                merged.append(SensorWidgetConfig(id: id.rawValue, isEnabled: true, isCompact: false))
                seen.insert(id.rawValue)
            }
            widgets = merged
        } else {
            widgets = SensorWidgetID.allCases.map { SensorWidgetConfig(id: $0.rawValue, isEnabled: true, isCompact: false) }
        }
    }

    private func save() {
        if let encoded = try? JSONEncoder().encode(widgets) {
            UserDefaults.standard.set(encoded, forKey: storageKey)
        }
    }
}

// MARK: - 1. Atomic Time Manager (UDP SNTP + Monotonic Clock Anchor)

@MainActor
final class AtomicTimeManager: ObservableObject {
    @Published var atomicDate: Date = Date()
    @Published var offsetMs: Double = 0.0
    @Published var roundTripMs: Double = 0.0
    @Published var stratum: Int = 0
    @Published var syncStatus: String = "Syncing with time.apple.com..."
    @Published var isSynced: Bool = false
    @Published var lastSyncedAt: Date? = nil
    @Published var isActive: Bool = true

    private var anchorMonotonic: TimeInterval = CACurrentMediaTime()
    private var anchorAtomicEpoch: TimeInterval = Date().timeIntervalSince1970
    private var displayTimer: Timer?
    private var activeConnection: NWConnection?
    private var syncGeneration: Int = 0
    private var timeoutWorkItem: DispatchWorkItem?
    private let ntpQueue = DispatchQueue(label: "com.sensorhub.sntp", qos: .userInitiated)

    init() {
        start()
    }

    deinit {
        displayTimer?.invalidate()
        timeoutWorkItem?.cancel()
        activeConnection?.cancel()
    }

    func start() {
        guard !isActive || displayTimer == nil else { return }
        isActive = true
        syncNow()
        displayTimer?.invalidate()
        displayTimer = Timer.scheduledTimer(withTimeInterval: 0.05, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, self.isActive else { return }
                let elapsed = CACurrentMediaTime() - self.anchorMonotonic
                self.atomicDate = Date(timeIntervalSince1970: self.anchorAtomicEpoch + elapsed)
            }
        }
    }

    func stop() {
        isActive = false
        syncGeneration &+= 1
        timeoutWorkItem?.cancel()
        timeoutWorkItem = nil
        activeConnection?.cancel()
        activeConnection = nil
        displayTimer?.invalidate()
        displayTimer = nil
    }

    func syncNow(host: String = "time.apple.com") {
        syncGeneration &+= 1
        let gen = syncGeneration
        timeoutWorkItem?.cancel()
        activeConnection?.cancel()
        syncStatus = "Querying \(host)..."
        let connection = NWConnection(host: NWEndpoint.Host(host), port: 123, using: .udp)
        activeConnection = connection

        let timeout = DispatchWorkItem { [weak self] in
            Task { @MainActor [weak self] in
                guard let self, self.syncGeneration == gen else { return }
                self.activeConnection?.cancel()
                self.activeConnection = nil
                if host == "time.apple.com" {
                    self.syncNow(host: "time.nist.gov")
                } else {
                    self.syncStatus = "Offline (Using System Clock)"
                }
            }
        }
        timeoutWorkItem = timeout
        DispatchQueue.main.asyncAfter(deadline: .now() + 4.5, execute: timeout)

        connection.stateUpdateHandler = { [weak self] state in
            switch state {
            case .ready:
                var packet = Data(count: 48)
                packet[0] = 0x23
                let t1Epoch = Date().timeIntervalSince1970
                let t1Mono = CACurrentMediaTime()

                connection.send(content: packet, completion: .contentProcessed { sendErr in
                    if let sendErr {
                        connection.cancel()
                        Task { @MainActor [weak self] in
                            guard let self, self.syncGeneration == gen else { return }
                            self.timeoutWorkItem?.cancel()
                            self.syncStatus = "SNTP Send Error: \(sendErr.localizedDescription)"
                        }
                        return
                    }

                    connection.receiveMessage { data, _, _, recvErr in
                        let t4Mono = CACurrentMediaTime()
                        let t4Epoch = Date().timeIntervalSince1970
                        connection.cancel()

                        guard recvErr == nil, let data, data.count >= 48 else {
                            Task { @MainActor [weak self] in
                                guard let self, self.syncGeneration == gen else { return }
                                self.timeoutWorkItem?.cancel()
                                if host == "time.apple.com" {
                                    self.syncNow(host: "time.nist.gov")
                                } else {
                                    self.syncStatus = "Offline (Using System Clock)"
                                }
                            }
                            return
                        }

                        let stratumVal = Int(data[1])
                        let t2 = Self.parseNTPTimestamp(data: data, offset: 32)
                        let t3 = Self.parseNTPTimestamp(data: data, offset: 40)

                        let rtt = Swift.max(0.0, (t4Epoch - t1Epoch) - (t3 - t2))
                        let offset = ((t2 - t1Epoch) + (t3 - t4Epoch)) / 2.0
                        let trueNowEpoch = t4Epoch + offset
                        _ = t1Mono

                        Task { @MainActor [weak self] in
                            guard let self, self.syncGeneration == gen else { return }
                            self.timeoutWorkItem?.cancel()
                            self.activeConnection = nil
                            self.anchorMonotonic = t4Mono
                            self.anchorAtomicEpoch = trueNowEpoch
                            self.offsetMs = offset * 1000.0
                            self.roundTripMs = rtt * 1000.0
                            self.stratum = stratumVal
                            self.isSynced = true
                            self.lastSyncedAt = Date()
                            self.syncStatus = "Locked (\(host) | Stratum \(stratumVal))"
                        }
                    }
                })
            case .failed(let err):
                connection.cancel()
                Task { @MainActor [weak self] in
                    guard let self, self.syncGeneration == gen else { return }
                    self.timeoutWorkItem?.cancel()
                    self.activeConnection = nil
                    if host == "time.apple.com" {
                        self.syncNow(host: "time.nist.gov")
                    } else {
                        self.syncStatus = "SNTP Failed: \(err.localizedDescription)"
                    }
                }
            default:
                break
            }
        }
        connection.start(queue: ntpQueue)
    }

    nonisolated private static func parseNTPTimestamp(data: Data, offset: Int) -> TimeInterval {
        let ntpDelta: Double = 2_208_988_800.0
        let sec = UInt32(data[offset]) << 24 |
                  UInt32(data[offset + 1]) << 16 |
                  UInt32(data[offset + 2]) << 8 |
                  UInt32(data[offset + 3])
        let frac = UInt32(data[offset + 4]) << 24 |
                   UInt32(data[offset + 5]) << 16 |
                   UInt32(data[offset + 6]) << 8 |
                   UInt32(data[offset + 7])
        return (Double(sec) - ntpDelta) + (Double(frac) / 4_294_967_296.0)
    }
}

// MARK: - 2. Power, PMU Wattage & Thermal Manager (IOKit + Calibrated Step Estimator)

@MainActor
final class PowerTelemetryManager: ObservableObject {
    @Published var batteryPercent: Int = 0
    @Published var batteryStateText: String = "Unknown"
    @Published var isChargingOrFull: Bool = false
    @Published var isLowPowerMode: Bool = false
    @Published var thermalStateText: String = "Nominal"
    @Published var thermalLevelIndex: Int = 0
    @Published var thermalColor: Color = LabTheme.emerald

    @Published var deviceModelName: String = "iPhone"
    @Published var ratedBatteryWh: Double = 12.70

    @Published var pmuAccessMode: String = "Probing IOKit PMU..."
    @Published var isDirectPMUAvailable: Bool = false
    @Published var voltageV: Double? = nil
    @Published var amperageA: Double? = nil
    @Published var netWatts: Double? = nil
    @Published var adapterWatts: Double? = nil
    @Published var batteryTempC: Double? = nil
    @Published var cycleCount: Int? = nil

    @Published var stepElapsedSec: Int = 0
    @Published var estimatedUpperBoundW: Double? = nil
    @Published var estimatedTimeRemainingText: String = "--"
    @Published var wattageHistory: [Double] = Array(repeating: 0, count: 60)

    private var timer: Timer?
    private var lastStepLevel: Float = -1
    private var lastStepDate: Date = Date()
    private var lastChargeState: UIDevice.BatteryState = .unknown
    private var estimatedStepWatts: Double? = nil

    private nonisolated(unsafe) var ioKitHandle: UnsafeMutableRawPointer? = nil
    private typealias IOServiceMatchingFn = @convention(c) (UnsafePointer<CChar>) -> CFMutableDictionary?
    private typealias IOServiceGetMatchingServiceFn = @convention(c) (UInt32, CFDictionary?) -> UInt32
    private typealias IORegistryEntryCreateCFPropertiesFn = @convention(c) (UInt32, UnsafeMutablePointer<Unmanaged<CFMutableDictionary>?>, CFAllocator?, UInt32) -> Int32
    private typealias IOObjectReleaseFn = @convention(c) (UInt32) -> Int32

    private nonisolated(unsafe) var fnMatching: IOServiceMatchingFn?
    private nonisolated(unsafe) var fnGetService: IOServiceGetMatchingServiceFn?
    private nonisolated(unsafe) var fnCreateProps: IORegistryEntryCreateCFPropertiesFn?
    private nonisolated(unsafe) var fnRelease: IOObjectReleaseFn?

    init() {
        UIDevice.current.isBatteryMonitoringEnabled = true
        detectDeviceBatterySpec()
        loadIOKitSymbols()
        start()
    }

    deinit {
        timer?.invalidate()
        if let handle = ioKitHandle {
            dlclose(handle)
        }
    }

    private func detectDeviceBatterySpec() {
        var sys = utsname()
        uname(&sys)
        let id = withUnsafePointer(to: &sys.machine) {
            $0.withMemoryRebound(to: CChar.self, capacity: 1) { String(cString: $0) }
        }
        switch id {
        case "iPhone16,1": deviceModelName = "iPhone 15 Pro"; ratedBatteryWh = 12.70
        case "iPhone16,2": deviceModelName = "iPhone 15 Pro Max"; ratedBatteryWh = 17.11
        case "iPhone15,4": deviceModelName = "iPhone 15"; ratedBatteryWh = 12.98
        case "iPhone15,5": deviceModelName = "iPhone 15 Plus"; ratedBatteryWh = 16.95
        case "iPhone17,1": deviceModelName = "iPhone 16 Pro"; ratedBatteryWh = 13.94
        case "iPhone17,2": deviceModelName = "iPhone 16 Pro Max"; ratedBatteryWh = 18.17
        case "iPhone17,3": deviceModelName = "iPhone 16"; ratedBatteryWh = 13.84
        case "iPhone17,4": deviceModelName = "iPhone 16 Plus"; ratedBatteryWh = 18.11
        case "iPhone18,1": deviceModelName = "iPhone 17 Pro"; ratedBatteryWh = 16.56
        case "iPhone18,2": deviceModelName = "iPhone 17 Pro Max"; ratedBatteryWh = 18.90
        case "iPhone18,3": deviceModelName = "iPhone 17"; ratedBatteryWh = 14.30
        default:           deviceModelName = id; ratedBatteryWh = 12.70
        }
    }

    private func loadIOKitSymbols() {
        let path = "/System/Library/Frameworks/IOKit.framework/IOKit"
        guard let handle = dlopen(path, RTLD_NOW) else {
            pmuAccessMode = "iOS \(UIDevice.current.systemVersion) Sandbox (Step Estimator)"
            return
        }
        ioKitHandle = handle
        if let sym = dlsym(handle, "IOServiceMatching") {
            fnMatching = unsafeBitCast(sym, to: IOServiceMatchingFn.self)
        }
        if let sym = dlsym(handle, "IOServiceGetMatchingService") {
            fnGetService = unsafeBitCast(sym, to: IOServiceGetMatchingServiceFn.self)
        }
        if let sym = dlsym(handle, "IORegistryEntryCreateCFProperties") {
            fnCreateProps = unsafeBitCast(sym, to: IORegistryEntryCreateCFPropertiesFn.self)
        }
        if let sym = dlsym(handle, "IOObjectRelease") {
            fnRelease = unsafeBitCast(sym, to: IOObjectReleaseFn.self)
        }
    }

    func start() {
        poll()
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.poll()
            }
        }
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    func poll() {
        let dev = UIDevice.current
        let level = dev.batteryLevel
        let state = dev.batteryState

        batteryPercent = level >= 0 ? Int((level * 100.0).rounded()) : 0
        isLowPowerMode = ProcessInfo.processInfo.isLowPowerModeEnabled
        isChargingOrFull = (state == .charging || state == .full)

        switch state {
        case .charging:  batteryStateText = "Charging"
        case .full:      batteryStateText = "Full"
        case .unplugged: batteryStateText = "On Battery"
        default:         batteryStateText = "Unknown"
        }

        switch ProcessInfo.processInfo.thermalState {
        case .nominal:  thermalStateText = "Nominal"; thermalLevelIndex = 0; thermalColor = LabTheme.emerald
        case .fair:     thermalStateText = "Fair"; thermalLevelIndex = 1; thermalColor = LabTheme.amber
        case .serious:  thermalStateText = "Serious"; thermalLevelIndex = 2; thermalColor = LabTheme.copper
        case .critical: thermalStateText = "Critical"; thermalLevelIndex = 3; thermalColor = LabTheme.crimson
        @unknown default: thermalStateText = "Unknown"; thermalLevelIndex = 0; thermalColor = LabTheme.secondaryText
        }

        if state != lastChargeState {
            lastChargeState = state
            lastStepLevel = level
            lastStepDate = Date()
            estimatedStepWatts = nil
            estimatedUpperBoundW = nil
            estimatedTimeRemainingText = "--"
        }

        if level >= 0 {
            if lastStepLevel < 0 {
                lastStepLevel = level
                lastStepDate = Date()
            } else if abs(level - lastStepLevel) >= 0.04 {
                let dtHours = Swift.max(Date().timeIntervalSince(lastStepDate) / 3600.0, 1.0 / 3600.0)
                let deltaFrac = Double(level - lastStepLevel)
                let avgW = (deltaFrac * ratedBatteryWh) / dtHours
                estimatedStepWatts = avgW
                lastStepLevel = level
                lastStepDate = Date()
            }
            let elapsed = Swift.max(1.0, Date().timeIntervalSince(lastStepDate))
            stepElapsedSec = Int(elapsed)
            let stepWh = 0.05 * ratedBatteryWh
            let ceilingW = stepWh / (elapsed / 3600.0)
            estimatedUpperBoundW = ceilingW

            if let lockedW = estimatedStepWatts, abs(lockedW) > 0.2 {
                let remainingWh = state == .charging
                    ? (1.0 - Double(level)) * ratedBatteryWh
                    : Double(level) * ratedBatteryWh
                let hrs = Swift.max(0.0, remainingWh / abs(lockedW))
                let h = Int(hrs)
                let m = Int((hrs - Double(h)) * 60.0)
                estimatedTimeRemainingText = h > 0 ? "\(h)h \(m)m" : "\(m)m"
            }
        }

        if let dict = queryAppleSmartBattery() {
            isDirectPMUAvailable = true
            pmuAccessMode = "Direct IOKit PMU (AppleSmartBattery)"
            let mV = (dict["Voltage"] as? NSNumber)?.doubleValue
            let mA = (dict["InstantAmperage"] as? NSNumber)?.doubleValue ?? (dict["Amperage"] as? NSNumber)?.doubleValue
            if let mV { voltageV = mV / 1000.0 }
            if let mA {
                let signedMA = mA > 32767 ? (mA - 65536.0) : mA
                amperageA = signedMA / 1000.0
            }
            if let v = voltageV, let a = amperageA {
                netWatts = v * a
            }
            if let adapter = dict["AdapterDetails"] as? [String: Any],
               let watts = (adapter["Watts"] as? NSNumber)?.doubleValue {
                adapterWatts = watts
            }
            if let rawTemp = (dict["Temperature"] as? NSNumber)?.doubleValue {
                batteryTempC = rawTemp / 100.0
            }
            if let cycles = (dict["CycleCount"] as? NSNumber)?.intValue {
                cycleCount = cycles
            }
        } else {
            isDirectPMUAvailable = false
            pmuAccessMode = "iOS \(UIDevice.current.systemVersion) Sandbox | \(deviceModelName) (\(String(format: "%.2f", ratedBatteryWh)) Wh)"
            netWatts = estimatedStepWatts
        }

        let plotW = netWatts ?? (isChargingOrFull ? (estimatedUpperBoundW ?? 0) * 0.25 : -(estimatedUpperBoundW ?? 0) * 0.15)
        wattageHistory.append(plotW)
        if wattageHistory.count > 60 { wattageHistory.removeFirst() }
    }

    private func queryAppleSmartBattery() -> [String: Any]? {
        guard let fnMatching, let fnGetService, let fnCreateProps, let fnRelease else { return nil }
        guard let matching = fnMatching("AppleSmartBattery") else { return nil }
        let service = fnGetService(0, matching)
        guard service != 0 else { return nil }
        defer { _ = fnRelease(service) }

        var propsRef: Unmanaged<CFMutableDictionary>?
        let kr = fnCreateProps(service, &propsRef, kCFAllocatorDefault, 0)
        guard kr == KERN_SUCCESS, let cfDict = propsRef?.takeRetainedValue() else { return nil }
        return cfDict as? [String: Any]
    }
}

// MARK: - 2B. Temperature & Thermal Diagnostics Manager

@MainActor
final class TemperatureTelemetryManager: ObservableObject {
    @Published var useFahrenheit: Bool = false
    @Published var isFetchingAmbient: Bool = false
    @Published var ambientTempC: Double? = nil
    @Published var apparentTempC: Double? = nil
    @Published var dewPointC: Double? = nil
    @Published var relativeHumidityPct: Double? = nil
    @Published var stationPressureHPa: Double? = nil
    @Published var ambientStatusText: String = "iPhone has no ambient air thermometer; tap Fetch for GPS meteorological telemetry."
    @Published var lastAmbientFetch: Date? = nil
    @Published var thermalEnvelopeHistory: [Double] = Array(repeating: 0, count: 60)

    private struct OpenMeteoResponse: Decodable {
        struct Current: Decodable {
            let temperature_2m: Double?
            let apparent_temperature: Double?
            let relative_humidity_2m: Double?
            let surface_pressure: Double?
        }
        let current: Current?
    }

    func recordThermalEnvelope(stateIndex: Int, batteryTempC: Double?) {
        let value = batteryTempC ?? Double(stateIndex)
        thermalEnvelopeHistory.append(value)
        if thermalEnvelopeHistory.count > 60 {
            thermalEnvelopeHistory.removeFirst()
        }
    }

    func estimatedDieEnvelopeRangeC(for stateIndex: Int) -> String {
        switch stateIndex {
        case 0: return useFahrenheit ? "68 - 95 F (Nominal)" : "20 - 35 C (Nominal)"
        case 1: return useFahrenheit ? "95 - 106 F (Elevated)" : "35 - 41 C (Elevated)"
        case 2: return useFahrenheit ? "106 - 115 F (Throttling)" : "41 - 46 C (Throttling)"
        default: return useFahrenheit ? "> 115 F (Critical)" : "> 46 C (Critical)"
        }
    }

    func formatTemp(_ celsius: Double?) -> String {
        guard let c = celsius else { return "--" }
        if useFahrenheit {
            let f = (c * 9.0 / 5.0) + 32.0
            return String(format: "%.1f F", f)
        }
        return String(format: "%.1f C", c)
    }

    private var fetchTask: Task<Void, Never>? = nil

    func fetchLocalAmbientTemperature(lat: Double?, lon: Double?) {
        guard let lat, let lon else {
            ambientStatusText = "Awaiting GPS coordinates to query local meteorological station."
            return
        }
        fetchTask?.cancel()
        isFetchingAmbient = true
        ambientStatusText = String(format: "Querying Open-Meteo (%.3f, %.3f)...", lat, lon)

        let urlStr = "https://api.open-meteo.com/v1/forecast?latitude=\(lat)&longitude=\(lon)&current=temperature_2m,apparent_temperature,relative_humidity_2m,surface_pressure&timezone=auto"
        guard let url = URL(string: urlStr) else {
            isFetchingAmbient = false
            return
        }

        fetchTask = Task { [weak self] in
            guard let self else { return }
            defer { self.isFetchingAmbient = false }
            var req = URLRequest(url: url)
            req.timeoutInterval = 8.0
            do {
                let (data, _) = try await URLSession.shared.data(for: req)
                try Task.checkCancellation()
                let decoded = try JSONDecoder().decode(OpenMeteoResponse.self, from: data)
                guard let cur = decoded.current else {
                    self.ambientStatusText = "No meteorological payload returned."
                    return
                }
                self.ambientTempC = cur.temperature_2m
                self.apparentTempC = cur.apparent_temperature
                self.relativeHumidityPct = cur.relative_humidity_2m
                self.stationPressureHPa = cur.surface_pressure

                if let t = cur.temperature_2m, let rh = cur.relative_humidity_2m, rh > 1.0 {
                    // Magnus-Tetens dew point approximation
                    let a = 17.27
                    let b = 237.7
                    let alpha = ((a * t) / (b + t)) + Darwin.log(rh / 100.0)
                    self.dewPointC = (b * alpha) / (a - alpha)
                } else {
                    self.dewPointC = nil
                }
                self.lastAmbientFetch = Date()
                self.ambientStatusText = "Local meteorological ambient telemetry locked (Open-Meteo)."
            } catch is CancellationError {
                // Superseded by newer request
            } catch {
                self.ambientStatusText = "Ambient query failed: \(error.localizedDescription)"
            }
        }
    }
}

// MARK: - 3. Precision Dual-Frequency GNSS, Compass, Solar & Lunar Astronomy Manager

struct SolarPosition {
    let azimuthDeg: Double
    let elevationDeg: Double
    var phaseLabel: String {
        if elevationDeg > 6 { return "Daylight" }
        if elevationDeg > 0 { return "Golden Hour" }
        if elevationDeg > -6 { return "Civil Twilight" }
        if elevationDeg > -12 { return "Nautical Twilight" }
        if elevationDeg > -18 { return "Astronomical Twilight" }
        return "Night"
    }
}

struct MoonTelemetry {
    let phaseName: String
    let sfSymbol: String
    let illuminationPct: Double
    let ageDays: Double
    let phaseFraction: Double
    let azimuthDeg: Double?
    let elevationDeg: Double?
}

@MainActor
final class LocationSensorManager: NSObject, ObservableObject, CLLocationManagerDelegate {
    @Published var authorizationStatus: CLAuthorizationStatus = .notDetermined
    @Published var lastLocation: CLLocation? = nil
    @Published var latitude: Double? = nil
    @Published var longitude: Double? = nil
    @Published var altitudeMeters: Double? = nil
    @Published var horizontalAccuracyM: Double? = nil
    @Published var verticalAccuracyM: Double? = nil
    @Published var speedMps: Double? = nil
    @Published var courseDeg: Double? = nil
    @Published var floorLevel: Int? = nil
    @Published var gpsTimestamp: Date? = nil

    @Published var trueHeadingDeg: Double? = nil
    @Published var magneticHeadingDeg: Double? = nil
    @Published var headingAccuracyDeg: Double? = nil
    @Published var solarPosition: SolarPosition? = nil
    @Published var moonTelemetry: MoonTelemetry = LocationSensorManager.computeMoonTelemetry(latDeg: nil, lonDeg: nil, date: Date())
    @Published var resolvedCountryCode: String? = nil
    @Published var resolvedState: String? = nil
    @Published var resolvedCity: String? = nil
    @Published var isActive: Bool = true

    private let manager = CLLocationManager()
    private let geocoder = CLGeocoder()
    private var lastGeocodeDate: Date? = nil

    override init() {
        super.init()
        manager.delegate = self
        manager.desiredAccuracy = kCLLocationAccuracyBestForNavigation
        manager.distanceFilter = kCLDistanceFilterNone
        manager.headingFilter = 0.5
        authorizationStatus = manager.authorizationStatus
        start()
    }

    func start() {
        isActive = true
        if manager.authorizationStatus == .notDetermined {
            manager.requestWhenInUseAuthorization()
        }
        manager.startUpdatingLocation()
        if CLLocationManager.headingAvailable() {
            manager.startUpdatingHeading()
        }
    }

    func stop() {
        isActive = false
        manager.stopUpdatingLocation()
        manager.stopUpdatingHeading()
    }

    nonisolated static func computeSolarPosition(latDeg: Double, lonDeg: Double, date: Date) -> SolarPosition {
        let jd: Double = (date.timeIntervalSince1970 / 86400.0) + 2440587.5
        let n: Double = jd - 2451545.0
        let degToRad: Double = .pi / 180.0
        let radToDeg: Double = 180.0 / .pi

        let L: Double = (280.460 + 0.9856474 * n).truncatingRemainder(dividingBy: 360.0)
        let g: Double = (357.528 + 0.9856003 * n).truncatingRemainder(dividingBy: 360.0)
        let gRad: Double = g * degToRad

        let lambdaDeg: Double = L + 1.915 * Darwin.sin(gRad) + 0.020 * Darwin.sin(2.0 * gRad)
        let lambdaRad: Double = lambdaDeg * degToRad
        let epsRad: Double = (23.439 - 0.0000004 * n) * degToRad

        let sinDec: Double = Darwin.sin(epsRad) * Darwin.sin(lambdaRad)
        let decRad: Double = Darwin.asin(Swift.min(Swift.max(sinDec, -1.0), 1.0))

        let raRad: Double = Darwin.atan2(Darwin.cos(epsRad) * Darwin.sin(lambdaRad), Darwin.cos(lambdaRad))
        var raDeg: Double = raRad * radToDeg
        if raDeg < 0 { raDeg += 360.0 }

        let gmstDeg: Double = (280.46061837 + 360.98564736629 * n).truncatingRemainder(dividingBy: 360.0)
        let lmstDeg: Double = gmstDeg + lonDeg
        var haDeg: Double = (lmstDeg - raDeg).truncatingRemainder(dividingBy: 360.0)
        if haDeg < -180.0 { haDeg += 360.0 }
        if haDeg > 180.0 { haDeg -= 360.0 }

        let latRad: Double = latDeg * degToRad
        let haRad: Double = haDeg * degToRad
        let sinAlt: Double = Darwin.sin(latRad) * Darwin.sin(decRad) + Darwin.cos(latRad) * Darwin.cos(decRad) * Darwin.cos(haRad)
        let altRad: Double = Darwin.asin(Swift.min(Swift.max(sinAlt, -1.0), 1.0))

        let denom: Double = Swift.max(Darwin.cos(latRad) * Darwin.cos(altRad), 1e-6)
        let cosAz: Double = (Darwin.sin(decRad) - Darwin.sin(latRad) * Darwin.sin(altRad)) / denom
        var azDeg: Double = Darwin.acos(Swift.min(Swift.max(cosAz, -1.0), 1.0)) * radToDeg
        if Darwin.sin(haRad) > 0.0 { azDeg = 360.0 - azDeg }

        return SolarPosition(azimuthDeg: azDeg, elevationDeg: altRad * radToDeg)
    }

    nonisolated static func computeMoonTelemetry(latDeg: Double?, lonDeg: Double?, date: Date) -> MoonTelemetry {
        let jd: Double = (date.timeIntervalSince1970 / 86400.0) + 2440587.5
        let synodicMonth: Double = 29.53058867
        let knownNewMoonJD: Double = 2451550.1
        var age: Double = (jd - knownNewMoonJD).truncatingRemainder(dividingBy: synodicMonth)
        if age < 0 { age += synodicMonth }
        let phaseFrac: Double = age / synodicMonth
        let illum: Double = 0.5 * (1.0 - Darwin.cos(2.0 * .pi * phaseFrac)) * 100.0

        let phaseName: String
        let symbol: String
        switch phaseFrac {
        case 0.0..<0.03, 0.97...1.0: phaseName = "New Moon"; symbol = "moonphase.new.moon"
        case 0.03..<0.22:            phaseName = "Waxing Crescent"; symbol = "moonphase.waxing.crescent"
        case 0.22..<0.28:            phaseName = "First Quarter"; symbol = "moonphase.first.quarter"
        case 0.28..<0.47:            phaseName = "Waxing Gibbous"; symbol = "moonphase.waxing.gibbous"
        case 0.47..<0.53:            phaseName = "Full Moon"; symbol = "moonphase.full.moon"
        case 0.53..<0.72:            phaseName = "Waning Gibbous"; symbol = "moonphase.waning.gibbous"
        case 0.72..<0.78:            phaseName = "Last Quarter"; symbol = "moonphase.last.quarter"
        default:                     phaseName = "Waning Crescent"; symbol = "moonphase.waning.crescent"
        }

        var azOut: Double? = nil
        var elOut: Double? = nil

        if let latDeg, let lonDeg {
            let d: Double = jd - 2451545.0
            let degToRad: Double = .pi / 180.0
            let radToDeg: Double = 180.0 / .pi

            let L: Double = (218.316 + 13.176396 * d).truncatingRemainder(dividingBy: 360.0)
            let M: Double = (134.963 + 13.064993 * d).truncatingRemainder(dividingBy: 360.0)
            let F: Double = (93.272 + 13.229350 * d).truncatingRemainder(dividingBy: 360.0)

            let lambdaRad: Double = (L + 6.289 * Darwin.sin(M * degToRad)) * degToRad
            let betaRad: Double = (5.128 * Darwin.sin(F * degToRad)) * degToRad
            let oblRad: Double = 23.4397 * degToRad

            let sinLam: Double = Darwin.sin(lambdaRad)
            let cosLam: Double = Darwin.cos(lambdaRad)
            let sinBet: Double = Darwin.sin(betaRad)
            let cosBet: Double = Darwin.cos(betaRad)
            let sinObl: Double = Darwin.sin(oblRad)
            let cosObl: Double = Darwin.cos(oblRad)

            let raRad: Double = Darwin.atan2(sinLam * cosObl - Darwin.tan(betaRad) * sinObl, cosLam)
            var raDeg: Double = raRad * radToDeg
            if raDeg < 0 { raDeg += 360.0 }

            let sinDecRaw: Double = sinBet * cosObl + cosBet * sinObl * sinLam
            let decRad: Double = Darwin.asin(Swift.min(Swift.max(sinDecRaw, -1.0), 1.0))

            let gmstDeg: Double = (280.46061837 + 360.98564736629 * d).truncatingRemainder(dividingBy: 360.0)
            let lmstDeg: Double = gmstDeg + lonDeg
            var haDeg: Double = (lmstDeg - raDeg).truncatingRemainder(dividingBy: 360.0)
            if haDeg < -180.0 { haDeg += 360.0 }
            if haDeg > 180.0 { haDeg -= 360.0 }

            let latRad: Double = latDeg * degToRad
            let haRad: Double = haDeg * degToRad
            let sinAltRaw: Double = Darwin.sin(latRad) * Darwin.sin(decRad) + Darwin.cos(latRad) * Darwin.cos(decRad) * Darwin.cos(haRad)
            let altRad: Double = Darwin.asin(Swift.min(Swift.max(sinAltRaw, -1.0), 1.0))

            let denom: Double = Swift.max(Darwin.cos(latRad) * Darwin.cos(altRad), 1e-6)
            let cosAzRaw: Double = (Darwin.sin(decRad) - Darwin.sin(latRad) * Darwin.sin(altRad)) / denom
            var azDeg: Double = Darwin.acos(Swift.min(Swift.max(cosAzRaw, -1.0), 1.0)) * radToDeg
            if Darwin.sin(haRad) > 0.0 { azDeg = 360.0 - azDeg }

            azOut = azDeg
            elOut = altRad * radToDeg
        }

        return MoonTelemetry(
            phaseName: phaseName,
            sfSymbol: symbol,
            illuminationPct: illum,
            ageDays: age,
            phaseFraction: phaseFrac,
            azimuthDeg: azOut,
            elevationDeg: elOut
        )
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        Task { @MainActor [weak self] in
            guard let self else { return }
            self.authorizationStatus = status
            if self.isActive && (status == .authorizedWhenInUse || status == .authorizedAlways) {
                self.start()
            }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateLocations locations: [CLLocation]) {
        guard let loc = locations.last else { return }
        let lat = loc.coordinate.latitude
        let lon = loc.coordinate.longitude
        let alt = loc.altitude
        let hAcc = loc.horizontalAccuracy
        let vAcc = loc.verticalAccuracy
        let spd = loc.speed >= 0 ? loc.speed : 0
        let crs = loc.course >= 0 ? loc.course : nil
        let flr = loc.floor?.level
        let ts = loc.timestamp
        let now = Date()
        let sun = Self.computeSolarPosition(latDeg: lat, lonDeg: lon, date: now)
        let moon = Self.computeMoonTelemetry(latDeg: lat, lonDeg: lon, date: now)

        Task { @MainActor [weak self] in
            guard let self, self.isActive else { return }
            self.lastLocation = loc
            self.latitude = lat
            self.longitude = lon
            self.altitudeMeters = alt
            self.horizontalAccuracyM = hAcc
            self.verticalAccuracyM = vAcc
            self.speedMps = spd
            self.courseDeg = crs
            self.floorLevel = flr
            self.gpsTimestamp = ts
            self.solarPosition = sun
            self.moonTelemetry = moon
            self.maybeReverseGeocode(location: loc)
        }
    }

    private func maybeReverseGeocode(location: CLLocation) {
        guard isActive else { return }
        if let last = lastGeocodeDate, Date().timeIntervalSince(last) < 120 { return }
        lastGeocodeDate = Date()
        geocoder.reverseGeocodeLocation(location) { [weak self] placemarks, _ in
            guard let place = placemarks?.first else { return }
            let cc = place.isoCountryCode
            let st = place.administrativeArea
            let ct = place.locality
            Task { @MainActor [weak self] in
                self?.resolvedCountryCode = cc
                self?.resolvedState = st
                self?.resolvedCity = ct
            }
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateHeading newHeading: CLHeading) {
        let trueH = newHeading.trueHeading >= 0 ? newHeading.trueHeading : nil
        let magH = newHeading.magneticHeading >= 0 ? newHeading.magneticHeading : nil
        let acc = newHeading.headingAccuracy
        Task { @MainActor [weak self] in
            guard let self, self.isActive else { return }
            self.trueHeadingDeg = trueH
            self.magneticHeadingDeg = magH
            self.headingAccuracyDeg = acc
        }
    }
}

// MARK: - 4. Optical Hub Manager (LiDAR 3D Object Scan + ASC/XYZ/PTS/PLY Export + Lux Light Meter + TrueDepth)

enum OpticalMode: String, CaseIterable, Identifiable {
    case lidarAR = "LiDAR"
    case photometerSweep = "4-Lens"
    case lightMeter = "Light Meter"
    case multiCamDual = "Dual Cam"
    case trueDepthFace = "TrueDepth"
    case off = "Off"

    var id: String { rawValue }
}

enum PointCloudExportFormat: String, CaseIterable, Identifiable {
    case ply = "PLY"
    case xyz = "XYZ"
    case asc = "ASC"
    case pts = "PTS"

    var id: String { rawValue }
    var fileExtension: String { rawValue.lowercased() }
}

enum LightMeterPriority: String, CaseIterable, Identifiable {
    case aperturePriority = "Av (Solve Shutter)"
    case shutterPriority = "Tv (Solve f-Stop)"
    case isoPriority = "Solve ISO"

    var id: String { rawValue }
}

struct ScannedPoint3D: Sendable {
    let x: Float
    let y: Float
    let z: Float
    let r: UInt8
    let g: UInt8
    let b: UInt8
}

struct CameraPhotometerReading: Identifiable {
    let id: String
    let label: String
    let positionLabel: String
    let lux: Double
    let footCandles: Double
    let ev100: Double
    let iso: Float
    let shutterSeconds: Double
    let aperture: Float
    let kelvin: Float
    let tint: Float
    let mireds: Double
    let redGain: Float
    let greenGain: Float
    let blueGain: Float
    let focusPosition: Float
    let updatedAt: Date
}

struct BlendshapeMetric: Identifiable, Sendable {
    let id: String
    let label: String
    let value: Float
}

private final class DepthRenderThrottle: @unchecked Sendable {
    private nonisolated let lock = NSLock()
    private nonisolated(unsafe) var lastTime: CFTimeInterval = 0

    nonisolated init() {}

    nonisolated func shouldRender(minInterval: CFTimeInterval) -> Bool {
        let now = CACurrentMediaTime()
        lock.lock()
        defer { lock.unlock() }
        if now - lastTime >= minInterval {
            lastTime = now
            return true
        }
        return false
    }
}

private final class PointCloudAccumulator: @unchecked Sendable {
    private nonisolated let lock = NSLock()
    private nonisolated(unsafe) var isRecording: Bool = false
    private nonisolated(unsafe) var points: [ScannedPoint3D] = []
    private nonisolated(unsafe) var lastCaptureTime: CFTimeInterval = 0
    private let maxPoints: Int = 140_000

    nonisolated init() {}

    nonisolated func setRecording(_ active: Bool) {
        lock.lock()
        isRecording = active
        lock.unlock()
    }

    nonisolated func clear() {
        lock.lock()
        points.removeAll(keepingCapacity: false)
        lock.unlock()
    }

    nonisolated func currentCount() -> Int {
        lock.lock()
        defer { lock.unlock() }
        return points.count
    }

    nonisolated func snapshot() -> [ScannedPoint3D] {
        lock.lock()
        defer { lock.unlock() }
        return points
    }

    nonisolated func ingestFrame(_ frame: ARFrame, maxRangeM: Float) -> Int? {
        let now = CACurrentMediaTime()
        lock.lock()
        let active = isRecording
        let canCapture = active && (now - lastCaptureTime >= 0.20) && (points.count < maxPoints)
        if canCapture { lastCaptureTime = now }
        lock.unlock()

        guard canCapture, let depthData = frame.smoothedSceneDepth ?? frame.sceneDepth else { return nil }
        let depthMap = depthData.depthMap
        let capturedImg = frame.capturedImage

        CVPixelBufferLockBaseAddress(depthMap, .readOnly)
        CVPixelBufferLockBaseAddress(capturedImg, .readOnly)
        defer {
            CVPixelBufferUnlockBaseAddress(depthMap, .readOnly)
            CVPixelBufferUnlockBaseAddress(capturedImg, .readOnly)
        }

        let dWidth = CVPixelBufferGetWidth(depthMap)
        let dHeight = CVPixelBufferGetHeight(depthMap)
        let dStride = CVPixelBufferGetBytesPerRow(depthMap) / MemoryLayout<Float32>.size
        guard let dBase = CVPixelBufferGetBaseAddress(depthMap) else { return nil }
        let dPtr = dBase.assumingMemoryBound(to: Float32.self)

        let yWidth = CVPixelBufferGetWidthOfPlane(capturedImg, 0)
        let yHeight = CVPixelBufferGetHeightOfPlane(capturedImg, 0)
        let yStride = CVPixelBufferGetBytesPerRowOfPlane(capturedImg, 0)
        let uvWidth = CVPixelBufferGetWidthOfPlane(capturedImg, 1)
        let uvHeight = CVPixelBufferGetHeightOfPlane(capturedImg, 1)
        let uvStride = CVPixelBufferGetBytesPerRowOfPlane(capturedImg, 1)
        let yBase = CVPixelBufferGetBaseAddressOfPlane(capturedImg, 0)?.assumingMemoryBound(to: UInt8.self)
        let uvBase = CVPixelBufferGetBaseAddressOfPlane(capturedImg, 1)?.assumingMemoryBound(to: UInt8.self)

        let imgRes = frame.camera.imageResolution
        let intrinsics = frame.camera.intrinsics
        let scaleX = Float(imgRes.width) / Float(dWidth)
        let scaleY = Float(imgRes.height) / Float(dHeight)
        let fx = intrinsics.columns.0.x / scaleX
        let fy = intrinsics.columns.1.y / scaleY
        let cx = intrinsics.columns.2.x / scaleX
        let cy = intrinsics.columns.2.y / scaleY
        let camTransform = frame.camera.transform

        var batch: [ScannedPoint3D] = []
        batch.reserveCapacity(1600)
        let step = 4

        for v in stride(from: 0, to: dHeight, by: step) {
            let rowStart = v * dStride
            for u in stride(from: 0, to: dWidth, by: step) {
                let z = dPtr[rowStart + u]
                guard z.isFinite, z >= 0.15, z <= maxRangeM else { continue }

                // ARKit camera coordinates: +X right, +Y up, -Z forward
                let camX = (Float(u) - cx) * z / fx
                let camY = -((Float(v) - cy) * z / fy)
                let camZ = -z

                let worldPos = camTransform * SIMD4<Float>(camX, camY, camZ, 1.0)

                var rVal: UInt8 = 180
                var gVal: UInt8 = 190
                var bVal: UInt8 = 200

                if let yBase, let uvBase, yWidth > 0, yHeight > 0, uvWidth > 0, uvHeight > 0 {
                    let imgU = Swift.min(yWidth - 1, Swift.max(0, Int(Float(u) * Float(yWidth) / Float(dWidth))))
                    let imgV = Swift.min(yHeight - 1, Swift.max(0, Int(Float(v) * Float(yHeight) / Float(dHeight))))
                    let ySample = Float(yBase[imgV * yStride + imgU])
                    let uvU = Swift.min(uvWidth - 1, imgU / 2)
                    let uvV = Swift.min(uvHeight - 1, imgV / 2)
                    let cb = Float(uvBase[uvV * uvStride + uvU * 2]) - 128.0
                    let cr = Float(uvBase[uvV * uvStride + uvU * 2 + 1]) - 128.0

                    let rF = ySample + 1.402 * cr
                    let gF = ySample - 0.344136 * cb - 0.714136 * cr
                    let bF = ySample + 1.772 * cb
                    rVal = UInt8(Swift.max(0, Swift.min(255, Int(rF))))
                    gVal = UInt8(Swift.max(0, Swift.min(255, Int(gF))))
                    bVal = UInt8(Swift.max(0, Swift.min(255, Int(bF))))
                }

                batch.append(ScannedPoint3D(x: worldPos.x, y: worldPos.y, z: worldPos.z, r: rVal, g: gVal, b: bVal))
            }
        }

        lock.lock()
        let remaining = maxPoints - points.count
        if remaining > 0 {
            points.append(contentsOf: batch.prefix(remaining))
        }
        let total = points.count
        lock.unlock()
        return total
    }
}

@MainActor
final class OpticalDepthManager: NSObject, ObservableObject, ARSessionDelegate {
    @Published var mode: OpticalMode = .off
    @Published var statusText: String = "Select an Optical Mode to engage camera or LiDAR"

    // LiDAR Depth Heatmap & 3D Object Scanner
    @Published var depthBitmap: UIImage? = nil
    @Published var centerDistanceM: Float? = nil
    @Published var minDistanceM: Float? = nil
    @Published var maxDistanceM: Float? = nil
    @Published var arAmbientLumens: Double? = nil
    @Published var arColorTempKelvin: Double? = nil

    @Published var isScanning3D: Bool = false
    @Published var scanMaxRangeM: Float = 2.5
    @Published var scannedPointCount: Int = 0
    @Published var selectedExportFormat: PointCloudExportFormat = .ply
    @Published var exportedScanURL: URL? = nil
    @Published var scanStatusText: String = "Ready to scan object point cloud"

    // 4-Lens & Dual MultiCam Photometer outputs
    @Published var lensReadings: [String: CameraPhotometerReading] = [:]
    @Published var activeSweepLensName: String = "--"

    // Light Meter Calculator (driven by live Lux / EV100)
    @Published var lightMeterPriority: LightMeterPriority = .aperturePriority
    @Published var meterISO: Double = 100.0
    @Published var meterAperture: Double = 2.8
    @Published var meterShutterSeconds: Double = 1.0 / 125.0
    @Published var meterEVComp: Double = 0.0
    @Published var meterUseManualLux: Bool = false
    @Published var meterManualLux: Double = 320.0

    // TrueDepth Front Face Telemetry
    @Published var faceDetected: Bool = false
    @Published var faceDistanceMM: Float? = nil
    @Published var gazeVector: SIMD3<Float> = .zero
    @Published var blendshapes: [BlendshapeMetric] = []

    static let standardISOs: [Double] = [50, 100, 200, 400, 800, 1600, 3200, 6400, 12800]
    static let standardApertures: [Double] = [1.4, 1.8, 2.0, 2.8, 4.0, 5.6, 8.0, 11.0, 16.0, 22.0]
    static let standardShutters: [Double] = [30, 15, 8, 4, 2, 1, 0.5, 0.25, 1/8, 1/15, 1/30, 1/60, 1/125, 1/250, 1/500, 1/1000, 1/2000, 1/4000, 1/8000]

    private var arSession: ARSession?
    private var captureSession: AVCaptureSession?
    private var activeDevices: [(id: String, label: String, posLabel: String, device: AVCaptureDevice)] = []
    private var sampleTimer: Timer?
    private var sweepTimer: Timer?
    private var sweepIndex: Int = 0
    private var pipelineGeneration: Int = 0
    private nonisolated let depthThrottle = DepthRenderThrottle()
    private nonisolated let pointCloudStore = PointCloudAccumulator()
    private nonisolated(unsafe) var scanMaxRangeMirror: Float = 2.5
    weak var sharedContext: SharedSensorContext?

    private let sweepDefinitions: [(id: String, label: String, posLabel: String, type: AVCaptureDevice.DeviceType, pos: AVCaptureDevice.Position)] = [
        ("back-wide", "Main 48MP", "REAR", .builtInWideAngleCamera, .back),
        ("back-ultra", "Ultra Wide", "REAR", .builtInUltraWideCamera, .back),
        ("back-tele", "Telephoto", "REAR", .builtInTelephotoCamera, .back),
        ("front-true", "TrueDepth", "FRONT", .builtInWideAngleCamera, .front)
    ]

    var activeLuxForLightMeter: Double {
        if meterUseManualLux { return Swift.max(0.1, meterManualLux) }
        if let main = lensReadings["back-wide"]?.lux { return Swift.max(0.1, main) }
        if let any = lensReadings.values.first?.lux { return Swift.max(0.1, any) }
        if let lm = arAmbientLumens { return Swift.max(0.1, lm) }
        return Swift.max(0.1, meterManualLux)
    }

    var activeEV100ForLightMeter: Double {
        let lux = activeLuxForLightMeter
        return Darwin.log2(Swift.max(lux, 0.05) / 2.5) + meterEVComp
    }

    func computedExposureResult() -> (iso: Double, aperture: Double, shutter: Double, ev100: Double) {
        let ev100 = activeEV100ForLightMeter
        switch lightMeterPriority {
        case .aperturePriority:
            // EV100 = log2(N^2 / t) - log2(ISO / 100) => t = N^2 / (2^EV100 * (ISO/100))
            let denom = Darwin.pow(2.0, ev100) * (meterISO / 100.0)
            let t = (meterAperture * meterAperture) / Swift.max(denom, 1e-6)
            return (meterISO, meterAperture, Swift.max(1.0 / 16000.0, Swift.min(60.0, t)), ev100)
        case .shutterPriority:
            // N = sqrt(t * 2^EV100 * (ISO/100))
            let nSq = meterShutterSeconds * Darwin.pow(2.0, ev100) * (meterISO / 100.0)
            let n = Darwin.sqrt(Swift.max(0.5, nSq))
            return (meterISO, Swift.max(1.0, Swift.min(64.0, n)), meterShutterSeconds, ev100)
        case .isoPriority:
            // ISO = 100 * (N^2 / t) / 2^EV100
            let reqISO = 100.0 * ((meterAperture * meterAperture) / Swift.max(meterShutterSeconds, 1e-6)) / Swift.max(Darwin.pow(2.0, ev100), 1e-6)
            return (Swift.max(25.0, Swift.min(51200.0, reqISO)), meterAperture, meterShutterSeconds, ev100)
        }
    }

    static func formatShutter(_ sec: Double) -> String {
        if sec >= 0.75 {
            return sec >= 10 ? String(format: "%.0fs", sec) : String(format: "%.1fs", sec)
        }
        let denom = Swift.max(1.0, (1.0 / Swift.max(sec, 1e-6)).rounded())
        return "1/\(Int(denom))s"
    }

    func setMode(_ newMode: OpticalMode, keepScanning: Bool = false) {
        if mode == newMode {
            if newMode == .off {
                stopAllPipelines()
            }
            return
        }
        stopAllPipelines()
        mode = newMode
        let gen = pipelineGeneration

        switch newMode {
        case .off:
            statusText = "Optical pipeline paused"
            sharedContext?.releaseResources(ownerID: "core.opticalDepth")
        case .lidarAR:
            sharedContext?.acquireResources([.camera], ownerID: "core.opticalDepth", label: "LiDAR / Optical") { [weak self] in
                self?.setMode(.off)
            }
            requestCameraAndRun(generation: gen) {
                self.startLiDARSession(generation: gen)
                if keepScanning { self.begin3DPointCapture() }
            }
        case .photometerSweep:
            sharedContext?.acquireResources([.camera], ownerID: "core.opticalDepth", label: "4-Lens Photometer") { [weak self] in
                self?.setMode(.off)
            }
            requestCameraAndRun(generation: gen) { self.startPhotometerSweep(generation: gen) }
        case .lightMeter:
            sharedContext?.acquireResources([.camera], ownerID: "core.opticalDepth", label: "Light Meter") { [weak self] in
                self?.setMode(.off)
            }
            requestCameraAndRun(generation: gen) { self.startSingleLensMeter(generation: gen) }
        case .multiCamDual:
            sharedContext?.acquireResources([.camera], ownerID: "core.opticalDepth", label: "Dual MultiCam") { [weak self] in
                self?.setMode(.off)
            }
            requestCameraAndRun(generation: gen) { self.startDualMultiCam(generation: gen) }
        case .trueDepthFace:
            sharedContext?.acquireResources([.camera], ownerID: "core.opticalDepth", label: "TrueDepth Face") { [weak self] in
                self?.setMode(.off)
            }
            requestCameraAndRun(generation: gen) { self.startTrueDepthFaceSession(generation: gen) }
        }
    }

    private func requestCameraAndRun(generation gen: Int, _ action: @escaping @MainActor () -> Void) {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            guard pipelineGeneration == gen, mode != .off else { return }
            action()
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { granted in
                Task { @MainActor [weak self] in
                    guard let self, self.pipelineGeneration == gen, self.mode != .off else { return }
                    if granted {
                        action()
                    } else {
                        self.statusText = "Camera Permission Denied"
                        self.mode = .off
                        self.sharedContext?.releaseResources(ownerID: "core.opticalDepth")
                    }
                }
            }
        default:
            statusText = "Enable Camera access in Settings"
            mode = .off
            sharedContext?.releaseResources(ownerID: "core.opticalDepth")
        }
    }

    func stopAllPipelines() {
        pipelineGeneration &+= 1
        stop3DObjectScan()
        sampleTimer?.invalidate(); sampleTimer = nil
        sweepTimer?.invalidate(); sweepTimer = nil
        arSession?.pause()
        arSession?.delegate = nil
        arSession = nil
        activeDevices.removeAll()

        if let sessionToStop = captureSession {
            captureSession = nil
            SharedCameraQueue.queue.async {
                if sessionToStop.isRunning { sessionToStop.stopRunning() }
            }
        }
    }

    // MARK: LiDAR 3D Object Scan & Point Cloud Export (ASC / XYZ / PTS / PLY)

    func start3DObjectScan() {
        scanMaxRangeMirror = scanMaxRangeM
        if mode != .lidarAR {
            setMode(.lidarAR, keepScanning: true)
            return
        }
        begin3DPointCapture()
    }

    private func begin3DPointCapture() {
        scanMaxRangeMirror = scanMaxRangeM
        exportedScanURL = nil
        pointCloudStore.clear()
        scannedPointCount = 0
        pointCloudStore.setRecording(true)
        isScanning3D = true
        scanStatusText = "Scanning 3D points... Move steadily around object"
    }

    func stop3DObjectScan() {
        pointCloudStore.setRecording(false)
        isScanning3D = false
        scannedPointCount = pointCloudStore.currentCount()
        if scannedPointCount > 0 {
            scanStatusText = "Captured \(scannedPointCount) 3D points. Choose format to export."
        }
    }

    func clear3DScan() {
        stop3DObjectScan()
        pointCloudStore.clear()
        scannedPointCount = 0
        exportedScanURL = nil
        scanStatusText = "Point cloud buffer cleared"
    }

    func exportPointCloud(format: PointCloudExportFormat) {
        let pts = pointCloudStore.snapshot()
        guard !pts.isEmpty else {
            scanStatusText = "No points captured yet. Run a 3D scan first."
            return
        }
        selectedExportFormat = format
        scanStatusText = "Exporting \(pts.count) points to .\(format.fileExtension)..."

        Task.detached(priority: .userInitiated) {
            let stamp = Int(Date().timeIntervalSince1970)
            let dir = LocalLogLibraryManager.logsDirectoryURL()
            let fileURL = dir.appendingPathComponent("lidar_scan_\(stamp).\(format.fileExtension)")

            var out = String()
            out.reserveCapacity(pts.count * 44)

            switch format {
            case .ply:
                out += "ply\n"
                out += "format ascii 1.0\n"
                out += "comment Generated by iPhone Sensor Hub LiDAR Scanner\n"
                out += "element vertex \(pts.count)\n"
                out += "property float x\nproperty float y\nproperty float z\n"
                out += "property uchar red\nproperty uchar green\nproperty uchar blue\n"
                out += "end_header\n"
                for p in pts {
                    out += String(format: "%.4f %.4f %.4f %d %d %d\n", p.x, p.y, p.z, p.r, p.g, p.b)
                }
            case .xyz:
                for p in pts {
                    out += String(format: "%.4f %.4f %.4f\n", p.x, p.y, p.z)
                }
            case .asc:
                for p in pts {
                    out += String(format: "%.4f %.4f %.4f %d %d %d\n", p.x, p.y, p.z, p.r, p.g, p.b)
                }
            case .pts:
                out += "\(pts.count)\n"
                for p in pts {
                    // Leica PTS format: X Y Z Intensity R G B
                    out += String(format: "%.4f %.4f %.4f 255 %d %d %d\n", p.x, p.y, p.z, p.r, p.g, p.b)
                }
            }

            do {
                try out.write(to: fileURL, atomically: true, encoding: .utf8)
                await MainActor.run {
                    self.exportedScanURL = fileURL
                    self.scanStatusText = "Exported \(pts.count) pts -> \(fileURL.lastPathComponent)"
                }
            } catch {
                await MainActor.run {
                    self.scanStatusText = "Export failed: \(error.localizedDescription)"
                }
            }
        }
    }

    private func startLiDARSession(generation gen: Int) {
        guard ARWorldTrackingConfiguration.supportsFrameSemantics(.sceneDepth) else {
            statusText = "LiDAR Scanner unavailable (Requires iPhone Pro)"
            mode = .off
            sharedContext?.releaseResources(ownerID: "core.opticalDepth")
            return
        }
        // Wait for any previous AVCaptureSession stop queued on SharedCameraQueue to finish before starting ARKit.
        SharedCameraQueue.queue.async { [weak self] in
            Task { @MainActor [weak self] in
                guard let self, self.pipelineGeneration == gen, self.mode == .lidarAR else { return }
                let session = ARSession()
                session.delegate = self
                let config = ARWorldTrackingConfiguration()
                config.frameSemantics = ARWorldTrackingConfiguration.supportsFrameSemantics(.smoothedSceneDepth)
                    ? .smoothedSceneDepth
                    : .sceneDepth
                config.isLightEstimationEnabled = true
                session.run(config, options: [.resetTracking])
                self.arSession = session
                self.statusText = "Streaming Float32 LiDAR Depth & 3D Point Engine"
            }
        }
    }

    private func startTrueDepthFaceSession(generation gen: Int) {
        guard ARFaceTrackingConfiguration.isSupported else {
            statusText = "TrueDepth Face Tracking unavailable"
            mode = .off
            sharedContext?.releaseResources(ownerID: "core.opticalDepth")
            return
        }
        SharedCameraQueue.queue.async { [weak self] in
            Task { @MainActor [weak self] in
                guard let self, self.pipelineGeneration == gen, self.mode == .trueDepthFace else { return }
                let session = ARSession()
                session.delegate = self
                let config = ARFaceTrackingConfiguration()
                config.isLightEstimationEnabled = true
                session.run(config, options: [.resetTracking])
                self.arSession = session
                self.statusText = "Tracking Front TrueDepth Face & Gaze (Mirror-Corrected)"
            }
        }
    }

    private func startSingleLensMeter(generation gen: Int) {
        statusText = "Live Light Meter (Rear Main 48MP Photometry)"
        activateSweepLens(at: 0, generation: gen)
        sampleTimer = Timer.scheduledTimer(withTimeInterval: 0.20, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, self.pipelineGeneration == gen, self.mode == .lightMeter else { return }
                self.sampleActiveDevices()
            }
        }
    }

    private func startPhotometerSweep(generation gen: Int) {
        statusText = "Sweeping all 4 lenses (1.3s per lens)..."
        sweepIndex = 0
        activateSweepLens(at: 0, generation: gen)
        sweepTimer = Timer.scheduledTimer(withTimeInterval: 1.3, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, self.pipelineGeneration == gen, self.mode == .photometerSweep else { return }
                self.sweepIndex = (self.sweepIndex + 1) % self.sweepDefinitions.count
                self.activateSweepLens(at: self.sweepIndex, generation: gen)
            }
        }
        sampleTimer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, self.pipelineGeneration == gen, self.mode == .photometerSweep else { return }
                self.sampleActiveDevices()
            }
        }
    }

    private func activateSweepLens(at index: Int, generation gen: Int) {
        let def = sweepDefinitions[index]
        guard let device = AVCaptureDevice.default(def.type, for: .video, position: def.pos) else {
            activeSweepLensName = "\(def.label) (N/A)"
            return
        }
        activeSweepLensName = def.label
        activeDevices = [(def.id, def.label, def.posLabel, device)]

        let oldSession = captureSession
        let newSession = AVCaptureSession()
        captureSession = newSession

        SharedCameraQueue.queue.async { [weak self] in
            if let oldSession, oldSession.isRunning { oldSession.stopRunning() }
            newSession.beginConfiguration()
            newSession.sessionPreset = .low
            if let input = try? AVCaptureDeviceInput(device: device), newSession.canAddInput(input) {
                newSession.addInput(input)
            }
            let output = AVCaptureVideoDataOutput()
            if newSession.canAddOutput(output) { newSession.addOutput(output) }
            newSession.commitConfiguration()
            Task { @MainActor [weak self] in
                guard let self, self.pipelineGeneration == gen, self.captureSession === newSession else { return }
                SharedCameraQueue.queue.async {
                    newSession.startRunning()
                }
            }
        }
    }

    private func startDualMultiCam(generation gen: Int) {
        guard AVCaptureMultiCamSession.isMultiCamSupported else {
            statusText = "MultiCam unavailable — switching to 4-Lens Sweep"
            setMode(.photometerSweep)
            return
        }
        guard let backDevice = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
              let frontDevice = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front) else {
            statusText = "Dual cameras unavailable"
            mode = .off
            sharedContext?.releaseResources(ownerID: "core.opticalDepth")
            return
        }

        statusText = "Live Dual MultiCam (Rear Main + Front TrueDepth)"
        activeSweepLensName = "Main + Front Simultaneous"
        activeDevices = [
            ("back-wide", "Main 48MP", "REAR", backDevice),
            ("front-true", "TrueDepth", "FRONT", frontDevice)
        ]

        let multiSession = AVCaptureMultiCamSession()
        captureSession = multiSession

        SharedCameraQueue.queue.async { [weak self] in
            multiSession.beginConfiguration()
            for dev in [backDevice, frontDevice] {
                if let input = try? AVCaptureDeviceInput(device: dev), multiSession.canAddInput(input) {
                    multiSession.addInputWithNoConnections(input)
                    let out = AVCaptureVideoDataOutput()
                    if multiSession.canAddOutput(out) {
                        multiSession.addOutputWithNoConnections(out)
                        if let port = input.ports(for: .video, sourceDeviceType: dev.deviceType, sourceDevicePosition: dev.position).first {
                            let conn = AVCaptureConnection(inputPorts: [port], output: out)
                            if multiSession.canAddConnection(conn) { multiSession.addConnection(conn) }
                        }
                    }
                }
            }
            multiSession.commitConfiguration()
            Task { @MainActor [weak self] in
                guard let self, self.pipelineGeneration == gen, self.captureSession === multiSession else { return }
                SharedCameraQueue.queue.async {
                    multiSession.startRunning()
                }
            }
        }

        sampleTimer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, self.pipelineGeneration == gen, self.mode == .multiCamDual else { return }
                self.sampleActiveDevices()
            }
        }
    }

    private func sampleActiveDevices() {
        for item in activeDevices {
            let dev = item.device
            let duration = CMTimeGetSeconds(dev.exposureDuration)
            guard duration > 0, dev.iso > 0, dev.lensAperture > 0 else { continue }

            let nSq = Double(dev.lensAperture * dev.lensAperture)
            let ev100 = Darwin.log2(nSq / duration) - Darwin.log2(Double(dev.iso) / 100.0)
            let lux = 2.5 * Darwin.pow(2.0, ev100)

            let rawGains = dev.deviceWhiteBalanceGains
            let maxG = dev.maxWhiteBalanceGain
            let safeGains = AVCaptureDevice.WhiteBalanceGains(
                redGain: Swift.max(1.0, Swift.min(rawGains.redGain, maxG)),
                greenGain: Swift.max(1.0, Swift.min(rawGains.greenGain, maxG)),
                blueGain: Swift.max(1.0, Swift.min(rawGains.blueGain, maxG))
            )
            let tempTint = dev.temperatureAndTintValues(for: safeGains)
            let safeKelvin = Swift.max(Double(tempTint.temperature), 1000.0)
            let mireds = 1_000_000.0 / safeKelvin
            let footCandles = lux / 10.7639

            lensReadings[item.id] = CameraPhotometerReading(
                id: item.id,
                label: item.label,
                positionLabel: item.posLabel,
                lux: lux,
                footCandles: footCandles,
                ev100: ev100,
                iso: dev.iso,
                shutterSeconds: duration,
                aperture: dev.lensAperture,
                kelvin: tempTint.temperature,
                tint: tempTint.tint,
                mireds: mireds,
                redGain: safeGains.redGain,
                greenGain: safeGains.greenGain,
                blueGain: safeGains.blueGain,
                focusPosition: dev.lensPosition,
                updatedAt: Date()
            )
        }
    }

    nonisolated func session(_ session: ARSession, didFailWithError error: Error) {
        let msg = error.localizedDescription
        Task { @MainActor [weak self] in
            guard let self, self.arSession === session else { return }
            self.statusText = "AR Session Error: \(msg)"
            self.stopAllPipelines()
            self.mode = .off
            self.sharedContext?.releaseResources(ownerID: "core.opticalDepth")
        }
    }

    nonisolated func session(_ session: ARSession, didUpdate frame: ARFrame) {
        // Accumulate 3D LiDAR point cloud using user-selected max range
        if let newCount = pointCloudStore.ingestFrame(frame, maxRangeM: Swift.max(0.5, scanMaxRangeMirror)) {
            Task { @MainActor [weak self] in
                guard let self, self.arSession === session else { return }
                self.scannedPointCount = newCount
            }
        }

        guard depthThrottle.shouldRender(minInterval: 1.0 / 15.0) else { return }

        let lumens = frame.lightEstimate.map { Double($0.ambientIntensity) }
        let kelvin = frame.lightEstimate.map { Double($0.ambientColorTemperature) }

        if let faceAnchor = frame.anchors.compactMap({ $0 as? ARFaceAnchor }).first {
            let camPos = simd_make_float3(frame.camera.transform.columns.3)
            let facePos = simd_make_float3(faceAnchor.transform.columns.3)
            let distMM = simd_distance(camPos, facePos) * 1000.0
            let rawGaze = faceAnchor.lookAtPoint
            let gaze = SIMD3<Float>(-rawGaze.x, rawGaze.y, rawGaze.z)

            let trackedShapes: [(ARFaceAnchor.BlendShapeLocation, String)] = [
                (.eyeBlinkRight, "Left Eye Blink"),
                (.eyeBlinkLeft, "Right Eye Blink"),
                (.eyeSquintRight, "Left Squint"),
                (.eyeSquintLeft, "Right Squint"),
                (.jawOpen, "Jaw Open"),
                (.mouthSmileRight, "Smile")
            ]
            let metrics: [BlendshapeMetric] = trackedShapes.map { loc, title in
                BlendshapeMetric(id: loc.rawValue, label: title, value: faceAnchor.blendShapes[loc]?.floatValue ?? 0)
            }

            Task { @MainActor [weak self] in
                guard let self, self.arSession === session, self.mode == .trueDepthFace else { return }
                self.faceDetected = true
                self.faceDistanceMM = distMM
                self.gazeVector = gaze
                self.blendshapes = metrics
                self.arAmbientLumens = lumens
                self.arColorTempKelvin = kelvin
            }
            return
        }

        if let depthData = frame.smoothedSceneDepth ?? frame.sceneDepth {
            let rendered = Self.renderDepthHeatmap(pixelBuffer: depthData.depthMap)
            Task { @MainActor [weak self] in
                guard let self, self.arSession === session, self.mode == .lidarAR else { return }
                self.depthBitmap = rendered.image
                self.centerDistanceM = rendered.centerM
                self.minDistanceM = rendered.minM
                self.maxDistanceM = rendered.maxM
                self.arAmbientLumens = lumens
                self.arColorTempKelvin = kelvin
            }
        } else {
            Task { @MainActor [weak self] in
                guard let self, self.arSession === session else { return }
                if self.mode == .trueDepthFace { self.faceDetected = false }
                self.arAmbientLumens = lumens
                self.arColorTempKelvin = kelvin
            }
        }
    }

    nonisolated private static func renderDepthHeatmap(pixelBuffer: CVPixelBuffer) -> (image: UIImage?, centerM: Float?, minM: Float?, maxM: Float?) {
        CVPixelBufferLockBaseAddress(pixelBuffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(pixelBuffer, .readOnly) }

        let width = CVPixelBufferGetWidth(pixelBuffer)
        let height = CVPixelBufferGetHeight(pixelBuffer)
        let bytesPerRow = CVPixelBufferGetBytesPerRow(pixelBuffer)
        guard let base = CVPixelBufferGetBaseAddress(pixelBuffer) else {
            return (nil, nil, nil, nil)
        }

        let floatStride = bytesPerRow / MemoryLayout<Float32>.size
        let ptr = base.assumingMemoryBound(to: Float32.self)

        var minD: Float = 99.0
        var maxD: Float = 0.0
        let centerVal = ptr[(height / 2) * floatStride + (width / 2)]

        var rgba = [UInt8](repeating: 255, count: width * height * 4)
        for y in 0..<height {
            let rowStart = y * floatStride
            for x in 0..<width {
                let d = ptr[rowStart + x]
                if d.isFinite && d > 0.05 && d < 12.0 {
                    if d < minD { minD = d }
                    if d > maxD { maxD = d }
                }
                let norm = Swift.max(0.0, Swift.min(1.0, (d - 0.25) / 4.25))
                let (r, g, b) = scientificViridisColor(t: 1.0 - norm)
                let outIdx = (y * width + x) * 4
                rgba[outIdx] = r
                rgba[outIdx + 1] = g
                rgba[outIdx + 2] = b
                rgba[outIdx + 3] = 255
            }
        }

        let colorSpace = CGColorSpaceCreateDeviceRGB()
        let bitmapInfo = CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue)
        guard let provider = CGDataProvider(data: Data(rgba) as CFData),
              let cgImage = CGImage(
                width: width,
                height: height,
                bitsPerComponent: 8,
                bitsPerPixel: 32,
                bytesPerRow: width * 4,
                space: colorSpace,
                bitmapInfo: bitmapInfo,
                provider: provider,
                decode: nil,
                shouldInterpolate: true,
                intent: .defaultIntent
              ) else {
            return (nil, centerVal.isFinite ? centerVal : nil, nil, nil)
        }

        let uiImage = UIImage(cgImage: cgImage, scale: 1.0, orientation: .right)
        return (
            uiImage,
            centerVal.isFinite ? centerVal : nil,
            minD < 90.0 ? minD : nil,
            maxD > 0.0 ? maxD : nil
        )
    }

    nonisolated private static func scientificViridisColor(t: Float) -> (UInt8, UInt8, UInt8) {
        // Perceptually uniform scientific heatmap (deep navy -> teal -> emerald -> amber)
        let v = Swift.max(0.0, Swift.min(1.0, t))
        let r: Float
        let g: Float
        let b: Float
        if v < 0.33 {
            let k = v / 0.33
            r = 0.08 + 0.02 * k
            g = 0.14 + 0.36 * k
            b = 0.34 + 0.22 * k
        } else if v < 0.66 {
            let k = (v - 0.33) / 0.33
            r = 0.10 + 0.35 * k
            g = 0.50 + 0.28 * k
            b = 0.56 - 0.24 * k
        } else {
            let k = (v - 0.66) / 0.34
            r = 0.45 + 0.52 * k
            g = 0.78 - 0.04 * k
            b = 0.32 - 0.22 * k
        }
        return (UInt8(r * 255.0), UInt8(g * 255.0), UInt8(b * 255.0))
    }
}

// MARK: - 4B. Manual Camera & Photonic Engine Long Exposure Manager

enum ManualCameraLens: String, CaseIterable, Identifiable {
    case mainWide = "Main 48MP"
    case ultraWide = "Ultra Wide"
    case telephoto = "Telephoto"
    case frontTrueDepth = "Front"

    var id: String { rawValue }

    var deviceType: AVCaptureDevice.DeviceType {
        switch self {
        case .mainWide:       return .builtInWideAngleCamera
        case .ultraWide:      return .builtInUltraWideCamera
        case .telephoto:      return .builtInTelephotoCamera
        case .frontTrueDepth: return .builtInWideAngleCamera
        }
    }

    var position: AVCaptureDevice.Position {
        self == .frontTrueDepth ? .front : .back
    }
}

enum ManualFlashSetting: String, CaseIterable, Identifiable {
    case off = "Off"
    case auto = "Auto"
    case on = "On"

    var id: String { rawValue }
    var avMode: AVCaptureDevice.FlashMode {
        switch self {
        case .off:  return .off
        case .auto: return .auto
        case .on:   return .on
        }
    }
}

@MainActor
final class ManualCameraManager: NSObject, ObservableObject, AVCapturePhotoCaptureDelegate {
    @Published var isSessionRunning: Bool = false
    @Published var selectedLens: ManualCameraLens = .mainWide
    @Published var physicalAperture: Float = 1.78
    @Published var targetVirtualFStop: Double = 2.8

    @Published var manualExposureEnabled: Bool = false
    @Published var isoValue: Float = 100
    @Published var minISO: Float = 32
    @Published var maxISO: Float = 3200
    @Published var shutterSeconds: Double = 1.0 / 60.0
    @Published var minShutterSeconds: Double = 1.0 / 8000.0
    @Published var maxShutterSeconds: Double = 1.0

    @Published var photonicEngineEnabled: Bool = true
    @Published var longExposureStackEnabled: Bool = false
    @Published var longExposureTotalSeconds: Double = 4.0
    @Published var hdrEnabled: Bool = true
    @Published var appleLogEnabled: Bool = false
    @Published var appleLogSupported: Bool = false
    @Published var autoStabilizationEnabled: Bool = true
    @Published var geotaggingEnabled: Bool = true
    @Published var flashMode: ManualFlashSetting = .off

    @Published var isCapturing: Bool = false
    @Published var captureProgress: Double = 0.0
    @Published var statusText: String = "Manual Camera Standby"
    @Published var lastCapturedImage: UIImage? = nil

    let captureSession = AVCaptureSession()
    private var photoOutput = AVCapturePhotoOutput()
    private var currentDevice: AVCaptureDevice?
    private var sessionGeneration: Int = 0
    private var isWantingActive: Bool = false
    private var pendingLocation: CLLocation? = nil
    private var stackFrames: [CIImage] = []
    private var stackRemainingCount: Int = 0
    private var stackTotalCount: Int = 0
    private let ciContext = CIContext()
    weak var sharedContext: SharedSensorContext?

    func startCamera() {
        sessionGeneration &+= 1
        let gen = sessionGeneration
        isWantingActive = true
        sharedContext?.acquireResources([.camera], ownerID: "core.manualCamera", label: "Manual Camera") { [weak self] in
            self?.stopCamera()
        }
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            configureSession(for: selectedLens, generation: gen)
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { granted in
                Task { @MainActor [weak self] in
                    guard let self, self.sessionGeneration == gen, self.isWantingActive else { return }
                    if granted {
                        self.configureSession(for: self.selectedLens, generation: gen)
                    } else {
                        self.statusText = "Camera permission denied"
                        self.isWantingActive = false
                        self.sharedContext?.releaseResources(ownerID: "core.manualCamera")
                    }
                }
            }
        default:
            statusText = "Enable Camera access in Settings"
            isWantingActive = false
            sharedContext?.releaseResources(ownerID: "core.manualCamera")
        }
    }

    func stopCamera() {
        sessionGeneration &+= 1
        isWantingActive = false
        isCapturing = false
        stackFrames.removeAll()
        stackRemainingCount = 0
        stackTotalCount = 0
        let sess = captureSession
        SharedCameraQueue.queue.async {
            if sess.isRunning { sess.stopRunning() }
        }
        isSessionRunning = false
        statusText = "Manual Camera Standby"
        sharedContext?.releaseResources(ownerID: "core.manualCamera")
    }

    func selectLens(_ lens: ManualCameraLens) {
        selectedLens = lens
        if isSessionRunning || isWantingActive {
            sessionGeneration &+= 1
            configureSession(for: lens, generation: sessionGeneration)
        }
    }

    private func configureSession(for lens: ManualCameraLens, generation gen: Int) {
        let sess = captureSession
        let pOut = photoOutput
        let wantHDR = hdrEnabled
        let wantLog = appleLogEnabled
        let wantStab = autoStabilizationEnabled

        SharedCameraQueue.queue.async { [weak self] in
            guard let device = AVCaptureDevice.default(lens.deviceType, for: .video, position: lens.position) else {
                Task { @MainActor [weak self] in
                    guard let self, self.sessionGeneration == gen else { return }
                    self.statusText = "\(lens.rawValue) unavailable on this device"
                }
                return
            }

            sess.beginConfiguration()
            sess.sessionPreset = .photo
            for existing in sess.inputs { sess.removeInput(existing) }
            var addedInput = false
            if let input = try? AVCaptureDeviceInput(device: device), sess.canAddInput(input) {
                sess.addInput(input)
                addedInput = true
            }
            if !sess.outputs.contains(pOut), sess.canAddOutput(pOut) {
                sess.addOutput(pOut)
            }
            pOut.maxPhotoQualityPrioritization = .quality

            let logAvailable: Bool
            if #available(iOS 17.0, *) {
                logAvailable = device.activeFormat.supportedColorSpaces.contains(.appleLog)
            } else {
                logAvailable = false
            }

            if (try? device.lockForConfiguration()) != nil {
                if device.activeFormat.isVideoHDRSupported {
                    device.automaticallyAdjustsVideoHDREnabled = false
                    device.isVideoHDREnabled = wantHDR
                }
                if #available(iOS 17.0, *), wantLog, logAvailable {
                    device.activeColorSpace = .appleLog
                } else if device.activeFormat.supportedColorSpaces.contains(.P3_D65) {
                    device.activeColorSpace = .P3_D65
                }
                device.unlockForConfiguration()
            }

            if let conn = pOut.connection(with: .video), conn.isVideoStabilizationSupported {
                conn.preferredVideoStabilizationMode = wantStab ? .auto : .off
            }

            sess.commitConfiguration()
            guard addedInput else {
                Task { @MainActor [weak self] in
                    guard let self, self.sessionGeneration == gen else { return }
                    self.statusText = "Failed to bind \(lens.rawValue) input"
                    self.stopCamera()
                }
                return
            }

            let fStop = device.lensAperture
            let minI = device.activeFormat.minISO
            let maxI = device.activeFormat.maxISO
            let minD = Swift.max(1.0 / 8000.0, CMTimeGetSeconds(device.activeFormat.minExposureDuration))
            let maxD = Swift.min(1.0, CMTimeGetSeconds(device.activeFormat.maxExposureDuration))

            Task { @MainActor [weak self] in
                guard let self, self.sessionGeneration == gen, self.isWantingActive else {
                    SharedCameraQueue.queue.async {
                        if sess.isRunning { sess.stopRunning() }
                    }
                    return
                }
                SharedCameraQueue.queue.async {
                    if !sess.isRunning { sess.startRunning() }
                }
                self.currentDevice = device
                self.physicalAperture = fStop
                self.minISO = minI
                self.maxISO = maxI
                self.isoValue = Swift.max(minI, Swift.min(maxI, self.isoValue))
                self.minShutterSeconds = minD
                self.maxShutterSeconds = maxD
                self.shutterSeconds = Swift.max(minD, Swift.min(maxD, self.shutterSeconds))
                self.appleLogSupported = logAvailable
                self.isSessionRunning = true
                self.statusText = String(format: "%@ Active | Fixed f/%.2f | %@", lens.rawValue, fStop, logAvailable ? "Apple Log Ready" : "P3 Wide Color")
                self.applyExposureSettings()
            }
        }
    }

    func applyExposureSettings() {
        guard let device = currentDevice else { return }
        let manual = manualExposureEnabled
        let targetISO = Swift.max(minISO, Swift.min(maxISO, isoValue))
        let targetSec = Swift.max(minShutterSeconds, Swift.min(maxShutterSeconds, shutterSeconds))
        let wantHDR = hdrEnabled
        let wantLog = appleLogEnabled
        let wantStab = autoStabilizationEnabled
        let pOut = photoOutput

        SharedCameraQueue.queue.async {
            do {
                try device.lockForConfiguration()
                defer { device.unlockForConfiguration() }
                if manual {
                    let cmDur = CMTimeMakeWithSeconds(targetSec, preferredTimescale: 1_000_000)
                    device.setExposureModeCustom(duration: cmDur, iso: targetISO)
                } else if device.isExposureModeSupported(.continuousAutoExposure) {
                    device.exposureMode = .continuousAutoExposure
                }

                if device.activeFormat.isVideoHDRSupported {
                    device.automaticallyAdjustsVideoHDREnabled = false
                    device.isVideoHDREnabled = wantHDR
                }
                if #available(iOS 17.0, *) {
                    if wantLog && device.activeFormat.supportedColorSpaces.contains(.appleLog) {
                        device.activeColorSpace = .appleLog
                    } else if device.activeFormat.supportedColorSpaces.contains(.P3_D65) {
                        device.activeColorSpace = .P3_D65
                    }
                }
                if let conn = pOut.connection(with: .video), conn.isVideoStabilizationSupported {
                    conn.preferredVideoStabilizationMode = wantStab ? .auto : .off
                }
            } catch {
                Task { @MainActor [weak self] in
                    self?.statusText = "Config error: \(error.localizedDescription)"
                }
            }
        }
    }

    func capturePhoto(currentLocation: CLLocation?) {
        guard isSessionRunning, !isCapturing else { return }
        isCapturing = true
        pendingLocation = geotaggingEnabled ? currentLocation : nil
        stackFrames.removeAll()

        if longExposureStackEnabled {
            let perFrame = Swift.max(0.25, Swift.min(maxShutterSeconds, manualExposureEnabled ? shutterSeconds : 0.5))
            let frames = Swift.max(2, Swift.min(20, Int((longExposureTotalSeconds / perFrame).rounded())))
            stackTotalCount = frames
            stackRemainingCount = frames
            captureProgress = 0.0
            statusText = "Photonic Long Exposure: blending \(frames) frames (\(String(format: "%.1fs", longExposureTotalSeconds)))..."
            fireSingleShot()
        } else {
            stackTotalCount = 1
            stackRemainingCount = 1
            captureProgress = 0.25
            statusText = photonicEngineEnabled ? "Capturing via Photonic Engine (.quality)..." : "Capturing fast frame..."
            fireSingleShot()
        }
    }

    private func fireSingleShot() {
        let settings = AVCapturePhotoSettings()
        settings.photoQualityPrioritization = (photonicEngineEnabled || autoStabilizationEnabled) ? .quality : .speed
        if let dev = currentDevice, dev.hasFlash, photoOutput.supportedFlashModes.contains(flashMode.avMode) {
            settings.flashMode = flashMode.avMode
        }
        photoOutput.capturePhoto(with: settings, delegate: self)
    }

    nonisolated func photoOutput(_ output: AVCapturePhotoOutput, didFinishProcessingPhoto photo: AVCapturePhoto, error: Error?) {
        if let error {
            Task { @MainActor [weak self] in
                self?.isCapturing = false
                self?.statusText = "Capture failed: \(error.localizedDescription)"
            }
            return
        }
        guard let rawData = photo.fileDataRepresentation() else {
            Task { @MainActor [weak self] in
                self?.isCapturing = false
                self?.statusText = "No photo data returned"
            }
            return
        }

        Task { @MainActor [weak self] in
            guard let self else { return }
            if self.stackTotalCount > 1 {
                if let ci = CIImage(data: rawData) {
                    self.stackFrames.append(ci)
                }
                self.stackRemainingCount -= 1
                self.captureProgress = Double(self.stackFrames.count) / Double(self.stackTotalCount)
                if self.stackRemainingCount > 0 {
                    self.fireSingleShot()
                } else {
                    self.finishLongExposureStack()
                }
            } else {
                let finalData = self.geotaggingEnabled ? (self.injectGPSMetadata(into: rawData, location: self.pendingLocation) ?? rawData) : rawData
                self.lastCapturedImage = UIImage(data: finalData)
                self.saveToPhotoLibrary(data: finalData)
            }
        }
    }

    private func finishLongExposureStack() {
        guard let first = stackFrames.first else {
            isCapturing = false
            statusText = "Long exposure stack empty"
            return
        }
        // Progressive computational average blend (Photonic Long Exposure)
        var blended = first
        for idx in 1..<stackFrames.count {
            let weight = 1.0 / Double(idx + 1)
            if let filter = CIFilter(name: "CIDissolveTransition") {
                filter.setValue(blended, forKey: kCIInputImageKey)
                filter.setValue(stackFrames[idx], forKey: kCIInputTargetImageKey)
                filter.setValue(weight, forKey: kCIInputTimeKey)
                if let out = filter.outputImage { blended = out }
            }
        }
        if let cg = ciContext.createCGImage(blended, from: first.extent) {
            let uiOrient: UIImage.Orientation = (selectedLens == .frontTrueDepth) ? .leftMirrored : .right
            let ui = UIImage(cgImage: cg, scale: 1.0, orientation: uiOrient)
            lastCapturedImage = ui
            if let jpeg = ui.jpegData(compressionQuality: 0.94) {
                let finalData = geotaggingEnabled ? (injectGPSMetadata(into: jpeg, location: pendingLocation) ?? jpeg) : jpeg
                saveToPhotoLibrary(data: finalData)
            } else {
                isCapturing = false
                statusText = "Blended long exposure ready"
            }
        } else {
            isCapturing = false
            statusText = "Could not render long exposure stack"
        }
        stackFrames.removeAll()
    }

    private func injectGPSMetadata(into data: Data, location: CLLocation?) -> Data? {
        guard let location,
              let source = CGImageSourceCreateWithData(data as CFData, nil),
              let uti = CGImageSourceGetType(source) else { return nil }
        let mutable = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(mutable, uti, 1, nil) else { return nil }

        let lat = location.coordinate.latitude
        let lon = location.coordinate.longitude
        let gpsDict: [CFString: Any] = [
            kCGImagePropertyGPSLatitude: abs(lat),
            kCGImagePropertyGPSLatitudeRef: lat >= 0 ? "N" : "S",
            kCGImagePropertyGPSLongitude: abs(lon),
            kCGImagePropertyGPSLongitudeRef: lon >= 0 ? "E" : "W",
            kCGImagePropertyGPSAltitude: abs(location.altitude),
            kCGImagePropertyGPSAltitudeRef: location.altitude >= 0 ? 0 : 1
        ]
        let props: [CFString: Any] = [kCGImagePropertyGPSDictionary: gpsDict]
        CGImageDestinationAddImageFromSource(dest, source, 0, props as CFDictionary)
        guard CGImageDestinationFinalize(dest) else { return nil }
        return mutable as Data
    }

    private func saveToPhotoLibrary(data: Data) {
        PHPhotoLibrary.requestAuthorization(for: .addOnly) { status in
            if status == .authorized || status == .limited {
                PHPhotoLibrary.shared().performChanges({
                    let req = PHAssetCreationRequest.forAsset()
                    req.addResource(with: .photo, data: data, options: nil)
                }) { success, err in
                    Task { @MainActor [weak self] in
                        self?.isCapturing = false
                        self?.captureProgress = 1.0
                        if success {
                            self?.statusText = "Saved photo to Library\(self?.geotaggingEnabled == true ? " (GPS Geotagged)" : "")"
                        } else {
                            self?.statusText = "Captured (Photos save error: \(err?.localizedDescription ?? "denied"))"
                        }
                    }
                }
            } else {
                Task { @MainActor [weak self] in
                    self?.isCapturing = false
                    self?.statusText = "Captured in preview (Grant Photos Add permission to save)"
                }
            }
        }
    }
}

// MARK: - 5. 9-Axis IMU, Level Calibration, Activity, Orientation, Shake, EMF & Barometer

extension Notification.Name {
    static let deviceDidShake = Notification.Name("com.sensorhub.deviceDidShake")
}

extension UIWindow {
    open override func motionEnded(_ motion: UIEvent.EventSubtype, with event: UIEvent?) {
        if motion == .motionShake {
            NotificationCenter.default.post(name: .deviceDidShake, object: nil)
        }
        super.motionEnded(motion, with: event)
    }
}

@MainActor
final class MotionSensorManager: ObservableObject {
    @Published var isActive: Bool = true
    @Published var accelX: Double = 0; @Published var accelY: Double = 0; @Published var accelZ: Double = 0
    @Published var totalG: Double = 1.0
    @Published var userVibrationG: Double = 0.0
    @Published var gyroX: Double = 0; @Published var gyroY: Double = 0; @Published var gyroZ: Double = 0
    @Published var rollDeg: Double = 0; @Published var pitchDeg: Double = 0; @Published var yawDeg: Double = 0
    @Published var magX: Double = 0; @Published var magY: Double = 0; @Published var magZ: Double = 0
    @Published var magMagnitudeUT: Double = 0

    // Dual-Axis Spirit Level Zero-Calibration
    @Published var levelZeroPitchDeg: Double = 0.0
    @Published var levelZeroRollDeg: Double = 0.0

    @Published var pressureKPa: Double? = nil
    @Published var relativeAltitudeM: Double? = nil
    @Published var absoluteAltitudeM: Double? = nil
    @Published var stepCount: Int? = nil
    @Published var distanceMeters: Double? = nil
    @Published var currentCadence: Double? = nil

    // Activity Recognition (CMMotionActivityManager), Device Orientation & Shake Events
    @Published var activityLabel: String = "--"
    @Published var activityConfidence: String = "--"
    @Published var activitySummary: String = "Waiting for motion activity..."
    @Published var deviceOrientationText: String = "Unknown"
    @Published var shakeCount: Int = 0
    @Published var lastShakeTime: Date? = nil

    @Published var seismographHistory: [Double] = Array(repeating: 0, count: 60)
    @Published var magHistory: [Double] = Array(repeating: 0, count: 60)
    @Published var pressureHistory: [Double] = []

    @Published var attitudeMatrix: CMRotationMatrix? = nil

    @Published var isLoggingIMU: Bool = false
    @Published var imuLogCount: Int = 0
    @Published var lastIMULogMessage: String? = nil

    var onVibrationSample: ((Double) -> Void)? = nil

    // Single-owner fan-out callbacks so plugins never instantiate duplicate CMMotionManager / CMAltimeter / CMPedometer.
    private var rateRequests: [String: Double] = [:]
    private var deviceMotionSubscribers: [String: (CMDeviceMotion) -> Void] = [:]
    private nonisolated let rawLock = NSLock()
    private nonisolated(unsafe) var rawAccelSubscribers: [String: (Double, Double, Double, TimeInterval) -> Void] = [:]
    private var altimeterSubscribers: [String: @MainActor (Double, Double, TimeInterval) -> Void] = [:]
    private var pedometerSubscribers: [String: @MainActor (Int, Double?, Double?, Date) -> Void] = [:]
    private var lastHistoryAppendTime: TimeInterval = 0
    private var lastUITickTime: TimeInterval = 0
    private var isRawAccelRunning: Bool = false

    func requestRate(_ hz: Double, ownerID: String) {
        rateRequests[ownerID] = hz
        applyEffectiveRate()
    }

    func releaseRate(ownerID: String) {
        rateRequests.removeValue(forKey: ownerID)
        applyEffectiveRate()
    }

    var effectiveDeviceMotionHz: Double {
        Swift.max(20.0, rateRequests.values.max() ?? 20.0)
    }

    private func applyEffectiveRate() {
        let hz = effectiveDeviceMotionHz
        motionManager.deviceMotionUpdateInterval = 1.0 / hz
        motionManager.accelerometerUpdateInterval = 1.0 / Swift.max(100.0, hz)
    }

    func subscribeDeviceMotion(ownerID: String, handler: @escaping (CMDeviceMotion) -> Void) {
        deviceMotionSubscribers[ownerID] = handler
    }

    func unsubscribeDeviceMotion(ownerID: String) {
        deviceMotionSubscribers.removeValue(forKey: ownerID)
    }

    nonisolated func subscribeRawAccel(ownerID: String, handler: @escaping (Double, Double, Double, TimeInterval) -> Void) {
        rawLock.lock()
        rawAccelSubscribers[ownerID] = handler
        let count = rawAccelSubscribers.count
        rawLock.unlock()
        if count > 0 {
            Task { @MainActor [weak self] in
                self?.startRawAccelIfNeeded()
            }
        }
    }

    nonisolated func unsubscribeRawAccel(ownerID: String) {
        rawLock.lock()
        rawAccelSubscribers.removeValue(forKey: ownerID)
        let count = rawAccelSubscribers.count
        rawLock.unlock()
        if count == 0 {
            Task { @MainActor [weak self] in
                self?.stopRawAccelIfIdle()
            }
        }
    }

    func subscribeAltimeter(ownerID: String, handler: @escaping @MainActor (Double, Double, TimeInterval) -> Void) {
        altimeterSubscribers[ownerID] = handler
    }

    func unsubscribeAltimeter(ownerID: String) {
        altimeterSubscribers.removeValue(forKey: ownerID)
    }

    func subscribePedometer(ownerID: String, handler: @escaping @MainActor (Int, Double?, Double?, Date) -> Void) {
        pedometerSubscribers[ownerID] = handler
    }

    func unsubscribePedometer(ownerID: String) {
        pedometerSubscribers.removeValue(forKey: ownerID)
    }

    private func startRawAccelIfNeeded() {
        guard isActive, !isRawAccelRunning, motionManager.isAccelerometerAvailable else { return }
        isRawAccelRunning = true
        motionManager.accelerometerUpdateInterval = 1.0 / 100.0
        motionManager.startAccelerometerUpdates(to: motionQueue) { [weak self] data, _ in
            guard let self, let data else { return }
            self.rawLock.lock()
            let handlers = Array(self.rawAccelSubscribers.values)
            self.rawLock.unlock()
            let a = data.acceleration
            let ts = data.timestamp
            for h in handlers { h(a.x, a.y, a.z, ts) }
        }
    }

    private func stopRawAccelIfIdle() {
        guard isRawAccelRunning else { return }
        rawLock.lock()
        let empty = rawAccelSubscribers.isEmpty
        rawLock.unlock()
        if empty {
            motionManager.stopAccelerometerUpdates()
            isRawAccelRunning = false
        }
    }

    var calibratedPitchDeg: Double { pitchDeg - levelZeroPitchDeg }
    var calibratedRollDeg: Double { rollDeg - levelZeroRollDeg }
    var combinedTiltDeg: Double {
        let p = calibratedPitchDeg
        let r = calibratedRollDeg
        return Darwin.sqrt((p * p) + (r * r))
    }

    func calibrateLevelZero() {
        levelZeroPitchDeg = pitchDeg
        levelZeroRollDeg = rollDeg
        UIImpactFeedbackGenerator(style: .medium).impactOccurred()
    }

    func resetLevelCalibration() {
        levelZeroPitchDeg = 0.0
        levelZeroRollDeg = 0.0
    }

    private let motionManager = CMMotionManager()
    private let altimeter = CMAltimeter()
    private let pedometer = CMPedometer()
    private let activityManager = CMMotionActivityManager()
    private let motionQueue = OperationQueue()
    private var orientationObserver: NSObjectProtocol?
    private var shakeObserver: NSObjectProtocol?
    private var imuLogTimer: Timer?
    private var imuLogStartTime: Date = Date()
    private var imuLogRows: [IMULogRow] = []

    struct IMULogRow: Codable {
        let elapsed_s: Double
        let total_g: Double
        let vibration_g: Double
        let accel_x: Double
        let accel_y: Double
        let accel_z: Double
        let gyro_x: Double
        let gyro_y: Double
        let gyro_z: Double
        let mag_ut: Double
        let pressure_hpa: Double
        let rel_alt_m: Double
    }

    init() {
        motionQueue.maxConcurrentOperationCount = 1
        motionQueue.qualityOfService = .userInitiated
        UIDevice.current.beginGeneratingDeviceOrientationNotifications()
        updateDeviceOrientationText()
        orientationObserver = NotificationCenter.default.addObserver(
            forName: UIDevice.orientationDidChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.updateDeviceOrientationText()
            }
        }
        shakeObserver = NotificationCenter.default.addObserver(
            forName: .deviceDidShake,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, self.isActive else { return }
                self.shakeCount += 1
                self.lastShakeTime = Date()
                UIImpactFeedbackGenerator(style: .rigid).impactOccurred()
            }
        }
        start()
    }

    deinit {
        if let obs = orientationObserver { NotificationCenter.default.removeObserver(obs) }
        if let obs = shakeObserver { NotificationCenter.default.removeObserver(obs) }
    }

    private func updateDeviceOrientationText() {
        switch UIDevice.current.orientation {
        case .portrait:           deviceOrientationText = "Portrait"
        case .portraitUpsideDown: deviceOrientationText = "Upside Down"
        case .landscapeLeft:      deviceOrientationText = "Landscape Left"
        case .landscapeRight:     deviceOrientationText = "Landscape Right"
        case .faceUp:             deviceOrientationText = "Face Up"
        case .faceDown:           deviceOrientationText = "Face Down"
        default:                  break
        }
    }

    func start() {
        isActive = true

        if motionManager.isDeviceMotionAvailable {
            applyEffectiveRate()
            let available = CMMotionManager.availableAttitudeReferenceFrames()
            let frame: CMAttitudeReferenceFrame = available.contains(.xTrueNorthZVertical)
                ? .xTrueNorthZVertical
                : .xMagneticNorthZVertical
            motionManager.startDeviceMotionUpdates(using: frame, to: motionQueue) { [weak self] data, _ in
                guard let data else { return }
                let ts = data.timestamp
                let gx = data.gravity.x + data.userAcceleration.x
                let gy = data.gravity.y + data.userAcceleration.y
                let gz = data.gravity.z + data.userAcceleration.z
                let gMag = Darwin.sqrt((gx * gx) + (gy * gy) + (gz * gz))

                let ux = data.userAcceleration.x
                let uy = data.userAcceleration.y
                let uz = data.userAcceleration.z
                let vibG = Darwin.sqrt((ux * ux) + (uy * uy) + (uz * uz))

                let rx = data.rotationRate.x
                let ry = data.rotationRate.y
                let rz = data.rotationRate.z

                let rDeg = data.attitude.roll * 180.0 / .pi
                let pDeg = data.attitude.pitch * 180.0 / .pi
                let yDeg = data.attitude.yaw * 180.0 / .pi
                let rotMat = data.attitude.rotationMatrix

                let mx = data.magneticField.field.x
                let my = data.magneticField.field.y
                let mz = data.magneticField.field.z
                let mMag = Darwin.sqrt((mx * mx) + (my * my) + (mz * mz))

                Task { @MainActor [weak self] in
                    guard let self, self.isActive else { return }
                    // Forward EVERY sample to high-rate subscribers (Physics Lab, Vehicle G-G)
                    for sub in self.deviceMotionSubscribers.values {
                        sub(data)
                    }
                    // Throttle SwiftUI @Published dashboard updates to ~20 Hz even when IMU runs at 100 Hz
                    if ts - self.lastUITickTime >= 0.048 || self.lastUITickTime == 0 {
                        self.lastUITickTime = ts
                        self.accelX = gx; self.accelY = gy; self.accelZ = gz; self.totalG = gMag
                        self.userVibrationG = vibG
                        self.gyroX = rx; self.gyroY = ry; self.gyroZ = rz
                        self.rollDeg = rDeg; self.pitchDeg = pDeg; self.yawDeg = yDeg
                        self.attitudeMatrix = rotMat
                        self.magX = mx; self.magY = my; self.magZ = mz; self.magMagnitudeUT = mMag
                    }
                    self.onVibrationSample?(vibG)

                    if ts - self.lastHistoryAppendTime >= 0.05 || self.lastHistoryAppendTime == 0 {
                        self.lastHistoryAppendTime = ts
                        self.seismographHistory.append(vibG)
                        if self.seismographHistory.count > 60 { self.seismographHistory.removeFirst() }

                        self.magHistory.append(mMag)
                        if self.magHistory.count > 60 { self.magHistory.removeFirst() }
                    }
                }
            }
        }

        rawLock.lock()
        let needRaw = !rawAccelSubscribers.isEmpty
        rawLock.unlock()
        if needRaw { startRawAccelIfNeeded() }

        if CMAltimeter.isRelativeAltitudeAvailable() {
            altimeter.startRelativeAltitudeUpdates(to: motionQueue) { [weak self] data, _ in
                guard let data else { return }
                let pKPa = data.pressure.doubleValue
                let relAlt = data.relativeAltitude.doubleValue
                let ts = data.timestamp
                Task { @MainActor [weak self] in
                    guard let self, self.isActive else { return }
                    self.pressureKPa = pKPa
                    self.relativeAltitudeM = relAlt
                    self.pressureHistory.append(pKPa * 10.0)
                    if self.pressureHistory.count > 60 { self.pressureHistory.removeFirst() }
                    for sub in self.altimeterSubscribers.values {
                        sub(pKPa, relAlt, ts)
                    }
                }
            }
        }

        if CMAltimeter.isAbsoluteAltitudeAvailable() {
            altimeter.startAbsoluteAltitudeUpdates(to: motionQueue) { [weak self] data, _ in
                guard let data else { return }
                let absAlt = data.altitude
                Task { @MainActor [weak self] in
                    guard let self, self.isActive else { return }
                    self.absoluteAltitudeM = absAlt
                }
            }
        }

        if CMPedometer.isStepCountingAvailable() {
            let startOfDay = Calendar.current.startOfDay(for: Date())
            pedometer.startUpdates(from: startOfDay) { [weak self] data, _ in
                guard let data else { return }
                let steps = data.numberOfSteps.intValue
                let dist = data.distance?.doubleValue
                let cad = data.currentCadence?.doubleValue
                let endDate = data.endDate
                Task { @MainActor [weak self] in
                    guard let self, self.isActive else { return }
                    self.stepCount = steps
                    self.distanceMeters = dist
                    self.currentCadence = cad
                    for sub in self.pedometerSubscribers.values {
                        sub(steps, dist, cad, endDate)
                    }
                }
            }
        }

        if CMMotionActivityManager.isActivityAvailable() {
            activityManager.startActivityUpdates(to: motionQueue) { [weak self] activity in
                guard let activity else { return }
                var flags: [String] = []
                if activity.stationary { flags.append("Stationary") }
                if activity.walking { flags.append("Walking") }
                if activity.running { flags.append("Running") }
                if activity.cycling { flags.append("Cycling") }
                if activity.automotive { flags.append("Automotive") }
                if activity.unknown && flags.isEmpty { flags.append("Unknown") }
                let label = flags.isEmpty ? "Indeterminate" : flags.joined(separator: " + ")
                let conf: String
                switch activity.confidence {
                case .high:   conf = "High"
                case .medium: conf = "Med"
                case .low:    conf = "Low"
                @unknown default: conf = "?"
                }
                Task { @MainActor [weak self] in
                    guard let self, self.isActive else { return }
                    self.activityLabel = label
                    self.activityConfidence = conf
                    self.activitySummary = "\(label) (\(conf) confidence)"
                }
            }
        } else {
            activityLabel = "N/A"
            activityConfidence = "--"
            activitySummary = "Activity coprocessor unavailable"
        }
    }

    func stop() {
        isActive = false
        // Preserve any recorded IMU rows instead of discarding them silently on pause.
        if isLoggingIMU {
            stopIMULogging(save: true)
        }
        motionManager.stopDeviceMotionUpdates()
        if isRawAccelRunning {
            motionManager.stopAccelerometerUpdates()
            isRawAccelRunning = false
        }
        altimeter.stopRelativeAltitudeUpdates()
        altimeter.stopAbsoluteAltitudeUpdates()
        pedometer.stopUpdates()
        activityManager.stopActivityUpdates()
    }

    func toggleIMULogging(onSaved: (() -> Void)? = nil) {
        if isLoggingIMU {
            stopIMULogging(save: true)
            onSaved?()
        } else {
            startIMULogging()
        }
    }

    private func startIMULogging() {
        imuLogRows.removeAll()
        imuLogCount = 0
        imuLogStartTime = Date()
        isLoggingIMU = true
        lastIMULogMessage = "Recording IMU at 10 Hz..."

        imuLogTimer?.invalidate()
        imuLogTimer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, self.isLoggingIMU else { return }
                let row = IMULogRow(
                    elapsed_s: Date().timeIntervalSince(self.imuLogStartTime),
                    total_g: self.totalG,
                    vibration_g: self.userVibrationG,
                    accel_x: self.accelX, accel_y: self.accelY, accel_z: self.accelZ,
                    gyro_x: self.gyroX, gyro_y: self.gyroY, gyro_z: self.gyroZ,
                    mag_ut: self.magMagnitudeUT,
                    pressure_hpa: (self.pressureKPa ?? 0) * 10.0,
                    rel_alt_m: self.relativeAltitudeM ?? 0
                )
                self.imuLogRows.append(row)
                self.imuLogCount = self.imuLogRows.count
            }
        }
    }

    private func stopIMULogging(save: Bool) {
        isLoggingIMU = false
        imuLogTimer?.invalidate()
        imuLogTimer = nil
        guard save, !imuLogRows.isEmpty else { return }

        let dir = LocalLogLibraryManager.logsDirectoryURL()
        let stamp = Int(Date().timeIntervalSince1970)
        var csv = "elapsed_s,total_g,vibration_g,accel_x,accel_y,accel_z,gyro_x,gyro_y,gyro_z,mag_ut,pressure_hpa,rel_alt_m\n"
        for r in imuLogRows {
            csv += String(
                format: "%.3f,%.4f,%.4f,%.4f,%.4f,%.4f,%.4f,%.4f,%.4f,%.2f,%.2f,%.3f\n",
                r.elapsed_s, r.total_g, r.vibration_g,
                r.accel_x, r.accel_y, r.accel_z,
                r.gyro_x, r.gyro_y, r.gyro_z,
                r.mag_ut, r.pressure_hpa, r.rel_alt_m
            )
        }
        try? csv.write(to: dir.appendingPathComponent("imu_log_\(stamp).csv"), atomically: true, encoding: .utf8)
        if let jsonData = try? JSONEncoder().encode(imuLogRows) {
            try? jsonData.write(to: dir.appendingPathComponent("imu_log_\(stamp).json"))
        }
        lastIMULogMessage = "Saved \(imuLogRows.count) rows to Viewer"
    }
}

// MARK: - 6. AirPods / Headphone 9-Axis Spatial IMU Manager

@MainActor
final class HeadphoneMotionSensorManager: ObservableObject {
    @Published var isAvailable: Bool = false
    @Published var isActive: Bool = false
    @Published var statusText: String = "Tap Start while wearing AirPods Pro/Max"
    @Published var headPitchDeg: Double = 0
    @Published var headRollDeg: Double = 0
    @Published var headYawDeg: Double = 0
    @Published var headAccelG: Double = 0

    private let manager = CMHeadphoneMotionManager()
    private let queue = OperationQueue()
    private var generation: Int = 0

    init() {
        queue.maxConcurrentOperationCount = 1
        isAvailable = manager.isDeviceMotionAvailable
    }

    func toggle() {
        if isActive { stop() } else { start() }
    }

    func start() {
        isAvailable = manager.isDeviceMotionAvailable
        guard isAvailable else {
            statusText = "No compatible AirPods / Beats IMU detected"
            return
        }
        generation &+= 1
        let gen = generation
        isActive = true
        statusText = "Streaming Headphone 9-Axis IMU..."
        manager.startDeviceMotionUpdates(to: queue) { [weak self] data, err in
            if let err {
                let msg = err.localizedDescription
                Task { @MainActor [weak self] in
                    guard let self, self.generation == gen else { return }
                    self.statusText = "Headphone Error: \(msg)"
                    self.isActive = false
                }
                return
            }
            guard let data else { return }
            let p = data.attitude.pitch * 180.0 / .pi
            let r = data.attitude.roll * 180.0 / .pi
            let y = data.attitude.yaw * 180.0 / .pi
            let g = Darwin.sqrt((data.userAcceleration.x * data.userAcceleration.x) + (data.userAcceleration.y * data.userAcceleration.y) + (data.userAcceleration.z * data.userAcceleration.z))
            Task { @MainActor [weak self] in
                guard let self, self.generation == gen, self.isActive else { return }
                self.headPitchDeg = p
                self.headRollDeg = r
                self.headYawDeg = y
                self.headAccelG = g
                self.statusText = "AirPods Connected | Live"
            }
        }
    }

    func stop() {
        generation &+= 1
        manager.stopDeviceMotionUpdates()
        isActive = false
        statusText = "Paused"
    }
}

// MARK: - 7. Acoustic Analyzer (4096-pt 48-Band FFT + Lock-In Amp + Instrument Tuner + Logger)

enum TunerInstrument: String, CaseIterable, Identifiable {
    case chromatic = "Chromatic"
    case guitar = "Guitar (Std)"
    case bass = "Bass (4-Str)"
    case ukulele = "Ukulele (GCEA)"

    var id: String { rawValue }

    var targets: [(name: String, hz: Double)] {
        switch self {
        case .chromatic: return []
        case .guitar:    return [("E2", 82.41), ("A2", 110.00), ("D3", 146.83), ("G3", 196.00), ("B3", 246.94), ("E4", 329.63)]
        case .bass:      return [("E1", 41.20), ("A1", 55.00), ("D2", 73.42), ("G2", 98.00)]
        case .ukulele:   return [("G4", 392.00), ("C4", 261.63), ("E4", 329.63), ("A4", 440.00)]
        }
    }
}

struct HarmonicPeak: Identifiable, Sendable {
    let id: Int
    let frequencyHz: Float
    let dbFS: Float
}

private final class LockInDSPState: @unchecked Sendable {
    private nonisolated let lock = NSLock()
    private nonisolated(unsafe) var refFreqHz: Double = 440.0
    private nonisolated(unsafe) var timeConstantSec: Double = 0.25
    private nonisolated(unsafe) var phase: Double = 0.0
    private nonisolated(unsafe) var filtX: Double = 0.0
    private nonisolated(unsafe) var filtY: Double = 0.0

    nonisolated init() {}

    nonisolated func updateConfig(freqHz: Double, tauSec: Double) {
        lock.lock()
        refFreqHz = Swift.max(20.0, Swift.min(freqHz, 12000.0))
        timeConstantSec = Swift.max(0.02, Swift.min(tauSec, 3.0))
        lock.unlock()
    }

    nonisolated func reset() {
        lock.lock()
        phase = 0.0; filtX = 0.0; filtY = 0.0
        lock.unlock()
    }

    nonisolated func process(samples: [Float], count: Int, sampleRate: Double) -> (x: Double, y: Double, mag: Double, magDB: Double, phaseDeg: Double) {
        lock.lock()
        let fRef = refFreqHz
        let tau = timeConstantSec
        var ph = phase
        var xAcc = filtX
        var yAcc = filtY
        lock.unlock()

        let twoPi = 2.0 * Double.pi
        let dPhase = twoPi * fRef / Swift.max(sampleRate, 1.0)
        let alpha = 1.0 - Darwin.exp(-1.0 / Swift.max(tau * sampleRate, 1.0))

        for i in 0..<count {
            let s = Double(samples[i])
            let mixI = 2.0 * s * Darwin.cos(ph)
            let mixQ = -2.0 * s * Darwin.sin(ph)
            xAcc += alpha * (mixI - xAcc)
            yAcc += alpha * (mixQ - yAcc)
            ph += dPhase
            if ph >= twoPi { ph -= twoPi }
        }

        lock.lock()
        phase = ph; filtX = xAcc; filtY = yAcc
        lock.unlock()

        let mag = Darwin.sqrt((xAcc * xAcc) + (yAcc * yAcc))
        let magDB = Swift.max(-110.0, 20.0 * Darwin.log10(Swift.max(mag, 1e-6)))
        let deg = Darwin.atan2(yAcc, xAcc) * 180.0 / Double.pi
        return (xAcc, yAcc, mag, magDB, deg)
    }
}

@MainActor
final class AudioSensorManager: ObservableObject {
    @Published var isActive: Bool = false
    @Published var statusText: String = "Tap Start to Enable Mic"
    @Published var rmsDBFS: Float = -100.0
    @Published var peakDBFS: Float = -100.0
    @Published var estimatedSPL: Float = 0.0
    @Published var dominantFrequencyHz: Float = 0.0
    @Published var spectralCentroidHz: Float = 0.0
    @Published var topPeaks: [HarmonicPeak] = []
    @Published var spectrumBars: [Float] = Array(repeating: 0, count: 48)
    @Published var peakHoldBars: [Float] = Array(repeating: 0, count: 48)
    @Published var splHistory: [Double] = Array(repeating: 30, count: 60)

    @Published var lockInRefFreqHz: Double = 440.0 {
        didSet { lockInDSP.updateConfig(freqHz: lockInRefFreqHz, tauSec: lockInTimeConstantSec) }
    }
    @Published var lockInTimeConstantSec: Double = 0.25 {
        didSet { lockInDSP.updateConfig(freqHz: lockInRefFreqHz, tauSec: lockInTimeConstantSec) }
    }
    @Published var lockInX: Double = 0.0
    @Published var lockInY: Double = 0.0
    @Published var lockInMagnitude: Double = 0.0
    @Published var lockInMagnitudeDB: Double = -100.0
    @Published var lockInPhaseDeg: Double = 0.0
    @Published var lockInHistory: [Double] = Array(repeating: -100.0, count: 60)

    @Published var tunerA4Hz: Double = 440.0
    @Published var selectedInstrument: TunerInstrument = .chromatic
    @Published var tunerNoteName: String = "--"
    @Published var tunerOctave: Int = 4
    @Published var tunerCents: Double = 0.0
    @Published var tunerLockedFreqHz: Double = 0.0
    @Published var tunerHasSignal: Bool = false

    @Published var inputPortName: String = "--"
    @Published var outputPortName: String = "--"
    @Published var sampleRateHz: Int = 0
    @Published var outputVolumePct: Int = 0

    @Published var isLoggingAudio: Bool = false
    @Published var audioLogCount: Int = 0
    @Published var lastAudioLogMessage: String? = nil

    // Absorbed Scrolling Waterfall Spectrogram (driven by the single 4096-pt FFT engine)
    @Published var waterfallImage: UIImage? = nil
    @Published var waterfallWindowSeconds: Double = 15.0 {
        didSet {
            let clamped = Swift.max(10.0, Swift.min(30.0, waterfallWindowSeconds))
            waterfallRenderer.setWindowSeconds(clamped)
        }
    }
    @Published var waterfallMaxFreqHz: Float = 16000.0

    private var audioEngine: AVAudioEngine?
    private let fftSize = 4096
    private let log2n = vDSP_Length(12)
    private var sessionGeneration: Int = 0
    private var isWantingActive: Bool = false
    private var pendingStartLogging: Bool = false
    private nonisolated let lockInDSP = LockInDSPState()
    private nonisolated let waterfallRenderer = AudioWaterfallRenderer()
    private var audioLogTimer: Timer?
    private var audioLogStartTime: Date = Date()
    private var audioLogRows: [AudioLogRow] = []
    weak var sharedContext: SharedSensorContext?

    struct AudioLogRow: Codable {
        let elapsed_s: Double
        let rms_dbfs: Double
        let peak_dbfs: Double
        let est_spl: Double
        let peak_freq_hz: Double
        let centroid_hz: Double
        let lockin_mag_db: Double
        let lockin_phase_deg: Double
        let tuner_cents: Double
    }

    init() {
        lockInDSP.updateConfig(freqHz: lockInRefFreqHz, tauSec: lockInTimeConstantSec)
        refreshAudioRoute()
    }

    func refreshAudioRoute() {
        let session = AVAudioSession.sharedInstance()
        inputPortName = session.currentRoute.inputs.first?.portName ?? "Built-In Mic"
        outputPortName = session.currentRoute.outputs.first?.portName ?? "iPhone Speaker"
        sampleRateHz = Int(session.sampleRate)
        outputVolumePct = Int((session.outputVolume * 100.0).rounded())
    }

    func toggle() {
        if isActive { stop() } else { start() }
    }

    func lockToCurrentPeak() {
        if dominantFrequencyHz >= 25.0 {
            lockInRefFreqHz = Double(dominantFrequencyHz)
        }
    }

    func start() {
        sessionGeneration &+= 1
        let gen = sessionGeneration
        isWantingActive = true
        statusText = "Requesting Mic Permission..."
        sharedContext?.acquireResources([.audioInput], ownerID: "core.audio", label: "Acoustic FFT") { [weak self] in
            self?.stop()
        }
        AVAudioApplication.requestRecordPermission { granted in
            Task { @MainActor [weak self] in
                guard let self, self.sessionGeneration == gen, self.isWantingActive else { return }
                if granted {
                    self.launchEngine(generation: gen)
                } else {
                    self.statusText = "Microphone Permission Denied"
                    self.isActive = false
                    self.isWantingActive = false
                    self.pendingStartLogging = false
                    self.sharedContext?.releaseResources(ownerID: "core.audio")
                }
            }
        }
    }

    private func launchEngine(generation gen: Int) {
        teardownEngine()
        lockInDSP.reset()
        waterfallRenderer.reset()
        waterfallRenderer.setWindowSeconds(waterfallWindowSeconds)

        do {
            try SharedAudioSessionHelper.configure(
                category: .playAndRecord,
                mode: .measurement,
                options: [.mixWithOthers, .defaultToSpeaker, .allowBluetoothHFP]
            )
            refreshAudioRoute()

            let engine = AVAudioEngine()
            let inputNode = engine.inputNode
            let format = inputNode.outputFormat(forBus: 0)
            guard format.sampleRate > 0, format.channelCount > 0 else {
                statusText = "Audio input format unavailable"
                isWantingActive = false
                sharedContext?.releaseResources(ownerID: "core.audio")
                return
            }

            let sampleRate = Float(format.sampleRate)
            let sampleRateD = Double(format.sampleRate)
            let n = fftSize
            let halfN = n / 2
            let log2nVal = log2n
            let lockInProcessor = lockInDSP
            let wfRenderer = waterfallRenderer
            let fMax = Swift.min(16000.0, sampleRate * 0.45)
            waterfallMaxFreqHz = fMax

            // Precompute Hann window & FFT setup once outside the audio tap.
            var hannWindow = [Float](repeating: 0, count: n)
            vDSP_hann_window(&hannWindow, vDSP_Length(n), Int32(vDSP_HANN_NORM))
            let fftSetupBox = FFTSetupBox(log2n: log2nVal)

            inputNode.installTap(onBus: 0, bufferSize: AVAudioFrameCount(n), format: format) { [weak self] buffer, _ in
                guard let channelData = buffer.floatChannelData?[0] else { return }
                let frameCount = Int(buffer.frameLength)
                guard frameCount > 0 else { return }

                var rawSamples = [Float](repeating: 0, count: n)
                let copyCount = Swift.min(frameCount, n)
                for i in 0..<copyCount { rawSamples[i] = channelData[i] }

                let lockRes = lockInProcessor.process(samples: rawSamples, count: copyCount, sampleRate: sampleRateD)

                var rms: Float = 0
                vDSP_rmsqv(rawSamples, 1, &rms, vDSP_Length(copyCount))
                var peak: Float = 0
                vDSP_maxmgv(rawSamples, 1, &peak, vDSP_Length(copyCount))

                let rmsDb = Swift.max(-100.0, 20.0 * Darwin.log10f(Swift.max(rms, 1e-6)))
                let peakDb = Swift.max(-100.0, 20.0 * Darwin.log10f(Swift.max(peak, 1e-6)))
                let estSPL = Swift.max(25.0, Swift.min(120.0, rmsDb + 108.0))

                var samples = rawSamples
                vDSP_vmul(samples, 1, hannWindow, 1, &samples, 1, vDSP_Length(n))

                var real = [Float](repeating: 0, count: halfN)
                var imag = [Float](repeating: 0, count: halfN)
                var magnitudes = [Float](repeating: 0, count: halfN)

                if let fftSetup = fftSetupBox.setup {
                    real.withUnsafeMutableBufferPointer { realPtr in
                        imag.withUnsafeMutableBufferPointer { imagPtr in
                            guard let rBase = realPtr.baseAddress, let iBase = imagPtr.baseAddress else { return }
                            var splitComplex = DSPSplitComplex(realp: rBase, imagp: iBase)
                            samples.withUnsafeBufferPointer { samplePtr in
                                samplePtr.baseAddress?.withMemoryRebound(to: DSPComplex.self, capacity: halfN) { complexPtr in
                                    vDSP_ctoz(complexPtr, 2, &splitComplex, 1, vDSP_Length(halfN))
                                }
                            }
                            vDSP_fft_zrip(fftSetup, &splitComplex, 1, log2nVal, FFTDirection(FFT_FORWARD))
                            vDSP_zvmags(&splitComplex, 1, &magnitudes, 1, vDSP_Length(halfN))
                        }
                    }
                }

                // Clear packed DC/Nyquist bin 0 so low-frequency peaks never alias to 0 Hz.
                magnitudes[0] = 0

                let binHz = sampleRate / Float(n)
                let minBin = Swift.max(3, Int(30.0 / binHz))
                let maxBin = Swift.min(halfN - 2, Int(10000.0 / binHz))

                var weightedFreqSum: Double = 0
                var magSum: Double = 0
                var candidatePeaks: [(bin: Int, mag: Float)] = []

                if maxBin > minBin + 2 {
                    for k in minBin..<maxBin {
                        let m = Darwin.sqrtf(Swift.max(magnitudes[k], 0))
                        weightedFreqSum += Double(Float(k) * binHz) * Double(m)
                        magSum += Double(m)
                        if magnitudes[k] > magnitudes[k - 1] && magnitudes[k] >= magnitudes[k + 1] {
                            candidatePeaks.append((k, magnitudes[k]))
                        }
                    }
                }

                let centroidHz = magSum > 1e-6 ? Float(weightedFreqSum / magSum) : 0
                let sortedPeaks = candidatePeaks.sorted { $0.mag > $1.mag }

                // Scale factor 2 / N corrects vDSP_fft_zrip (2x) * vDSP_HANN_NORM (0.5) coherent amplitude.
                let ampScale = 2.0 / Float(n)
                var interpolatedDomHz: Float = 0
                var top3: [HarmonicPeak] = []
                for (rank, p) in sortedPeaks.prefix(3).enumerated() {
                    let k = p.bin
                    let a = Darwin.logf(Swift.max(magnitudes[k - 1], 1e-12))
                    let b = Darwin.logf(Swift.max(magnitudes[k], 1e-12))
                    let c = Darwin.logf(Swift.max(magnitudes[k + 1], 1e-12))
                    let denom = (a - 2.0 * b + c)
                    let delta = abs(denom) > 1e-6 ? 0.5 * (a - c) / denom : 0
                    let clampedDelta = Swift.max(-0.5, Swift.min(0.5, delta))
                    let refinedHz = (Float(k) + clampedDelta) * binHz
                    let peakBinDB = 20.0 * Darwin.log10f(Swift.max(Darwin.sqrtf(p.mag) * ampScale, 1e-6))
                    if rank == 0 { interpolatedDomHz = refinedHz }
                    top3.append(HarmonicPeak(id: rank, frequencyHz: refinedHz, dbFS: peakBinDB))
                }

                let bandCount = 48
                var bars = [Float](repeating: 0, count: bandCount)
                for b in 0..<bandCount {
                    let lowBin = Swift.max(1, Int(Darwin.pow(Double(halfN - 1), Double(b) / Double(bandCount))))
                    let highBin = Swift.max(lowBin + 1, Int(Darwin.pow(Double(halfN - 1), Double(b + 1) / Double(bandCount))))
                    var sum: Float = 0
                    for k in lowBin..<Swift.min(highBin, halfN) { sum += Darwin.sqrtf(magnitudes[k]) }
                    let avg = sum / Float(Swift.max(1, highBin - lowBin))
                    let db = 20.0 * Darwin.log10f(Swift.max(avg * ampScale, 1e-6))
                    bars[b] = Swift.min(Swift.max((db + 80.0) / 70.0, 0.03), 1.0)
                }

                let wfImg = wfRenderer.ingest(magnitudes: magnitudes, sampleRate: sampleRate, fftSize: n, maxFreqHz: fMax)

                Task { @MainActor [weak self] in
                    guard let self, self.sessionGeneration == gen, self.isActive else { return }
                    self.rmsDBFS = rmsDb
                    self.peakDBFS = peakDb
                    self.estimatedSPL = estSPL
                    self.dominantFrequencyHz = interpolatedDomHz
                    self.spectralCentroidHz = centroidHz
                    self.topPeaks = top3
                    self.spectrumBars = bars
                    if let wfImg { self.waterfallImage = wfImg }

                    if self.peakHoldBars.count != bandCount {
                        self.peakHoldBars = bars
                    } else {
                        for i in 0..<bandCount {
                            self.peakHoldBars[i] = Swift.max(bars[i], self.peakHoldBars[i] - 0.025)
                        }
                    }

                    self.splHistory.append(Double(estSPL))
                    if self.splHistory.count > 60 { self.splHistory.removeFirst() }

                    self.lockInX = lockRes.x
                    self.lockInY = lockRes.y
                    self.lockInMagnitude = lockRes.mag
                    self.lockInMagnitudeDB = lockRes.magDB
                    self.lockInPhaseDeg = lockRes.phaseDeg
                    self.lockInHistory.append(lockRes.magDB)
                    if self.lockInHistory.count > 60 { self.lockInHistory.removeFirst() }

                    self.updateTuner(frequencyHz: Double(interpolatedDomHz), rmsDB: rmsDb)
                }
            }

            engine.prepare()
            try engine.start()
            audioEngine = engine
            isActive = true
            statusText = "Live 4096-pt FFT | \(Int(sampleRate)) Hz"
            if pendingStartLogging {
                pendingStartLogging = false
                startAudioLogging()
            }
        } catch {
            statusText = "Audio Error: \(error.localizedDescription)"
            isActive = false
            isWantingActive = false
            pendingStartLogging = false
            sharedContext?.releaseResources(ownerID: "core.audio")
        }
    }

    private func updateTuner(frequencyHz: Double, rmsDB: Float) {
        guard rmsDB > -58.0, frequencyHz >= 32.0, frequencyHz <= 4200.0 else {
            tunerHasSignal = false
            return
        }
        tunerHasSignal = true
        tunerLockedFreqHz = frequencyHz

        let noteNames = ["C", "C#", "D", "D#", "E", "F", "F#", "G", "G#", "A", "A#", "B"]
        let exactMidi = 69.0 + 12.0 * Darwin.log2(frequencyHz / tunerA4Hz)
        let nearestMidi = Int(exactMidi.rounded())
        let cents = (exactMidi - Double(nearestMidi)) * 100.0
        let nameIdx = ((nearestMidi % 12) + 12) % 12
        let octave = (nearestMidi / 12) - 1

        tunerNoteName = noteNames[nameIdx]
        tunerOctave = octave
        tunerCents = Swift.max(-50.0, Swift.min(50.0, cents))
    }

    private func teardownEngine() {
        audioEngine?.inputNode.removeTap(onBus: 0)
        audioEngine?.stop()
        audioEngine = nil
    }

    func stop() {
        sessionGeneration &+= 1
        isWantingActive = false
        pendingStartLogging = false
        // Preserve any recorded audio rows instead of silently losing them on pause/switch.
        if isLoggingAudio {
            stopAudioLogging(save: true)
        }
        teardownEngine()
        isActive = false
        statusText = "Paused"
        sharedContext?.releaseResources(ownerID: "core.audio")
    }

    func toggleAudioLogging(onSaved: (() -> Void)? = nil) {
        if isLoggingAudio {
            stopAudioLogging(save: true)
            onSaved?()
        } else if isActive {
            startAudioLogging()
        } else {
            pendingStartLogging = true
            start()
        }
    }

    private func startAudioLogging() {
        audioLogRows.removeAll()
        audioLogCount = 0
        audioLogStartTime = Date()
        isLoggingAudio = true
        lastAudioLogMessage = "Recording Audio at 10 Hz..."

        audioLogTimer?.invalidate()
        audioLogTimer = Timer.scheduledTimer(withTimeInterval: 0.1, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, self.isLoggingAudio else { return }
                let row = AudioLogRow(
                    elapsed_s: Date().timeIntervalSince(self.audioLogStartTime),
                    rms_dbfs: Double(self.rmsDBFS),
                    peak_dbfs: Double(self.peakDBFS),
                    est_spl: Double(self.estimatedSPL),
                    peak_freq_hz: Double(self.dominantFrequencyHz),
                    centroid_hz: Double(self.spectralCentroidHz),
                    lockin_mag_db: self.lockInMagnitudeDB,
                    lockin_phase_deg: self.lockInPhaseDeg,
                    tuner_cents: self.tunerCents
                )
                self.audioLogRows.append(row)
                self.audioLogCount = self.audioLogRows.count
            }
        }
    }

    private func stopAudioLogging(save: Bool) {
        isLoggingAudio = false
        audioLogTimer?.invalidate()
        audioLogTimer = nil
        guard save, !audioLogRows.isEmpty else { return }

        let dir = LocalLogLibraryManager.logsDirectoryURL()
        let stamp = Int(Date().timeIntervalSince1970)
        var csv = "elapsed_s,rms_dbfs,peak_dbfs,est_spl,peak_freq_hz,centroid_hz,lockin_mag_db,lockin_phase_deg,tuner_cents\n"
        for r in audioLogRows {
            csv += String(
                format: "%.3f,%.2f,%.2f,%.2f,%.2f,%.1f,%.2f,%.1f,%.2f\n",
                r.elapsed_s, r.rms_dbfs, r.peak_dbfs, r.est_spl,
                r.peak_freq_hz, r.centroid_hz, r.lockin_mag_db,
                r.lockin_phase_deg, r.tuner_cents
            )
        }
        try? csv.write(to: dir.appendingPathComponent("audio_fft_\(stamp).csv"), atomically: true, encoding: .utf8)
        if let jsonData = try? JSONEncoder().encode(audioLogRows) {
            try? jsonData.write(to: dir.appendingPathComponent("audio_fft_\(stamp).json"))
        }
        lastAudioLogMessage = "Saved \(audioLogRows.count) rows to Viewer"
    }
}

// MARK: - 8. Taptic Engine Resonance Lab

enum TapticPatternPreset: String, CaseIterable, Identifiable {
    case heartbeat = "Heartbeat"
    case doubleClick = "Double Click"
    case morseSOS = "Morse SOS"
    case geigerBurst = "Geiger Burst"
    case rampUp = "Torque Ramp"

    var id: String { rawValue }
}

@MainActor
final class TapticResonanceManager: ObservableObject {
    @Published var isSupported: Bool = CHHapticEngine.capabilitiesForHardware().supportsHaptics
    @Published var intensity: Double = 0.85 { didSet { updateContinuousParameters() } }
    @Published var sharpness: Double = 0.50 { didSet { updateContinuousParameters() } }
    @Published var sweepDurationSec: Double = 2.0
    @Published var isContinuousActive: Bool = false
    @Published var isSweeping: Bool = false
    @Published var isMetronomeActive: Bool = false
    @Published var metronomeBPM: Double = 100.0 {
        didSet {
            if isMetronomeActive { rescheduleMetronomeTimer() }
        }
    }

    @Published var peakMeasuredG: Double = 0.0
    @Published var peakResonanceSharpnessPct: Int = 0
    @Published var currentSweepSharpnessPct: Int = 0
    @Published var statusText: String = "Ready"

    private var engine: CHHapticEngine?
    private var continuousPlayer: CHHapticAdvancedPatternPlayer?
    private var metronomeTimer: Timer?
    private var sweepProgressTimer: Timer?
    private var sweepStartDate: Date? = nil

    init() {
        if !isSupported { statusText = "Taptic Engine unavailable (Simulator/Mac)" }
    }

    private func ensureEngine() -> CHHapticEngine? {
        guard isSupported else { return nil }
        if let engine { return engine }
        do {
            let newEngine = try CHHapticEngine()
            newEngine.resetHandler = { [weak self] in
                Task { @MainActor [weak self] in
                    self?.stopAll()
                    self?.statusText = "Haptic engine reset"
                }
            }
            newEngine.stoppedHandler = { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.isContinuousActive = false
                    self?.isSweeping = false
                    self?.continuousPlayer = nil
                }
            }
            try newEngine.start()
            engine = newEngine
            return newEngine
        } catch {
            statusText = "Haptic error: \(error.localizedDescription)"
            return nil
        }
    }

    func recordChassisVibration(_ vibG: Double) {
        guard isSweeping || isContinuousActive else { return }
        if vibG > peakMeasuredG {
            peakMeasuredG = vibG
            if isSweeping, let start = sweepStartDate {
                let frac = Swift.min(Swift.max(Date().timeIntervalSince(start) / Swift.max(sweepDurationSec, 0.2), 0.0), 1.0)
                peakResonanceSharpnessPct = Int((frac * 100.0).rounded())
            } else {
                peakResonanceSharpnessPct = Int((sharpness * 100.0).rounded())
            }
        }
    }

    func resetPeakMetrics() {
        peakMeasuredG = 0.0
        peakResonanceSharpnessPct = 0
    }

    func fireTransientPulse() {
        guard let engine = ensureEngine() else { return }
        do {
            try engine.start()
            let event = CHHapticEvent(
                eventType: .hapticTransient,
                parameters: [
                    CHHapticEventParameter(parameterID: .hapticIntensity, value: Float(intensity)),
                    CHHapticEventParameter(parameterID: .hapticSharpness, value: Float(sharpness))
                ],
                relativeTime: 0
            )
            let pattern = try CHHapticPattern(events: [event], parameters: [])
            let player = try engine.makePlayer(with: pattern)
            try player.start(atTime: 0)
            statusText = String(format: "Pulse Fired (I: %.0f%%, S: %.0f%%)", intensity * 100, sharpness * 100)
        } catch {
            statusText = "Pulse failed: \(error.localizedDescription)"
        }
    }

    func toggleContinuousDrive() {
        if isContinuousActive { stopContinuousDrive() } else { startContinuousDrive() }
    }

    private func startContinuousDrive() {
        stopMetronome()
        guard let engine = ensureEngine() else { return }
        resetPeakMetrics()
        do {
            try engine.start()
            let event = CHHapticEvent(
                eventType: .hapticContinuous,
                parameters: [
                    CHHapticEventParameter(parameterID: .hapticIntensity, value: Float(intensity)),
                    CHHapticEventParameter(parameterID: .hapticSharpness, value: Float(sharpness))
                ],
                relativeTime: 0,
                duration: 30.0
            )
            let pattern = try CHHapticPattern(events: [event], parameters: [])
            let player = try engine.makeAdvancedPlayer(with: pattern)
            player.loopEnabled = true
            try player.start(atTime: 0)
            continuousPlayer = player
            isContinuousActive = true
            statusText = "Continuous Drive Active"
        } catch {
            statusText = "Continuous failed: \(error.localizedDescription)"
        }
    }

    func stopContinuousDrive() {
        try? continuousPlayer?.stop(atTime: 0)
        continuousPlayer = nil
        isContinuousActive = false
        statusText = "Continuous Drive Stopped"
    }

    private func updateContinuousParameters() {
        guard isContinuousActive, let player = continuousPlayer else { return }
        let pInt = CHHapticDynamicParameter(parameterID: .hapticIntensityControl, value: Float(intensity), relativeTime: 0)
        let pShp = CHHapticDynamicParameter(parameterID: .hapticSharpnessControl, value: Float(sharpness), relativeTime: 0)
        try? player.sendParameters([pInt, pShp], atTime: 0)
    }

    func fireResonanceSweep() {
        stopContinuousDrive()
        stopMetronome()
        guard let engine = ensureEngine() else { return }
        resetPeakMetrics()
        let dur = sweepDurationSec

        do {
            try engine.start()
            let event = CHHapticEvent(
                eventType: .hapticContinuous,
                parameters: [
                    CHHapticEventParameter(parameterID: .hapticIntensity, value: Float(intensity)),
                    CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.0)
                ],
                relativeTime: 0,
                duration: dur
            )
            let curve = CHHapticParameterCurve(
                parameterID: .hapticSharpnessControl,
                controlPoints: [
                    .init(relativeTime: 0.0, value: 0.0),
                    .init(relativeTime: dur, value: 1.0)
                ],
                relativeTime: 0
            )
            let pattern = try CHHapticPattern(events: [event], parameterCurves: [curve])
            let player = try engine.makePlayer(with: pattern)
            try player.start(atTime: 0)

            isSweeping = true
            sweepStartDate = Date()
            statusText = String(format: "Sweeping 0%% to 100%% Sharpness (%.1fs)...", dur)

            sweepProgressTimer?.invalidate()
            sweepProgressTimer = Timer.scheduledTimer(withTimeInterval: 0.05, repeats: true) { [weak self] _ in
                Task { @MainActor [weak self] in
                    guard let self, let start = self.sweepStartDate else { return }
                    let elapsed = Date().timeIntervalSince(start)
                    let frac = Swift.min(elapsed / Swift.max(dur, 0.2), 1.0)
                    self.currentSweepSharpnessPct = Int((frac * 100.0).rounded())
                    if elapsed >= dur {
                        self.isSweeping = false
                        self.sweepProgressTimer?.invalidate()
                        self.sweepProgressTimer = nil
                        self.statusText = String(format: "Peak Resonance: %.3f g @ %d%% Sharpness", self.peakMeasuredG, self.peakResonanceSharpnessPct)
                    }
                }
            }
        } catch {
            statusText = "Sweep failed: \(error.localizedDescription)"
        }
    }

    func firePattern(_ preset: TapticPatternPreset) {
        stopContinuousDrive()
        guard let engine = ensureEngine() else { return }
        var events: [CHHapticEvent] = []
        let amp = Float(intensity)

        switch preset {
        case .heartbeat:
            events = [
                CHHapticEvent(eventType: .hapticTransient, parameters: [.init(parameterID: .hapticIntensity, value: amp), .init(parameterID: .hapticSharpness, value: 0.25)], relativeTime: 0.0),
                CHHapticEvent(eventType: .hapticTransient, parameters: [.init(parameterID: .hapticIntensity, value: amp * 0.72), .init(parameterID: .hapticSharpness, value: 0.45)], relativeTime: 0.22),
                CHHapticEvent(eventType: .hapticTransient, parameters: [.init(parameterID: .hapticIntensity, value: amp), .init(parameterID: .hapticSharpness, value: 0.25)], relativeTime: 0.90),
                CHHapticEvent(eventType: .hapticTransient, parameters: [.init(parameterID: .hapticIntensity, value: amp * 0.72), .init(parameterID: .hapticSharpness, value: 0.45)], relativeTime: 1.12)
            ]
        case .doubleClick:
            events = [
                CHHapticEvent(eventType: .hapticTransient, parameters: [.init(parameterID: .hapticIntensity, value: amp), .init(parameterID: .hapticSharpness, value: 0.9)], relativeTime: 0.0),
                CHHapticEvent(eventType: .hapticTransient, parameters: [.init(parameterID: .hapticIntensity, value: amp), .init(parameterID: .hapticSharpness, value: 0.95)], relativeTime: 0.11)
            ]
        case .morseSOS:
            let times: [(t: Double, d: Double)] = [
                (0.0, 0.08), (0.16, 0.08), (0.32, 0.08),
                (0.56, 0.24), (0.90, 0.24), (1.24, 0.24),
                (1.66, 0.08), (1.82, 0.08), (1.98, 0.08)
            ]
            events = times.map {
                CHHapticEvent(eventType: .hapticContinuous, parameters: [.init(parameterID: .hapticIntensity, value: amp), .init(parameterID: .hapticSharpness, value: 0.65)], relativeTime: $0.t, duration: $0.d)
            }
        case .geigerBurst:
            let offsets: [Double] = [0.0, 0.06, 0.18, 0.21, 0.29, 0.44, 0.47, 0.51, 0.63, 0.78]
            events = offsets.map {
                CHHapticEvent(eventType: .hapticTransient, parameters: [.init(parameterID: .hapticIntensity, value: amp), .init(parameterID: .hapticSharpness, value: 1.0)], relativeTime: $0)
            }
        case .rampUp:
            events = [
                CHHapticEvent(eventType: .hapticContinuous, parameters: [.init(parameterID: .hapticIntensity, value: 0.15), .init(parameterID: .hapticSharpness, value: 0.2)], relativeTime: 0.0, duration: 1.5)
            ]
        }

        do {
            try engine.start()
            var curves: [CHHapticParameterCurve] = []
            if preset == .rampUp {
                curves.append(CHHapticParameterCurve(parameterID: .hapticIntensityControl, controlPoints: [.init(relativeTime: 0.0, value: 0.1), .init(relativeTime: 1.5, value: amp)], relativeTime: 0))
            }
            let pattern = try CHHapticPattern(events: events, parameterCurves: curves)
            let player = try engine.makePlayer(with: pattern)
            try player.start(atTime: 0)
            statusText = "Played Pattern: \(preset.rawValue)"
        } catch {
            statusText = "Pattern error: \(error.localizedDescription)"
        }
    }

    func toggleMetronome() {
        if isMetronomeActive { stopMetronome() } else { startMetronome() }
    }

    func stopAll() {
        stopContinuousDrive()
        stopMetronome()
        sweepProgressTimer?.invalidate()
        sweepProgressTimer = nil
        isSweeping = false
        sweepStartDate = nil
    }

    private func startMetronome() {
        stopContinuousDrive()
        sweepProgressTimer?.invalidate()
        sweepProgressTimer = nil
        isSweeping = false
        guard isSupported else { return }
        isMetronomeActive = true
        statusText = String(format: "Metronome Running | %.0f BPM", metronomeBPM)
        fireTransientPulse()
        rescheduleMetronomeTimer()
    }

    private func rescheduleMetronomeTimer() {
        let interval = 60.0 / Swift.max(40.0, Swift.min(metronomeBPM, 220.0))
        statusText = String(format: "Metronome Running | %.0f BPM", metronomeBPM)
        metronomeTimer?.invalidate()
        metronomeTimer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, self.isMetronomeActive else { return }
                self.fireTransientPulse()
            }
        }
    }

    func stopMetronome() {
        metronomeTimer?.invalidate()
        metronomeTimer = nil
        isMetronomeActive = false
    }
}

private final class FFTSetupBox: @unchecked Sendable {
    nonisolated(unsafe) let setup: FFTSetup?
    nonisolated init(log2n: vDSP_Length) {
        setup = vDSP_create_fftsetup(log2n, FFTRadix(kFFTRadix2))
    }
    deinit {
        if let setup { vDSP_destroy_fftsetup(setup) }
    }
}

private final class AudioWaterfallRenderer: @unchecked Sendable {
    private nonisolated let lock = NSLock()
    private let cols = 140
    private let rows = 64
    private nonisolated(unsafe) var history: [[Float]] = []
    private nonisolated(unsafe) var windowSeconds: Double = 15.0
    private nonisolated(unsafe) var lastPushTime: CFTimeInterval = 0

    nonisolated init() {}

    nonisolated func setWindowSeconds(_ sec: Double) {
        lock.lock()
        windowSeconds = Swift.max(10.0, Swift.min(30.0, sec))
        lock.unlock()
    }

    nonisolated func reset() {
        lock.lock()
        history.removeAll()
        lastPushTime = 0
        lock.unlock()
    }

    nonisolated func ingest(magnitudes: [Float], sampleRate: Float, fftSize: Int, maxFreqHz: Float) -> UIImage? {
        let now = CACurrentMediaTime()
        lock.lock()
        let minStep = windowSeconds / Double(cols)
        guard now - lastPushTime >= minStep else {
            lock.unlock()
            return nil
        }
        lastPushTime = now
        lock.unlock()

        let halfN = magnitudes.count
        let binHz = sampleRate / Float(fftSize)
        let fMin: Float = 50.0
        let fMax = Swift.max(fMin + 100.0, maxFreqHz)
        let logRatio = Darwin.logf(fMax / fMin)
        let ampScale = 2.0 / Float(fftSize)

        var col = [Float](repeating: 0, count: rows)
        for r in 0..<rows {
            let normLow = Float(r) / Float(rows)
            let normHigh = Float(r + 1) / Float(rows)
            let lowHz = fMin * Darwin.expf(logRatio * normLow)
            let highHz = fMin * Darwin.expf(logRatio * normHigh)
            let k0 = Swift.max(1, Swift.min(halfN - 1, Int(lowHz / binHz)))
            let k1 = Swift.max(k0 + 1, Swift.min(halfN, Int(highHz / binHz) + 1))
            var maxMagSq: Float = 0
            for k in k0..<k1 {
                if magnitudes[k] > maxMagSq { maxMagSq = magnitudes[k] }
            }
            let db = 20.0 * Darwin.log10f(Swift.max(Darwin.sqrtf(maxMagSq) * ampScale, 1e-6))
            col[r] = Swift.max(0.0, Swift.min(1.0, (db + 85.0) / 75.0))
        }

        lock.lock()
        history.append(col)
        if history.count > cols { history.removeFirst() }
        let snap = history
        lock.unlock()

        let w = cols
        let h = rows
        var rgba = [UInt8](repeating: 255, count: w * h * 4)
        let pad = w - snap.count
        for x in 0..<w {
            let srcIdx = x - pad
            for y in 0..<h {
                let row = h - 1 - y
                let v = (srcIdx >= 0 && srcIdx < snap.count) ? snap[srcIdx][row] : 0.0
                let (cr, cg, cb) = Self.colorMap(v)
                let idx = (y * w + x) * 4
                rgba[idx] = cr
                rgba[idx + 1] = cg
                rgba[idx + 2] = cb
                rgba[idx + 3] = 255
            }
        }
        let cs = CGColorSpaceCreateDeviceRGB()
        guard let provider = CGDataProvider(data: Data(rgba) as CFData),
              let cg = CGImage(
                width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32,
                bytesPerRow: w * 4, space: cs,
                bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent
              ) else { return nil }
        return UIImage(cgImage: cg)
    }

    nonisolated private static func colorMap(_ t: Float) -> (UInt8, UInt8, UInt8) {
        let v = Swift.max(0.0, Swift.min(1.0, t))
        if v < 0.25 {
            let k = v / 0.25
            return (UInt8(16 + 18 * k), UInt8(24 + 44 * k), UInt8(42 + 88 * k))
        } else if v < 0.55 {
            let k = (v - 0.25) / 0.30
            return (UInt8(34 + 28 * k), UInt8(68 + 108 * k), UInt8(130 + 28 * k))
        } else if v < 0.80 {
            let k = (v - 0.55) / 0.25
            return (UInt8(62 + 168 * k), UInt8(176 + 14 * k), UInt8(158 - 118 * k))
        } else {
            let k = (v - 0.80) / 0.20
            return (UInt8(230 + 22 * k), UInt8(190 - 115 * k), UInt8(40 - 10 * k))
        }
    }
}

private final class DisplayLinkProxy: NSObject {
    weak var owner: SystemRadioManager?
    init(owner: SystemRadioManager) { self.owner = owner }
    @objc func tick(_ link: CADisplayLink) {
        owner?.onDisplayFrame(link)
    }
}

// MARK: - 9. Per-Core CPU, ProMotion Hz, Cellular & Network Monitor (BLE & mDNS live in dedicated plugins)

@MainActor
final class SystemRadioManager: NSObject, ObservableObject {
    @Published var perCoreCPU: [Double] = []
    @Published var totalCPUPct: Double = 0.0
    @Published var liveRefreshHz: Int = 60
    @Published var maxRefreshHz: Int = 60
    @Published var brightnessPct: Int = 50
    @Published var ramUsedGB: Double = 0
    @Published var ramTotalGB: Double = 0
    @Published var freeStorageGB: Double = 0
    @Published var systemUptimeText: String = "--"

    @Published var netDownKBps: Double = 0
    @Published var netUpKBps: Double = 0
    @Published var netDownHistory: [Double] = Array(repeating: 0, count: 60)
    @Published var activeInterface: String = "Checking..."
    @Published var isOffline: Bool = false
    @Published var localIPv4: String = "--"
    @Published var cellularRadio: String = "--"

    @Published var proximityMonitoringEnabled: Bool = false {
        didSet { UIDevice.current.isProximityMonitoringEnabled = proximityMonitoringEnabled }
    }
    @Published var proximityNear: Bool = false

    private var timer: Timer?
    private var displayLink: CADisplayLink?
    private var lastFrameTimestamp: CFTimeInterval = 0
    private var smoothedHz: Double = 60.0

    private var prevCPUInfo: [(user: UInt32, sys: UInt32, idle: UInt32, nice: UInt32)] = []
    private var prevNetInBytes: UInt64 = 0
    private var prevNetOutBytes: UInt64 = 0
    private var prevNetSampleTime: TimeInterval = 0

    private var pathMonitor: NWPathMonitor?
    private let pathQueue = DispatchQueue(label: "com.sensorhub.netpath")
    private let telephony = CTTelephonyNetworkInfo()
    private var proximityObserver: NSObjectProtocol?

    override init() {
        super.init()
        maxRefreshHz = UIScreen.main.maximumFramesPerSecond
        ramTotalGB = Double(ProcessInfo.processInfo.physicalMemory) / 1_073_741_824.0
        proximityObserver = NotificationCenter.default.addObserver(
            forName: UIDevice.proximityStateDidChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.proximityNear = UIDevice.current.proximityState
            }
        }
        start()
    }

    deinit {
        if let obs = proximityObserver {
            NotificationCenter.default.removeObserver(obs)
        }
        timer?.invalidate()
        displayLink?.invalidate()
        pathMonitor?.cancel()
        UIDevice.current.isProximityMonitoringEnabled = false
    }

    func start() {
        startDisplayLink()
        startPathMonitor()
        pollSystemMetrics()
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.pollSystemMetrics()
            }
        }
    }

    func stop() {
        timer?.invalidate(); timer = nil
        displayLink?.invalidate(); displayLink = nil
        pathMonitor?.cancel(); pathMonitor = nil
        if proximityMonitoringEnabled {
            proximityMonitoringEnabled = false
        }
        UIDevice.current.isProximityMonitoringEnabled = false
    }

    private func startDisplayLink() {
        displayLink?.invalidate()
        let proxy = DisplayLinkProxy(owner: self)
        let link = CADisplayLink(target: proxy, selector: #selector(DisplayLinkProxy.tick(_:)))
        link.add(to: .main, forMode: .common)
        displayLink = link
    }

    fileprivate func onDisplayFrame(_ link: CADisplayLink) {
        if lastFrameTimestamp > 0 {
            let dt = link.timestamp - lastFrameTimestamp
            if dt > 0.002 && dt < 0.5 {
                let instHz = 1.0 / dt
                smoothedHz = (smoothedHz * 0.85) + (instHz * 0.15)
                liveRefreshHz = Swift.min(maxRefreshHz, Swift.max(10, Int(smoothedHz.rounded())))
            }
        }
        lastFrameTimestamp = link.timestamp
    }

    private func startPathMonitor() {
        // Recreate NWPathMonitor on restart because Network.framework forbids calling start() twice.
        pathMonitor?.cancel()
        let monitor = NWPathMonitor()
        monitor.pathUpdateHandler = { [weak self] path in
            let iface: String
            let offline: Bool
            if path.usesInterfaceType(.wifi) { iface = "Wi-Fi"; offline = false }
            else if path.usesInterfaceType(.cellular) { iface = "Cellular"; offline = false }
            else if path.usesInterfaceType(.wiredEthernet) { iface = "Ethernet"; offline = false }
            else if path.status == .satisfied { iface = "Connected"; offline = false }
            else { iface = "Offline"; offline = true }

            Task { @MainActor [weak self] in
                self?.activeInterface = iface
                self?.isOffline = offline
                self?.localIPv4 = Self.fetchLocalIPv4() ?? "--"
            }
        }
        monitor.start(queue: pathQueue)
        pathMonitor = monitor
    }

    private func pollSystemMetrics() {
        brightnessPct = Int((UIScreen.main.brightness * 100.0).rounded())
        pollPerCoreCPU()
        pollMemoryUsage()
        pollStorage()
        pollNetworkThroughput()
        pollCellularRadio()
        localIPv4 = Self.fetchLocalIPv4() ?? "--"

        let up = Int(ProcessInfo.processInfo.systemUptime)
        let d = up / 86400
        let h = (up % 86400) / 3600
        let m = (up % 3600) / 60
        systemUptimeText = d > 0 ? "\(d)d \(h)h \(m)m" : "\(h)h \(m)m"
    }

    private func pollPerCoreCPU() {
        var numCPUs: natural_t = 0
        var cpuInfo: processor_info_array_t?
        var numCPUInfo: mach_msg_type_number_t = 0

        let kr = host_processor_info(mach_host_self(), PROCESSOR_CPU_LOAD_INFO, &numCPUs, &cpuInfo, &numCPUInfo)
        guard kr == KERN_SUCCESS, let info = cpuInfo else { return }
        defer {
            let size = vm_size_t(MemoryLayout<integer_t>.stride * Int(numCPUInfo))
            vm_deallocate(mach_task_self_, vm_address_t(bitPattern: info), size)
        }

        let coreCount = Int(numCPUs)
        var current: [(user: UInt32, sys: UInt32, idle: UInt32, nice: UInt32)] = []
        var loads: [Double] = []

        for i in 0..<coreCount {
            let base = Int(CPU_STATE_MAX) * i
            let u = UInt32(bitPattern: info[base + Int(CPU_STATE_USER)])
            let s = UInt32(bitPattern: info[base + Int(CPU_STATE_SYSTEM)])
            let idl = UInt32(bitPattern: info[base + Int(CPU_STATE_IDLE)])
            let n = UInt32(bitPattern: info[base + Int(CPU_STATE_NICE)])
            current.append((u, s, idl, n))

            if i < prevCPUInfo.count {
                let du = Double(u &- prevCPUInfo[i].user)
                let ds = Double(s &- prevCPUInfo[i].sys)
                let di = Double(idl &- prevCPUInfo[i].idle)
                let dn = Double(n &- prevCPUInfo[i].nice)
                let total = du + ds + di + dn
                let used = du + ds + dn
                loads.append(total > 0 ? Swift.min(100.0, Swift.max(0.0, (used / total) * 100.0)) : 0.0)
            } else {
                loads.append(0.0)
            }
        }
        prevCPUInfo = current
        perCoreCPU = loads
        totalCPUPct = loads.isEmpty ? 0.0 : loads.reduce(0, +) / Double(loads.count)
    }

    private func pollMemoryUsage() {
        var stats = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64_data_t>.stride / MemoryLayout<integer_t>.stride)
        let kr = withUnsafeMutablePointer(to: &stats) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) {
                host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count)
            }
        }
        if kr == KERN_SUCCESS {
            let pageSize = Double(vm_kernel_page_size)
            let active = Double(stats.active_count) * pageSize
            let wired = Double(stats.wire_count) * pageSize
            let compressed = Double(stats.compressor_page_count) * pageSize
            ramUsedGB = (active + wired + compressed) / 1_073_741_824.0
        }
    }

    private func pollStorage() {
        let home = URL(fileURLWithPath: NSHomeDirectory())
        if let vals = try? home.resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey]),
           let bytes = vals.volumeAvailableCapacityForImportantUsage {
            freeStorageGB = Double(bytes) / 1_000_000_000.0
        }
    }

    private func pollNetworkThroughput() {
        var ifaddr: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifaddr) == 0, let first = ifaddr else { return }
        defer { freeifaddrs(ifaddr) }

        var totalIn: UInt64 = 0
        var totalOut: UInt64 = 0
        var ptr: UnsafeMutablePointer<ifaddrs>? = first

        while let cur = ptr {
            if let namePtr = cur.pointee.ifa_name,
               let addr = cur.pointee.ifa_addr,
               addr.pointee.sa_family == UInt8(AF_LINK),
               let dataPtr = cur.pointee.ifa_data {
                let name = String(cString: namePtr)
                if name.hasPrefix("en") || name.hasPrefix("pdp_ip") {
                    let netData = dataPtr.assumingMemoryBound(to: if_data.self).pointee
                    totalIn &+= UInt64(netData.ifi_ibytes)
                    totalOut &+= UInt64(netData.ifi_obytes)
                }
            }
            ptr = cur.pointee.ifa_next
        }

        let now = CACurrentMediaTime()
        if prevNetSampleTime > 0 && now > prevNetSampleTime {
            let dt = now - prevNetSampleTime
            let dIn = totalIn >= prevNetInBytes ? Double(totalIn - prevNetInBytes) : 0
            let dOut = totalOut >= prevNetOutBytes ? Double(totalOut - prevNetOutBytes) : 0
            netDownKBps = (dIn / 1024.0) / dt
            netUpKBps = (dOut / 1024.0) / dt
            netDownHistory.append(netDownKBps)
            if netDownHistory.count > 60 { netDownHistory.removeFirst() }
        }
        prevNetInBytes = totalIn
        prevNetOutBytes = totalOut
        prevNetSampleTime = now
    }

    private func pollCellularRadio() {
        guard let map = telephony.serviceCurrentRadioAccessTechnology, let raw = map.values.first else {
            cellularRadio = "No Active SIM"
            return
        }
        switch raw {
        case CTRadioAccessTechnologyNR:       cellularRadio = "5G NR (SA)"
        case CTRadioAccessTechnologyNRNSA:    cellularRadio = "5G NR (NSA)"
        case CTRadioAccessTechnologyLTE:      cellularRadio = "4G LTE"
        case CTRadioAccessTechnologyWCDMA:    cellularRadio = "3G WCDMA"
        case CTRadioAccessTechnologyEdge:     cellularRadio = "2G EDGE"
        default:                              cellularRadio = raw.replacingOccurrences(of: "CTRadioAccessTechnology", with: "")
        }
    }

    nonisolated private static func fetchLocalIPv4() -> String? {
        var ifaddr: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifaddr) == 0, let first = ifaddr else { return nil }
        defer { freeifaddrs(ifaddr) }

        var ptr: UnsafeMutablePointer<ifaddrs>? = first
        while let cur = ptr {
            if let addr = cur.pointee.ifa_addr, addr.pointee.sa_family == UInt8(AF_INET),
               let namePtr = cur.pointee.ifa_name {
                let name = String(cString: namePtr)
                if name == "en0" || name == "pdp_ip0" {
                    var hostname = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                    if getnameinfo(addr, socklen_t(addr.pointee.sa_len), &hostname, socklen_t(hostname.count), nil, 0, NI_NUMERICHOST) == 0 {
                        return String(cString: hostname)
                    }
                }
            }
            ptr = cur.pointee.ifa_next
        }
        return nil
    }
}

// MARK: - 10. Black-Box Telemetry Recorder (CSV & JSON Export)

struct TelemetrySample: Codable {
    let timestampISO: String
    let offsetMs: Double
    let batteryPct: Int
    let netWatts: Double?
    let lat: Double?
    let lon: Double?
    let altM: Double?
    let speedMps: Double?
    let headingDeg: Double?
    let totalG: Double
    let vibG: Double
    let magUT: Double
    let pressureHPa: Double?
    let lidarCenterM: Float?
    let mainLux: Double?
    let estSPL: Float
    let cpuPct: Double
    let netDownKBps: Double
    let liveHz: Int
}

@MainActor
final class TelemetryRecorderManager: ObservableObject {
    @Published var isRecording: Bool = false
    @Published var samples: [TelemetrySample] = []
    @Published var csvFileURL: URL? = nil
    @Published var jsonFileURL: URL? = nil

    private var timer: Timer?
    private let isoFormatter: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()

    func startRecording(captureClosure: @escaping @MainActor () -> TelemetrySample) {
        samples.removeAll()
        csvFileURL = nil
        jsonFileURL = nil
        isRecording = true

        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, self.isRecording else { return }
                self.samples.append(captureClosure())
            }
        }
    }

    func stopRecording() {
        isRecording = false
        timer?.invalidate()
        timer = nil
        generateExportFiles()
    }

    private func generateExportFiles() {
        guard !samples.isEmpty else { return }
        let stamp = Int(Date().timeIntervalSince1970)
        let dir = LocalLogLibraryManager.logsDirectoryURL()

        var csv = "timestamp,offset_ms,battery_pct,net_watts,lat,lon,alt_m,speed_mps,heading_deg,total_g,vib_g,mag_ut,pressure_hpa,lidar_m,main_lux,est_spl,cpu_pct,net_down_kbps,live_hz\n"
        for sample in samples {
            csv += csvRow(for: sample) + "\n"
        }
        let csvURL = dir.appendingPathComponent("sensor_hub_\(stamp).csv")
        if (try? csv.write(to: csvURL, atomically: true, encoding: .utf8)) != nil {
            csvFileURL = csvURL
        }

        let jsonURL = dir.appendingPathComponent("sensor_hub_\(stamp).json")
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let jsonData = try? encoder.encode(samples),
           (try? jsonData.write(to: jsonURL)) != nil {
            jsonFileURL = jsonURL
        }
    }

    private func csvRow(for s: TelemetrySample) -> String {
        var cols: [String] = []
        cols.reserveCapacity(19)
        cols.append(s.timestampISO)
        cols.append(String(format: "%.2f", s.offsetMs))
        cols.append("\(s.batteryPct)")
        cols.append(s.netWatts.map { String(format: "%.2f", $0) } ?? "")
        cols.append(s.lat.map { String(format: "%.6f", $0) } ?? "")
        cols.append(s.lon.map { String(format: "%.6f", $0) } ?? "")
        cols.append(s.altM.map { String(format: "%.2f", $0) } ?? "")
        cols.append(s.speedMps.map { String(format: "%.2f", $0) } ?? "")
        cols.append(s.headingDeg.map { String(format: "%.1f", $0) } ?? "")
        cols.append(String(format: "%.4f", s.totalG))
        cols.append(String(format: "%.4f", s.vibG))
        cols.append(String(format: "%.2f", s.magUT))
        cols.append(s.pressureHPa.map { String(format: "%.2f", $0) } ?? "")
        cols.append(s.lidarCenterM.map { String(format: "%.3f", $0) } ?? "")
        cols.append(s.mainLux.map { String(format: "%.1f", $0) } ?? "")
        cols.append(String(format: "%.1f", s.estSPL))
        cols.append(String(format: "%.1f", s.cpuPct))
        cols.append(String(format: "%.1f", s.netDownKBps))
        cols.append("\(s.liveHz)")
        return cols.joined(separator: ",")
    }

    func isoTimestamp(for date: Date) -> String {
        isoFormatter.string(from: date)
    }
}

// MARK: - 10B. GPS-Matched Radio Station Scanner & Live Stream Player

struct RadioStationItem: Identifiable, Sendable {
    let id: String
    let name: String
    let streamURL: String
    let tags: String
    let codec: String
    let bitrate: Int
    let state: String
    let distanceKm: Double?
}

@MainActor
final class RadioStationManager: ObservableObject {
    @Published var isScanning: Bool = false
    @Published var statusText: String = "Tap Scan to find local broadcast streams"
    @Published var stations: [RadioStationItem] = []
    @Published var playingStationID: String? = nil

    private var player: AVPlayer?
    private var scanTask: Task<Void, Never>? = nil
    weak var sharedContext: SharedSensorContext?

    private struct RawStationDTO: Decodable {
        let stationuuid: String?
        let name: String?
        let url_resolved: String?
        let url: String?
        let tags: String?
        let codec: String?
        let bitrate: Int?
        let state: String?
        let geo_lat: Double?
        let geo_long: Double?
    }

    func scanNearbyStations(lat: Double?, lon: Double?, countryCode: String?, state: String?) {
        scanTask?.cancel()
        isScanning = true
        let cc = (countryCode ?? Locale.current.region?.identifier ?? "US").uppercased()
        statusText = state.map { "Scanning stations near \($0), \(cc)..." } ?? "Scanning \(cc) broadcast stations..."

        scanTask = Task { [weak self] in
            guard let self else { return }
            let mirrors = [
                "https://de1.api.radio-browser.info",
                "https://nl1.api.radio-browser.info",
                "https://at1.api.radio-browser.info"
            ]

            var fetched: [RawStationDTO] = []
            for host in mirrors {
                if Task.isCancelled { return }
                var comps = URLComponents(string: "\(host)/json/stations/search")
                var items: [URLQueryItem] = [
                    URLQueryItem(name: "countrycode", value: cc),
                    URLQueryItem(name: "hidebroken", value: "true"),
                    URLQueryItem(name: "order", value: "clickcount"),
                    URLQueryItem(name: "reverse", value: "true"),
                    URLQueryItem(name: "limit", value: "40")
                ]
                if let state, !state.isEmpty {
                    items.append(URLQueryItem(name: "state", value: state))
                }
                comps?.queryItems = items
                guard let url = comps?.url else { continue }

                var req = URLRequest(url: url)
                req.setValue("iPhoneSensorHub/3.0", forHTTPHeaderField: "User-Agent")
                req.timeoutInterval = 8.0

                if let (data, _) = try? await URLSession.shared.data(for: req),
                   let decoded = try? JSONDecoder().decode([RawStationDTO].self, from: data),
                   !decoded.isEmpty {
                    fetched = decoded
                    break
                }
            }

            if fetched.isEmpty {
                for host in mirrors {
                    if Task.isCancelled { return }
                    guard let url = URL(string: "\(host)/json/stations/search?countrycode=\(cc)&hidebroken=true&order=clickcount&reverse=true&limit=35") else { continue }
                    var req = URLRequest(url: url)
                    req.setValue("iPhoneSensorHub/3.0", forHTTPHeaderField: "User-Agent")
                    req.timeoutInterval = 8.0
                    if let (data, _) = try? await URLSession.shared.data(for: req),
                       let decoded = try? JSONDecoder().decode([RawStationDTO].self, from: data),
                       !decoded.isEmpty {
                        fetched = decoded
                        break
                    }
                }
            }

            guard !Task.isCancelled else { return }

            let mapped: [RadioStationItem] = fetched.compactMap { dto in
                guard let stream = dto.url_resolved ?? dto.url, !stream.isEmpty else { return nil }
                let cleanName = (dto.name ?? "Unknown Station").trimmingCharacters(in: .whitespacesAndNewlines)
                let dist: Double?
                if let lat, let lon, let sLat = dto.geo_lat, let sLon = dto.geo_long {
                    dist = Self.haversineKm(lat1: lat, lon1: lon, lat2: sLat, lon2: sLon)
                } else {
                    dist = nil
                }
                return RadioStationItem(
                    id: dto.stationuuid ?? stream,
                    name: cleanName.isEmpty ? "Live Broadcast" : cleanName,
                    streamURL: stream,
                    tags: dto.tags ?? "",
                    codec: dto.codec ?? "MP3",
                    bitrate: dto.bitrate ?? 0,
                    state: dto.state ?? cc,
                    distanceKm: dist
                )
            }

            let sorted = mapped.sorted { a, b in
                switch (a.distanceKm, b.distanceKm) {
                case let (da?, db?): return da < db
                case (_?, nil):      return true
                case (nil, _?):      return false
                default:             return a.bitrate > b.bitrate
                }
            }

            self.stations = sorted
            self.isScanning = false
            self.statusText = sorted.isEmpty
                ? "No stations reached (check internet connection)"
                : "Found \(sorted.count) local broadcast streams (IP)"
        }
    }

    func togglePlay(_ station: RadioStationItem) {
        if playingStationID == station.id {
            stopPlayback()
            return
        }
        guard let url = URL(string: station.streamURL) else { return }
        sharedContext?.acquireResources([.audioOutput], ownerID: "core.radio", label: "IP Radio") { [weak self] in
            self?.stopPlayback()
        }
        try? SharedAudioSessionHelper.configure(category: .playback, mode: .default)

        player?.pause()
        let newPlayer = AVPlayer(playerItem: AVPlayerItem(url: url))
        newPlayer.play()
        player = newPlayer
        playingStationID = station.id
    }

    func stopPlayback() {
        scanTask?.cancel()
        scanTask = nil
        isScanning = false
        player?.pause()
        player = nil
        playingStationID = nil
        sharedContext?.releaseResources(ownerID: "core.radio")
    }

    nonisolated private static func haversineKm(lat1: Double, lon1: Double, lat2: Double, lon2: Double) -> Double {
        let r = 6371.0
        let dLat = (lat2 - lat1) * .pi / 180.0
        let dLon = (lon2 - lon1) * .pi / 180.0
        let a1 = Darwin.sin(dLat / 2.0)
        let a2 = Darwin.sin(dLon / 2.0)
        let a = (a1 * a1) + Darwin.cos(lat1 * .pi / 180.0) * Darwin.cos(lat2 * .pi / 180.0) * (a2 * a2)
        let c = 2.0 * Darwin.atan2(Darwin.sqrt(a), Darwin.sqrt(Swift.max(0.0, 1.0 - a)))
        return r * c
    }
}

// MARK: - 10C. Persistent Local CSV/JSON Log Library & Universal Parser

struct LocalLogFileItem: Identifiable, Hashable {
    let id: URL
    let url: URL
    let name: String
    let ext: String
    let modifiedAt: Date
    let byteSize: Int64
}

struct ParsedDataset {
    let fileName: String
    let fileURL: URL
    let timeLabels: [String]
    let numericColumns: [String]
    let columnValues: [String: [Double]]
    let rowCount: Int
}

@MainActor
final class LocalLogLibraryManager: ObservableObject {
    @Published var files: [LocalLogFileItem] = []

    nonisolated static func logsDirectoryURL() -> URL {
        let docs = FileManager.default.urls(for: .documentDirectory, in: .userDomainMask).first
            ?? FileManager.default.temporaryDirectory
        let dir = docs.appendingPathComponent("SensorLogs", isDirectory: true)
        if !FileManager.default.fileExists(atPath: dir.path) {
            try? FileManager.default.createDirectory(at: dir, withIntermediateDirectories: true)
        }
        return dir
    }

    init() {
        refreshFiles()
    }

    func refreshFiles() {
        let dir = Self.logsDirectoryURL()
        guard let urls = try? FileManager.default.contentsOfDirectory(
            at: dir,
            includingPropertiesForKeys: [.contentModificationDateKey, .fileSizeKey],
            options: [.skipsHiddenFiles]
        ) else {
            files = []
            return
        }

        let mapped: [LocalLogFileItem] = urls.compactMap { url in
            let ext = url.pathExtension.lowercased()
            guard ext == "csv" || ext == "json" || ext == "gpx" || ext == "kml" else { return nil }
            let vals = try? url.resourceValues(forKeys: [.contentModificationDateKey, .fileSizeKey])
            return LocalLogFileItem(
                id: url,
                url: url,
                name: url.lastPathComponent,
                ext: ext.uppercased(),
                modifiedAt: vals?.contentModificationDate ?? Date(),
                byteSize: Int64(vals?.fileSize ?? 0)
            )
        }
        files = mapped.sorted { $0.modifiedAt > $1.modifiedAt }
    }

    func deleteFile(_ item: LocalLogFileItem) {
        try? FileManager.default.removeItem(at: item.url)
        refreshFiles()
    }

    func importExternalFile(from sourceURL: URL) -> LocalLogFileItem? {
        let accessed = sourceURL.startAccessingSecurityScopedResource()
        defer { if accessed { sourceURL.stopAccessingSecurityScopedResource() } }

        let dir = Self.logsDirectoryURL()
        let dest = dir.appendingPathComponent(sourceURL.lastPathComponent)
        if FileManager.default.fileExists(atPath: dest.path) {
            try? FileManager.default.removeItem(at: dest)
        }
        do {
            try FileManager.default.copyItem(at: sourceURL, to: dest)
            refreshFiles()
            return files.first(where: { $0.url == dest })
        } catch {
            return nil
        }
    }

    func parseFile(at url: URL) -> ParsedDataset? {
        let ext = url.pathExtension.lowercased()
        if ext == "csv" { return parseCSV(url: url) }
        if ext == "json" { return parseJSON(url: url) }
        if ext == "gpx" || ext == "kml" { return parseTrackSummary(url: url) }
        return nil
    }

    private func splitCSVLine(_ line: String) -> [String] {
        var result: [String] = []
        var field = ""
        var inQuotes = false
        for ch in line {
            if ch == "\"" {
                inQuotes.toggle()
            } else if ch == "," && !inQuotes {
                result.append(field.trimmingCharacters(in: .whitespacesAndNewlines))
                field = ""
            } else {
                field.append(ch)
            }
        }
        result.append(field.trimmingCharacters(in: .whitespacesAndNewlines))
        return result
    }

    private func parseTrackSummary(url: URL) -> ParsedDataset? {
        guard let text = try? String(contentsOf: url, encoding: .utf8) else { return nil }
        let ext = url.pathExtension.lowercased()
        var lats: [Double] = []
        var lons: [Double] = []
        var labels: [String] = []
        if ext == "gpx" {
            let parts = text.components(separatedBy: "<trkpt ")
            for part in parts.dropFirst() {
                if let lat = extractAttr("lat", in: part), let lon = extractAttr("lon", in: part) {
                    lats.append(lat); lons.append(lon); labels.append("Pt \(lats.count)")
                }
            }
        } else {
            let coordChunks = text.components(separatedBy: "<coordinates>")
            for chunk in coordChunks.dropFirst() {
                let body = chunk.components(separatedBy: "</coordinates>").first ?? ""
                for tok in body.split(whereSeparator: { $0.isWhitespace || $0.isNewline }) {
                    let nums = tok.split(separator: ",").compactMap { Double($0) }
                    if nums.count >= 2 {
                        lons.append(nums[0]); lats.append(nums[1]); labels.append("Pt \(lats.count)")
                    }
                }
            }
        }
        guard !lats.isEmpty else { return nil }
        return ParsedDataset(
            fileName: url.lastPathComponent,
            fileURL: url,
            timeLabels: labels,
            numericColumns: ["latitude", "longitude"],
            columnValues: ["latitude": lats, "longitude": lons],
            rowCount: lats.count
        )
    }

    private func extractAttr(_ name: String, in text: String) -> Double? {
        let key = "\(name)=\""
        guard let r = text.range(of: key) else { return nil }
        let rest = text[r.upperBound...]
        guard let end = rest.firstIndex(of: "\"") else { return nil }
        return Double(rest[..<end])
    }

    private func parseCSV(url: URL) -> ParsedDataset? {
        guard let text = try? String(contentsOf: url, encoding: .utf8) else { return nil }
        let rawLines = text.components(separatedBy: .newlines).filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
        guard rawLines.count >= 2 else { return nil }

        let headers = splitCSVLine(rawLines[0])
        guard !headers.isEmpty else { return nil }

        var colStrings: [[String]] = Array(repeating: [], count: headers.count)
        let dataLines = rawLines.dropFirst()
        for line in dataLines {
            let parts = splitCSVLine(line)
            for i in 0..<headers.count {
                colStrings[i].append(i < parts.count ? parts[i] : "")
            }
        }

        let rowCount = dataLines.count
        var timeLabels: [String] = []
        let timeColIdx = headers.firstIndex {
            let l = $0.lowercased()
            return l.contains("time") || l.contains("elapsed") || l == "t"
        }

        if let tIdx = timeColIdx {
            timeLabels = colStrings[tIdx].enumerated().map { idx, val in
                if let sec = Double(val) { return String(format: "%.2fs", sec) }
                return val.isEmpty ? "#\(idx)" : val
            }
        } else {
            timeLabels = (0..<rowCount).map { "Row \($0 + 1)" }
        }

        var numericCols: [String] = []
        var colVals: [String: [Double]] = [:]

        for (i, header) in headers.enumerated() {
            if i == timeColIdx && header.lowercased().contains("timestamp") { continue }
            var nums: [Double] = []
            var validCount = 0
            for raw in colStrings[i] {
                if let d = Double(raw), d.isFinite {
                    nums.append(d)
                    validCount += 1
                } else {
                    nums.append(nums.last ?? 0.0)
                }
            }
            if validCount > 0 {
                numericCols.append(header)
                colVals[header] = nums
            }
        }

        guard !numericCols.isEmpty else { return nil }
        return ParsedDataset(
            fileName: url.lastPathComponent,
            fileURL: url,
            timeLabels: timeLabels,
            numericColumns: numericCols,
            columnValues: colVals,
            rowCount: rowCount
        )
    }

    private func parseJSON(url: URL) -> ParsedDataset? {
        guard let data = try? Data(contentsOf: url),
              let raw = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]],
              !raw.isEmpty else { return nil }

        var allKeysSet = Set<String>()
        for obj in raw {
            for k in obj.keys { allKeysSet.insert(k) }
        }
        let sortedKeys = allKeysSet.sorted()
        let timeKey = sortedKeys.first {
            let l = $0.lowercased()
            return l.contains("time") || l.contains("elapsed") || l.contains("iso")
        }

        let timeLabels: [String] = raw.enumerated().map { idx, obj in
            if let tk = timeKey, let val = obj[tk] {
                if let d = val as? Double { return String(format: "%.2fs", d) }
                if let s = val as? String { return s }
            }
            return "Row \(idx + 1)"
        }

        var numericCols: [String] = []
        var colVals: [String: [Double]] = [:]

        for key in sortedKeys {
            var nums: [Double] = []
            var validCount = 0
            for obj in raw {
                if let num = obj[key] as? NSNumber, CFGetTypeID(num) != CFBooleanGetTypeID(), num.doubleValue.isFinite {
                    nums.append(num.doubleValue)
                    validCount += 1
                } else {
                    nums.append(nums.last ?? 0.0)
                }
            }
            if validCount > 0 {
                numericCols.append(key)
                colVals[key] = nums
            }
        }

        guard !numericCols.isEmpty else { return nil }
        return ParsedDataset(
            fileName: url.lastPathComponent,
            fileURL: url,
            timeLabels: timeLabels,
            numericColumns: numericCols,
            columnValues: colVals,
            rowCount: raw.count
        )
    }
}

// MARK: - 10D. 13.56 MHz NFC & HF RFID Scanner, Tag Writer & Custom APDU/HCE Lab

enum NFCPayloadProfile: String, CaseIterable, Identifiable {
    case tapToPay = "Tap-to-Pay (EMV)"
    case transitPass = "Transit Pass"
    case accessKey = "Access Key"
    case loyaltyPass = "Loyalty Pass"
    case customText = "Custom NDEF"

    var id: String { rawValue }

    var defaultAIDHex: String {
        switch self {
        case .tapToPay:    return "A0000000031010"
        case .transitPass: return "A0000000041010"
        case .accessKey:   return "F0010203040506"
        case .loyaltyPass: return "F04C4F59414C54"
        case .customText:  return "D2760000850101"
        }
    }

    var mimeType: String {
        switch self {
        case .tapToPay:    return "application/vnd.emv.token"
        case .transitPass: return "application/vnd.transit.pass"
        case .accessKey:   return "application/vnd.access.key"
        case .loyaltyPass: return "application/vnd.loyalty.pass"
        case .customText:  return "text/plain"
        }
    }
}

struct ScannedRFTagItem: Identifiable, Sendable {
    let id = UUID()
    let standard: String
    let frequencyMHz: String
    let uidHex: String
    let details: String
    let ndefSummary: String
    let scannedAt: Date
}

@MainActor
final class NFCRFIDManager: NSObject, ObservableObject, NFCTagReaderSessionDelegate, NFCNDEFReaderSessionDelegate {
    @Published var isHardwareAvailable: Bool = NFCNDEFReaderSession.readingAvailable
    @Published var isSessionActive: Bool = false
    @Published var statusText: String = NFCNDEFReaderSession.readingAvailable
        ? "13.56 MHz HF NFC/RFID Radio Ready"
        : "NFC Radio Unavailable (Simulator / Unsupported Device)"

    @Published var scannedTags: [ScannedRFTagItem] = []
    @Published var selectedProfile: NFCPayloadProfile = .accessKey
    @Published var customAIDHex: String = NFCPayloadProfile.accessKey.defaultAIDHex
    @Published var customPayloadText: String = "KEY-01-LAB-ACCESS"
    @Published var generatedAPDUHex: String = ""

    private var tagSession: NFCTagReaderSession?
    private var ndefWriteSession: NFCNDEFReaderSession?
    private var pendingWriteMessage: NFCNDEFMessage?
    weak var sharedContext: SharedSensorContext?

    override init() {
        super.init()
        rebuildCustomAPDU()
    }

    func selectProfile(_ profile: NFCPayloadProfile) {
        selectedProfile = profile
        customAIDHex = profile.defaultAIDHex
        switch profile {
        case .tapToPay:    customPayloadText = "EMV-TOKEN-TEST-0001"
        case .transitPass: customPayloadText = "TRANSIT-ZONE-1-PASS"
        case .accessKey:   customPayloadText = "KEY-01-LAB-ACCESS"
        case .loyaltyPass: customPayloadText = "MEMBER-ID-849201"
        case .customText:  customPayloadText = "SENSORHUB-13.56MHZ"
        }
        rebuildCustomAPDU()
    }

    func rebuildCustomAPDU() {
        let cleanAID = customAIDHex.uppercased().filter { "0123456789ABCDEF".contains($0) }
        let aidByteLen = cleanAID.count / 2
        let lcHex = String(format: "%02X", aidByteLen)
        let selectAPDU = "00 A4 04 00 \(lcHex) \(chunkHex(cleanAID)) 00"
        let payloadHex = Data(customPayloadText.utf8).map { String(format: "%02X", $0) }.joined(separator: " ")
        generatedAPDUHex = "SELECT: \(selectAPDU)\nDATA:   \(payloadHex) 90 00"
    }

    private func chunkHex(_ hex: String) -> String {
        var out: [String] = []
        var idx = hex.startIndex
        while idx < hex.endIndex {
            let next = hex.index(idx, offsetBy: 2, limitedBy: hex.endIndex) ?? hex.endIndex
            out.append(String(hex[idx..<next]))
            idx = next
        }
        return out.joined(separator: " ")
    }

    // MARK: 13.56 MHz RFID / NFC Multi-Protocol Reader (ISO 14443 / ISO 15693 / MIFARE / FeliCa)

    func stop() {
        tagSession?.invalidate()
        tagSession = nil
        ndefWriteSession?.invalidate()
        ndefWriteSession = nil
        pendingWriteMessage = nil
        isSessionActive = false
        sharedContext?.releaseResources(ownerID: "core.nfcRfid")
    }

    func startRFIDTagScan() {
        guard NFCTagReaderSession.readingAvailable else {
            statusText = "13.56 MHz NFC/RFID reader unavailable on this device"
            return
        }
        sharedContext?.acquireResources([.nfc], ownerID: "core.nfcRfid", label: "NFC / RFID") { [weak self] in
            self?.stop()
        }
        tagSession?.invalidate()
        ndefWriteSession?.invalidate()
        ndefWriteSession = nil
        let session = NFCTagReaderSession(
            pollingOption: [.iso14443, .iso15693, .iso18092],
            delegate: self,
            queue: nil
        )
        session?.alertMessage = "Hold top of iPhone within 4 cm of a 13.56 MHz NFC or HF RFID tag."
        session?.begin()
        tagSession = session
        isSessionActive = true
        statusText = "Polling 13.56 MHz field (ISO 14443 / 15693 / 18092)..."
    }

    // MARK: Write Custom NDEF Payload to Physical 13.56 MHz Tag

    func writeCustomPayloadToTag() {
        guard NFCNDEFReaderSession.readingAvailable else {
            statusText = "NFC Writer unavailable on this device"
            return
        }
        let cleanAID = customAIDHex.uppercased().filter { "0123456789ABCDEF".contains($0) }
        guard !cleanAID.isEmpty && cleanAID.count % 2 == 0 else {
            statusText = "AID must be non-empty even-length hex bytes."
            return
        }
        rebuildCustomAPDU()
        sharedContext?.acquireResources([.nfc], ownerID: "core.nfcRfid", label: "NFC Writer") { [weak self] in
            self?.stop()
        }

        let mimeData = Data(selectedProfile.mimeType.utf8)
        let payloadBytes = Data("\(cleanAID)|\(customPayloadText)".utf8)
        let record: NFCNDEFPayload
        if selectedProfile == .customText {
            record = NFCNDEFPayload.wellKnownTypeTextPayload(string: customPayloadText, locale: Locale(identifier: "en"))
                ?? NFCNDEFPayload(format: .media, type: mimeData, identifier: Data(), payload: payloadBytes)
        } else {
            record = NFCNDEFPayload(format: .media, type: mimeData, identifier: Data(), payload: payloadBytes)
        }

        pendingWriteMessage = NFCNDEFMessage(records: [record])
        tagSession?.invalidate()
        tagSession = nil
        ndefWriteSession?.invalidate()
        let session = NFCNDEFReaderSession(delegate: self, queue: nil, invalidateAfterFirstRead: false)
        session.alertMessage = "Hold writable 13.56 MHz tag near top of iPhone to output \(selectedProfile.rawValue)."
        session.begin()
        ndefWriteSession = session
        isSessionActive = true
        statusText = "Ready to write \(selectedProfile.rawValue) over 13.56 MHz..."
    }

    func triggerActiveHCECheck() {
        rebuildCustomAPDU()
        statusText = "HCE Frame Ready (\(selectedProfile.rawValue)). Note: Direct contactless card emulation (CardSession) requires Apple's restricted com.apple.developer.nfc.hce entitlement; use Write 13.56 MHz Tag to output onto physical tokens."
    }

    // MARK: NFCTagReaderSessionDelegate

    nonisolated func tagReaderSessionDidBecomeActive(_ session: NFCTagReaderSession) {
        Task { @MainActor [weak self] in
            self?.isSessionActive = true
        }
    }

    nonisolated func tagReaderSession(_ session: NFCTagReaderSession, didInvalidateWithError error: Error) {
        let msg = error.localizedDescription
        Task { @MainActor [weak self] in
            guard let self else { return }
            self.tagSession = nil
            if self.ndefWriteSession == nil {
                self.isSessionActive = false
                self.sharedContext?.releaseResources(ownerID: "core.nfcRfid")
            }
            if !msg.lowercased().contains("canceled") && !msg.lowercased().contains("first") {
                self.statusText = "RFID Session Ended: \(msg)"
            }
        }
    }

    nonisolated func tagReaderSession(_ session: NFCTagReaderSession, didDetect tags: [NFCTag]) {
        guard let tag = tags.first else { return }
        session.connect(to: tag) { [weak self] err in
            if let err {
                session.invalidate(errorMessage: "Tag connection failed: \(err.localizedDescription)")
                return
            }

            let standard: String
            let uidData: Data
            let extraInfo: String

            switch tag {
            case .iso7816(let t):
                standard = "ISO 14443-4 / ISO 7816"
                uidData = t.identifier
                extraInfo = "AID: \(t.initialSelectedAID)"
            case .iso15693(let t):
                standard = "ISO 15693 (HF RFID)"
                uidData = t.identifier
                extraInfo = "IC Mfr: 0x\(String(format: "%02X", t.icManufacturerCode))"
            case .miFare(let t):
                standard = "MIFARE (ISO 14443-A)"
                uidData = t.identifier
                extraInfo = "Family: \(t.mifareFamily.rawValue)"
            case .feliCa(let t):
                standard = "FeliCa (ISO 18092)"
                uidData = t.currentIDm
                let sysHex = t.currentSystemCode.map { String(format: "%02X", $0) }.joined()
                extraInfo = "SysCode: \(sysHex)"
            @unknown default:
                standard = "13.56 MHz HF Tag"
                uidData = Data()
                extraInfo = "Generic"
            }

            let uidHex = uidData.map { String(format: "%02X", $0) }.joined(separator: ":")
            let ndefCapable: NFCNDEFTag? = {
                switch tag {
                case .iso7816(let t):  return t
                case .iso15693(let t): return t
                case .miFare(let t):   return t
                case .feliCa(let t):   return t
                @unknown default:      return nil
                }
            }()

            if let ndefTag = ndefCapable {
                ndefTag.readNDEF { message, _ in
                    let summary: String
                    if let recs = message?.records, !recs.isEmpty {
                        summary = recs.compactMap { rec in
                            String(data: rec.payload, encoding: .utf8)?.trimmingCharacters(in: .controlCharacters)
                        }.joined(separator: " | ")
                    } else {
                        summary = "Raw RFID / No NDEF Records"
                    }
                    session.alertMessage = "Detected \(standard) [\(uidHex)]"
                    session.invalidate()

                    let item = ScannedRFTagItem(
                        standard: standard,
                        frequencyMHz: "13.56 MHz",
                        uidHex: uidHex.isEmpty ? "N/A" : uidHex,
                        details: extraInfo,
                        ndefSummary: summary.isEmpty ? "Binary Payload" : summary,
                        scannedAt: Date()
                    )
                    Task { @MainActor [weak self] in
                        self?.scannedTags.insert(item, at: 0)
                        self?.statusText = "Captured \(standard) UID \(item.uidHex)"
                    }
                }
            } else {
                session.invalidate()
                let item = ScannedRFTagItem(
                    standard: standard,
                    frequencyMHz: "13.56 MHz",
                    uidHex: uidHex.isEmpty ? "N/A" : uidHex,
                    details: extraInfo,
                    ndefSummary: "Non-NDEF RFID",
                    scannedAt: Date()
                )
                Task { @MainActor [weak self] in
                    self?.scannedTags.insert(item, at: 0)
                    self?.statusText = "Captured \(standard) UID \(item.uidHex)"
                }
            }
        }
    }

    // MARK: NFCNDEFReaderSessionDelegate (Tag Writer)

    nonisolated func readerSessionDidBecomeActive(_ session: NFCNDEFReaderSession) {}

    nonisolated func readerSession(_ session: NFCNDEFReaderSession, didInvalidateWithError error: Error) {
        let msg = error.localizedDescription
        Task { @MainActor [weak self] in
            guard let self else { return }
            self.ndefWriteSession = nil
            if self.tagSession == nil {
                self.isSessionActive = false
                self.sharedContext?.releaseResources(ownerID: "core.nfcRfid")
            }
            if !msg.lowercased().contains("canceled") {
                self.statusText = "NFC Write Session: \(msg)"
            }
        }
    }

    nonisolated func readerSession(_ session: NFCNDEFReaderSession, didDetectNDEFs messages: [NFCNDEFMessage]) {}

    nonisolated func readerSession(_ session: NFCNDEFReaderSession, didDetect tags: [NFCNDEFTag]) {
        guard let tag = tags.first else { return }
        session.connect(to: tag) { [weak self] err in
            if let err {
                session.invalidate(errorMessage: "Connect error: \(err.localizedDescription)")
                return
            }
            tag.queryNDEFStatus { status, _, queryErr in
                if let queryErr {
                    session.invalidate(errorMessage: "Query error: \(queryErr.localizedDescription)")
                    return
                }
                guard status == .readWrite else {
                    session.invalidate(errorMessage: "Tag is read-only or not NDEF formatted.")
                    return
                }
                Task { @MainActor [weak self] in
                    guard let msg = self?.pendingWriteMessage else {
                        session.invalidate(errorMessage: "No payload queued.")
                        return
                    }
                    tag.writeNDEF(msg) { writeErr in
                        if let writeErr {
                            session.invalidate(errorMessage: "Write failed: \(writeErr.localizedDescription)")
                        } else {
                            session.alertMessage = "13.56 MHz Payload Written Successfully."
                            session.invalidate()
                            Task { @MainActor [weak self] in
                                self?.statusText = "Wrote \(self?.selectedProfile.rawValue ?? "NDEF") to 13.56 MHz tag."
                            }
                        }
                    }
                }
            }
        }
    }
}

// MARK: - 10E. Optical Torch, 1–60 Hz Strobe RPM Tachometer & Morse TX Lab (Merged)

@MainActor
final class FlashlightLabManager: ObservableObject {
    @Published var isHardwareAvailable: Bool = false
    @Published var isTorchOn: Bool = false
    @Published var brightness: Double = 0.75 {
        didSet {
            if isTorchOn && !isStrobeActive && !isMorseActive {
                if !SharedTorchHelper.setTorch(on: true, level: Float(brightness), device: cachedDevice) {
                    statusText = "Torch unavailable or locked"
                }
            }
        }
    }
    @Published var isStrobeActive: Bool = false
    @Published var strobeHz: Double = 10.0
    @Published var strobeDutyCycle: Double = 0.25
    @Published var isMorseActive: Bool = false
    @Published var morseMessage: String = "SOS"
    @Published var morseWPM: Double = 10.0
    @Published var activeMorseSymbol: String = "--"
    @Published var lightboxKelvin: Double = 5500.0
    @Published var statusText: String = "Torch Standby"

    var isAnyTorchModeActive: Bool {
        isTorchOn || isStrobeActive || isMorseActive
    }

    var strobeRPM: Double { strobeHz * 60.0 }

    private var pulseTask: Task<Void, Never>? = nil
    private var torchGeneration: Int = 0
    private let cachedDevice: AVCaptureDevice?
    weak var sharedContext: SharedSensorContext?

    private static let morseTable: [Character: String] = [
        "A": ".-", "B": "-...", "C": "-.-.", "D": "-..", "E": ".", "F": "..-.",
        "G": "--.", "H": "....", "I": "..", "J": ".---", "K": "-.-", "L": ".-..",
        "M": "--", "N": "-.", "O": "---", "P": ".--.", "Q": "--.-", "R": ".-.",
        "S": "...", "T": "-", "U": "..-", "V": "...-", "W": ".--", "X": "-..-",
        "Y": "-.--", "Z": "--..",
        "0": "-----", "1": ".----", "2": "..---", "3": "...--", "4": "....-",
        "5": ".....", "6": "-....", "7": "--...", "8": "---..", "9": "----."
    ]

    init() {
        cachedDevice = AVCaptureDevice.default(for: .video)
        isHardwareAvailable = cachedDevice?.hasTorch ?? false
    }

    func multiplyStrobe(_ factor: Double) {
        strobeHz = Swift.max(1.0, Swift.min(60.0, strobeHz * factor))
        if isStrobeActive {
            statusText = String(format: "Strobe %.2f Hz (%.0f RPM)", strobeHz, strobeRPM)
        }
    }

    func toggleTorch() {
        if isTorchOn && !isStrobeActive && !isMorseActive {
            stopAll()
        } else {
            stopAll(releaseLease: false)
            guard isHardwareAvailable else {
                statusText = "Rear LED Torch unavailable (Simulator/No Flash)"
                return
            }
            sharedContext?.acquireResources([.torch], ownerID: "core.flashlight", label: "Torch") { [weak self] in
                self?.stopAll()
            }
            isTorchOn = SharedTorchHelper.setTorch(on: true, level: Float(brightness), device: cachedDevice)
            statusText = isTorchOn
                ? String(format: "Steady Torch Active (%.0f%%)", brightness * 100)
                : "Torch failed to engage"
            if !isTorchOn {
                sharedContext?.releaseResources(ownerID: "core.flashlight")
            }
        }
    }

    func toggleStrobe() {
        if isStrobeActive {
            stopAll()
        } else {
            stopAll(releaseLease: false)
            guard isHardwareAvailable else {
                statusText = "Rear LED Torch unavailable (Simulator/No Flash)"
                return
            }
            sharedContext?.acquireResources([.torch], ownerID: "core.flashlight", label: "Strobe RPM") { [weak self] in
                self?.stopAll()
            }
            torchGeneration &+= 1
            let gen = torchGeneration
            isStrobeActive = true
            statusText = String(format: "Strobe %.2f Hz (%.0f RPM)", strobeHz, strobeRPM)
            startStrobeLoop(generation: gen)
        }
    }

    private func startStrobeLoop(generation gen: Int) {
        pulseTask?.cancel()
        pulseTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                guard let self, self.torchGeneration == gen, self.isStrobeActive else { break }
                // Read live parameters inside loop so slider drags never cancel/respawn tasks.
                let hz = Swift.max(1.0, Swift.min(60.0, self.strobeHz))
                let duty = Swift.max(0.10, Swift.min(0.80, self.strobeDutyCycle))
                let period = 1.0 / hz
                let onNs = UInt64(Swift.max(0.002, period * duty) * 1_000_000_000.0)
                let offNs = UInt64(Swift.max(0.002, period * (1.0 - duty)) * 1_000_000_000.0)
                let level = Float(self.brightness)

                self.isTorchOn = true
                _ = SharedTorchHelper.setTorch(on: true, level: level, device: self.cachedDevice)
                try? await Task.sleep(nanoseconds: onNs)
                if Task.isCancelled || self.torchGeneration != gen || !self.isStrobeActive { break }
                self.isTorchOn = false
                _ = SharedTorchHelper.setTorch(on: false, level: 0, device: self.cachedDevice)
                try? await Task.sleep(nanoseconds: offNs)
            }
            // Only turn off torch if this generation still owns it.
            if let self, self.torchGeneration == gen {
                self.isTorchOn = false
                _ = SharedTorchHelper.setTorch(on: false, level: 0, device: self.cachedDevice)
            }
        }
    }

    func toggleMorse(presetText: String? = nil) {
        if let presetText { morseMessage = presetText }
        if isMorseActive && presetText == nil {
            stopAll()
            return
        }
        stopAll(releaseLease: false)
        guard isHardwareAvailable else {
            statusText = "Rear LED Torch unavailable (Simulator/No Flash)"
            return
        }
        let clean = morseMessage.uppercased().trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else {
            statusText = "Enter text for Morse transmission"
            return
        }
        sharedContext?.acquireResources([.torch], ownerID: "core.flashlight", label: "Morse TX") { [weak self] in
            self?.stopAll()
        }
        torchGeneration &+= 1
        let gen = torchGeneration
        isMorseActive = true
        statusText = "Transmitting Optical Morse: \(clean)"

        let unitSec = 1.2 / Swift.max(5.0, Swift.min(25.0, morseWPM))
        let unitNs = UInt64(unitSec * 1_000_000_000.0)

        pulseTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                guard let self, self.torchGeneration == gen, self.isMorseActive else { break }
                for ch in clean {
                    if Task.isCancelled || self.torchGeneration != gen || !self.isMorseActive { break }
                    if ch == " " {
                        self.activeMorseSymbol = "SPACE"
                        try? await Task.sleep(nanoseconds: unitNs * 4)
                        continue
                    }
                    guard let code = Self.morseTable[ch] else { continue }
                    self.activeMorseSymbol = "\(ch) (\(code))"
                    for sym in code {
                        if Task.isCancelled || self.torchGeneration != gen || !self.isMorseActive { break }
                        let durUnits: UInt64 = (sym == "-") ? 3 : 1
                        self.isTorchOn = true
                        _ = SharedTorchHelper.setTorch(on: true, level: Float(self.brightness), device: self.cachedDevice)
                        try? await Task.sleep(nanoseconds: unitNs * durUnits)
                        if Task.isCancelled || self.torchGeneration != gen || !self.isMorseActive { break }
                        self.isTorchOn = false
                        _ = SharedTorchHelper.setTorch(on: false, level: 0, device: self.cachedDevice)
                        try? await Task.sleep(nanoseconds: unitNs)
                    }
                    try? await Task.sleep(nanoseconds: unitNs * 2)
                }
                if Task.isCancelled || self.torchGeneration != gen || !self.isMorseActive { break }
                self.activeMorseSymbol = "PAUSE"
                try? await Task.sleep(nanoseconds: unitNs * 6)
            }
            if let self, self.torchGeneration == gen {
                self.isTorchOn = false
                _ = SharedTorchHelper.setTorch(on: false, level: 0, device: self.cachedDevice)
            }
        }
    }

    func stopAll(releaseLease: Bool = true) {
        torchGeneration &+= 1
        pulseTask?.cancel()
        pulseTask = nil
        isStrobeActive = false
        isMorseActive = false
        isTorchOn = false
        activeMorseSymbol = "--"
        _ = SharedTorchHelper.setTorch(on: false, level: 0, device: cachedDevice)
        statusText = "Torch Standby"
        if releaseLease {
            sharedContext?.releaseResources(ownerID: "core.flashlight")
        }
    }
}

// MARK: - 10F. Satellite Readiness & LEO/GNSS Orbital Aiming Radar Manager

struct TrackedSatellite: Identifiable, Sendable {
    let id: String
    let name: String
    let constellation: String
    let azimuthDeg: Double
    let elevationDeg: Double
    let slantRangeKm: Double
    let isEmergencyRelay: Bool
}

@MainActor
final class SatelliteRadarManager: ObservableObject {
    @Published var hardwareSupportsSatellite: Bool = false
    @Published var hardwareModelLabel: String = "iPhone"
    @Published var trackedSatellites: [TrackedSatellite] = []
    @Published var primaryTarget: TrackedSatellite? = nil
    @Published var alignmentDeltaDeg: Double? = nil
    @Published var isAlignedWithTarget: Bool = false
    @Published var statusText: String = "Computing overhead orbital geometry..."

    private struct OrbitalSeed {
        let id: String
        let name: String
        let constellation: String
        let inclinationDeg: Double
        let altitudeKm: Double
        let periodMin: Double
        let raanDeg: Double
        let phaseDeg: Double
        let isRelay: Bool
    }

    // Representative Globalstar LEO (52 deg, ~1414 km) & Dual-Freq GPS/Galileo MEO orbits
    private let seeds: [OrbitalSeed] = [
        OrbitalSeed(id: "GS-073", name: "Globalstar M073", constellation: "Globalstar LEO", inclinationDeg: 52.0, altitudeKm: 1414, periodMin: 114.0, raanDeg: 15, phaseDeg: 20, isRelay: true),
        OrbitalSeed(id: "GS-081", name: "Globalstar M081", constellation: "Globalstar LEO", inclinationDeg: 52.0, altitudeKm: 1414, periodMin: 114.0, raanDeg: 105, phaseDeg: 140, isRelay: true),
        OrbitalSeed(id: "GS-092", name: "Globalstar M092", constellation: "Globalstar LEO", inclinationDeg: 52.0, altitudeKm: 1414, periodMin: 114.0, raanDeg: 195, phaseDeg: 255, isRelay: true),
        OrbitalSeed(id: "GS-097", name: "Globalstar M097", constellation: "Globalstar LEO", inclinationDeg: 52.0, altitudeKm: 1414, periodMin: 114.0, raanDeg: 285, phaseDeg: 45, isRelay: true),
        OrbitalSeed(id: "GPS-G14", name: "GPS III SV04 (L5)", constellation: "GPS MEO", inclinationDeg: 55.0, altitudeKm: 20180, periodMin: 717.9, raanDeg: 60, phaseDeg: 110, isRelay: false),
        OrbitalSeed(id: "GPS-G23", name: "GPS III SV06 (L5)", constellation: "GPS MEO", inclinationDeg: 55.0, altitudeKm: 20180, periodMin: 717.9, raanDeg: 220, phaseDeg: 300, isRelay: false),
        OrbitalSeed(id: "GAL-E19", name: "Galileo FOC-19", constellation: "Galileo MEO", inclinationDeg: 56.0, altitudeKm: 23222, periodMin: 844.7, raanDeg: 140, phaseDeg: 185, isRelay: false)
    ]

    init() {
        detectHardwareSupport()
    }

    private func detectHardwareSupport() {
        var sys = utsname()
        uname(&sys)
        let id = withUnsafePointer(to: &sys.machine) {
            $0.withMemoryRebound(to: CChar.self, capacity: 1) { String(cString: $0) }
        }
        hardwareModelLabel = id
        // iPhone 14 series (iPhone14,7 / iPhone14,8 / iPhone15,2+) and newer support Globalstar satellite messaging/SOS
        if id.hasPrefix("iPhone15,") || id.hasPrefix("iPhone16,") || id.hasPrefix("iPhone17,") || id.hasPrefix("iPhone18,")
            || id == "iPhone14,7" || id == "iPhone14,8" {
            hardwareSupportsSatellite = true
        } else {
            hardwareSupportsSatellite = false
        }
    }

    func updateGeometry(latDeg: Double?, lonDeg: Double?, date: Date, phoneAzDeg: Double?, phonePitchDeg: Double) {
        let obsLat = latDeg ?? 45.14
        let obsLon = lonDeg ?? -93.15
        let minutesSinceEpoch = date.timeIntervalSince1970 / 60.0
        let degToRad = Double.pi / 180.0
        let radToDeg = 180.0 / Double.pi
        let earthR = 6371.0

        var visible: [TrackedSatellite] = []

        for s in seeds {
            let meanMotionDegPerMin = 360.0 / s.periodMin
            let uRad = ((s.phaseDeg + minutesSinceEpoch * meanMotionDegPerMin).truncatingRemainder(dividingBy: 360.0)) * degToRad
            let incRad = s.inclinationDeg * degToRad
            let earthRotDeg = (minutesSinceEpoch * 0.25068447).truncatingRemainder(dividingBy: 360.0)
            let raanEffRad = ((s.raanDeg - earthRotDeg).truncatingRemainder(dividingBy: 360.0)) * degToRad

            let subLatRad = Darwin.asin(Swift.max(-1.0, Swift.min(1.0, Darwin.sin(incRad) * Darwin.sin(uRad))))
            let subLonOffsetRad = Darwin.atan2(Darwin.cos(incRad) * Darwin.sin(uRad), Darwin.cos(uRad))
            var subLonDeg = (raanEffRad + subLonOffsetRad) * radToDeg
            while subLonDeg > 180 { subLonDeg -= 360 }
            while subLonDeg < -180 { subLonDeg += 360 }

            let lat1 = obsLat * degToRad
            let lon1 = obsLon * degToRad
            let lat2 = subLatRad
            let lon2 = subLonDeg * degToRad
            let dLon = lon2 - lon1

            let cosGamma = Swift.max(-1.0, Swift.min(1.0, Darwin.sin(lat1) * Darwin.sin(lat2) + Darwin.cos(lat1) * Darwin.cos(lat2) * Darwin.cos(dLon)))
            let gamma = Darwin.acos(cosGamma)
            let rSat = earthR + s.altitudeKm

            let slant = Darwin.sqrt((earthR * earthR) + (rSat * rSat) - (2.0 * earthR * rSat * cosGamma))
            let sinEl = (rSat * cosGamma - earthR) / Swift.max(slant, 1.0)
            let elDeg = Darwin.asin(Swift.max(-1.0, Swift.min(1.0, sinEl))) * radToDeg

            let yAz = Darwin.sin(dLon) * Darwin.cos(lat2)
            let xAz = Darwin.cos(lat1) * Darwin.sin(lat2) - Darwin.sin(lat1) * Darwin.cos(lat2) * Darwin.cos(dLon)
            var azDeg = Darwin.atan2(yAz, xAz) * radToDeg
            if azDeg < 0 { azDeg += 360.0 }

            if elDeg >= 5.0 {
                visible.append(TrackedSatellite(
                    id: s.id,
                    name: s.name,
                    constellation: s.constellation,
                    azimuthDeg: azDeg,
                    elevationDeg: elDeg,
                    slantRangeKm: slant,
                    isEmergencyRelay: s.isRelay
                ))
            }
        }

        visible.sort { $0.elevationDeg > $1.elevationDeg }
        trackedSatellites = visible
        primaryTarget = visible.first(where: { $0.isEmergencyRelay }) ?? visible.first

        if let target = primaryTarget, let az = phoneAzDeg {
            let rawAzDiff = abs(target.azimuthDeg - az)
            let azDiff = Swift.min(rawAzDiff, 360.0 - rawAzDiff)
            let aimPitch = Swift.max(0.0, Swift.min(90.0, phonePitchDeg))
            let elDiff = abs(target.elevationDeg - aimPitch)
            let combined = Darwin.sqrt((azDiff * azDiff) + (elDiff * elDiff))
            alignmentDeltaDeg = combined
            isAlignedWithTarget = combined <= 14.0
            statusText = isAlignedWithTarget
                ? "Clear Sky Window Aligned with \(target.name)"
                : String(format: "Aim toward Az %.0f deg / El %.0f deg (%@)", target.azimuthDeg, target.elevationDeg, target.name)
        } else if primaryTarget == nil {
            alignmentDeltaDeg = nil
            isAlignedWithTarget = false
            statusText = "No modeled satellites above 5 deg elevation right now"
        } else {
            alignmentDeltaDeg = nil
            isAlignedWithTarget = false
            statusText = "Awaiting compass heading for satellite aiming"
        }
    }
}
            
