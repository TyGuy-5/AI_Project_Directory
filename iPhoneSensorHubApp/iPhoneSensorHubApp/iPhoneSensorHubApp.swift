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
import Accelerate
import Network
import Darwin
import UIKit
import simd
import UniformTypeIdentifiers

// MARK: - App Entry Point

@main
struct iPhoneSensorHubApp: App {
    var body: some Scene {
        WindowGroup {
            SensorHubDashboardView()
                .preferredColorScheme(.light)
        }
    }
}

// MARK: - Apple HIG Design Tokens

enum HIGTheme {
    static let canvas = Color(red: 0.04, green: 0.05, blue: 0.08)
    static let cardSurface = Color(red: 0.10, green: 0.12, blue: 0.16)
    static let wellSurface = Color(red: 0.06, green: 0.07, blue: 0.10)
    static let hairline = Color.white.opacity(0.12)
    static let primaryText = Color.white
    static let secondaryText = Color(white: 0.72)
    static let minTap: CGFloat = 44.0
}

// MARK: - Widget Customization & Persistence Store

enum SensorWidgetID: String, CaseIterable, Identifiable, Codable {
    case atomicTime
    case skyMap
    case powerPMU
    case opticalDepth
    case gnssLocation
    case motionIMU
    case headphoneIMU
    case acousticFFT
    case tapticLab
    case computeNet
    case radiosBLE

    var id: String { rawValue }

    var title: String {
        switch self {
        case .atomicTime:   return "Atomic Time, Sun & Moon"
        case .skyMap:       return "Star Map & Celestial Sky"
        case .powerPMU:     return "Power & PMU Wattage"
        case .opticalDepth: return "Optical, LiDAR & TrueDepth"
        case .gnssLocation: return "GNSS, Compass & Sky"
        case .motionIMU:    return "IMU, EMF & Barometer"
        case .headphoneIMU: return "AirPods Spatial IMU"
        case .acousticFFT:  return "Acoustic FFT, Lock-In & Tuner"
        case .tapticLab:    return "Taptic Resonance Lab"
        case .computeNet:   return "CPU, Net Speed & ProMotion"
        case .radiosBLE:    return "Radios, Station Scan & BLE"
        }
    }

    var subtitle: String {
        switch self {
        case .atomicTime:   return "SNTP atomic clock, Sun & Moon phase"
        case .skyMap:       return "Live GPS + IMU interactive planetarium"
        case .powerPMU:     return "Live wattage graph, IOKit PMU, thermals"
        case .opticalDepth: return "LiDAR, 4-lens Lux/Tint/Mireds, TrueDepth"
        case .gnssLocation: return "Dual-frequency GPS, altitude, true north"
        case .motionIMU:    return "Seismograph, EMF, barometer + CSV log"
        case .headphoneIMU: return "Head pitch, roll, yaw via AirPods IMU"
        case .acousticFFT:  return "48-band FFT, lock-in amp, tuner + log"
        case .tapticLab:    return "Continuous drive, sweeps, patterns, BPM"
        case .computeNet:   return "6-core CPU, live KB/s net, live OLED Hz"
        case .radiosBLE:    return "Local radio scan, BLE 5.3, LAN, proximity"
        }
    }

    var icon: String {
        switch self {
        case .atomicTime:   return "clock.badge.checkmark"
        case .skyMap:       return "sparkles"
        case .powerPMU:     return "bolt.batteryblock.fill"
        case .opticalDepth: return "camera.metering.matrix"
        case .gnssLocation: return "location.north.circle.fill"
        case .motionIMU:    return "gyroscope"
        case .headphoneIMU: return "airpodspro"
        case .acousticFFT:  return "waveform.path.ecg"
        case .tapticLab:    return "iphone.radiowaves.left.and.right"
        case .computeNet:   return "cpu"
        case .radiosBLE:    return "antenna.radiowaves.left.and.right"
        }
    }

    var accent: Color {
        switch self {
        case .atomicTime:   return .cyan
        case .skyMap:       return .indigo
        case .powerPMU:     return .green
        case .opticalDepth: return .purple
        case .gnssLocation: return .blue
        case .motionIMU:    return .orange
        case .headphoneIMU: return .indigo
        case .acousticFFT:  return .pink
        case .tapticLab:    return .yellow
        case .computeNet:   return .mint
        case .radiosBLE:    return .teal
        }
    }

    var infoOverview: String {
        switch self {
        case .atomicTime:
            return "Synchronizes directly with Apple's Stratum-1/2 NTP atomic time servers over UDP and anchors the offset to your iPhone's hardware monotonic clock for 20 Hz sub-millisecond readouts. Combines Atomic Time with your GPS coordinates to compute live Solar position and Lunar phase, illumination %, age, and sky elevation."
        case .skyMap:
            return "Opens a full-screen interactive planetarium that fuses your live GPS latitude/longitude, Local Sidereal Time (from the Atomic Clock), and 9-axis IMU rotation matrix. Point the back of your iPhone toward any part of the sky to identify 55 bright stars, major constellations, the Sun, and the Moon."
        case .powerPMU:
            return "Probes the Power Management Unit (IOKit AppleSmartBattery & IOHID thermal probes) for live voltage, instant amperage, net wattage, and internal temperatures. On sandboxed iOS 18+ builds, automatically engages a hardware-calibrated 5%-step wattage estimator using your exact iPhone model's Watt-hour rating."
        case .opticalDepth:
            return "Unified controller for mutually exclusive camera pipelines: ARKit LiDAR Float32 depth heatmap with center reticle, 4-lens photometric sweep (Lux, Foot-Candles, EV100, Kelvin, Green/Magenta Tint, Mireds, and RGB channel gains), Dual MultiCam live metering, and Front TrueDepth face & eye tracking."
        case .gnssLocation:
            return "Engages the dual-frequency GNSS receiver (GPS, GLONASS, Galileo, QZSS, BeiDou, NavIC) at best navigation accuracy for 6-decimal coordinates, MSL altitude, speed, True/Magnetic North compass heading, and live solar azimuth alignment."
        case .motionIMU:
            return "Streams 20 Hz fused 9-axis IMU data (high-g accelerometer, HDR gyroscope, magnetometer EMF flux), barometric pressure, relative altitude, and step counts. Features a 3-channel live oscilloscope and built-in 10 Hz CSV/JSON data recording viewable in the interactive Data Viewer."
        case .headphoneIMU:
            return "Connects to the independent 9-axis spatial motion sensor inside paired AirPods Pro, AirPods Max, or AirPods (3rd gen+) to measure head pitch, roll, yaw, head acceleration, and relative yaw angle compared to your iPhone."
        case .acousticFFT:
            return "Runs a 4096-point Hann-windowed vDSP FFT across 48 logarithmic frequency bands with peak-hold bars, top harmonic peaks, and spectral centroid. Includes a real-time dual-phase quadrature Lock-In Amplifier (phasor scope, magnitude & phase), a chromatic musical Instrument Tuner with cents needle, audio route inspection, and 10 Hz CSV/JSON recording."
        case .tapticLab:
            return "Drives the iPhone's linear resonant Taptic Engine via CoreHaptics with transient pulses, continuous real-time intensity/sharpness modulation, configurable resonance frequency sweeps with automatic accelerometer peak-G detection, rhythmic haptic patterns, and a BPM metronome."
        case .computeNet:
            return "Reads low-level Darwin kernel telemetry for live per-core CPU load across all A17 Pro cores, real-time BSD interface network throughput (Download/Upload KB/s), live adaptive ProMotion OLED refresh rate (CADisplayLink Hz), system RAM usage, uptime, and free storage."
        case .radiosBLE:
            return "Inspects active network interfaces, local IPv4, and 5G/LTE cellular radio technology. Includes an on-demand Bluetooth 5.3 RSSI scanner, a Local Network Bonjour/Matter/Thread mDNS radar, a GPS-matched Local Radio Station Scanner with live audio playback, and an opt-in infrared proximity test."
        }
    }

    var hardwareSource: String {
        switch self {
        case .atomicTime:   return "Network.framework UDP SNTP • CACurrentMediaTime • Meeus Lunar/Solar Math"
        case .skyMap:       return "CoreLocation GNSS • CoreMotion Rotation Matrix • J2000 Star Catalog"
        case .powerPMU:     return "IOKit / IOHID (Option B) • UIDevice Battery • ProcessInfo.ThermalState"
        case .opticalDepth: return "ARKit LiDAR Scanner • AVFoundation 4-Lens Photometry • TrueDepth IR"
        case .gnssLocation: return "Dual-Frequency GNSS Chip • CoreLocation Magnetometer Compass"
        case .motionIMU:    return "High-g Accelerometer • HDR Gyro • Magnetometer • Barometer • Pedometer"
        case .headphoneIMU: return "CMHeadphoneMotionManager • Paired AirPods / Beats 9-Axis IMU"
        case .acousticFFT:  return "Stereo Mics • AVAudioEngine • Accelerate vDSP 4096-pt FFT • Quadrature Lock-In"
        case .tapticLab:    return "Taptic Engine • CoreHaptics Dynamic Parameters • Closed-Loop Accelerometer"
        case .computeNet:   return "Darwin host_processor_info • getifaddrs() • CADisplayLink • host_statistics64"
        case .radiosBLE:    return "CoreBluetooth 5.3 • NWBrowser mDNS • Radio Browser API + AVPlayer • IR Proximity"
        }
    }

    var usageTips: String {
        switch self {
        case .atomicTime:   return "Tap Sync anytime after switching networks to re-measure NTP drift. Wait for a GPS lock to unlock live Moon & Sun elevation angles."
        case .skyMap:       return "Move your iPhone in a gentle figure-8 if the sky heading feels offset to calibrate the magnetometer, or switch to Manual Drag mode indoors."
        case .powerPMU:     return "On iOS 18+, Apple's sandbox blocks direct IOKit PMU reads; leave the dashboard open across a 5% battery tick to lock in estimated average wattage."
        case .opticalDepth: return "Only one camera pipeline can run at a time. In TrueDepth mode, Left/Right eye indicators are mirror-corrected to match your actual physical eyes."
        case .gnssLocation: return "Step near a window or outdoors for dual-frequency L1+L5 satellite lock (±3 m horizontal accuracy)."
        case .motionIMU:    return "Tap Record IMU to save 10 Hz telemetry locally, then open the Data Viewer to scrub every point on a data-vs-time graph with your finger."
        case .headphoneIMU: return "Wear your AirPods and ensure they are actively connected to your iPhone before tapping Start."
        case .acousticFFT:  return "For the Lock-In Amplifier, tap 'Lock Peak' or set a target frequency (e.g. 440 Hz or 60 Hz hum) and watch the phasor vector stabilize when that tone is present."
        case .tapticLab:    return "Place your iPhone flat on a table and run a 3.0s Resonance Sweep to discover the exact Sharpness % that excites your surface's peak vibration."
        case .computeNet:   return "Scroll smoothly while watching ProMotion Live to see the OLED panel dynamically ramp up to 120 Hz and drop back down when idle."
        case .radiosBLE:    return "iPhones have no physical FM radio receiver chip, so Radio Scan discovers real broadcast stations nearest your GPS location and streams them live over IP."
        }
    }
}

struct SensorWidgetConfig: Identifiable, Codable, Equatable {
    let id: SensorWidgetID
    var isEnabled: Bool
    var isCompact: Bool
}

enum DashboardPreset: String, CaseIterable, Identifiable {
    case allSensors = "All Sensors"
    case fieldNav = "Field & Navigation"
    case hardwareLab = "Hardware Lab"
    case lowPower = "Low Power Essentials"

    var id: String { rawValue }
}

@MainActor
final class DashboardLayoutStore: ObservableObject {
    @Published var widgets: [SensorWidgetConfig] = [] {
        didSet { save() }
    }

    private let storageKey = "iPhoneSensorHub.WidgetLayout.v2"

    init() {
        load()
    }

    var visibleWidgets: [SensorWidgetConfig] {
        widgets.filter { $0.isEnabled }
    }

    func toggleEnabled(_ id: SensorWidgetID) {
        guard let idx = widgets.firstIndex(where: { $0.id == id }) else { return }
        widgets[idx].isEnabled.toggle()
    }

    func toggleCompact(_ id: SensorWidgetID) {
        guard let idx = widgets.firstIndex(where: { $0.id == id }) else { return }
        widgets[idx].isCompact.toggle()
    }

    func isCompact(_ id: SensorWidgetID) -> Bool {
        widgets.first(where: { $0.id == id })?.isCompact ?? false
    }

    func moveWidgets(fromOffsets source: IndexSet, toOffset destination: Int) {
        widgets.move(fromOffsets: source, toOffset: destination)
    }

    func moveWidget(_ id: SensorWidgetID, direction: Int) {
        guard let idx = widgets.firstIndex(where: { $0.id == id }) else { return }
        let target = idx + direction
        guard target >= 0 && target < widgets.count else { return }
        widgets.swapAt(idx, target)
    }

    func applyPreset(_ preset: DashboardPreset) {
        let enabledSet: Set<SensorWidgetID>
        let compactSet: Set<SensorWidgetID>

        switch preset {
        case .allSensors:
            enabledSet = Set(SensorWidgetID.allCases)
            compactSet = []
        case .fieldNav:
            enabledSet = [.atomicTime, .skyMap, .gnssLocation, .motionIMU, .opticalDepth, .powerPMU]
            compactSet = [.powerPMU]
        case .hardwareLab:
            enabledSet = [.computeNet, .powerPMU, .motionIMU, .tapticLab, .acousticFFT, .radiosBLE]
            compactSet = []
        case .lowPower:
            enabledSet = [.atomicTime, .powerPMU, .computeNet]
            compactSet = [.atomicTime]
        }

        widgets = SensorWidgetID.allCases.map { id in
            SensorWidgetConfig(id: id, isEnabled: enabledSet.contains(id), isCompact: compactSet.contains(id))
        }
    }

    func resetToDefault() {
        applyPreset(.allSensors)
    }

