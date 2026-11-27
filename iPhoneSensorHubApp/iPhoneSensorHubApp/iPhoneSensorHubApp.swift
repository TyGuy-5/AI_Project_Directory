// ============================================================================
// iPhone Sensor Hub — Option B (Personal Xcode Build for iPhone 15 Pro)
// ============================================================================
// Single-file, self-contained SwiftUI application targeting iOS 17.0+.
//
// Design & Architecture (Apple HIG Compliant):
//   • Minimum 44pt × 44pt hit targets across all buttons, menus, and controls
//   • Minimum 11pt legible typography with high-contrast dark surfaces
//   • Native drag-to-reorder Widget Customization screen (saved to UserDefaults)
//   • Per-widget context menus (Move Up/Down, Compact/Expanded, Hide)
//   • Undistorted aspect-ratio rendering for LiDAR depth bitmaps
//
// Integrated Sensors & Tools:
//   1. Atomic Time (Live SNTP UDP + Monotonic Clock) & Solar Astronomy
//   2. Power & PMU Wattage/Thermals (Dynamic IOKit/IOHID + Wattage Sparkline)
//   3. Optical & Depth Hub (LiDAR Heatmap, 4-Lens Lux, Dual MultiCam,
//      and Front TrueDepth Face Distance / Gaze / Blendshapes)
//   4. Dual-Frequency GNSS, Compass & Solar Azimuth Alignment
//   5. 9-Axis IMU, Seismograph Sparkline, Magnetometer EMF & Barometer Trend
//   6. AirPods / Headphone 9-Axis Spatial IMU (CMHeadphoneMotionManager)
//   7. Acoustic 24-Band FFT, SPL Sparkline & Audio Hardware Route Inspector
//   8. Taptic Engine Resonance Lab (CoreHaptics + Live Chassis Vibration Graph)
//   9. A17 Pro Per-Core CPU, Live Network Speedometer, RAM & ProMotion Hz
//  10. Radios, BLE 5.3 Scanner, Local Bonjour/Matter/Thread Radar & Proximity
//  11. Synchronized Black-Box Telemetry Recorder (CSV & JSON ShareLink Export)
// ============================================================================

import SwiftUI
import Combine
import CoreLocation
import CoreMotion
import ARKit
@preconcurrency import AVFoundation
import Accelerate
import CoreBluetooth
import CoreTelephony
import CoreHaptics
import Network
import Darwin
import UIKit
import simd

// MARK: - App Entry Point

@main
struct iPhoneSensorHubApp: App {
    var body: some Scene {
        WindowGroup {
            SensorHubDashboardView()
                .preferredColorScheme(.dark)
        }
    }
}

// MARK: - Apple HIG Design Tokens

private enum HIGTheme {
    static let canvas = Color(red: 0.05, green: 0.06, blue: 0.08)
    static let cardSurface = Color(red: 0.10, green: 0.12, blue: 0.16)
    static let wellSurface = Color(red: 0.07, green: 0.08, blue: 0.11)
    static let primaryText = Color(red: 0.96, green: 0.97, blue: 0.99)
    static let secondaryText = Color(red: 0.70, green: 0.75, blue: 0.83)
    static let hairline = Color.white.opacity(0.14)
    static let minTap: CGFloat = 44.0
}

// MARK: - Widget Arrangement & Persistence Store

enum SensorWidgetID: String, CaseIterable, Identifiable, Codable {
    case atomicTime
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
        case .atomicTime:   return "Atomic Time & Sun"
        case .powerPMU:     return "Power & PMU Wattage"
        case .opticalDepth: return "Optical, LiDAR & TrueDepth"
        case .gnssLocation: return "GNSS, Compass & Sky"
        case .motionIMU:    return "IMU, EMF & Barometer"
        case .headphoneIMU: return "AirPods Spatial IMU"
        case .acousticFFT:  return "Acoustic FFT & Audio Route"
        case .tapticLab:    return "Taptic Resonance Lab"
        case .computeNet:   return "CPU, Net Speed & ProMotion"
        case .radiosBLE:    return "Radios, BLE & Local Radar"
        }
    }

    var subtitle: String {
        switch self {
        case .atomicTime:   return "SNTP atomic clock, drift, solar elevation"
        case .powerPMU:     return "Live wattage graph, IOKit PMU, thermals"
        case .opticalDepth: return "LiDAR bitmap, 4-lens Lux, TrueDepth face"
        case .gnssLocation: return "Dual-frequency GPS, altitude, true north"
        case .motionIMU:    return "Seismograph, magnetometer EMF, pressure"
        case .headphoneIMU: return "Head pitch, roll, yaw via AirPods IMU"
        case .acousticFFT:  return "24-band spectrum, dB graph, mic hardware"
        case .tapticLab:    return "Haptic sweep generator + vibration graph"
        case .computeNet:   return "6-core CPU, live KB/s net, live OLED Hz"
        case .radiosBLE:    return "BLE 5.3 RSSI, Bonjour/Matter, proximity"
        }
    }

    var icon: String {
        switch self {
        case .atomicTime:   return "clock.badge.checkmark"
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

    private let storageKey = "com.sensorhub.widgetLayout.v2"

    init() {
        load()
    }

    var activeWidgets: [SensorWidgetConfig] {
        widgets.filter(\.isEnabled)
    }

    func isEnabled(_ id: SensorWidgetID) -> Bool {
        widgets.first(where: { $0.id == id })?.isEnabled ?? false
    }

    func isCompact(_ id: SensorWidgetID) -> Bool {
        widgets.first(where: { $0.id == id })?.isCompact ?? false
    }

    func move(from source: IndexSet, to destination: Int) {
        widgets.move(fromOffsets: source, toOffset: destination)
    }

    func moveWidget(_ id: SensorWidgetID, direction: Int) {
        guard let idx = widgets.firstIndex(where: { $0.id == id }) else { return }
        let target = idx + direction
        guard target >= 0 && target < widgets.count else { return }
        widgets.swapAt(idx, target)
    }

    func toggleEnabled(_ id: SensorWidgetID) {
        guard let idx = widgets.firstIndex(where: { $0.id == id }) else { return }
        widgets[idx].isEnabled.toggle()
    }

    func toggleCompact(_ id: SensorWidgetID) {
        guard let idx = widgets.firstIndex(where: { $0.id == id }) else { return }
        widgets[idx].isCompact.toggle()
    }

    func applyPreset(_ preset: DashboardPreset) {
        let enabledSet: Set<SensorWidgetID>
        let compactSet: Set<SensorWidgetID>

        switch preset {
        case .allSensors:
            enabledSet = Set(SensorWidgetID.allCases)
            compactSet = []
        case .fieldNav:
            enabledSet = [.atomicTime, .gnssLocation, .motionIMU, .opticalDepth, .powerPMU]
            compactSet = [.powerPMU]
        case .hardwareLab:
            enabledSet = [.computeNet, .powerPMU, .motionIMU, .tapticLab, .acousticFFT, .radiosBLE]
            compactSet = []
        case .lowPower:
            enabledSet = [.atomicTime, .powerPMU, .computeNet]
            compactSet = [.atomicTime]
        }

        widgets = SensorWidgetID.allCases.map { id in
            SensorWidgetConfig(
                id: id,
                isEnabled: enabledSet.contains(id),
                isCompact: compactSet.contains(id)
            )
        }
    }

    func resetDefaults() {
        widgets = Self.defaultLayout()
    }

    private static func defaultLayout() -> [SensorWidgetConfig] {
        SensorWidgetID.allCases.map {
            SensorWidgetConfig(id: $0, isEnabled: true, isCompact: false)
        }
    }

    private func load() {
        guard let data = UserDefaults.standard.data(forKey: storageKey),
              let decoded = try? JSONDecoder().decode([SensorWidgetConfig].self, from: data)
        else {
            widgets = Self.defaultLayout()
            return
        }

        // Preserve saved order while appending any newly added widgets
        var merged = decoded
        let existingIDs = Set(decoded.map(\.id))
        for id in SensorWidgetID.allCases where !existingIDs.contains(id) {
            merged.append(SensorWidgetConfig(id: id, isEnabled: true, isCompact: false))
        }
        widgets = merged
    }

    private func save() {
        if let encoded = try? JSONEncoder().encode(widgets) {
            UserDefaults.standard.set(encoded, forKey: storageKey)
        }
    }
}

// MARK: - 1. Atomic Time Manager (SNTP UDP + Monotonic Drift Tracking)

@MainActor
final class AtomicTimeManager: ObservableObject {
    @Published var atomicDate: Date = Date()
    @Published var offsetMs: Double = 0.0
    @Published var roundTripMs: Double = 0.0
    @Published var stratum: Int = 0
    @Published var serverHost: String = "time.apple.com"
    @Published var syncStatus: String = "Idle"
    @Published var lastSyncedAt: Date? = nil
    @Published var isActive: Bool = true

    private var anchorUptime: TimeInterval = CACurrentMediaTime()
    private var anchorAtomicEpoch: TimeInterval = Date().timeIntervalSince1970
    private var displayTimer: Timer?
    private let ntpQueue = DispatchQueue(label: "com.sensorhub.ntp", qos: .userInitiated)

    init() {
        start()
    }

    func start() {
        isActive = true
        syncNow()
        displayTimer?.invalidate()
        displayTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 20.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, self.isActive else { return }
                let elapsed = CACurrentMediaTime() - self.anchorUptime
                self.atomicDate = Date(timeIntervalSince1970: self.anchorAtomicEpoch + elapsed)
            }
        }
    }

    func stop() {
        isActive = false
        displayTimer?.invalidate()
        displayTimer = nil
    }

    func syncNow(host: String? = nil) {
        let targetHost = host ?? serverHost
        serverHost = targetHost
        syncStatus = "Syncing..."

        ntpQueue.async { [weak self] in
            guard let self else { return }
            let connection = NWConnection(
                host: NWEndpoint.Host(targetHost),
                port: NWEndpoint.Port(integerLiteral: 123),
                using: .udp
            )

            var request = Data(count: 48)
            request[0] = 0x23

            var hasCompleted = false
            let timeoutItem = DispatchWorkItem {
                guard !hasCompleted else { return }
                hasCompleted = true
                connection.cancel()
                Task { @MainActor in
                    self.syncStatus = "Timeout (System Clock)"
                }
            }
            self.ntpQueue.asyncAfter(deadline: .now() + 4.0, execute: timeoutItem)

            connection.stateUpdateHandler = { state in
                switch state {
                case .ready:
                    let t1Unix = Date().timeIntervalSince1970
                    let t1Uptime = CACurrentMediaTime()

                    connection.send(content: request, completion: .contentProcessed { sendErr in
                        if let sendErr {
                            guard !hasCompleted else { return }
                            hasCompleted = true
                            timeoutItem.cancel()
                            connection.cancel()
                            Task { @MainActor in
                                self.syncStatus = "Send Error: \(sendErr.localizedDescription)"
                            }
                            return
                        }

                        connection.receiveMessage { data, _, _, recvErr in
                            guard !hasCompleted else { return }
                            hasCompleted = true
                            timeoutItem.cancel()
                            let t4Unix = Date().timeIntervalSince1970
                            let t4Uptime = CACurrentMediaTime()
                            connection.cancel()

                            guard recvErr == nil, let data, data.count >= 48 else {
                                Task { @MainActor in
                                    self.syncStatus = "Invalid NTP Response"
                                }
                                return
                            }

                            let stratumVal = Int(data[1])
                            let t2Unix = Self.parseNTPTimestamp(data: data, offset: 32)
                            let t3Unix = Self.parseNTPTimestamp(data: data, offset: 40)

                            let rttSeconds = (t4Uptime - t1Uptime) - (t3Unix - t2Unix)
                            let clockOffsetSeconds = ((t2Unix - t1Unix) + (t3Unix - t4Unix)) / 2.0
                            let trueEpochAtT4 = t4Unix + clockOffsetSeconds

                            Task { @MainActor in
                                self.anchorUptime = t4Uptime
                                self.anchorAtomicEpoch = trueEpochAtT4
                                self.offsetMs = clockOffsetSeconds * 1000.0
                                self.roundTripMs = max(0, rttSeconds * 1000.0)
                                self.stratum = stratumVal
                                self.lastSyncedAt = Date()
                                self.syncStatus = "Locked • Stratum \(stratumVal)"
                            }
                        }
                    })
                case .failed(let err):
                    guard !hasCompleted else { return }
                    hasCompleted = true
                    timeoutItem.cancel()
                    connection.cancel()
                    Task { @MainActor in
                        self.syncStatus = "Failed: \(err.localizedDescription)"
                    }
                default:
                    break
                }
            }

            connection.start(queue: self.ntpQueue)
        }
    }

    nonisolated private static func parseNTPTimestamp(data: Data, offset: Int) -> TimeInterval {
        let ntpEpochDelta: Double = 2_208_988_800.0
        let seconds: UInt32 =
            (UInt32(data[offset]) << 24) |
            (UInt32(data[offset + 1]) << 16) |
            (UInt32(data[offset + 2]) << 8) |
            UInt32(data[offset + 3])
        let fraction: UInt32 =
            (UInt32(data[offset + 4]) << 24) |
            (UInt32(data[offset + 5]) << 16) |
            (UInt32(data[offset + 6]) << 8) |
            UInt32(data[offset + 7])

        return Double(seconds) - ntpEpochDelta + (Double(fraction) / 4_294_967_296.0)
    }
}

// MARK: - 2. Power & Private PMU Telemetry Manager (Option B + Wattage Sparkline)

struct ThermalSensorReading: Identifiable {
    let id: String
    let name: String
    let celsius: Double
}

@MainActor
final class PowerTelemetryManager: ObservableObject {
    @Published var batteryLevelPercent: Int = 0
    @Published var batteryStateText: String = "Unknown"
    @Published var isLowPowerMode: Bool = false
    @Published var thermalState: ProcessInfo.ThermalState = .nominal

    @Published var ioKitStatus: String = "Probing IOKit..."
    @Published var hasDirectIOKitData: Bool = false
    @Published var batteryVoltageV: Double? = nil
    @Published var batteryAmperageMA: Double? = nil
    @Published var batteryNetWatts: Double? = nil
    @Published var batteryTempC: Double? = nil
    @Published var cycleCount: Int? = nil
    @Published var designCapacityMAh: Int? = nil
    @Published var nominalMaxCapacityMAh: Int? = nil
    @Published var adapterWatts: Double? = nil
    @Published var adapterVoltageV: Double? = nil
    @Published var adapterCurrentA: Double? = nil
    @Published var adapterDescription: String? = nil

    @Published var hidStatus: String = "Probing IOHID..."
    @Published var thermalSensors: [ThermalSensorReading] = []

    @Published var estimatedPublicWatts: Double? = nil
    @Published var stepElapsedSeconds: TimeInterval = 0
    @Published var stepPowerCeilingW: Double? = nil
    @Published var estimatedHoursRemaining: Double? = nil
    @Published var deviceModelName: String = "iPhone"
    @Published var deviceBatteryWh: Double = 12.70
    @Published var osVersionLabel: String = "iOS \(UIDevice.current.systemVersion)"
    @Published var wattageHistory: [Double] = []
    @Published var isActive: Bool = true

    private var pollTimer: Timer?
    private var lastObservedLevel: Float = -1
    private var lastLevelChangeDate: Date? = nil
    private var lastBatteryState: UIDevice.BatteryState = .unknown

    private typealias IOServiceMatchingFn = @convention(c) (UnsafePointer<CChar>) -> CFMutableDictionary?
    private typealias IOServiceGetMatchingServiceFn = @convention(c) (mach_port_t, CFDictionary?) -> UInt32
    private typealias IORegistryEntryCreateCFPropertiesFn = @convention(c) (
        UInt32,
        UnsafeMutablePointer<Unmanaged<CFMutableDictionary>?>,
        CFAllocator?,
        UInt32
    ) -> kern_return_t
    private typealias IOObjectReleaseFn = @convention(c) (UInt32) -> kern_return_t

    private typealias IOHIDEventSystemClientCreateFn = @convention(c) (CFAllocator?) -> Unmanaged<CFTypeRef>?
    private typealias IOHIDEventSystemClientSetMatchingFn = @convention(c) (CFTypeRef, CFDictionary) -> Void
    private typealias IOHIDEventSystemClientCopyServicesFn = @convention(c) (CFTypeRef) -> Unmanaged<CFArray>?
    private typealias IOHIDServiceClientCopyPropertyFn = @convention(c) (CFTypeRef, CFString) -> Unmanaged<CFTypeRef>?
    private typealias IOHIDServiceClientCopyEventFn = @convention(c) (CFTypeRef, Int64, Int32, Int64) -> Unmanaged<CFTypeRef>?
    private typealias IOHIDEventGetFloatValueFn = @convention(c) (CFTypeRef, UInt32) -> Double

    private nonisolated(unsafe) let ioKitHandle: UnsafeMutableRawPointer?

    init() {
        UIDevice.current.isBatteryMonitoringEnabled = true
        let spec = Self.detectHardwareBatterySpec()
        deviceModelName = spec.name
        deviceBatteryWh = spec.wattHours
        ioKitHandle = dlopen("/System/Library/Frameworks/IOKit.framework/IOKit", RTLD_NOW)
        start()
    }

