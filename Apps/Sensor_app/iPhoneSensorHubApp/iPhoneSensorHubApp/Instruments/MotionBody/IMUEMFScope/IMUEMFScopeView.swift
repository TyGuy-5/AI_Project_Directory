import SwiftUI

struct IMUEMFScopeView: View {
    @ObservedObject var motion: MotionHub
    @ObservedObject var logLibrary: LocalLogLibraryManager
    let compact: Bool
    @State private var selectedIMUGraph: Int = 0
    @State private var showDataViewerSheet: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if compact {
                HStack(spacing: 8) {
                    MetricCell(label: "TOTAL G", value: String(format: "%.2f g", motion.totalG))
                    MetricCell(label: "VIB G", value: String(format: "%.3f g", motion.userVibrationG))
                    MetricCell(label: "MAG µT", value: String(format: "%.1f", motion.magMagnitudeUT))
                }
            } else {
Picker("IMU Scope", selection: $selectedIMUGraph) {
    Text("Seismograph").tag(0)
    Text("EMF (uT)").tag(1)
    Text("Barometer").tag(2)
}
.pickerStyle(.segmented)
if selectedIMUGraph == 0 {
    SparklineChartView(values: motion.seismographHistory, color: LabTheme.copper, title: "CHASSIS VIBRATION (g)", unit: "g")
} else if selectedIMUGraph == 1 {
    SparklineChartView(values: motion.magHistory, color: LabTheme.teal, title: "MAGNETIC FLUX / EMF (uT)", unit: "uT")
} else {
    SparklineChartView(values: motion.pressureHistory, color: LabTheme.cobalt, title: "BAROMETRIC TREND (hPa)", unit: "hPa")
}
HStack(spacing: 8) {
    MetricCell(label: "PITCH / ROLL", value: String(format: "%+.0f° / %+.0f°", motion.pitchDeg, motion.rollDeg))
    MetricCell(label: "GYRO (rad/s)", value: String(format: "%.1f, %.1f, %.1f", motion.gyroX, motion.gyroY, motion.gyroZ))
}
HStack(spacing: 8) {
    MetricCell(label: "REL ALT", value: motion.relativeAltitudeM.map { String(format: "%+.2f m", $0) } ?? "--")
    MetricCell(label: "STEPS TODAY", value: motion.stepCount.map { "\($0)" } ?? "--")
    MetricCell(label: "YAW", value: String(format: "%+.0f°", motion.yawDeg))
}
HStack(spacing: 8) {
    MetricCell(label: "ACTIVITY", value: motion.activityLabel, accent: LabTheme.emerald)
    MetricCell(label: "CONFIDENCE", value: motion.activityConfidence)
    MetricCell(label: "ORIENT / SHAKE", value: "\(motion.deviceOrientationText) · \(motion.shakeCount)")
}
HStack(spacing: 8) {
    Button {
        motion.toggleIMULogging { logLibrary.refreshFiles() }
    } label: {
        Label(motion.isLoggingIMU ? "Stop Log (\(motion.imuLogCount))" : "Record IMU (10 Hz)", systemImage: motion.isLoggingIMU ? "stop.circle.fill" : "record.circle")
            .frame(maxWidth: .infinity)
    }
    .buttonStyle(LabActionButtonStyle(color: motion.isLoggingIMU ? LabTheme.crimson : LabTheme.copper, isActive: motion.isLoggingIMU))
    Button {
        logLibrary.refreshFiles()
        showDataViewerSheet = true
    } label: {
        Label("Viewer", systemImage: "chart.xyaxis.line")
    }
    .buttonStyle(LabActionButtonStyle(color: LabTheme.slate))
}
if let msg = motion.lastIMULogMessage {
    Text(msg).font(.system(size: 10.5, design: .monospaced)).foregroundStyle(LabTheme.secondaryText)
}
            }
        }
        .sheet(isPresented: $showDataViewerSheet) {
            LocalDataViewerSheet(library: logLibrary)
        }
    }
}