    private func load() {
        if let data = UserDefaults.standard.data(forKey: storageKey),
           let decoded = try? JSONDecoder().decode([SensorWidgetConfig].self, from: data),
           !decoded.isEmpty {
            var merged = decoded
            let existingIDs = Set(decoded.map { $0.id })
            for id in SensorWidgetID.allCases where !existingIDs.contains(id) {
                merged.append(SensorWidgetConfig(id: id, isEnabled: true, isCompact: false))
            }
            widgets = merged
        } else {
            widgets = SensorWidgetID.allCases.map { SensorWidgetConfig(id: $0, isEnabled: true, isCompact: false) }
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
    private let ntpQueue = DispatchQueue(label: "com.sensorhub.sntp", qos: .userInitiated)

    init() {
        start()
    }

    func start() {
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
        displayTimer?.invalidate()
        displayTimer = nil
    }

    func syncNow(host: String = "time.apple.com") {
        syncStatus = "Querying \(host)..."
        let connection = NWConnection(host: NWEndpoint.Host(host), port: 123, using: .udp)

        connection.stateUpdateHandler = { [weak self] state in
            switch state {
            case .ready:
                var packet = Data(count: 48)
                packet[0] = 0x23 // LI=0, VN=4, Mode=3 (Client)
                let t1Epoch = Date().timeIntervalSince1970
                let t1Mono = CACurrentMediaTime()

                connection.send(content: packet, completion: .contentProcessed { sendErr in
                    if let sendErr {
                        connection.cancel()
                        Task { @MainActor [weak self] in
                            self?.syncStatus = "SNTP Send Error: \(sendErr.localizedDescription)"
                        }
                        return
                    }

                    connection.receiveMessage { data, _, _, recvErr in
                        let t4Mono = CACurrentMediaTime()
                        let t4Epoch = Date().timeIntervalSince1970
                        connection.cancel()

                        guard recvErr == nil, let data, data.count >= 48 else {
                            Task { @MainActor [weak self] in
                                if host == "time.apple.com" {
                                    self?.syncNow(host: "time.nist.gov")
                                } else {
                                    self?.syncStatus = "Offline (Using iOS System Clock)"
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
                        let monoUsed = t4Mono + (t4Mono - t1Mono) * 0.0

                        Task { @MainActor [weak self] in
                            guard let self else { return }
                            self.anchorMonotonic = monoUsed
                            self.anchorAtomicEpoch = trueNowEpoch
                            self.offsetMs = offset * 1000.0
                            self.roundTripMs = rtt * 1000.0
                            self.stratum = stratumVal
                            self.isSynced = true
                            self.lastSyncedAt = Date()
                            self.syncStatus = "Locked (\(host) • Stratum \(stratumVal))"
                        }
                    }
                })
            case .failed(let err):
                connection.cancel()
                Task { @MainActor [weak self] in
                    self?.syncStatus = "SNTP Failed: \(err.localizedDescription)"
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

// MARK: - 2. Power, PMU Wattage & Thermal Manager (IOKit Option B + iOS 18.6.2 Calibrated Estimator)

@MainActor
final class PowerTelemetryManager: ObservableObject {
    @Published var batteryPercent: Int = 0
    @Published var batteryStateText: String = "Unknown"
    @Published var isChargingOrFull: Bool = false
    @Published var isLowPowerMode: Bool = false
    @Published var thermalStateText: String = "Nominal"
    @Published var thermalColor: Color = .green

    // Model & hardware battery spec
    @Published var deviceModelName: String = "iPhone"
    @Published var ratedBatteryWh: Double = 12.70

    // Direct PMU / Estimator outputs
    @Published var pmuAccessMode: String = "Probing IOKit PMU..."
    @Published var isDirectPMUAvailable: Bool = false
    @Published var voltageV: Double? = nil
    @Published var amperageA: Double? = nil
    @Published var netWatts: Double? = nil
    @Published var adapterWatts: Double? = nil
    @Published var batteryTempC: Double? = nil
    @Published var cycleCount: Int? = nil

    // Calibrated 5%-step estimator for sandboxed iOS 18+
    @Published var stepElapsedSec: Int = 0
    @Published var estimatedUpperBoundW: Double? = nil
    @Published var estimatedTimeRemainingText: String = "--"
    @Published var wattageHistory: [Double] = Array(repeating: 0, count: 60)

    private var timer: Timer?
    private var lastStepLevel: Float = -1
    private var lastStepDate: Date = Date()
    private var lastChargeState: UIDevice.BatteryState = .unknown
    private var estimatedStepWatts: Double? = nil

    // Dynamic IOKit function pointers (Option B Personal Build)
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
        case .nominal:  thermalStateText = "Nominal"; thermalColor = .green
        case .fair:     thermalStateText = "Fair"; thermalColor = .yellow
        case .serious:  thermalStateText = "Serious"; thermalColor = .orange
        case .critical: thermalStateText = "Critical"; thermalColor = .red
        @unknown default: thermalStateText = "Unknown"; thermalColor = .gray
        }

        // Recalibrate step timer if charger plugged/unplugged
        if state != lastChargeState {
            lastChargeState = state
            lastStepLevel = level
            lastStepDate = Date()
            estimatedStepWatts = nil
            estimatedUpperBoundW = nil
            estimatedTimeRemainingText = "--"
        }

        // Step-based rate tracking (iOS rounds batteryLevel to 5% increments)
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

        // Try direct IOKit AppleSmartBattery read
        if let dict = queryAppleSmartBattery() {
            isDirectPMUAvailable = true
            pmuAccessMode = "Direct IOKit PMU (AppleSmartBattery)"
            let mV = (dict["Voltage"] as? NSNumber)?.doubleValue
            let mA = (dict["InstantAmperage"] as? NSNumber)?.doubleValue ?? (dict["Amperage"] as? NSNumber)?.doubleValue
            if let mV { voltageV = mV / 1000.0 }
            if let mA {
                // Handle signed 64-bit wrap if present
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
            pmuAccessMode = "iOS \(UIDevice.current.systemVersion) Sandbox • \(deviceModelName) (\(String(format: "%.2f", ratedBatteryWh)) Wh)"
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
        case 0.0..<0.03, 0.97...1.0:
            phaseName = "New Moon"; symbol = "moonphase.new.moon"
        case 0.03..<0.22:
            phaseName = "Waxing Crescent"; symbol = "moonphase.waxing.crescent"
        case 0.22..<0.28:
            phaseName = "First Quarter"; symbol = "moonphase.first.quarter"
        case 0.28..<0.47:
            phaseName = "Waxing Gibbous"; symbol = "moonphase.waxing.gibbous"
        case 0.47..<0.53:
            phaseName = "Full Moon"; symbol = "moonphase.full.moon"
        case 0.53..<0.72:
            phaseName = "Waning Gibbous"; symbol = "moonphase.waning.gibbous"
        case 0.72..<0.78:
            phaseName = "Last Quarter"; symbol = "moonphase.last.quarter"
        default:
            phaseName = "Waning Crescent"; symbol = "moonphase.waning.crescent"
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
        Task { @MainActor in
            self.authorizationStatus = status
            if status == .authorizedWhenInUse || status == .authorizedAlways {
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

        Task { @MainActor in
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
        Task { @MainActor in
            self.trueHeadingDeg = trueH
            self.magneticHeadingDeg = magH
            self.headingAccuracyDeg = acc
        }
    }
}

// MARK: - 4. Optical Hub Manager (LiDAR Depth Bitmap + 4-Lens Lux Photometry + Dual MultiCam + TrueDepth)

enum OpticalMode: String, CaseIterable, Identifiable {
    case lidarAR = "LiDAR"
    case photometerSweep = "4-Lens"
    case multiCamDual = "Dual Cam"
    case trueDepthFace = "TrueDepth"
    case off = "Off"

    var id: String { rawValue }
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

@MainActor
final class OpticalDepthManager: NSObject, ObservableObject, ARSessionDelegate {
    @Published var mode: OpticalMode = .off
    @Published var statusText: String = "Select an Optical Mode to start camera/LiDAR"

    // LiDAR Depth Heatmap outputs
    @Published var depthBitmap: UIImage? = nil
    @Published var centerDistanceM: Float? = nil
    @Published var minDistanceM: Float? = nil
    @Published var maxDistanceM: Float? = nil
    @Published var arAmbientLumens: Double? = nil
    @Published var arColorTempKelvin: Double? = nil

    // 4-Lens & Dual MultiCam Photometer outputs
    @Published var lensReadings: [String: CameraPhotometerReading] = [:]
    @Published var activeSweepLensName: String = "--"

    // TrueDepth Front Face Telemetry
    @Published var faceDetected: Bool = false
    @Published var faceDistanceMM: Float? = nil
    @Published var gazeVector: SIMD3<Float> = .zero
    @Published var blendshapes: [BlendshapeMetric] = []

    private var arSession: ARSession?
    private var captureSession: AVCaptureSession?
    private var activeDevices: [(id: String, label: String, posLabel: String, device: AVCaptureDevice)] = []
    private var sampleTimer: Timer?
    private var sweepTimer: Timer?
    private var sweepIndex: Int = 0
    private let sessionQueue = DispatchQueue(label: "com.sensorhub.camera", qos: .userInitiated)
    private nonisolated let depthThrottle = DepthRenderThrottle()

    private let sweepDefinitions: [(id: String, label: String, posLabel: String, type: AVCaptureDevice.DeviceType, pos: AVCaptureDevice.Position)] = [
        ("back-wide", "Main 48MP", "REAR", .builtInWideAngleCamera, .back),
        ("back-ultra", "Ultra Wide", "REAR", .builtInUltraWideCamera, .back),
        ("back-tele", "3x Telephoto", "REAR", .builtInTelephotoCamera, .back),
        ("front-true", "TrueDepth", "FRONT", .builtInWideAngleCamera, .front)
    ]

    func setMode(_ newMode: OpticalMode) {
        guard mode != newMode else { return }
        stopAllPipelines()
        mode = newMode
        switch newMode {
        case .off:
            statusText = "Optical pipeline paused"
        case .lidarAR:
            requestCameraAndRun { self.startLiDARSession() }
        case .photometerSweep:
            requestCameraAndRun { self.startPhotometerSweep() }
        case .multiCamDual:
            requestCameraAndRun { self.startDualMultiCam() }
        case .trueDepthFace:
            requestCameraAndRun { self.startTrueDepthFaceSession() }
        }
    }

    private func requestCameraAndRun(_ action: @escaping @MainActor () -> Void) {
        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            action()
        case .notDetermined:
            AVCaptureDevice.requestAccess(for: .video) { granted in
                Task { @MainActor in
                    if granted { action() } else {
                        self.statusText = "Camera Permission Denied"
                        self.mode = .off
                    }
                }
            }
        default:
            statusText = "Enable Camera access in Settings"
            mode = .off
        }
    }

    func stopAllPipelines() {
        sampleTimer?.invalidate(); sampleTimer = nil
        sweepTimer?.invalidate(); sweepTimer = nil
        arSession?.pause()
        arSession?.delegate = nil
        arSession = nil
        activeDevices.removeAll()

        if let sessionToStop = captureSession {
            captureSession = nil
            sessionQueue.async {
                sessionToStop.stopRunning()
            }
        }
    }

    private func startLiDARSession() {
        guard ARWorldTrackingConfiguration.supportsFrameSemantics(.sceneDepth) else {
            statusText = "LiDAR Scanner unavailable (Requires iPhone Pro)"
            return
        }
        let session = ARSession()
        session.delegate = self
        let config = ARWorldTrackingConfiguration()
        config.frameSemantics = ARWorldTrackingConfiguration.supportsFrameSemantics(.smoothedSceneDepth)
            ? .smoothedSceneDepth
            : .sceneDepth
        config.isLightEstimationEnabled = true
        session.run(config, options: [.resetTracking])
        arSession = session
        statusText = "Streaming Float32 LiDAR Depth Bitmap"
    }

    private func startTrueDepthFaceSession() {
        guard ARFaceTrackingConfiguration.isSupported else {
            statusText = "TrueDepth Face Tracking unavailable"
            return
        }
        let session = ARSession()
        session.delegate = self
        let config = ARFaceTrackingConfiguration()
        config.isLightEstimationEnabled = true
        session.run(config, options: [.resetTracking])
        arSession = session
        statusText = "Tracking Front TrueDepth Face & Eyes (Mirror-Corrected)"
    }

    private func startPhotometerSweep() {
        statusText = "Sweeping all 4 lenses (1.2s per lens)..."
        sweepIndex = 0
        activateSweepLens(at: 0)
        sweepTimer = Timer.scheduledTimer(withTimeInterval: 1.3, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, self.mode == .photometerSweep else { return }
                self.sweepIndex = (self.sweepIndex + 1) % self.sweepDefinitions.count
                self.activateSweepLens(at: self.sweepIndex)
            }
        }
        sampleTimer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.sampleActiveDevices()
            }
        }
    }

    private func activateSweepLens(at index: Int) {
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

        sessionQueue.async {
            oldSession?.stopRunning()
            newSession.beginConfiguration()
            newSession.sessionPreset = .low
            if let input = try? AVCaptureDeviceInput(device: device), newSession.canAddInput(input) {
                newSession.addInput(input)
            }
            let output = AVCaptureVideoDataOutput()
            if newSession.canAddOutput(output) { newSession.addOutput(output) }
            newSession.commitConfiguration()
            newSession.startRunning()
        }
    }

    private func startDualMultiCam() {
        guard AVCaptureMultiCamSession.isMultiCamSupported else {
            statusText = "MultiCam unavailable — switching to 4-Lens Sweep"
            setMode(.photometerSweep)
            return
        }
        guard let backDevice = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
              let frontDevice = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front) else {
            statusText = "Dual cameras unavailable"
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

        sessionQueue.async {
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
            multiSession.startRunning()
        }

        sampleTimer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.sampleActiveDevices()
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

    // MARK: ARSessionDelegate (LiDAR Depth & TrueDepth Face)

    nonisolated func session(_ session: ARSession, didUpdate frame: ARFrame) {
        guard depthThrottle.shouldRender(minInterval: 1.0 / 15.0) else { return }

        let lumens = frame.lightEstimate.map { Double($0.ambientIntensity) }
        let kelvin = frame.lightEstimate.map { Double($0.ambientColorTemperature) }

        // Check TrueDepth Face Anchor first
        if let faceAnchor = frame.anchors.compactMap({ $0 as? ARFaceAnchor }).first {
            let camPos = simd_make_float3(frame.camera.transform.columns.3)
            let facePos = simd_make_float3(faceAnchor.transform.columns.3)
            let distMM = simd_distance(camPos, facePos) * 1000.0
            let rawGaze = faceAnchor.lookAtPoint
            let gaze = SIMD3<Float>(-rawGaze.x, rawGaze.y, rawGaze.z)

            // ARKit blendshapes are mirrored relative to selfie view:
            // .eyeBlinkRight tracks the user's physical Left eye, and .eyeBlinkLeft tracks the Right eye.
            let trackedShapes: [(ARFaceAnchor.BlendShapeLocation, String)] = [
                (.eyeBlinkRight, "Left Eye Blink"),
                (.eyeBlinkLeft, "Right Eye Blink"),
                (.eyeSquintRight, "Left Squint"),
                (.eyeSquintLeft, "Right Squint"),
                (.jawOpen, "Jaw Open"),
                (.mouthSmileRight, "Smile")
            ]
            let metrics: [BlendshapeMetric] = trackedShapes.map { loc, title in
                BlendshapeMetric(
                    id: loc.rawValue,
                    label: title,
                    value: faceAnchor.blendShapes[loc]?.floatValue ?? 0
                )
            }

            Task { @MainActor [weak self] in
                guard let self else { return }
                self.faceDetected = true
                self.faceDistanceMM = distMM
                self.gazeVector = gaze
                self.blendshapes = metrics
                self.arAmbientLumens = lumens
                self.arColorTempKelvin = kelvin
            }
            return
        }

        // Otherwise check LiDAR Depth Map
        if let depthData = frame.smoothedSceneDepth ?? frame.sceneDepth {
            let rendered = Self.renderDepthHeatmap(pixelBuffer: depthData.depthMap)
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.depthBitmap = rendered.image
                self.centerDistanceM = rendered.centerM
                self.minDistanceM = rendered.minM
                self.maxDistanceM = rendered.maxM
                self.arAmbientLumens = lumens
                self.arColorTempKelvin = kelvin
            }
        } else {
            Task { @MainActor [weak self] in
                guard let self else { return }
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
                let (r, g, b) = turboColor(t: 1.0 - norm)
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

        // Rotate 90 degrees clockwise so portrait orientation matches phone hold
        let uiImage = UIImage(cgImage: cgImage, scale: 1.0, orientation: .right)
        return (
            uiImage,
            centerVal.isFinite ? centerVal : nil,
            minD < 90.0 ? minD : nil,
            maxD > 0.0 ? maxD : nil
        )
    }

    nonisolated private static func turboColor(t: Float) -> (UInt8, UInt8, UInt8) {
        let v = Swift.max(0.0, Swift.min(1.0, t))
        let r = Swift.max(0.0, Swift.min(1.0, 1.5 - abs(4.0 * v - 3.0)))
        let g = Swift.max(0.0, Swift.min(1.0, 1.5 - abs(4.0 * v - 2.0)))
        let b = Swift.max(0.0, Swift.min(1.0, 1.5 - abs(4.0 * v - 1.0)))
        return (UInt8(r * 255.0), UInt8(g * 255.0), UInt8(b * 255.0))
    }
}

// MARK: - 5. 9-Axis IMU, EMF Magnetometer, Barometer, Pedometer & Local Logger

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

    @Published var pressureKPa: Double? = nil
    @Published var relativeAltitudeM: Double? = nil
    @Published var absoluteAltitudeM: Double? = nil
    @Published var stepCount: Int? = nil
    @Published var distanceMeters: Double? = nil
    @Published var currentCadence: Double? = nil

    // Rolling Sparkline Buffers (Oscilloscope History)
    @Published var seismographHistory: [Double] = Array(repeating: 0, count: 60)
    @Published var magHistory: [Double] = Array(repeating: 0, count: 60)
    @Published var pressureHistory: [Double] = []

    // Gimbal-lock-free rotation matrix for the Interactive Star Map
    @Published var attitudeMatrix: CMRotationMatrix? = nil

    // Dedicated Local IMU Data Collector (10 Hz CSV & JSON saved to Documents/SensorLogs)
    @Published var isLoggingIMU: Bool = false
    @Published var imuLogCount: Int = 0
    @Published var lastIMULogMessage: String? = nil

    var onVibrationSample: ((Double) -> Void)? = nil

    private let motionManager = CMMotionManager()
    private let altimeter = CMAltimeter()
    private let pedometer = CMPedometer()
    private let motionQueue = OperationQueue()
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
        start()
    }

    func start() {
        isActive = true

        if motionManager.isDeviceMotionAvailable {
            motionManager.deviceMotionUpdateInterval = 1.0 / 20.0
            let available = CMMotionManager.availableAttitudeReferenceFrames()
            let frame: CMAttitudeReferenceFrame = available.contains(.xTrueNorthZVertical)
                ? .xTrueNorthZVertical
                : .xMagneticNorthZVertical
            motionManager.startDeviceMotionUpdates(using: frame, to: motionQueue) { [weak self] data, _ in
                guard let data else { return }
                let gx = data.gravity.x + data.userAcceleration.x
                let gy = data.gravity.y + data.userAcceleration.y
                let gz = data.gravity.z + data.userAcceleration.z
                let gSq = (gx * gx) + (gy * gy) + (gz * gz)
                let gMag = Darwin.sqrt(gSq)

                let ux = data.userAcceleration.x
                let uy = data.userAcceleration.y
                let uz = data.userAcceleration.z
                let vibSq = (ux * ux) + (uy * uy) + (uz * uz)
                let vibG = Darwin.sqrt(vibSq)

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
                let mSq = (mx * mx) + (my * my) + (mz * mz)
                let mMag = Darwin.sqrt(mSq)

                Task { @MainActor [weak self] in
                    guard let self else { return }
                    self.accelX = gx; self.accelY = gy; self.accelZ = gz; self.totalG = gMag
                    self.userVibrationG = vibG
                    self.gyroX = rx; self.gyroY = ry; self.gyroZ = rz
                    self.rollDeg = rDeg; self.pitchDeg = pDeg; self.yawDeg = yDeg
                    self.attitudeMatrix = rotMat
                    self.magX = mx; self.magY = my; self.magZ = mz; self.magMagnitudeUT = mMag
                    self.onVibrationSample?(vibG)

                    self.seismographHistory.append(vibG)
                    if self.seismographHistory.count > 60 { self.seismographHistory.removeFirst() }

                    self.magHistory.append(mMag)
                    if self.magHistory.count > 60 { self.magHistory.removeFirst() }
                }
            }
        }

        if CMAltimeter.isRelativeAltitudeAvailable() {
            altimeter.startRelativeAltitudeUpdates(to: motionQueue) { [weak self] data, _ in
                guard let data else { return }
                let pKPa = data.pressure.doubleValue
                let relAlt = data.relativeAltitude.doubleValue
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    self.pressureKPa = pKPa
                    self.relativeAltitudeM = relAlt
                    self.pressureHistory.append(pKPa * 10.0)
                    if self.pressureHistory.count > 60 { self.pressureHistory.removeFirst() }
                }
            }
        }

        if CMAltimeter.isAbsoluteAltitudeAvailable() {
            altimeter.startAbsoluteAltitudeUpdates(to: motionQueue) { [weak self] data, _ in
                guard let data else { return }
                let absAlt = data.altitude
                Task { @MainActor [weak self] in
                    self?.absoluteAltitudeM = absAlt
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
                Task { @MainActor [weak self] in
                    self?.stepCount = steps
                    self?.distanceMeters = dist
                    self?.currentCadence = cad
                }
            }
        }
    }

    func stop() {
        isActive = false
        stopIMULogging(save: false)
        motionManager.stopDeviceMotionUpdates()
        altimeter.stopRelativeAltitudeUpdates()
        altimeter.stopAbsoluteAltitudeUpdates()
        pedometer.stopUpdates()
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
                    accel_x: self.accelX,
                    accel_y: self.accelY,
                    accel_z: self.accelZ,
                    gyro_x: self.gyroX,
                    gyro_y: self.gyroY,
                    gyro_z: self.gyroZ,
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
            let line = String(
                format: "%.3f,%.4f,%.4f,%.4f,%.4f,%.4f,%.4f,%.4f,%.4f,%.2f,%.2f,%.3f\n",
                r.elapsed_s, r.total_g, r.vibration_g,
                r.accel_x, r.accel_y, r.accel_z,
                r.gyro_x, r.gyro_y, r.gyro_z,
                r.mag_ut, r.pressure_hpa, r.rel_alt_m
            )
            csv += line
        }
        let csvURL = dir.appendingPathComponent("imu_log_\(stamp).csv")
        let jsonURL = dir.appendingPathComponent("imu_log_\(stamp).json")
        try? csv.write(to: csvURL, atomically: true, encoding: .utf8)
        if let jsonData = try? JSONEncoder().encode(imuLogRows) {
            try? jsonData.write(to: jsonURL)
        }
        lastIMULogMessage = "Saved \(imuLogRows.count) rows → Viewer"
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
        isActive = true
        statusText = "Streaming Headphone 9-Axis IMU..."
        manager.startDeviceMotionUpdates(to: queue) { [weak self] data, err in
            if let err {
                let msg = err.localizedDescription
                Task { @MainActor [weak self] in
                    self?.statusText = "Headphone Error: \(msg)"
                    self?.isActive = false
                }
                return
            }
            guard let data else { return }
            let p = data.attitude.pitch * 180.0 / .pi
            let r = data.attitude.roll * 180.0 / .pi
            let y = data.attitude.yaw * 180.0 / .pi
            let ax = data.userAcceleration.x
            let ay = data.userAcceleration.y
            let az = data.userAcceleration.z
            let g = Darwin.sqrt((ax * ax) + (ay * ay) + (az * az))
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.headPitchDeg = p
                self.headRollDeg = r
                self.headYawDeg = y
                self.headAccelG = g
                self.statusText = "AirPods Connected • Live"
            }
        }
    }

    func stop() {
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
        case .chromatic:
            return []
        case .guitar:
            return [("E2", 82.41), ("A2", 110.00), ("D3", 146.83), ("G3", 196.00), ("B3", 246.94), ("E4", 329.63)]
        case .bass:
            return [("E1", 41.20), ("A1", 55.00), ("D2", 73.42), ("G2", 98.00)]
        case .ukulele:
            return [("G4", 392.00), ("C4", 261.63), ("E4", 329.63), ("A4", 440.00)]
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
        phase = ph
        filtX = xAcc
        filtY = yAcc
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

    // Digital Dual-Phase Lock-In Amplifier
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

    // Chromatic Instrument Tuner
    @Published var tunerA4Hz: Double = 440.0
    @Published var selectedInstrument: TunerInstrument = .chromatic
    @Published var tunerNoteName: String = "--"
    @Published var tunerOctave: Int = 4
    @Published var tunerCents: Double = 0.0
    @Published var tunerLockedFreqHz: Double = 0.0
    @Published var tunerHasSignal: Bool = false

    // Audio Hardware Route Inspector
    @Published var inputPortName: String = "--"
    @Published var outputPortName: String = "--"
    @Published var sampleRateHz: Int = 0
    @Published var outputVolumePct: Int = 0

    // Dedicated Local Audio Data Collector (10 Hz CSV & JSON saved to Documents/SensorLogs)
    @Published var isLoggingAudio: Bool = false
    @Published var audioLogCount: Int = 0
    @Published var lastAudioLogMessage: String? = nil

    private var audioEngine: AVAudioEngine?
    private let fftSize = 4096
    private let log2n = vDSP_Length(12)
    private nonisolated let lockInDSP = LockInDSPState()
    private var audioLogTimer: Timer?
    private var audioLogStartTime: Date = Date()
    private var audioLogRows: [AudioLogRow] = []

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
        statusText = "Requesting Mic Permission..."
        AVAudioApplication.requestRecordPermission { granted in
            Task { @MainActor in
                if granted {
                    self.launchEngine()
                } else {
                    self.statusText = "Microphone Permission Denied"
                    self.isActive = false
                }
            }
        }
    }

    private func launchEngine() {
        stop()
        lockInDSP.reset()
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playAndRecord, mode: .measurement, options: [.mixWithOthers, .defaultToSpeaker])
            try session.setActive(true)
            refreshAudioRoute()

            let engine = AVAudioEngine()
            let inputNode = engine.inputNode
            let format = inputNode.outputFormat(forBus: 0)
            guard format.sampleRate > 0 else {
                statusText = "Audio input format unavailable"
                return
            }

            let sampleRate = Float(format.sampleRate)
            let sampleRateD = Double(format.sampleRate)
            let n = fftSize
            let log2nVal = log2n
            let lockInProcessor = lockInDSP

            inputNode.installTap(onBus: 0, bufferSize: AVAudioFrameCount(n), format: format) { [weak self] buffer, _ in
                guard let channelData = buffer.floatChannelData?[0] else { return }
                let frameCount = Int(buffer.frameLength)
                guard frameCount > 0 else { return }

                var rawSamples = [Float](repeating: 0, count: n)
                let copyCount = Swift.min(frameCount, n)
                for i in 0..<copyCount { rawSamples[i] = channelData[i] }

                // 1. Run Digital Quadrature Lock-In Amplifier on raw unwindowed stream
                let lockRes = lockInProcessor.process(samples: rawSamples, count: copyCount, sampleRate: sampleRateD)

                // 2. RMS & Peak Level
                var rms: Float = 0
                vDSP_rmsqv(rawSamples, 1, &rms, vDSP_Length(copyCount))
                var peak: Float = 0
                vDSP_maxmgv(rawSamples, 1, &peak, vDSP_Length(copyCount))

                let rmsDb = Swift.max(-100.0, 20.0 * Darwin.log10f(Swift.max(rms, 1e-6)))
                let peakDb = Swift.max(-100.0, 20.0 * Darwin.log10f(Swift.max(peak, 1e-6)))
                let estSPL = Swift.max(25.0, Swift.min(120.0, rmsDb + 108.0))

                // 3. 4096-Point Hann-Windowed FFT
                var samples = rawSamples
                var window = [Float](repeating: 0, count: n)
                vDSP_hann_window(&window, vDSP_Length(n), Int32(vDSP_HANN_NORM))
                vDSP_vmul(samples, 1, window, 1, &samples, 1, vDSP_Length(n))

                let halfN = n / 2
                var real = [Float](repeating: 0, count: halfN)
                var imag = [Float](repeating: 0, count: halfN)
                var magnitudes = [Float](repeating: 0, count: halfN)

                if let fftSetup = vDSP_create_fftsetup(log2nVal, FFTRadix(kFFTRadix2)) {
                    defer { vDSP_destroy_fftsetup(fftSetup) }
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

                // 4. Parabolic Peak Interpolation + Top 3 Harmonic Peaks + Spectral Centroid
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
                    let peakBinDB = 20.0 * Darwin.log10f(Swift.max(Darwin.sqrtf(p.mag) / Float(n), 1e-6))
                    if rank == 0 { interpolatedDomHz = refinedHz }
                    top3.append(HarmonicPeak(id: rank, frequencyHz: refinedHz, dbFS: peakBinDB))
                }

                // 5. 48-Band Logarithmic Spectrum
                let bandCount = 48
                var bars = [Float](repeating: 0, count: bandCount)
                for b in 0..<bandCount {
                    let lowBin = Swift.max(1, Int(Darwin.pow(Double(halfN - 1), Double(b) / Double(bandCount))))
                    let highBin = Swift.max(lowBin + 1, Int(Darwin.pow(Double(halfN - 1), Double(b + 1) / Double(bandCount))))
                    var sum: Float = 0
                    for k in lowBin..<Swift.min(highBin, halfN) { sum += Darwin.sqrtf(magnitudes[k]) }
                    let avg = sum / Float(Swift.max(1, highBin - lowBin))
                    let db = 20.0 * Darwin.log10f(Swift.max(avg / Float(n), 1e-6))
                    bars[b] = Swift.min(Swift.max((db + 80.0) / 70.0, 0.03), 1.0)
                }

                Task { @MainActor [weak self] in
                    guard let self, self.isActive else { return }
                    self.rmsDBFS = rmsDb
                    self.peakDBFS = peakDb
                    self.estimatedSPL = estSPL
                    self.dominantFrequencyHz = interpolatedDomHz
                    self.spectralCentroidHz = centroidHz
                    self.topPeaks = top3
                    self.spectrumBars = bars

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
            statusText = "Live 4096-pt FFT • \(Int(sampleRate)) Hz"
        } catch {
            statusText = "Audio Error: \(error.localizedDescription)"
            isActive = false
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

    func stop() {
        stopAudioLogging(save: false)
        audioEngine?.inputNode.removeTap(onBus: 0)
        audioEngine?.stop()
        audioEngine = nil
        isActive = false
        statusText = "Paused"
    }

    func toggleAudioLogging(onSaved: (() -> Void)? = nil) {
        if isLoggingAudio {
            stopAudioLogging(save: true)
            onSaved?()
        } else {
            if !isActive { start() }
            startAudioLogging()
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
            let line = String(
                format: "%.3f,%.2f,%.2f,%.2f,%.2f,%.1f,%.2f,%.1f,%.2f\n",
                r.elapsed_s, r.rms_dbfs, r.peak_dbfs, r.est_spl,
                r.peak_freq_hz, r.centroid_hz, r.lockin_mag_db,
                r.lockin_phase_deg, r.tuner_cents
            )
            csv += line
        }
        let csvURL = dir.appendingPathComponent("audio_fft_\(stamp).csv")
        let jsonURL = dir.appendingPathComponent("audio_fft_\(stamp).json")
        try? csv.write(to: csvURL, atomically: true, encoding: .utf8)
        if let jsonData = try? JSONEncoder().encode(audioLogRows) {
            try? jsonData.write(to: jsonURL)
        }
        lastAudioLogMessage = "Saved \(audioLogRows.count) rows → Viewer"
    }
}

// MARK: - 8. Taptic Engine Resonance Lab (Expanded CoreHaptics Workstation)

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
    @Published var intensity: Double = 0.85 {
        didSet { updateContinuousParameters() }
    }
    @Published var sharpness: Double = 0.50 {
        didSet { updateContinuousParameters() }
    }
    @Published var sweepDurationSec: Double = 2.0
    @Published var isContinuousActive: Bool = false
    @Published var isSweeping: Bool = false
    @Published var isMetronomeActive: Bool = false
    @Published var metronomeBPM: Double = 100.0 {
        didSet { if isMetronomeActive { startMetronome() } }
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
        if !isSupported {
            statusText = "Taptic Engine unavailable (Simulator/Mac)"
        }
    }

    private func ensureEngine() -> CHHapticEngine? {
        guard isSupported else { return nil }
        if let engine { return engine }
        do {
            let newEngine = try CHHapticEngine()
            newEngine.resetHandler = { [weak self] in
                Task { @MainActor [weak self] in
                    self?.isContinuousActive = false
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
            let iParam = CHHapticEventParameter(parameterID: .hapticIntensity, value: Float(intensity))
            let sParam = CHHapticEventParameter(parameterID: .hapticSharpness, value: Float(sharpness))
            let event = CHHapticEvent(eventType: .hapticTransient, parameters: [iParam, sParam], relativeTime: 0)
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
            statusText = "Continuous Drive Active — Move Sliders Live"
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
                    CHHapticParameterCurve.ControlPoint(relativeTime: 0.0, value: 0.0),
                    CHHapticParameterCurve.ControlPoint(relativeTime: dur, value: 1.0)
                ],
                relativeTime: 0
            )
            let pattern = try CHHapticPattern(events: [event], parameterCurves: [curve])
            let player = try engine.makePlayer(with: pattern)
            try player.start(atTime: 0)

            isSweeping = true
            sweepStartDate = Date()
            statusText = String(format: "Sweeping 0%% → 100%% Sharpness (%.1fs)...", dur)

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
                CHHapticEvent(
                    eventType: .hapticContinuous,
                    parameters: [.init(parameterID: .hapticIntensity, value: amp), .init(parameterID: .hapticSharpness, value: 0.65)],
                    relativeTime: $0.t,
                    duration: $0.d
                )
            }
        case .geigerBurst:
            let offsets: [Double] = [0.0, 0.06, 0.18, 0.21, 0.29, 0.44, 0.47, 0.51, 0.63, 0.78]
            events = offsets.map {
                CHHapticEvent(
                    eventType: .hapticTransient,
                    parameters: [.init(parameterID: .hapticIntensity, value: amp), .init(parameterID: .hapticSharpness, value: 1.0)],
                    relativeTime: $0
                )
            }
        case .rampUp:
            events = [
                CHHapticEvent(
                    eventType: .hapticContinuous,
                    parameters: [.init(parameterID: .hapticIntensity, value: 0.15), .init(parameterID: .hapticSharpness, value: 0.2)],
                    relativeTime: 0.0,
                    duration: 1.5
                )
            ]
        }

        do {
            try engine.start()
            var curves: [CHHapticParameterCurve] = []
            if preset == .rampUp {
                curves.append(
                    CHHapticParameterCurve(
                        parameterID: .hapticIntensityControl,
                        controlPoints: [.init(relativeTime: 0.0, value: 0.1), .init(relativeTime: 1.5, value: amp)],
                        relativeTime: 0
                    )
                )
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

    private func startMetronome() {
        stopContinuousDrive()
        guard isSupported else { return }
        isMetronomeActive = true
        let interval = 60.0 / Swift.max(40.0, Swift.min(metronomeBPM, 220.0))
        statusText = String(format: "Metronome Running • %.0f BPM", metronomeBPM)
        metronomeTimer?.invalidate()
        fireTransientPulse()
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

// MARK: - 9. Per-Core CPU, Live Network Speedometer, ProMotion Hz, BLE 5.3 & Bonjour Radar

struct BLEDeviceItem: Identifiable, Sendable {
    let id: UUID
    let name: String
    let rssi: Int
    let lastSeen: Date
}

struct LocalServiceItem: Identifiable, Hashable, Sendable {
    let id: String
    let name: String
    let serviceType: String
}

@MainActor
final class SystemRadioManager: NSObject, ObservableObject, CBCentralManagerDelegate {
    // Compute & Display
    @Published var perCoreCPU: [Double] = []
    @Published var totalCPUPct: Double = 0.0
    @Published var liveRefreshHz: Int = 60
    @Published var maxRefreshHz: Int = 60
    @Published var brightnessPct: Int = 50
    @Published var ramUsedGB: Double = 0
    @Published var ramTotalGB: Double = 0
    @Published var freeStorageGB: Double = 0
    @Published var systemUptimeText: String = "--"

    // Live Network Throughput & Interfaces
    @Published var netDownKBps: Double = 0
    @Published var netUpKBps: Double = 0
    @Published var netDownHistory: [Double] = Array(repeating: 0, count: 60)
    @Published var activeInterface: String = "Checking..."
    @Published var localIPv4: String = "--"
    @Published var cellularRadio: String = "--"

    // BLE 5.3 Scanner
    @Published var isScanningBLE: Bool = false
    @Published var bleStatusText: String = "Idle"
    @Published var bleDevices: [BLEDeviceItem] = []

    // Local Network Bonjour / Matter / Thread Radar
    @Published var isBrowsingLAN: Bool = false
    @Published var lanServices: [LocalServiceItem] = []

    // Opt-In Proximity Sensor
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

    private let pathMonitor = NWPathMonitor()
    private let pathQueue = DispatchQueue(label: "com.sensorhub.netpath")
    private var centralManager: CBCentralManager?
    private var bleMap: [UUID: BLEDeviceItem] = [:]
    private var lanBrowsers: [NWBrowser] = []
    private var lanServiceMap: [String: LocalServiceItem] = [:]
    private let telephony = CTTelephonyNetworkInfo()

    override init() {
        super.init()
        maxRefreshHz = UIScreen.main.maximumFramesPerSecond
        ramTotalGB = Double(ProcessInfo.processInfo.physicalMemory) / 1_073_741_824.0
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleProximityChange),
            name: UIDevice.proximityStateDidChangeNotification,
            object: nil
        )
        start()
    }

    @objc private func handleProximityChange() {
        proximityNear = UIDevice.current.proximityState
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
        stopBLEScan()
        stopLANRadar()
    }

    private func startDisplayLink() {
        displayLink?.invalidate()
        let link = CADisplayLink(target: self, selector: #selector(onDisplayFrame(_:)))
        link.add(to: .main, forMode: .common)
        displayLink = link
    }

    @objc private func onDisplayFrame(_ link: CADisplayLink) {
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
        pathMonitor.pathUpdateHandler = { [weak self] path in
            let iface: String
            if path.usesInterfaceType(.wifi) { iface = "Wi-Fi 6E" }
            else if path.usesInterfaceType(.cellular) { iface = "Cellular" }
            else if path.usesInterfaceType(.wiredEthernet) { iface = "USB-C Ethernet" }
            else if path.status == .satisfied { iface = "Connected" }
            else { iface = "Offline" }

            Task { @MainActor [weak self] in
                self?.activeInterface = iface
                self?.localIPv4 = Self.fetchLocalIPv4() ?? "--"
            }
        }
        pathMonitor.start(queue: pathQueue)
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

    // MARK: BLE 5.3 Scanner

    func toggleBLEScan() {
        if isScanningBLE { stopBLEScan() } else { startBLEScan() }
    }

    private func startBLEScan() {
        bleMap.removeAll()
        bleDevices.removeAll()
        if centralManager == nil {
            centralManager = CBCentralManager(delegate: self, queue: nil)
        }
        isScanningBLE = true
        if centralManager?.state == .poweredOn {
            bleStatusText = "Scanning Bluetooth 5.3..."
            centralManager?.scanForPeripherals(withServices: nil, options: [CBCentralManagerScanOptionAllowDuplicatesKey: true])
        } else {
            bleStatusText = "Waiting for Bluetooth radio..."
        }
    }

    func stopBLEScan() {
        centralManager?.stopScan()
        isScanningBLE = false
        bleStatusText = "Paused"
    }

    nonisolated func centralManagerDidUpdateState(_ central: CBCentralManager) {
        let state = central.state
        Task { @MainActor in
            switch state {
            case .poweredOn:
                if self.isScanningBLE {
                    self.bleStatusText = "Scanning Bluetooth 5.3..."
                    self.centralManager?.scanForPeripherals(withServices: nil, options: [CBCentralManagerScanOptionAllowDuplicatesKey: true])
                } else {
                    self.bleStatusText = "Bluetooth Ready"
                }
            case .unauthorized: self.bleStatusText = "Bluetooth Permission Denied"; self.isScanningBLE = false
            case .poweredOff:   self.bleStatusText = "Bluetooth Powered Off"; self.isScanningBLE = false
            default:            self.bleStatusText = "Bluetooth Unavailable"
            }
        }
    }

    nonisolated func centralManager(_ central: CBCentralManager, didDiscover peripheral: CBPeripheral, advertisementData: [String: Any], rssi RSSI: NSNumber) {
        let id = peripheral.identifier
        let advName = advertisementData[CBAdvertisementDataLocalNameKey] as? String
        let name = peripheral.name ?? advName ?? "BLE Device \(id.uuidString.prefix(4))"
        let rssiVal = RSSI.intValue
        guard rssiVal < 0 else { return }

        Task { @MainActor in
            self.bleMap[id] = BLEDeviceItem(id: id, name: name, rssi: rssiVal, lastSeen: Date())
            self.bleDevices = self.bleMap.values.sorted { $0.rssi > $1.rssi }
        }
    }

    // MARK: Local Bonjour / Matter / Thread Radar

    func toggleLANRadar() {
        if isBrowsingLAN { stopLANRadar() } else { startLANRadar() }
    }

    private func startLANRadar() {
        stopLANRadar()
        lanServiceMap.removeAll()
        lanServices.removeAll()
        isBrowsingLAN = true

        let serviceTypes = ["_airplay._tcp", "_hap._tcp", "_matter._tcp", "_meshcop._udp", "_ssh._tcp"]
        for sType in serviceTypes {
            let browser = NWBrowser(for: .bonjour(type: sType, domain: nil), using: .tcp)
            browser.browseResultsChangedHandler = { [weak self] results, _ in
                let discovered: [LocalServiceItem] = results.compactMap { res in
                    if case let .service(name, type, _, _) = res.endpoint {
                        return LocalServiceItem(id: "\(type):\(name)", name: name, serviceType: type)
                    }
                    return nil
                }
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    for item in discovered {
                        self.lanServiceMap[item.id] = item
                    }
                    self.lanServices = self.lanServiceMap.values.sorted { $0.name < $1.name }
                }
            }
            browser.start(queue: pathQueue)
            lanBrowsers.append(browser)
        }
    }

    func stopLANRadar() {
        for b in lanBrowsers { b.cancel() }
        lanBrowsers.removeAll()
        isBrowsingLAN = false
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
            csv += csvRow(for: sample)
            csv += "\n"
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
        isScanning = true
        let cc = (countryCode ?? Locale.current.region?.identifier ?? "US").uppercased()
        statusText = state.map { "Scanning stations near \($0), \(cc)..." } ?? "Scanning \(cc) broadcast stations..."

        Task {
            let mirrors = [
                "https://de1.api.radio-browser.info",
                "https://nl1.api.radio-browser.info",
                "https://at1.api.radio-browser.info"
            ]

            var fetched: [RawStationDTO] = []
            for host in mirrors {
                var comps = URLComponents(string: "\(host)/json/stations/search")
                var items: [URLQueryItem] = [
                    URLQueryItem(name: "countrycode", value: cc),
                    URLQueryItem(name: "hidebroken", value: "true"),
                    URLQueryItem(name: "order", value: "clickcount"),
                    URLQueryItem(name: "reverse", value: "true"),
                    URLQueryItem(name: "limit", value: "30")
                ]
                if let state, !state.isEmpty {
                    items.append(URLQueryItem(name: "state", value: state))
                }
                comps?.queryItems = items
                guard let url = comps?.url else { continue }

                var req = URLRequest(url: url)
                req.setValue("iPhoneSensorHub/2.0", forHTTPHeaderField: "User-Agent")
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
                    guard let url = URL(string: "\(host)/json/stations/search?countrycode=\(cc)&hidebroken=true&order=clickcount&reverse=true&limit=25") else { continue }
                    var req = URLRequest(url: url)
                    req.setValue("iPhoneSensorHub/2.0", forHTTPHeaderField: "User-Agent")
                    req.timeoutInterval = 8.0
                    if let (data, _) = try? await URLSession.shared.data(for: req),
                       let decoded = try? JSONDecoder().decode([RawStationDTO].self, from: data),
                       !decoded.isEmpty {
                        fetched = decoded
                        break
                    }
                }
            }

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
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .default)
        try? session.setActive(true)

        player?.pause()
        let item = AVPlayerItem(url: url)
        let newPlayer = AVPlayer(playerItem: item)
        newPlayer.play()
        player = newPlayer
        playingStationID = station.id
    }

    func stopPlayback() {
        player?.pause()
        player = nil
        playingStationID = nil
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
            guard ext == "csv" || ext == "json" else { return nil }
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
        return nil
    }

    private func parseCSV(url: URL) -> ParsedDataset? {
        guard let text = try? String(contentsOf: url, encoding: .utf8) else { return nil }
        let rawLines = text.components(separatedBy: .newlines).filter { !$0.trimmingCharacters(in: .whitespaces).isEmpty }
        guard rawLines.count >= 2 else { return nil }

        let headers = rawLines[0].split(separator: ",", omittingEmptySubsequences: false).map {
            String($0).trimmingCharacters(in: .whitespacesAndNewlines)
        }
        guard !headers.isEmpty else { return nil }

        var colStrings: [[String]] = Array(repeating: [], count: headers.count)
        let dataLines = rawLines.dropFirst()
        for line in dataLines {
            let parts = line.split(separator: ",", omittingEmptySubsequences: false).map {
                String($0).trimmingCharacters(in: .whitespacesAndNewlines)
            }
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
                if let num = obj[key] as? NSNumber {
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

// MARK: - 11. Main SwiftUI Dashboard (Apple HIG + Customizable Widgets + Menus)

struct SensorHubDashboardView: View {
    @StateObject private var layout = DashboardLayoutStore()
    @StateObject private var atomicTime = AtomicTimeManager()
    @StateObject private var power = PowerTelemetryManager()
    @StateObject private var location = LocationSensorManager()
    @StateObject private var optical = OpticalDepthManager()
    @StateObject private var motion = MotionSensorManager()
    @StateObject private var headphone = HeadphoneMotionSensorManager()
    @StateObject private var audio = AudioSensorManager()
    @StateObject private var taptic = TapticResonanceManager()
    @StateObject private var sysRadio = SystemRadioManager()
    @StateObject private var radioScanner = RadioStationManager()
    @StateObject private var recorder = TelemetryRecorderManager()
    @StateObject private var logLibrary = LocalLogLibraryManager()

    @State private var isAllPaused: Bool = false
    @State private var showCustomizeSheet: Bool = false
    @State private var showRecorderSheet: Bool = false
    @State private var showDataViewerSheet: Bool = false
    @State private var showStarMapPage: Bool = false
    @State private var showAppIconSheet: Bool = false
    @State private var showAllGuideSheet: Bool = false
    @State private var selectedIMUGraph: Int = 0
    @State private var selectedAudioTab: Int = 0

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(spacing: 16) {
                    statusStrip

                    if layout.visibleWidgets.isEmpty {
                        emptyDashboardState
                    } else {
                        ForEach(layout.visibleWidgets) { config in
                            widgetView(for: config)
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }
            .background(HIGTheme.canvas.ignoresSafeArea())
            .navigationTitle("iPhone Sensor Hub")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    leadingToolbarMenu
                }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    trailingToolbarButtons
                }
            }
            .sheet(isPresented: $showCustomizeSheet) {
                CustomizeWidgetsSheet(layout: layout)
            }
            .sheet(isPresented: $showRecorderSheet) {
                TelemetryRecorderSheet(
                    recorder: recorder,
                    onToggleRecord: toggleRecording,
                    onOpenViewer: {
                        logLibrary.refreshFiles()
                        showRecorderSheet = false
                        showDataViewerSheet = true
                    }
                )
            }
            .sheet(isPresented: $showDataViewerSheet) {
                LocalDataViewerSheet(library: logLibrary)
            }
            .sheet(isPresented: $showAppIconSheet) {
                AppIconExporterSheet()
            }
            .sheet(isPresented: $showAllGuideSheet) {
                AllSensorsGuideSheet()
            }
            .fullScreenCover(isPresented: $showStarMapPage) {
                StarMapView(location: location, motion: motion, atomicTime: atomicTime)
            }
            .onAppear {
                motion.onVibrationSample = { [weak taptic] vibG in
                    taptic?.recordChassisVibration(vibG)
                }
            }
        }
    }

    private var leadingToolbarMenu: some View {
        Menu {
            Button {
                showCustomizeSheet = true
            } label: {
                Label("Arrange & Toggle Widgets...", systemImage: "square.grid.2x2")
            }

            Menu("Apply Layout Preset") {
                ForEach(DashboardPreset.allCases) { preset in
                    Button(preset.rawValue) {
                        layout.applyPreset(preset)
                    }
                }
            }

            Divider()

            Button {
                logLibrary.refreshFiles()
                showDataViewerSheet = true
            } label: {
                Label("Local CSV / JSON Data Viewer...", systemImage: "chart.xyaxis.line")
            }

            Button {
                showRecorderSheet = true
            } label: {
                Label(
                    recorder.isRecording ? "Stop & Export Log (\(recorder.samples.count))" : "Black-Box Telemetry Recorder...",
                    systemImage: recorder.isRecording ? "record.circle.fill" : "waveform.and.magnifyingglass"
                )
            }

            Divider()

            Button {
                showStarMapPage = true
            } label: {
                Label("Launch Interactive Star Map", systemImage: "sparkles")
            }

            Button {
                showAppIconSheet = true
            } label: {
                Label("Export 1024×1024 App Icon PNG", systemImage: "app.badge")
            }

            Button {
                showAllGuideSheet = true
            } label: {
                Label("All Sensor Features Guide", systemImage: "info.circle")
            }
        } label: {
            Image(systemName: "line.3.horizontal.decrease.circle")
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(.cyan)
                .frame(minWidth: HIGTheme.minTap, minHeight: HIGTheme.minTap)
                .contentShape(Rectangle())
        }
        .accessibilityLabel("Dashboard Menu")
    }

    private var trailingToolbarButtons: some View {
        HStack(spacing: 4) {
            Button {
                showCustomizeSheet = true
            } label: {
                Image(systemName: "slider.horizontal.3")
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundStyle(.cyan)
                    .frame(minWidth: HIGTheme.minTap, minHeight: HIGTheme.minTap)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("Customize Widgets")

            Button {
                toggleMasterPause()
            } label: {
                Image(systemName: isAllPaused ? "play.circle.fill" : "pause.circle.fill")
                    .font(.system(size: 20, weight: .semibold))
                    .foregroundStyle(isAllPaused ? .green : .orange)
                    .frame(minWidth: HIGTheme.minTap, minHeight: HIGTheme.minTap)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel(isAllPaused ? "Resume All Sensors" : "Pause All Sensors")
        }
    }

    private var statusStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                StatusPill(
                    icon: atomicTime.isSynced ? "clock.badge.checkmark" : "clock",
                    text: atomicTime.isSynced ? String(format: "%+.0fms", atomicTime.offsetMs) : "Syncing",
                    color: atomicTime.isSynced ? .cyan : .yellow
                )
                StatusPill(
                    icon: power.isChargingOrFull ? "bolt.fill" : "battery.75",
                    text: "\(power.batteryPercent)%",
                    color: power.isChargingOrFull ? .green : .mint
                )
                StatusPill(
                    icon: "thermometer.medium",
                    text: power.thermalStateText,
                    color: power.thermalColor
                )
                StatusPill(
                    icon: "display",
                    text: "\(sysRadio.liveRefreshHz) Hz",
                    color: .purple
                )
                if recorder.isRecording {
                    StatusPill(
                        icon: "record.circle.fill",
                        text: "REC \(recorder.samples.count)",
                        color: .red
                    )
                }
                StatusPill(
                    icon: "square.grid.2x2",
                    text: "\(layout.visibleWidgets.count)/\(SensorWidgetID.allCases.count)",
                    color: .blue
                )
            }
        }
    }

    private var emptyDashboardState: some View {
        VStack(spacing: 14) {
            Image(systemName: "square.grid.2x2")
                .font(.system(size: 40))
                .foregroundStyle(.cyan)
            Text("All Sensor Widgets Hidden")
                .font(.headline)
                .foregroundStyle(HIGTheme.primaryText)
            Text("Open Customize Widgets to choose which sensors appear on your dashboard.")
                .font(.subheadline)
                .foregroundStyle(HIGTheme.secondaryText)
                .multilineTextAlignment(.center)
            Button {
                showCustomizeSheet = true
            } label: {
                Label("Customize Widgets", systemImage: "slider.horizontal.3")
                    .font(.system(size: 15, weight: .bold))
                    .padding(.horizontal, 20)
                    .frame(minHeight: HIGTheme.minTap)
                    .background(Color.cyan)
                    .foregroundStyle(.black)
                    .clipShape(Capsule())
            }
        }
        .padding(28)
        .frame(maxWidth: .infinity)
        .background(HIGTheme.cardSurface)
        .clipShape(RoundedRectangle(cornerRadius: 18))
    }

    @ViewBuilder
    private func widgetView(for config: SensorWidgetConfig) -> some View {
        switch config.id {
        case .atomicTime:   atomicTimeCard(compact: config.isCompact)
        case .skyMap:       starMapEntryCard(compact: config.isCompact)
        case .powerPMU:     powerAndPMUCard(compact: config.isCompact)
        case .opticalDepth: opticalDepthCard(compact: config.isCompact)
        case .gnssLocation: gnssLocationCard(compact: config.isCompact)
        case .motionIMU:    motionAndBarometerCard(compact: config.isCompact)
        case .headphoneIMU: headphoneIMUCard(compact: config.isCompact)
        case .acousticFFT:  acousticAnalyzerCard(compact: config.isCompact)
        case .tapticLab:    tapticResonanceCard(compact: config.isCompact)
        case .computeNet:   computeAndNetworkCard(compact: config.isCompact)
        case .radiosBLE:    radiosAndSystemCard(compact: config.isCompact)
        }
    }

    // MARK: Card 1 — Atomic Time, Solar & Moon Phase

    private func atomicTimeCard(compact: Bool) -> some View {
        WidgetCard(id: .atomicTime, layout: layout) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .center) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(formatAtomicLocal(atomicTime.atomicDate))
                            .font(.system(size: 28, weight: .bold, design: .monospaced))
                            .monospacedDigit()
                            .foregroundStyle(HIGTheme.primaryText)
                            .minimumScaleFactor(0.75)
                            .lineLimit(1)
                        Text("UTC \(formatAtomicUTC(atomicTime.atomicDate))")
                            .font(.system(size: 12, design: .monospaced))
                            .monospacedDigit()
                            .foregroundStyle(.cyan)
                    }
                    Spacer()
                    Button {
                        atomicTime.syncNow()
                    } label: {
                        Label("Sync", systemImage: "arrow.clockwise")
                            .font(.system(size: 13, weight: .bold))
                            .padding(.horizontal, 12)
                            .frame(minWidth: HIGTheme.minTap, minHeight: HIGTheme.minTap)
                            .background(Color.cyan.opacity(0.22))
                            .foregroundStyle(.cyan)
                            .clipShape(Capsule())
                    }
                }

                if !compact {
                    HStack(spacing: 12) {
                        MetricCell(label: "CLOCK DRIFT", value: String(format: "%+.1f ms", atomicTime.offsetMs))
                        MetricCell(label: "NETWORK RTT", value: String(format: "%.1f ms", atomicTime.roundTripMs))
                        MetricCell(label: "STRATUM", value: atomicTime.stratum > 0 ? "L\(atomicTime.stratum)" : "--")
                    }

                    Text(atomicTime.syncStatus)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(HIGTheme.secondaryText)

                    if let sun = location.solarPosition {
                        HStack(spacing: 12) {
                            MetricCell(label: "SOLAR ELEVATION", value: String(format: "%.1f°", sun.elevationDeg))
                            MetricCell(label: "SOLAR AZIMUTH", value: String(format: "%.1f°", sun.azimuthDeg))
                            MetricCell(label: "SKY PHASE", value: sun.phaseLabel)
                        }
                    }

                    moonPhaseStrip
                }
            }
        }
    }

    private var moonPhaseStrip: some View {
        let moon = location.moonTelemetry
        let illumText = String(format: "%.1f%%", moon.illuminationPct)
        let ageText = String(format: "%.1f d", moon.ageDays)
        let posText: String = {
            if let az = moon.azimuthDeg, let el = moon.elevationDeg {
                return String(format: "Az %.0f° • El %+.1f°", az, el)
            }
            return "Awaiting GPS"
        }()

        return HStack(spacing: 12) {
            Image(systemName: moon.sfSymbol)
                .font(.system(size: 28))
                .foregroundStyle(.yellow)
                .frame(width: 40, height: 40)
                .background(Color.yellow.opacity(0.14))
                .clipShape(Circle())

            VStack(alignment: .leading, spacing: 3) {
                Text(moon.phaseName)
                    .font(.system(size: 14, weight: .bold))
                    .foregroundStyle(HIGTheme.primaryText)
                Text("Illum \(illumText) • Age \(ageText) • \(posText)")
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(HIGTheme.secondaryText)
            }
            Spacer(minLength: 0)
        }
        .padding(10)
        .background(HIGTheme.wellSurface)
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }

    // MARK: Card 1B — Interactive Star Map & Celestial Sky Widget

    private func starMapEntryCard(compact: Bool) -> some View {
        let gpsReady = location.latitude != nil && location.longitude != nil
        let moon = location.moonTelemetry
        let headingText = location.trueHeadingDeg.map { String(format: "%.0f° True", $0) } ?? "--"
        let tiltText = String(format: "%+.0f° Pitch", motion.pitchDeg)

        return WidgetCard(id: .skyMap, layout: layout) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(gpsReady ? "GPS + 9-Axis Sky Projection Ready" : "Using Default Sky (Wait for GPS)")
                            .font(.system(size: 13, weight: .semibold))
                            .foregroundStyle(HIGTheme.primaryText)
                        Text("55 Bright Stars • 8 Constellations • Sun & \(moon.phaseName)")
                            .font(.system(size: 12))
                            .foregroundStyle(HIGTheme.secondaryText)
                    }
                    Spacer()
                }

                if !compact {
                    HStack(spacing: 12) {
                        MetricCell(label: "AIM HEADING", value: headingText)
                        MetricCell(label: "DEVICE PITCH", value: tiltText)
                        MetricCell(label: "MOON ILLUM", value: String(format: "%.0f%%", moon.illuminationPct))
                    }
                }

                Button {
                    showStarMapPage = true
                } label: {
                    Label("Launch Live Star Map", systemImage: "sparkles")
                        .font(.system(size: 15, weight: .bold))
                        .frame(maxWidth: .infinity, minHeight: 48)
                        .background(
                            LinearGradient(colors: [.indigo, .purple], startPoint: .leading, endPoint: .trailing)
                        )
                        .foregroundStyle(.white)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                }
            }
        }
    }

    // MARK: Card 2 — Power, PMU Wattage & Thermals

    private func powerAndPMUCard(compact: Bool) -> some View {
        let wattValueText: String = {
            if let w = power.netWatts { return String(format: "%+.2f W", w) }
            if let ceilW = power.estimatedUpperBoundW { return String(format: "< %.1f W", ceilW) }
            return "-- W"
        }()

        return WidgetCard(id: .powerPMU, layout: layout) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 12) {
                    MetricCell(label: "BATTERY", value: "\(power.batteryPercent)% • \(power.batteryStateText)")
                    MetricCell(label: power.isDirectPMUAvailable ? "NET WATTS" : "EST WATTS", value: wattValueText)
                    MetricCell(label: "THERMAL", value: power.thermalStateText)
                }

                if !compact {
                    powerDetailRows
                    SparklineChartView(
                        values: power.wattageHistory,
                        color: .green,
                        title: power.isDirectPMUAvailable ? "LIVE PMU POWER (WATTS)" : "ESTIMATED POWER RATE (WATTS)",
                        unit: "W"
                    )
                    Text(power.pmuAccessMode)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(HIGTheme.secondaryText)
                }
            }
        }
    }

    private var powerDetailRows: some View {
        let voltText = power.voltageV.map { String(format: "%.2f V", $0) } ?? "--"
        let ampText = power.amperageA.map { String(format: "%+.2f A", $0) } ?? "--"
        let tempText = power.batteryTempC.map { String(format: "%.1f °C", $0) } ?? (power.isLowPowerMode ? "Low Power ON" : "Std Mode")
        let adapterOrTimer = power.adapterWatts.map { String(format: "%.0f W PD", $0) } ?? "\(power.stepElapsedSec)s step"
        let cycleOrEta = power.cycleCount.map { "\($0) cycles" } ?? power.estimatedTimeRemainingText

        return HStack(spacing: 12) {
            MetricCell(label: power.isDirectPMUAvailable ? "VOLT / AMP" : "STEP TIMER", value: power.isDirectPMUAvailable ? "\(voltText) • \(ampText)" : adapterOrTimer)
            MetricCell(label: power.isDirectPMUAvailable ? "BATT TEMP" : "POWER MODE", value: tempText)
            MetricCell(label: power.isDirectPMUAvailable ? "CYCLES" : "EST TIME", value: cycleOrEta)
        }
    }

    // MARK: Card 3 — Optical, LiDAR Depth Bitmap, 4-Lens Lux/Tint/Mireds & TrueDepth

    private func opticalDepthCard(compact: Bool) -> some View {
        WidgetCard(id: .opticalDepth, layout: layout) {
            VStack(alignment: .leading, spacing: 12) {
                Picker("Optical Pipeline", selection: Binding(
                    get: { optical.mode },
                    set: { optical.setMode($0) }
                )) {
                    ForEach(OpticalMode.allCases) { mode in
                        Text(mode.rawValue).tag(mode)
                    }
                }
                .pickerStyle(.segmented)

                Text(optical.statusText)
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundStyle(HIGTheme.secondaryText)

                if !compact {
                    switch optical.mode {
                    case .lidarAR:
                        lidarDepthSection
                    case .photometerSweep, .multiCamDual:
                        photometerSection
                    case .trueDepthFace:
                        trueDepthFaceSection
                    case .off:
                        EmptyView()
                    }
                }
            }
        }
    }

    private var lidarDepthSection: some View {
        VStack(spacing: 12) {
            ZStack {
                if let img = optical.depthBitmap {
                    Image(uiImage: img)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(maxHeight: 230)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                } else {
                    RoundedRectangle(cornerRadius: 12)
                        .fill(HIGTheme.wellSurface)
                        .frame(height: 180)
                        .overlay(
                            Text("Waiting for LiDAR Depth Frames...")
                                .font(.system(size: 13, design: .monospaced))
                                .foregroundStyle(HIGTheme.secondaryText)
                        )
                }

                // Center Precision Distance Reticle
                VStack(spacing: 6) {
                    Circle()
                        .strokeBorder(Color.white, lineWidth: 2)
                        .frame(width: 24, height: 24)
                    if let c = optical.centerDistanceM {
                        Text(String(format: "%.2f m (%d mm)", c, Int((c * 1000).rounded())))
                            .font(.system(size: 12, weight: .bold, design: .monospaced))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .background(.black.opacity(0.75))
                            .foregroundStyle(.white)
                            .clipShape(Capsule())
                    }
                }
            }
            .frame(maxWidth: .infinity)

            lidarBottomMetrics
        }
    }

    private var lidarBottomMetrics: some View {
        let nearText = optical.minDistanceM.map { String(format: "%.2f m", $0) } ?? "--"
        let farText = optical.maxDistanceM.map { String(format: "%.2f m", $0) } ?? "--"
        let lightText = optical.arAmbientLumens.map { String(format: "%.0f lm", $0) } ?? "--"
        let kelvinVal = optical.arColorTempKelvin
        let kelvinText = kelvinVal.map { String(format: "%.0f K", $0) } ?? "--"
        let miredText = kelvinVal.map { String(format: "%.0f MK⁻¹", 1_000_000.0 / Swift.max($0, 1000.0)) } ?? "--"

        return VStack(spacing: 10) {
            HStack(spacing: 12) {
                MetricCell(label: "NEAREST", value: nearText)
                MetricCell(label: "FARTHEST", value: farText)
                MetricCell(label: "AR LIGHT", value: lightText)
            }
            HStack(spacing: 12) {
                MetricCell(label: "COLOR TEMP", value: kelvinText)
                MetricCell(label: "MIREDS", value: miredText)
                MetricCell(label: "SPECTRUM", value: kelvinDescriptor(kelvinVal ?? 5500))
            }
        }
    }

    private func kelvinDescriptor(_ k: Double) -> String {
        if k < 3000 { return "Warm Candle" }
        if k < 4200 { return "Warm White" }
        if k < 5800 { return "Neutral Day" }
        if k < 7200 { return "Cool Shade" }
        return "Deep Blue Sky"
    }

    private func kelvinSwatchColor(_ kelvin: Double) -> Color {
        let k = Swift.max(1800.0, Swift.min(kelvin, 10000.0)) / 100.0
        let r: Double = k <= 66 ? 255.0 : Swift.min(Swift.max(329.698727 * Darwin.pow(k - 60.0, -0.1332047592), 0), 255)
        let g: Double = k <= 66
            ? Swift.min(Swift.max(99.4708025861 * Darwin.log(k) - 161.1195681661, 0), 255)
            : Swift.min(Swift.max(288.1221695283 * Darwin.pow(k - 60.0, -0.0755148492), 0), 255)
        let b: Double = k >= 66 ? 255.0 : (k <= 19 ? 0.0 : Swift.min(Swift.max(138.5177312231 * Darwin.log(k - 10.0) - 305.0447927307, 0), 255))
        return Color(red: r / 255.0, green: g / 255.0, blue: b / 255.0)
    }

    private var photometerSection: some View {
        let orderedIDs = ["back-wide", "back-ultra", "back-tele", "front-true"]
        return VStack(alignment: .leading, spacing: 10) {
            Text("ACTIVE LENS: \(optical.activeSweepLensName)")
                .font(.system(size: 11, weight: .bold, design: .monospaced))
                .foregroundStyle(.purple)

            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 10) {
                ForEach(orderedIDs, id: \.self) { id in
                    photometerLensTile(id: id)
                }
            }
        }
    }

    @ViewBuilder
    private func photometerLensTile(id: String) -> some View {
        if let r = optical.lensReadings[id] {
            let shutterDenom = 1.0 / Swift.max(r.shutterSeconds, 1e-6)
            let exposureLine = String(format: "%.1f fc • EV %.1f • ISO %.0f", r.footCandles, r.ev100, r.iso)
            let colorLine = String(format: "%.0fK • Tint %+.0f • %.0f MK⁻¹", r.kelvin, r.tint, r.mireds)
            let rgbLine = String(format: "RGB %.1f / %.1f / %.1f • 1/%.0fs", r.redGain, r.greenGain, r.blueGain, shutterDenom)

            VStack(alignment: .leading, spacing: 5) {
                HStack {
                    Circle()
                        .fill(kelvinSwatchColor(Double(r.kelvin)))
                        .frame(width: 10, height: 10)
                    Text(r.label)
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(HIGTheme.primaryText)
                        .lineLimit(1)
                    Spacer()
                    Text(r.positionLabel)
                        .font(.system(size: 11, weight: .semibold, design: .monospaced))
                        .foregroundStyle(.purple)
                }
                Text(formatLux(r.lux))
                    .font(.system(size: 18, weight: .bold, design: .monospaced))
                    .foregroundStyle(.yellow)
                Text(exposureLine)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(HIGTheme.secondaryText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                Text(colorLine)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(.cyan)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
                Text(rgbLine)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(HIGTheme.secondaryText)
                    .lineLimit(1)
                    .minimumScaleFactor(0.85)
            }
            .padding(11)
            .background(HIGTheme.wellSurface)
            .clipShape(RoundedRectangle(cornerRadius: 12))
        } else {
            VStack(alignment: .leading, spacing: 6) {
                Text(id)
                    .font(.system(size: 12, weight: .bold))
                    .foregroundStyle(HIGTheme.primaryText)
                Text("Sampling...")
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundStyle(HIGTheme.secondaryText)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(11)
            .background(HIGTheme.wellSurface)
            .clipShape(RoundedRectangle(cornerRadius: 12))
        }
    }

    private var trueDepthFaceSection: some View {
        let distText = optical.faceDistanceMM.map { String(format: "%.0f mm (%.1f cm)", $0, $0 / 10.0) } ?? "--"
        let gazeText = String(format: "X:%+.2f Y:%+.2f", optical.gazeVector.x, optical.gazeVector.y)
        let kelvinText = optical.arColorTempKelvin.map { String(format: "%.0f K", $0) } ?? "--"

        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                MetricCell(label: "EYE DISTANCE", value: optical.faceDetected ? distText : "No Face")
                MetricCell(label: "GAZE (MIRRORED)", value: optical.faceDetected ? gazeText : "--")
                MetricCell(label: "AMBIENT K", value: kelvinText)
            }

            if !optical.blendshapes.isEmpty {
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                    ForEach(optical.blendshapes) { shape in
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text(shape.label)
                                    .font(.system(size: 11, weight: .semibold))
                                    .foregroundStyle(HIGTheme.primaryText)
                                Spacer()
                                Text("\(Int((shape.value * 100).rounded()))%")
                                    .font(.system(size: 11, design: .monospaced))
                                    .foregroundStyle(.purple)
                            }
                            ProgressView(value: Double(shape.value), total: 1.0)
                                .tint(.purple)
                        }
                        .padding(9)
                        .background(HIGTheme.wellSurface)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                    }
                }
            }
        }
    }

    // MARK: Card 4 — Dual-Frequency GNSS, Compass & Solar Alignment

    private func gnssLocationCard(compact: Bool) -> some View {
        let latText = location.latitude.map { String(format: "%.6f°", $0) } ?? "--"
        let lonText = location.longitude.map { String(format: "%.6f°", $0) } ?? "--"
        let altText = location.altitudeMeters.map { String(format: "%.1f m", $0) } ?? "--"
        let speedText = location.speedMps.map { String(format: "%.1f m/s", $0) } ?? "--"
        let headingText = location.trueHeadingDeg.map { String(format: "%.1f° True", $0) } ?? (location.magneticHeadingDeg.map { String(format: "%.1f° Mag", $0) } ?? "--")

        return WidgetCard(id: .gnssLocation, layout: layout) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 12) {
                    MetricCell(label: "LATITUDE", value: latText)
                    MetricCell(label: "LONGITUDE", value: lonText)
                }

                if !compact {
                    HStack(spacing: 12) {
                        MetricCell(label: "ALTITUDE (MSL)", value: altText)
                        MetricCell(label: "GROUND SPEED", value: speedText)
                        MetricCell(label: "COMPASS", value: headingText)
                    }

                    gnssAccuracyText
                    solarAlignmentBanner
                }
            }
        }
    }

    private var gnssAccuracyText: some View {
        let hAcc = location.horizontalAccuracyM.map { String(format: "±%.1f m", $0) } ?? "--"
        let vAcc = location.verticalAccuracyM.map { String(format: "±%.1f m", $0) } ?? "--"
        let city = location.resolvedCity.map { " • \($0)" } ?? ""
        return Text("H-Acc: \(hAcc)  •  V-Acc: \(vAcc)\(city)")
            .font(.system(size: 11, design: .monospaced))
            .foregroundStyle(HIGTheme.secondaryText)
    }

    @ViewBuilder
    private var solarAlignmentBanner: some View {
        if let sun = location.solarPosition, let heading = location.trueHeadingDeg {
            let rawDiff = abs(sun.azimuthDeg - heading)
            let diff = Swift.min(rawDiff, 360.0 - rawDiff)
            let aligned = diff < 12.0
            HStack(spacing: 8) {
                Image(systemName: aligned ? "sun.max.fill" : "safari")
                    .foregroundStyle(aligned ? .yellow : .blue)
                Text(aligned ? "Aligned with Sun Azimuth (\(String(format: "%.0f°", sun.azimuthDeg)))" : String(format: "Sun is %.0f° off your heading", diff))
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundStyle(aligned ? .yellow : HIGTheme.secondaryText)
                Spacer()
            }
            .padding(10)
            .background(HIGTheme.wellSurface)
            .clipShape(RoundedRectangle(cornerRadius: 10))
        }
    }

    // MARK: Card 5 — 9-Axis IMU, EMF Detector, Barometer & 10 Hz Data Logger

    private func motionAndBarometerCard(compact: Bool) -> some View {
        let pressText = motion.pressureKPa.map { String(format: "%.1f hPa", $0 * 10.0) } ?? "--"
        return WidgetCard(id: .motionIMU, layout: layout) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 12) {
                    MetricCell(label: "TOTAL G / VIB", value: String(format: "%.2fg • %.3fg", motion.totalG, motion.userVibrationG))
                    MetricCell(label: "MAG EMF", value: String(format: "%.1f µT", motion.magMagnitudeUT))
                    MetricCell(label: "BAROMETER", value: pressText)
                }

                if !compact {
                    imuOscilloscopeSection
                    imuDetailMetricsSection
                    imuLoggingBar
                }
            }
        }
    }

    private var imuOscilloscopeSection: some View {
        VStack(spacing: 10) {
            Picker("IMU Scope", selection: $selectedIMUGraph) {
                Text("Seismograph").tag(0)
                Text("EMF (µT)").tag(1)
                Text("Barometer").tag(2)
            }
            .pickerStyle(.segmented)

            if selectedIMUGraph == 0 {
                SparklineChartView(
                    values: motion.seismographHistory,
                    color: .orange,
                    title: "CHASSIS VIBRATION SEISMOGRAPH (g)",
                    unit: "g"
                )
            } else if selectedIMUGraph == 1 {
                SparklineChartView(
                    values: motion.magHistory,
                    color: .cyan,
                    title: "MAGNETIC FLUX / EMF DETECTOR (µT)",
                    unit: "µT"
                )
            } else {
                SparklineChartView(
                    values: motion.pressureHistory,
                    color: .blue,
                    title: "BAROMETRIC PRESSURE TREND (hPa)",
                    unit: "hPa"
                )
            }
        }
    }

    private var imuDetailMetricsSection: some View {
        let relAltText = motion.relativeAltitudeM.map { String(format: "%+.2f m", $0) } ?? "--"
        let stepsText = motion.stepCount.map { "\($0)" } ?? "--"
        return VStack(spacing: 10) {
            HStack(spacing: 12) {
                MetricCell(label: "PITCH / ROLL", value: String(format: "%+.0f° / %+.0f°", motion.pitchDeg, motion.rollDeg))
                MetricCell(label: "GYRO (rad/s)", value: String(format: "%.1f, %.1f, %.1f", motion.gyroX, motion.gyroY, motion.gyroZ))
            }
            HStack(spacing: 12) {
                MetricCell(label: "REL ALTITUDE", value: relAltText)
                MetricCell(label: "STEPS TODAY", value: stepsText)
                MetricCell(label: "YAW", value: String(format: "%+.0f°", motion.yawDeg))
            }
        }
    }

    private var imuLoggingBar: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                Button {
                    motion.toggleIMULogging {
                        logLibrary.refreshFiles()
                    }
                } label: {
                    Label(
                        motion.isLoggingIMU ? "Stop IMU Log (\(motion.imuLogCount))" : "Record IMU (10 Hz)",
                        systemImage: motion.isLoggingIMU ? "stop.circle.fill" : "record.circle"
                    )
                    .font(.system(size: 13, weight: .bold))
                    .frame(maxWidth: .infinity, minHeight: HIGTheme.minTap)
                    .background(motion.isLoggingIMU ? Color.red.opacity(0.25) : Color.orange.opacity(0.22))
                    .foregroundStyle(motion.isLoggingIMU ? .red : .orange)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                }

                Button {
                    logLibrary.refreshFiles()
                    showDataViewerSheet = true
                } label: {
                    Label("Viewer", systemImage: "chart.xyaxis.line")
                        .font(.system(size: 13, weight: .bold))
                        .padding(.horizontal, 14)
                        .frame(minWidth: HIGTheme.minTap, minHeight: HIGTheme.minTap)
                        .background(Color.white.opacity(0.10))
                        .foregroundStyle(HIGTheme.primaryText)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                }
            }

            if let msg = motion.lastIMULogMessage {
                Text(msg)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(HIGTheme.secondaryText)
            }
        }
    }

    // MARK: Card 6 — AirPods / Headphone 9-Axis Spatial IMU

    private func headphoneIMUCard(compact: Bool) -> some View {
        let relYaw = headphone.headYawDeg - motion.yawDeg
        return WidgetCard(id: .headphoneIMU, layout: layout) {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text(headphone.statusText)
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundStyle(HIGTheme.secondaryText)
                    Spacer()
                    Button {
                        headphone.toggle()
                    } label: {
                        Text(headphone.isActive ? "Stop" : "Start")
                            .font(.system(size: 13, weight: .bold))
                            .padding(.horizontal, 14)
                            .frame(minWidth: HIGTheme.minTap, minHeight: HIGTheme.minTap)
                            .background(Color.indigo.opacity(0.28))
                            .foregroundStyle(.indigo)
                            .clipShape(Capsule())
                    }
                }

                if !compact {
                    HStack(spacing: 12) {
                        MetricCell(label: "HEAD PITCH", value: String(format: "%+.1f°", headphone.headPitchDeg))
                        MetricCell(label: "HEAD ROLL", value: String(format: "%+.1f°", headphone.headRollDeg))
                        MetricCell(label: "HEAD YAW", value: String(format: "%+.1f°", headphone.headYawDeg))
                    }
                    HStack(spacing: 12) {
                        MetricCell(label: "HEAD ACCEL", value: String(format: "%.3f g", headphone.headAccelG))
                        MetricCell(label: "Δ YAW vs PHONE", value: String(format: "%+.1f°", relYaw))
                    }
                }
            }
        }
    }

    // MARK: Card 7 — Acoustic 48-Band FFT, Lock-In Amplifier, Musical Tuner & Audio Logger

    private func acousticAnalyzerCard(compact: Bool) -> some View {
        let tabTitles = ["48-Band FFT", "Lock-In Amp", "Tuner"]

        // NOTE: Keep your existing WidgetCard(...) opening line if it includes an `onInfo:` parameter
        return WidgetCard(id: .acousticFFT, layout: layout) {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text(audio.statusText)
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundStyle(HIGTheme.secondaryText)
                    Spacer()
                    Button {
                        audio.toggle()
                    } label: {
                        Text(audio.isActive ? "Stop Mic" : "Start Mic")
                            .font(.system(size: 13, weight: .bold))
                            .padding(.horizontal, 14)
                            .frame(minWidth: HIGTheme.minTap, minHeight: HIGTheme.minTap)
                            .background(Color.pink.opacity(0.24))
                            .foregroundStyle(.pink)
                            .clipShape(Capsule())
                    }
                }

                // Custom 44pt HIG Tab Bar (stays responsive during high-FPS FFT redraws)
                HStack(spacing: 4) {
                    ForEach(0..<3, id: \.self) { idx in
                        Button {
                            withAnimation(.easeInOut(duration: 0.2)) {
                                selectedAudioTab = idx
                            }
                            UIImpactFeedbackGenerator(style: .light).impactOccurred()
                        } label: {
                            Text(tabTitles[idx])
                                .font(.system(size: 12, weight: selectedAudioTab == idx ? .bold : .semibold))
                                .foregroundStyle(selectedAudioTab == idx ? .white : HIGTheme.secondaryText)
                                .lineLimit(1)
                                .minimumScaleFactor(0.85)
                                .frame(maxWidth: .infinity, minHeight: HIGTheme.minTap)
                                .background(selectedAudioTab == idx ? Color.pink.opacity(0.32) : Color.clear)
                                .clipShape(RoundedRectangle(cornerRadius: 10))
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(4)
                .background(HIGTheme.wellSurface)
                .clipShape(RoundedRectangle(cornerRadius: 12))

                // Swipeable Instrument Content Area (swipe left/right to switch tabs)
                Group {
                    if selectedAudioTab == 0 {
                        acousticFFTSection(compact: compact)
                    } else if selectedAudioTab == 1 {
                        acousticLockInSection
                    } else {
                        acousticTunerSection
                    }
                }
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 28)
                        .onEnded { value in
                            let dx = value.translation.width
                            let dy = value.translation.height
                            // Only switch on clear horizontal swipes so vertical scrolling stays smooth
                            guard abs(dx) > abs(dy) * 1.4, abs(dx) > 40 else { return }
                            if dx < 0 && selectedAudioTab < 2 {
                                withAnimation(.easeInOut(duration: 0.2)) {
                                    selectedAudioTab += 1
                                }
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            } else if dx > 0 && selectedAudioTab > 0 {
                                withAnimation(.easeInOut(duration: 0.2)) {
                                    selectedAudioTab -= 1
                                }
                                UIImpactFeedbackGenerator(style: .light).impactOccurred()
                            }
                        }
                )

                // Page indicator dots
                HStack(spacing: 6) {
                    Spacer()
                    ForEach(0..<tabTitles.count, id: \.self) { idx in
                        Circle()
                            .fill(selectedAudioTab == idx ? Color.pink : Color.white.opacity(0.22))
                            .frame(width: 6, height: 6)
                    }
                    Spacer()
                }

                if !compact {
                    audioLoggingBar

                    Divider().overlay(HIGTheme.hairline)

                    HStack(spacing: 12) {
                        MetricCell(label: "AUDIO INPUT", value: audio.inputPortName)
                        MetricCell(label: "AUDIO OUTPUT", value: audio.outputPortName)
                        MetricCell(label: "VOL / RATE", value: "\(audio.outputVolumePct)% • \(audio.sampleRateHz / 1000)kHz")
                    }
                }
            }
        }
    }
    @ViewBuilder
    private func acousticFFTSection(compact: Bool) -> some View {
        HStack(alignment: .bottom, spacing: 2) {
            ForEach(0..<audio.spectrumBars.count, id: \.self) { idx in
                let barVal = CGFloat(audio.spectrumBars[idx])
                let holdVal = idx < audio.peakHoldBars.count ? CGFloat(audio.peakHoldBars[idx]) : barVal
                ZStack(alignment: .bottom) {
                    RoundedRectangle(cornerRadius: 1.5)
                        .fill(LinearGradient(colors: [.pink, .orange, .yellow], startPoint: .bottom, endPoint: .top))
                        .frame(height: Swift.max(3, barVal * 82))
                    Rectangle()
                        .fill(Color.white.opacity(0.9))
                        .frame(height: 2)
                        .offset(y: -Swift.max(3, holdVal * 82))
                }
            }
        }
        .frame(height: 88, alignment: .bottom)
        .frame(maxWidth: .infinity)
        .padding(8)
        .background(HIGTheme.wellSurface)
        .clipShape(RoundedRectangle(cornerRadius: 12))

        HStack(spacing: 12) {
            MetricCell(label: "RMS / SPL", value: String(format: "%.0f dB • %.0f SPL", audio.rmsDBFS, audio.estimatedSPL))
            MetricCell(label: "PEAK FREQ", value: String(format: "%.1f Hz", audio.dominantFrequencyHz))
            MetricCell(label: "CENTROID", value: String(format: "%.0f Hz", audio.spectralCentroidHz))
        }

        if !compact {
            if !audio.topPeaks.isEmpty {
                HStack(spacing: 8) {
                    ForEach(audio.topPeaks) { pk in
                        VStack(alignment: .leading, spacing: 2) {
                            Text("H\(pk.id + 1) PEAK")
                                .font(.system(size: 11, weight: .bold, design: .monospaced))
                                .foregroundStyle(.pink)
                            Text(String(format: "%.1f Hz", pk.frequencyHz))
                                .font(.system(size: 12, weight: .bold, design: .monospaced))
                                .foregroundStyle(HIGTheme.primaryText)
                            Text(String(format: "%.1f dB", pk.dbFS))
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundStyle(HIGTheme.secondaryText)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(8)
                        .background(HIGTheme.wellSurface)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                    }
                }
            }

            SparklineChartView(
                values: audio.splHistory,
                color: .pink,
                title: "SOUND PRESSURE HISTORY (dB SPL)",
                unit: "dB"
            )
        }
    }

    private var acousticLockInSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                Canvas { ctx, size in
                    let center = CGPoint(x: size.width / 2, y: size.height / 2)
                    let radius = Swift.min(size.width, size.height) / 2 - 6
                    ctx.stroke(Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)), with: .color(.white.opacity(0.22)), lineWidth: 1.5)
                    ctx.stroke(Path(ellipseIn: CGRect(x: center.x - radius * 0.5, y: center.y - radius * 0.5, width: radius, height: radius)), with: .color(.white.opacity(0.12)), lineWidth: 1)

                    var axes = Path()
                    axes.move(to: CGPoint(x: center.x - radius, y: center.y))
                    axes.addLine(to: CGPoint(x: center.x + radius, y: center.y))
                    axes.move(to: CGPoint(x: center.x, y: center.y - radius))
                    axes.addLine(to: CGPoint(x: center.x, y: center.y + radius))
                    ctx.stroke(axes, with: .color(.white.opacity(0.15)), lineWidth: 1)

                    let normMag = Swift.min(Swift.max((audio.lockInMagnitudeDB + 95.0) / 85.0, 0.05), 1.0)
                    let rad = audio.lockInPhaseDeg * Double.pi / 180.0
                    let tip = CGPoint(
                        x: center.x + CGFloat(Darwin.cos(rad) * normMag) * radius,
                        y: center.y - CGFloat(Darwin.sin(rad) * normMag) * radius
                    )
                    var vec = Path()
                    vec.move(to: center)
                    vec.addLine(to: tip)
                    ctx.stroke(vec, with: .color(.pink), lineWidth: 3)
                    ctx.fill(Path(ellipseIn: CGRect(x: tip.x - 4.5, y: tip.y - 4.5, width: 9, height: 9)), with: .color(.yellow))
                }
                .frame(width: 96, height: 96)
                .background(HIGTheme.wellSurface)
                .clipShape(RoundedRectangle(cornerRadius: 12))

                VStack(alignment: .leading, spacing: 8) {
                    MetricCell(label: "LOCK-IN MAG (R)", value: String(format: "%.1f dBFS", audio.lockInMagnitudeDB))
                    MetricCell(label: "PHASE (θ)", value: String(format: "%+.1f°", audio.lockInPhaseDeg))
                    MetricCell(label: "I / Q (X, Y)", value: String(format: "%.4f, %.4f", audio.lockInX, audio.lockInY))
                }
            }

            HStack(spacing: 8) {
                ForEach([60.0, 440.0, 1000.0], id: \.self) { freq in
                    Button {
                        audio.lockInRefFreqHz = freq
                    } label: {
                        Text("\(Int(freq))Hz")
                            .font(.system(size: 12, weight: .bold, design: .monospaced))
                            .frame(maxWidth: .infinity, minHeight: HIGTheme.minTap)
                            .background(abs(audio.lockInRefFreqHz - freq) < 1 ? Color.pink.opacity(0.32) : HIGTheme.wellSurface)
                            .foregroundStyle(HIGTheme.primaryText)
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                    }
                }
                Button {
                    audio.lockToCurrentPeak()
                } label: {
                    Text("Lock Peak")
                        .font(.system(size: 12, weight: .bold))
                        .frame(maxWidth: .infinity, minHeight: HIGTheme.minTap)
                        .background(Color.cyan.opacity(0.24))
                        .foregroundStyle(.cyan)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                }
            }

            VStack(spacing: 6) {
                HStack {
                    Text(String(format: "Ref Freq: %.1f Hz", audio.lockInRefFreqHz))
                        .font(.system(size: 12, weight: .semibold, design: .monospaced))
                        .foregroundStyle(HIGTheme.primaryText)
                    Spacer()
                    Text(String(format: "τ = %.2fs", audio.lockInTimeConstantSec))
                        .font(.system(size: 12, weight: .semibold, design: .monospaced))
                        .foregroundStyle(.pink)
                }
                Slider(value: $audio.lockInRefFreqHz, in: 40...4000)
                    .tint(.pink)
                Slider(value: $audio.lockInTimeConstantSec, in: 0.05...2.0)
                    .tint(.cyan)
            }

            SparklineChartView(
                values: audio.lockInHistory,
                color: .cyan,
                title: "DEMODULATED LOCK-IN AMPLITUDE (dBFS)",
                unit: "dB"
            )
        }
    }

    private var acousticTunerSection: some View {
        let inTune = audio.tunerHasSignal && abs(audio.tunerCents) <= 5.0
        let accentColor: Color = !audio.tunerHasSignal ? HIGTheme.secondaryText : (inTune ? .green : .orange)
        let noteDisplay = audio.tunerHasSignal ? "\(audio.tunerNoteName)\(audio.tunerOctave)" : "--"
        let centsDisplay = audio.tunerHasSignal ? String(format: "%+.1f ¢", audio.tunerCents) : "Play a note"

        return VStack(alignment: .leading, spacing: 12) {
            HStack {
                Picker("Instrument", selection: $audio.selectedInstrument) {
                    ForEach(TunerInstrument.allCases) { inst in
                        Text(inst.rawValue).tag(inst)
                    }
                }
                .pickerStyle(.menu)
                .tint(.pink)

                Spacer()

                Menu {
                    Button("A4 = 432 Hz") { audio.tunerA4Hz = 432.0 }
                    Button("A4 = 440 Hz (Std)") { audio.tunerA4Hz = 440.0 }
                    Button("A4 = 442 Hz") { audio.tunerA4Hz = 442.0 }
                } label: {
                    Text("A4 \(Int(audio.tunerA4Hz)) Hz")
                        .font(.system(size: 12, weight: .bold, design: .monospaced))
                        .padding(.horizontal, 12)
                        .frame(minHeight: HIGTheme.minTap)
                        .background(HIGTheme.wellSurface)
                        .foregroundStyle(HIGTheme.primaryText)
                        .clipShape(Capsule())
                }
            }

            VStack(spacing: 10) {
                HStack(alignment: .firstTextBaseline) {
                    Text(noteDisplay)
                        .font(.system(size: 46, weight: .heavy, design: .monospaced))
                        .foregroundStyle(accentColor)
                    Spacer()
                    VStack(alignment: .trailing, spacing: 3) {
                        Text(inTune ? "IN TUNE" : centsDisplay)
                            .font(.system(size: 16, weight: .bold, design: .monospaced))
                            .foregroundStyle(accentColor)
                        Text(audio.tunerHasSignal ? String(format: "%.2f Hz", audio.tunerLockedFreqHz) : "-- Hz")
                            .font(.system(size: 12, design: .monospaced))
                            .foregroundStyle(HIGTheme.secondaryText)
                    }
                }

                GeometryReader { geo in
                    let mid = geo.size.width / 2
                    let norm = CGFloat((audio.tunerCents + 50.0) / 100.0)
                    let posX = Swift.max(8, Swift.min(geo.size.width - 8, norm * geo.size.width))

                    ZStack(alignment: .leading) {
                        Capsule().fill(Color.white.opacity(0.12)).frame(height: 10)
                        RoundedRectangle(cornerRadius: 4)
                            .fill(Color.green.opacity(0.45))
                            .frame(width: geo.size.width * 0.10, height: 14)
                            .offset(x: mid - geo.size.width * 0.05)
                        Rectangle()
                            .fill(Color.white)
                            .frame(width: 2, height: 22)
                            .offset(x: mid - 1)
                        RoundedRectangle(cornerRadius: 3)
                            .fill(accentColor)
                            .frame(width: 6, height: 28)
                            .offset(x: posX - 3)
                    }
                }
                .frame(height: 30)

                HStack {
                    Text("-50¢ Flat").font(.system(size: 11, design: .monospaced)).foregroundStyle(HIGTheme.secondaryText)
                    Spacer()
                    Text("0¢").font(.system(size: 11, weight: .bold, design: .monospaced)).foregroundStyle(.green)
                    Spacer()
                    Text("+50¢ Sharp").font(.system(size: 11, design: .monospaced)).foregroundStyle(HIGTheme.secondaryText)
                }
            }
            .padding(12)
            .background(HIGTheme.wellSurface)
            .clipShape(RoundedRectangle(cornerRadius: 12))

            if !audio.selectedInstrument.targets.isEmpty {
                HStack(spacing: 6) {
                    ForEach(audio.selectedInstrument.targets, id: \.name) { target in
                        let isNear = audio.tunerHasSignal && abs(12.0 * Darwin.log2(audio.tunerLockedFreqHz / target.hz)) < 0.7
                        VStack(spacing: 2) {
                            Text(target.name)
                                .font(.system(size: 12, weight: .bold, design: .monospaced))
                                .foregroundStyle(isNear ? .black : HIGTheme.primaryText)
                            Text("\(Int(target.hz))Hz")
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundStyle(isNear ? .black.opacity(0.8) : HIGTheme.secondaryText)
                        }
                        .frame(maxWidth: .infinity, minHeight: HIGTheme.minTap)
                        .background(isNear ? Color.green : HIGTheme.wellSurface)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                    }
                }
            }
        }
    }

    private var audioLoggingBar: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 10) {
                Button {
                    audio.toggleAudioLogging {
                        logLibrary.refreshFiles()
                    }
                } label: {
                    Label(
                        audio.isLoggingAudio ? "Stop Audio Log (\(audio.audioLogCount))" : "Record Audio (10 Hz)",
                        systemImage: audio.isLoggingAudio ? "stop.circle.fill" : "record.circle"
                    )
                    .font(.system(size: 13, weight: .bold))
                    .frame(maxWidth: .infinity, minHeight: HIGTheme.minTap)
                    .background(audio.isLoggingAudio ? Color.red.opacity(0.25) : Color.pink.opacity(0.22))
                    .foregroundStyle(audio.isLoggingAudio ? .red : .pink)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                }

                Button {
                    logLibrary.refreshFiles()
                    showDataViewerSheet = true
                } label: {
                    Label("Viewer", systemImage: "chart.xyaxis.line")
                        .font(.system(size: 13, weight: .bold))
                        .padding(.horizontal, 14)
                        .frame(minWidth: HIGTheme.minTap, minHeight: HIGTheme.minTap)
                        .background(Color.white.opacity(0.10))
                        .foregroundStyle(HIGTheme.primaryText)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                }
            }

            if let msg = audio.lastAudioLogMessage {
                Text(msg)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(HIGTheme.secondaryText)
            }
        }
    }

    // MARK: Card 8 — Beefed-Up Taptic Engine Resonance Lab

    private func tapticResonanceCard(compact: Bool) -> some View {
        WidgetCard(id: .tapticLab, layout: layout) {
            VStack(alignment: .leading, spacing: 12) {
                Text(taptic.statusText)
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundStyle(HIGTheme.secondaryText)

                HStack(spacing: 8) {
                    Button {
                        taptic.fireTransientPulse()
                    } label: {
                        Label("Pulse", systemImage: "bolt.horizontal.fill")
                            .font(.system(size: 13, weight: .bold))
                            .frame(maxWidth: .infinity, minHeight: HIGTheme.minTap)
                            .background(Color.yellow.opacity(0.22))
                            .foregroundStyle(.yellow)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                    }

                    Button {
                        taptic.toggleContinuousDrive()
                    } label: {
                        Label(taptic.isContinuousActive ? "Stop" : "Drive", systemImage: taptic.isContinuousActive ? "stop.fill" : "infinity")
                            .font(.system(size: 13, weight: .bold))
                            .frame(maxWidth: .infinity, minHeight: HIGTheme.minTap)
                            .background(taptic.isContinuousActive ? Color.red.opacity(0.26) : Color.green.opacity(0.22))
                            .foregroundStyle(taptic.isContinuousActive ? .red : .green)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                    }

                    Button {
                        taptic.fireResonanceSweep()
                    } label: {
                        Label(taptic.isSweeping ? "\(taptic.currentSweepSharpnessPct)%" : "Sweep", systemImage: "waveform")
                            .font(.system(size: 13, weight: .bold))
                            .frame(maxWidth: .infinity, minHeight: HIGTheme.minTap)
                            .background(Color.orange.opacity(0.24))
                            .foregroundStyle(.orange)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                    }
                }

                if !compact {
                    tapticSlidersSection
                    tapticPatternAndMetronomeSection

                    HStack(spacing: 12) {
                        MetricCell(label: "PEAK CHASSIS G", value: String(format: "%.3f g", taptic.peakMeasuredG))
                        MetricCell(label: "RESONANCE PEAK", value: taptic.peakMeasuredG > 0 ? "\(taptic.peakResonanceSharpnessPct)% Sharp" : "--")
                        MetricCell(label: "LIVE VIBRATION", value: String(format: "%.3f g", motion.userVibrationG))
                    }

                    SparklineChartView(
                        values: motion.seismographHistory,
                        color: .yellow,
                        title: "CLOSED-LOOP ACCELEROMETER RESPONSE (g)",
                        unit: "g"
                    )
                }
            }
        }
    }

    private var tapticSlidersSection: some View {
        VStack(spacing: 8) {
            HStack {
                Text(String(format: "Intensity: %.0f%%", taptic.intensity * 100))
                    .font(.system(size: 12, weight: .semibold, design: .monospaced))
                    .foregroundStyle(HIGTheme.primaryText)
                Spacer()
                Text(String(format: "Sweep: %.1fs", taptic.sweepDurationSec))
                    .font(.system(size: 12, weight: .semibold, design: .monospaced))
                    .foregroundStyle(.orange)
            }
            Slider(value: $taptic.intensity, in: 0.1...1.0).tint(.yellow)

            HStack {
                Text(String(format: "Sharpness: %.0f%%", taptic.sharpness * 100))
                    .font(.system(size: 12, weight: .semibold, design: .monospaced))
                    .foregroundStyle(HIGTheme.primaryText)
                Spacer()
            }
            Slider(value: $taptic.sharpness, in: 0.0...1.0).tint(.orange)

            Slider(value: $taptic.sweepDurationSec, in: 0.5...5.0, step: 0.5).tint(.cyan)
        }
    }

    private var tapticPatternAndMetronomeSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text("CALIBRATED PATTERN BANK")
                .font(.system(size: 11, weight: .bold, design: .monospaced))
                .foregroundStyle(HIGTheme.secondaryText)

            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                ForEach(TapticPatternPreset.allCases) { preset in
                    Button {
                        taptic.firePattern(preset)
                    } label: {
                        Text(preset.rawValue)
                            .font(.system(size: 11, weight: .bold))
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                            .frame(maxWidth: .infinity, minHeight: HIGTheme.minTap)
                            .background(HIGTheme.wellSurface)
                            .foregroundStyle(HIGTheme.primaryText)
                            .clipShape(RoundedRectangle(cornerRadius: 10))
                    }
                }
            }

            HStack(spacing: 10) {
                Button {
                    taptic.toggleMetronome()
                } label: {
                    Label(
                        taptic.isMetronomeActive ? "Stop BPM" : "Metronome",
                        systemImage: taptic.isMetronomeActive ? "metronome.fill" : "metronome"
                    )
                    .font(.system(size: 12, weight: .bold))
                    .padding(.horizontal, 12)
                    .frame(minHeight: HIGTheme.minTap)
                    .background(taptic.isMetronomeActive ? Color.yellow.opacity(0.28) : HIGTheme.wellSurface)
                    .foregroundStyle(taptic.isMetronomeActive ? .yellow : HIGTheme.primaryText)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text("\(Int(taptic.metronomeBPM)) BPM")
                        .font(.system(size: 12, weight: .bold, design: .monospaced))
                        .foregroundStyle(HIGTheme.primaryText)
                    Slider(value: $taptic.metronomeBPM, in: 40...200, step: 2).tint(.yellow)
                }
            }
        }
    }

    // MARK: Card 9 — Per-Core CPU, Live Network Speedometer & ProMotion Hz

    private func computeAndNetworkCard(compact: Bool) -> some View {
        WidgetCard(id: .computeNet, layout: layout) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 12) {
                    MetricCell(label: "TOTAL CPU", value: String(format: "%.0f%%", sysRadio.totalCPUPct))
                    MetricCell(label: "NET DOWN / UP", value: "\(formatThroughput(sysRadio.netDownKBps)) / \(formatThroughput(sysRadio.netUpKBps))")
                    MetricCell(label: "PROMOTION", value: "\(sysRadio.liveRefreshHz) / \(sysRadio.maxRefreshHz) Hz")
                }

                if !compact {
                    perCoreCPUBars

                    SparklineChartView(
                        values: sysRadio.netDownHistory,
                        color: .mint,
                        title: "LIVE NETWORK DOWNLOAD (KB/s)",
                        unit: "KB/s"
                    )

                    HStack(spacing: 12) {
                        MetricCell(label: "RAM USED", value: String(format: "%.1f / %.1f GB", sysRadio.ramUsedGB, sysRadio.ramTotalGB))
                        MetricCell(label: "FREE STORAGE", value: String(format: "%.1f GB", sysRadio.freeStorageGB))
                        MetricCell(label: "UPTIME / BRI", value: "\(sysRadio.systemUptimeText) • \(sysRadio.brightnessPct)%")
                    }
                }
            }
        }
    }

    private var perCoreCPUBars: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("PER-CORE CPU UTILIZATION (\(sysRadio.perCoreCPU.count) CORES)")
                .font(.system(size: 11, weight: .bold, design: .monospaced))
                .foregroundStyle(HIGTheme.secondaryText)

            HStack(spacing: 6) {
                ForEach(0..<sysRadio.perCoreCPU.count, id: \.self) { idx in
                    let pct = sysRadio.perCoreCPU[idx]
                    VStack(spacing: 4) {
                        ZStack(alignment: .bottom) {
                            RoundedRectangle(cornerRadius: 4)
                                .fill(Color.white.opacity(0.08))
                                .frame(height: 44)
                            RoundedRectangle(cornerRadius: 4)
                                .fill(pct > 75 ? Color.orange : Color.mint)
                                .frame(height: Swift.max(4, CGFloat(pct / 100.0) * 44))
                        }
                        Text("C\(idx)")
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(HIGTheme.secondaryText)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .padding(10)
            .background(HIGTheme.wellSurface)
            .clipShape(RoundedRectangle(cornerRadius: 12))
        }
    }

    // MARK: Card 10 — Radios, Local Station Scanner, BLE 5.3, Bonjour Radar & Proximity

    private func radiosAndSystemCard(compact: Bool) -> some View {
        WidgetCard(id: .radiosBLE, layout: layout) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 12) {
                    MetricCell(label: "NETWORK", value: sysRadio.activeInterface)
                    MetricCell(label: "LOCAL IP", value: sysRadio.localIPv4)
                    MetricCell(label: "CELLULAR", value: sysRadio.cellularRadio)
                }

                if !compact {
                    Divider().overlay(HIGTheme.hairline)
                    radioStationScanSection
                    Divider().overlay(HIGTheme.hairline)
                    bleScannerSection
                    Divider().overlay(HIGTheme.hairline)
                    bonjourRadarSection
                    Divider().overlay(HIGTheme.hairline)
                    proximityToggleSection
                }
            }
        }
    }

    private var radioStationScanSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("LOCAL RADIO STATION SCANNER")
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .foregroundStyle(.orange)
                    Text(radioScanner.statusText)
                        .font(.system(size: 12))
                        .foregroundStyle(HIGTheme.secondaryText)
                }
                Spacer()
                Button {
                    radioScanner.scanNearbyStations(
                        lat: location.latitude,
                        lon: location.longitude,
                        countryCode: location.resolvedCountryCode,
                        state: location.resolvedState
                    )
                } label: {
                    Text(radioScanner.isScanning ? "..." : "Scan FM")
                        .font(.system(size: 13, weight: .bold))
                        .padding(.horizontal, 14)
                        .frame(minWidth: HIGTheme.minTap, minHeight: HIGTheme.minTap)
                        .background(Color.orange.opacity(0.24))
                        .foregroundStyle(.orange)
                        .clipShape(Capsule())
                }
                .disabled(radioScanner.isScanning)
            }

            Text("GPS-Matched Broadcast Stream Discovery (iPhone has no physical FM RF chip)")
                .font(.system(size: 11))
                .foregroundStyle(HIGTheme.secondaryText.opacity(0.85))

            if !radioScanner.stations.isEmpty {
                VStack(spacing: 6) {
                    ForEach(radioScanner.stations.prefix(6)) { st in
                        let isPlaying = radioScanner.playingStationID == st.id
                        Button {
                            radioScanner.togglePlay(st)
                        } label: {
                            HStack(spacing: 10) {
                                Image(systemName: isPlaying ? "stop.circle.fill" : "play.circle.fill")
                                    .font(.system(size: 20))
                                    .foregroundStyle(isPlaying ? .green : .orange)
                                VStack(alignment: .leading, spacing: 2) {
                                    Text(st.name)
                                        .font(.system(size: 12, weight: .semibold))
                                        .foregroundStyle(HIGTheme.primaryText)
                                        .lineLimit(1)
                                    let distStr = st.distanceKm.map { String(format: "%.0f km • ", $0) } ?? ""
                                    Text("\(distStr)\(st.codec) \(st.bitrate > 0 ? "\(st.bitrate)k" : "") • \(st.state)")
                                        .font(.system(size: 11, design: .monospaced))
                                        .foregroundStyle(HIGTheme.secondaryText)
                                        .lineLimit(1)
                                }
                                Spacer()
                            }
                            .frame(minHeight: HIGTheme.minTap)
                            .padding(.horizontal, 8)
                            .background(isPlaying ? Color.green.opacity(0.14) : Color.clear)
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                        }
                    }
                }
                .padding(8)
                .background(HIGTheme.wellSurface)
                .clipShape(RoundedRectangle(cornerRadius: 10))
            }
        }
    }

    private var bleScannerSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("BLUETOOTH 5.3 SCANNER")
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .foregroundStyle(.teal)
                    Text("\(sysRadio.bleStatusText) • \(sysRadio.bleDevices.count) nearby")
                        .font(.system(size: 12))
                        .foregroundStyle(HIGTheme.secondaryText)
                }
                Spacer()
                Button {
                    sysRadio.toggleBLEScan()
                } label: {
                    Text(sysRadio.isScanningBLE ? "Stop" : "Scan BLE")
                        .font(.system(size: 13, weight: .bold))
                        .padding(.horizontal, 14)
                        .frame(minWidth: HIGTheme.minTap, minHeight: HIGTheme.minTap)
                        .background(Color.teal.opacity(0.24))
                        .foregroundStyle(.teal)
                        .clipShape(Capsule())
                }
            }

            if !sysRadio.bleDevices.isEmpty {
                VStack(spacing: 6) {
                    ForEach(sysRadio.bleDevices.prefix(5)) { dev in
                        HStack {
                            Text(dev.name)
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(HIGTheme.primaryText)
                                .lineLimit(1)
                            Spacer()
                            Text("\(dev.rssi) dBm")
                                .font(.system(size: 12, weight: .bold, design: .monospaced))
                                .foregroundStyle(dev.rssi > -65 ? .green : .teal)
                        }
                    }
                }
                .padding(10)
                .background(HIGTheme.wellSurface)
                .clipShape(RoundedRectangle(cornerRadius: 10))
            }
        }
    }

    private var bonjourRadarSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("LOCAL BONJOUR / MATTER / THREAD RADAR")
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .foregroundStyle(.cyan)
                    Text(sysRadio.isBrowsingLAN ? "Scanning mDNS (\(sysRadio.lanServices.count) found)" : "Tap Scan to discover LAN devices")
                        .font(.system(size: 12))
                        .foregroundStyle(HIGTheme.secondaryText)
                }
                Spacer()
                Button {
                    sysRadio.toggleLANRadar()
                } label: {
                    Text(sysRadio.isBrowsingLAN ? "Stop" : "Scan LAN")
                        .font(.system(size: 13, weight: .bold))
                        .padding(.horizontal, 14)
                        .frame(minWidth: HIGTheme.minTap, minHeight: HIGTheme.minTap)
                        .background(Color.cyan.opacity(0.22))
                        .foregroundStyle(.cyan)
                        .clipShape(Capsule())
                }
            }

            if !sysRadio.lanServices.isEmpty {
                VStack(spacing: 6) {
                    ForEach(sysRadio.lanServices.prefix(5)) { svc in
                        HStack {
                            Text(svc.name)
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(HIGTheme.primaryText)
                                .lineLimit(1)
                            Spacer()
                            Text(svc.serviceType)
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundStyle(.cyan)
                        }
                    }
                }
                .padding(10)
                .background(HIGTheme.wellSurface)
                .clipShape(RoundedRectangle(cornerRadius: 10))
            }
        }
    }

    private var proximityToggleSection: some View {
        Toggle(isOn: $sysRadio.proximityMonitoringEnabled) {
            VStack(alignment: .leading, spacing: 2) {
                Text("Test Infrared Proximity (Dims Screen)")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(HIGTheme.primaryText)
                Text(sysRadio.proximityMonitoringEnabled ? (sysRadio.proximityNear ? "Object Detected Near Earpiece" : "Clear") : "Off by default to prevent accidental screen dimming")
                    .font(.system(size: 11))
                    .foregroundStyle(HIGTheme.secondaryText)
            }
        }
        .tint(.teal)
    }

    // MARK: Actions & Formatters

    private func toggleMasterPause() {
        isAllPaused.toggle()
        if isAllPaused {
            atomicTime.stop()
            power.stop()
            location.stop()
            optical.setMode(.off)
            motion.stop()
            headphone.stop()
            audio.stop()
            taptic.stopContinuousDrive()
            taptic.stopMetronome()
            radioScanner.stopPlayback()
            sysRadio.stop()
        } else {
            atomicTime.start()
            power.start()
            location.start()
            motion.start()
            sysRadio.start()
        }
    }

    private func toggleRecording() {
        if recorder.isRecording {
            recorder.stopRecording()
            logLibrary.refreshFiles()
        } else {
            recorder.startRecording {
                TelemetrySample(
                    timestampISO: recorder.isoTimestamp(for: atomicTime.atomicDate),
                    offsetMs: atomicTime.offsetMs,
                    batteryPct: power.batteryPercent,
                    netWatts: power.netWatts,
                    lat: location.latitude,
                    lon: location.longitude,
                    altM: location.altitudeMeters,
                    speedMps: location.speedMps,
                    headingDeg: location.trueHeadingDeg,
                    totalG: motion.totalG,
                    vibG: motion.userVibrationG,
                    magUT: motion.magMagnitudeUT,
                    pressureHPa: motion.pressureKPa.map { $0 * 10.0 },
                    lidarCenterM: optical.centerDistanceM,
                    mainLux: optical.lensReadings["back-wide"]?.lux,
                    estSPL: audio.estimatedSPL,
                    cpuPct: sysRadio.totalCPUPct,
                    netDownKBps: sysRadio.netDownKBps,
                    liveHz: sysRadio.liveRefreshHz
                )
            }
        }
    }

    private func formatAtomicLocal(_ date: Date) -> String {
        let f = DateFormatter()
        f.dateFormat = "HH:mm:ss.SS"
        return f.string(from: date)
    }

    private func formatAtomicUTC(_ date: Date) -> String {
        let f = DateFormatter()
        f.timeZone = TimeZone(secondsFromGMT: 0)
        f.dateFormat = "yyyy-MM-dd HH:mm:ss.S 'Z'"
        return f.string(from: date)
    }

    private func formatLux(_ lux: Double) -> String {
        if lux >= 10000 { return String(format: "%.1fk lx", lux / 1000.0) }
        if lux >= 100 { return String(format: "%.0f lx", lux) }
        return String(format: "%.1f lx", lux)
    }

    private func formatThroughput(_ kbps: Double) -> String {
        if kbps >= 1024.0 { return String(format: "%.1f MB/s", kbps / 1024.0) }
        return String(format: "%.0f KB/s", kbps)
    }
}

