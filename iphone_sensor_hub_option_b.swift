// ============================================================================
// iPhone Sensor Hub — Option B (Personal Xcode Build for iPhone 15 Pro)
// ============================================================================
// Single-file, self-contained SwiftUI application targeting iOS 17.0+.
//
// Features included:
//   1. Atomic Time (Live SNTP UDP client synced to Stratum 1 servers + monotonic clock)
//   2. Power & PMU Telemetry (Dynamic IOKit/IOHID private API hooks for live
//      wattage, voltage, amperage, USB-C adapter profile, and PMU thermal
//      sensors, with automatic sandbox-safe fallback to public APIs)
//   3. Optical & Depth Hub (Conflict-free mode switcher):
//        - Live LiDAR Float32 Depth Bitmap (Turbo thermal colormap + center reticle)
//        - 4-Lens Photometer Sweep (Measures Lux, EV100, ISO, Shutter, WB Kelvin
//          for Main, Ultra Wide, 3x Telephoto, and Front TrueDepth lenses)
//        - Dual Live Multi-Cam (Simultaneous Rear + Front Lux metering)
//   4. Precision Dual-Frequency GNSS & Compass (CoreLocation + GPS Satellite Time)
//   5. Motion, IMU, Magnetometer, Barometer & Pedometer (CoreMotion)
//   6. Acoustic Analyzer (AVAudioEngine + Accelerate vDSP 24-band FFT + dBFS)
//   7. Radios, BLE RSSI Scanner & Hardware Diagnostics (CoreBluetooth, Network,
//      CoreTelephony, Darwin mach memory/CPU, opt-in Proximity sensor)
// ============================================================================

import SwiftUI
import Combine
import CoreLocation
import CoreMotion
import ARKit
import AVFoundation
import Accelerate
import CoreBluetooth
import CoreTelephony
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

// MARK: - 1. Atomic Time Manager (SNTP UDP + Monotonic Drift Tracking)