    deinit {
        if let handle = ioKitHandle {
            dlclose(handle)
        }
    }

    /// Maps hardware machine identifier to exact rated battery Watt-hours for accurate iOS 18 delta estimation.
    nonisolated private static func detectHardwareBatterySpec() -> (name: String, wattHours: Double) {
        var sysinfo = utsname()
        uname(&sysinfo)
        let id = Mirror(reflecting: sysinfo.machine).children.reduce(into: "") { acc, elem in
            if let value = elem.value as? Int8, value != 0 {
                acc.append(String(UnicodeScalar(UInt8(value))))
            }
        }
        switch id {
        case "iPhone16,1": return ("iPhone 15 Pro", 12.70)
        case "iPhone16,2": return ("iPhone 15 Pro Max", 17.32)
        case "iPhone15,4": return ("iPhone 15", 12.98)
        case "iPhone15,5": return ("iPhone 15 Plus", 16.95)
        case "iPhone17,1": return ("iPhone 16 Pro", 13.94)
        case "iPhone17,2": return ("iPhone 16 Pro Max", 18.17)
        case "iPhone17,3": return ("iPhone 16", 13.84)
        case "iPhone17,4": return ("iPhone 16 Plus", 18.11)
        default:           return (UIDevice.current.model, 12.70)
        }
    }

    func start() {
        isActive = true
        pollNow()
        pollTimer?.invalidate()
        pollTimer = Timer.scheduledTimer(withTimeInterval: 1.5, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, self.isActive else { return }
                self.pollNow()
            }
        }
    }

    func stop() {
        isActive = false
        pollTimer?.invalidate()
        pollTimer = nil
    }

    func pollNow() {
        let level = UIDevice.current.batteryLevel
        let currentState = UIDevice.current.batteryState
        batteryLevelPercent = level >= 0 ? Int((level * 100.0).rounded()) : -1
        isLowPowerMode = ProcessInfo.processInfo.isLowPowerModeEnabled
        thermalState = ProcessInfo.processInfo.thermalState

        switch currentState {
        case .unplugged: batteryStateText = "Discharging"
        case .charging:  batteryStateText = "Charging"
        case .full:      batteryStateText = "Full"
        default:         batteryStateText = "Unknown"
        }

        // Reset estimator cleanly whenever charger is plugged in or unplugged
        if lastBatteryState != .unknown && currentState != lastBatteryState {
            lastObservedLevel = level
            lastLevelChangeDate = Date()
            stepElapsedSeconds = 0
            estimatedPublicWatts = nil
            stepPowerCeilingW = nil
            estimatedHoursRemaining = nil
        }
        lastBatteryState = currentState

        if level >= 0 {
            if lastObservedLevel < 0 {
                lastObservedLevel = level
                lastLevelChangeDate = Date()
                stepElapsedSeconds = 0
            } else if let prevDate = lastLevelChangeDate {
                let elapsed = Date().timeIntervalSince(prevDate)
                stepElapsedSeconds = elapsed

                if abs(level - lastObservedLevel) >= 0.009 {
                    let dtHours = elapsed / 3600.0
                    if dtHours > 0.0005 {
                        let deltaWh = Double(level - lastObservedLevel) * deviceBatteryWh
                        let watts = deltaWh / dtHours
                        estimatedPublicWatts = watts
                        stepPowerCeilingW = nil

                        if currentState == .charging && watts > 0.1 {
                            let remainingWh = Double(max(0, 1.0 - level)) * deviceBatteryWh
                            estimatedHoursRemaining = remainingWh / watts
                        } else if currentState == .unplugged && watts < -0.1 {
                            let remainingWh = Double(max(0, level)) * deviceBatteryWh
                            estimatedHoursRemaining = remainingWh / abs(watts)
                        } else {
                            estimatedHoursRemaining = nil
                        }
                    }
                    lastObservedLevel = level
                    lastLevelChangeDate = Date()
                    stepElapsedSeconds = 0
                } else if currentState != .full && elapsed >= 10.0 {
                    // iOS reports battery in 5% steps; compute live upper bound while waiting for next tick
                    let stepWh = 0.05 * deviceBatteryWh
                    stepPowerCeilingW = stepWh / (elapsed / 3600.0)
                }
            }
        }

        readPrivateIOKitBattery()
        readPrivateIOHIDThermals()

        if let sampleW = batteryNetWatts ?? estimatedPublicWatts {
            wattageHistory.append(sampleW)
            if wattageHistory.count > 60 { wattageHistory.removeFirst() }
        }
    }

    private func readPrivateIOKitBattery() {
        guard let handle = ioKitHandle else {
            ioKitStatus = "IOKit framework unavailable"
            hasDirectIOKitData = false
            return
        }

        guard
            let matchingSym = dlsym(handle, "IOServiceMatching"),
            let getServiceSym = dlsym(handle, "IOServiceGetMatchingService"),
            let createPropsSym = dlsym(handle, "IORegistryEntryCreateCFProperties"),
            let releaseSym = dlsym(handle, "IOObjectRelease")
        else {
            ioKitStatus = "IOKit symbols missing"
            hasDirectIOKitData = false
            return
        }

        let ioServiceMatching = unsafeBitCast(matchingSym, to: IOServiceMatchingFn.self)
        let ioServiceGetMatchingService = unsafeBitCast(getServiceSym, to: IOServiceGetMatchingServiceFn.self)
        let ioRegistryEntryCreateCFProperties = unsafeBitCast(createPropsSym, to: IORegistryEntryCreateCFPropertiesFn.self)
        let ioObjectRelease = unsafeBitCast(releaseSym, to: IOObjectReleaseFn.self)

        let serviceNames = ["AppleSmartBattery", "IOPMPowerSource"]
        var service: UInt32 = 0
        var matchedName = ""

        for name in serviceNames {
            if let matchingDict = name.withCString({ ioServiceMatching($0) }) {
                let found = ioServiceGetMatchingService(0, matchingDict)
                if found != 0 {
                    service = found
                    matchedName = name
                    break
                }
            }
        }

        guard service != 0 else {
            hasDirectIOKitData = false
            ioKitStatus = "\(osVersionLabel) Sandbox • 5%-Step Estimator (\(String(format: "%.2f Wh", deviceBatteryWh)))"
            return
        }
        defer { _ = ioObjectRelease(service) }

        var propsUnmanaged: Unmanaged<CFMutableDictionary>?
        let kr = ioRegistryEntryCreateCFProperties(service, &propsUnmanaged, kCFAllocatorDefault, 0)
        guard kr == KERN_SUCCESS, let props = propsUnmanaged?.takeRetainedValue() as? [String: Any] else {
            hasDirectIOKitData = false
            ioKitStatus = "IOKit denied (kern \(kr)) • Using Fallback"
            return
        }

        hasDirectIOKitData = true
        ioKitStatus = "Live Hardware PMU (\(matchedName))"

        if let mv = props["Voltage"] as? Double {
            batteryVoltageV = mv / 1000.0
        } else if let mv = props["Voltage"] as? Int {
            batteryVoltageV = Double(mv) / 1000.0
        }

        let rawAmps = (props["InstantAmperage"] as? Int) ?? (props["Amperage"] as? Int)
        if let rawAmps {
            batteryAmperageMA = Double(rawAmps)
            if let v = batteryVoltageV {
                batteryNetWatts = v * (Double(rawAmps) / 1000.0)
            }
        }

        if let rawTemp = props["Temperature"] as? Int {
            batteryTempC = Double(rawTemp) / 100.0
        }

        cycleCount = props["CycleCount"] as? Int
        designCapacityMAh = props["DesignCapacity"] as? Int
        nominalMaxCapacityMAh = (props["NominalChargeCapacity"] as? Int) ?? (props["AppleRawMaxCapacity"] as? Int)

        if let adapter = props["AdapterDetails"] as? [String: Any] {
            if let w = adapter["Watts"] as? Double { adapterWatts = w }
            else if let w = adapter["Watts"] as? Int { adapterWatts = Double(w) }
            if let av = adapter["AdapterVoltage"] as? Int { adapterVoltageV = Double(av) / 1000.0 }
            if let ac = adapter["Current"] as? Int { adapterCurrentA = Double(ac) / 1000.0 }
            adapterDescription = adapter["Description"] as? String ?? adapter["Name"] as? String
        } else {
            adapterWatts = nil
            adapterVoltageV = nil
            adapterCurrentA = nil
            adapterDescription = nil
        }
    }

    private func readPrivateIOHIDThermals() {
        guard let handle = ioKitHandle else {
            hidStatus = "IOKit unavailable"
            return
        }

        guard
            let createSym = dlsym(handle, "IOHIDEventSystemClientCreate"),
            let setMatchSym = dlsym(handle, "IOHIDEventSystemClientSetMatching"),
            let copyServicesSym = dlsym(handle, "IOHIDEventSystemClientCopyServices"),
            let copyPropSym = dlsym(handle, "IOHIDServiceClientCopyProperty"),
            let copyEventSym = dlsym(handle, "IOHIDServiceClientCopyEvent"),
            let getFloatSym = dlsym(handle, "IOHIDEventGetFloatValue")
        else {
            hidStatus = "IOHID unavailable"
            return
        }

        let createClient = unsafeBitCast(createSym, to: IOHIDEventSystemClientCreateFn.self)
        let setMatching = unsafeBitCast(setMatchSym, to: IOHIDEventSystemClientSetMatchingFn.self)
        let copyServices = unsafeBitCast(copyServicesSym, to: IOHIDEventSystemClientCopyServicesFn.self)
        let copyProperty = unsafeBitCast(copyPropSym, to: IOHIDServiceClientCopyPropertyFn.self)
        let copyEvent = unsafeBitCast(copyEventSym, to: IOHIDServiceClientCopyEventFn.self)
        let getFloatValue = unsafeBitCast(getFloatSym, to: IOHIDEventGetFloatValueFn.self)

        guard let client = createClient(kCFAllocatorDefault)?.takeRetainedValue() else {
            hidStatus = "ProcessInfo Thermal Tier"
            return
        }

        let matching: [String: Any] = ["PrimaryUsagePage": 0xff00, "PrimaryUsage": 5]
        setMatching(client, matching as CFDictionary)

        guard let servicesArray = copyServices(client)?.takeRetainedValue() as? [AnyObject], !servicesArray.isEmpty else {
            hidStatus = "ProcessInfo Thermal Tier"
            thermalSensors = []
            return
        }

        let kIOHIDEventTypeTemperature: Int64 = 15
        let kIOHIDEventFieldTemperatureLevel: UInt32 = 15 << 16

        var readings: [ThermalSensorReading] = []
        for (idx, serviceObj) in servicesArray.enumerated() {
            let serviceRef = serviceObj as CFTypeRef
            let nameProp = copyProperty(serviceRef, "Product" as CFString)?.takeRetainedValue() as? String
            let name = nameProp ?? "PMU Probe #\(idx + 1)"

            if let event = copyEvent(serviceRef, kIOHIDEventTypeTemperature, 0, 0)?.takeRetainedValue() {
                let tempC = getFloatValue(event, kIOHIDEventFieldTemperatureLevel)
                if tempC > -40 && tempC < 130 {
                    readings.append(ThermalSensorReading(id: "\(name)-\(idx)", name: name, celsius: tempC))
                }
            }
        }

        thermalSensors = readings.sorted { $0.celsius > $1.celsius }
        hidStatus = readings.isEmpty ? "ProcessInfo Thermal Tier" : "Live (\(readings.count) PMU probes)"
    }
}

// MARK: - 3. Precision Dual-Frequency GNSS, Compass & Solar Astronomy Manager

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
    @Published var isActive: Bool = true

    private let manager = CLLocationManager()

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

    /// Computes live Solar Azimuth & Elevation from GPS + Atomic Date using NOAA orbital equations.
    nonisolated static func computeSolarPosition(latDeg: Double, lonDeg: Double, date: Date) -> SolarPosition {
        let jd: Double = (date.timeIntervalSince1970 / 86400.0) + 2440587.5
        let n: Double = jd - 2451545.0
        let degToRad: Double = .pi / 180.0
        let radToDeg: Double = 180.0 / .pi

        let meanLong: Double = (280.460 + 0.9856474 * n).truncatingRemainder(dividingBy: 360.0)
        let gDeg: Double = (357.528 + 0.9856003 * n).truncatingRemainder(dividingBy: 360.0)
        let gRad: Double = gDeg * degToRad

        let term1: Double = 1.915 * Darwin.sin(gRad)
        let term2: Double = 0.020 * Darwin.sin(2.0 * gRad)
        let eclipticLongRad: Double = (meanLong + term1 + term2) * degToRad
        let obliquityRad: Double = (23.439 - 0.0000004 * n) * degToRad

        let sinEcl: Double = Darwin.sin(eclipticLongRad)
        let cosEcl: Double = Darwin.cos(eclipticLongRad)
        let sinObl: Double = Darwin.sin(obliquityRad)
        let cosObl: Double = Darwin.cos(obliquityRad)

        let sinDecClamped: Double = Swift.min(Swift.max(sinObl * sinEcl, -1.0), 1.0)
        let decRad: Double = Darwin.asin(sinDecClamped)

        let raRad: Double = Darwin.atan2(cosObl * sinEcl, cosEcl)
        let raDeg: Double = (raRad * radToDeg).truncatingRemainder(dividingBy: 360.0)

        let gmstDeg: Double = (280.46061837 + 360.98564736629 * n).truncatingRemainder(dividingBy: 360.0)
        let lmstDeg: Double = gmstDeg + lonDeg
        var haDeg: Double = (lmstDeg - raDeg).truncatingRemainder(dividingBy: 360.0)
        if haDeg < -180.0 { haDeg += 360.0 }
        if haDeg > 180.0 { haDeg -= 360.0 }

        let latRad: Double = latDeg * degToRad
        let haRad: Double = haDeg * degToRad

        let sinLat: Double = Darwin.sin(latRad)
        let cosLat: Double = Darwin.cos(latRad)
        let sinDec: Double = Darwin.sin(decRad)
        let cosDec: Double = Darwin.cos(decRad)
        let cosHa: Double = Darwin.cos(haRad)

        let sinAltRaw: Double = (sinLat * sinDec) + (cosLat * cosDec * cosHa)
        let altRad: Double = Darwin.asin(Swift.min(Swift.max(sinAltRaw, -1.0), 1.0))

        let cosAlt: Double = Darwin.cos(altRad)
        let denom: Double = Swift.max(cosLat * cosAlt, 1e-6)
        let cosAzRaw: Double = (sinDec - sinLat * Darwin.sin(altRad)) / denom
        var azDeg: Double = Darwin.acos(Swift.min(Swift.max(cosAzRaw, -1.0), 1.0)) * radToDeg
        if Darwin.sin(haRad) > 0.0 { azDeg = 360.0 - azDeg }

        return SolarPosition(azimuthDeg: azDeg, elevationDeg: altRad * radToDeg)
    }

    nonisolated func locationManagerDidChangeAuthorization(_ manager: CLLocationManager) {
        let status = manager.authorizationStatus
        Task { @MainActor in
            self.authorizationStatus = status
            if self.isActive && (status == .authorizedWhenInUse || status == .authorizedAlways) {
                self.manager.startUpdatingLocation()
                if CLLocationManager.headingAvailable() {
                    self.manager.startUpdatingHeading()
                }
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
        let sun = Self.computeSolarPosition(latDeg: lat, lonDeg: lon, date: Date())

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
        }
    }

    nonisolated func locationManager(_ manager: CLLocationManager, didUpdateHeading newHeading: CLHeading) {
        let trueH = newHeading.trueHeading >= 0 ? newHeading.trueHeading : nil
        let magH = newHeading.magneticHeading
        let acc = newHeading.headingAccuracy

        Task { @MainActor in
            self.trueHeadingDeg = trueH
            self.magneticHeadingDeg = magH
            self.headingAccuracyDeg = acc
        }
    }
}

// MARK: - 4. Optical & Depth Hub (LiDAR Bitmap + 4-Lens Lux + Dual MultiCam + TrueDepth Face)

enum OpticalMode: String, CaseIterable, Identifiable {
    case lidarBitmap = "LiDAR"
    case fourLensSweep = "4-Lens Lux"
    case dualLive = "Dual Live"
    case trueDepthFace = "TrueDepth"
    case off = "Off"

    var id: String { rawValue }
}

struct CameraPhotometerReading: Identifiable {
    let id: String
    let label: String
    let positionLabel: String
    let lux: Double
    let ev100: Double
    let iso: Float
    let shutterSeconds: Double
    let aperture: Float
    let kelvin: Float
    let focusPosition: Float
    let updatedAt: Date
}

struct BlendshapeMetric: Identifiable {
    let id: String
    let label: String
    let value: Float
}

private final class DepthRenderThrottle: @unchecked Sendable {
    private nonisolated let lock = NSLock()
    private nonisolated(unsafe) var lastRenderTime: TimeInterval = 0

    nonisolated init() {}

    nonisolated func shouldRender(minInterval: TimeInterval) -> Bool {
        let now = CACurrentMediaTime()
        lock.lock()
        defer { lock.unlock() }
        if (now - lastRenderTime) >= minInterval {
            lastRenderTime = now
            return true
        }
        return false
    }
}