// MARK: - 12. Custom Widget Arrangement & Visibility Sheet

struct CustomizeWidgetsSheet: View {
    @ObservedObject var layout: DashboardLayoutStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section("Quick Presets") {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 10) {
                            ForEach(DashboardPreset.allCases) { preset in
                                Button {
                                    layout.applyPreset(preset)
                                } label: {
                                    Text(preset.rawValue)
                                        .font(.system(size: 13, weight: .bold))
                                        .padding(.horizontal, 14)
                                        .frame(minHeight: HIGTheme.minTap)
                                        .background(Color.cyan.opacity(0.20))
                                        .foregroundStyle(.cyan)
                                        .clipShape(Capsule())
                                }
                                .buttonStyle(.plain)
                            }
                        }
                        .padding(.vertical, 4)
                    }
                }

                Section("Drag Handles to Reorder • Toggle Visibility & Size") {
                    ForEach($layout.widgets) { $item in
                        HStack(spacing: 12) {
                            Image(systemName: item.id.icon)
                                .font(.system(size: 18, weight: .bold))
                                .foregroundStyle(item.id.accent)
                                .frame(width: 28)

                            VStack(alignment: .leading, spacing: 3) {
                                Text(item.id.title)
                                    .font(.system(size: 14, weight: .bold))
                                    .foregroundStyle(HIGTheme.primaryText)
                                Text(item.id.subtitle)
                                    .font(.system(size: 11))
                                    .foregroundStyle(HIGTheme.secondaryText)
                                    .lineLimit(1)
                            }

                            Spacer(minLength: 4)

                            Button {
                                item.isCompact.toggle()
                            } label: {
                                Text(item.isCompact ? "Mini" : "Full")
                                    .font(.system(size: 12, weight: .bold, design: .monospaced))
                                    .padding(.horizontal, 10)
                                    .frame(minWidth: HIGTheme.minTap, minHeight: 34)
                                    .background(item.isCompact ? Color.orange.opacity(0.25) : Color.white.opacity(0.10))
                                    .foregroundStyle(item.isCompact ? .orange : HIGTheme.primaryText)
                                    .clipShape(Capsule())
                            }
                            .buttonStyle(.plain)

                            Toggle("", isOn: $item.isEnabled)
                                .labelsHidden()
                                .tint(item.id.accent)
                        }
                        .padding(.vertical, 4)
                    }
                    .onMove { source, dest in
                        layout.moveWidgets(fromOffsets: source, toOffset: dest)
                    }
                }
            }
            .environment(\.editMode, .constant(.active))
            .navigationTitle("Customize Widgets")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Reset") {
                        layout.resetToDefault()
                    }
                    .frame(minWidth: HIGTheme.minTap, minHeight: HIGTheme.minTap)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                        .fontWeight(.bold)
                        .frame(minWidth: HIGTheme.minTap, minHeight: HIGTheme.minTap)
                }
            }
        }
    }
}

