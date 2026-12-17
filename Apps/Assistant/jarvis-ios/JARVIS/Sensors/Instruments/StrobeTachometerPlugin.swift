import SwiftUI
import Combine
import Foundation
@preconcurrency import AVFoundation

@MainActor
final class StrobeTachometerPlugin: InstrumentPlugin, ObservableObject {
    let id = "plugin.strobeTach"
    let title = "Optical Strobe RPM Tachometer"
    let subtitle = "Sync LED torch strobe frequency to freeze rotating machinery & read RPM"
    let icon = "fan.oscillation"
    let accent = LabTheme.amber
    let category = InstrumentCategory.opticsVision

    let infoOverview = "Drives the rear True Tone LED torch as a variable-frequency stroboscope (1.0 to 60.0 Hz) to optically freeze spinning fans, rotors, or shafts. Converts flash frequency directly to revolutions per minute (RPM = Hz × 60) with ×2 and ÷2 harmonic verification."
    let hardwareSource = "AVCaptureDevice Rear LED Torch | High-Resolution Strobe Timer"
    let usageTips = "Start at a higher frequency and sweep downward until the spinning mark appears stationary. Tap ÷2 to verify you haven't locked onto a 2x harmonic!"

    @Published var isActive: Bool = false
    @Published var strobeHz: Double = 20.0 {
        didSet {
            if isActive { restartLoop() }
        }
    }
    @Published var dutyCycle: Double = 0.20
    @Published var brightness: Double = 0.85
    @Published var statusText: String = "Tachometer Standby"

    private var strobeTask: Task<Void, Never>? = nil

    var rpm: Double { strobeHz * 60.0 }

    func toggle(context: SharedSensorContext) {
        if isActive {
            pause()
        } else {
            context.pauseConflictingTorch()
            isActive = true
            statusText = String(format: "Strobe Active | %.0f RPM", rpm)
            restartLoop()
        }
    }

    func multiplyBy(_ factor: Double) {
        strobeHz = Swift.min(60.0, Swift.max(1.0, strobeHz * factor))
    }

    private func restartLoop() {
        strobeTask?.cancel()
        let hz = Swift.max(1.0, Swift.min(60.0, strobeHz))
        let periodSec = 1.0 / hz
        let onNs = UInt64(periodSec * dutyCycle * 1_000_000_000.0)
        let offNs = UInt64(periodSec * (1.0 - dutyCycle) * 1_000_000_000.0)
        let lvl = Float(Swift.max(0.05, Swift.min(1.0, brightness)))

        statusText = String(format: "Strobe %.2f Hz | %.0f RPM", hz, hz * 60.0)
        strobeTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                guard let self, self.isActive else { break }
                Self.setTorch(on: true, level: lvl)
                try? await Task.sleep(nanoseconds: max(1_000_000, onNs))
                if Task.isCancelled || !self.isActive { break }
                Self.setTorch(on: false, level: 0)
                try? await Task.sleep(nanoseconds: max(1_000_000, offNs))
            }
            Self.setTorch(on: false, level: 0)
        }
    }

    private static func setTorch(on: Bool, level: Float) {
        guard let dev = AVCaptureDevice.default(for: .video), dev.hasTorch else { return }
        try? dev.lockForConfiguration()
        if on {
            try? dev.setTorchModeOn(level: level)
        } else {
            dev.torchMode = .off
        }
        dev.unlockForConfiguration()
    }

    func pause() {
        isActive = false
        strobeTask?.cancel()
        strobeTask = nil
        Self.setTorch(on: false, level: 0)
        statusText = "Tachometer Standby"
    }

    func resume() {}

    func makeBody(compact: Bool, context: SharedSensorContext) -> AnyView {
        AnyView(StrobeTachometerView(plugin: self, context: context, compact: compact))
    }
}

private struct StrobeTachometerView: View {
    @ObservedObject var plugin: StrobeTachometerPlugin
    @ObservedObject var context: SharedSensorContext
    let compact: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(String(format: "%.0f RPM", plugin.rpm))
                        .font(.system(size: 20, weight: .bold, design: .monospaced))
                        .foregroundStyle(plugin.isActive ? LabTheme.amber : LabTheme.primaryText)
                    Text(String(format: "%.2f Hz | %@", plugin.strobeHz, plugin.statusText))
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(LabTheme.secondaryText)
                        .lineLimit(1)
                }
                Spacer()
                Button(plugin.isActive ? "Stop" : "Strobe") { plugin.toggle(context: context) }
                    .font(.system(size: 12, weight: .bold))
                    .padding(.horizontal, 12)
                    .frame(minHeight: 38)
                    .background(plugin.isActive ? LabTheme.crimson.opacity(0.14) : LabTheme.amber.opacity(0.14))
                    .foregroundStyle(plugin.isActive ? LabTheme.crimson : LabTheme.amber)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
            }

            if !compact {
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(String(format: "Frequency: %.2f Hz (%.0f RPM)", plugin.strobeHz, plugin.rpm))
                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                        Spacer()
                        Button("÷2") { plugin.multiplyBy(0.5) }
                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(LabTheme.wellSurface)
                            .clipShape(RoundedRectangle(cornerRadius: 6))
                        Button("×2") { plugin.multiplyBy(2.0) }
                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                            .padding(.horizontal, 8)
                            .padding(.vertical, 4)
                            .background(LabTheme.wellSurface)
                            .clipShape(RoundedRectangle(cornerRadius: 6))
                    }
                    Slider(value: $plugin.strobeHz, in: 1.0...60.0, step: 0.25)
                        .tint(LabTheme.amber)

                    HStack {
                        Button("-0.25 Hz") { plugin.strobeHz = max(1.0, plugin.strobeHz - 0.25) }
                        Spacer()
                        Button("+0.25 Hz") { plugin.strobeHz = min(60.0, plugin.strobeHz + 0.25) }
                    }
                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                    .foregroundStyle(LabTheme.cobalt)
                }
            }
        }
    }
}