@MainActor
final class OpticalDepthManager: NSObject, ObservableObject, ARSessionDelegate, AVCaptureVideoDataOutputSampleBufferDelegate {
    @Published var mode: OpticalMode = .lidarBitmap
    @Published var statusMessage: String = "Initializing..."

    // LiDAR Depth Bitmap outputs
    @Published var depthHeatmapImage: UIImage? = nil
    @Published var centerDistanceM: Float? = nil
    @Published var minDistanceM: Float? = nil
    @Published var maxDistanceM: Float? = nil
    @Published var depthResolution: String = "--"
    @Published var arAmbientLumens: Double? = nil
    @Published var arColorTempKelvin: Double? = nil

    // TrueDepth Front Face Telemetry
    @Published var faceTracked: Bool = false
    @Published var eyeToScreenMM: Float? = nil
    @Published var gazeVector: SIMD3<Float> = .zero
    @Published var topBlendshapes: [BlendshapeMetric] = []

    // Per-Camera Light Intensity (Lux) outputs
    @Published var lensReadings: [String: CameraPhotometerReading] = [:]
    @Published var activeSweepLensName: String = "--"

    private var arSession: ARSession?
    private var captureSession: AVCaptureSession?
    private var activeCaptureDevices: [(id: String, label: String, posLabel: String, device: AVCaptureDevice)] = []

    private let cameraQueue = DispatchQueue(label: "com.sensorhub.optical", qos: .userInitiated)
    private nonisolated let depthThrottle = DepthRenderThrottle()
    private var sweepTimer: Timer?
    private var sampleTimer: Timer?
    private var sweepIndex: Int = 0

    private struct LensSpec {
        let id: String
        let label: String
        let posLabel: String
        let type: AVCaptureDevice.DeviceType
        let position: AVCaptureDevice.Position
    }

    private let allLenses: [LensSpec] = [
        LensSpec(id: "back-wide",  label: "Main (24mm)",       posLabel: "Rear",  type: .builtInWideAngleCamera, position: .back),
        LensSpec(id: "back-ultra", label: "Ultra Wide (13mm)", posLabel: "Rear",  type: .builtInUltraWideCamera, position: .back),
        LensSpec(id: "back-tele",  label: "Telephoto (77mm)",  posLabel: "Rear",  type: .builtInTelephotoCamera, position: .back),
        LensSpec(id: "front-true", label: "TrueDepth Front",   posLabel: "Front", type: .builtInWideAngleCamera, position: .front)
    ]

    override init() {
        super.init()
        setMode(.lidarBitmap)
    }

    func setMode(_ newMode: OpticalMode) {
        mode = newMode
        stopAllHardware()

        guard newMode != .off else {
            statusMessage = "Optical sensors paused (Low Power)"
            return
        }

        switch AVCaptureDevice.authorizationStatus(for: .video) {
        case .authorized:
            launchMode(newMode)
        case .notDetermined:
            statusMessage = "Requesting Camera Permission..."
            AVCaptureDevice.requestAccess(for: .video) { granted in
                Task { @MainActor in
                    if granted {
                        self.launchMode(newMode)
                    } else {
                        self.statusMessage = "Camera Permission Denied"
                    }
                }
            }
        default:
            statusMessage = "Enable Camera access in Settings"
        }
    }

    private func launchMode(_ target: OpticalMode) {
        switch target {
        case .lidarBitmap:   startLiDAR()
        case .fourLensSweep: startFourLensSweep()
        case .dualLive:      startDualLiveMultiCam()
        case .trueDepthFace: startTrueDepthFace()
        case .off:           break
        }
    }

    func stopAllHardware() {
        sweepTimer?.invalidate()
        sweepTimer = nil
        sampleTimer?.invalidate()
        sampleTimer = nil

        arSession?.pause()
        arSession = nil
        faceTracked = false

        let sessionToStop = captureSession
        captureSession = nil
        activeCaptureDevices = []

        if let sessionToStop {
            cameraQueue.async {
                if sessionToStop.isRunning {
                    sessionToStop.stopRunning()
                }
            }
        }
    }

    private func startLiDAR() {
        guard ARWorldTrackingConfiguration.isSupported else {
            statusMessage = "ARKit not supported on this device"
            return
        }
        guard ARWorldTrackingConfiguration.supportsFrameSemantics(.sceneDepth) else {
            statusMessage = "LiDAR Scanner unavailable on this model"
            return
        }

        let session = ARSession()
        session.delegate = self
        let config = ARWorldTrackingConfiguration()
        config.frameSemantics = ARWorldTrackingConfiguration.supportsFrameSemantics(.smoothedSceneDepth)
            ? .smoothedSceneDepth
            : .sceneDepth
        config.isLightEstimationEnabled = true

        arSession = session
        session.run(config, options: [.resetTracking, .removeExistingAnchors])
        statusMessage = "LiDAR Live • Float32 Depth Map"
    }

    private func startTrueDepthFace() {
        guard ARFaceTrackingConfiguration.isSupported else {
            statusMessage = "TrueDepth Face Tracking unavailable"
            return
        }

        let session = ARSession()
        session.delegate = self
        let config = ARFaceTrackingConfiguration()
        config.isLightEstimationEnabled = true

        arSession = session
        session.run(config, options: [.resetTracking, .removeExistingAnchors])
        statusMessage = "TrueDepth IR Face & Eye Distance Live"
    }

    nonisolated func session(_ session: ARSession, didUpdate frame: ARFrame) {
        guard depthThrottle.shouldRender(minInterval: 1.0 / 15.0) else { return }

        let lumens = frame.lightEstimate.map { Double($0.ambientIntensity) }
        let kelvin = frame.lightEstimate.map { Double($0.ambientColorTemperature) }

        // Check TrueDepth Face Anchor first
        if let faceAnchor = frame.anchors.compactMap({ $0 as? ARFaceAnchor }).first {
            let camPos = simd_make_float3(frame.camera.transform.columns.3)
            let facePos = simd_make_float3(faceAnchor.transform.columns.3)
            let distMM = simd_distance(camPos, facePos) * 1000.0
            let gaze = faceAnchor.lookAtPoint

            let trackedShapes: [(ARFaceAnchor.BlendShapeLocation, String)] = [
                (.eyeBlinkLeft, "Left Blink"),
                (.eyeBlinkRight, "Right Blink"),
                (.jawOpen, "Jaw Open"),
                (.mouthSmileLeft, "Smile"),
                (.browInnerUp, "Brow Raise"),
                (.eyeSquintLeft, "Eye Squint")
            ]
            let metrics: [BlendshapeMetric] = trackedShapes.map { loc, title in
                BlendshapeMetric(
                    id: loc.rawValue,
                    label: title,
                    value: faceAnchor.blendShapes[loc]?.floatValue ?? 0
                )
            }

            Task { @MainActor in
                self.arAmbientLumens = lumens
                self.arColorTempKelvin = kelvin
                self.faceTracked = faceAnchor.isTracked
                self.eyeToScreenMM = distMM
                self.gazeVector = gaze
                self.topBlendshapes = metrics
            }
            return
        }

        // Otherwise process LiDAR depth map
        guard let depthData = frame.smoothedSceneDepth ?? frame.sceneDepth else {
            Task { @MainActor in
                self.arAmbientLumens = lumens
                self.arColorTempKelvin = kelvin
            }
            return
        }

        let rendered = Self.renderDepthBitmap(from: depthData.depthMap)
        Task { @MainActor in
            self.arAmbientLumens = lumens
            self.arColorTempKelvin = kelvin
            if let rendered {
                self.depthHeatmapImage = rendered.image
                self.centerDistanceM = rendered.centerM
                self.minDistanceM = rendered.minM
                self.maxDistanceM = rendered.maxM
                self.depthResolution = "\(rendered.width) × \(rendered.height)"
            }
        }
    }

    private struct DepthRenderResult {
        let image: UIImage
        let centerM: Float
        let minM: Float
        let maxM: Float
        let width: Int
        let height: Int
    }

    nonisolated private static func renderDepthBitmap(from pixelBuffer: CVPixelBuffer) -> DepthRenderResult? {
        CVPixelBufferLockBaseAddress(pixelBuffer, .readOnly)
        defer { CVPixelBufferUnlockBaseAddress(pixelBuffer, .readOnly) }

        guard let baseAddress = CVPixelBufferGetBaseAddress(pixelBuffer) else { return nil }
        let width = CVPixelBufferGetWidth(pixelBuffer)
        let height = CVPixelBufferGetHeight(pixelBuffer)
        let bytesPerRow = CVPixelBufferGetBytesPerRow(pixelBuffer)
        let floatsPerRow = bytesPerRow / MemoryLayout<Float32>.stride
        let floatPtr = baseAddress.assumingMemoryBound(to: Float32.self)

        var rgba = [UInt8](repeating: 255, count: width * height * 4)
        var minD: Float = 999.0
        var maxD: Float = 0.0

        let centerIdx = (height / 2) * floatsPerRow + (width / 2)
        let centerD = floatPtr[centerIdx]

        let minRange: Float = 0.25
        let maxRange: Float = 5.0

        for y in 0..<height {
            let rowOffset = y * floatsPerRow
            let outRowOffset = y * width * 4
            for x in 0..<width {
                let d = floatPtr[rowOffset + x]
                let outIdx = outRowOffset + x * 4

                if d.isNaN || d.isInfinite || d <= 0.01 {
                    rgba[outIdx] = 12; rgba[outIdx + 1] = 14; rgba[outIdx + 2] = 20; rgba[outIdx + 3] = 255
                    continue
                }

                if d < minD { minD = d }
                if d > maxD { maxD = d }

                let norm = 1.0 - min(max((d - minRange) / (maxRange - minRange), 0.0), 1.0)
                let (r, g, b) = turboColormap(norm)
                rgba[outIdx] = r; rgba[outIdx + 1] = g; rgba[outIdx + 2] = b; rgba[outIdx + 3] = 255
            }
        }

        let colorSpace = CGColorSpaceCreateDeviceRGB()
        guard let provider = CGDataProvider(data: Data(rgba) as CFData),
              let cgImage = CGImage(
                width: width,
                height: height,
                bitsPerComponent: 8,
                bitsPerPixel: 32,
                bytesPerRow: width * 4,
                space: colorSpace,
                bitmapInfo: CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue),
                provider: provider,
                decode: nil,
                shouldInterpolate: true,
                intent: .defaultIntent
              )
        else { return nil }

        let uiImage = UIImage(cgImage: cgImage, scale: 1.0, orientation: .right)
        return DepthRenderResult(
            image: uiImage,
            centerM: centerD.isFinite ? centerD : 0,
            minM: minD < 900 ? minD : 0,
            maxM: maxD,
            width: width,
            height: height
        )
    }

    nonisolated private static func turboColormap(_ t: Float) -> (UInt8, UInt8, UInt8) {
        let x = min(max(t, 0.0), 1.0)
        let r: Float; let g: Float; let b: Float
        if x < 0.25 {
            let k = x / 0.25
            r = 0.08 + 0.05 * k; g = 0.06 + 0.38 * k; b = 0.25 + 0.60 * k
        } else if x < 0.50 {
            let k = (x - 0.25) / 0.25
            r = 0.13 + 0.12 * k; g = 0.44 + 0.46 * k; b = 0.85 - 0.35 * k
        } else if x < 0.75 {
            let k = (x - 0.50) / 0.25
            r = 0.25 + 0.72 * k; g = 0.90 - 0.12 * k; b = 0.50 - 0.45 * k
        } else {
            let k = (x - 0.75) / 0.25
            r = 0.97 + 0.03 * k; g = 0.78 - 0.56 * k; b = 0.05 + 0.15 * k
        }
        return (
            UInt8(min(max(r * 255.0, 0), 255)),
            UInt8(min(max(g * 255.0, 0), 255)),
            UInt8(min(max(b * 255.0, 0), 255))
        )
    }

    private func startFourLensSweep() {
        sweepIndex = 0
        statusMessage = "Sweeping all 4 lenses for Lux..."
        activateSweepLens(at: sweepIndex)

        sampleTimer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in self?.sampleActiveCameraDevices() }
        }

        sweepTimer = Timer.scheduledTimer(withTimeInterval: 1.8, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, self.mode == .fourLensSweep else { return }
                self.sweepIndex = (self.sweepIndex + 1) % self.allLenses.count
                self.activateSweepLens(at: self.sweepIndex)
            }
        }
    }

    private func activateSweepLens(at index: Int) {
        let spec = allLenses[index]
        guard let device = AVCaptureDevice.default(spec.type, for: .video, position: spec.position) else { return }
        activeSweepLensName = spec.label
        let oldSession = captureSession

        cameraQueue.async { [weak self] in
            guard let self else { return }
            oldSession?.stopRunning()

            let session = AVCaptureSession()
            session.beginConfiguration()
            session.sessionPreset = .low

            do {
                let input = try AVCaptureDeviceInput(device: device)
                if session.canAddInput(input) { session.addInput(input) }
                let output = AVCaptureVideoDataOutput()
                output.setSampleBufferDelegate(self, queue: self.cameraQueue)
                if session.canAddOutput(output) { session.addOutput(output) }
                session.commitConfiguration()
                session.startRunning()

                Task { @MainActor in
                    guard self.mode == .fourLensSweep else {
                        self.cameraQueue.async { session.stopRunning() }
                        return
                    }
                    self.captureSession = session
                    self.activeCaptureDevices = [(spec.id, spec.label, spec.posLabel, device)]
                }
            } catch {
                session.commitConfiguration()
                Task { @MainActor in self.statusMessage = "Camera error: \(error.localizedDescription)" }
            }
        }
    }

    private func startDualLiveMultiCam() {
        guard AVCaptureMultiCamSession.isMultiCamSupported else {
            statusMessage = "MultiCam unsupported — use 4-Lens Lux"
            return
        }
        guard
            let backDevice = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
            let frontDevice = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front)
        else {
            statusMessage = "Front/Rear cameras unavailable"
            return
        }

        statusMessage = "MultiCam Live • Rear + Front"
        activeSweepLensName = "Dual Simultaneous"

        cameraQueue.async { [weak self] in
            guard let self else { return }
            let multiSession = AVCaptureMultiCamSession()
            multiSession.beginConfiguration()

            do {
                let backInput = try AVCaptureDeviceInput(device: backDevice)
                let frontInput = try AVCaptureDeviceInput(device: frontDevice)
                guard multiSession.canAddInput(backInput), multiSession.canAddInput(frontInput) else {
                    multiSession.commitConfiguration()
                    Task { @MainActor in self.statusMessage = "MultiCam input limit reached" }
                    return
                }
                multiSession.addInputWithNoConnections(backInput)
                multiSession.addInputWithNoConnections(frontInput)

                let backOut = AVCaptureVideoDataOutput()
                let frontOut = AVCaptureVideoDataOutput()
                backOut.setSampleBufferDelegate(self, queue: self.cameraQueue)
                frontOut.setSampleBufferDelegate(self, queue: self.cameraQueue)
                if multiSession.canAddOutput(backOut) { multiSession.addOutputWithNoConnections(backOut) }
                if multiSession.canAddOutput(frontOut) { multiSession.addOutputWithNoConnections(frontOut) }

                if let backPort = backInput.ports(for: .video, sourceDeviceType: backDevice.deviceType, sourceDevicePosition: .back).first {
                    let conn = AVCaptureConnection(inputPorts: [backPort], output: backOut)
                    if multiSession.canAddConnection(conn) { multiSession.addConnection(conn) }
                }
                if let frontPort = frontInput.ports(for: .video, sourceDeviceType: frontDevice.deviceType, sourceDevicePosition: .front).first {
                    let conn = AVCaptureConnection(inputPorts: [frontPort], output: frontOut)
                    if multiSession.canAddConnection(conn) { multiSession.addConnection(conn) }
                }

                multiSession.commitConfiguration()
                multiSession.startRunning()

                Task { @MainActor in
                    guard self.mode == .dualLive else {
                        self.cameraQueue.async { multiSession.stopRunning() }
                        return
                    }
                    self.captureSession = multiSession
                    self.activeCaptureDevices = [
                        ("back-wide", "Main (24mm)", "Rear", backDevice),
                        ("front-true", "TrueDepth Front", "Front", frontDevice)
                    ]
                    self.sampleTimer = Timer.scheduledTimer(withTimeInterval: 0.2, repeats: true) { [weak self] _ in
                        Task { @MainActor [weak self] in self?.sampleActiveCameraDevices() }
                    }
                }
            } catch {
                multiSession.commitConfiguration()
                Task { @MainActor in self.statusMessage = "MultiCam failed: \(error.localizedDescription)" }
            }
        }
    }

    private func sampleActiveCameraDevices() {
        for item in activeCaptureDevices {
            let dev = item.device
            let aperture = Double(dev.lensAperture)
            let duration = CMTimeGetSeconds(dev.exposureDuration)
            let iso = Double(dev.iso)
            let offset = Double(dev.exposureTargetOffset)

            guard aperture > 0, duration > 0, duration.isFinite, iso > 0 else { continue }

            let ev100 = log2((aperture * aperture) / duration) - log2(iso / 100.0) + offset
            let lux = max(0, 2.5 * pow(2.0, ev100))

            let rawGains = dev.deviceWhiteBalanceGains
            let maxGain = max(1.0, dev.maxWhiteBalanceGain)
            let safeGains = AVCaptureDevice.WhiteBalanceGains(
                redGain: min(max(rawGains.redGain, 1.0), maxGain),
                greenGain: min(max(rawGains.greenGain, 1.0), maxGain),
                blueGain: min(max(rawGains.blueGain, 1.0), maxGain)
            )
            let tempTint = dev.temperatureAndTintValues(for: safeGains)

            lensReadings[item.id] = CameraPhotometerReading(
                id: item.id,
                label: item.label,
                positionLabel: item.posLabel,
                lux: lux,
                ev100: ev100,
                iso: dev.iso,
                shutterSeconds: duration,
                aperture: dev.lensAperture,
                kelvin: tempTint.temperature,
                focusPosition: dev.lensPosition,
                updatedAt: Date()
            )
        }
    }

    nonisolated func captureOutput(
        _ output: AVCaptureOutput,
        didOutput sampleBuffer: CMSampleBuffer,
        from connection: AVCaptureConnection
    ) {}
}