/// Queries an NTP server over UDP (port 123) to measure clock offset against
/// atomic time, then anchors the offset to `CACurrentMediaTime()` so the UI
/// ticks smoothly with millisecond accuracy without constant network traffic.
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
        // Update at 30Hz for crisp millisecond display with minimal CPU overhead
        displayTimer = Timer.scheduledTimer(withTimeInterval: 1.0 / 30.0, repeats: true) { [weak self] _ in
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

    /// Performs a lightweight SNTPv4 UDP handshake against the selected server.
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

            // 48-byte NTPv4 client request packet (LI=0, VN=4, Mode=3 -> 0x23)
            var request = Data(count: 48)
            request[0] = 0x23

            var hasCompleted = false
            let timeoutItem = DispatchWorkItem {
                guard !hasCompleted else { return }
                hasCompleted = true
                connection.cancel()
                Task { @MainActor in
                    self.syncStatus = "Timeout (Using System Clock)"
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

                            // Parse NTP packet fields
                            let stratumVal = Int(data[1])
                            let t2Unix = Self.parseNTPTimestamp(data: data, offset: 32)
                            let t3Unix = Self.parseNTPTimestamp(data: data, offset: 40)

                            // Standard RFC 5905 delay and clock offset formulas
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
                                self.syncStatus = "Locked (Stratum \(stratumVal))"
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

    /// Converts an 8-byte big-endian NTP timestamp (epoch 1900) into Unix epoch seconds (1970).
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

// MARK: - 2. Power & Private PMU Telemetry Manager (Option B: Dynamic IOKit / IOHID)

struct ThermalSensorReading: Identifiable {
    let id: String
    let name: String
    let celsius: Double
}

/// Option B Power Manager:
/// Dynamically loads `IOKit.framework` at runtime using `dlopen` / `dlsym`
/// (zero private SDK headers or bridging headers required) to query:
///   - `AppleSmartBattery` / `IOPMPowerSource` (voltage, amperage, net watts,
///     USB-C PD adapter wattage/voltage/current, cycle count, health, temp)
///   - `IOHIDEventSystemClient` (internal PMU die/battery/NAND temperature probes)
///
/// If a newer iOS sandbox blocks private IOKit access on a non-jailbroken device,
/// it catches the failure gracefully and automatically computes an estimated
/// wattage using 5%-step transitions against the iPhone 15 Pro's 12.70 Wh cell.
@MainActor
final class PowerTelemetryManager: ObservableObject {
    // Public API metrics (always available)
    @Published var batteryLevelPercent: Int = 0
    @Published var batteryStateText: String = "Unknown"
    @Published var isLowPowerMode: Bool = false
    @Published var thermalState: ProcessInfo.ThermalState = .nominal

    // Option B Private IOKit metrics (when accessible)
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

    // Private IOHID PMU Thermal Sensors
    @Published var hidStatus: String = "Probing IOHID..."
    @Published var thermalSensors: [ThermalSensorReading] = []

    // Fallback public wattage estimator (iPhone 15 Pro ~ 12.70 Wh)
    @Published var estimatedPublicWatts: Double? = nil
    @Published var isActive: Bool = true

    private var pollTimer: Timer?
    private var lastObservedLevel: Float = -1
    private var lastLevelChangeDate: Date? = nil
    private let iPhone15ProWattHours: Double = 12.70

    // Dynamic IOKit function pointer signatures
    private typealias IOServiceMatchingFn = @convention(c) (UnsafePointer<CChar>) -> CFMutableDictionary?
    private typealias IOServiceGetMatchingServiceFn = @convention(c) (mach_port_t, CFDictionary?) -> UInt32
    private typealias IORegistryEntryCreateCFPropertiesFn = @convention(c) (
        UInt32,
        UnsafeMutablePointer<Unmanaged<CFMutableDictionary>?>,
        CFAllocator?,
        UInt32
    ) -> kern_return_t
    private typealias IOObjectReleaseFn = @convention(c) (UInt32) -> kern_return_t

    // Dynamic IOHID function pointer signatures
    private typealias IOHIDEventSystemClientCreateFn = @convention(c) (CFAllocator?) -> Unmanaged<CFTypeRef>?
    private typealias IOHIDEventSystemClientSetMatchingFn = @convention(c) (CFTypeRef, CFDictionary) -> Void
    private typealias IOHIDEventSystemClientCopyServicesFn = @convention(c) (CFTypeRef) -> Unmanaged<CFArray>?
    private typealias IOHIDServiceClientCopyPropertyFn = @convention(c) (CFTypeRef, CFString) -> Unmanaged<CFTypeRef>?
    private typealias IOHIDServiceClientCopyEventFn = @convention(c) (CFTypeRef, Int64, Int32, Int64) -> Unmanaged<CFTypeRef>?
    private typealias IOHIDEventGetFloatValueFn = @convention(c) (CFTypeRef, UInt32) -> Double

    private var ioKitHandle: UnsafeMutableRawPointer?

    init() {
        UIDevice.current.isBatteryMonitoringEnabled = true
        ioKitHandle = dlopen("/System/Library/Frameworks/IOKit.framework/IOKit", RTLD_NOW)
        start()
    }

    deinit {
        if let handle = ioKitHandle {
            dlclose(handle)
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
        // 1. Always read public UIKit / ProcessInfo metrics
        let level = UIDevice.current.batteryLevel
        batteryLevelPercent = level >= 0 ? Int((level * 100.0).rounded()) : -1
        isLowPowerMode = ProcessInfo.processInfo.isLowPowerModeEnabled
        thermalState = ProcessInfo.processInfo.thermalState

        switch UIDevice.current.batteryState {
        case .unplugged: batteryStateText = "Discharging"
        case .charging:  batteryStateText = "Charging"
        case .full:      batteryStateText = "Full"
        default:         batteryStateText = "Unknown"
        }

        // Track 5% public transitions for fallback wattage estimation
        if level >= 0 {
            if lastObservedLevel < 0 {
                lastObservedLevel = level
                lastLevelChangeDate = Date()
            } else if abs(level - lastObservedLevel) >= 0.01, let prevDate = lastLevelChangeDate {
                let dtHours = Date().timeIntervalSince(prevDate) / 3600.0
                if dtHours > 0.001 {
                    let deltaWh = Double(level - lastObservedLevel) * iPhone15ProWattHours
                    estimatedPublicWatts = deltaWh / dtHours
                }
                lastObservedLevel = level
                lastLevelChangeDate = Date()
            }
        }

        // 2. Attempt Option B Private IOKit SmartBattery Read
        readPrivateIOKitBattery()

        // 3. Attempt Option B Private IOHID PMU Thermal Read
        readPrivateIOHIDThermals()
    }

    /// Queries `AppleSmartBattery` (or fallback `IOPMPowerSource`) via dynamic `IOKit`.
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

        // Try AppleSmartBattery first, then generic IOPMPowerSource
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
            ioKitStatus = "Sandbox Blocked (iOS restricts AppleSmartBattery without private entitlement) — Using Fallback"
            return
        }
        defer { _ = ioObjectRelease(service) }

        var propsUnmanaged: Unmanaged<CFMutableDictionary>?
        let kr = ioRegistryEntryCreateCFProperties(service, &propsUnmanaged, kCFAllocatorDefault, 0)
        guard kr == KERN_SUCCESS, let props = propsUnmanaged?.takeRetainedValue() as? [String: Any] else {
            hasDirectIOKitData = false
            ioKitStatus = "IOKit read denied (kern_return \(kr)) — Using Fallback"
            return
        }

        hasDirectIOKitData = true
        ioKitStatus = "Live Hardware Read (\(matchedName))"

        // Extract battery electrical properties
        if let mv = props["Voltage"] as? Double {
            batteryVoltageV = mv / 1000.0
        } else if let mv = props["Voltage"] as? Int {
            batteryVoltageV = Double(mv) / 1000.0
        }

        // InstantAmperage is signed (positive = charging, negative = discharging)
        let rawAmps = (props["InstantAmperage"] as? Int) ?? (props["Amperage"] as? Int)
        if let rawAmps {
            batteryAmperageMA = Double(rawAmps)
            if let v = batteryVoltageV {
                batteryNetWatts = v * (Double(rawAmps) / 1000.0)
            }
        }

        if let rawTemp = props["Temperature"] as? Int {
            // AppleSmartBattery reports temperature in centi-degrees Celsius (e.g., 3120 = 31.20 C)
            batteryTempC = Double(rawTemp) / 100.0
        }

        cycleCount = props["CycleCount"] as? Int
        designCapacityMAh = props["DesignCapacity"] as? Int
        nominalMaxCapacityMAh = (props["NominalChargeCapacity"] as? Int) ?? (props["AppleRawMaxCapacity"] as? Int)

        // Extract USB-C / MagSafe Charger AdapterDetails dictionary
        if let adapter = props["AdapterDetails"] as? [String: Any] {
            if let w = adapter["Watts"] as? Double {
                adapterWatts = w
            } else if let w = adapter["Watts"] as? Int {
                adapterWatts = Double(w)
            }
            if let av = adapter["AdapterVoltage"] as? Int {
                adapterVoltageV = Double(av) / 1000.0
            }
            if let ac = adapter["Current"] as? Int {
                adapterCurrentA = Double(ac) / 1000.0
            }
            adapterDescription = adapter["Description"] as? String ?? adapter["Name"] as? String
        } else {
            adapterWatts = nil
            adapterVoltageV = nil
            adapterCurrentA = nil
            adapterDescription = nil
        }
    }

    /// Queries internal PMU thermal sensors via dynamic `IOHIDEventSystemClient`.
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
            hidStatus = "IOHID symbols unavailable"
            return
        }

        let createClient = unsafeBitCast(createSym, to: IOHIDEventSystemClientCreateFn.self)
        let setMatching = unsafeBitCast(setMatchSym, to: IOHIDEventSystemClientSetMatchingFn.self)
        let copyServices = unsafeBitCast(copyServicesSym, to: IOHIDEventSystemClientCopyServicesFn.self)
        let copyProperty = unsafeBitCast(copyPropSym, to: IOHIDServiceClientCopyPropertyFn.self)
        let copyEvent = unsafeBitCast(copyEventSym, to: IOHIDServiceClientCopyEventFn.self)
        let getFloatValue = unsafeBitCast(getFloatSym, to: IOHIDEventGetFloatValueFn.self)

        guard let client = createClient(kCFAllocatorDefault)?.takeRetainedValue() else {
            hidStatus = "IOHID client blocked by sandbox"
            return
        }

        // Apple HID thermal page = 0xff00, usage = 5
        let matching: [String: Any] = [
            "PrimaryUsagePage": 0xff00,
            "PrimaryUsage": 5
        ]
        setMatching(client, matching as CFDictionary)

        guard let servicesArray = copyServices(client)?.takeRetainedValue() as? [AnyObject], !servicesArray.isEmpty else {
            hidStatus = "PMU Thermals Sandbox-Restricted (Using ProcessInfo ThermalState)"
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
        hidStatus = readings.isEmpty ? "No readable HID thermal probes" : "Live (\(readings.count) PMU probes)"
    }
}

// MARK: - 3. Precision Dual-Frequency GNSS & Compass Manager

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

// MARK: - 4. Optical & Depth Hub (LiDAR Bitmap + 4-Lens Lux Photometer + Dual Live)

enum OpticalMode: String, CaseIterable, Identifiable {
    case lidarBitmap = "LiDAR Depth"
    case fourLensSweep = "4-Lens Lux"
    case dualLive = "Dual Live"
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

/// Manages exclusive optical hardware cleanly so ARKit (LiDAR) and AVFoundation
/// (multi-camera photometer) never fight over the camera pipeline.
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
    @Published var isLiDARSupported: Bool = ARWorldTrackingConfiguration.supportsFrameSemantics(.sceneDepth)

    // Per-Camera Light Intensity (Lux) outputs
    @Published var lensReadings: [String: CameraPhotometerReading] = [:]
    @Published var activeSweepLensName: String = "--"
    @Published var isMultiCamSupported: Bool = AVCaptureMultiCamSession.isMultiCamSupported

    private var arSession: ARSession?
    private var captureSession: AVCaptureSession?
    private var activeCaptureDevices: [(id: String, label: String, posLabel: String, device: AVCaptureDevice)] = []

    private let cameraQueue = DispatchQueue(label: "com.sensorhub.optical", qos: .userInitiated)
    private let depthRenderLock = NSLock()
    private var lastDepthRenderTime: TimeInterval = 0
    private var sweepTimer: Timer?
    private var sampleTimer: Timer?
    private var sweepIndex: Int = 0

    // Ordered list of iPhone 15 Pro physical lenses
    private struct LensSpec {
        let id: String
        let label: String
        let posLabel: String
        let type: AVCaptureDevice.DeviceType
        let position: AVCaptureDevice.Position
    }

    private let allLenses: [LensSpec] = [
        LensSpec(id: "back-wide",  label: "Main (24mm)",       posLabel: "Rear",  type: .builtInWideAngleCamera,  position: .back),
        LensSpec(id: "back-ultra", label: "Ultra Wide (13mm)", posLabel: "Rear",  type: .builtInUltraWideCamera,  position: .back),
        LensSpec(id: "back-tele",  label: "Telephoto (77mm)",  posLabel: "Rear",  type: .builtInTelephotoCamera,  position: .back),
        LensSpec(id: "front-true", label: "TrueDepth Front",   posLabel: "Front", type: .builtInWideAngleCamera,  position: .front)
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

        // Request camera permission cleanly before starting pipelines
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
        case .lidarBitmap:
            startLiDAR()
        case .fourLensSweep:
            startFourLensSweep()
        case .dualLive:
            startDualLiveMultiCam()
        case .off:
            break
        }
    }

    func stopAllHardware() {
        sweepTimer?.invalidate()
        sweepTimer = nil
        sampleTimer?.invalidate()
        sampleTimer = nil

        arSession?.pause()
        arSession = nil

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

    // MARK: Mode A — LiDAR Depth Bitmap via ARKit

    private func startLiDAR() {
        guard ARWorldTrackingConfiguration.isSupported else {
            statusMessage = "ARKit not supported on this device"
            return
        }
        guard ARWorldTrackingConfiguration.supportsFrameSemantics(.sceneDepth) else {
            statusMessage = "LiDAR Scanner not available on this model"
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
        statusMessage = "LiDAR Live (Float32 Depth Map)"
    }

    nonisolated func session(_ session: ARSession, didUpdate frame: ARFrame) {
        let now = CACurrentMediaTime()
        depthRenderLock.lock()
        let shouldRender = (now - lastDepthRenderTime) >= (1.0 / 15.0)
        if shouldRender { lastDepthRenderTime = now }
        depthRenderLock.unlock()

        guard shouldRender else { return }

        let lumens = frame.lightEstimate.map { Double($0.ambientIntensity) }
        let kelvin = frame.lightEstimate.map { Double($0.ambientColorTemperature) }

        guard let depthData = frame.smoothedSceneDepth ?? frame.sceneDepth else {
            Task { @MainActor in
                self.arAmbientLumens = lumens
                self.arColorTempKelvin = kelvin
            }
            return
        }

        let depthBuffer = depthData.depthMap
        let rendered = Self.renderDepthBitmap(from: depthBuffer)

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

    /// Converts a `kCVPixelFormatType_DepthFloat32` CVPixelBuffer into a color-mapped
    /// UIImage using a Turbo-inspired thermal palette (Red/Yellow = Close, Blue/Purple = Far).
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

        // Center pixel depth
        let centerIdx = (height / 2) * floatsPerRow + (width / 2)
        let centerD = floatPtr[centerIdx]

        // Range for heatmap mapping (0.25m to 5.0m)
        let minRange: Float = 0.25
        let maxRange: Float = 5.0

        for y in 0..<height {
            let rowOffset = y * floatsPerRow
            let outRowOffset = y * width * 4
            for x in 0..<width {
                let d = floatPtr[rowOffset + x]
                let outIdx = outRowOffset + x * 4

                if d.isNaN || d.isInfinite || d <= 0.01 {
                    rgba[outIdx] = 12
                    rgba[outIdx + 1] = 14
                    rgba[outIdx + 2] = 20
                    rgba[outIdx + 3] = 255
                    continue
                }

                if d < minD { minD = d }
                if d > maxD { maxD = d }

                // Normalize so 1.0 = very close (hot), 0.0 = far (cool)
                let norm = 1.0 - min(max((d - minRange) / (maxRange - minRange), 0.0), 1.0)
                let (r, g, b) = turboColormap(norm)
                rgba[outIdx] = r
                rgba[outIdx + 1] = g
                rgba[outIdx + 2] = b
                rgba[outIdx + 3] = 255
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

        // LiDAR buffer is landscape-right natively; rotate to portrait orientation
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

    /// Lightweight perceptual heatmap (deep navy -> cyan -> green -> amber -> bright red/white).
    nonisolated private static func turboColormap(_ t: Float) -> (UInt8, UInt8, UInt8) {
        let x = min(max(t, 0.0), 1.0)
        let r: Float
        let g: Float
        let b: Float

        if x < 0.25 {
            let k = x / 0.25
            r = 0.08 + 0.05 * k
            g = 0.06 + 0.38 * k
            b = 0.25 + 0.60 * k
        } else if x < 0.50 {
            let k = (x - 0.25) / 0.25
            r = 0.13 + 0.12 * k
            g = 0.44 + 0.46 * k
            b = 0.85 - 0.35 * k
        } else if x < 0.75 {
            let k = (x - 0.50) / 0.25
            r = 0.25 + 0.72 * k
            g = 0.90 - 0.12 * k
            b = 0.50 - 0.45 * k
        } else {
            let k = (x - 0.75) / 0.25
            r = 0.97 + 0.03 * k
            g = 0.78 - 0.56 * k
            b = 0.05 + 0.15 * k
        }

        return (
            UInt8(min(max(r * 255.0, 0), 255)),
            UInt8(min(max(g * 255.0, 0), 255)),
            UInt8(min(max(b * 255.0, 0), 255))
        )
    }

    // MARK: Mode B — 4-Lens Photometer Sweep (Measures Lux on Every Physical Camera)

    private func startFourLensSweep() {
        sweepIndex = 0
        statusMessage = "Sweeping all 4 physical lenses for Lux..."
        activateSweepLens(at: sweepIndex)

        // Read exposure telemetry 4x/sec while each lens settles
        sampleTimer = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.sampleActiveCameraDevices()
            }
        }

        // Advance to next physical lens every 1.8 seconds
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
        guard let device = AVCaptureDevice.default(spec.type, for: .video, position: spec.position) else {
            return
        }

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
                if session.canAddInput(input) {
                    session.addInput(input)
                }
                // Video output is required so the ISP streams frames & updates AE telemetry
                let output = AVCaptureVideoDataOutput()
                output.setSampleBufferDelegate(self, queue: self.cameraQueue)
                if session.canAddOutput(output) {
                    session.addOutput(output)
                }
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
                Task { @MainActor in
                    self.statusMessage = "Camera error (\(spec.label)): \(error.localizedDescription)"
                }
            }
        }
    }

    // MARK: Mode C — Simultaneous Dual Live Photometer (Front + Rear via MultiCam)

    private func startDualLiveMultiCam() {
        guard AVCaptureMultiCamSession.isMultiCamSupported else {
            statusMessage = "MultiCam unsupported — switch to 4-Lens Lux"
            return
        }

        guard
            let backDevice = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .back),
            let frontDevice = AVCaptureDevice.default(.builtInWideAngleCamera, for: .video, position: .front)
        else {
            statusMessage = "Front/Back wide cameras unavailable"
            return
        }

        statusMessage = "MultiCam Live (Rear Main + Front TrueDepth)"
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
                        Task { @MainActor [weak self] in
                            self?.sampleActiveCameraDevices()
                        }
                    }
                }
            } catch {
                multiSession.commitConfiguration()
                Task { @MainActor in
                    self.statusMessage = "MultiCam failed: \(error.localizedDescription)"
                }
            }
        }
    }

    /// Computes live Exposure Value (EV100) and illuminance (Lux) from each active lens.
    /// Formula:
    ///   EV100 = log2(N^2 / t) - log2(ISO / 100) + exposureTargetOffset
    ///   Lux   ≈ 2.5 * 2^EV100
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

            // Safely clamp RGB white balance gains before converting to Kelvin
            let rawGains = dev.deviceWhiteBalanceGains
            let maxGain = max(1.0, dev.maxWhiteBalanceGain)
            let safeGains = AVCaptureDevice.WhiteBalanceGains(
                redGain: min(max(rawGains.redGain, 1.0), maxGain),
                greenGain: min(max(rawGains.greenGain, 1.0), maxGain),
                blueGain: min(max(rawGains.blueGain, 1.0), maxGain)
            )
            let tempTint = dev.temperatureAndTintValues(for: safeGains)

            let reading = CameraPhotometerReading(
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
            lensReadings[item.id] = reading
        }
    }

    // Required stub so AVFoundation keeps streaming frames to update AE telemetry
    nonisolated func captureOutput(
        _ output: AVCaptureOutput,
        didOutput sampleBuffer: CMSampleBuffer,
        from connection: AVCaptureConnection
    ) {
        // Telemetry is read directly from AVCaptureDevice properties on a throttled timer
    }
}

