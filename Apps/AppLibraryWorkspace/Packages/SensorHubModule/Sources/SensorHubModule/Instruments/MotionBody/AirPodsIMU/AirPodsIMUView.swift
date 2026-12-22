import SwiftUI

struct AirPodsIMUView: View {
    @ObservedObject var headphone: HeadphoneMotionSensorManager
    @ObservedObject var motion: MotionHub
    let compact: Bool

    var body: some View {
        let relYaw = headphone.headYawDeg - motion.yawDeg
VStack(alignment: .leading, spacing: 12) {
    HStack {
        Text(headphone.statusText).font(.system(size: 11, design: .monospaced)).foregroundStyle(LabTheme.secondaryText)
        Spacer()
        Button(headphone.isActive ? "Stop" : "Start") { headphone.toggle() }
            .buttonStyle(LabActionButtonStyle(color: headphone.isActive ? LabTheme.crimson : LabTheme.slate, isActive: headphone.isActive))
    }
    if !compact {
        HStack(spacing: 8) {
            MetricCell(label: "HEAD PITCH", value: String(format: "%+.1f°", headphone.headPitchDeg))
            MetricCell(label: "HEAD ROLL", value: String(format: "%+.1f°", headphone.headRollDeg))
            MetricCell(label: "HEAD YAW", value: String(format: "%+.1f°", headphone.headYawDeg))
        }
        HStack(spacing: 8) {
            MetricCell(label: "HEAD ACCEL", value: String(format: "%.3f g", headphone.headAccelG))
            MetricCell(label: "DELTA YAW", value: String(format: "%+.1f°", relYaw))
        }
    }
}
    }
}