// MARK: - 5. Motion, IMU Seismograph, Magnetometer EMF & Barometer Manager

@MainActor
final class MotionSensorManager: ObservableObject {
    @Published var isActive: Bool = true

    @Published var accelX: Double = 0
    @Published var accelY: Double = 0
    @Published var accelZ: Double = 0
    @Published var userVibrationG: Double = 0
    @Published var totalG: Double = 1.0

    @Published var gyroX: Double = 0
    @Published var gyroY: Double = 0
    @Published var gyroZ: Double = 0

    @Published var rollDeg: Double = 0
    @Published var pitchDeg: Double = 0
    @Published var yawDeg: Double = 0

    @Published var magX: Double = 0
    @Published var magY: Double = 0
    @Published var magZ: Double = 0
    @Published var magMagnitudeUT: Double = 0

    @Published var pressureKPa: Double? = nil
    @Published var relativeAltitudeM: Double? = nil
    @Published var absoluteAltitudeM: Double? = nil

    @Published var steps: Int = 0
    @Published var distanceM: Double = 0
    @Published var floorsAscended: Int = 0

    // Rolling Sparkline Buffers (Oscilloscope History)
    @Published var seismographHistory: [Double] = Array(repeating: 0, count: 60)
    @Published var magHistory: [Double] = Array(repeating: 0, count: 60)
    @Published var pressureHistory: [Double] = []

    private let motionManager = CMMotionManager()
    private let altimeter = CMAltimeter()
    private let pedometer = CMPedometer()
    private let motionQueue = OperationQueue()

    init() {
        motionQueue.maxConcurrentOperationCount = 1
        motionQueue.qualityOfService = .userInitiated
        start()
    }

    func start() {
        isActive = true

        if motionManager.isDeviceMotionAvailable {
            motionManager.deviceMotionUpdateInterval = 1.0 / 20.0
            motionManager.startDeviceMotionUpdates(using: .xMagneticNorthZVertical, to: motionQueue) { [weak self] data, _ in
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
                    self.magX = mx; self.magY = my; self.magZ = mz; self.magMagnitudeUT = mMag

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
                let kpa = data.pressure.doubleValue
                let relM = data.relativeAltitude.doubleValue
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    self.pressureKPa = kpa
                    self.relativeAltitudeM = relM
                    self.pressureHistory.append(kpa * 10.0)
                    if self.pressureHistory.count > 60 { self.pressureHistory.removeFirst() }
                }
            }
        }

        if CMAltimeter.isAbsoluteAltitudeAvailable() {
            altimeter.startAbsoluteAltitudeUpdates(to: motionQueue) { [weak self] data, _ in
                guard let data else { return }
                let absM = data.altitude
                Task { @MainActor [weak self] in self?.absoluteAltitudeM = absM }
            }
        }

        if CMPedometer.isStepCountingAvailable() {
            pedometer.startUpdates(from: Date()) { [weak self] data, _ in
                guard let data else { return }
                let s = data.numberOfSteps.intValue
                let d = data.distance?.doubleValue ?? 0
                let f = data.floorsAscended?.intValue ?? 0
                Task { @MainActor [weak self] in
                    self?.steps = s; self?.distanceM = d; self?.floorsAscended = f
                }
            }
        }
    }

    func stop() {
        isActive = false
        motionManager.stopDeviceMotionUpdates()
        altimeter.stopRelativeAltitudeUpdates()
        altimeter.stopAbsoluteAltitudeUpdates()
        pedometer.stopUpdates()
    }
}

// MARK: - 6. AirPods / Headphone 9-Axis Spatial IMU Manager

@MainActor
final class HeadphoneMotionSensorManager: ObservableObject {
    @Published var isSupported: Bool = false
    @Published var isActive: Bool = false
    @Published var isConnected: Bool = false
    @Published var statusText: String = "Connect AirPods Pro / Max / 3+"
    @Published var pitchDeg: Double = 0
    @Published var rollDeg: Double = 0
    @Published var yawDeg: Double = 0
    @Published var headAccelG: Double = 0

    private let manager = CMHeadphoneMotionManager()
    private let queue = OperationQueue()

    init() {
        queue.maxConcurrentOperationCount = 1
        isSupported = manager.isDeviceMotionAvailable
        if !isSupported {
            statusText = "Headphone IMU unavailable on this device"
        }
    }

    func toggle() {
        if isActive { stop() } else { start() }
    }

    func start() {
        guard manager.isDeviceMotionAvailable else {
            statusText = "Headphone IMU unavailable"
            return
        }
        isActive = true
        statusText = "Listening for AirPods IMU..."

        manager.startDeviceMotionUpdates(to: queue) { [weak self] motion, error in
            if let error {
                Task { @MainActor [weak self] in
                    self?.statusText = "Error: \(error.localizedDescription)"
                    self?.isConnected = false
                }
                return
            }
            guard let motion else { return }
            let p = motion.attitude.pitch * 180.0 / .pi
            let r = motion.attitude.roll * 180.0 / .pi
            let y = motion.attitude.yaw * 180.0 / .pi
            let ax = motion.userAcceleration.x
            let ay = motion.userAcceleration.y
            let az = motion.userAcceleration.z
            let a = Darwin.sqrt((ax * ax) + (ay * ay) + (az * az))
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.isConnected = true
                self.statusText = "AirPods 9-Axis IMU Live"
                self.pitchDeg = p; self.rollDeg = r; self.yawDeg = y; self.headAccelG = a
            }
        }
    }

    func stop() {
        manager.stopDeviceMotionUpdates()
        isActive = false
        isConnected = false
        statusText = isSupported ? "Paused (Tap Start with AirPods worn)" : "Headphone IMU unavailable"
    }
}

// MARK: - 7. Acoustic Analyzer (FFT + SPL Sparkline + Audio Route Inspector)

@MainActor
final class AudioSensorManager: ObservableObject {
    @Published var isActive: Bool = false
    @Published var statusText: String = "Tap Start to Enable Mic"
    @Published var rmsDBFS: Float = -100.0
    @Published var peakDBFS: Float = -100.0
    @Published var estimatedSPL: Float = 0.0
    @Published var dominantFrequencyHz: Float = 0.0
    @Published var spectrumBars: [Float] = Array(repeating: 0, count: 24)
    @Published var splHistory: [Double] = Array(repeating: 30, count: 60)

    // Audio Hardware Route Inspector
    @Published var inputPortName: String = "--"
    @Published var outputPortName: String = "--"
    @Published var sampleRateHz: Int = 0
    @Published var outputVolumePct: Int = 0

    private var audioEngine: AVAudioEngine?
    private let fftSize = 1024
    private let log2n = vDSP_Length(10)

    init() {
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
            let n = fftSize
            let log2nVal = log2n

            inputNode.installTap(onBus: 0, bufferSize: AVAudioFrameCount(n), format: format) { [weak self] buffer, _ in
                guard let channelData = buffer.floatChannelData?[0] else { return }
                let frameCount = Int(buffer.frameLength)
                guard frameCount > 0 else { return }

                var samples = [Float](repeating: 0, count: n)
                let copyCount = min(frameCount, n)
                for i in 0..<copyCount { samples[i] = channelData[i] }

                var rms: Float = 0
                vDSP_rmsqv(samples, 1, &rms, vDSP_Length(copyCount))
                var peak: Float = 0
                vDSP_maxmgv(samples, 1, &peak, vDSP_Length(copyCount))

                let rmsDb = max(-100.0, 20.0 * log10(max(rms, 1e-6)))
                let peakDb = max(-100.0, 20.0 * log10(max(peak, 1e-6)))
                let estSPL = max(25.0, min(120.0, rmsDb + 108.0))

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

                var maxMag: Float = 0
                var maxIdx: vDSP_Length = 0
                if halfN > 4 {
                    magnitudes.withUnsafeBufferPointer { ptr in
                        if let base = ptr.baseAddress {
                            vDSP_maxvi(base.advanced(by: 2), 1, &maxMag, &maxIdx, vDSP_Length(halfN - 2))
                        }
                    }
                }
                let domHz = Float(maxIdx + 2) * sampleRate / Float(n)

                var bars = [Float](repeating: 0, count: 24)
                for b in 0..<24 {
                    let lowBin = max(1, Int(pow(Double(halfN - 1), Double(b) / 24.0)))
                    let highBin = max(lowBin + 1, Int(pow(Double(halfN - 1), Double(b + 1) / 24.0)))
                    var sum: Float = 0
                    for k in lowBin..<min(highBin, halfN) { sum += sqrt(magnitudes[k]) }
                    let avg = sum / Float(max(1, highBin - lowBin))
                    let db = 20.0 * log10(max(avg / Float(n), 1e-6))
                    bars[b] = min(max((db + 75.0) / 65.0, 0.03), 1.0)
                }

                Task { @MainActor [weak self] in
                    guard let self, self.isActive else { return }
                    self.rmsDBFS = rmsDb
                    self.peakDBFS = peakDb
                    self.estimatedSPL = estSPL
                    self.dominantFrequencyHz = domHz
                    self.spectrumBars = bars
                    self.splHistory.append(Double(estSPL))
                    if self.splHistory.count > 60 { self.splHistory.removeFirst() }
                }
            }

            engine.prepare()
            try engine.start()
            audioEngine = engine
            isActive = true
            statusText = "Live • \(Int(sampleRate)) Hz"
        } catch {
            statusText = "Audio Error: \(error.localizedDescription)"
            isActive = false
        }
    }

    func stop() {
        audioEngine?.inputNode.removeTap(onBus: 0)
        audioEngine?.stop()
        audioEngine = nil
        isActive = false
        statusText = "Paused"
    }
}

// MARK: - 8. Taptic Engine Resonance Lab (CoreHaptics)

@MainActor
final class TapticResonanceManager: ObservableObject {
    @Published var isSupported: Bool = CHHapticEngine.capabilitiesForHardware().supportsHaptics
    @Published var intensity: Double = 0.85
    @Published var sharpness: Double = 0.50
    @Published var statusText: String = "Ready"

    private var engine: CHHapticEngine?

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
            try newEngine.start()
            engine = newEngine
            return newEngine
        } catch {
            statusText = "Haptic error: \(error.localizedDescription)"
            return nil
        }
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
            statusText = String(format: "Pulse Fired (I: %.2f, S: %.2f)", intensity, sharpness)
        } catch {
            statusText = "Pulse failed: \(error.localizedDescription)"
        }
    }

    func fireResonanceSweep() {
        guard let engine = ensureEngine() else { return }
        do {
            try engine.start()
            let event = CHHapticEvent(
                eventType: .hapticContinuous,
                parameters: [
                    CHHapticEventParameter(parameterID: .hapticIntensity, value: Float(intensity)),
                    CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.05)
                ],
                relativeTime: 0,
                duration: 1.4
            )
            let curve = CHHapticParameterCurve(
                parameterID: .hapticSharpnessControl,
                controlPoints: [
                    CHHapticParameterCurve.ControlPoint(relativeTime: 0.0, value: 0.05),
                    CHHapticParameterCurve.ControlPoint(relativeTime: 0.7, value: 0.95),
                    CHHapticParameterCurve.ControlPoint(relativeTime: 1.4, value: 0.10)
                ],
                relativeTime: 0
            )
            let pattern = try CHHapticPattern(events: [event], parameterCurves: [curve])
            let player = try engine.makePlayer(with: pattern)
            try player.start(atTime: 0)
            statusText = "Running 1.4s Chassis Resonance Sweep..."
        } catch {
            statusText = "Sweep failed: \(error.localizedDescription)"
        }
    }
}

// MARK: - 9. System Compute, Network Speedometer, ProMotion Hz, BLE & Bonjour Radar

struct BLEPeripheralItem: Identifiable {
    let id: UUID
    let name: String
    let rssi: Int
    let lastSeen: Date
}

struct LocalServiceItem: Identifiable, Sendable {
    let id: String
    let name: String
    let type: String
}

/// Lightweight target proxy for `CADisplayLink` to avoid retain cycles and stay actor-safe.
@MainActor
private final class DisplayLinkProxy: NSObject {
    var onTick: ((CADisplayLink) -> Void)?

    @objc func handleTick(_ link: CADisplayLink) {
        onTick?(link)
    }
}

@MainActor
final class SystemRadioManager: NSObject, ObservableObject, CBCentralManagerDelegate {
    // Per-Core CPU (A17 Pro 6-Core)
    @Published var perCoreCPUUsage: [Double] = []
    @Published var averageCPUUsagePct: Double = 0

    // Live Network Speedometer (Rx / Tx KB/s)
    @Published var downloadKBps: Double = 0
    @Published var uploadKBps: Double = 0
    @Published var downloadHistory: [Double] = Array(repeating: 0, count: 40)

    // Live ProMotion Refresh Rate
    @Published var liveRefreshRateHz: Int = 60
    @Published var maxRefreshRateHz: Int = 120
    @Published var screenBrightnessPct: Int = 0

    // RAM Pressure & Uptime
    @Published var memoryFootprintMB: Double = 0
    @Published var ramUsedGB: Double = 0
    @Published var ramTotalGB: Double = Double(ProcessInfo.processInfo.physicalMemory) / 1_073_741_824.0
    @Published var systemUptimeText: String = "--"
    @Published var freeStorageGB: Double = 0
    @Published var totalStorageGB: Double = 0
    @Published var processorCount: Int = ProcessInfo.processInfo.processorCount

    // Network & Cellular
    @Published var networkStatus: String = "Checking..."
    @Published var interfaceType: String = "--"
    @Published var localIPAddress: String = "--"
    @Published var cellularTech: String = "--"

    // Bluetooth 5.3 Scanner
    @Published var bleStateText: String = "Initializing..."
    @Published var isBLEScanning: Bool = false
    @Published var nearbyPeripherals: [BLEPeripheralItem] = []

    // Local Network Bonjour / Matter / Thread Radar
    @Published var isBonjourScanning: Bool = false
    @Published var bonjourStatus: String = "Idle (Tap Scan)"
    @Published var localServices: [LocalServiceItem] = []

    // Opt-in Proximity Sensor
    @Published var proximityEnabled: Bool = false {
        didSet {
            UIDevice.current.isProximityMonitoringEnabled = proximityEnabled
            if !proximityEnabled { proximityTriggered = false }
        }
    }
    @Published var proximityTriggered: Bool = false

    private let pathMonitor = NWPathMonitor()
    private let netQueue = DispatchQueue(label: "com.sensorhub.network")
    private let telephonyInfo = CTTelephonyNetworkInfo()
    private var centralManager: CBCentralManager?
    private var diagTimer: Timer?
    private var bleMap: [UUID: BLEPeripheralItem] = [:]
    private var bonjourBrowsers: [NWBrowser] = []
    private var bonjourMap: [String: LocalServiceItem] = [:]

    // CPU & Net Delta Trackers
    private var prevCPUTicks: [(user: UInt32, sys: UInt32, idle: UInt32, nice: UInt32)] = []
    private var prevNetBytes: (rx: UInt64, tx: UInt64, timestamp: TimeInterval)? = nil

    // ProMotion Live Hz Monitor
    private nonisolated(unsafe) var displayLink: CADisplayLink?
    private let displayLinkProxy = DisplayLinkProxy()
    private var lastFrameTimestamp: CFTimeInterval = 0
    private var frameCountWindow: Int = 0
    private var fpsWindowStart: CFTimeInterval = 0

    override init() {
        super.init()
        setupNetworkMonitor()
        setupProximityObserver()
        centralManager = CBCentralManager(delegate: self, queue: nil)
        startSystemDiagnostics()
    }

    deinit {
        pathMonitor.cancel()
        displayLink?.invalidate()
        NotificationCenter.default.removeObserver(self)
    }