// MARK: - 5. Motion, IMU, Magnetometer, Barometer & Pedometer Manager

@MainActor
final class MotionSensorManager: ObservableObject {
    @Published var isActive: Bool = true

    // High-g Accelerometer (in g)
    @Published var accelX: Double = 0
    @Published var accelY: Double = 0
    @Published var accelZ: Double = 0
    @Published var totalG: Double = 1.0

    // HDR Gyroscope (rad/s)
    @Published var gyroX: Double = 0
    @Published var gyroY: Double = 0
    @Published var gyroZ: Double = 0

    // Fused Attitude (degrees)
    @Published var rollDeg: Double = 0
    @Published var pitchDeg: Double = 0
    @Published var yawDeg: Double = 0

    // Calibrated Magnetometer (microTesla)
    @Published var magX: Double = 0
    @Published var magY: Double = 0
    @Published var magZ: Double = 0
    @Published var magMagnitudeUT: Double = 0

    // Barometer & Altimeter
    @Published var pressureKPa: Double? = nil
    @Published var relativeAltitudeM: Double? = nil
    @Published var absoluteAltitudeM: Double? = nil

    // Pedometer (since session start)
    @Published var steps: Int = 0
    @Published var distanceM: Double = 0
    @Published var floorsAscended: Int = 0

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

