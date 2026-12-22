import SwiftUI

enum AcousticLabTab: String, CaseIterable, Identifiable {
    case fft = "48-Band FFT"
    case waterfall = "Waterfall"
    case lockIn = "Lock-In"
    case tuner = "Tuner"
    var id: String { rawValue }
}

struct AcousticFFTView: View {
    @ObservedObject var audio: AudioSensorManager
    @ObservedObject var logLibrary: LocalLogLibraryManager
    let compact: Bool
    @State private var acousticTab: AcousticLabTab = .fft
    @State private var showDataViewerSheet: Bool = false

    var body: some View {
VStack(alignment: .leading, spacing: 12) {
    HStack {
        Text(audio.statusText).font(.system(size: 11, design: .monospaced)).foregroundStyle(LabTheme.secondaryText)
        Spacer()
        Button(audio.isActive ? "Stop Mic" : "Start Mic") { audio.toggle() }
            .buttonStyle(LabActionButtonStyle(color: LabTheme.crimson, isActive: audio.isActive))
    }

    LabSegmentBar(items: AcousticLabTab.allCases, selection: $acousticTab, title: \.rawValue, accent: LabTheme.crimson)

    switch acousticTab {
    case .fft:       acousticFFTSection(compact: compact)
    case .waterfall: acousticWaterfallSection
    case .lockIn:    acousticLockInSection
    case .tuner:     acousticTunerSection
    }

    if !compact {
        HStack(spacing: 8) {
            Button {
                audio.toggleAudioLogging { logLibrary.refreshFiles() }
            } label: {
                Label(audio.isLoggingAudio ? "Stop Log (\(audio.audioLogCount))" : "Record Audio (10 Hz)", systemImage: audio.isLoggingAudio ? "stop.circle.fill" : "record.circle")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(LabActionButtonStyle(color: LabTheme.crimson, isActive: audio.isLoggingAudio))

            Button {
                logLibrary.refreshFiles()
                showDataViewerSheet = true
            } label: {
                Label("Viewer", systemImage: "chart.xyaxis.line")
            }
            .buttonStyle(LabActionButtonStyle(color: LabTheme.slate))
        }
        if let msg = audio.lastAudioLogMessage {
            Text(msg).font(.system(size: 10.5, design: .monospaced)).foregroundStyle(LabTheme.secondaryText)
        }
        HStack(spacing: 8) {
            MetricCell(label: "INPUT", value: audio.inputPortName)
            MetricCell(label: "OUTPUT", value: audio.outputPortName)
            MetricCell(label: "VOL / RATE", value: "\(audio.outputVolumePct)% · \(audio.sampleRateHz / 1000)kHz")
        }
    }
}
        .sheet(isPresented: $showDataViewerSheet) {
            LocalDataViewerSheet(library: logLibrary)
        }
    }

    @ViewBuilder
    private func acousticFFTSection(compact: Bool) -> some View {
    HStack(alignment: .bottom, spacing: 2) {
        ForEach(0..<audio.spectrumBars.count, id: \.self) { idx in
            let barVal = CGFloat(audio.spectrumBars[idx])
            let holdVal = idx < audio.peakHoldBars.count ? CGFloat(audio.peakHoldBars[idx]) : barVal
            ZStack(alignment: .bottom) {
                RoundedRectangle(cornerRadius: 1.5)
                    .fill(barVal > 0.72 ? LabTheme.crimson : (barVal > 0.42 ? LabTheme.amber : LabTheme.cobalt))
                    .frame(height: Swift.max(3, barVal * 80))
                Rectangle().fill(LabTheme.primaryText).frame(height: 2).offset(y: -Swift.max(3, holdVal * 80))
            }
        }
    }
    .frame(height: 86, alignment: .bottom)
    .frame(maxWidth: .infinity)
    .padding(8)
    .background(LabTheme.wellSurface)
    .overlay(RoundedRectangle(cornerRadius: 10).stroke(LabTheme.hairline, lineWidth: 1))
    .clipShape(RoundedRectangle(cornerRadius: 10))

    HStack(spacing: 8) {
        MetricCell(label: "RMS / SPL", value: String(format: "%.0f dB · %.0f SPL", audio.rmsDBFS, audio.estimatedSPL))
        MetricCell(label: "PEAK FREQ", value: String(format: "%.1f Hz", audio.dominantFrequencyHz))
        MetricCell(label: "CENTROID", value: String(format: "%.0f Hz", audio.spectralCentroidHz))
    }

    if !compact {
        if !audio.topPeaks.isEmpty {
            HStack(spacing: 8) {
                ForEach(audio.topPeaks) { pk in
                    MetricCell(label: "H\(pk.id + 1) · \(String(format: "%.1f dB", pk.dbFS))", value: String(format: "%.1f Hz", pk.frequencyHz), accent: LabTheme.crimson)
                }
            }
        }
        SparklineChartView(values: audio.splHistory, color: LabTheme.crimson, title: "SOUND PRESSURE (dB SPL)", unit: "dB")
    }
}

private var acousticWaterfallSection: some View {
    VStack(alignment: .leading, spacing: 8) {
        HStack {
            Text(String(format: "Max %.1f kHz", audio.waterfallMaxFreqHz / 1000.0))
                .font(.system(size: 10, weight: .bold, design: .monospaced)).foregroundStyle(LabTheme.secondaryText)
            Spacer()
            Text("Window: \(Int(audio.waterfallWindowSeconds))s")
                .font(.system(size: 10, weight: .bold, design: .monospaced)).foregroundStyle(LabTheme.cobalt)
        }
        if let wf = audio.waterfallImage {
            Image(uiImage: wf)
                .resizable()
                .interpolation(.none)
                .frame(height: 150)
                .clipShape(RoundedRectangle(cornerRadius: 10))
        } else {
            RoundedRectangle(cornerRadius: 10)
                .fill(Color(red: 0.06, green: 0.09, blue: 0.16))
                .frame(height: 150)
                .overlay(Text("Tap Start Mic to stream scrolling spectrogram").font(.system(size: 11, design: .monospaced)).foregroundStyle(.white.opacity(0.75)))
        }
        HStack {
            Text("50 Hz").font(.system(size: 9.5, design: .monospaced)).foregroundStyle(LabTheme.secondaryText)
            Slider(value: $audio.waterfallWindowSeconds, in: 10...30, step: 1)
            Text("30s").font(.system(size: 9.5, design: .monospaced)).foregroundStyle(LabTheme.secondaryText)
        }
    }
}

private var acousticLockInSection: some View {
    VStack(alignment: .leading, spacing: 10) {
        HStack(spacing: 12) {
            Canvas { ctx, size in
                let center = CGPoint(x: size.width / 2, y: size.height / 2)
                let radius = Swift.min(size.width, size.height) / 2 - 6
                ctx.stroke(Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)), with: .color(LabTheme.hairline), lineWidth: 1.5)
                var axes = Path()
                axes.move(to: CGPoint(x: center.x - radius, y: center.y)); axes.addLine(to: CGPoint(x: center.x + radius, y: center.y))
                axes.move(to: CGPoint(x: center.x, y: center.y - radius)); axes.addLine(to: CGPoint(x: center.x, y: center.y + radius))
                ctx.stroke(axes, with: .color(LabTheme.hairline), lineWidth: 1)
                let normMag = Swift.min(Swift.max((audio.lockInMagnitudeDB + 95.0) / 85.0, 0.05), 1.0)
                let rad = audio.lockInPhaseDeg * Double.pi / 180.0
                let tip = CGPoint(x: center.x + CGFloat(Darwin.cos(rad) * normMag) * radius, y: center.y - CGFloat(Darwin.sin(rad) * normMag) * radius)
                var vec = Path(); vec.move(to: center); vec.addLine(to: tip)
                ctx.stroke(vec, with: .color(LabTheme.crimson), lineWidth: 2.5)
                ctx.fill(Path(ellipseIn: CGRect(x: tip.x - 4, y: tip.y - 4, width: 8, height: 8)), with: .color(LabTheme.cobalt))
            }
            .frame(width: 96, height: 96)
            .background(LabTheme.wellSurface)
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(LabTheme.hairline, lineWidth: 1))
            .clipShape(RoundedRectangle(cornerRadius: 10))
            VStack(spacing: 6) {
                MetricCell(label: "LOCK-IN MAG", value: String(format: "%.1f dBFS", audio.lockInMagnitudeDB))
                MetricCell(label: "PHASE", value: String(format: "%+.1f°", audio.lockInPhaseDeg))
                MetricCell(label: "I / Q", value: String(format: "%.4f, %.4f", audio.lockInX, audio.lockInY))
            }
        }
        HStack(spacing: 6) {
            ForEach([60.0, 440.0, 1000.0], id: \.self) { freq in
                Button("\(Int(freq))Hz") { audio.lockInRefFreqHz = freq }
                    .font(.system(size: 11.5, weight: .bold, design: .monospaced))
                    .frame(maxWidth: .infinity, minHeight: 34)
                    .background(abs(audio.lockInRefFreqHz - freq) < 1 ? LabTheme.crimson : LabTheme.wellSurface)
                    .foregroundStyle(abs(audio.lockInRefFreqHz - freq) < 1 ? .white : LabTheme.primaryText)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
            }
            Button("Lock Peak") { audio.lockToCurrentPeak() }
                .font(.system(size: 11.5, weight: .bold))
                .frame(maxWidth: .infinity, minHeight: 34)
                .background(LabTheme.cobalt.opacity(0.14))
                .foregroundStyle(LabTheme.cobalt)
                .clipShape(RoundedRectangle(cornerRadius: 8))
        }
        HStack {
            Text(String(format: "Ref: %.1f Hz", audio.lockInRefFreqHz)).font(.system(size: 11, weight: .bold, design: .monospaced))
            Spacer()
            Text(String(format: "τ = %.2fs", audio.lockInTimeConstantSec)).font(.system(size: 11, weight: .bold, design: .monospaced)).foregroundStyle(LabTheme.crimson)
        }
        Slider(value: $audio.lockInRefFreqHz, in: 40...4000)
        Slider(value: $audio.lockInTimeConstantSec, in: 0.05...2.0)
        SparklineChartView(values: audio.lockInHistory, color: LabTheme.cobalt, title: "LOCK-IN AMPLITUDE (dBFS)", unit: "dB")
    }
}

