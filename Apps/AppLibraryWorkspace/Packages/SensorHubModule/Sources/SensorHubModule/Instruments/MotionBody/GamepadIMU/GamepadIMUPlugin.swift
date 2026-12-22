import Combine
import Foundation
import SwiftUI
import GameController
import Darwin

@MainActor
final class GamepadIMUPlugin: ObservableObject, InstrumentPlugin {
    let descriptor = InstrumentDescriptor(
        id: "plugin.gamepadIMU",
        title: "Remote Gamepad 6-Axis IMU",
        subtitle: "Wireless DualSense / Switch Pro accel & gyro telemetry",
        symbol: "gamecontroller.fill",
        accentHex: 0x38475E,
        category: .motionBody,
        tags: [.hardware, .wireless, .field],
        resources: [],
        permissions: [],
        requirements: [],
        isPassiveSafe: false,
        infoOverview: "Streams live 6-axis accelerometer, gravity vector, and gyroscope rotation rates from any paired GameController hardware with motion support (such as PS5 DualSense or Nintendo Switch Pro).",
        hardwareSource: "GameController (GCController + GCMotion)",
        usageTips: "Pair a DualSense or Switch Pro controller in iOS Bluetooth Settings, then tap Connect to stream its remote IMU."
    )

    var isRunning: Bool { isStreaming }

    @Published var isStreaming: Bool = false
    @Published var controllerName: String = "No Controller Paired"
    @Published var userAccelG: Double = 0
    @Published var gyroMagRadS: Double = 0
    @Published var pitchDeg: Double = 0
    @Published var rollDeg: Double = 0
    @Published var accelHistory: [Double] = Array(repeating: 0, count: 60)
    @Published var statusText: String = "Pair a motion-capable controller via Bluetooth"

    private var activeController: GCController?
    private var connectObs: NSObjectProtocol?
    private var disconnectObs: NSObjectProtocol?
    weak var boundContext: SharedSensorContext?

    init() {
        connectObs = NotificationCenter.default.addObserver(forName: .GCControllerDidConnect, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor [weak self] in self?.refreshControllers() }
        }
        disconnectObs = NotificationCenter.default.addObserver(forName: .GCControllerDidDisconnect, object: nil, queue: .main) { [weak self] _ in
            Task { @MainActor [weak self] in
                self?.pause()
                self?.refreshControllers()
            }
        }
        refreshControllers()
    }

    deinit {
        if let o = connectObs { NotificationCenter.default.removeObserver(o) }
        if let o = disconnectObs { NotificationCenter.default.removeObserver(o) }
    }

    func refreshControllers() {
        if let c = GCController.controllers().first(where: { $0.motion != nil }) {
            controllerName = c.vendorName ?? "Wireless Controller"
            statusText = "Ready: \(controllerName)"
        } else {
            controllerName = "No Motion Controller"
            statusText = "Pair a DualSense / Switch Pro controller in iOS Bluetooth"
        }
    }

    func toggle(context: SharedSensorContext) {
        boundContext = context
        if isStreaming { pause() } else { start(context: context) }
    }

    func start(context: SharedSensorContext) {
        boundContext = context
        guard let ctrl = GCController.controllers().first(where: { $0.motion != nil }),
              let motion = ctrl.motion else {
            refreshControllers()
            return
        }
        activeController = ctrl
        controllerName = ctrl.vendorName ?? "Wireless Controller"
        motion.sensorsActive = true
        isStreaming = true
        statusText = "Streaming remote 6-axis IMU"
        context.setPluginActive(descriptor.id, isActive: true)

        motion.valueChangedHandler = { [weak self] m in
            let ua = m.userAcceleration
            let g = m.gravity
            let r = m.rotationRate
            let uMag = Darwin.sqrt(ua.x * ua.x + ua.y * ua.y + ua.z * ua.z)
            let rMag = Darwin.sqrt(r.x * r.x + r.y * r.y + r.z * r.z)
            let pitch = Darwin.atan2(-g.x, Darwin.sqrt(g.y * g.y + g.z * g.z)) * 180.0 / .pi
            let roll = Darwin.atan2(g.y, g.z) * 180.0 / .pi
            Task { @MainActor [weak self] in
                guard let self, self.isStreaming else { return }
                self.userAccelG = uMag
                self.gyroMagRadS = rMag
                self.pitchDeg = pitch
                self.rollDeg = roll
                self.accelHistory.append(uMag)
                if self.accelHistory.count > 60 { self.accelHistory.removeFirst() }
            }
        }
    }

    func pause() {
        activeController?.motion?.valueChangedHandler = nil
        activeController?.motion?.sensorsActive = false
        activeController = nil
        isStreaming = false
        boundContext?.setPluginActive(descriptor.id, isActive: false)
        refreshControllers()
    }

    func resume() {}

    func makeBody(compact: Bool, context: SharedSensorContext) -> AnyView {
        boundContext = context
        return AnyView(GamepadIMUView(plugin: self, context: context, compact: compact))
    }
}

struct GamepadIMUView: View {
    @ObservedObject var plugin: GamepadIMUPlugin
    @ObservedObject var context: SharedSensorContext
    let compact: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(plugin.controllerName)
                        .font(.system(size: 14, weight: .bold, design: .monospaced))
                        .foregroundStyle(LabTheme.primaryText)
                    Text(plugin.statusText)
                        .font(.system(size: 10.5, design: .monospaced))
                        .foregroundStyle(LabTheme.secondaryText)
                        .lineLimit(1)
                }
                Spacer()
                Button(plugin.isStreaming ? "Stop" : "Stream") { plugin.toggle(context: context) }
                    .buttonStyle(LabActionButtonStyle(color: plugin.isStreaming ? LabTheme.crimson : LabTheme.slate, isActive: plugin.isStreaming))
            }
            HStack(spacing: 8) {
                MetricCell(label: "ACCEL", value: String(format: "%.3f g", plugin.userAccelG))
                MetricCell(label: "GYRO", value: String(format: "%.2f r/s", plugin.gyroMagRadS))
                MetricCell(label: "TILT", value: String(format: "%+.0f° / %+.0f°", plugin.pitchDeg, plugin.rollDeg))
            }
            if !compact {
                SparklineChartView(values: plugin.accelHistory, color: LabTheme.slate, title: "REMOTE CONTROLLER VIBRATION (g)", unit: "g")
            }
        }
    }
}
