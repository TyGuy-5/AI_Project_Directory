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
final class DTMFModemPlugin: ObservableObject {
    let id = "plugin.dtmfModem"

    var isRunning: Bool { isListening || isTransmitting }

    @Published var isListening: Bool = false
    @Published var isTransmitting: Bool = false
    @Published var mode: AudioModemMode = .dtmf {
        didSet {
            modeLock.lock(); modeMirror = mode; modeLock.unlock()
            dsp.reset()
            if isListening { statusText = "Decoding \(mode.rawValue)..." }
        }
    }
    @Published var decodedText: String = ""
    @Published var txText: String = "1234*#"
    @Published var lastDetectedSymbol: String = "--"
    @Published var statusText: String = "Audio Modem Standby"

    private var rxEngine: AVAudioEngine?
    private var txEngine: AVAudioEngine?
    private var opGeneration: Int = 0
    private var isWantingRX: Bool = false
    private nonisolated let dsp = ModemDSPState()
    private nonisolated let modeLock = NSLock()
    private nonisolated(unsafe) var modeMirror: AudioModemMode = .dtmf
    weak var boundContext: SharedSensorContext?

    private static let dtmfFreqs: [String: (Double, Double)] = [
        "1": (697, 1209), "2": (697, 1336), "3": (697, 1477), "A": (697, 1633),
        "4": (770, 1209), "5": (770, 1336), "6": (770, 1477), "B": (770, 1633),
        "7": (852, 1209), "8": (852, 1336), "9": (852, 1477), "C": (852, 1633),
        "*": (941, 1209), "0": (941, 1336), "#": (941, 1477), "D": (941, 1633)
    ]

    fileprivate static let morseEncode: [Character: String] = [
        "A": ".-", "B": "-...", "C": "-.-.", "D": "-..", "E": ".", "F": "..-.",
        "G": "--.", "H": "....", "I": "..", "J": ".---", "K": "-.-", "L": ".-..",
        "M": "--", "N": "-.", "O": "---", "P": ".--.", "Q": "--.-", "R": ".-.",
        "S": "...", "T": "-", "U": "..-", "V": "...-", "W": ".--", "X": "-..-",
        "Y": "-.--", "Z": "--..",
        "0": "-----", "1": ".----", "2": "..---", "3": "...--", "4": "....-",
        "5": ".....", "6": "-....", "7": "--...", "8": "---..", "9": "----."
    ]

    func toggleListen(context: SharedSensorContext) {
        if isListening { pause() } else { startListen(context: context) }
    }

    private func startListen(context: SharedSensorContext) {
        boundContext = context
        pause()
        opGeneration &+= 1
        let gen = opGeneration
        isWantingRX = true
        context.acquireResources([.audioPlayAndRecord], ownerID: id, label: "Audio Modem RX") { [weak self] in
            self?.pause()
        }
        AVAudioApplication.requestRecordPermission { granted in
            Task { @MainActor [weak self] in
                guard let self, self.opGeneration == gen, self.isWantingRX else { return }
                if granted {
                    self.launchReceiver(generation: gen)
                } else {
                    self.statusText = "Microphone permission denied"
                    self.isWantingRX = false
                    self.boundContext?.releaseResources(ownerID: self.id)
                }
            }
        }
    }