// MARK: - 13. Black-Box Telemetry Recorder Sheet

struct TelemetryRecorderSheet: View {
    @ObservedObject var recorder: TelemetryRecorderManager
    let onToggleRecord: () -> Void
    let onOpenViewer: () -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                VStack(spacing: 8) {
                    Image(systemName: recorder.isRecording ? "record.circle.fill" : "waveform.and.magnifyingglass")
                        .font(.system(size: 46))
                        .foregroundStyle(recorder.isRecording ? .red : .cyan)
                    Text(recorder.isRecording ? "Recording All Active Sensors (2 Hz)" : "Black-Box Telemetry Logger")
                        .font(.title3.bold())
                        .foregroundStyle(HIGTheme.primaryText)
                    Text("\(recorder.samples.count) synchronized multi-sensor snapshots captured")
                        .font(.subheadline)
                        .foregroundStyle(HIGTheme.secondaryText)
                }
                .padding(.top, 16)

                Button {
                    onToggleRecord()
                } label: {
                    Label(
                        recorder.isRecording ? "Stop Recording & Save" : "Start Recording Session",
                        systemImage: recorder.isRecording ? "stop.fill" : "record.circle"
                    )
                    .font(.system(size: 16, weight: .bold))
                    .frame(maxWidth: .infinity, minHeight: 52)
                    .background(recorder.isRecording ? Color.red : Color.cyan)
                    .foregroundStyle(recorder.isRecording ? .white : .black)
                    .clipShape(RoundedRectangle(cornerRadius: 14))
                }