        // 1. Device Motion (Fused IMU + Calibrated Magnetic Field) at 15Hz
        if motionManager.isDeviceMotionAvailable {
            motionManager.deviceMotionUpdateInterval = 1.0 / 15.0
            motionManager.startDeviceMotionUpdates(
                using: .xMagneticNorthZVertical,
                to: motionQueue
            ) { [weak self] data, _ in
                guard let data else { return }
                let gx = data.gravity.x + data.userAcceleration.x
                let gy = data.gravity.y + data.userAcceleration.y
                let gz = data.gravity.z + data.userAcceleration.z
                let gMag = sqrt(gx * gx + gy * gy + gz * gz)

                let rx = data.rotationRate.x
                let ry = data.rotationRate.y
                let rz = data.rotationRate.z

                let rDeg = data.attitude.roll * 180.0 / .pi
                let pDeg = data.attitude.pitch * 180.0 / .pi
                let yDeg = data.attitude.yaw * 180.0 / .pi

                let mx = data.magneticField.field.x
                let my = data.magneticField.field.y
                let mz = data.magneticField.field.z
                let mMag = sqrt(mx * mx + my * my + mz * mz)

                Task { @MainActor [weak self] in
                    guard let self else { return }
                    self.accelX = gx; self.accelY = gy; self.accelZ = gz; self.totalG = gMag
                    self.gyroX = rx; self.gyroY = ry; self.gyroZ = rz
                    self.rollDeg = rDeg; self.pitchDeg = pDeg; self.yawDeg = yDeg
                    self.magX = mx; self.magY = my; self.magZ = mz; self.magMagnitudeUT = mMag
                }
            }
        }

        // 2. Barometer (Pressure + Relative Altitude)
        if CMAltimeter.isRelativeAltitudeAvailable() {
            altimeter.startRelativeAltitudeUpdates(to: motionQueue) { [weak self] data, _ in
                guard let data else { return }
                let kpa = data.pressure.doubleValue
                let relM = data.relativeAltitude.doubleValue
                Task { @MainActor [weak self] in
                    self?.pressureKPa = kpa
                    self?.relativeAltitudeM = relM
                }
            }
        }

        // 3. Absolute Altitude (iOS 15+ GPS + Barometer fusion)
        if CMAltimeter.isAbsoluteAltitudeAvailable() {
            altimeter.startAbsoluteAltitudeUpdates(to: motionQueue) { [weak self] data, _ in
                guard let data else { return }
                let absM = data.altitude
                Task { @MainActor [weak self] in
                    self?.absoluteAltitudeM = absM
                }
            }
        }