    private func launchReceiver(generation gen: Int) {
        dsp.reset()
        do {
            try SharedAudioSessionHelper.configure(category: .playAndRecord, mode: .measurement, options: [.defaultToSpeaker])
            let eng = AVAudioEngine()
            let input = eng.inputNode
            let fmt = input.outputFormat(forBus: 0)
            guard fmt.sampleRate > 0, fmt.channelCount > 0 else {
                statusText = "Audio input unavailable"
                pause()
                return
            }
            let sr = fmt.sampleRate
            let state = dsp

            // Request ~100 ms buffer (within Apple's officially supported 100–400 ms installTap range);
            // ModemDSPState slices arbitrary incoming frameLengths into exact sample-counted windows.
            let requestedTapSize = AVAudioFrameCount(max(4096, Int(sr * 0.1)))
            input.installTap(onBus: 0, bufferSize: requestedTapSize, format: fmt) { [weak self] buffer, _ in
                guard let self, let ch = buffer.floatChannelData?[0] else { return }
                let n = Int(buffer.frameLength)
                guard n > 0 else { return }
                self.modeLock.lock()
                let activeMode = self.modeMirror
                self.modeLock.unlock()
                let tokens = state.processAll(ptr: ch, count: n, sampleRate: sr, mode: activeMode)
                if !tokens.isEmpty {
                    let joined = tokens.joined()
                    let last = tokens.last ?? ""
                    Task { @MainActor [weak self] in
                        guard let self, self.opGeneration == gen, self.isListening else { return }
                        self.lastDetectedSymbol = last
                        self.decodedText += joined
                        if self.decodedText.count > 80 {
                            self.decodedText = String(self.decodedText.suffix(80))
                        }
                    }
                }
            }
            try eng.start()
            rxEngine = eng
            isListening = true
            boundContext?.setPluginActive(id, isActive: true)
            statusText = "Decoding \(mode.rawValue)..."
        } catch {
            statusText = "Modem Error: \(error.localizedDescription)"
            pause()
        }
    }