    private func setupNetworkMonitor() {
        pathMonitor.pathUpdateHandler = { [weak self] path in
            let status: String
            switch path.status {
            case .satisfied:          status = "Connected"
            case .unsatisfied:        status = "Offline"
            case .requiresConnection: status = "Connecting"
            @unknown default:         status = "Unknown"
            }
            let iface: String
            if path.usesInterfaceType(.wifi) { iface = "Wi-Fi" }
            else if path.usesInterfaceType(.cellular) { iface = "Cellular" }
            else if path.usesInterfaceType(.wiredEthernet) { iface = "USB-C Ethernet" }
            else { iface = "Other" }

            let ip = Self.fetchLocalIPv4()
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.networkStatus = status
                self.interfaceType = iface
                self.localIPAddress = ip
                self.updateCellularRadioTech()
            }
        }
        pathMonitor.start(queue: netQueue)
    }

    private func updateCellularRadioTech() {
        guard let techs = telephonyInfo.serviceCurrentRadioAccessTechnology?.values,
              let first = techs.first else {
            cellularTech = "No SIM / Wi-Fi"
            return
        }
        switch first {
        case CTRadioAccessTechnologyNR:    cellularTech = "5G Standalone"
        case CTRadioAccessTechnologyNRNSA: cellularTech = "5G NR (NSA)"
        case CTRadioAccessTechnologyLTE:   cellularTech = "4G LTE"
        case CTRadioAccessTechnologyWCDMA: cellularTech = "3G WCDMA"
        default:                           cellularTech = first.replacingOccurrences(of: "CTRadioAccessTechnology", with: "")
        }
    }

    private func setupProximityObserver() {
        NotificationCenter.default.addObserver(
            forName: UIDevice.proximityStateDidChangeNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.proximityTriggered = UIDevice.current.proximityState
            }
        }
    }

    func startSystemDiagnostics() {
        startProMotionMonitor()
        refreshSystemStats()
        diagTimer?.invalidate()
        diagTimer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.refreshSystemStats()
            }
        }
    }

    func stopSystemDiagnostics() {
        diagTimer?.invalidate()
        diagTimer = nil
        displayLink?.invalidate()
        displayLink = nil
        stopBLEScan()
        stopBonjourScan()
    }

    private func startProMotionMonitor() {
        displayLink?.invalidate()
        fpsWindowStart = CACurrentMediaTime()
        frameCountWindow = 0

        displayLinkProxy.onTick = { [weak self] link in
            guard let self else { return }
            self.frameCountWindow += 1
            let elapsed = link.timestamp - self.fpsWindowStart
            if elapsed >= 0.5 {
                let measuredHz = Int((Double(self.frameCountWindow) / elapsed).rounded())
                self.liveRefreshRateHz = max(1, min(measuredHz, self.maxRefreshRateHz))
                self.frameCountWindow = 0
                self.fpsWindowStart = link.timestamp
            }
        }

        let link = CADisplayLink(target: displayLinkProxy, selector: #selector(DisplayLinkProxy.handleTick(_:)))
        link.add(to: .main, forMode: .common)
        displayLink = link
    }

    private func refreshSystemStats() {
        memoryFootprintMB = Self.fetchMemoryFootprintMB()
        ramUsedGB = Self.fetchSystemUsedRAMGB()
        systemUptimeText = Self.formatUptime(ProcessInfo.processInfo.systemUptime)

        // Per-Core CPU Utilization
        let currentTicks = Self.fetchPerCoreCPUTicks()
        if !prevCPUTicks.isEmpty && prevCPUTicks.count == currentTicks.count {
            var usages: [Double] = []
            for i in 0..<currentTicks.count {
                let du = Double(currentTicks[i].user &- prevCPUTicks[i].user)
                let ds = Double(currentTicks[i].sys &- prevCPUTicks[i].sys)
                let dn = Double(currentTicks[i].nice &- prevCPUTicks[i].nice)
                let di = Double(currentTicks[i].idle &- prevCPUTicks[i].idle)
                let total = du + ds + dn + di
                usages.append(total > 0 ? min(max((du + ds + dn) / total, 0.0), 1.0) : 0.0)
            }
            perCoreCPUUsage = usages
            averageCPUUsagePct = usages.isEmpty ? 0 : (usages.reduce(0, +) / Double(usages.count)) * 100.0
        }
        prevCPUTicks = currentTicks

        // Live Network Throughput (KB/s)
        let now = CACurrentMediaTime()
        let counters = Self.fetchNetworkByteCounters()
        if let prev = prevNetBytes {
            let dt = max(now - prev.timestamp, 0.1)
            let dRx = counters.rx >= prev.rx ? counters.rx - prev.rx : 0
            let dTx = counters.tx >= prev.tx ? counters.tx - prev.tx : 0
            downloadKBps = (Double(dRx) / 1024.0) / dt
            uploadKBps = (Double(dTx) / 1024.0) / dt
            downloadHistory.append(downloadKBps)
            if downloadHistory.count > 40 { downloadHistory.removeFirst() }
        }
        prevNetBytes = (counters.rx, counters.tx, now)

        // Screen brightness & max ProMotion Hz
        let screen = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first?.screen
        if let screen {
            screenBrightnessPct = Int((screen.brightness * 100.0).rounded())
            maxRefreshRateHz = screen.maximumFramesPerSecond
        }

        // Storage
        if let attrs = try? FileManager.default.attributesOfFileSystem(forPath: NSHomeDirectory()) {
            if let freeBytes = attrs[.systemFreeSize] as? NSNumber {
                freeStorageGB = freeBytes.doubleValue / 1_000_000_000.0
            }
            if let totalBytes = attrs[.systemSize] as? NSNumber {
                totalStorageGB = totalBytes.doubleValue / 1_000_000_000.0
            }
        }

        updateCellularRadioTech()
        localIPAddress = Self.fetchLocalIPv4()

        // Prune stale BLE devices
        let cutoff = Date().addingTimeInterval(-12)
        bleMap = bleMap.filter { $0.value.lastSeen > cutoff }
        nearbyPeripherals = bleMap.values.sorted { $0.rssi > $1.rssi }
    }

    // MARK: BLE 5.3 Scanner

    func toggleBLEScan() {
        if isBLEScanning { stopBLEScan() } else { startBLEScan() }
    }

    func startBLEScan() {
        guard let central = centralManager, central.state == .poweredOn else {
            bleStateText = "Bluetooth Not Ready"
            return
        }
        bleMap.removeAll()
        nearbyPeripherals = []
        central.scanForPeripherals(withServices: nil, options: [CBCentralManagerScanOptionAllowDuplicatesKey: true])
        isBLEScanning = true
        bleStateText = "Scanning BLE 5.3..."
    }

    func stopBLEScan() {
        centralManager?.stopScan()
        isBLEScanning = false
        if centralManager?.state == .poweredOn { bleStateText = "Ready (Paused)" }
    }

    nonisolated func centralManagerDidUpdateState(_ central: CBCentralManager) {
        let state = central.state
        Task { @MainActor in
            switch state {
            case .poweredOn:    self.bleStateText = "Ready"
            case .poweredOff:   self.bleStateText = "Bluetooth Off"
            case .unauthorized: self.bleStateText = "BLE Permission Denied"
            case .unsupported:  self.bleStateText = "BLE Unsupported"
            default:            self.bleStateText = "Initializing..."
            }
        }
    }

    nonisolated func centralManager(
        _ central: CBCentralManager,
        didDiscover peripheral: CBPeripheral,
        advertisementData: [String: Any],
        rssi RSSI: NSNumber
    ) {
        let rssiVal = RSSI.intValue
        guard rssiVal < 0 else { return }
        let uuid = peripheral.identifier
        let advName = advertisementData[CBAdvertisementDataLocalNameKey] as? String
        let name = peripheral.name ?? advName ?? "BLE \(uuid.uuidString.prefix(6))"
        let now = Date()

        Task { @MainActor in
            self.bleMap[uuid] = BLEPeripheralItem(id: uuid, name: name, rssi: rssiVal, lastSeen: now)
            self.nearbyPeripherals = self.bleMap.values.sorted { $0.rssi > $1.rssi }
        }
    }

    // MARK: Local Network Bonjour / Matter / Thread Radar (NWBrowser)

    func toggleBonjourScan() {
        if isBonjourScanning { stopBonjourScan() } else { startBonjourScan() }
    }

    func startBonjourScan() {
        stopBonjourScan()
        bonjourMap.removeAll()
        localServices = []
        isBonjourScanning = true
        bonjourStatus = "Scanning mDNS (AirPlay, HomeKit, Matter, Thread)..."

        let serviceTypes: [(type: String, label: String)] = [
            ("_airplay._tcp", "AirPlay"),
            ("_hap._tcp", "HomeKit"),
            ("_matter._tcp", "Matter"),
            ("_meshcop._udp", "Thread"),
            ("_ssh._tcp", "SSH")
        ]

        for spec in serviceTypes {
            let params = NWParameters()
            params.includePeerToPeer = true
            let browser = NWBrowser(for: .bonjour(type: spec.type, domain: nil), using: params)
            let label = spec.label

            browser.browseResultsChangedHandler = { [weak self] results, _ in
                let discovered: [LocalServiceItem] = results.compactMap { result in
                    if case let .service(name, _, _, _) = result.endpoint {
                        let key = "\(label)-\(name)"
                        return LocalServiceItem(id: key, name: name, type: label)
                    }
                    return nil
                }
                Task { @MainActor [weak self] in
                    guard let self else { return }
                    for item in discovered {
                        self.bonjourMap[item.id] = item
                    }
                    self.localServices = self.bonjourMap.values.sorted { $0.name < $1.name }
                    self.bonjourStatus = "Found \(self.localServices.count) local services"
                }
            }

            browser.start(queue: netQueue)
            bonjourBrowsers.append(browser)
        }
    }

    func stopBonjourScan() {
        for browser in bonjourBrowsers { browser.cancel() }
        bonjourBrowsers.removeAll()
        isBonjourScanning = false
        bonjourStatus = localServices.isEmpty ? "Idle (Tap Scan)" : "Paused • \(localServices.count) cached"
    }

    // MARK: Darwin Low-Level Telemetry Helpers

    nonisolated private static func fetchPerCoreCPUTicks() -> [(user: UInt32, sys: UInt32, idle: UInt32, nice: UInt32)] {
        var numCPUs: natural_t = 0
        var cpuInfo: processor_info_array_t?
        var numCPUInfo: mach_msg_type_number_t = 0

        let kr = host_processor_info(
            mach_host_self(),
            PROCESSOR_CPU_LOAD_INFO,
            &numCPUs,
            &cpuInfo,
            &numCPUInfo
        )
        guard kr == KERN_SUCCESS, let info = cpuInfo else { return [] }
        defer {
            let size = vm_size_t(Int(numCPUInfo) * MemoryLayout<integer_t>.stride)
            vm_deallocate(mach_task_self_, vm_address_t(bitPattern: info), size)
        }

        var result: [(UInt32, UInt32, UInt32, UInt32)] = []
        let stride = Int(CPU_STATE_MAX)
        for i in 0..<Int(numCPUs) {
            let base = i * stride
            let user = UInt32(bitPattern: info[base + Int(CPU_STATE_USER)])
            let sys  = UInt32(bitPattern: info[base + Int(CPU_STATE_SYSTEM)])
            let idle = UInt32(bitPattern: info[base + Int(CPU_STATE_IDLE)])
            let nice = UInt32(bitPattern: info[base + Int(CPU_STATE_NICE)])
            result.append((user, sys, idle, nice))
        }
        return result
    }

    nonisolated private static func fetchNetworkByteCounters() -> (rx: UInt64, tx: UInt64) {
        var ifaddr: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifaddr) == 0, let firstAddr = ifaddr else { return (0, 0) }
        defer { freeifaddrs(ifaddr) }

        var totalRx: UInt64 = 0
        var totalTx: UInt64 = 0

        for ptr in sequence(first: firstAddr, next: { $0.pointee.ifa_next }) {
            let iface = ptr.pointee
            guard let addr = iface.ifa_addr, addr.pointee.sa_family == UInt8(AF_LINK) else { continue }
            let name = String(cString: iface.ifa_name)
            guard name.hasPrefix("en") || name.hasPrefix("pdp_ip") else { continue }
            if let dataPtr = iface.ifa_data {
                let netData = dataPtr.assumingMemoryBound(to: if_data.self).pointee
                totalRx &+= UInt64(netData.ifi_ibytes)
                totalTx &+= UInt64(netData.ifi_obytes)
            }
        }
        return (totalRx, totalTx)
    }

    nonisolated private static func fetchSystemUsedRAMGB() -> Double {
        var stats = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64_data_t>.stride / MemoryLayout<integer_t>.stride)
        let kr = withUnsafeMutablePointer(to: &stats) { ptr in
            ptr.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { intPtr in
                host_statistics64(mach_host_self(), HOST_VM_INFO64, intPtr, &count)
            }
        }
        guard kr == KERN_SUCCESS else { return 0 }
        let pageSize = Double(sysconf(_SC_PAGESIZE))
        let usedPages = Double(stats.active_count) + Double(stats.wire_count) + Double(stats.compressor_page_count)
        return (usedPages * pageSize) / 1_073_741_824.0
    }

    nonisolated private static func fetchMemoryFootprintMB() -> Double {
        var info = task_vm_info_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<task_vm_info_data_t>.size / MemoryLayout<natural_t>.size)
        let kr = withUnsafeMutablePointer(to: &info) { ptr in
            ptr.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { intPtr in
                task_info(mach_task_self_, task_flavor_t(TASK_VM_INFO), intPtr, &count)
            }
        }
        guard kr == KERN_SUCCESS else { return 0 }
        return Double(info.phys_footprint) / (1024.0 * 1024.0)
    }

    nonisolated private static func fetchLocalIPv4() -> String {
        var address = "Unavailable"
        var ifaddr: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifaddr) == 0, let firstAddr = ifaddr else { return address }
        defer { freeifaddrs(ifaddr) }

        for ptr in sequence(first: firstAddr, next: { $0.pointee.ifa_next }) {
            let interface = ptr.pointee
            if interface.ifa_addr.pointee.sa_family == UInt8(AF_INET) {
                let name = String(cString: interface.ifa_name)
                if name == "en0" || name == "pdp_ip0" || name == "en2" || name == "en3" {
                    var hostname = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                    if getnameinfo(
                        interface.ifa_addr,
                        socklen_t(interface.ifa_addr.pointee.sa_len),
                        &hostname,
                        socklen_t(hostname.count),
                        nil, 0, NI_NUMERICHOST
                    ) == 0 {
                        address = String(cString: hostname)
                        if name == "en0" { break }
                    }
                }
            }
        }
        return address
    }

    nonisolated private static func formatUptime(_ seconds: TimeInterval) -> String {
        let total = Int(seconds)
        let days = total / 86400
        let hrs = (total % 86400) / 3600
        let mins = (total % 3600) / 60
        if days > 0 { return "\(days)d \(hrs)h \(mins)m" }
        return "\(hrs)h \(mins)m"
    }
}

// MARK: - 10. Black-Box Telemetry Recorder (CSV & JSON Export)

struct TelemetrySnapshot: Codable {
    let atomicISO8601: String
    let clockOffsetMs: Double
    let batteryPct: Int
    let netWatts: Double?
    let latitude: Double?
    let longitude: Double?
    let altitudeM: Double?
    let speedMps: Double?
    let trueHeadingDeg: Double?
    let totalG: Double
    let vibrationG: Double
    let magneticUT: Double
    let pressureHPa: Double?
    let lidarCenterM: Float?
    let mainLux: Double?
    let estSPL: Float
    let cpuAvgPct: Double
    let netDownKBps: Double
    let liveHz: Int
}

@MainActor
final class TelemetryRecorderManager: ObservableObject {
    @Published var isRecording: Bool = false
    @Published var samples: [TelemetrySnapshot] = []
    @Published var csvFileURL: URL? = nil
    @Published var jsonFileURL: URL? = nil

    private var timer: Timer?
    private let isoFormatter: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()