        // 4. Pedometer (Live Steps since session start)
        if CMPedometer.isStepCountingAvailable() {
            pedometer.startUpdates(from: Date()) { [weak self] data, _ in
                guard let data else { return }
                let s = data.numberOfSteps.intValue
                let d = data.distance?.doubleValue ?? 0
                let f = data.floorsAscended?.intValue ?? 0
                Task { @MainActor [weak self] in
                    self?.steps = s
                    self?.distanceM = d
                    self?.floorsAscended = f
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

// MARK: - 6. Acoustic Analyzer (AVAudioEngine + Accelerate vDSP 24-Band FFT)

@MainActor
final class AudioSensorManager: ObservableObject {
    @Published var isActive: Bool = false
    @Published var statusText: String = "Tap to Enable Mic"
    @Published var rmsDBFS: Float = -100.0
    @Published var peakDBFS: Float = -100.0
    @Published var estimatedSPL: Float = 0.0
    @Published var dominantFrequencyHz: Float = 0.0
    @Published var spectrumBars: [Float] = Array(repeating: 0, count: 24)

    private var audioEngine: AVAudioEngine?
    private let fftSize = 1024
    private let log2n = vDSP_Length(10) // 2^10 = 1024

    func toggle() {
        if isActive {
            stop()
        } else {
            start()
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
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playAndRecord, mode: .measurement, options: [.mixWithOthers, .defaultToSpeaker])
            try session.setActive(true)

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

                // Copy samples to contiguous array
                var samples = [Float](repeating: 0, count: n)
                let copyCount = min(frameCount, n)
                for i in 0..<copyCount {
                    samples[i] = channelData[i]
                }

                // Compute RMS and Peak dBFS via vDSP
                var rms: Float = 0
                vDSP_rmsqv(samples, 1, &rms, vDSP_Length(copyCount))
                var peak: Float = 0
                vDSP_maxmgv(samples, 1, &peak, vDSP_Length(copyCount))

                let rmsDb = max(-100.0, 20.0 * log10(max(rms, 1e-6)))
                let peakDb = max(-100.0, 20.0 * log10(max(peak, 1e-6)))
                // Rough uncalibrated SPL estimate (iPhone mics clip near ~115-120 dB SPL)
                let estSPL = max(25.0, min(120.0, rmsDb + 108.0))

                // Apply Hann window + Real-to-Complex FFT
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

                // Find dominant frequency (skip DC bin 0 and sub-40Hz rumble bin 1)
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

                // Group 512 FFT bins logarithmically into 24 display bars
                var bars = [Float](repeating: 0, count: 24)
                for b in 0..<24 {
                    let lowBin = max(1, Int(pow(Double(halfN - 1), Double(b) / 24.0)))
                    let highBin = max(lowBin + 1, Int(pow(Double(halfN - 1), Double(b + 1) / 24.0)))
                    var sum: Float = 0
                    for k in lowBin..<min(highBin, halfN) {
                        sum += sqrt(magnitudes[k])
                    }
                    let avg = sum / Float(max(1, highBin - lowBin))
                    let db = 20.0 * log10(max(avg / Float(n), 1e-6))
                    // Normalize [-75dB ... -10dB] -> [0.0 ... 1.0]
                    bars[b] = min(max((db + 75.0) / 65.0, 0.02), 1.0)
                }

                Task { @MainActor [weak self] in
                    guard let self, self.isActive else { return }
                    self.rmsDBFS = rmsDb
                    self.peakDBFS = peakDb
                    self.estimatedSPL = estSPL
                    self.dominantFrequencyHz = domHz
                    self.spectrumBars = bars
                }
            }

            engine.prepare()
            try engine.start()
            audioEngine = engine
            isActive = true
            statusText = "Live (\(Int(sampleRate)) Hz)"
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

// MARK: - 7. Radios, Bluetooth RSSI & System Diagnostics Manager

struct BLEPeripheralItem: Identifiable {
    let id: UUID
    let name: String
    let rssi: Int
    let lastSeen: Date
}

@MainActor
final class SystemRadioManager: NSObject, ObservableObject, CBCentralManagerDelegate {
    // Network & Cellular
    @Published var networkStatus: String = "Checking..."
    @Published var interfaceType: String = "--"
    @Published var localIPAddress: String = "--"
    @Published var cellularTech: String = "--"
    @Published var isExpensiveNetwork: Bool = false

    // Bluetooth 5.3 Scanner
    @Published var bleStateText: String = "Initializing..."
    @Published var isBLEScanning: Bool = false
    @Published var nearbyPeripherals: [BLEPeripheralItem] = []

    // Hardware, Display & Memory
    @Published var memoryFootprintMB: Double = 0
    @Published var freeStorageGB: Double = 0
    @Published var totalStorageGB: Double = 0
    @Published var screenBrightnessPct: Int = 0
    @Published var maxRefreshRateHz: Int = 120
    @Published var processorCount: Int = ProcessInfo.processInfo.processorCount

    // Opt-in Proximity Sensor (disabled by default to prevent accidental screen-off)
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

    override init() {
        super.init()
        setupNetworkMonitor()
        setupProximityObserver()
        centralManager = CBCentralManager(delegate: self, queue: nil)
        startSystemDiagnostics()
    }

    deinit {
        pathMonitor.cancel()
        NotificationCenter.default.removeObserver(self)
    }

    private func setupNetworkMonitor() {
        pathMonitor.pathUpdateHandler = { [weak self] path in
            let status: String
            switch path.status {
            case .satisfied: status = "Connected"
            case .unsatisfied: status = "Offline"
            case .requiresConnection: status = "Connecting..."
            @unknown default: status = "Unknown"
            }

            var iface = "Other"
            if path.usesInterfaceType(.wifi) { iface = "Wi-Fi" }
            else if path.usesInterfaceType(.cellular) { iface = "Cellular" }
            else if path.usesInterfaceType(.wiredEthernet) { iface = "USB-C Ethernet" }

            let expensive = path.isExpensive
            let ip = Self.fetchLocalIPv4()

            Task { @MainActor [weak self] in
                guard let self else { return }
                self.networkStatus = status
                self.interfaceType = iface
                self.isExpensiveNetwork = expensive
                self.localIPAddress = ip
                self.updateCellularRadioTech()
            }
        }
        pathMonitor.start(queue: netQueue)
    }

    private func updateCellularRadioTech() {
        guard let techs = telephonyInfo.serviceCurrentRadioAccessTechnology?.values,
              let first = techs.first else {
            cellularTech = "No SIM / Wi-Fi Only"
            return
        }
        switch first {
        case CTRadioAccessTechnologyNR:    cellularTech = "5G Standalone (NR)"
        case CTRadioAccessTechnologyNRNSA: cellularTech = "5G (NR NSA)"
        case CTRadioAccessTechnologyLTE:   cellularTech = "4G LTE"
        case CTRadioAccessTechnologyWCDMA: cellularTech = "3G WCDMA"
        case CTRadioAccessTechnologyEdge:  cellularTech = "2G EDGE"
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
        refreshSystemStats()
        diagTimer?.invalidate()
        diagTimer = Timer.scheduledTimer(withTimeInterval: 2.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.refreshSystemStats()
            }
        }
    }

    func stopSystemDiagnostics() {
        diagTimer?.invalidate()
        diagTimer = nil
        stopBLEScan()
    }

    private func refreshSystemStats() {
        memoryFootprintMB = Self.fetchMemoryFootprintMB()

        // Screen brightness & ProMotion refresh rate via active UIWindowScene
        let screen = UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .first?.screen
        if let screen {
            screenBrightnessPct = Int((screen.brightness * 100.0).rounded())
            maxRefreshRateHz = screen.maximumFramesPerSecond
        }

        // Storage capacity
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

        // Prune stale BLE devices older than 12 seconds
        let cutoff = Date().addingTimeInterval(-12)
        bleMap = bleMap.filter { $0.value.lastSeen > cutoff }
        nearbyPeripherals = bleMap.values.sorted { $0.rssi > $1.rssi }
    }

    func toggleBLEScan() {
        if isBLEScanning {
            stopBLEScan()
        } else {
            startBLEScan()
        }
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
        if centralManager?.state == .poweredOn {
            bleStateText = "Ready (Paused)"
        }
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
        guard rssiVal < 0 else { return } // 127 means invalid RSSI
        let uuid = peripheral.identifier
        let advName = advertisementData[CBAdvertisementDataLocalNameKey] as? String
        let name = peripheral.name ?? advName ?? "BLE \(uuid.uuidString.prefix(6))"
        let now = Date()

        Task { @MainActor in
            self.bleMap[uuid] = BLEPeripheralItem(id: uuid, name: name, rssi: rssiVal, lastSeen: now)
            self.nearbyPeripherals = self.bleMap.values.sorted { $0.rssi > $1.rssi }
        }
    }

    /// Reads exact physical memory footprint (in MB) using Darwin `TASK_VM_INFO`.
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

    /// Reads active IPv4 address from BSD network interfaces (`en0`, `pdp_ip0`, etc.).
    nonisolated private static func fetchLocalIPv4() -> String {
        var address = "Unavailable"
        var ifaddr: UnsafeMutablePointer<ifaddrs>?
        guard getifaddrs(&ifaddr) == 0, let firstAddr = ifaddr else { return address }
        defer { freeifaddrs(ifaddr) }

        for ptr in sequence(first: firstAddr, next: { $0.pointee.ifa_next }) {
            let interface = ptr.pointee
            let addrFamily = interface.ifa_addr.pointee.sa_family
            if addrFamily == UInt8(AF_INET) {
                let name = String(cString: interface.ifa_name)
                if name == "en0" || name == "pdp_ip0" || name == "en2" || name == "en3" {
                    var hostname = [CChar](repeating: 0, count: Int(NI_MAXHOST))
                    if getnameinfo(
                        interface.ifa_addr,
                        socklen_t(interface.ifa_addr.pointee.sa_len),
                        &hostname,
                        socklen_t(hostname.count),
                        nil,
                        0,
                        NI_NUMERICHOST
                    ) == 0 {
                        address = String(cString: hostname)
                        if name == "en0" { break } // Prefer Wi-Fi IP if present
                    }
                }
            }
        }
        return address
    }
}

// MARK: - 8. SwiftUI Telemetry Dashboard UI

struct SensorHubDashboardView: View {
    @StateObject private var atomicTime = AtomicTimeManager()
    @StateObject private var power = PowerTelemetryManager()
    @StateObject private var location = LocationSensorManager()
    @StateObject private var optical = OpticalDepthManager()
    @StateObject private var motion = MotionSensorManager()
    @StateObject private var audio = AudioSensorManager()
    @StateObject private var sysRadio = SystemRadioManager()

    @State private var isAllPaused: Bool = false

    private static let atomicClockFormatter: DateFormatter = {
        let df = DateFormatter()
        df.dateFormat = "HH:mm:ss.SSS"
        return df
    }()

    private static let utcClockFormatter: DateFormatter = {
        let df = DateFormatter()
        df.timeZone = TimeZone(secondsFromGMT: 0)
        df.dateFormat = "HH:mm:ss.SSS 'UTC'"
        return df
    }()

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(spacing: 14) {
                    headerStatusBar
                    atomicTimeCard
                    powerAndPMUCard
                    opticalDepthCard
                    gnssLocationCard
                    motionAndBarometerCard
                    acousticAnalyzerCard
                    radiosAndSystemCard
                }
                .padding(.horizontal, 14)
                .padding(.vertical, 10)
            }
            .background(Color(red: 0.05, green: 0.06, blue: 0.08).ignoresSafeArea())
            .navigationTitle("iPhone Sensor Hub")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    Text("OPTION B • PMU")
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .padding(.horizontal, 7)
                        .padding(.vertical, 3)
                        .background(Color.orange.opacity(0.2))
                        .foregroundStyle(.orange)
                        .clipShape(Capsule())
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        toggleMasterPause()
                    } label: {
                        Label(isAllPaused ? "Resume" : "Pause All", systemImage: isAllPaused ? "play.fill" : "pause.fill")
                            .font(.system(size: 12, weight: .semibold))
                            .foregroundStyle(isAllPaused ? .green : .yellow)
                    }
                }
            }
        }
    }

    private func toggleMasterPause() {
        isAllPaused.toggle()
        if isAllPaused {
            atomicTime.stop()
            power.stop()
            location.stop()
            optical.setMode(.off)
            motion.stop()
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

    // MARK: Top Summary Pill Strip

    private var headerStatusBar: some View {
        HStack(spacing: 10) {
            StatusPill(
                icon: "thermometer.medium",
                text: thermalLabel(power.thermalState),
                color: thermalColor(power.thermalState)
            )
            StatusPill(
                icon: "memorychip",
                text: String(format: "%.0f MB", sysRadio.memoryFootprintMB),
                color: .cyan
            )
            StatusPill(
                icon: "bolt.fill",
                text: powerBadgeText,
                color: power.batteryStateText == "Charging" ? .green : .mint
            )
            Spacer()
        }
    }

    private var powerBadgeText: String {
        if let w = power.batteryNetWatts {
            return String(format: "%+.2f W", w)
        }
        return "\(power.batteryLevelPercent)%"
    }

    // MARK: Card 1 — Atomic Time

    private var atomicTimeCard: some View {
        SensorCard(title: "ATOMIC TIME (SNTP)", icon: "clock.badge.checkmark", accent: .cyan) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(alignment: .firstTextBaseline) {
                    Text(Self.atomicClockFormatter.string(from: atomicTime.atomicDate))
                        .font(.system(size: 30, weight: .bold, design: .monospaced))
                        .monospacedDigit()
                        .foregroundStyle(.white)
                    Spacer()
                    Button("Sync") {
                        atomicTime.syncNow()
                    }
                    .font(.caption.bold())
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Color.cyan.opacity(0.2))
                    .foregroundStyle(.cyan)
                    .clipShape(Capsule())
                }

                Text(Self.utcClockFormatter.string(from: atomicTime.atomicDate))
                    .font(.system(size: 13, weight: .medium, design: .monospaced))
                    .foregroundStyle(.cyan.opacity(0.9))

                Divider().overlay(Color.white.opacity(0.1))

                HStack(spacing: 12) {
                    MetricCell(label: "CLOCK DRIFT", value: String(format: "%+.1f ms", atomicTime.offsetMs))
                    MetricCell(label: "RTT LATENCY", value: String(format: "%.1f ms", atomicTime.roundTripMs))
                    MetricCell(label: "SERVER", value: atomicTime.serverHost)
                }

                if let gpsDate = location.gpsTimestamp {
                    let deltaMs = atomicTime.atomicDate.timeIntervalSince(gpsDate) * 1000.0
                    Text(String(format: "GPS Satellite Timestamp Delta: %+.0f ms  •  %@", deltaMs, atomicTime.syncStatus))
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(.secondary)
                } else {
                    Text("Status: \(atomicTime.syncStatus)")
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    // MARK: Card 2 — Power, Charging Wattage & Private PMU Telemetry

    private var powerAndPMUCard: some View {
        SensorCard(title: "POWER & PMU WATTAGE", icon: "bolt.batteryblock.fill", accent: .green) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(power.hasDirectIOKitData ? "DIRECT HARDWARE PMU" : "HYBRID / SANDBOX FALLBACK")
                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                            .foregroundStyle(power.hasDirectIOKitData ? .green : .orange)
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
                                .foregroundStyle(.white)
                        }
                    }
                    Spacer()
                    VStack(alignment: .trailing, spacing: 3) {
                        Text("\(power.batteryLevelPercent)%")
                            .font(.system(size: 20, weight: .bold, design: .monospaced))
                        Text(power.isLowPowerMode ? "Low Power ON" : power.batteryStateText)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }

                if power.hasDirectIOKitData {
                    HStack(spacing: 12) {
                        MetricCell(
                            label: "VOLTAGE",
                            value: power.batteryVoltageV.map { String(format: "%.3f V", $0) } ?? "--"
                        )
                        MetricCell(
                            label: "CURRENT",
                            value: power.batteryAmperageMA.map { String(format: "%+.0f mA", $0) } ?? "--"
                        )
                        MetricCell(
                            label: "BATT TEMP",
                            value: power.batteryTempC.map { String(format: "%.1f °C", $0) } ?? "--"
                        )
                    }

                    HStack(spacing: 12) {
                        MetricCell(
                            label: "USB-C ADAPTER",
                            value: power.adapterWatts.map { String(format: "%.0f W", $0) } ?? "Unplugged"
                        )
                        MetricCell(
                            label: "CYCLES",
                            value: power.cycleCount.map { "\($0)" } ?? "--"
                        )
                        MetricCell(
                            label: "HEALTH",
                            value: batteryHealthText
                        )
                    }

                    if let desc = power.adapterDescription {
                        Text("Negotiated Charger: \(desc)")
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(.green.opacity(0.9))
                    }
                } else {
                    Text(power.ioKitStatus)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(.orange.opacity(0.9))
                    Text("Fallback estimator computes average wattage across 5% iOS battery steps (12.70 Wh cell).")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }

                // Private IOHID Thermal Probes
                if !power.thermalSensors.isEmpty {
                    Divider().overlay(Color.white.opacity(0.1))
                    Text("PMU THERMAL PROBES (\(power.thermalSensors.count))")
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .foregroundStyle(.secondary)
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 6) {
                        ForEach(power.thermalSensors.prefix(6)) { probe in
                            HStack {
                                Text(probe.name)
                                    .font(.system(size: 10, design: .monospaced))
                                    .lineLimit(1)
                                    .foregroundStyle(.secondary)
                                Spacer()
                                Text(String(format: "%.1f°C", probe.celsius))
                                    .font(.system(size: 11, weight: .semibold, design: .monospaced))
                                    .foregroundStyle(probe.celsius > 42 ? .red : .orange)
                            }
                        }
                    }
                } else {
                    Text("Thermals: \(thermalLabel(power.thermalState)) (\(power.hidStatus))")
                        .font(.system(size: 10, design: .monospaced))
                        .foregroundStyle(.secondary)
                }
            }
        }
    }

    private var batteryHealthText: String {
        guard let nom = power.nominalMaxCapacityMAh, let des = power.designCapacityMAh, des > 0 else { return "--" }
        return String(format: "%.1f%%", (Double(nom) / Double(des)) * 100.0)
    }

    // MARK: Card 3 — Optical & Depth Hub (LiDAR Bitmap + 4-Lens Lux Photometer)

    private var opticalDepthCard: some View {
        SensorCard(title: "OPTICAL & LiDAR HUB", icon: "camera.metering.matrix", accent: .purple) {
            VStack(alignment: .leading, spacing: 12) {
                Picker("Optical Mode", selection: Binding(
                    get: { optical.mode },
                    set: { optical.setMode($0) }
                )) {
                    ForEach(OpticalMode.allCases) { m in
                        Text(m.rawValue).tag(m)
                    }
                }
                .pickerStyle(.segmented)

                Text(optical.statusMessage)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(.secondary)

                if optical.mode == .lidarBitmap {
                    lidarDepthSection
                } else if optical.mode == .fourLensSweep || optical.mode == .dualLive {
                    photometerSection
                }
            }
        }
    }

    private var lidarDepthSection: some View {
        VStack(spacing: 10) {
            ZStack {
                if let img = optical.depthHeatmapImage {
                    Image(uiImage: img)
                        .resizable()
                        .aspectRatio(contentMode: .fill)
                        .frame(height: 220)
                        .clipped()
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                } else {
                    RoundedRectangle(cornerRadius: 12)
                        .fill(Color.black.opacity(0.45))
                        .frame(height: 220)
                        .overlay {
                            VStack(spacing: 6) {
                                Image(systemName: "lidar.viewfinder")
                                    .font(.largeTitle)
                                    .foregroundStyle(.purple)
                                Text("Waiting for LiDAR Depth Buffer...")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                }

                // Center target reticle
                Circle()
                    .strokeBorder(Color.white.opacity(0.9), lineWidth: 1.5)
                    .frame(width: 24, height: 24)
                Circle()
                    .fill(Color.white)
                    .frame(width: 4, height: 4)

                // Distance HUD pill
                VStack {
                    Spacer()
                    HStack {
                        if let c = optical.centerDistanceM, c > 0 {
                            Text(String(format: "CENTER: %.2f m (%.0f mm)", c, c * 1000))
                                .font(.system(size: 12, weight: .bold, design: .monospaced))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .background(.ultraThinMaterial)
                                .clipShape(Capsule())
                        }
                        Spacer()
                        Text(optical.depthResolution)
                            .font(.system(size: 10, design: .monospaced))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(.ultraThinMaterial)
                            .clipShape(Capsule())
                    }
                    .padding(10)
                }
            }

            HStack(spacing: 12) {
                MetricCell(
                    label: "NEAREST",
                    value: optical.minDistanceM.map { String(format: "%.2f m", $0) } ?? "--"
                )
                MetricCell(
                    label: "FARTHEST",
                    value: optical.maxDistanceM.map { String(format: "%.2f m", $0) } ?? "--"
                )
                MetricCell(
                    label: "AR LIGHT",
                    value: optical.arAmbientLumens.map { String(format: "%.0f lm", $0) } ?? "--"
                )
                MetricCell(
                    label: "COLOR TEMP",
                    value: optical.arColorTempKelvin.map { String(format: "%.0f K", $0) } ?? "--"
                )
            }
        }
    }

    private var photometerSection: some View {
        let orderedIDs = ["back-wide", "back-ultra", "back-tele", "front-true"]
        return VStack(alignment: .leading, spacing: 8) {
            Text("ACTIVE: \(optical.activeSweepLensName)")
                .font(.system(size: 10, weight: .bold, design: .monospaced))
                .foregroundStyle(.purple)

            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                ForEach(orderedIDs, id: \.self) { id in
                    if let r = optical.lensReadings[id] {
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text(r.label)
                                    .font(.system(size: 11, weight: .bold))
                                    .lineLimit(1)
                                Spacer()
                                Text(r.positionLabel)
                                    .font(.system(size: 9, weight: .semibold, design: .monospaced))
                                    .foregroundStyle(.purple)
                            }
                            Text(formatLux(r.lux))
                                .font(.system(size: 18, weight: .bold, design: .monospaced))
                                .foregroundStyle(.yellow)
                            Text(String(format: "EV %.1f • ISO %.0f", r.ev100, r.iso))
                                .font(.system(size: 10, design: .monospaced))
                                .foregroundStyle(.secondary)
                            Text(String(format: "1/%.0fs • f/%.2f • %.0fK", 1.0 / max(r.shutterSeconds, 1e-6), r.aperture, r.kelvin))
                                .font(.system(size: 9, design: .monospaced))
                                .foregroundStyle(.secondary)
                        }
                        .padding(9)
                        .background(Color.white.opacity(0.05))
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                    } else {
                        VStack(alignment: .leading, spacing: 4) {
                            Text(id)
                                .font(.system(size: 11, weight: .semibold))
                            Text("Sampling...")
                                .font(.system(size: 12, design: .monospaced))
                                .foregroundStyle(.secondary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .padding(9)
                        .background(Color.white.opacity(0.03))
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                    }
                }
            }
        }
    }

    private func formatLux(_ lux: Double) -> String {
        if lux >= 1000 {
            return String(format: "%.1f kLux", lux / 1000.0)
        }
        return String(format: "%.1f Lux", lux)
    }

    // MARK: Card 4 — Dual-Frequency GNSS & Compass

    private var gnssLocationCard: some View {
        SensorCard(title: "DUAL-FREQUENCY GNSS & COMPASS", icon: "location.north.circle.fill", accent: .blue) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 12) {
                    MetricCell(
                        label: "LATITUDE",
                        value: location.latitude.map { String(format: "%.6f°", $0) } ?? "--"
                    )
                    MetricCell(
                        label: "LONGITUDE",
                        value: location.longitude.map { String(format: "%.6f°", $0) } ?? "--"
                    )
                }

                HStack(spacing: 12) {
                    MetricCell(
                        label: "ALTITUDE (MSL)",
                        value: location.altitudeMeters.map { String(format: "%.1f m", $0) } ?? "--"
                    )
                    MetricCell(
                        label: "ACCURACY (H/V)",
                        value: {
                            let h = location.horizontalAccuracyM.map { String(format: "±%.1fm", $0) } ?? "--"
                            let v = location.verticalAccuracyM.map { String(format: "±%.1fm", $0) } ?? "--"
                            return "\(h) / \(v)"
                        }()
                    )
                }

                HStack(spacing: 12) {
                    MetricCell(
                        label: "GROUND SPEED",
                        value: location.speedMps.map { String(format: "%.2f m/s", $0) } ?? "--"
                    )
                    MetricCell(
                        label: "TRUE NORTH",
                        value: location.trueHeadingDeg.map { String(format: "%.1f°", $0) } ?? "--"
                    )
                    MetricCell(
                        label: "MAG NORTH",
                        value: location.magneticHeadingDeg.map { String(format: "%.1f°", $0) } ?? "--"
                    )
                }
            }
        }
    }

    // MARK: Card 5 — Motion, IMU, Magnetometer & Barometer

    private var motionAndBarometerCard: some View {
        SensorCard(title: "IMU, MAGNETOMETER & BAROMETER", icon: "gyroscope", accent: .orange) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 12) {
                    MetricCell(
                        label: "ACCEL (g)",
                        value: String(format: "%.2f, %.2f, %.2f", motion.accelX, motion.accelY, motion.accelZ)
                    )
                    MetricCell(
                        label: "TOTAL G",
                        value: String(format: "%.3f g", motion.totalG)
                    )
                }

                HStack(spacing: 12) {
                    MetricCell(
                        label: "GYRO (rad/s)",
                        value: String(format: "%.2f, %.2f, %.2f", motion.gyroX, motion.gyroY, motion.gyroZ)
                    )
                    MetricCell(
                        label: "ATTITUDE (R/P/Y)",
                        value: String(format: "%.0f° / %.0f° / %.0f°", motion.rollDeg, motion.pitchDeg, motion.yawDeg)
                    )
                }

                Divider().overlay(Color.white.opacity(0.1))

                HStack(spacing: 12) {
                    MetricCell(
                        label: "MAG FIELD (µT)",
                        value: String(format: "%.1f µT", motion.magMagnitudeUT)
                    )
                    MetricCell(
                        label: "BAROMETER",
                        value: motion.pressureKPa.map { String(format: "%.2f hPa", $0 * 10.0) } ?? "--"
                    )
                    MetricCell(
                        label: "REL ALT",
                        value: motion.relativeAltitudeM.map { String(format: "%+.2f m", $0) } ?? "--"
                    )
                }

                HStack(spacing: 12) {
                    MetricCell(
                        label: "STEPS (SESSION)",
                        value: "\(motion.steps)"
                    )
                    MetricCell(
                        label: "DISTANCE",
                        value: String(format: "%.1f m", motion.distanceM)
                    )
                    MetricCell(
                        label: "MAGSAFE SPIKE",
                        value: motion.magMagnitudeUT > 120 ? "DETECTED" : "Normal"
                    )
                }
            }
        }
    }

    // MARK: Card 6 — Acoustic Analyzer (FFT + dB)

    private var acousticAnalyzerCard: some View {
        SensorCard(title: "ACOUSTIC SPECTRUM (FFT)", icon: "waveform.path.ecg", accent: .pink) {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text(audio.statusText)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button(audio.isActive ? "Stop Mic" : "Start Mic") {
                        audio.toggle()
                    }
                    .font(.caption.bold())
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Color.pink.opacity(0.2))
                    .foregroundStyle(.pink)
                    .clipShape(Capsule())
                }

                // 24-Band Real-Time FFT Visualizer
                HStack(alignment: .bottom, spacing: 3) {
                    ForEach(0..<audio.spectrumBars.count, id: \.self) { idx in
                        RoundedRectangle(cornerRadius: 2)
                            .fill(LinearGradient(
                                colors: [.pink, .orange, .yellow],
                                startPoint: .bottom,
                                endPoint: .top
                            ))
                            .frame(height: max(3, CGFloat(audio.spectrumBars[idx]) * 72))
                    }
                }
                .frame(height: 76, alignment: .bottom)
                .frame(maxWidth: .infinity)
                .padding(.horizontal, 6)
                .padding(.vertical, 6)
                .background(Color.black.opacity(0.35))
                .clipShape(RoundedRectangle(cornerRadius: 8))

                HStack(spacing: 12) {
                    MetricCell(label: "RMS LEVEL", value: String(format: "%.1f dBFS", audio.rmsDBFS))
                    MetricCell(label: "EST. SPL", value: String(format: "%.1f dB", audio.estimatedSPL))
                    MetricCell(label: "DOMINANT FREQ", value: String(format: "%.0f Hz", audio.dominantFrequencyHz))
                }
            }
        }
    }

    // MARK: Card 7 — Radios, Bluetooth RSSI & System Diagnostics

    private var radiosAndSystemCard: some View {
        SensorCard(title: "RADIOS, BLE RSSI & HARDWARE", icon: "antenna.radiowaves.left.and.right", accent: .teal) {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 12) {
                    MetricCell(label: "NETWORK", value: "\(sysRadio.interfaceType) (\(sysRadio.networkStatus))")
                    MetricCell(label: "LOCAL IP", value: sysRadio.localIPAddress)
                }

                HStack(spacing: 12) {
                    MetricCell(label: "CELLULAR", value: sysRadio.cellularTech)
                    MetricCell(label: "DISPLAY", value: "\(sysRadio.screenBrightnessPct)% • \(sysRadio.maxRefreshRateHz)Hz")
                }

                HStack(spacing: 12) {
                    MetricCell(label: "STORAGE FREE", value: String(format: "%.1f / %.0f GB", sysRadio.freeStorageGB, sysRadio.totalStorageGB))
                    MetricCell(label: "CPU CORES", value: "\(sysRadio.processorCount) active")
                }

                Divider().overlay(Color.white.opacity(0.1))

                // Bluetooth 5.3 Live Scanner
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("BLUETOOTH 5.3 SCANNER")
                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                            .foregroundStyle(.teal)
                        Text("\(sysRadio.bleStateText) • \(sysRadio.nearbyPeripherals.count) nearby")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    Spacer()
                    Button(sysRadio.isBLEScanning ? "Stop Scan" : "Scan BLE") {
                        sysRadio.toggleBLEScan()
                    }
                    .font(.caption.bold())
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(Color.teal.opacity(0.2))
                    .foregroundStyle(.teal)
                    .clipShape(Capsule())
                }

                if !sysRadio.nearbyPeripherals.isEmpty {
                    VStack(spacing: 4) {
                        ForEach(sysRadio.nearbyPeripherals.prefix(5)) { dev in
                            HStack {
                                Text(dev.name)
                                    .font(.system(size: 11, design: .monospaced))
                                    .lineLimit(1)
                                Spacer()
                                Text("\(dev.rssi) dBm")
                                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                                    .foregroundStyle(dev.rssi > -60 ? .green : (dev.rssi > -80 ? .yellow : .secondary))
                            }
                        }
                    }
                    .padding(8)
                    .background(Color.black.opacity(0.3))
                    .clipShape(RoundedRectangle(cornerRadius: 8))
                }

                Divider().overlay(Color.white.opacity(0.1))

                // Opt-In Proximity Sensor Toggle (prevents unexpected OLED blackout)
                Toggle(isOn: $sysRadio.proximityEnabled) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Infrared Proximity Test (Dims Screen)")
                            .font(.system(size: 12, weight: .semibold))
                        Text(sysRadio.proximityTriggered ? "OBJECT DETECTED NEAR EARPIECE" : "Clear")
                            .font(.system(size: 10, design: .monospaced))
                            .foregroundStyle(sysRadio.proximityTriggered ? .red : .secondary)
                    }
                }
                .tint(.teal)
            }
        }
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