    func transmitSequence(context: SharedSensorContext) {
        let text = txText.uppercased()
        guard !text.isEmpty else {
            statusText = "Enter text to transmit"
            return
        }
        boundContext = context
        pause()
        opGeneration &+= 1
        let gen = opGeneration

        let sr = AVAudioSession.sharedInstance().sampleRate > 0 ? AVAudioSession.sharedInstance().sampleRate : 48000.0
        let samples = buildTXSamples(text: text, mode: mode, sampleRate: sr)
        guard !samples.isEmpty else {
            statusText = "No valid \(mode.rawValue) characters in payload"
            return
        }

        context.acquireResources([.audioPlayback], ownerID: id, label: "Audio Modem TX") { [weak self] in
            self?.pause()
        }

        do {
            try SharedAudioSessionHelper.configure(category: .playback, mode: .default)
            let eng = AVAudioEngine()
            guard let fmt = AVAudioFormat(standardFormatWithSampleRate: sr, channels: 1) else {
                pause()
                return
            }
            let txBox = ModemTXBox(samples: samples)
            let node = AVAudioSourceNode(format: fmt) { [weak self] _, _, frameCount, ablPtr -> OSStatus in
                let abl = UnsafeMutableAudioBufferListPointer(ablPtr)
                guard let ptr = abl[0].mData?.assumingMemoryBound(to: Float.self) else { return noErr }
                let finishedNow = txBox.fill(ptr: ptr, count: Int(frameCount))
                if finishedNow {
                    Task { @MainActor [weak self] in
                        guard let self, self.opGeneration == gen else { return }
                        self.pause()
                        self.statusText = "TX Complete"
                    }
                }
                return noErr
            }
            eng.attach(node)
            eng.connect(node, to: eng.mainMixerNode, format: fmt)
            try eng.start()
            txEngine = eng
            isTransmitting = true
            boundContext?.setPluginActive(id, isActive: true)
            statusText = "Transmitting \(mode.rawValue)..."
        } catch {
            statusText = "TX Error: \(error.localizedDescription)"
            pause()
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
            for ch in text {
                if ch == " " {
                    out.append(contentsOf: [Float](repeating: 0, count: unit * 4))
                    continue
                }
                if let code = Self.morseEncode[ch] {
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
            // Match RX buffer size (1024 samples per bit) with start/stop framing bits!
            let bitSamples = 1024
            var phase = 0.0
            for byte in text.utf8 {
                let framedBits: [Int] = [0] + (0..<8).map { Int((byte >> $0) & 1) } + [1]
                for bit in framedBits {
                    let freq = bit == 1 ? 1200.0 : 2200.0
                    for _ in 0..<bitSamples {
                        phase += 2.0 * .pi * freq / sampleRate
                        if phase >= 2.0 * .pi { phase -= 2.0 * .pi }
                        out.append(Float(0.35 * sin(phase)))
                    }
                }
            }
        }
        return out
    }

    func pause() {
        opGeneration &+= 1
        isWantingRX = false
        rxEngine?.inputNode.removeTap(onBus: 0)
        rxEngine?.stop()
        rxEngine = nil
        txEngine?.stop()
        txEngine = nil
        isListening = false
        isTransmitting = false
        if statusText.contains("Decoding") || statusText.contains("Transmitting") {
            statusText = "Audio Modem Standby"
        }
        boundContext?.setPluginActive(id, isActive: false)
        boundContext?.releaseResources(ownerID: id)
    }

    func resume() {}

}

private nonisolated final class ModemTXBox: @unchecked Sendable {
    private let samples: [Float]
    private var cursor: Int = 0
    private var reportedDone: Bool = false
    init(samples: [Float]) { self.samples = samples }
    func fill(ptr: UnsafeMutablePointer<Float>, count: Int) -> Bool {
        for i in 0..<count {
            if cursor < samples.count { ptr[i] = samples[cursor]; cursor += 1 }
            else { ptr[i] = 0 }
        }
        if cursor >= samples.count && !reportedDone {
            reportedDone = true
            return true
        }
        return false
    }
}

private nonisolated final class ModemDSPState: @unchecked Sendable {
    private let lock = NSLock()
    private var sampleBuf: [Float] = []
    private var lastDTMF: String = ""
    private var cooldownSamples: Int = 0
    private var fskBits: [Int] = []
    private var fskInFrame: Bool = false
    private var toneHighSamples: Int = 0
    private var toneLowSamples: Int = 0
    private var morsePattern: String = ""

    private let rowFreqs = [697.0, 770.0, 852.0, 941.0]
    private let colFreqs = [1209.0, 1336.0, 1477.0, 1633.0]
    private let grid = [
        ["1", "2", "3", "A"],
        ["4", "5", "6", "B"],
        ["7", "8", "9", "C"],
        ["*", "0", "#", "D"]
    ]
    private let morseDecode: [String: String] = [
        ".-": "A", "-...": "B", "-.-.": "C", "-..": "D", ".": "E", "..-.": "F",
        "--.": "G", "....": "H", "..": "I", ".---": "J", "-.-": "K", ".-..": "L",
        "--": "M", "-.": "N", "---": "O", ".--.": "P", "--.-": "Q", ".-.": "R",
        "...": "S", "-": "T", "..-": "U", "...-": "V", ".--": "W", "-..-": "X",
        "-.--": "Y", "--..": "Z",
        "-----": "0", ".----": "1", "..---": "2", "...--": "3", "....-": "4",
        ".....": "5", "-....": "6", "--...": "7", "---..": "8", "----.": "9"
    ]

    func reset() {
        lock.lock(); defer { lock.unlock() }
        sampleBuf.removeAll(keepingCapacity: true)
        lastDTMF = ""; cooldownSamples = 0
        fskBits.removeAll(); fskInFrame = false
        toneHighSamples = 0; toneLowSamples = 0; morsePattern = ""
    }

    // Exact-frequency Goertzel normalized by (count^2) so thresholds are independent of buffer size!
    private func goertzelNorm(arr: [Float], start: Int, count: Int, targetHz: Double, sampleRate: Double) -> Double {
        guard count > 0, sampleRate > 0 else { return 0 }
        let omega = 2.0 * Double.pi * targetHz / sampleRate
        let coeff = 2.0 * cos(omega)
        var q0 = 0.0, q1 = 0.0, q2 = 0.0
        let end = start + count
        for i in start..<end {
            q0 = coeff * q1 - q2 + Double(arr[i])
            q2 = q1
            q1 = q0
        }
        let pwr = q1 * q1 + q2 * q2 - q1 * q2 * coeff
        return max(0.0, pwr) / Double(count * count)
    }

    // Sample-count-timed decoder: slices arbitrary AVAudioPCMBuffer sizes into exact DSP windows
    // so DTMF, Morse, and FSK timing remain accurate even if iOS delivers 100–400 ms tap buffers.
    func processAll(ptr: UnsafePointer<Float>, count: Int, sampleRate: Double, mode: AudioModemMode) -> [String] {
        guard count > 0, sampleRate > 0 else { return [] }
        lock.lock(); defer { lock.unlock() }

        for i in 0..<count { sampleBuf.append(ptr[i]) }
        var emitted: [String] = []
        var offset = 0

        let chunkSize: Int
        switch mode {
        case .dtmf:  chunkSize = max(128, Int(sampleRate * 0.020)) // 20 ms exact window
        case .morse: chunkSize = max(128, Int(sampleRate * 0.010)) // 10 ms exact window
        case .fsk:   chunkSize = 1024                              // Matches TX bitSamples = 1024
        }

        while offset + chunkSize <= sampleBuf.count {
            switch mode {
            case .dtmf:
                if cooldownSamples > 0 { cooldownSamples = max(0, cooldownSamples - chunkSize) }
                let rowPwr = rowFreqs.map { goertzelNorm(arr: sampleBuf, start: offset, count: chunkSize, targetHz: $0, sampleRate: sampleRate) }
                let colPwr = colFreqs.map { goertzelNorm(arr: sampleBuf, start: offset, count: chunkSize, targetHz: $0, sampleRate: sampleRate) }
                if let rMax = rowPwr.enumerated().max(by: { $0.element < $1.element }),
                   let cMax = colPwr.enumerated().max(by: { $0.element < $1.element }) {
                    let totalEnergy = rowPwr.reduce(0, +) + colPwr.reduce(0, +)
                    if rMax.element > 0.0004 && cMax.element > 0.0004 && (rMax.element + cMax.element) > totalEnergy * 0.65 {
                        let ch = grid[rMax.offset][cMax.offset]
                        if ch != lastDTMF || cooldownSamples == 0 {
                            lastDTMF = ch
                            cooldownSamples = Int(sampleRate * 0.120) // 120 ms debounce in samples
                            emitted.append(ch)
                        }
                    } else {
                        lastDTMF = ""
                    }
                }

            case .morse:
                let p750 = goertzelNorm(arr: sampleBuf, start: offset, count: chunkSize, targetHz: 750.0, sampleRate: sampleRate)
                let dashThresholdSamples = Int(sampleRate * 0.140) // 70 ms dot vs 210 ms dash -> 140 ms split
                let charGapSamples = Int(sampleRate * 0.160)       // 160 ms gap flushes character
                if p750 > 0.0012 {
                    toneHighSamples += chunkSize
                    toneLowSamples = 0
                } else {
                    toneLowSamples += chunkSize
                    if toneHighSamples > 0 {
                        morsePattern += (toneHighSamples >= dashThresholdSamples ? "-" : ".")
                        toneHighSamples = 0
                    }
                    if toneLowSamples >= charGapSamples && !morsePattern.isEmpty {
                        emitted.append(morseDecode[morsePattern] ?? "(\(morsePattern))")
                        morsePattern = ""
                    }
                }

            case .fsk:
                let p1200 = goertzelNorm(arr: sampleBuf, start: offset, count: chunkSize, targetHz: 1200.0, sampleRate: sampleRate)
                let p2200 = goertzelNorm(arr: sampleBuf, start: offset, count: chunkSize, targetHz: 2200.0, sampleRate: sampleRate)
                if max(p1200, p2200) > 0.0008 {
                    let bit = p1200 >= p2200 ? 1 : 0
                    if !fskInFrame {
                        if bit == 0 { // start bit
                            fskInFrame = true
                            fskBits.removeAll()
                        }
                    } else {
                        fskBits.append(bit)
                        if fskBits.count == 9 { // 8 data bits + 1 stop bit
                            let stopBit = fskBits.removeLast()
                            fskInFrame = false
                            if stopBit == 1 {
                                var byte: UInt8 = 0
                                for i in 0..<8 { byte |= UInt8(fskBits[i] << i) }
                                if byte >= 32 && byte < 127 {
                                    emitted.append(String(UnicodeScalar(byte)))
                                } else {
                                    emitted.append(String(format: "[%02X]", byte))
                                }
                            }
                            fskBits.removeAll()
                        }
                    }
                }
            }
            offset += chunkSize
        }
        if offset > 0 { sampleBuf.removeFirst(offset) }
        return emitted
    }
}