                if let csvURL = recorder.csvFileURL, let jsonURL = recorder.jsonFileURL, !recorder.isRecording {
                    VStack(spacing: 12) {
                        Button {
                            onOpenViewer()
                        } label: {
                            Label("Open in Interactive Data Viewer", systemImage: "chart.xyaxis.line")
                                .font(.system(size: 15, weight: .bold))
                                .frame(maxWidth: .infinity, minHeight: 48)
                                .background(Color.cyan.opacity(0.24))
                                .foregroundStyle(.cyan)
                                .clipShape(RoundedRectangle(cornerRadius: 12))
                        }

                        ShareLink(item: csvURL) {
                            Label("Export CSV Spreadsheet", systemImage: "tablecells")
                                .font(.system(size: 15, weight: .semibold))
                                .frame(maxWidth: .infinity, minHeight: 48)
                                .background(Color.green.opacity(0.22))
                                .foregroundStyle(.green)
                                .clipShape(RoundedRectangle(cornerRadius: 12))
                        }

                        ShareLink(item: jsonURL) {
                            Label("Export JSON Dataset", systemImage: "curlybraces")
                                .font(.system(size: 15, weight: .semibold))
                                .frame(maxWidth: .infinity, minHeight: 48)
                                .background(Color.orange.opacity(0.22))
                                .foregroundStyle(.orange)
                                .clipShape(RoundedRectangle(cornerRadius: 12))
                        }
                    }
                }

