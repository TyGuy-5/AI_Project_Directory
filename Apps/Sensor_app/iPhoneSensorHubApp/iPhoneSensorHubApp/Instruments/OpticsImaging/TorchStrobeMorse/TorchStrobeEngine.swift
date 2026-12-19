import Foundation
import Combine
import AVFoundation
import UIKit

@MainActor
final class FlashlightLabManager: ObservableObject {
    @Published var isHardwareAvailable: Bool = false
    @Published var isTorchOn: Bool = false
    @Published var brightness: Double = 0.75 {
        didSet {
            if isTorchOn && !isStrobeActive && !isMorseActive {
                if !SharedTorchHelper.setTorch(on: true, level: Float(brightness), device: cachedDevice) {
                    statusText = "Torch unavailable or locked"
                }
            }
        }
    }
    @Published var isStrobeActive: Bool = false
    @Published var strobeHz: Double = 10.0
    @Published var strobeDutyCycle: Double = 0.25
    @Published var isMorseActive: Bool = false
    @Published var morseMessage: String = "SOS"
    @Published var morseWPM: Double = 10.0
    @Published var activeMorseSymbol: String = "--"
    @Published var lightboxKelvin: Double = 5500.0
    @Published var statusText: String = "Torch Standby"

    var isAnyTorchModeActive: Bool {
        isTorchOn || isStrobeActive || isMorseActive
    }

    var strobeRPM: Double { strobeHz * 60.0 }

    private var pulseTask: Task<Void, Never>? = nil
    private var torchGeneration: Int = 0
    private let cachedDevice: AVCaptureDevice?
    weak var sharedContext: SharedSensorContext?

    private static let morseTable: [Character: String] = [
        "A": ".-", "B": "-...", "C": "-.-.", "D": "-..", "E": ".", "F": "..-.",
        "G": "--.", "H": "....", "I": "..", "J": ".---", "K": "-.-", "L": ".-..",
        "M": "--", "N": "-.", "O": "---", "P": ".--.", "Q": "--.-", "R": ".-.",
        "S": "...", "T": "-", "U": "..-", "V": "...-", "W": ".--", "X": "-..-",
        "Y": "-.--", "Z": "--..",
        "0": "-----", "1": ".----", "2": "..---", "3": "...--", "4": "....-",
        "5": ".....", "6": "-....", "7": "--...", "8": "---..", "9": "----."
    ]

    init() {
        cachedDevice = AVCaptureDevice.default(for: .video)
        isHardwareAvailable = cachedDevice?.hasTorch ?? false
    }

    func multiplyStrobe(_ factor: Double) {
        strobeHz = Swift.max(1.0, Swift.min(60.0, strobeHz * factor))
        if isStrobeActive {
            statusText = String(format: "Strobe %.2f Hz (%.0f RPM)", strobeHz, strobeRPM)
        }
    }

    func toggleTorch() {
        if isTorchOn && !isStrobeActive && !isMorseActive {
            stopAll()
        } else {
            stopAll(releaseLease: false)
            guard isHardwareAvailable else {
                statusText = "Rear LED Torch unavailable (Simulator/No Flash)"
                return
            }
            sharedContext?.acquireResources([.torch], ownerID: "instrument.torchStrobe", label: "Torch") { [weak self] in
                self?.stopAll()
            }
            isTorchOn = SharedTorchHelper.setTorch(on: true, level: Float(brightness), device: cachedDevice)
            statusText = isTorchOn
                ? String(format: "Steady Torch Active (%.0f%%)", brightness * 100)
                : "Torch failed to engage"
            if !isTorchOn {
                sharedContext?.releaseResources(ownerID: "instrument.torchStrobe")
            }
        }
    }

    func toggleStrobe() {
        if isStrobeActive {
            stopAll()
        } else {
            stopAll(releaseLease: false)
            guard isHardwareAvailable else {
                statusText = "Rear LED Torch unavailable (Simulator/No Flash)"
                return
            }
            sharedContext?.acquireResources([.torch], ownerID: "instrument.torchStrobe", label: "Strobe RPM") { [weak self] in
                self?.stopAll()
            }
            torchGeneration &+= 1
            let gen = torchGeneration
            isStrobeActive = true
            statusText = String(format: "Strobe %.2f Hz (%.0f RPM)", strobeHz, strobeRPM)
            startStrobeLoop(generation: gen)
        }
    }

