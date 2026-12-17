import SwiftUI
import Combine
import Foundation
import CoreMotion
@preconcurrency import AVFoundation
import QuartzCore
import Darwin

@MainActor
final class VariometerQNHPlugin: InstrumentPlugin, ObservableObject {
    let id = "plugin.variometerQNH"
    let title = "Barometric Variometer & QNH Altimeter"
    let subtitle = "QNH sea-level calibration, aviation MSL altitude & climb/sink rate"
    let icon = "arrow.up.and.down.circle"
    let accent = LabTheme.cobalt
    let category = InstrumentCategory.motionPhysics

    let infoOverview = "Computes calibrated aviation/mountaineering altitude using the barometric hypsometric formula against a user-adjustable QNH sea-level pressure reference (default 1013.25 hPa), paired with a smoothed vertical speed variometer (m/s and ft/min) and optional audio tone cues."
    let hardwareSource = "CMAltimeter Barometric Pressure | International Standard Atmosphere | Audio Vario"
    let usageTips = "Set your local airport QNH (hPa) to calibrate barometric altitude. Enable Vario Audio for classic sailplane climb/sink beeps."

    @Published var isActive: Bool = false
    @Published var qnhHPa: Double = 1013.25 { didSet { recompute() } }
    @Published var stationPressureHPa: Double? = nil
    @Published var calibratedAltM: Double? = nil
    @Published var verticalSpeedMps: Double = 0
    @Published var audioCueEnabled: Bool = false {
        didSet { if !audioCueEnabled { stopAudio() } }
    }
    @Published var varioHistory: [Double] = Array(repeating: 0, count: 40)
    @Published var statusText: String = "Variometer Standby"

    private let altimeter = CMAltimeter()
    private let queue = OperationQueue()
    private var prevAltM: Double? = nil
    private var prevTime: TimeInterval = 0
    private var audioEngine: AVAudioEngine?
    private nonisolated let toneState = VarioToneState()

    init() {
        queue.maxConcurrentOperationCount = 1
    }

    func toggle(context: SharedSensorContext) {
        if isActive { pause() } else { start(context: context) }
    }

    func start(context: SharedSensorContext) {
        guard CMAltimeter.isRelativeAltitudeAvailable() else {
            statusText = "Barometer unavailable"
            return
        }
        prevAltM = nil
        prevTime = 0
        altimeter.startRelativeAltitudeUpdates(to: queue) { [weak self] data, _ in
            guard let data else { return }
            let hpa = data.pressure.doubleValue * 10.0
            let now = CACurrentMediaTime()
            Task { @MainActor [weak self] in
                guard let self else { return }
                self.stationPressureHPa = hpa
                self.recompute(sampleTime: now)
            }
        }
        isActive = true
        statusText = "Barometric Vario Active"
        if audioCueEnabled { startAudio(context: context) }
    }

    private func recompute(sampleTime: TimeInterval? = nil) {
        guard let p = stationPressureHPa, p > 100 else { return }
        let altM = 44330.0 * (1.0 - pow(p / qnhHPa, 1.0 / 5.255))
        calibratedAltM = altM

        if let sampleTime {
            if let lastA = prevAltM, prevTime > 0, sampleTime > prevTime {
                let dt = sampleTime - prevTime
                let rawV = (altM - lastA) / dt
                verticalSpeedMps = verticalSpeedMps * 0.72 + rawV * 0.28
                varioHistory.append(verticalSpeedMps)
                if varioHistory.count > 40 { varioHistory.removeFirst() }
                toneState.update(vsi: verticalSpeedMps)
            }
            prevAltM = altM
            prevTime = sampleTime
        }
    }

    func toggleAudio(context: SharedSensorContext) {
        audioCueEnabled.toggle()
        if audioCueEnabled && isActive { startAudio(context: context) }
        else { stopAudio() }
    }

    private func startAudio(context: SharedSensorContext) {
        context.pauseConflictingAudio()
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .default)
            try session.setActive(true)
            let eng = AVAudioEngine()
            let sr = session.sampleRate > 0 ? session.sampleRate : 48000.0
            let fmt = AVAudioFormat(standardFormatWithSampleRate: sr, channels: 1)!
            let state = toneState
            let node = AVAudioSourceNode(format: fmt) { _, _, count, ablPtr -> OSStatus in
                let abl = UnsafeMutableAudioBufferListPointer(ablPtr)
                guard let ptr = abl[0].mData?.assumingMemoryBound(to: Float.self) else { return noErr }
                state.render(ptr: ptr, count: Int(count), sampleRate: sr)
                return noErr
            }
            eng.attach(node)
            eng.connect(node, to: eng.mainMixerNode, format: fmt)
            try eng.start()
            audioEngine = eng
        } catch {
            audioCueEnabled = false
        }
    }

    private func stopAudio() {
        audioEngine?.stop()
        audioEngine = nil
    }

    func pause() {
        altimeter.stopRelativeAltitudeUpdates()
        stopAudio()
        isActive = false
        statusText = "Variometer Standby"
    }

    func resume() {}

    func makeBody(compact: Bool, context: SharedSensorContext) -> AnyView {
        AnyView(VariometerQNHView(plugin: self, context: context, compact: compact))
    }
}