                Spacer()
            }
            .padding(20)
            .background(HIGTheme.canvas.ignoresSafeArea())
            .navigationTitle("Telemetry Recorder")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                        .frame(minWidth: HIGTheme.minTap, minHeight: HIGTheme.minTap)
                }
            }
        }
    }
}

// MARK: - 14. Reusable HIG-Compliant UI Components

struct WidgetCard<Content: View>: View {
    let id: SensorWidgetID
    @ObservedObject var layout: DashboardLayoutStore
    @ViewBuilder let content: Content
    @State private var showInfoSheet: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: id.icon)
                    .font(.system(size: 15, weight: .bold))
                    .foregroundStyle(id.accent)
                Text(id.title.uppercased())
                    .font(.system(size: 12, weight: .bold, design: .monospaced))
                    .foregroundStyle(HIGTheme.primaryText)
                    .lineLimit(1)
                Spacer()
                Menu {
                    Button {
                        showInfoSheet = true
                    } label: {
                        Label("About This Sensor", systemImage: "info.circle")
                    }

                    Divider()

                    Button {
                        layout.toggleCompact(id)
                    } label: {
                        Label(
                            layout.isCompact(id) ? "Expand Widget" : "Compact Widget",
                            systemImage: layout.isCompact(id) ? "arrow.up.left.and.arrow.down.right" : "arrow.down.right.and.arrow.up.left"
                        )
                    }

                    Button {
                        layout.moveWidget(id, direction: -1)
                    } label: {
                        Label("Move Up", systemImage: "arrow.up")
                    }

                    Button {
                        layout.moveWidget(id, direction: 1)
                    } label: {
                        Label("Move Down", systemImage: "arrow.down")
                    }

                    Divider()

                    Button(role: .destructive) {
                        layout.toggleEnabled(id)
                    } label: {
                        Label("Hide Widget", systemImage: "eye.slash")
                    }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 16, weight: .bold))
                        .foregroundStyle(HIGTheme.secondaryText)
                        .frame(width: HIGTheme.minTap, height: HIGTheme.minTap)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("\(id.title) Options")
            }

            content
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 14)
        .background(HIGTheme.cardSurface)
        .overlay(
            RoundedRectangle(cornerRadius: 18)
                .strokeBorder(id.accent.opacity(0.28), lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 18))
        .sheet(isPresented: $showInfoSheet) {
            WidgetInfoSheet(widgetID: id)
        }
    }
}

