import AVFoundation
import Observation
import SwiftUI

/// Lightweight polyphonic sine + warm overtone synthesizer powered by `AVAudioEngine`.
final class PentatonicSynthEngine {
    private struct Voice {
        var phase: Double = 0
        var phaseIncrement: Double
        var amplitude: Double
        var decayRate: Double
    }

    private let audioEngine = AVAudioEngine()
    private var sourceNode: AVAudioSourceNode?
    private let lock = NSLock()
    private var voices: [Voice] = []
    private var sampleRate: Double = 44100
    private var isStarted = false

    func start() {
        guard !isStarted else { return }
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.ambient, mode: .default, options: [.mixWithOthers])
        try? session.setActive(true)

        let format = audioEngine.outputNode.inputFormat(forBus: 0)
        let sr = format.sampleRate > 0 ? format.sampleRate : 44100
        self.sampleRate = sr

        let monoOrStereoFormat = AVAudioFormat(standardFormatWithSampleRate: sr, channels: format.channelCount > 0 ? format.channelCount : 2)!
        let node = AVAudioSourceNode(format: monoOrStereoFormat) { [weak self] _, _, frameCount, audioBufferList -> OSStatus in
            guard let self else { return noErr }
            let ablPointer = UnsafeMutableAudioBufferListPointer(audioBufferList)
            let count = Int(frameCount)

            self.lock.lock()
            var localVoices = self.voices
            self.lock.unlock()

            for frame in 0..<count {
                var sample: Double = 0
                for i in localVoices.indices {
                    let p = localVoices[i].phase
                    // Warm fundamental + gentle 2nd harmonic
                    let tone = sin(p) + 0.25 * sin(p * 2.0)
                    sample += tone * localVoices[i].amplitude
                    localVoices[i].phase += localVoices[i].phaseIncrement
                    if localVoices[i].phase > .pi * 2 {
                        localVoices[i].phase -= .pi * 2
                    }
                    localVoices[i].amplitude *= localVoices[i].decayRate
                }
                localVoices.removeAll { $0.amplitude < 0.0005 }
                let clipped = Float(tanh(sample * 0.45))
                for buf in ablPointer {
                    let ptr = buf.mData?.assumingMemoryBound(to: Float.self)
                    ptr?[frame] = clipped
                }
            }

            self.lock.lock()
            // Preserve any voices added while rendering this buffer
            if self.voices.count > localVoices.count {
                let extra = self.voices.suffix(self.voices.count - localVoices.count)
                self.voices = localVoices + extra
            } else {
                self.voices = localVoices
            }
            self.lock.unlock()
            return noErr
        }

        self.sourceNode = node
        audioEngine.attach(node)
        audioEngine.connect(node, to: audioEngine.mainMixerNode, format: monoOrStereoFormat)
        try? audioEngine.start()
        isStarted = true
    }

    func stop() {
        guard isStarted else { return }
        audioEngine.stop()
        if let node = sourceNode {
            audioEngine.detach(node)
        }
        sourceNode = nil
        lock.lock()
        voices.removeAll()
        lock.unlock()
        isStarted = false
    }

    func triggerNote(frequency: Double, gain: Double = 0.28) {
        if !isStarted { start() }
        let inc = (2.0 * .pi * frequency) / sampleRate
        let decay = pow(0.01, 1.0 / (sampleRate * 0.85))
        lock.lock()
        if voices.count > 16 { voices.removeFirst() }
        voices.append(Voice(phase: 0, phaseIncrement: inc, amplitude: gain, decayRate: decay))
        lock.unlock()
    }
}

@Observable
final class PolyRhythmOrbitEngine {
    enum ScaleMode: String, CaseIterable, Identifiable {
        case majorPentatonic = "Major"
        case minorPentatonic = "Minor"
        case suspended = "Suspended"
        var id: String { rawValue }

        var frequencies: [Double] {
            switch self {
            case .majorPentatonic: [523.25, 440.00, 392.00, 329.63, 293.66, 261.63] // C5 A4 G4 E4 D4 C4
            case .minorPentatonic: [523.25, 466.16, 392.00, 349.23, 311.13, 261.63] // C5 Bb4 G4 F4 Eb4 C4
            case .suspended:       [587.33, 523.25, 440.00, 392.00, 293.66, 261.63] // D5 C5 A4 G4 D4 C4
            }
        }
    }

    struct Planet: Identifiable {
        let id = UUID()
        let ring: Int
        var angle: Double // 0 = 12 o'clock, increases clockwise
        var lastFlashTime: TimeInterval = -10
    }

