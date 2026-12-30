import Foundation
import Combine
import UIKit
import Darwin

@MainActor
final class PowerTelemetryManager: ObservableObject {
    @Published var isActive: Bool = false
    @Published var batteryPercent: Int = 0
    @Published var batteryStateText: String = "Unknown"
    @Published var isChargingOrFull: Bool = false
    @Published var isLowPowerMode: Bool = false
    @Published var thermalStateText: String = "Nominal"
    @Published var thermalLevelIndex: Int = 0

    @Published var deviceModelName: String = "iPhone"
    @Published var ratedBatteryWh: Double = 12.70

    @Published var pmuAccessMode: String = "Public UIDevice / Step Estimator (App Store Safe)"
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
        #if ENABLE_PRIVATE_IOKIT
        // Opt-in local lab builds only: dlopen on IOKit is private API use and risks App Store rejection.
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
        #else
        pmuAccessMode = "Public API | \(deviceModelName) (\(String(format: "%.2f", ratedBatteryWh)) Wh est.)"
        #endif
    }

    func start() {
        isActive = true
        poll()
        timer?.invalidate()
        timer = Timer.scheduledTimer(withTimeInterval: 1.0, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.poll()
            }
        }
    }

    func stop() {
        isActive = false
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
        case .nominal:  thermalStateText = "Nominal"; thermalLevelIndex = 0
        case .fair:     thermalStateText = "Fair"; thermalLevelIndex = 1
        case .serious:  thermalStateText = "Serious"; thermalLevelIndex = 2
        case .critical: thermalStateText = "Critical"; thermalLevelIndex = 3
        @unknown default: thermalStateText = "Unknown"; thermalLevelIndex = 0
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
        #if ENABLE_PRIVATE_IOKIT
        guard let fnMatching, let fnGetService, let fnCreateProps, let fnRelease else { return nil }
        guard let matching = fnMatching("AppleSmartBattery") else { return nil }
        let service = fnGetService(0, matching)
        guard service != 0 else { return nil }
        defer { _ = fnRelease(service) }

        var propsRef: Unmanaged<CFMutableDictionary>?
        let kr = fnCreateProps(service, &propsRef, kCFAllocatorDefault, 0)
        guard kr == KERN_SUCCESS, let cfDict = propsRef?.takeRetainedValue() else { return nil }
        return cfDict as? [String: Any]
        #else
        return nil
        #endif
    }
}
