import SwiftUI
import Combine
import Foundation
@preconcurrency import AVFoundation
import Darwin

enum AudioModemMode: String, CaseIterable, Identifiable {
    case dtmf = "DTMF"
    case morse = "Morse"
    case fsk = "FSK 1200/2200"
    var id: String { rawValue }
}

@MainActor
final class DTMFModemPlugin: InstrumentPlugin, ObservableObject {
    let id = "plugin.dtmfModem"
    let title = "DTMF, Morse & FSK Audio Modem"
    let subtitle = "Goertzel touch-tone decoder/encoder, Morse & Bell-202 FSK"
    let icon = "phone.badge.waveform"
    let accent = LabTheme.amber
    let category = InstrumentCategory.acousticsDSP

    let infoOverview = "Decodes live microphone audio using an 8-frequency Goertzel DTMF filter bank (697–1633 Hz), Morse tone envelope timing, and 1200/2200 Hz FSK mark/space tones — plus transmits synthesized DTMF tones or FSK test packets through the speaker."
    let hardwareSource = "AVAudioEngine | 8-Bin Goertzel Filter Bank | Bell-202 1200/2200 Hz FSK"
    let usageTips = "Tap Listen to decode DTMF keypads, Morse tones, or FSK mark/space frames from another device's speaker, or tap Transmit to broadcast tones."

    @Published var isListening: Bool = false
    @Published var mode: AudioModemMode = .dtmf {
        didSet { modeMirror = mode }
    }
    @Published var decodedText: String = ""
    @Published var txText: String = "1234*#"
    @Published var lastDetectedSymbol: String = "--"
    @Published var statusText: String = "Audio Modem Standby"

    private var rxEngine: AVAudioEngine?
    private var txEngine: AVAudioEngine?
    private nonisolated let dsp = ModemDSPState()
    private nonisolated(unsafe) var modeMirror: AudioModemMode = .dtmf

    private static let dtmfFreqs: [String: (Double, Double)] = [
        "1": (697, 1209), "2": (697, 1336), "3": (697, 1477), "A": (697, 1633),
        "4": (770, 1209), "5": (770, 1336), "6": (770, 1477), "B": (770, 1633),
        "7": (852, 1209), "8": (852, 1336), "9": (852, 1477), "C": (852, 1633),
        "*": (941, 1209), "0": (941, 1336), "#": (941, 1477), "D": (941, 1633)
    ]

    func toggleListen(context: SharedSensorContext) {
        if isListening { pause() } else { startListen(context: context) }
    }

    private func startListen(context: SharedSensorContext) {
        context.pauseConflictingAudio()
        AVAudioApplication.requestRecordPermission { granted in
            Task { @MainActor [weak self] in
                guard let self, granted else { return }
                self.launchReceiver()
            }
        }
    }

    private func launchReceiver() {
        pause()
        dsp.reset()
        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playAndRecord, mode: .measurement, options: [.defaultToSpeaker])
            try session.setActive(true)

            let eng = AVAudioEngine()
            let input = eng.inputNode
            let fmt = input.outputFormat(forBus: 0)
            let sr = fmt.sampleRate > 0 ? fmt.sampleRate : 48000.0
            let state = dsp