    struct PulseRing {
        let ring: Int
        let birthTime: TimeInterval
        let color: Color
    }

    let ringCount = 6
    let ringColors: [Color] = [.cyan, .mint, .yellow, .orange, .pink, .purple]

    var isPlaying = true
    var isMuted = false
    var tempoBPM: Double = 90
    var scale: ScaleMode = .majorPentatonic
    var planetCount = 0

    @ObservationIgnored private(set) var planets: [Planet] = []
    @ObservationIgnored private(set) var pulses: [PulseRing] = []
    @ObservationIgnored private let clock = FrameDeltaClock()
    @ObservationIgnored private let synth = PentatonicSynthEngine()

    init() {
        loadHarmonicPreset()
    }

    func startAudio() {
        if !isMuted { synth.start() }
    }

    func stopAudio() {
        synth.stop()
    }

    func loadHarmonicPreset() {
        planets = (0..<ringCount).map { Planet(ring: $0, angle: 0) }
        planetCount = planets.count
    }

    func clearPlanets() {
        planets.removeAll()
        pulses.removeAll()
        planetCount = 0
    }

    func togglePlanet(at normalizedPoint: CGPoint) {
        let dx = Double(normalizedPoint.x - 0.5)
        let dy = Double(normalizedPoint.y - 0.5)
        let dist = hypot(dx, dy)
        let maxR = 0.44
        let minR = 0.10
        let step = (maxR - minR) / Double(ringCount - 1)
        let ring = Int(((dist - minR) / step).rounded())
        guard (0..<ringCount).contains(ring) else { return }

        // Angle clockwise from 12 o'clock
        var angle = atan2(dx, -dy)
        if angle < 0 { angle += .pi * 2 }

        // Remove if tapping near an existing planet on that ring, else add
        if let existingIdx = planets.firstIndex(where: { $0.ring == ring && abs(angleDiff($0.angle, angle)) < 0.35 }) {
            planets.remove(at: existingIdx)
        } else {
            planets.append(Planet(ring: ring, angle: angle))
        }
        planetCount = planets.count
        FeedbackEngine.selection()
    }

    func step(to date: Date) {
        guard isPlaying else { return }
        let dt = clock.step(to: date)
        guard dt > 0 else { return }
        let now = clock.elapsed
        let baseRevPerSec = (tempoBPM / 60.0) / 4.0

        for i in planets.indices {
            // Inner rings orbit faster (e.g. ring 0 = 6x, ring 5 = 1x ratio)
            let ratio = Double(ringCount - planets[i].ring) * 0.35 + 0.65
            let prevAngle = planets[i].angle
            let nextAngle = prevAngle + dt * baseRevPerSec * ratio * (.pi * 2)
            let wrapped = nextAngle.truncatingRemainder(dividingBy: .pi * 2)

            if nextAngle >= .pi * 2 {
                planets[i].lastFlashTime = now
                let freq = scale.frequencies[planets[i].ring]
                if !isMuted {
                    synth.triggerNote(frequency: freq)
                }
                pulses.append(PulseRing(ring: planets[i].ring, birthTime: now, color: ringColors[planets[i].ring]))
            }
            planets[i].angle = wrapped
        }

        pulses.removeAll { now - $0.birthTime > 0.65 }
    }

    private func angleDiff(_ a: Double, _ b: Double) -> Double {
        let d = abs(a - b).truncatingRemainder(dividingBy: .pi * 2)
        return min(d, .pi * 2 - d)
    }

    var currentElapsed: TimeInterval { clock.elapsed }
}

struct PolyRhythmOrbitView: View {
    @State private var engine = PolyRhythmOrbitEngine()