    private func startStrobeLoop(generation gen: Int) {
        pulseTask?.cancel()
        pulseTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                guard let self, self.torchGeneration == gen, self.isStrobeActive else { break }
                // Read live parameters inside loop so slider drags never cancel/respawn tasks.
                let hz = Swift.max(1.0, Swift.min(60.0, self.strobeHz))
                let duty = Swift.max(0.10, Swift.min(0.80, self.strobeDutyCycle))
                let period = 1.0 / hz
                let onNs = UInt64(Swift.max(0.002, period * duty) * 1_000_000_000.0)
                let offNs = UInt64(Swift.max(0.002, period * (1.0 - duty)) * 1_000_000_000.0)
                let level = Float(self.brightness)

                self.isTorchOn = true
                _ = SharedTorchHelper.setTorch(on: true, level: level, device: self.cachedDevice)
                try? await Task.sleep(nanoseconds: onNs)
                if Task.isCancelled || self.torchGeneration != gen || !self.isStrobeActive { break }
                self.isTorchOn = false
                _ = SharedTorchHelper.setTorch(on: false, level: 0, device: self.cachedDevice)
                try? await Task.sleep(nanoseconds: offNs)
            }
            // Only turn off torch if this generation still owns it.
            if let self, self.torchGeneration == gen {
                self.isTorchOn = false
                _ = SharedTorchHelper.setTorch(on: false, level: 0, device: self.cachedDevice)
            }
        }
    }

    func toggleMorse(presetText: String? = nil) {
        if let presetText { morseMessage = presetText }
        if isMorseActive && presetText == nil {
            stopAll()
            return
        }
        stopAll(releaseLease: false)
        guard isHardwareAvailable else {
            statusText = "Rear LED Torch unavailable (Simulator/No Flash)"
            return
        }
        let clean = morseMessage.uppercased().trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else {
            statusText = "Enter text for Morse transmission"
            return
        }
        sharedContext?.acquireResources([.torch], ownerID: "instrument.torchStrobe", label: "Morse TX") { [weak self] in
            self?.stopAll()
        }
        torchGeneration &+= 1
        let gen = torchGeneration
        isMorseActive = true
        statusText = "Transmitting Optical Morse: \(clean)"

        let unitSec = 1.2 / Swift.max(5.0, Swift.min(25.0, morseWPM))
        let unitNs = UInt64(unitSec * 1_000_000_000.0)

        pulseTask = Task { @MainActor [weak self] in
            while !Task.isCancelled {
                guard let self, self.torchGeneration == gen, self.isMorseActive else { break }
                for ch in clean {
                    if Task.isCancelled || self.torchGeneration != gen || !self.isMorseActive { break }
                    if ch == " " {
                        self.activeMorseSymbol = "SPACE"
                        try? await Task.sleep(nanoseconds: unitNs * 4)
                        continue
                    }
                    guard let code = Self.morseTable[ch] else { continue }
                    self.activeMorseSymbol = "\(ch) (\(code))"
                    for sym in code {
                        if Task.isCancelled || self.torchGeneration != gen || !self.isMorseActive { break }
                        let durUnits: UInt64 = (sym == "-") ? 3 : 1
                        self.isTorchOn = true
                        _ = SharedTorchHelper.setTorch(on: true, level: Float(self.brightness), device: self.cachedDevice)
                        try? await Task.sleep(nanoseconds: unitNs * durUnits)
                        if Task.isCancelled || self.torchGeneration != gen || !self.isMorseActive { break }
                        self.isTorchOn = false
                        _ = SharedTorchHelper.setTorch(on: false, level: 0, device: self.cachedDevice)
                        try? await Task.sleep(nanoseconds: unitNs)
                    }
                    try? await Task.sleep(nanoseconds: unitNs * 2)
                }
                if Task.isCancelled || self.torchGeneration != gen || !self.isMorseActive { break }
                self.activeMorseSymbol = "PAUSE"
                try? await Task.sleep(nanoseconds: unitNs * 6)
            }
            if let self, self.torchGeneration == gen {
                self.isTorchOn = false
                _ = SharedTorchHelper.setTorch(on: false, level: 0, device: self.cachedDevice)
            }
        }
    }

    func stopAll(releaseLease: Bool = true) {
        torchGeneration &+= 1
        pulseTask?.cancel()
        pulseTask = nil
        isStrobeActive = false
        isMorseActive = false
        isTorchOn = false
        activeMorseSymbol = "--"
        _ = SharedTorchHelper.setTorch(on: false, level: 0, device: cachedDevice)
        statusText = "Torch Standby"
        if releaseLease {
            sharedContext?.releaseResources(ownerID: "instrument.torchStrobe")
        }
    }
}
