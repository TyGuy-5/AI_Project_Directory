import Foundation
import Combine
import CoreMotion
import UIKit
import Darwin

@MainActor
final class MotionHub: ObservableObject {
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
            // Prefer .xMagneticNorthZVertical by default so attitudeMatrix never stalls waiting for Location Services authorization;
            // declination to True North can be applied by consumers when LocationHub provides true & magnetic heading.
            let frame: CMAttitudeReferenceFrame
            if available.contains(.xMagneticNorthZVertical) {
                frame = .xMagneticNorthZVertical
            } else if available.contains(.xArbitraryCorrectedZVertical) {
                frame = .xArbitraryCorrectedZVertical
            } else {
                frame = .xArbitraryZVertical
            }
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

    func stopIMULoggingIfActive() {
        if isLoggingIMU {
            stopIMULogging(save: true)
        }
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