    var body: some View {
        VStack(spacing: 14) {
            HStack {
                ScorePill(title: "PLANETS", value: "\(engine.planetCount)")
                ScorePill(title: "BPM", value: "\(Int(engine.tempoBPM))")
                Spacer()
                Button {
                    engine.isMuted.toggle()
                    if engine.isMuted { engine.stopAudio() } else { engine.startAudio() }
                } label: {
                    Image(systemName: engine.isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill")
                        .frame(width: 40, height: 38)
                        .background(Color(.secondarySystemFill))
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                }
                Button {
                    engine.isPlaying.toggle()
                } label: {
                    Image(systemName: engine.isPlaying ? "pause.fill" : "play.fill")
                        .frame(width: 40, height: 38)
                        .background(Color.accentColor)
                        .foregroundStyle(.white)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                }
            }
            .padding(.horizontal)

            Picker("Scale", selection: $engine.scale) {
                ForEach(PolyRhythmOrbitEngine.ScaleMode.allCases) { mode in
                    Text(mode.rawValue).tag(mode)
                }
            }
            .pickerStyle(.segmented)
            .padding(.horizontal)

            GeometryReader { geo in
                TimelineView(.animation(paused: !engine.isPlaying)) { timeline in
                    Canvas { context, size in
                        engine.step(to: timeline.date)
                        let side = min(size.width, size.height)
                        let center = CGPoint(x: size.width / 2, y: size.height / 2)
                        let minR = side * 0.10
                        let maxR = side * 0.44
                        let step = (maxR - minR) / CGFloat(engine.ringCount - 1)

                        // Deep space background
                        context.fill(Path(CGRect(origin: .zero, size: size)), with: .color(Color(red: 0.05, green: 0.06, blue: 0.12)))

                        // 12 o'clock trigger beam
                        var triggerLine = Path()
                        triggerLine.move(to: center)
                        triggerLine.addLine(to: CGPoint(x: center.x, y: center.y - maxR - 14))
                        context.stroke(triggerLine, with: .color(.white.opacity(0.45)), lineWidth: 2)

                        // Concentric rings
                        for ring in 0..<engine.ringCount {
                            let r = minR + CGFloat(ring) * step
                            let rect = CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2)
                            context.stroke(Path(ellipseIn: rect), with: .color(engine.ringColors[ring].opacity(0.28)), lineWidth: 1.5)
                        }

                        // Pulse ripples at 12 o'clock
                        let now = engine.currentElapsed
                        for pulse in engine.pulses {
                            let age = now - pulse.birthTime
                            let progress = CGFloat(age / 0.65)
                            let r = minR + CGFloat(pulse.ring) * step
                            let px = center.x
                            let py = center.y - r
                            let pr = 8 + progress * 24
                            let rect = CGRect(x: px - pr, y: py - pr, width: pr * 2, height: pr * 2)
                            context.stroke(Path(ellipseIn: rect), with: .color(pulse.color.opacity(Double(1 - progress))), lineWidth: 2.5)
                        }

                        // Planets
                        for planet in engine.planets {
                            let r = minR + CGFloat(planet.ring) * step
                            let x = center.x + r * CGFloat(sin(planet.angle))
                            let y = center.y - r * CGFloat(cos(planet.angle))
                            let flash = max(0, 1.0 - (now - planet.lastFlashTime) * 3.0)
                            let radius: CGFloat = 8 + CGFloat(flash) * 4
                            let color = engine.ringColors[planet.ring]
                            let rect = CGRect(x: x - radius, y: y - radius, width: radius * 2, height: radius * 2)
                            context.fill(Path(ellipseIn: rect), with: .color(color))
                            if flash > 0 {
                                context.stroke(Path(ellipseIn: rect.insetBy(dx: -3, dy: -3)), with: .color(.white.opacity(flash)), lineWidth: 2)
                            }
                        }

                        // Central sun
                        context.fill(
                            Path(ellipseIn: CGRect(x: center.x - 10, y: center.y - 10, width: 20, height: 20)),
                            with: .color(.white.opacity(0.9))
                        )
                    }
                }
                .clipShape(RoundedRectangle(cornerRadius: 22, style: .continuous))
                .contentShape(Rectangle())
                .gesture(
                    SpatialTapGesture()
                        .onEnded { value in
                            let side = min(geo.size.width, geo.size.height)
                            let ox = (geo.size.width - side) / 2
                            let oy = (geo.size.height - side) / 2
                            let norm = CGPoint(
                                x: (value.location.x - ox) / max(1, side),
                                y: (value.location.y - oy) / max(1, side)
                            )
                            engine.togglePlanet(at: norm)
                        }
                )
            }
            .padding(.horizontal)

            HStack {
                Text("Tempo")
                    .font(.caption.bold())
                    .foregroundStyle(.secondary)
                Slider(value: $engine.tempoBPM, in: 45...160, step: 5)
            }
            .padding(.horizontal)

            HStack(spacing: 12) {
                Button("Harmonic Sync") {
                    engine.loadHarmonicPreset()
                }
                .buttonStyle(.borderedProminent)
                .frame(maxWidth: .infinity)

                Button("Clear") {
                    engine.clearPlanets()
                }
                .buttonStyle(.bordered)
                .frame(maxWidth: .infinity)
            }
            .padding(.horizontal)
        }
        .padding(.vertical, 10)
        .navigationTitle("PolyRhythm Orbit")
        .navigationBarTitleDisplayMode(.inline)
        .onAppear { engine.startAudio() }
        .onDisappear { engine.stopAudio() }
    }
}