    func startRecording(capture: @escaping () -> TelemetrySnapshot) {
        samples.removeAll()
        csvFileURL = nil
        jsonFileURL = nil
        isRecording = true

        samples.append(capture())
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 0.5, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, self.isRecording else { return }
                self.samples.append(capture())
            }
        }
    }

    func stopRecording() {
        isRecording = false
        timer?.invalidate()
        timer = nil
        generateExportFiles()
    }

    func clearRecording() {
        stopRecording()
        samples.removeAll()
        csvFileURL = nil
        jsonFileURL = nil
    }

    private func generateExportFiles() {
        guard !samples.isEmpty else { return }
        let stamp = Int(Date().timeIntervalSince1970)
        let dir = FileManager.default.temporaryDirectory

        // 1. Write CSV
        var csv = "timestamp,offset_ms,battery_pct,net_watts,lat,lon,alt_m,speed_mps,heading_deg,total_g,vib_g,mag_ut,pressure_hpa,lidar_m,main_lux,est_spl,cpu_pct,net_down_kbps,live_hz\n"
        for sample in samples {
            csv += csvRow(for: sample)
            csv += "\n"
        }
        let csvURL = dir.appendingPathComponent("sensor_hub_\(stamp).csv")
        if (try? csv.write(to: csvURL, atomically: true, encoding: .utf8)) != nil {
            csvFileURL = csvURL
        }

        // 2. Write JSON
        let jsonURL = dir.appendingPathComponent("sensor_hub_\(stamp).json")
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let jsonData = try? encoder.encode(samples),
           (try? jsonData.write(to: jsonURL)) != nil {
            jsonFileURL = jsonURL
        }
    }

    /// Formats a single telemetry snapshot into CSV columns without complex array-literal inference.
    private func csvRow(for s: TelemetrySnapshot) -> String {
        var cols: [String] = []
        cols.reserveCapacity(19)
        cols.append(s.atomicISO8601)
        cols.append(String(format: "%.2f", s.clockOffsetMs))
        cols.append("\(s.batteryPct)")
        cols.append(s.netWatts.map { String(format: "%.3f", $0) } ?? "")
        cols.append(s.latitude.map { String(format: "%.6f", $0) } ?? "")
        cols.append(s.longitude.map { String(format: "%.6f", $0) } ?? "")
        cols.append(s.altitudeM.map { String(format: "%.2f", $0) } ?? "")
        cols.append(s.speedMps.map { String(format: "%.2f", $0) } ?? "")
        cols.append(s.trueHeadingDeg.map { String(format: "%.1f", $0) } ?? "")
        cols.append(String(format: "%.4f", s.totalG))
        cols.append(String(format: "%.4f", s.vibrationG))
        cols.append(String(format: "%.2f", s.magneticUT))
        cols.append(s.pressureHPa.map { String(format: "%.2f", $0) } ?? "")
        cols.append(s.lidarCenterM.map { String(format: "%.3f", $0) } ?? "")
        cols.append(s.mainLux.map { String(format: "%.1f", $0) } ?? "")
        cols.append(String(format: "%.1f", s.estSPL))
        cols.append(String(format: "%.1f", s.cpuAvgPct))
        cols.append(String(format: "%.1f", s.netDownKBps))
        cols.append("\(s.liveHz)")
        return cols.joined(separator: ",")
    }

    func isoTimestamp(for date: Date) -> String {
        isoFormatter.string(from: date)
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
    @StateObject private var recorder = TelemetryRecorderManager()

    @State private var isAllPaused: Bool = false
    @State private var showCustomizeSheet: Bool = false
    @State private var showRecorderSheet: Bool = false
    @State private var selectedIMUGraph: Int = 0 // 0: Seismograph, 1: EMF, 2: Barometer

    private static let atomicClockFormatter: DateFormatter = {
        let df = DateFormatter()
        df.dateFormat = "HH:mm:ss.SSS"
        return df
    }()

    private static let utcClockFormatter: DateFormatter = {
        let df = DateFormatter()
        df.timeZone = TimeZone(secondsFromGMT: 0)
        df.dateFormat = "HH:mm:ss 'UTC'"
        return df
    }()

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(spacing: 14) {
                    statusHeaderStrip

                    if recorder.isRecording {
                        activeRecordingBanner
                    }

                    if layout.activeWidgets.isEmpty {
                        emptyDashboardPlaceholder
                    } else {
                        ForEach(layout.activeWidgets) { config in
                            widgetView(for: config)
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 12)
            }
            .background(HIGTheme.canvas.ignoresSafeArea())
            .navigationTitle("Sensor Hub")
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
                    onToggleRecord: toggleRecording
                )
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
                showRecorderSheet = true
            } label: {
                Label(
                    recorder.isRecording ? "Stop & Export Log (\(recorder.samples.count))" : "Black-Box Telemetry Recorder...",
                    systemImage: recorder.isRecording ? "record.circle.fill" : "waveform.and.magnifyingglass"
                )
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

    @ViewBuilder
    private var trailingToolbarButtons: some View {
        Button {
            showCustomizeSheet = true
        } label: {
            Image(systemName: "slider.horizontal.3")
                .font(.system(size: 18, weight: .semibold))
                .foregroundStyle(HIGTheme.primaryText)
                .frame(minWidth: HIGTheme.minTap, minHeight: HIGTheme.minTap)
                .contentShape(Rectangle())
        }
        .accessibilityLabel("Customize Widgets")

        Button {
            toggleMasterPause()
        } label: {
            Image(systemName: isAllPaused ? "play.circle.fill" : "pause.circle.fill")
                .font(.system(size: 20, weight: .semibold))
                .foregroundStyle(isAllPaused ? .green : .yellow)
                .frame(minWidth: HIGTheme.minTap, minHeight: HIGTheme.minTap)
                .contentShape(Rectangle())
        }
        .accessibilityLabel(isAllPaused ? "Resume All Sensors" : "Pause All Sensors")
    }

    // MARK: Widget Router

    @ViewBuilder
    private func widgetView(for config: SensorWidgetConfig) -> some View {
        switch config.id {
        case .atomicTime:   atomicTimeCard(compact: config.isCompact)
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

    // MARK: Master Controls & Recorder Snapshot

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
            sysRadio.stopSystemDiagnostics()
        } else {
            atomicTime.start()
            power.start()
            location.start()
            optical.setMode(.lidarBitmap)
            motion.start()
            sysRadio.startSystemDiagnostics()
        }
    }

    private func toggleRecording() {
        if recorder.isRecording {
            recorder.stopRecording()
        } else {
            recorder.startRecording {
                TelemetrySnapshot(
                    atomicISO8601: recorder.isoTimestamp(for: atomicTime.atomicDate),
                    clockOffsetMs: atomicTime.offsetMs,
                    batteryPct: power.batteryLevelPercent,
                    netWatts: power.batteryNetWatts ?? power.estimatedPublicWatts,
                    latitude: location.latitude,
                    longitude: location.longitude,
                    altitudeM: location.altitudeMeters,
                    speedMps: location.speedMps,
                    trueHeadingDeg: location.trueHeadingDeg,
                    totalG: motion.totalG,
                    vibrationG: motion.userVibrationG,
                    magneticUT: motion.magMagnitudeUT,
                    pressureHPa: motion.pressureKPa.map { $0 * 10.0 },
                    lidarCenterM: optical.centerDistanceM,
                    mainLux: optical.lensReadings["back-wide"]?.lux,
                    estSPL: audio.estimatedSPL,
                    cpuAvgPct: sysRadio.averageCPUUsagePct,
                    netDownKBps: sysRadio.downloadKBps,
                    liveHz: sysRadio.liveRefreshRateHz
                )
            }
        }
    }

    // MARK: Top Summary Strip (Fits Width Cleanly, ≥11pt, High Contrast)

    private var statusHeaderStrip: some View {
        HStack(spacing: 8) {
            StatusPill(
                icon: "thermometer.medium",
                text: thermalLabel(power.thermalState),
                color: thermalColor(power.thermalState)
            )
            StatusPill(
                icon: "cpu",
                text: String(format: "%.0f%% CPU", sysRadio.averageCPUUsagePct),
                color: .mint
            )
            StatusPill(
                icon: "display",
                text: "\(sysRadio.liveRefreshRateHz) Hz",
                color: .cyan
            )
            Spacer(minLength: 0)
            Button {
                showRecorderSheet = true
            } label: {
                HStack(spacing: 5) {
                    Image(systemName: recorder.isRecording ? "stop.circle.fill" : "record.circle")
                        .font(.system(size: 13, weight: .bold))
                    Text(recorder.isRecording ? "REC" : "Log")
                        .font(.system(size: 12, weight: .bold, design: .monospaced))
                }
                .padding(.horizontal, 12)
                .frame(minWidth: HIGTheme.minTap, minHeight: HIGTheme.minTap)
                .background(recorder.isRecording ? Color.red.opacity(0.28) : Color.white.opacity(0.09))
                .foregroundStyle(recorder.isRecording ? .red : HIGTheme.primaryText)
                .clipShape(Capsule())
            }
        }
    }

    private var activeRecordingBanner: some View {
        HStack(spacing: 12) {
            Circle()
                .fill(.red)
                .frame(width: 10, height: 10)
            VStack(alignment: .leading, spacing: 2) {
                Text("Recording Telemetry (2 Hz)")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(HIGTheme.primaryText)
                Text("\(recorder.samples.count) synchronized snapshots captured")
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundStyle(HIGTheme.secondaryText)
            }
            Spacer()
            Button("Stop & Export") {
                recorder.stopRecording()
                showRecorderSheet = true
            }
            .font(.system(size: 13, weight: .bold))
            .padding(.horizontal, 14)
            .frame(minHeight: HIGTheme.minTap)
            .background(Color.red.opacity(0.25))
            .foregroundStyle(.red)
            .clipShape(Capsule())
        }
        .padding(14)
        .background(Color.red.opacity(0.12))
        .overlay(RoundedRectangle(cornerRadius: 16).strokeBorder(Color.red.opacity(0.45), lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }

    private var emptyDashboardPlaceholder: some View {
        VStack(spacing: 16) {
            Image(systemName: "square.grid.2x2")
                .font(.system(size: 40))
                .foregroundStyle(.cyan)
            Text("No Active Sensor Widgets")
                .font(.headline)
                .foregroundStyle(HIGTheme.primaryText)
            Text("Choose which sensors you want to display and arrange them in any order.")
                .font(.subheadline)
                .foregroundStyle(HIGTheme.secondaryText)
                .multilineTextAlignment(.center)
                .lineSpacing(3)
            Button("Customize Widgets") {
                showCustomizeSheet = true
            }
            .font(.system(size: 15, weight: .bold))
            .padding(.horizontal, 22)
            .frame(minHeight: HIGTheme.minTap)
            .background(Color.cyan)
            .foregroundStyle(.black)
            .clipShape(Capsule())
        }
        .padding(28)
        .frame(maxWidth: .infinity)
        .background(HIGTheme.cardSurface)
        .clipShape(RoundedRectangle(cornerRadius: 18))
    }

    // MARK: Card 1 — Atomic Time & Solar Astronomy

    private func atomicTimeCard(compact: Bool) -> some View {
        WidgetCard(id: .atomicTime, layout: layout) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .center) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(Self.atomicClockFormatter.string(from: atomicTime.atomicDate))
                            .font(.system(size: 28, weight: .bold, design: .monospaced))
                            .monospacedDigit()
                            .foregroundStyle(HIGTheme.primaryText)
                        Text(Self.utcClockFormatter.string(from: atomicTime.atomicDate))
                            .font(.system(size: 13, weight: .semibold, design: .monospaced))
                            .foregroundStyle(.cyan)
                    }
                    Spacer()
                    Button {
                        atomicTime.syncNow()
                    } label: {
                        Text("Sync")
                            .font(.system(size: 13, weight: .bold))
                            .padding(.horizontal, 14)
                            .frame(minWidth: HIGTheme.minTap, minHeight: HIGTheme.minTap)
                            .background(Color.cyan.opacity(0.22))
                            .foregroundStyle(.cyan)
                            .clipShape(Capsule())
                    }
                }

                if !compact {
                    Divider().overlay(HIGTheme.hairline)

                    HStack(spacing: 12) {
                        MetricCell(label: "CLOCK DRIFT", value: String(format: "%+.1f ms", atomicTime.offsetMs))
                        MetricCell(label: "RTT LATENCY", value: String(format: "%.1f ms", atomicTime.roundTripMs))
                        MetricCell(label: "STATUS", value: atomicTime.syncStatus)
                    }

                    if let sun = location.solarPosition {
                        HStack(spacing: 12) {
                            MetricCell(label: "SOLAR ELEVATION", value: String(format: "%.1f°", sun.elevationDeg))
                            MetricCell(label: "SOLAR AZIMUTH", value: String(format: "%.1f°", sun.azimuthDeg))
                            MetricCell(label: "SKY PHASE", value: sun.phaseLabel)
                        }
                    }
                }
            }
        }
    }

    // MARK: Card 2 — Power, PMU Wattage & Live Wattage Curve

    private func powerAndPMUCard(compact: Bool) -> some View {
        WidgetCard(id: .powerPMU, layout: layout) {
            VStack(alignment: .leading, spacing: 12) {
                powerHeadlineRow

                if !compact {
                    if power.wattageHistory.count >= 2 {
                        SparklineChartView(
                            values: power.wattageHistory,
                            color: .green,
                            title: "WATTAGE CURVE (W)",
                            unit: "W"
                        )
                    }

                    if power.hasDirectIOKitData {
                        powerHardwareMetricsSection
                    } else {
                        powerFallbackMetricsSection
                    }

                    powerThermalSection
                }
            }
        }
    }

    private var powerHeadlineRow: some View {
        HStack(alignment: .center) {
            VStack(alignment: .leading, spacing: 4) {
                Text(power.hasDirectIOKitData ? "DIRECT HARDWARE PMU" : "HYBRID FALLBACK")
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .foregroundStyle(power.hasDirectIOKitData ? .green : .orange)
                powerPrimaryWattageLabel
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 4) {
                Text("\(power.batteryLevelPercent)%")
                    .font(.system(size: 22, weight: .bold, design: .monospaced))
                    .foregroundStyle(HIGTheme.primaryText)
                Text(power.isLowPowerMode ? "Low Power ON" : power.batteryStateText)
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(HIGTheme.secondaryText)
            }
        }
    }

    @ViewBuilder
    private var powerPrimaryWattageLabel: some View {
        if let netW = power.batteryNetWatts {
            Text(String(format: "%+.2f W", netW))
                .font(.system(size: 28, weight: .bold, design: .monospaced))
                .foregroundStyle(netW >= 0 ? .green : .yellow)
        } else if let estW = power.estimatedPublicWatts {
            Text(String(format: "~%+.1f W", estW))
                .font(.system(size: 28, weight: .bold, design: .monospaced))
                .foregroundStyle(.orange)
        } else {
            Text("\(power.batteryLevelPercent)% • \(power.batteryStateText)")
                .font(.system(size: 22, weight: .bold, design: .monospaced))
                .foregroundStyle(HIGTheme.primaryText)
        }
    }

    private var powerHardwareMetricsSection: some View {
        let voltText = power.batteryVoltageV.map { String(format: "%.3f V", $0) } ?? "--"
        let ampText = power.batteryAmperageMA.map { String(format: "%+.0f mA", $0) } ?? "--"
        let tempText = power.batteryTempC.map { String(format: "%.1f °C", $0) } ?? "--"
        let adapterText = power.adapterWatts.map { String(format: "%.0f W", $0) } ?? "Unplugged"
        let cycleText = power.cycleCount.map { "\($0)" } ?? "--"

        return VStack(spacing: 12) {
            HStack(spacing: 12) {
                MetricCell(label: "VOLTAGE", value: voltText)
                MetricCell(label: "CURRENT", value: ampText)
                MetricCell(label: "BATT TEMP", value: tempText)
            }
            HStack(spacing: 12) {
                MetricCell(label: "USB-C ADAPTER", value: adapterText)
                MetricCell(label: "CYCLES", value: cycleText)
                MetricCell(label: "HEALTH", value: batteryHealthText)
            }
        }
    }

    private var powerFallbackMetricsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                MetricCell(label: "STEP TIMER", value: formatStepTimer(power.stepElapsedSeconds))
                MetricCell(label: "RATE / CEILING", value: fallbackRateLabel)
                MetricCell(label: "EST. TIME", value: formatEstimatedTime(power.estimatedHoursRemaining))
            }
            Text("\(power.deviceModelName) • \(power.ioKitStatus)")
                .font(.system(size: 11, design: .monospaced))
                .foregroundStyle(HIGTheme.secondaryText)
                .lineSpacing(3)
        }
    }

    @ViewBuilder
    private var powerThermalSection: some View {
        if !power.thermalSensors.isEmpty {
            Divider().overlay(HIGTheme.hairline)
            Text("PMU THERMAL PROBES (\(power.thermalSensors.count))")
                .font(.system(size: 11, weight: .bold, design: .monospaced))
                .foregroundStyle(HIGTheme.secondaryText)
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                ForEach(power.thermalSensors.prefix(6)) { probe in
                    HStack {
                        Text(probe.name)
                            .font(.system(size: 11, design: .monospaced))
                            .lineLimit(1)
                            .foregroundStyle(HIGTheme.secondaryText)
                        Spacer()
                        Text(String(format: "%.1f°C", probe.celsius))
                            .font(.system(size: 12, weight: .bold, design: .monospaced))
                            .foregroundStyle(probe.celsius > 42 ? .red : .orange)
                    }
                }
            }
        } else {
            Text("Thermal Tier: \(thermalLabel(power.thermalState))")
                .font(.system(size: 12, design: .monospaced))
                .foregroundStyle(HIGTheme.secondaryText)
        }
    }

    private var batteryHealthText: String {
        guard let nom = power.nominalMaxCapacityMAh, let des = power.designCapacityMAh, des > 0 else { return "--" }
        return String(format: "%.1f%%", (Double(nom) / Double(des)) * 100.0)
    }

    private var fallbackRateLabel: String {
        if let est = power.estimatedPublicWatts {
            return String(format: "~%+.1f W", est)
        }
        if let ceiling = power.stepPowerCeilingW {
            return String(format: "< %.1f W", ceiling)
        }
        return "Sampling..."
    }

    private func formatStepTimer(_ seconds: TimeInterval) -> String {
        let total = max(0, Int(seconds))
        return String(format: "%02dm %02ds", total / 60, total % 60)
    }

    private func formatEstimatedTime(_ hours: Double?) -> String {
        guard let hours, hours.isFinite, hours > 0, hours < 99 else { return "Calibrating" }
        let totalMins = Int((hours * 60.0).rounded())
        let h = totalMins / 60
        let m = totalMins % 60
        return h > 0 ? "\(h)h \(m)m" : "\(m)m"
    }

    // MARK: Card 3 — Optical, LiDAR Bitmap, 4-Lens Lux & TrueDepth Face

    private func opticalDepthCard(compact: Bool) -> some View {
        WidgetCard(id: .opticalDepth, layout: layout) {
            VStack(alignment: .leading, spacing: 12) {
                // Native Menu selector + quick segmented bar (fits screen cleanly, 44pt targets)
                HStack {
                    Text(optical.statusMessage)
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundStyle(HIGTheme.secondaryText)
                        .lineLimit(2)
                    Spacer()
                    Menu {
                        ForEach(OpticalMode.allCases) { m in
                            Button {
                                optical.setMode(m)
                            } label: {
                                if optical.mode == m {
                                    Label(m.rawValue, systemImage: "checkmark")
                                } else {
                                    Text(m.rawValue)
                                }
                            }
                        }
                    } label: {
                        HStack(spacing: 6) {
                            Text(optical.mode.rawValue)
                                .font(.system(size: 13, weight: .bold))
                            Image(systemName: "chevron.up.chevron.down")
                                .font(.system(size: 11, weight: .bold))
                        }
                        .padding(.horizontal, 12)
                        .frame(minWidth: HIGTheme.minTap, minHeight: HIGTheme.minTap)
                        .background(Color.purple.opacity(0.24))
                        .foregroundStyle(.purple)
                        .clipShape(Capsule())
                    }
                }

                if !compact {
                    switch optical.mode {
                    case .lidarBitmap:
                        lidarDepthSection
                    case .fourLensSweep, .dualLive:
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

    /// Renders LiDAR heatmap at its native undistorted aspect ratio (Apple HIG: Distortion).
    private var lidarDepthSection: some View {
        VStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 14)
                    .fill(HIGTheme.wellSurface)
                    .frame(maxWidth: .infinity)
                    .frame(height: 240)

                lidarPreviewContent
                lidarReticleOverlay
            }
            lidarBottomMetrics
        }
    }

    @ViewBuilder
    private var lidarPreviewContent: some View {
        if let img = optical.depthHeatmapImage {
            Image(uiImage: img)
                .resizable()
                .aspectRatio(contentMode: .fit)
                .frame(maxHeight: 240)
                .clipShape(RoundedRectangle(cornerRadius: 12))
        } else {
            VStack(spacing: 8) {
                Image(systemName: "lidar.viewfinder")
                    .font(.system(size: 34))
                    .foregroundStyle(.purple)
                Text("Waiting for LiDAR Float32 Depth Buffer...")
                    .font(.system(size: 12, weight: .medium))
                    .foregroundStyle(HIGTheme.secondaryText)
            }
        }
    }

    private var lidarReticleOverlay: some View {
        ZStack {
            Circle()
                .strokeBorder(Color.white.opacity(0.92), lineWidth: 1.5)
                .frame(width: 26, height: 26)
            Circle()
                .fill(Color.white)
                .frame(width: 4, height: 4)

            VStack {
                Spacer()
                HStack {
                    if let c = optical.centerDistanceM, c > 0 {
                        let distText = String(format: "%.2f m • %.0f mm", c, c * 1000)
                        Text(distText)
                            .font(.system(size: 12, weight: .bold, design: .monospaced))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 6)
                            .background(.ultraThinMaterial)
                            .clipShape(Capsule())
                    }
                    Spacer()
                    Text(optical.depthResolution)
                        .font(.system(size: 11, weight: .semibold, design: .monospaced))
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(.ultraThinMaterial)
                        .clipShape(Capsule())
                }
                .padding(10)
            }
        }
    }

    private var lidarBottomMetrics: some View {
        let nearText = optical.minDistanceM.map { String(format: "%.2f m", $0) } ?? "--"
        let farText = optical.maxDistanceM.map { String(format: "%.2f m", $0) } ?? "--"
        let lightText = optical.arAmbientLumens.map { String(format: "%.0f lm", $0) } ?? "--"
        let kelvinText = optical.arColorTempKelvin.map { String(format: "%.0f K", $0) } ?? "--"

        return HStack(spacing: 12) {
            MetricCell(label: "NEAREST", value: nearText)
            MetricCell(label: "FARTHEST", value: farText)
            MetricCell(label: "AR LIGHT", value: lightText)
            MetricCell(label: "KELVIN", value: kelvinText)
        }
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
            let shutterDenom = 1.0 / max(r.shutterSeconds, 1e-6)
            let exposureLine = String(format: "EV %.1f • ISO %.0f", r.ev100, r.iso)
            let opticsLine = String(format: "1/%.0fs • f/%.2f • %.0fK", shutterDenom, r.aperture, r.kelvin)

            VStack(alignment: .leading, spacing: 5) {
                HStack {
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
                Text(opticsLine)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(HIGTheme.secondaryText)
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
        let eyeDistText = optical.eyeToScreenMM.map { String(format: "%.0f mm (%.1f cm)", $0, $0 / 10.0) } ?? "--"
        let gazeText = String(format: "%+.2f / %+.2f", optical.gazeVector.x, optical.gazeVector.y)
        let kelvinText = optical.arColorTempKelvin.map { String(format: "%.0f K", $0) } ?? "--"

        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 12) {
                MetricCell(label: "EYE-TO-SCREEN", value: eyeDistText)
                MetricCell(label: "TRACKING", value: optical.faceTracked ? "Face Locked" : "Looking for Face")
            }

            HStack(spacing: 12) {
                MetricCell(label: "GAZE VECTOR (X / Y)", value: gazeText)
                MetricCell(label: "AMBIENT TEMP", value: kelvinText)
            }

            if !optical.topBlendshapes.isEmpty {
                VStack(spacing: 8) {
                    ForEach(optical.topBlendshapes) { shape in
                        blendshapeRow(for: shape)
                    }
                }
                .padding(12)
                .background(HIGTheme.wellSurface)
                .clipShape(RoundedRectangle(cornerRadius: 12))
            }
        }
    }

    private func blendshapeRow(for shape: BlendshapeMetric) -> some View {
        let clamped: CGFloat = CGFloat(Swift.min(Swift.max(shape.value, 0.0), 1.0))
        let pctText = String(format: "%3.0f%%", shape.value * 100.0)

        return HStack(spacing: 10) {
            Text(shape.label)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(HIGTheme.secondaryText)
                .frame(width: 96, alignment: .leading)
            GeometryReader { geo in
                ZStack(alignment: .leading) {
                    Capsule().fill(HIGTheme.wellSurface)
                    Capsule()
                        .fill(Color.purple)
                        .frame(width: Swift.max(4, geo.size.width * clamped))
                }
            }
            .frame(height: 8)
            Text(pctText)
                .font(.system(size: 11, weight: .bold, design: .monospaced))
                .foregroundStyle(HIGTheme.primaryText)
                .frame(width: 40, alignment: .trailing)
        }
    }

    private func formatLux(_ lux: Double) -> String {
        if lux >= 1000 { return String(format: "%.1f kLux", lux / 1000.0) }
        return String(format: "%.1f Lux", lux)
    }

    // MARK: Card 4 — Dual-Frequency GNSS, Compass & Solar Alignment

    private func gnssLocationCard(compact: Bool) -> some View {
        WidgetCard(id: .gnssLocation, layout: layout) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 12) {
                    MetricCell(label: "LATITUDE", value: location.latitude.map { String(format: "%.6f°", $0) } ?? "--")
                    MetricCell(label: "LONGITUDE", value: location.longitude.map { String(format: "%.6f°", $0) } ?? "--")
                }

                if !compact {
                    HStack(spacing: 12) {
                        MetricCell(label: "ALTITUDE (MSL)", value: location.altitudeMeters.map { String(format: "%.1f m", $0) } ?? "--")
                        MetricCell(label: "ACCURACY (H / V)", value: gnssAccuracyText)
                    }

                    HStack(spacing: 12) {
                        MetricCell(label: "GROUND SPEED", value: location.speedMps.map { String(format: "%.2f m/s", $0) } ?? "--")
                        MetricCell(label: "TRUE NORTH", value: location.trueHeadingDeg.map { String(format: "%.1f°", $0) } ?? "--")
                        MetricCell(label: "MAG NORTH", value: location.magneticHeadingDeg.map { String(format: "%.1f°", $0) } ?? "--")
                    }

                    if let sun = location.solarPosition, let heading = location.trueHeadingDeg {
                        solarAlignmentBanner(sun: sun, heading: heading)
                    }
                }
            }
        }
    }

    private var gnssAccuracyText: String {
        let h = location.horizontalAccuracyM.map { String(format: "±%.1fm", $0) } ?? "--"
        let v = location.verticalAccuracyM.map { String(format: "±%.1fm", $0) } ?? "--"
        return "\(h) / \(v)"
    }

    private func solarAlignmentBanner(sun: SolarPosition, heading: Double) -> some View {
        let wrapped = (sun.azimuthDeg - heading + 540.0).truncatingRemainder(dividingBy: 360.0)
        let diff = abs(wrapped - 180.0)
        let isAligned = diff < 12.0
        let message: String = isAligned
            ? String(format: "Pointing Directly Toward Sun Azimuth (%.0f°)", sun.azimuthDeg)
            : String(format: "Sun is %.0f° off current heading (Az %.0f° • El %.1f°)", diff, sun.azimuthDeg, sun.elevationDeg)

        return HStack(spacing: 8) {
            Image(systemName: isAligned ? "sun.max.fill" : "safari")
                .foregroundStyle(isAligned ? .yellow : .blue)
            Text(message)
                .font(.system(size: 12, weight: .medium))
                .foregroundStyle(isAligned ? .yellow : HIGTheme.secondaryText)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(HIGTheme.wellSurface)
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }

    // MARK: Card 5 — 9-Axis IMU, Seismograph, Magnetometer EMF & Barometer

    private func motionAndBarometerCard(compact: Bool) -> some View {
        let gText = String(format: "%.3f g", motion.totalG)
        let magText = String(format: "%.1f µT", motion.magMagnitudeUT)
        let baroText = motion.pressureKPa.map { String(format: "%.1f hPa", $0 * 10.0) } ?? "--"

        return WidgetCard(id: .motionIMU, layout: layout) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 12) {
                    MetricCell(label: "TOTAL G", value: gText)
                    MetricCell(label: "MAG FIELD", value: magText)
                    MetricCell(label: "BAROMETER", value: baroText)
                }

                if !compact {
                    imuOscilloscopeSection
                    imuDetailMetricsSection
                }
            }
        }
    }

    @ViewBuilder
    private var imuOscilloscopeSection: some View {
        Picker("Oscilloscope Channel", selection: $selectedIMUGraph) {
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
                color: motion.magMagnitudeUT > 120 ? .red : .cyan,
                title: "MAGNETOMETER EMF DETECTOR (µT)",
                unit: "µT"
            )
        } else {
            SparklineChartView(
                values: motion.pressureHistory.isEmpty ? [1013.2] : motion.pressureHistory,
                color: .blue,
                title: "BAROMETRIC PRESSURE TREND (hPa)",
                unit: "hPa"
            )
        }
    }

    private var imuDetailMetricsSection: some View {
        let accelText = String(format: "%.2f, %.2f, %.2f", motion.accelX, motion.accelY, motion.accelZ)
        let attText = String(format: "%.0f° / %.0f° / %.0f°", motion.rollDeg, motion.pitchDeg, motion.yawDeg)
        let relAltText = motion.relativeAltitudeM.map { String(format: "%+.2f m", $0) } ?? "--"
        let emfText = motion.magMagnitudeUT > 120 ? "HIGH SPIKE" : "Normal"

        return VStack(spacing: 12) {
            HStack(spacing: 12) {
                MetricCell(label: "ACCEL (X, Y, Z)", value: accelText)
                MetricCell(label: "ATTITUDE (R/P/Y)", value: attText)
            }
            HStack(spacing: 12) {
                MetricCell(label: "REL ALTITUDE", value: relAltText)
                MetricCell(label: "STEPS", value: "\(motion.steps)")
                MetricCell(label: "EMF ALERT", value: emfText)
            }
        }
    }

    // MARK: Card 6 — AirPods / Headphone 9-Axis Spatial IMU

    private func headphoneIMUCard(compact: Bool) -> some View {
        WidgetCard(id: .headphoneIMU, layout: layout) {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(headphone.statusText)
                            .font(.system(size: 12, design: .monospaced))
                            .foregroundStyle(headphone.isConnected ? .indigo : HIGTheme.secondaryText)
                        if headphone.isConnected {
                            Text(String(format: "Relative Yaw vs Phone: %+.0f°", headphone.yawDeg - motion.yawDeg))
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundStyle(HIGTheme.primaryText)
                        }
                    }
                    Spacer()
                    Button {
                        headphone.toggle()
                    } label: {
                        Text(headphone.isActive ? "Stop" : "Start")
                            .font(.system(size: 13, weight: .bold))
                            .padding(.horizontal, 14)
                            .frame(minWidth: HIGTheme.minTap, minHeight: HIGTheme.minTap)
                            .background(Color.indigo.opacity(0.26))
                            .foregroundStyle(.indigo)
                            .clipShape(Capsule())
                    }
                }

                if !compact {
                    HStack(spacing: 12) {
                        MetricCell(label: "HEAD PITCH", value: String(format: "%+.1f°", headphone.pitchDeg))
                        MetricCell(label: "HEAD ROLL", value: String(format: "%+.1f°", headphone.rollDeg))
                        MetricCell(label: "HEAD YAW", value: String(format: "%+.1f°", headphone.yawDeg))
                        MetricCell(label: "ACCEL", value: String(format: "%.2f g", headphone.headAccelG))
                    }
                }
            }
        }
    }

    // MARK: Card 7 — Acoustic FFT, SPL Sparkline & Audio Hardware Route

    private func acousticAnalyzerCard(compact: Bool) -> some View {
        WidgetCard(id: .acousticFFT, layout: layout) {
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

                // 24-Band FFT Spectrum
                HStack(alignment: .bottom, spacing: 3) {
                    ForEach(0..<audio.spectrumBars.count, id: \.self) { idx in
                        RoundedRectangle(cornerRadius: 2)
                            .fill(LinearGradient(colors: [.pink, .orange, .yellow], startPoint: .bottom, endPoint: .top))
                            .frame(height: max(4, CGFloat(audio.spectrumBars[idx]) * 74))
                    }
                }
                .frame(height: 78, alignment: .bottom)
                .frame(maxWidth: .infinity)
                .padding(8)
                .background(HIGTheme.wellSurface)
                .clipShape(RoundedRectangle(cornerRadius: 12))

                HStack(spacing: 12) {
                    MetricCell(label: "RMS LEVEL", value: String(format: "%.1f dBFS", audio.rmsDBFS))
                    MetricCell(label: "EST. SPL", value: String(format: "%.1f dB", audio.estimatedSPL))
                    MetricCell(label: "PEAK FREQ", value: String(format: "%.0f Hz", audio.dominantFrequencyHz))
                }

                if !compact {
                    SparklineChartView(
                        values: audio.splHistory,
                        color: .pink,
                        title: "SOUND PRESSURE HISTORY (dB SPL)",
                        unit: "dB"
                    )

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

    // MARK: Card 8 — Taptic Engine Resonance Lab

    private func tapticResonanceCard(compact: Bool) -> some View {
        WidgetCard(id: .tapticLab, layout: layout) {
            VStack(alignment: .leading, spacing: 12) {
                Text(taptic.statusText)
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundStyle(HIGTheme.secondaryText)

                HStack(spacing: 10) {
                    Button {
                        taptic.fireTransientPulse()
                    } label: {
                        Label("Fire Pulse", systemImage: "bolt.horizontal.fill")
                            .font(.system(size: 13, weight: .bold))
                            .frame(maxWidth: .infinity, minHeight: HIGTheme.minTap)
                            .background(Color.yellow.opacity(0.22))
                            .foregroundStyle(.yellow)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                    }

                    Button {
                        taptic.fireResonanceSweep()
                    } label: {
                        Label("1.4s Sweep", systemImage: "waveform")
                            .font(.system(size: 13, weight: .bold))
                            .frame(maxWidth: .infinity, minHeight: HIGTheme.minTap)
                            .background(Color.orange.opacity(0.24))
                            .foregroundStyle(.orange)
                            .clipShape(RoundedRectangle(cornerRadius: 12))
                    }
                }

                if !compact {
                    VStack(spacing: 8) {
                        HStack {
                            Text(String(format: "Intensity: %.0f%%", taptic.intensity * 100))
                                .font(.system(size: 12, weight: .semibold, design: .monospaced))
                                .foregroundStyle(HIGTheme.primaryText)
                            Spacer()
                        }
                        Slider(value: $taptic.intensity, in: 0.1...1.0)
                            .tint(.yellow)

                        HStack {
                            Text(String(format: "Sharpness: %.0f%%", taptic.sharpness * 100))
                                .font(.system(size: 12, weight: .semibold, design: .monospaced))
                                .foregroundStyle(HIGTheme.primaryText)
                            Spacer()
                        }
                        Slider(value: $taptic.sharpness, in: 0.0...1.0)
                            .tint(.orange)
                    }

                    SparklineChartView(
                        values: motion.seismographHistory,
                        color: .yellow,
                        title: "LIVE ACCELEROMETER RESPONSE (g)",
                        unit: "g"
                    )
                }
            }
        }
    }

    // MARK: Card 9 — Per-Core CPU, Live Network Speedometer, RAM & ProMotion Hz

    private func computeAndNetworkCard(compact: Bool) -> some View {
        WidgetCard(id: .computeNet, layout: layout) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 12) {
                    MetricCell(label: "CPU AVG", value: String(format: "%.1f%%", sysRadio.averageCPUUsagePct))
                    MetricCell(label: "NET DOWN", value: formatBandwidth(sysRadio.downloadKBps))
                    MetricCell(label: "NET UP", value: formatBandwidth(sysRadio.uploadKBps))
                }

                if !compact {
                    // Per-Core CPU Bars (A17 Pro 6 Cores)
                    if !sysRadio.perCoreCPUUsage.isEmpty {
                        perCoreCPUBars
                    }

                    SparklineChartView(
                        values: sysRadio.downloadHistory,
                        color: .mint,
                        title: "LIVE DOWNLOAD THROUGHPUT (KB/s)",
                        unit: "KB/s"
                    )

                    HStack(spacing: 12) {
                        MetricCell(label: "PROMOTION LIVE", value: "\(sysRadio.liveRefreshRateHz) / \(sysRadio.maxRefreshRateHz) Hz")
                        MetricCell(label: "RAM USED", value: String(format: "%.1f / %.0f GB", sysRadio.ramUsedGB, sysRadio.ramTotalGB))
                        MetricCell(label: "UPTIME", value: sysRadio.systemUptimeText)
                    }

                    HStack(spacing: 12) {
                        MetricCell(label: "APP MEMORY", value: String(format: "%.1f MB", sysRadio.memoryFootprintMB))
                        MetricCell(label: "STORAGE FREE", value: String(format: "%.1f / %.0f GB", sysRadio.freeStorageGB, sysRadio.totalStorageGB))
                        MetricCell(label: "BRIGHTNESS", value: "\(sysRadio.screenBrightnessPct)%")
                    }
                }
            }
        }
    }

    private var perCoreCPUBars: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("PER-CORE CPU LOAD (\(sysRadio.perCoreCPUUsage.count) CORES)")
                .font(.system(size: 11, weight: .bold, design: .monospaced))
                .foregroundStyle(HIGTheme.secondaryText)

            HStack(spacing: 6) {
                ForEach(0..<sysRadio.perCoreCPUUsage.count, id: \.self) { idx in
                    let usage = sysRadio.perCoreCPUUsage[idx]
                    VStack(spacing: 4) {
                        GeometryReader { geo in
                            ZStack(alignment: .bottom) {
                                RoundedRectangle(cornerRadius: 4).fill(HIGTheme.wellSurface)
                                RoundedRectangle(cornerRadius: 4)
                                    .fill(cpuBarColor(usage))
                                    .frame(height: max(4, geo.size.height * CGFloat(usage)))
                            }
                        }
                        .frame(height: 54)
                        Text("C\(idx + 1)")
                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                            .foregroundStyle(HIGTheme.secondaryText)
                    }
                }
            }
        }
    }

    private func cpuBarColor(_ usage: Double) -> Color {
        if usage > 0.75 { return .red }
        if usage > 0.45 { return .orange }
        return .mint
    }

    private func rssiColor(_ rssi: Int) -> Color {
        if rssi > -60 { return .green }
        if rssi > -80 { return .yellow }
        return HIGTheme.secondaryText
    }

    private func formatBandwidth(_ kbps: Double) -> String {
        if kbps >= 1024 { return String(format: "%.2f MB/s", kbps / 1024.0) }
        return String(format: "%.1f KB/s", kbps)
    }

    // MARK: Card 10 — Radios, BLE 5.3 Scanner, Local Bonjour Radar & Proximity

    private func radiosAndSystemCard(compact: Bool) -> some View {
        WidgetCard(id: .radiosBLE, layout: layout) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 12) {
                    MetricCell(label: "NETWORK", value: "\(sysRadio.interfaceType) (\(sysRadio.networkStatus))")
                    MetricCell(label: "LOCAL IP", value: sysRadio.localIPAddress)
                    MetricCell(label: "CELLULAR", value: sysRadio.cellularTech)
                }

                if !compact {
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

    private var bleScannerSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("BLUETOOTH 5.3 SCANNER")
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .foregroundStyle(.teal)
                    Text("\(sysRadio.bleStateText) • \(sysRadio.nearbyPeripherals.count) nearby")
                        .font(.system(size: 12))
                        .foregroundStyle(HIGTheme.secondaryText)
                }
                Spacer()
                Button {
                    sysRadio.toggleBLEScan()
                } label: {
                    Text(sysRadio.isBLEScanning ? "Stop" : "Scan BLE")
                        .font(.system(size: 13, weight: .bold))
                        .padding(.horizontal, 14)
                        .frame(minWidth: HIGTheme.minTap, minHeight: HIGTheme.minTap)
                        .background(Color.teal.opacity(0.22))
                        .foregroundStyle(.teal)
                        .clipShape(Capsule())
                }
            }

            if !sysRadio.nearbyPeripherals.isEmpty {
                VStack(spacing: 6) {
                    ForEach(sysRadio.nearbyPeripherals.prefix(5)) { dev in
                        HStack {
                            Text(dev.name)
                                .font(.system(size: 12, design: .monospaced))
                                .foregroundStyle(HIGTheme.primaryText)
                                .lineLimit(1)
                            Spacer()
                            Text("\(dev.rssi) dBm")
                                .font(.system(size: 12, weight: .bold, design: .monospaced))
                                .foregroundStyle(rssiColor(dev.rssi))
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
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("LOCAL BONJOUR / MATTER RADAR")
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                        .foregroundStyle(.cyan)
                    Text(sysRadio.bonjourStatus)
                        .font(.system(size: 12))
                        .foregroundStyle(HIGTheme.secondaryText)
                }
                Spacer()
                Button {
                    sysRadio.toggleBonjourScan()
                } label: {
                    Text(sysRadio.isBonjourScanning ? "Stop" : "Scan LAN")
                        .font(.system(size: 13, weight: .bold))
                        .padding(.horizontal, 14)
                        .frame(minWidth: HIGTheme.minTap, minHeight: HIGTheme.minTap)
                        .background(Color.cyan.opacity(0.22))
                        .foregroundStyle(.cyan)
                        .clipShape(Capsule())
                }
            }

            if !sysRadio.localServices.isEmpty {
                VStack(spacing: 6) {
                    ForEach(sysRadio.localServices.prefix(6)) { svc in
                        HStack {
                            Text(svc.name)
                                .font(.system(size: 12, design: .monospaced))
                                .foregroundStyle(HIGTheme.primaryText)
                                .lineLimit(1)
                            Spacer()
                            Text(svc.type)
                                .font(.system(size: 11, weight: .bold, design: .monospaced))
                                .padding(.horizontal, 8)
                                .padding(.vertical, 3)
                                .background(Color.cyan.opacity(0.18))
                                .foregroundStyle(.cyan)
                                .clipShape(Capsule())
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
        Toggle(isOn: $sysRadio.proximityEnabled) {
            VStack(alignment: .leading, spacing: 3) {
                Text("Infrared Proximity Test (Dims Screen)")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundStyle(HIGTheme.primaryText)
                Text(sysRadio.proximityTriggered ? "OBJECT DETECTED NEAR EARPIECE" : "Clear")
                    .font(.system(size: 12, design: .monospaced))
                    .foregroundStyle(sysRadio.proximityTriggered ? .red : HIGTheme.secondaryText)
            }
        }
        .frame(minHeight: HIGTheme.minTap)
        .tint(.teal)
    }

    // MARK: Formatting Helpers

    private func thermalLabel(_ state: ProcessInfo.ThermalState) -> String {
        switch state {
        case .nominal:  return "Nominal"
        case .fair:     return "Fair"
        case .serious:  return "Serious"
        case .critical: return "Critical"
        @unknown default: return "Unknown"
        }
    }

    private func thermalColor(_ state: ProcessInfo.ThermalState) -> Color {
        switch state {
        case .nominal:  return .green
        case .fair:     return .yellow
        case .serious:  return .orange
        case .critical: return .red
        @unknown default: return .gray
        }
    }
}

// MARK: - 12. Widget Arrangement & Customization Screen (Drag-to-Reorder + Toggle)

struct CustomizeWidgetsSheet: View {
    @ObservedObject var layout: DashboardLayoutStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    ForEach(DashboardPreset.allCases) { preset in
                        Button {
                            layout.applyPreset(preset)
                        } label: {
                            HStack {
                                Text(preset.rawValue)
                                    .font(.system(size: 15, weight: .medium))
                                    .foregroundStyle(HIGTheme.primaryText)
                                Spacer()
                                Image(systemName: "wand.and.stars")
                                    .foregroundStyle(.cyan)
                            }
                            .frame(minHeight: HIGTheme.minTap)
                        }
                    }
                } header: {
                    Text("Quick Presets")
                }

                Section {
                    ForEach($layout.widgets) { $item in
                        HStack(spacing: 12) {
                            Image(systemName: item.id.icon)
                                .font(.system(size: 16, weight: .bold))
                                .foregroundStyle(item.id.accent)
                                .frame(width: 34, height: 34)
                                .background(item.id.accent.opacity(0.18))
                                .clipShape(RoundedRectangle(cornerRadius: 8))

                            VStack(alignment: .leading, spacing: 3) {
                                Text(item.id.title)
                                    .font(.system(size: 14, weight: .semibold))
                                    .foregroundStyle(HIGTheme.primaryText)
                                Text(item.id.subtitle)
                                    .font(.system(size: 12))
                                    .foregroundStyle(HIGTheme.secondaryText)
                                    .lineLimit(1)
                            }

                            Spacer(minLength: 8)

                            Button {
                                item.isCompact.toggle()
                            } label: {
                                Text(item.isCompact ? "Mini" : "Full")
                                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                                    .padding(.horizontal, 9)
                                    .frame(minWidth: 44, minHeight: 34)
                                    .background(Color.white.opacity(0.1))
                                    .foregroundStyle(HIGTheme.primaryText)
                                    .clipShape(Capsule())
                            }
                            .buttonStyle(.borderless)

                            Toggle("", isOn: $item.isEnabled)
                                .labelsHidden()
                                .tint(item.id.accent)
                        }
                        .frame(minHeight: 54)
                    }
                    .onMove { indices, newOffset in
                        layout.move(from: indices, to: newOffset)
                    }
                } header: {
                    Text("Drag Handles to Reorder • Toggle Sensors On/Off")
                } footer: {
                    Text("Your custom widget order, visibility, and Mini/Full size preferences are saved automatically.")
                        .font(.system(size: 12))
                }
            }
            .environment(\.editMode, .constant(.active))
            .navigationTitle("Customize Widgets")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Button("Reset") {
                        layout.resetDefaults()
                    }
                    .frame(minWidth: HIGTheme.minTap, minHeight: HIGTheme.minTap)
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") {
                        dismiss()
                    }
                    .font(.headline)
                    .frame(minWidth: HIGTheme.minTap, minHeight: HIGTheme.minTap)
                }
            }
        }
    }
}