            input.installTap(onBus: 0, bufferSize: 1024, format: fmt) { [weak self] buffer, _ in
                guard let self, let ch = buffer.floatChannelData?[0] else { return }
                let n = Int(buffer.frameLength)
                let activeMode = self.modeMirror
                if let token = state.process(ptr: ch, count: n, sampleRate: sr, mode: activeMode) {
                    Task { @MainActor [weak self] in
                        guard let self else { return }
                        self.lastDetectedSymbol = token
                        self.decodedText += token
                        if self.decodedText.count > 80 {
                            self.decodedText = String(self.decodedText.suffix(80))
                        }
                    }
                }
            }
            try eng.start()
            rxEngine = eng
            isListening = true
            statusText = "Decoding \(mode.rawValue)..."
        } catch {
            statusText = "Modem Error: \(error.localizedDescription)"
            isListening = false
        }
    }

    func transmitSequence(context: SharedSensorContext) {
        pause()
        context.pauseConflictingAudio()
        let text = txText.uppercased()
        guard !text.isEmpty else { return }

        do {
            let session = AVAudioSession.sharedInstance()
            try session.setCategory(.playback, mode: .default)
            try session.setActive(true)

            let eng = AVAudioEngine()
            let sr = session.sampleRate > 0 ? session.sampleRate : 48000.0
            let samples = buildTXSamples(text: text, mode: mode, sampleRate: sr)
            guard !samples.isEmpty else { return }

            let fmt = AVAudioFormat(standardFormatWithSampleRate: sr, channels: 1)!
            var cursor = 0
            let node = AVAudioSourceNode(format: fmt) { [weak self] _, _, frameCount, ablPtr -> OSStatus in
                let abl = UnsafeMutableAudioBufferListPointer(ablPtr)
                guard let ptr = abl[0].mData?.assumingMemoryBound(to: Float.self) else { return noErr }
                for i in 0..<Int(frameCount) {
                    if cursor < samples.count {
                        ptr[i] = samples[cursor]
                        cursor += 1
                    } else {
                        ptr[i] = 0
                    }
                }
                if cursor >= samples.count {
                    Task { @MainActor [weak self] in
                        self?.txEngine?.stop()
                        self?.txEngine = nil
                        self?.statusText = "TX Complete"
                    }
                }
                return noErr
            }
            eng.attach(node)
            eng.connect(node, to: eng.mainMixerNode, format: fmt)
            try eng.start()
            txEngine = eng
            statusText = "Transmitting \(mode.rawValue)..."
        } catch {
            statusText = "TX Error: \(error.localizedDescription)"
        }
    }

    private func buildTXSamples(text: String, mode: AudioModemMode, sampleRate: Double) -> [Float] {
        var out: [Float] = []
        switch mode {
        case .dtmf:
            let toneSamples = Int(sampleRate * 0.14)
            let gapSamples = Int(sampleRate * 0.06)
            for ch in text {
                guard let pair = Self.dtmfFreqs[String(ch)] else { continue }
                for i in 0..<toneSamples {
                    let s = 0.25 * (sin(2.0 * .pi * pair.0 * Double(i) / sampleRate) + sin(2.0 * .pi * pair.1 * Double(i) / sampleRate))
                    out.append(Float(s))
                }
                out.append(contentsOf: [Float](repeating: 0, count: gapSamples))
            }
        case .morse:
            let unit = Int(sampleRate * 0.07)
            let table: [Character: String] = ["S": "...", "O": "---", "H": "....", "I": "..", "1": ".----", "2": "..---", "3": "...--"]
            for ch in text {
                if let code = table[ch] {
                    for sym in code {
                        let len = sym == "-" ? unit * 3 : unit
                        for i in 0..<len {
                            out.append(Float(0.35 * sin(2.0 * .pi * 750.0 * Double(i) / sampleRate)))
                        }
                        out.append(contentsOf: [Float](repeating: 0, count: unit))
                    }
                }
                out.append(contentsOf: [Float](repeating: 0, count: unit * 2))
            }
        case .fsk:
            let bitSamples = Int(sampleRate * 0.04)
            var phase = 0.0
            for byte in text.utf8 {
                for bitIdx in 0..<8 {
                    let bit = (byte >> bitIdx) & 1
                    let freq = bit == 1 ? 1200.0 : 2200.0
                    for _ in 0..<bitSamples {
                        phase += 2.0 * .pi * freq / sampleRate
                        out.append(Float(0.35 * sin(phase)))
                    }
                }
            }
        }
        return out
    }

    func pause() {
        rxEngine?.inputNode.removeTap(onBus: 0)
        rxEngine?.stop()
        rxEngine = nil
        txEngine?.stop()
        txEngine = nil
        isListening = false
        statusText = "Audio Modem Standby"
    }

    func resume() {}

    func makeBody(compact: Bool, context: SharedSensorContext) -> AnyView {
        AnyView(DTMFModemView(plugin: self, context: context, compact: compact))
    }
}

