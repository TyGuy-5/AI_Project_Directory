import Foundation
import SwiftUI

@MainActor
final class IMUEMFScopeInstrument: InstrumentPlugin {
    let motion: MotionHub
    let logLibrary: LocalLogLibraryManager

    let descriptor = InstrumentDescriptor(
        id: "instrument.imuScope",
        title: "9-Axis IMU, Activity & Barometer",
        subtitle: "Accel, gyro, magnetometer, steps & 10 Hz logger",
        symbol: "gyroscope",
        accentHex: 0xB84517,
        category: .motionBody,
        tags: [.field, .lowPower, .passive, .body],
        resources: [],
        permissions: [.motion],
        requirements: [],
        isPassiveSafe: true,
        infoOverview: "9-axis fused IMU, magnetometer, barometer, activity recognition, orientation/shake detector, and 10 Hz CSV/JSON logger backed by the single shared MotionHub.",
        hardwareSource: "MotionHub (CMMotionManager, CMAltimeter, CMPedometer, CMMotionActivityManager)",
        usageTips: "Tap Log to record 10 Hz IMU snapshots saved directly into the Local Data Viewer."
    )

    init(motion: MotionHub, logLibrary: LocalLogLibraryManager) {
        self.motion = motion
        self.logLibrary = logLibrary
    }
    var isRunning: Bool { motion.isActive }
    func pause() { motion.stopIMULoggingIfActive() }
    func resume() { if !motion.isActive { motion.start() } }

    func makeBody(compact: Bool, context: SharedSensorContext) -> AnyView {
        AnyView(IMUEMFScopeView(motion: motion, logLibrary: logLibrary, compact: compact))
    }
}