struct MetricCell: View {
    let label: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label)
                .font(.system(size: 11, weight: .bold, design: .monospaced))
                .foregroundStyle(HIGTheme.secondaryText)
                .lineLimit(1)
            Text(value)
                .font(.system(size: 14, weight: .bold, design: .monospaced))
                .monospacedDigit()
                .foregroundStyle(HIGTheme.primaryText)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct SparklineChartView: View {
    let values: [Double]
    let color: Color
    let title: String
    let unit: String

    var body: some View {
        let minVal = values.min() ?? 0
        let maxVal = values.max() ?? 1
        let latest = values.last ?? 0

        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(title)
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .foregroundStyle(HIGTheme.secondaryText)
                Spacer()
                Text(String(format: "%.2f %@", latest, unit))
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .foregroundStyle(color)
            }

            Canvas { ctx, size in
                guard values.count >= 2 else { return }
                let span = Swift.max(maxVal - minVal, 1e-4)
                let stepX = size.width / CGFloat(values.count - 1)
                var line = Path()
                var fill = Path()

                for (i, v) in values.enumerated() {
                    let x = CGFloat(i) * stepX
                    let normY = (v - minVal) / span
                    let y = size.height - 6 - CGFloat(normY) * (size.height - 12)
                    if i == 0 {
                        line.move(to: CGPoint(x: x, y: y))
                        fill.move(to: CGPoint(x: x, y: size.height))
                        fill.addLine(to: CGPoint(x: x, y: y))
                    } else {
                        line.addLine(to: CGPoint(x: x, y: y))
                        fill.addLine(to: CGPoint(x: x, y: y))
                    }
                }
                fill.addLine(to: CGPoint(x: size.width, y: size.height))
                fill.closeSubpath()

                ctx.fill(
                    fill,
                    with: .linearGradient(
                        Gradient(colors: [color.opacity(0.28), color.opacity(0.02)]),
                        startPoint: .zero,
                        endPoint: CGPoint(x: 0, y: size.height)
                    )
                )
                ctx.stroke(line, with: .color(color), lineWidth: 2)
            }
            .frame(height: 58)
            .background(HIGTheme.wellSurface)
            .clipShape(RoundedRectangle(cornerRadius: 10))
        }
    }
}

struct StatusPill: View {
    let icon: String
    let text: String
    let color: Color

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: icon)
                .font(.system(size: 11, weight: .bold))
                .foregroundStyle(color)
            Text(text)
                .font(.system(size: 11, weight: .bold, design: .monospaced))
                .monospacedDigit()
                .foregroundStyle(HIGTheme.primaryText)
        }
        .padding(.horizontal, 10)
        .padding(.vertical, 6)
        .background(HIGTheme.cardSurface)
        .overlay(Capsule().strokeBorder(color.opacity(0.35), lineWidth: 1))
        .clipShape(Capsule())
    }
}

// MARK: - 15. Sensor Info & All Features Guide Sheets

struct WidgetInfoSheet: View {
    let widgetID: SensorWidgetID
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    HStack(spacing: 12) {
                        Image(systemName: widgetID.icon)
                            .font(.system(size: 26, weight: .bold))
                            .foregroundStyle(widgetID.accent)
                            .frame(width: 52, height: 52)
                            .background(widgetID.accent.opacity(0.18))
                            .clipShape(RoundedRectangle(cornerRadius: 14))
                        VStack(alignment: .leading, spacing: 3) {
                            Text(widgetID.title)
                                .font(.system(size: 18, weight: .bold))
                                .foregroundStyle(HIGTheme.primaryText)
                            Text(widgetID.subtitle)
                                .font(.system(size: 12))
                                .foregroundStyle(HIGTheme.secondaryText)
                        }
                    }

                    infoSection(title: "WHAT IT MEASURES", text: widgetID.infoOverview)
                    infoSection(title: "HARDWARE & FRAMEWORKS", text: widgetID.hardwareSource)
                    infoSection(title: "CALIBRATION & PRO TIPS", text: widgetID.usageTips)
                }
                .padding(18)
            }
            .background(HIGTheme.canvas.ignoresSafeArea())
            .navigationTitle("Sensor Details")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                        .frame(minWidth: HIGTheme.minTap, minHeight: HIGTheme.minTap)
                }
            }
        }
    }

    private func infoSection(title: String, text: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title)
                .font(.system(size: 11, weight: .bold, design: .monospaced))
                .foregroundStyle(widgetID.accent)
            Text(text)
                .font(.system(size: 14))
                .foregroundStyle(HIGTheme.primaryText)
                .lineSpacing(3)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(HIGTheme.cardSurface)
        .clipShape(RoundedRectangle(cornerRadius: 14))
    }
}

struct AllSensorsGuideSheet: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List(SensorWidgetID.allCases) { item in
                VStack(alignment: .leading, spacing: 6) {
                    Label(item.title, systemImage: item.icon)
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(item.accent)
                    Text(item.infoOverview)
                        .font(.system(size: 13))
                        .foregroundStyle(HIGTheme.primaryText)
                    Text(item.hardwareSource)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(HIGTheme.secondaryText)
                }
                .padding(.vertical, 6)
            }
            .navigationTitle("All Sensor Features")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                        .frame(minWidth: HIGTheme.minTap, minHeight: HIGTheme.minTap)
                }
            }
        }
    }
}

// MARK: - 16. Interactive Local CSV / JSON Data Viewer (Finger-Scrubbing Graph)

struct LocalDataViewerSheet: View {
    @ObservedObject var library: LocalLogLibraryManager
    @Environment(\.dismiss) private var dismiss

    @State private var activeDataset: ParsedDataset? = nil
    @State private var selectedColumn: String = ""
    @State private var scrubIndex: Int? = nil
    @State private var showFileImporter: Bool = false
    @State private var statusMessage: String? = nil

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    if let ds = activeDataset {
                        datasetChartCard(ds)
                    } else {
                        VStack(alignment: .leading, spacing: 6) {
                            Text(statusMessage ?? "Select a saved recording below or import any CSV/JSON file from Files.")
                                .font(.system(size: 13))
                                .foregroundStyle(HIGTheme.secondaryText)
                        }
                        .padding(14)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .background(HIGTheme.cardSurface)
                        .clipShape(RoundedRectangle(cornerRadius: 14))
                    }

                    savedLogsSection
                }
                .padding(16)
            }
            .background(HIGTheme.canvas.ignoresSafeArea())
            .navigationTitle("Local Data Viewer")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { dismiss() }
                        .frame(minWidth: HIGTheme.minTap, minHeight: HIGTheme.minTap)
                }
            }
            .fileImporter(
                isPresented: $showFileImporter,
                allowedContentTypes: [.commaSeparatedText, .json, .plainText]
            ) { result in
                if case .success(let url) = result {
                    if let imported = library.importExternalFile(from: url) {
                        loadDataset(from: imported.url)
                    } else {
                        loadDataset(from: url)
                    }
                }
            }
            .onAppear {
                library.refreshFiles()
                if activeDataset == nil, let first = library.files.first {
                    loadDataset(from: first.url)
                }
            }
        }
    }

    @ViewBuilder
    private func datasetChartCard(_ ds: ParsedDataset) -> some View {
        let values = ds.columnValues[selectedColumn] ?? []
        let minV = values.min() ?? 0
        let maxV = values.max() ?? 1
        let meanV = values.isEmpty ? 0 : values.reduce(0, +) / Double(values.count)
        let activeIdx = Swift.min(Swift.max(0, scrubIndex ?? (ds.rowCount - 1)), Swift.max(0, ds.rowCount - 1))

        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(ds.fileName)
                        .font(.system(size: 14, weight: .bold, design: .monospaced))
                        .foregroundStyle(HIGTheme.primaryText)
                        .lineLimit(1)
                    Text("\(ds.rowCount) rows • Drag across chart to inspect exact timestamp & value")
                        .font(.system(size: 11))
                        .foregroundStyle(.cyan)
                }
                Spacer()
                ShareLink(item: ds.fileURL) {
                    Image(systemName: "square.and.arrow.up")
                        .font(.system(size: 16, weight: .semibold))
                        .foregroundStyle(.cyan)
                        .frame(width: HIGTheme.minTap, height: HIGTheme.minTap)
                }
            }

            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(ds.numericColumns, id: \.self) { col in
                        Button(col) {
                            selectedColumn = col
                        }
                        .font(.system(size: 12, weight: .semibold, design: .monospaced))
                        .padding(.horizontal, 12)
                        .frame(minHeight: HIGTheme.minTap)
                        .background(selectedColumn == col ? Color.cyan.opacity(0.28) : HIGTheme.wellSurface)
                        .foregroundStyle(selectedColumn == col ? .cyan : HIGTheme.primaryText)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                    }
                }
            }

            GeometryReader { geo in
                Canvas { ctx, size in
                    guard values.count >= 2 else { return }
                    let span = Swift.max(maxV - minV, 1e-6)
                    let padTop: CGFloat = 14
                    let padBot: CGFloat = 14
                    let plotH = size.height - padTop - padBot

                    for step in 0...2 {
                        let y = padTop + plotH * CGFloat(step) / 2.0
                        var grid = Path()
                        grid.move(to: CGPoint(x: 0, y: y))
                        grid.addLine(to: CGPoint(x: size.width, y: y))
                        ctx.stroke(grid, with: .color(.white.opacity(0.10)), lineWidth: 1)
                    }

                    var line = Path()
                    for (i, v) in values.enumerated() {
                        let x = size.width * CGFloat(i) / CGFloat(values.count - 1)
                        let y = padTop + plotH * (1.0 - CGFloat((v - minV) / span))
                        if i == 0 { line.move(to: CGPoint(x: x, y: y)) }
                        else { line.addLine(to: CGPoint(x: x, y: y)) }
                    }
                    ctx.stroke(line, with: .color(.cyan), lineWidth: 2.2)

                    if activeIdx < values.count {
                        let sx = size.width * CGFloat(activeIdx) / CGFloat(Swift.max(1, values.count - 1))
                        let sy = padTop + plotH * (1.0 - CGFloat((values[activeIdx] - minV) / span))
                        var hair = Path()
                        hair.move(to: CGPoint(x: sx, y: 0))
                        hair.addLine(to: CGPoint(x: sx, y: size.height))
                        ctx.stroke(hair, with: .color(.yellow.opacity(0.85)), lineWidth: 1.5)
                        ctx.fill(
                            Path(ellipseIn: CGRect(x: sx - 5, y: sy - 5, width: 10, height: 10)),
                            with: .color(.yellow)
                        )
                    }
                }
                .contentShape(Rectangle())
                .gesture(
                    DragGesture(minimumDistance: 0)
                        .onChanged { gesture in
                            guard ds.rowCount > 1 else { return }
                            let frac = Swift.max(0.0, Swift.min(1.0, gesture.location.x / Swift.max(1.0, geo.size.width)))
                            scrubIndex = Int((frac * Double(ds.rowCount - 1)).rounded())
                        }
                )
            }
            .frame(height: 210)
            .background(HIGTheme.wellSurface)
            .overlay(RoundedRectangle(cornerRadius: 12).stroke(HIGTheme.hairline, lineWidth: 1))
            .clipShape(RoundedRectangle(cornerRadius: 12))

            if activeIdx < ds.timeLabels.count && activeIdx < values.count {
                HStack(spacing: 12) {
                    MetricCell(label: "TIMESTAMP", value: ds.timeLabels[activeIdx])
                    MetricCell(label: selectedColumn.uppercased(), value: String(format: "%.4f", values[activeIdx]))
                }
                HStack(spacing: 12) {
                    MetricCell(label: "MIN", value: String(format: "%.3f", minV))
                    MetricCell(label: "MEAN", value: String(format: "%.3f", meanV))
                    MetricCell(label: "MAX", value: String(format: "%.3f", maxV))
                }
            }
        }
        .padding(14)
        .background(HIGTheme.cardSurface)
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }

    private var savedLogsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("LOCAL SAVED LOGS (\(library.files.count))")
                    .font(.system(size: 12, weight: .bold, design: .monospaced))
                    .foregroundStyle(HIGTheme.secondaryText)
                Spacer()
                Button {
                    showFileImporter = true
                } label: {
                    Label("Import", systemImage: "folder.badge.plus")
                        .font(.system(size: 13, weight: .bold))
                        .padding(.horizontal, 12)
                        .frame(minHeight: HIGTheme.minTap)
                        .background(Color.cyan.opacity(0.20))
                        .foregroundStyle(.cyan)
                        .clipShape(Capsule())
                }
            }

            if library.files.isEmpty {
                Text("No logs saved yet. Use Record IMU, Record Audio, or the Black-Box Telemetry Recorder to capture files.")
                    .font(.system(size: 12))
                    .foregroundStyle(HIGTheme.secondaryText)
                    .padding(12)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(HIGTheme.cardSurface)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
            } else {
                ForEach(library.files) { item in
                    HStack(spacing: 10) {
                        Button {
                            loadDataset(from: item.url)
                        } label: {
                            VStack(alignment: .leading, spacing: 3) {
                                Text(item.name)
                                    .font(.system(size: 13, weight: .semibold, design: .monospaced))
                                    .foregroundStyle(HIGTheme.primaryText)
                                    .lineLimit(1)
                                Text("\(item.ext) • \(ByteCountFormatter.string(fromByteCount: item.byteSize, countStyle: .file))")
                                    .font(.system(size: 11))
                                    .foregroundStyle(HIGTheme.secondaryText)
                            }
                            .frame(maxWidth: .infinity, minHeight: HIGTheme.minTap, alignment: .leading)
                        }

                        ShareLink(item: item.url) {
                            Image(systemName: "square.and.arrow.up")
                                .foregroundStyle(.cyan)
                                .frame(width: HIGTheme.minTap, height: HIGTheme.minTap)
                        }

                        Button(role: .destructive) {
                            if activeDataset?.fileURL == item.url { activeDataset = nil }
                            library.deleteFile(item)
                        } label: {
                            Image(systemName: "trash")
                                .foregroundStyle(.red)
                                .frame(width: HIGTheme.minTap, height: HIGTheme.minTap)
                        }
                    }
                    .padding(.horizontal, 12)
                    .padding(.vertical, 4)
                    .background(HIGTheme.cardSurface)
                    .clipShape(RoundedRectangle(cornerRadius: 12))
                }
            }
        }
    }

    private func loadDataset(from url: URL) {
        if let parsed = library.parseFile(at: url) {
            activeDataset = parsed
            selectedColumn = parsed.numericColumns.first(where: { !$0.lowercased().contains("elapsed") })
                ?? parsed.numericColumns.first ?? ""
            scrubIndex = nil
            statusMessage = nil
        } else {
            statusMessage = "Could not parse numeric columns from \(url.lastPathComponent)."
        }
    }
}

// MARK: - 17. Full-Screen Interactive GPS + 9-Axis IMU Star Map Planetarium

private struct CatalogStar: Identifiable {
    let id: String
    let name: String
    let raHours: Double
    let decDeg: Double
    let magnitude: Double
    let colorHex: UInt32
}

private struct CatalogConstellation {
    let name: String
    let pairs: [(String, String)]
}

private enum StarSkyCatalog {
    static let stars: [CatalogStar] = [
        // Orion (7)
        CatalogStar(id: "betelgeuse", name: "Betelgeuse", raHours: 5.919, decDeg: 7.407, magnitude: 0.42, colorHex: 0xFFAE70),
        CatalogStar(id: "rigel", name: "Rigel", raHours: 5.242, decDeg: -8.202, magnitude: 0.13, colorHex: 0xB8D8FF),
        CatalogStar(id: "bellatrix", name: "Bellatrix", raHours: 5.419, decDeg: 6.350, magnitude: 1.64, colorHex: 0xC6DFFF),
        CatalogStar(id: "alnilam", name: "Alnilam", raHours: 5.603, decDeg: -1.202, magnitude: 1.69, colorHex: 0xC0DCFF),
        CatalogStar(id: "alnitak", name: "Alnitak", raHours: 5.679, decDeg: -1.943, magnitude: 1.77, colorHex: 0xC0DCFF),
        CatalogStar(id: "mintaka", name: "Mintaka", raHours: 5.533, decDeg: -0.299, magnitude: 2.23, colorHex: 0xC6DFFF),
        CatalogStar(id: "saiph", name: "Saiph", raHours: 5.796, decDeg: -9.670, magnitude: 2.09, colorHex: 0xC6DFFF),
        // Ursa Major (7)
        CatalogStar(id: "dubhe", name: "Dubhe", raHours: 11.062, decDeg: 61.751, magnitude: 1.79, colorHex: 0xFFD9A0),
        CatalogStar(id: "merak", name: "Merak", raHours: 11.031, decDeg: 56.382, magnitude: 2.37, colorHex: 0xE8F1FF),
        CatalogStar(id: "phecda", name: "Phecda", raHours: 11.897, decDeg: 53.695, magnitude: 2.44, colorHex: 0xE8F1FF),
        CatalogStar(id: "megrez", name: "Megrez", raHours: 12.257, decDeg: 57.033, magnitude: 3.31, colorHex: 0xEBF3FF),
        CatalogStar(id: "alioth", name: "Alioth", raHours: 12.900, decDeg: 55.960, magnitude: 1.77, colorHex: 0xE8F1FF),
        CatalogStar(id: "mizar", name: "Mizar", raHours: 13.399, decDeg: 54.925, magnitude: 2.23, colorHex: 0xEBF3FF),
        CatalogStar(id: "alkaid", name: "Alkaid", raHours: 13.792, decDeg: 49.313, magnitude: 1.86, colorHex: 0xC8E0FF),
        // Cassiopeia (5)
        CatalogStar(id: "caph", name: "Caph", raHours: 0.153, decDeg: 59.150, magnitude: 2.27, colorHex: 0xFFF4D6),
        CatalogStar(id: "schedar", name: "Schedar", raHours: 0.675, decDeg: 56.537, magnitude: 2.23, colorHex: 0xFFD29A),
        CatalogStar(id: "gammacas", name: "Gamma Cas", raHours: 0.945, decDeg: 60.717, magnitude: 2.47, colorHex: 0xC4DDFF),
        CatalogStar(id: "ruchbah", name: "Ruchbah", raHours: 1.430, decDeg: 60.235, magnitude: 2.68, colorHex: 0xE5F0FF),
        CatalogStar(id: "segin", name: "Segin", raHours: 1.906, decDeg: 63.670, magnitude: 3.37, colorHex: 0xC6DFFF),
        // Cygnus (5)
        CatalogStar(id: "deneb", name: "Deneb", raHours: 20.690, decDeg: 45.280, magnitude: 1.25, colorHex: 0xE6F1FF),
        CatalogStar(id: "sadr", name: "Sadr", raHours: 20.370, decDeg: 40.257, magnitude: 2.20, colorHex: 0xFFF2CC),
        CatalogStar(id: "gienahcyg", name: "Gienah Cyg", raHours: 20.770, decDeg: 33.970, magnitude: 2.46, colorHex: 0xFFD9A6),
        CatalogStar(id: "deltacyg", name: "Delta Cyg", raHours: 19.750, decDeg: 45.131, magnitude: 2.87, colorHex: 0xDCEBFF),
        CatalogStar(id: "albireo", name: "Albireo", raHours: 19.512, decDeg: 27.960, magnitude: 3.08, colorHex: 0xFFD496),
        // Lyra (4)
        CatalogStar(id: "vega", name: "Vega", raHours: 18.616, decDeg: 38.784, magnitude: 0.03, colorHex: 0xCFE4FF),
        CatalogStar(id: "sheliak", name: "Sheliak", raHours: 18.835, decDeg: 33.363, magnitude: 3.45, colorHex: 0xD4E6FF),
        CatalogStar(id: "sulafat", name: "Sulafat", raHours: 18.982, decDeg: 32.690, magnitude: 3.24, colorHex: 0xD8E9FF),
        CatalogStar(id: "epslyr", name: "Epsilon Lyr", raHours: 18.739, decDeg: 39.670, magnitude: 3.85, colorHex: 0xE8F1FF),
        // Scorpius (7)
        CatalogStar(id: "antares", name: "Antares", raHours: 16.490, decDeg: -26.432, magnitude: 0.96, colorHex: 0xFF9666),
        CatalogStar(id: "shaula", name: "Shaula", raHours: 17.560, decDeg: -37.104, magnitude: 1.63, colorHex: 0xC0DCFF),
        CatalogStar(id: "sargas", name: "Sargas", raHours: 17.622, decDeg: -42.998, magnitude: 1.87, colorHex: 0xFFF3D4),
        CatalogStar(id: "dschubba", name: "Dschubba", raHours: 16.005, decDeg: -22.622, magnitude: 2.32, colorHex: 0xC2DDFF),
        CatalogStar(id: "graffias", name: "Graffias", raHours: 16.091, decDeg: -19.805, magnitude: 2.62, colorHex: 0xC6DFFF),
        CatalogStar(id: "larawag", name: "Larawag", raHours: 16.836, decDeg: -34.293, magnitude: 2.29, colorHex: 0xFFD29A),
        CatalogStar(id: "wei", name: "Wei", raHours: 16.953, decDeg: -34.293, magnitude: 2.99, colorHex: 0xFFD29A),
        // Leo (6)
        CatalogStar(id: "regulus", name: "Regulus", raHours: 10.139, decDeg: 11.967, magnitude: 1.35, colorHex: 0xCBE2FF),
        CatalogStar(id: "denebola", name: "Denebola", raHours: 11.818, decDeg: 14.572, magnitude: 2.14, colorHex: 0xE6F1FF),
        CatalogStar(id: "algieba", name: "Algieba", raHours: 10.333, decDeg: 19.841, magnitude: 2.08, colorHex: 0xFFD89E),
        CatalogStar(id: "zosma", name: "Zosma", raHours: 11.235, decDeg: 20.524, magnitude: 2.56, colorHex: 0xEBF3FF),
        CatalogStar(id: "chertan", name: "Chertan", raHours: 11.237, decDeg: 15.429, magnitude: 3.34, colorHex: 0xEBF3FF),
        CatalogStar(id: "adhafera", name: "Adhafera", raHours: 10.278, decDeg: 23.417, magnitude: 3.44, colorHex: 0xFFF3D4),
        // Taurus (5)
        CatalogStar(id: "aldebaran", name: "Aldebaran", raHours: 4.599, decDeg: 16.509, magnitude: 0.85, colorHex: 0xFFB878),
        CatalogStar(id: "elnath", name: "Elnath", raHours: 5.438, decDeg: 28.608, magnitude: 1.65, colorHex: 0xCBE2FF),
        CatalogStar(id: "alcyone", name: "Alcyone", raHours: 3.791, decDeg: 24.105, magnitude: 2.87, colorHex: 0xC8E0FF),
        CatalogStar(id: "zetatau", name: "Tianguan", raHours: 5.627, decDeg: 21.143, magnitude: 3.00, colorHex: 0xC6DFFF),
        CatalogStar(id: "ain", name: "Ain", raHours: 4.477, decDeg: 19.180, magnitude: 3.53, colorHex: 0xFFD8A0),
        // Bright Navigation Stars (9)
        CatalogStar(id: "sirius", name: "Sirius", raHours: 6.752, decDeg: -16.716, magnitude: -1.46, colorHex: 0xD2E8FF),
        CatalogStar(id: "canopus", name: "Canopus", raHours: 6.399, decDeg: -52.696, magnitude: -0.74, colorHex: 0xFFF7E6),
        CatalogStar(id: "arcturus", name: "Arcturus", raHours: 14.261, decDeg: 19.182, magnitude: -0.05, colorHex: 0xFFC282),
        CatalogStar(id: "capella", name: "Capella", raHours: 5.278, decDeg: 45.998, magnitude: 0.08, colorHex: 0xFFF0C2),
        CatalogStar(id: "procyon", name: "Procyon", raHours: 7.655, decDeg: 5.225, magnitude: 0.34, colorHex: 0xFFF6DE),
        CatalogStar(id: "altair", name: "Altair", raHours: 19.846, decDeg: 8.868, magnitude: 0.77, colorHex: 0xE6F1FF),
        CatalogStar(id: "spica", name: "Spica", raHours: 13.420, decDeg: -11.161, magnitude: 0.97, colorHex: 0xBEDBFF),
        CatalogStar(id: "pollux", name: "Pollux", raHours: 7.755, decDeg: 28.026, magnitude: 1.14, colorHex: 0xFFD699),
        CatalogStar(id: "polaris", name: "Polaris", raHours: 2.530, decDeg: 89.264, magnitude: 1.98, colorHex: 0xFFF5D9)
    ]