private nonisolated final class ModemDSPState: @unchecked Sendable {
    private let lock = NSLock()
    private var lastDTMF: String = ""
    private var cooldown: Int = 0
    private var fskBits: [Int] = []
    private var sampleAccum: Int = 0

    private let rowFreqs = [697.0, 770.0, 852.0, 941.0]
    private let colFreqs = [1209.0, 1336.0, 1477.0, 1633.0]
    private let grid = [
        ["1", "2", "3", "A"],
        ["4", "5", "6", "B"],
        ["7", "8", "9", "C"],
        ["*", "0", "#", "D"]
    ]

    func reset() {
        lock.lock(); defer { lock.unlock() }
        lastDTMF = ""; cooldown = 0; fskBits.removeAll(); sampleAccum = 0
    }

    private func goertzel(ptr: UnsafePointer<Float>, count: Int, targetHz: Double, sampleRate: Double) -> Double {
        let k = Int(0.5 + (Double(count) * targetHz) / sampleRate)
        let omega = (2.0 * .pi * Double(k)) / Double(count)
        let coeff = 2.0 * cos(omega)
        var q0 = 0.0, q1 = 0.0, q2 = 0.0
        for i in 0..<count {
            q0 = coeff * q1 - q2 + Double(ptr[i])
            q2 = q1
            q1 = q0
        }
        return q1 * q1 + q2 * q2 - q1 * q2 * coeff
    }

    func process(ptr: UnsafePointer<Float>, count: Int, sampleRate: Double, mode: AudioModemMode) -> String? {
        lock.lock(); defer { lock.unlock() }
        switch mode {
        case .dtmf:
            if cooldown > 0 { cooldown -= 1 }
            let rowPwr = rowFreqs.map { goertzel(ptr: ptr, count: count, targetHz: $0, sampleRate: sampleRate) }
            let colPwr = colFreqs.map { goertzel(ptr: ptr, count: count, targetHz: $0, sampleRate: sampleRate) }
            guard let rMax = rowPwr.enumerated().max(by: { $0.element < $1.element }),
                  let cMax = colPwr.enumerated().max(by: { $0.element < $1.element }) else { return nil }
            let totalEnergy = rowPwr.reduce(0, +) + colPwr.reduce(0, +)
            guard rMax.element > 0.8 && cMax.element > 0.8 && (rMax.element + cMax.element) > totalEnergy * 0.65 else {
                lastDTMF = ""
                return nil
            }
            let ch = grid[rMax.offset][cMax.offset]
            if ch != lastDTMF || cooldown == 0 {
                lastDTMF = ch
                cooldown = 6
                return ch
            }
            return nil
        case .morse:
            let p750 = goertzel(ptr: ptr, count: count, targetHz: 750.0, sampleRate: sampleRate)
            if p750 > 2.5 {
                sampleAccum += 1
                return nil
            } else if sampleAccum > 0 {
                let sym = sampleAccum >= 3 ? "-" : "."
                sampleAccum = 0
                return sym
            }
            return nil
        case .fsk:
            let p1200 = goertzel(ptr: ptr, count: count, targetHz: 1200.0, sampleRate: sampleRate)
            let p2200 = goertzel(ptr: ptr, count: count, targetHz: 2200.0, sampleRate: sampleRate)
            guard max(p1200, p2200) > 1.5 else { return nil }
            let bit = p1200 >= p2200 ? 1 : 0
            fskBits.append(bit)
            if fskBits.count == 8 {
                var byte: UInt8 = 0
                for i in 0..<8 { byte |= UInt8(fskBits[i] << i) }
                fskBits.removeAll()
                if byte >= 32 && byte < 127 {
                    return String(UnicodeScalar(byte))
                }
                return String(format: "[%02X]", byte)
            }
            return nil
        }
    }
}

private struct DTMFModemView: View {
    @ObservedObject var plugin: DTMFModemPlugin
    @ObservedObject var context: SharedSensorContext
    let compact: Bool

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(plugin.decodedText.isEmpty ? "RX: --" : "RX: \(plugin.decodedText)")
                        .font(.system(size: 15, weight: .bold, design: .monospaced))
                        .foregroundStyle(LabTheme.primaryText)
                        .lineLimit(1)
                    Text(plugin.statusText)
                        .font(.system(size: 11))
                        .foregroundStyle(LabTheme.secondaryText)
                }
                Spacer()
                Button(plugin.isListening ? "Stop" : "Listen") {
                    plugin.toggleListen(context: context)
                }
                .font(.system(size: 12, weight: .bold))
                .padding(.horizontal, 12)
                .frame(minHeight: 38)
                .background(plugin.isListening ? LabTheme.crimson.opacity(0.14) : LabTheme.amber.opacity(0.14))
                .foregroundStyle(plugin.isListening ? LabTheme.crimson : LabTheme.amber)
                .clipShape(RoundedRectangle(cornerRadius: 8))
            }

            if !compact {
                Picker("Modem", selection: $plugin.mode) {
                    ForEach(AudioModemMode.allCases) { m in
                        Text(m.rawValue).tag(m)
                    }
                }
                .pickerStyle(.segmented)

                HStack(spacing: 8) {
                    TextField("TX Payload", text: $plugin.txText)
                        .textFieldStyle(.roundedBorder)
                        .font(.system(size: 12, design: .monospaced))
                    Button("Transmit") { plugin.transmitSequence(context: context) }
                        .font(.system(size: 11, weight: .bold))
                        .padding(.horizontal, 12)
                        .frame(minHeight: 34)
                        .background(LabTheme.cobalt.opacity(0.14))
                        .foregroundStyle(LabTheme.cobalt)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                    Button("Clear") { plugin.decodedText = "" }
                        .font(.system(size: 11, weight: .bold))
                        .padding(.horizontal, 10)
                        .frame(minHeight: 34)
                        .background(LabTheme.wellSurface)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                }
            }
        }
    }
}
