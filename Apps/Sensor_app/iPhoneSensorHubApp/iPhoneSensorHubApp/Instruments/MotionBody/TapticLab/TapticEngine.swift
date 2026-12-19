import Foundation
import Combine
import CoreHaptics
import UIKit
import QuartzCore
import Darwin

enum TapticPatternPreset: String, CaseIterable, Identifiable {
    case heartbeat = "Heartbeat"
    case doubleClick = "Double Click"
    case morseSOS = "Morse SOS"
    case geigerBurst = "Geiger Burst"
    case rampUp = "Torque Ramp"

    var id: String { rawValue }
}

@MainActor
final class TapticResonanceManager: ObservableObject {
    @Published var isSupported: Bool = CHHapticEngine.capabilitiesForHardware().supportsHaptics
    @Published var intensity: Double = 0.85 { didSet { updateContinuousParameters() } }
    @Published var sharpness: Double = 0.50 { didSet { updateContinuousParameters() } }
    @Published var sweepDurationSec: Double = 2.0
    @Published var isContinuousActive: Bool = false
    @Published var isSweeping: Bool = false
    @Published var isMetronomeActive: Bool = false
    @Published var metronomeBPM: Double = 100.0 {
        didSet {
            if isMetronomeActive { rescheduleMetronomeTimer() }
        }
    }

    @Published var peakMeasuredG: Double = 0.0
    @Published var peakResonanceSharpnessPct: Int = 0
    @Published var currentSweepSharpnessPct: Int = 0
    @Published var statusText: String = "Ready"

    private var engine: CHHapticEngine?
    private var continuousPlayer: CHHapticAdvancedPatternPlayer?
    private var metronomeTimer: Timer?
    private var sweepProgressTimer: Timer?
    private var sweepStartDate: Date? = nil

    init() {
        if !isSupported { statusText = "Taptic Engine unavailable (Simulator/Mac)" }
    }

    private func ensureEngine() -> CHHapticEngine? {
        guard isSupported else { return nil }
        if let engine { return engine }
        do {
            let newEngine = try CHHapticEngine()
            newEngine.resetHandler = { [weak self] in
                Task { @MainActor [weak self] in
                    self?.stopAll()
                    self?.statusText = "Haptic engine reset"
                }
            }
            newEngine.stoppedHandler = { [weak self] _ in
                Task { @MainActor [weak self] in
                    self?.isContinuousActive = false
                    self?.isSweeping = false
                    self?.continuousPlayer = nil
                }
            }
            try newEngine.start()
            engine = newEngine
            return newEngine
        } catch {
            statusText = "Haptic error: \(error.localizedDescription)"
            return nil
        }
    }

    func recordChassisVibration(_ vibG: Double) {
        guard isSweeping || isContinuousActive else { return }
        if vibG > peakMeasuredG {
            peakMeasuredG = vibG
            if isSweeping, let start = sweepStartDate {
                let frac = Swift.min(Swift.max(Date().timeIntervalSince(start) / Swift.max(sweepDurationSec, 0.2), 0.0), 1.0)
                peakResonanceSharpnessPct = Int((frac * 100.0).rounded())
            } else {
                peakResonanceSharpnessPct = Int((sharpness * 100.0).rounded())
            }
        }
    }

    func resetPeakMetrics() {
        peakMeasuredG = 0.0
        peakResonanceSharpnessPct = 0
    }

    func fireTransientPulse() {
        guard let engine = ensureEngine() else { return }
        do {
            try engine.start()
            let event = CHHapticEvent(
                eventType: .hapticTransient,
                parameters: [
                    CHHapticEventParameter(parameterID: .hapticIntensity, value: Float(intensity)),
                    CHHapticEventParameter(parameterID: .hapticSharpness, value: Float(sharpness))
                ],
                relativeTime: 0
            )
            let pattern = try CHHapticPattern(events: [event], parameters: [])
            let player = try engine.makePlayer(with: pattern)
            try player.start(atTime: 0)
            statusText = String(format: "Pulse Fired (I: %.0f%%, S: %.0f%%)", intensity * 100, sharpness * 100)
        } catch {
            statusText = "Pulse failed: \(error.localizedDescription)"
        }
    }

    func toggleContinuousDrive() {
        if isContinuousActive { stopContinuousDrive() } else { startContinuousDrive() }
    }