private nonisolated final class VarioToneState: @unchecked Sendable {
    private let lock = NSLock()
    private var vsi: Double = 0
    private var phase: Double = 0
    private var cycleCounter: Int = 0

    func update(vsi: Double) {
        lock.lock(); defer { lock.unlock() }
        self.vsi = vsi
    }

    func render(ptr: UnsafeMutablePointer<Float>, count: Int, sampleRate: Double) {
        lock.lock()
        let v = vsi
        lock.unlock()
        guard abs(v) > 0.25 else {
            for i in 0..<count { ptr[i] = 0 }
            return
        }
        let freq = v > 0 ? min(1400.0, 520.0 + v * 160.0) : max(200.0, 360.0 + v * 45.0)
        for i in 0..<count {
            cycleCounter = (cycleCounter + 1) % Int(sampleRate * 0.45)
            let beepOn = v < 0 || cycleCounter < Int(sampleRate * 0.18)
            phase += 2.0 * .pi * freq / sampleRate
            ptr[i] = beepOn ? Float(0.14 * sin(phase)) : 0
        }
    }
}

private struct VariometerQNHView: View {
    @ObservedObject var plugin: VariometerQNHPlugin
    @ObservedObject var context: SharedSensorContext
    let compact: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(plugin.calibratedAltM.map { String(format: "%.1f m (%.0f ft)", $0, $0 * 3.28084) } ?? "-- m")
                        .font(.system(size: 16, weight: .bold, design: .monospaced))
                        .foregroundStyle(LabTheme.primaryText)
                    Text(String(format: "VSI %+.2f m/s (%+.0f fpm)", plugin.verticalSpeedMps, plugin.verticalSpeedMps * 196.85))
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(plugin.verticalSpeedMps >= 0 ? LabTheme.emerald : LabTheme.crimson)
                }
                Spacer()
                Button(plugin.isActive ? "Stop" : "Start") { plugin.toggle(context: context) }
                    .font(.system(size: 12, weight: .bold))
                    .padding(.horizontal, 12)
                    .frame(minHeight: 38)
                    .background(plugin.isActive ? LabTheme.crimson.opacity(0.14) : LabTheme.cobalt.opacity(0.14))
                    .foregroundStyle(plugin.isActive ? LabTheme.crimson : LabTheme.cobalt)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
            }

            HStack(spacing: 10) {
                MetricCell(label: "QNH REF", value: String(format: "%.2f hPa", plugin.qnhHPa))
                MetricCell(label: "STATION", value: plugin.stationPressureHPa.map { String(format: "%.2f hPa", $0) } ?? "--")
            }

            if !compact {
                HStack {
                    Text(String(format: "QNH: %.1f hPa", plugin.qnhHPa))
                        .font(.system(size: 11, weight: .bold, design: .monospaced))
                    Slider(value: $plugin.qnhHPa, in: 950...1050, step: 0.25)
                    Button("STD") { plugin.qnhHPa = 1013.25 }
                        .font(.system(size: 10, weight: .bold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 4)
                        .background(LabTheme.wellSurface)
                        .clipShape(RoundedRectangle(cornerRadius: 6))
                }

                Button(plugin.audioCueEnabled ? "Vario Audio: ON" : "Vario Audio: OFF") {
                    plugin.toggleAudio(context: context)
                }
                .font(.system(size: 11, weight: .bold))
                .frame(maxWidth: .infinity, minHeight: 34)
                .background(plugin.audioCueEnabled ? LabTheme.emerald.opacity(0.16) : LabTheme.wellSurface)
                .foregroundStyle(plugin.audioCueEnabled ? LabTheme.emerald : LabTheme.primaryText)
                .clipShape(RoundedRectangle(cornerRadius: 8))

                SparklineChartView(values: plugin.varioHistory, color: LabTheme.cobalt, title: "VERTICAL SPEED (VSI)", unit: "m/s")
            }
        }
    }
}