// MARK: - 13. Black-Box Telemetry Recorder & ShareLink Export Sheet

struct TelemetryRecorderSheet: View {
    @ObservedObject var recorder: TelemetryRecorderManager
    let onToggleRecord: () -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                VStack(spacing: 8) {
                    Image(systemName: recorder.isRecording ? "record.circle.fill" : "doc.text.magnifyingglass")
                        .font(.system(size: 46))
                        .foregroundStyle(recorder.isRecording ? .red : .cyan)
                    Text(recorder.isRecording ? "Recording Synchronized Sensors" : "Black-Box Telemetry Logger")
                        .font(.title3.bold())
                        .foregroundStyle(HIGTheme.primaryText)
                    Text("Logs Atomic Timestamp, GPS, Barometer, IMU, LiDAR, Lux, SPL, CPU, Network, and Wattage at 2 Hz.")
                        .font(.subheadline)
                        .foregroundStyle(HIGTheme.secondaryText)
                        .multilineTextAlignment(.center)
                        .lineSpacing(3)
                }
                .padding(.top, 12)

                HStack(spacing: 16) {
                    MetricCell(label: "STATUS", value: recorder.isRecording ? "Recording" : "Standby")
                    MetricCell(label: "CAPTURED ROWS", value: "\(recorder.samples.count)")
                }
                .padding(16)
                .background(HIGTheme.cardSurface)
                .clipShape(RoundedRectangle(cornerRadius: 16))