    private func startContinuousDrive() {
        stopMetronome()
        guard let engine = ensureEngine() else { return }
        resetPeakMetrics()
        do {
            try engine.start()
            let event = CHHapticEvent(
                eventType: .hapticContinuous,
                parameters: [
                    CHHapticEventParameter(parameterID: .hapticIntensity, value: Float(intensity)),
                    CHHapticEventParameter(parameterID: .hapticSharpness, value: Float(sharpness))
                ],
                relativeTime: 0,
                duration: 30.0
            )
            let pattern = try CHHapticPattern(events: [event], parameters: [])
            let player = try engine.makeAdvancedPlayer(with: pattern)
            player.loopEnabled = true
            try player.start(atTime: 0)
            continuousPlayer = player
            isContinuousActive = true
            statusText = "Continuous Drive Active"
        } catch {
            statusText = "Continuous failed: \(error.localizedDescription)"
        }
    }

    func stopContinuousDrive() {
        try? continuousPlayer?.stop(atTime: 0)
        continuousPlayer = nil
        isContinuousActive = false
        statusText = "Continuous Drive Stopped"
    }

    private func updateContinuousParameters() {
        guard isContinuousActive, let player = continuousPlayer else { return }
        let pInt = CHHapticDynamicParameter(parameterID: .hapticIntensityControl, value: Float(intensity), relativeTime: 0)
        let pShp = CHHapticDynamicParameter(parameterID: .hapticSharpnessControl, value: Float(sharpness), relativeTime: 0)
        try? player.sendParameters([pInt, pShp], atTime: 0)
    }

    func fireResonanceSweep() {
        stopContinuousDrive()
        stopMetronome()
        guard let engine = ensureEngine() else { return }
        resetPeakMetrics()
        let dur = sweepDurationSec

        do {
            try engine.start()
            let event = CHHapticEvent(
                eventType: .hapticContinuous,
                parameters: [
                    CHHapticEventParameter(parameterID: .hapticIntensity, value: Float(intensity)),
                    CHHapticEventParameter(parameterID: .hapticSharpness, value: 0.0)
                ],
                relativeTime: 0,
                duration: dur
            )
            let curve = CHHapticParameterCurve(
                parameterID: .hapticSharpnessControl,
                controlPoints: [
                    .init(relativeTime: 0.0, value: 0.0),
                    .init(relativeTime: dur, value: 1.0)
                ],
                relativeTime: 0
            )
            let pattern = try CHHapticPattern(events: [event], parameterCurves: [curve])
            let player = try engine.makePlayer(with: pattern)
            try player.start(atTime: 0)

            isSweeping = true
            sweepStartDate = Date()
            statusText = String(format: "Sweeping 0%% to 100%% Sharpness (%.1fs)...", dur)

            sweepProgressTimer?.invalidate()
            sweepProgressTimer = Timer.scheduledTimer(withTimeInterval: 0.05, repeats: true) { [weak self] _ in
                Task { @MainActor [weak self] in
                    guard let self, let start = self.sweepStartDate else { return }
                    let elapsed = Date().timeIntervalSince(start)
                    let frac = Swift.min(elapsed / Swift.max(dur, 0.2), 1.0)
                    self.currentSweepSharpnessPct = Int((frac * 100.0).rounded())
                    if elapsed >= dur {
                        self.isSweeping = false
                        self.sweepProgressTimer?.invalidate()
                        self.sweepProgressTimer = nil
                        self.statusText = String(format: "Peak Resonance: %.3f g @ %d%% Sharpness", self.peakMeasuredG, self.peakResonanceSharpnessPct)
                    }
                }
            }
        } catch {
            statusText = "Sweep failed: \(error.localizedDescription)"
        }
    }