// MARK: - Reusable Telemetry UI Components

struct SensorCard<Content: View>: View {
    let title: String
    let icon: String
    let accent: Color
    @ViewBuilder let content: Content

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 7) {
                Image(systemName: icon)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(accent)
                Text(title)
                    .font(.system(size: 12, weight: .bold, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.92))
                Spacer()
            }
            content
        }
        .padding(14)
        .background(Color(red: 0.10, green: 0.11, blue: 0.14))
        .overlay(
            RoundedRectangle(cornerRadius: 16)
                .strokeBorder(accent.opacity(0.22), lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 16))
    }
}

struct MetricCell: View {
    let label: String
    let value: String

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label)
                .font(.system(size: 9, weight: .bold, design: .monospaced))
                .foregroundStyle(.secondary)
            Text(value)
                .font(.system(size: 13, weight: .semibold, design: .monospaced))
                .monospacedDigit()
                .foregroundStyle(.white)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

struct StatusPill: View {
    let icon: String
    let text: String
    let color: Color

    var body: some View {
        HStack(spacing: 4) {
            Image(systemName: icon)
                .font(.system(size: 10, weight: .bold))
            Text(text)
                .font(.system(size: 11, weight: .semibold, design: .monospaced))
                .monospacedDigit()
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 5)
        .background(color.opacity(0.16))
        .foregroundStyle(color)
        .clipShape(Capsule())
    }
}