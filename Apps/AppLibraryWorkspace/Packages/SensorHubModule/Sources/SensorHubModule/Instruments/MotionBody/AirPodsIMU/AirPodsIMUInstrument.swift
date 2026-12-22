import Foundation
import SwiftUI

@MainActor
final class AirPodsIMUInstrument: InstrumentPlugin {
    let headphone: HeadphoneMotionSensorManager
    let motion: MotionHub

    let descriptor = InstrumentDescriptor(
        id: "instrument.airpodsIMU",
        title: "AirPods Spatial IMU",
        subtitle: "Head pitch, roll, yaw & delta-yaw",
        symbol: "airpodspro",
        accentHex: 0x38475E,
        category: .motionBody,
        tags: [.body, .spatial, .hardware],
        resources: [],
        permissions: [.motion],
        requirements: [.headphoneMotion],
        isPassiveSafe: false,
        infoOverview: "Connects to the independent 9-axis spatial IMU inside paired AirPods Pro, AirPods Max, or AirPods (3rd gen+) to measure head orientation.",
        hardwareSource: "CMHeadphoneMotionManager | Paired AirPods 9-Axis IMU",
        usageTips: "Ensure compatible AirPods or Beats are worn and connected before tapping Start."
    )

    init(headphone: HeadphoneMotionSensorManager, motion: MotionHub) {
        self.headphone = headphone
        self.motion = motion
    }
    var isRunning: Bool { headphone.isActive }
    func pause() { headphone.stop() }
    func resume() {}

    func makeBody(compact: Bool, context: SharedSensorContext) -> AnyView {
        AnyView(AirPodsIMUView(headphone: headphone, motion: motion, compact: compact))
    }
}