private var acousticTunerSection: some View {
    let inTune = audio.tunerHasSignal && abs(audio.tunerCents) <= 5.0
    let accentColor: Color = !audio.tunerHasSignal ? LabTheme.secondaryText : (inTune ? LabTheme.emerald : LabTheme.amber)
    let noteDisplay = audio.tunerHasSignal ? "\(audio.tunerNoteName)\(audio.tunerOctave)" : "--"
    let centsDisplay = audio.tunerHasSignal ? String(format: "%+.1f cents", audio.tunerCents) : "Play a note"

    return VStack(alignment: .leading, spacing: 10) {
        HStack {
            Picker("Instrument", selection: $audio.selectedInstrument) {
                ForEach(TunerInstrument.allCases) { inst in Text(inst.rawValue).tag(inst) }
            }
            .pickerStyle(.menu)
            Spacer()
            Menu("A4 \(Int(audio.tunerA4Hz)) Hz") {
                Button("A4 = 432 Hz") { audio.tunerA4Hz = 432.0 }
                Button("A4 = 440 Hz") { audio.tunerA4Hz = 440.0 }
                Button("A4 = 442 Hz") { audio.tunerA4Hz = 442.0 }
            }
            .font(.system(size: 12, weight: .bold, design: .monospaced))
        }
        VStack(spacing: 10) {
            HStack(alignment: .firstTextBaseline) {
                Text(noteDisplay).font(.system(size: 40, weight: .heavy, design: .monospaced)).foregroundStyle(accentColor)
                Spacer()
                VStack(alignment: .trailing, spacing: 3) {
                    Text(inTune ? "IN TUNE" : centsDisplay).font(.system(size: 14, weight: .bold, design: .monospaced)).foregroundStyle(accentColor)
                    Text(audio.tunerHasSignal ? String(format: "%.2f Hz", audio.tunerLockedFreqHz) : "-- Hz").font(.system(size: 11.5, design: .monospaced)).foregroundStyle(LabTheme.secondaryText)
                }
            }
            GeometryReader { geo in
                let mid = geo.size.width / 2
                let norm = CGFloat((audio.tunerCents + 50.0) / 100.0)
                let posX = Swift.max(8, Swift.min(geo.size.width - 8, norm * geo.size.width))
                ZStack(alignment: .leading) {
                    Capsule().fill(LabTheme.hairline).frame(height: 8)
                    RoundedRectangle(cornerRadius: 4).fill(LabTheme.emerald.opacity(0.3)).frame(width: geo.size.width * 0.10, height: 14).offset(x: mid - geo.size.width * 0.05)
                    Rectangle().fill(LabTheme.primaryText).frame(width: 2, height: 20).offset(x: mid - 1)
                    RoundedRectangle(cornerRadius: 3).fill(accentColor).frame(width: 6, height: 26).offset(x: posX - 3)
                }
            }
            .frame(height: 28)
        }
        .padding(12).background(LabTheme.wellSurface).clipShape(RoundedRectangle(cornerRadius: 10))
        if !audio.selectedInstrument.targets.isEmpty {
            HStack(spacing: 6) {
                ForEach(audio.selectedInstrument.targets, id: \.name) { target in
                    let isNear = audio.tunerHasSignal && abs(12.0 * Darwin.log2(audio.tunerLockedFreqHz / target.hz)) < 0.7
                    VStack(spacing: 2) {
                        Text(target.name).font(.system(size: 12, weight: .bold, design: .monospaced)).foregroundStyle(isNear ? .white : LabTheme.primaryText)
                        Text("\(Int(target.hz))Hz").font(.system(size: 9.5, design: .monospaced)).foregroundStyle(isNear ? .white.opacity(0.85) : LabTheme.secondaryText)
                    }
                    .frame(maxWidth: .infinity, minHeight: 38).background(isNear ? LabTheme.emerald : LabTheme.wellSurface).clipShape(RoundedRectangle(cornerRadius: 8))
                }
            }
        }
    }
}
}