    static let constellations: [CatalogConstellation] = [
        CatalogConstellation(name: "Orion", pairs: [
            ("betelgeuse", "bellatrix"), ("betelgeuse", "alnitak"), ("bellatrix", "mintaka"),
            ("mintaka", "alnilam"), ("alnilam", "alnitak"), ("alnitak", "saiph"),
            ("mintaka", "rigel"), ("rigel", "saiph")
        ]),
        CatalogConstellation(name: "Ursa Major", pairs: [
            ("dubhe", "merak"), ("merak", "phecda"), ("phecda", "megrez"),
            ("megrez", "dubhe"), ("megrez", "alioth"), ("alioth", "mizar"), ("mizar", "alkaid")
        ]),
        CatalogConstellation(name: "Cassiopeia", pairs: [
            ("caph", "schedar"), ("schedar", "gammacas"), ("gammacas", "ruchbah"), ("ruchbah", "segin")
        ]),
        CatalogConstellation(name: "Cygnus", pairs: [
            ("deneb", "sadr"), ("sadr", "albireo"), ("gienahcyg", "sadr"), ("sadr", "deltacyg")
        ]),
        CatalogConstellation(name: "Lyra", pairs: [
            ("vega", "epslyr"), ("vega", "sheliak"), ("sheliak", "sulafat"), ("sulafat", "vega")
        ]),
        CatalogConstellation(name: "Scorpius", pairs: [
            ("graffias", "dschubba"), ("dschubba", "antares"), ("antares", "larawag"),
            ("larawag", "sargas"), ("sargas", "shaula")
        ]),
        CatalogConstellation(name: "Leo", pairs: [
            ("regulus", "algieba"), ("algieba", "adhafera"), ("algieba", "zosma"),
            ("zosma", "denebola"), ("denebola", "chertan"), ("chertan", "regulus")
        ]),
        CatalogConstellation(name: "Taurus", pairs: [
            ("alcyone", "ain"), ("ain", "aldebaran"), ("ain", "elnath"), ("aldebaran", "zetatau")
        ])
    ]

    static func localSiderealTimeDeg(date: Date, lonDeg: Double) -> Double {
        let jd: Double = (date.timeIntervalSince1970 / 86400.0) + 2440587.5
        let d: Double = jd - 2451545.0
        let gmst: Double = (280.46061837 + 360.98564736629 * d).truncatingRemainder(dividingBy: 360.0)
        var lst: Double = (gmst + lonDeg).truncatingRemainder(dividingBy: 360.0)
        if lst < 0 { lst += 360.0 }
        return lst
    }

    static func equatorialToHorizontal(raHours: Double, decDeg: Double, latDeg: Double, lstDeg: Double) -> (az: Double, alt: Double) {
        let degToRad: Double = .pi / 180.0
        let radToDeg: Double = 180.0 / .pi
        let raDeg: Double = raHours * 15.0
        var haDeg: Double = (lstDeg - raDeg).truncatingRemainder(dividingBy: 360.0)
        if haDeg < -180.0 { haDeg += 360.0 }
        if haDeg > 180.0 { haDeg -= 360.0 }

        let latRad: Double = latDeg * degToRad
        let decRad: Double = decDeg * degToRad
        let haRad: Double = haDeg * degToRad

        let sinAlt: Double = Darwin.sin(latRad) * Darwin.sin(decRad) + Darwin.cos(latRad) * Darwin.cos(decRad) * Darwin.cos(haRad)
        let altRad: Double = Darwin.asin(Swift.min(Swift.max(sinAlt, -1.0), 1.0))

        let denom: Double = Swift.max(Darwin.cos(latRad) * Darwin.cos(altRad), 1e-6)
        let cosAz: Double = (Darwin.sin(decRad) - Darwin.sin(latRad) * Darwin.sin(altRad)) / denom
        var azDeg: Double = Darwin.acos(Swift.min(Swift.max(cosAz, -1.0), 1.0)) * radToDeg
        if Darwin.sin(haRad) > 0.0 { azDeg = 360.0 - azDeg }

        return (azDeg, altRad * radToDeg)
    }
}

struct StarMapView: View {
    @ObservedObject var location: LocationSensorManager
    @ObservedObject var motion: MotionSensorManager
    @ObservedObject var atomicTime: AtomicTimeManager
    @Environment(\.dismiss) private var dismiss

    @State private var manualDragMode: Bool = false
    @State private var manualAzDeg: Double = 180.0
    @State private var manualAltDeg: Double = 35.0
    @State private var showConstellations: Bool = true
    @State private var showLabels: Bool = true

    var body: some View {
        let lat = location.latitude ?? 45.14
        let lon = location.longitude ?? -93.15
        let now = atomicTime.atomicDate
        let lst = StarSkyCatalog.localSiderealTimeDeg(date: now, lonDeg: lon)
        let sun = LocationSensorManager.computeSolarPosition(latDeg: lat, lonDeg: lon, date: now)
        let moon = LocationSensorManager.computeMoonTelemetry(latDeg: lat, lonDeg: lon, date: now)
        let look = currentLookBasis()

        ZStack {
            LinearGradient(
                colors: [Color(red: 0.01, green: 0.02, blue: 0.07), Color(red: 0.04, green: 0.06, blue: 0.15)],
                startPoint: .top,
                endPoint: .bottom
            )
            .ignoresSafeArea()

            Canvas { ctx, size in
                let center = CGPoint(x: size.width / 2, y: size.height / 2)
                let fovScale = Swift.min(size.width, size.height) * 0.92

                func project(azDeg: Double, altDeg: Double) -> CGPoint? {
                    let vWorld = enuVector(azDeg: azDeg, altDeg: altDeg)
                    let z = simd_dot(vWorld, look.forward)
                    guard z > 0.15 else { return nil }
                    let x = simd_dot(vWorld, look.right) / z
                    let y = simd_dot(vWorld, look.up) / z
                    return CGPoint(x: center.x + CGFloat(x) * fovScale, y: center.y - CGFloat(y) * fovScale)
                }

                // Horizon ring
                var horizon = Path()
                var started = false
                for deg in stride(from: 0.0, through: 360.0, by: 6.0) {
                    if let pt = project(azDeg: deg, altDeg: 0.0) {
                        if !started { horizon.move(to: pt); started = true } else { horizon.addLine(to: pt) }
                    } else {
                        started = false
                    }
                }
                ctx.stroke(horizon, with: .color(.cyan.opacity(0.35)), style: StrokeStyle(lineWidth: 1.5, dash: [6, 6]))

                // Compass cardinal labels
                let cardinals: [(String, Double)] = [
                    ("N", 0), ("NE", 45), ("E", 90), ("SE", 135),
                    ("S", 180), ("SW", 225), ("W", 270), ("NW", 315)
                ]
                for (lbl, az) in cardinals {
                    if let pt = project(azDeg: az, altDeg: 1.5) {
                        ctx.draw(
                            Text(lbl).font(.system(size: 13, weight: .heavy, design: .monospaced)).foregroundStyle(.cyan),
                            at: pt
                        )
                    }
                }

                // Project stars
                var starPts: [String: CGPoint] = [:]
                for star in StarSkyCatalog.stars {
                    let horiz = StarSkyCatalog.equatorialToHorizontal(
                        raHours: star.raHours,
                        decDeg: star.decDeg,
                        latDeg: lat,
                        lstDeg: lst
                    )
                    if let pt = project(azDeg: horiz.az, altDeg: horiz.alt) {
                        starPts[star.id] = pt
                    }
                }

                // Constellation lines
                if showConstellations {
                    for constellation in StarSkyCatalog.constellations {
                        var lines = Path()
                        for (a, b) in constellation.pairs {
                            if let pa = starPts[a], let pb = starPts[b] {
                                lines.move(to: pa)
                                lines.addLine(to: pb)
                            }
                        }
                        ctx.stroke(lines, with: .color(.indigo.opacity(0.70)), lineWidth: 1.2)
                    }
                }

                // Draw stars & labels
                for star in StarSkyCatalog.stars {
                    guard let pt = starPts[star.id] else { continue }
                    let radius = Swift.max(2.0, CGFloat(4.8 - star.magnitude * 0.85))
                    let col = hexColor(star.colorHex)
                    ctx.fill(
                        Path(ellipseIn: CGRect(x: pt.x - radius, y: pt.y - radius, width: radius * 2, height: radius * 2)),
                        with: .color(col)
                    )
                    if showLabels && star.magnitude < 2.2 {
                        ctx.draw(
                            Text(star.name).font(.system(size: 11, weight: .semibold)).foregroundStyle(.white.opacity(0.85)),
                            at: CGPoint(x: pt.x, y: pt.y - radius - 9)
                        )
                    }
                }

                // Sun & Moon
                if let sp = project(azDeg: sun.azimuthDeg, altDeg: sun.elevationDeg) {
                    ctx.fill(Path(ellipseIn: CGRect(x: sp.x - 11, y: sp.y - 11, width: 22, height: 22)), with: .color(.yellow))
                    ctx.draw(Text("SUN").font(.system(size: 11, weight: .heavy)).foregroundStyle(.yellow), at: CGPoint(x: sp.x, y: sp.y - 18))
                }
                if let mAz = moon.azimuthDeg, let mEl = moon.elevationDeg,
                   let mp = project(azDeg: mAz, altDeg: mEl) {
                    ctx.fill(Path(ellipseIn: CGRect(x: mp.x - 9, y: mp.y - 9, width: 18, height: 18)), with: .color(.white))
                    ctx.draw(
                        Text("MOON (\(Int(moon.illuminationPct))%)").font(.system(size: 11, weight: .bold)).foregroundStyle(.white),
                        at: CGPoint(x: mp.x, y: mp.y - 16)
                    )
                }

                // Center aiming reticle
                ctx.stroke(
                    Path(ellipseIn: CGRect(x: center.x - 16, y: center.y - 16, width: 32, height: 32)),
                    with: .color(.cyan.opacity(0.6)),
                    lineWidth: 1.5
                )
            }
            .gesture(
                DragGesture().onChanged { val in
                    guard manualDragMode || motion.attitudeMatrix == nil else { return }
                    manualAzDeg = (manualAzDeg - Double(val.translation.width) * 0.04).truncatingRemainder(dividingBy: 360.0)
                    if manualAzDeg < 0 { manualAzDeg += 360.0 }
                    manualAltDeg = Swift.max(-40.0, Swift.min(89.0, manualAltDeg + Double(val.translation.height) * 0.03))
                }
            )

            VStack {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Live Celestial Sky")
                            .font(.system(size: 17, weight: .bold))
                            .foregroundStyle(.white)
                        Text(String(format: "Aim Az %.0f° • Alt %+.0f° • %@", look.azDeg, look.altDeg, (manualDragMode || motion.attitudeMatrix == nil) ? "Manual Drag" : "Live IMU"))
                            .font(.system(size: 12, design: .monospaced))
                            .foregroundStyle(.cyan)
                    }
                    Spacer()
                    Button {
                        dismiss()
                    } label: {
                        Image(systemName: "xmark.circle.fill")
                            .font(.system(size: 28))
                            .foregroundStyle(.white.opacity(0.85))
                            .frame(width: HIGTheme.minTap, height: HIGTheme.minTap)
                    }
                }
                .padding(.horizontal, 16)
                .padding(.top, 12)

                Spacer()

                HStack(spacing: 10) {
                    Toggle("Lines", isOn: $showConstellations)
                        .toggleStyle(.button)
                        .tint(.indigo)
                        .frame(minHeight: HIGTheme.minTap)
                    Toggle("Labels", isOn: $showLabels)
                        .toggleStyle(.button)
                        .tint(.indigo)
                        .frame(minHeight: HIGTheme.minTap)
                    Toggle(manualDragMode ? "Manual" : "Live IMU", isOn: $manualDragMode)
                        .toggleStyle(.button)
                        .tint(.cyan)
                        .frame(minHeight: HIGTheme.minTap)
                }
                .padding(12)
                .background(.ultraThinMaterial)
                .clipShape(RoundedRectangle(cornerRadius: 16))
                .padding(.bottom, 16)
            }
        }
    }

    private func enuVector(azDeg: Double, altDeg: Double) -> SIMD3<Double> {
        let az = azDeg * .pi / 180.0
        let alt = altDeg * .pi / 180.0
        return SIMD3<Double>(Darwin.cos(alt) * Darwin.sin(az), Darwin.cos(alt) * Darwin.cos(az), Darwin.sin(alt))
    }

    private func currentLookBasis() -> (forward: SIMD3<Double>, right: SIMD3<Double>, up: SIMD3<Double>, azDeg: Double, altDeg: Double) {
        if manualDragMode || motion.attitudeMatrix == nil {
            let fwd = enuVector(azDeg: manualAzDeg, altDeg: manualAltDeg)
            let worldUp = SIMD3<Double>(0, 0, 1)
            let right = simd_normalize(simd_cross(fwd, worldUp))
            let up = simd_normalize(simd_cross(right, fwd))
            return (fwd, right, up, manualAzDeg, manualAltDeg)
        }

        let r = motion.attitudeMatrix!
        func toENU(_ cmVec: SIMD3<Double>) -> SIMD3<Double> {
            simd_normalize(SIMD3<Double>(-cmVec.y, cmVec.x, cmVec.z))
        }
        let fwd = toENU(SIMD3<Double>(-r.m13, -r.m23, -r.m33))
        let right = toENU(SIMD3<Double>(r.m11, r.m21, r.m31))
        let up = toENU(SIMD3<Double>(r.m12, r.m22, r.m32))

        var az = Darwin.atan2(fwd.x, fwd.y) * 180.0 / .pi
        if az < 0 { az += 360.0 }
        let alt = Darwin.asin(Swift.max(-1.0, Swift.min(1.0, fwd.z))) * 180.0 / .pi
        return (fwd, right, up, az, alt)
    }

    private func hexColor(_ hex: UInt32) -> Color {
        let r = Double((hex >> 16) & 0xFF) / 255.0
        let g = Double((hex >> 8) & 0xFF) / 255.0
        let b = Double(hex & 0xFF) / 255.0
        return Color(red: r, green: g, blue: b)
    }
}

// MARK: - 18. 1024x1024 Vector App Icon PNG Exporter

struct AppIconArtworkView: View {
    private let bgGraphite = Color(red: 0.102, green: 0.102, blue: 0.110)    // #1A1A1C
    private let dialFace = Color(red: 0.137, green: 0.137, blue: 0.149)      // #232326
    private let dialBorder = Color(red: 0.227, green: 0.227, blue: 0.243)    // #3A3A3E
    private let axisGray = Color(red: 0.220, green: 0.220, blue: 0.239)      // #38383D
    private let minorTick = Color(red: 0.486, green: 0.486, blue: 0.510)     // #7C7C82
    private let chalkWhite = Color(red: 0.957, green: 0.957, blue: 0.941)    // #F4F4F0
    private let signalOrange = Color(red: 1.000, green: 0.310, blue: 0.122)  // #FF4F1F

    var body: some View {
        Canvas { ctx, size in
            let rect = CGRect(origin: .zero, size: size)
            let center = CGPoint(x: 512, y: 512)

            // Flat matte graphite background
            ctx.fill(Path(rect), with: .color(bgGraphite))

            // Matte dial face + crisp hairline border
            let dialRect = CGRect(x: center.x - 364, y: center.y - 364, width: 728, height: 728)
            ctx.fill(Path(ellipseIn: dialRect), with: .color(dialFace))
            ctx.stroke(Path(ellipseIn: dialRect), with: .color(dialBorder), lineWidth: 6)

            // 12 o'clock International Orange index bar
            let indexBar = CGRect(x: 501, y: 176, width: 22, height: 60)
            ctx.fill(Path(roundedRect: indexBar, cornerRadius: 4), with: .color(signalOrange))

            // 30-degree precision dial ticks (major at 90/180/270, minor on intermediates)
            for step in 1..<12 {
                let angle = Double(step) * 30.0 * .pi / 180.0
                let isCardinal = (step % 3 == 0)
                let outerR: Double = isCardinal ? 330.0 : 326.0
                let innerR: Double = isCardinal ? 282.0 : 294.0

                let p1 = CGPoint(
                    x: center.x + CGFloat(Darwin.sin(angle) * outerR),
                    y: center.y - CGFloat(Darwin.cos(angle) * outerR)
                )
                let p2 = CGPoint(
                    x: center.x + CGFloat(Darwin.sin(angle) * innerR),
                    y: center.y - CGFloat(Darwin.cos(angle) * innerR)
                )
                var tick = Path()
                tick.move(to: p1)
                tick.addLine(to: p2)
                ctx.stroke(
                    tick,
                    with: .color(isCardinal ? chalkWhite : minorTick),
                    style: StrokeStyle(lineWidth: isCardinal ? 18 : 10, lineCap: .round)
                )
            }

            // Center horizontal reference axis
            var axis = Path()
            axis.move(to: CGPoint(x: 240, y: 512))
            axis.addLine(to: CGPoint(x: 784, y: 512))
            ctx.stroke(axis, with: .color(axisGray), lineWidth: 6)

            // Single symmetric flat sensor wave
            var wave = Path()
            wave.move(to: CGPoint(x: 252, y: 512))
            wave.addLine(to: CGPoint(x: 368, y: 512))
            wave.addLine(to: CGPoint(x: 452, y: 348))
            wave.addLine(to: CGPoint(x: 572, y: 676))
            wave.addLine(to: CGPoint(x: 656, y: 512))
            wave.addLine(to: CGPoint(x: 772, y: 512))
            ctx.stroke(
                wave,
                with: .color(chalkWhite),
                style: StrokeStyle(lineWidth: 36, lineCap: .round, lineJoin: .round)
            )

            // Center origin registration dot
            let cutout = CGRect(x: center.x - 38, y: center.y - 38, width: 76, height: 76)
            ctx.fill(Path(ellipseIn: cutout), with: .color(dialFace))
            let pivot = CGRect(x: center.x - 24, y: center.y - 24, width: 48, height: 48)
            ctx.fill(Path(ellipseIn: pivot), with: .color(signalOrange))
        }
        .frame(width: 1024, height: 1024)
    }
}

struct AppIconExporterSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var exportedURL: URL? = nil

    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                AppIconArtworkView()
                    .scaleEffect(0.22)
                    .frame(width: 225, height: 225)
                    .clipShape(RoundedRectangle(cornerRadius: 48))
                    .overlay(
                        RoundedRectangle(cornerRadius: 48)
                            .stroke(Color.white.opacity(0.16), lineWidth: 1)
                    )

                Text("Export a crisp 1024×1024 PNG icon, AirDrop it to your Mac, and drag it into Xcode → Assets → AppIcon.")
                    .font(.system(size: 13))
                    .foregroundStyle(HIGTheme.secondaryText)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, 24)

                if let url = exportedURL {
                    ShareLink(item: url) {
                        Label("Share / AirDrop AppIcon-1024.png", systemImage: "square.and.arrow.up")
                            .font(.system(size: 15, weight: .bold))
                            .frame(maxWidth: .infinity, minHeight: HIGTheme.minTap)
                            .background(Color(red: 1.0, green: 0.31, blue: 0.122))
                            .foregroundStyle(.white)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                    }
                    .padding(.horizontal, 24)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(HIGTheme.canvas.ignoresSafeArea())
            .navigationTitle("App Icon Exporter")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Done") { dismiss() } } }
            .onAppear { renderIconPNG() }
        }
    }

    private func renderIconPNG() {
        let renderer = ImageRenderer(content: AppIconArtworkView())
        renderer.scale = 1.0
        if let uiImg = renderer.uiImage, let data = uiImg.pngData() {
            let url = FileManager.default.temporaryDirectory.appendingPathComponent("AppIcon-1024.png")
            try? data.write(to: url)
            exportedURL = url
        }
    }
}