                Button {
                    onToggleRecord()
                } label: {
                    Label(
                        recorder.isRecording ? "Stop Recording" : "Start Recording Session",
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
                        ShareLink(item: csvURL) {
                            Label("Export CSV Spreadsheet", systemImage: "tablecells")
                                .font(.system(size: 15, weight: .semibold))
                                .frame(maxWidth: .infinity, minHeight: 48)
                                .background(Color.green.opacity(0.22))
                                .foregroundStyle(.green)
                                .clipShape(RoundedRectangle(cornerRadius: 12))
                        }

                        ShareLink(item: jsonURL) {
                            Label("Export Raw JSON Log", systemImage: "curlybraces")
                                .font(.system(size: 15, weight: .semibold))
                                .frame(maxWidth: .infinity, minHeight: 48)
                                .background(Color.orange.opacity(0.22))
                                .foregroundStyle(.orange)
                                .clipShape(RoundedRectangle(cornerRadius: 12))
                        }

                        Button(role: .destructive) {
                            recorder.clearRecording()
                        } label: {
                            Text("Clear Session Data")
                                .font(.system(size: 14, weight: .semibold))
                                .frame(maxWidth: .infinity, minHeight: HIGTheme.minTap)
                        }
                    }
                }

                Spacer()
            }
            .padding(20)
            .background(HIGTheme.canvas.ignoresSafeArea())
            .navigationTitle("Telemetry Logger")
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

// MARK: - 14. Reusable Apple HIG Telemetry Components

/// Standardized widget card with a 44×44pt per-widget action menu (Move Up/Down, Compact/Full, Hide).
struct WidgetCard<Content: View>: View {
    let id: SensorWidgetID
    @ObservedObject var layout: DashboardLayoutStore
    @ViewBuilder let content: Content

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
    }
}

/// Live Canvas oscilloscope sparkline chart (strictly ≥11pt labels, zero external dependencies).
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
                    .monospacedDigit()
                    .foregroundStyle(color)
            }

            Canvas { context, size in
                guard values.count >= 2 else { return }
                let span: Double = Swift.max(maxVal - minVal, 1e-4)
                let stepX: CGFloat = size.width / CGFloat(values.count - 1)
                let usableHeight: CGFloat = size.height - 6.0

                var linePath = Path()
                var fillPath = Path()

                for (index, val) in values.enumerated() {
                    let x: CGFloat = CGFloat(index) * stepX
                    let normY: Double = (val - minVal) / span
                    let y: CGFloat = size.height - (CGFloat(normY) * usableHeight + 3.0)

                    if index == 0 {
                        linePath.move(to: CGPoint(x: x, y: y))
                        fillPath.move(to: CGPoint(x: x, y: size.height))
                        fillPath.addLine(to: CGPoint(x: x, y: y))
                    } else {
                        linePath.addLine(to: CGPoint(x: x, y: y))
                        fillPath.addLine(to: CGPoint(x: x, y: y))
                    }
                }

                fillPath.addLine(to: CGPoint(x: size.width, y: size.height))
                fillPath.closeSubpath()

                context.fill(
                    fillPath,
                    with: .linearGradient(
                        Gradient(colors: [color.opacity(0.32), color.opacity(0.02)]),
                        startPoint: .zero,
                        endPoint: CGPoint(x: 0, y: size.height)
                    )
                )
                context.stroke(linePath, with: .color(color), lineWidth: 2)
            }
            .frame(height: 54)
        }
        .padding(10)
        .background(HIGTheme.wellSurface)
        .clipShape(RoundedRectangle(cornerRadius: 12))
    }
}

struct MetricCell: View {
    let label: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label)
                .font(.system(size: 11, weight: .bold, design: .monospaced))
                .foregroundStyle(HIGTheme.secondaryText)
                .lineLimit(1)
            Text(value)
                .font(.system(size: 14, weight: .semibold, design: .monospaced))
                .monospacedDigit()
                .foregroundStyle(HIGTheme.primaryText)
                .lineLimit(1)
                .minimumScaleFactor(0.8)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct StatusPill: View {
    let icon: String
    let text: String
    let color: Color

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: icon)
                .font(.system(size: 12, weight: .bold))
            Text(text)
                .font(.system(size: 12, weight: .semibold, design: .monospaced))
                .monospacedDigit()
        }
        .padding(.horizontal, 10)
        .frame(minHeight: 36)
        .background(color.opacity(0.18))
        .foregroundStyle(color)
        .clipShape(Capsule())
    }
}