    func firePattern(_ preset: TapticPatternPreset) {
        stopContinuousDrive()
        guard let engine = ensureEngine() else { return }
        var events: [CHHapticEvent] = []
        let amp = Float(intensity)

        switch preset {
        case .heartbeat:
            events = [
                CHHapticEvent(eventType: .hapticTransient, parameters: [.init(parameterID: .hapticIntensity, value: amp), .init(parameterID: .hapticSharpness, value: 0.25)], relativeTime: 0.0),
                CHHapticEvent(eventType: .hapticTransient, parameters: [.init(parameterID: .hapticIntensity, value: amp * 0.72), .init(parameterID: .hapticSharpness, value: 0.45)], relativeTime: 0.22),
                CHHapticEvent(eventType: .hapticTransient, parameters: [.init(parameterID: .hapticIntensity, value: amp), .init(parameterID: .hapticSharpness, value: 0.25)], relativeTime: 0.90),
                CHHapticEvent(eventType: .hapticTransient, parameters: [.init(parameterID: .hapticIntensity, value: amp * 0.72), .init(parameterID: .hapticSharpness, value: 0.45)], relativeTime: 1.12)
            ]
        case .doubleClick:
            events = [
                CHHapticEvent(eventType: .hapticTransient, parameters: [.init(parameterID: .hapticIntensity, value: amp), .init(parameterID: .hapticSharpness, value: 0.9)], relativeTime: 0.0),
                CHHapticEvent(eventType: .hapticTransient, parameters: [.init(parameterID: .hapticIntensity, value: amp), .init(parameterID: .hapticSharpness, value: 0.95)], relativeTime: 0.11)
            ]
        case .morseSOS:
            let times: [(t: Double, d: Double)] = [
                (0.0, 0.08), (0.16, 0.08), (0.32, 0.08),
                (0.56, 0.24), (0.90, 0.24), (1.24, 0.24),
                (1.66, 0.08), (1.82, 0.08), (1.98, 0.08)
            ]
            events = times.map {
                CHHapticEvent(eventType: .hapticContinuous, parameters: [.init(parameterID: .hapticIntensity, value: amp), .init(parameterID: .hapticSharpness, value: 0.65)], relativeTime: $0.t, duration: $0.d)
            }
        case .geigerBurst:
            let offsets: [Double] = [0.0, 0.06, 0.18, 0.21, 0.29, 0.44, 0.47, 0.51, 0.63, 0.78]
            events = offsets.map {
                CHHapticEvent(eventType: .hapticTransient, parameters: [.init(parameterID: .hapticIntensity, value: amp), .init(parameterID: .hapticSharpness, value: 1.0)], relativeTime: $0)
            }
        case .rampUp:
            events = [
                CHHapticEvent(eventType: .hapticContinuous, parameters: [.init(parameterID: .hapticIntensity, value: 0.15), .init(parameterID: .hapticSharpness, value: 0.2)], relativeTime: 0.0, duration: 1.5)
            ]
        }

        do {
            try engine.start()
            var curves: [CHHapticParameterCurve] = []
            if preset == .rampUp {
                curves.append(CHHapticParameterCurve(parameterID: .hapticIntensityControl, controlPoints: [.init(relativeTime: 0.0, value: 0.1), .init(relativeTime: 1.5, value: amp)], relativeTime: 0))
            }
            let pattern = try CHHapticPattern(events: events, parameterCurves: curves)
            let player = try engine.makePlayer(with: pattern)
            try player.start(atTime: 0)
            statusText = "Played Pattern: \(preset.rawValue)"
        } catch {
            statusText = "Pattern error: \(error.localizedDescription)"
        }
    }

    func toggleMetronome() {
        if isMetronomeActive { stopMetronome() } else { startMetronome() }
    }

    func stopAll() {
        stopContinuousDrive()
        stopMetronome()
        sweepProgressTimer?.invalidate()
        sweepProgressTimer = nil
        isSweeping = false
        sweepStartDate = nil
    }

    private func startMetronome() {
        stopContinuousDrive()
        sweepProgressTimer?.invalidate()
        sweepProgressTimer = nil
        isSweeping = false
        guard isSupported else { return }
        isMetronomeActive = true
        statusText = String(format: "Metronome Running | %.0f BPM", metronomeBPM)
        fireTransientPulse()
        rescheduleMetronomeTimer()
    }

    private func rescheduleMetronomeTimer() {
        let interval = 60.0 / Swift.max(40.0, Swift.min(metronomeBPM, 220.0))
        statusText = String(format: "Metronome Running | %.0f BPM", metronomeBPM)
        metronomeTimer?.invalidate()
        metronomeTimer = Timer.scheduledTimer(withTimeInterval: interval, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self, self.isMetronomeActive else { return }
                self.fireTransientPulse()
            }
        }
    }

    func stopMetronome() {
        metronomeTimer?.invalidate()
        metronomeTimer = nil
        isMetronomeActive = false
    }
}
