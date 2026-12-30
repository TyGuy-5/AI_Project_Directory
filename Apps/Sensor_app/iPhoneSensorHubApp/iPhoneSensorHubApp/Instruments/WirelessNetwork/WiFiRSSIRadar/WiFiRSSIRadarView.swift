import SwiftUI
import UIKit

struct WiFiRSSIRadarView: View {
    @ObservedObject var plugin: WiFiRSSIRadarPlugin
    @ObservedObject var context: SharedSensorContext
    let compact: Bool

    @State private var isFullScreen = false

    private var stateAccent: Color {
        if plugin.latest.anomaly {
            return Color(red: 1.0, green: 0.16, blue: 0.28)
        }
        switch plugin.latest.state {
        case "ACTIVE":      return Color(red: 1.00, green: 0.36, blue: 0.22)
        case "MOTION":      return Color(red: 1.00, green: 0.74, blue: 0.18)
        case "STILL":       return Color(red: 0.22, green: 0.74, blue: 1.00)
        case "CALIBRATING": return Color(red: 0.68, green: 0.52, blue: 1.00)
        default:            return Color(red: 0.16, green: 0.85, blue: 0.64)
        }
    }

    private var lightAccent: Color {
        if plugin.latest.anomaly { return LabTheme.crimson }
        switch plugin.latest.state {
        case "ACTIVE":      return LabTheme.copper
        case "MOTION":      return LabTheme.amber
        case "STILL":       return LabTheme.cobalt
        case "CALIBRATING": return LabTheme.navy
        default:            return LabTheme.teal
        }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            connectionHeader

            if !compact {
                RadarScopeCanvas(
                    frame: plugin.latest,
                    hz: plugin.sampleRateHz,
                    accent: stateAccent,
                    isAnimating: plugin.isRunning
                )
                .frame(maxWidth: .infinity)
                .frame(height: 255)
                .contentShape(Rectangle())
                .onTapGesture { isFullScreen = true }

                LiveRSSIGraph(samples: plugin.history, accent: stateAccent, hintText: "TAP RADAR FOR FULLSCREEN")
                    .frame(height: 140)
            }

            metricsStrip

            if !compact {
                footerControls

                Text("RSSI presence & coarse motion only (via laptop_wifi_sensor.py:8731). Breathing, heart rate, and pose require CSI hardware and are intentionally omitted.")
                    .font(.system(size: 10))
                    .foregroundStyle(LabTheme.secondaryText)
            }
        }
        .fullScreenCover(isPresented: $isFullScreen) {
            WiFiRSSIFullScreenView(
                plugin: plugin,
                context: context,
                accent: stateAccent,
                onDismiss: { isFullScreen = false }
            )
        }
    }

    private var connectionHeader: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                Circle()
                    .fill(plugin.isLocalSimulating ? LabTheme.amber : (plugin.isConnected ? lightAccent : LabTheme.crimson))
                    .frame(width: 8, height: 8)

                TextField("192.168.1.100:8731", text: $plugin.hostAddress)
                    .textFieldStyle(.roundedBorder)
                    .font(.system(size: 12, design: .monospaced))
                    .keyboardType(.numbersAndPunctuation)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)

                Button(plugin.isConnected ? "Stop" : "Connect") {
                    plugin.toggleConnection(context: context)
                }
                .buttonStyle(
                    LabActionButtonStyle(
                        color: plugin.isConnected ? LabTheme.crimson : LabTheme.cobalt,
                        isActive: plugin.isConnected
                    )
                )

                if !compact {
                    Button {
                        isFullScreen = true
                    } label: {
                        Image(systemName: "arrow.up.left.and.arrow.down.right")
                            .font(.system(size: 12, weight: .bold))
                    }
                    .buttonStyle(LabActionButtonStyle(color: LabTheme.slate))
                    .accessibilityLabel("Open full-screen Wi-Fi radar")
                }
            }

            HStack {
                Text("\(plugin.latest.backend) · \(plugin.statusLine)")
                    .font(.system(size: 10, design: .monospaced))
                    .foregroundStyle(LabTheme.secondaryText)
                    .lineLimit(1)
                Spacer()
                Text(plugin.latest.calibrating ? "CAL \(Int(plugin.latest.calibrationProgress * 100))%" : plugin.latest.state)
                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                    .foregroundStyle(lightAccent)
            }
        }
    }

    private var metricsStrip: some View {
        HStack(spacing: 8) {
            MetricCell(label: plugin.latest.displayLabel, value: String(format: "%.1f %@", plugin.latest.displayValue, plugin.latest.displayUnit), accent: LabTheme.cobalt)
            MetricCell(label: "BASE", value: String(format: "%.1f %@", plugin.latest.baselineRSSI, plugin.latest.displayUnit))
            MetricCell(label: "ENERGY", value: String(format: "%.0f%%", plugin.latest.motionEnergy * 100), accent: lightAccent)
            MetricCell(label: "Z-SCORE", value: String(format: "%.1fσ", plugin.latest.zScore), accent: lightAccent)
        }
    }

    private var footerControls: some View {
        HStack(spacing: 8) {
            Button {
                plugin.triggerLaptopRecalibrate()
            } label: {
                Label("Recalibrate Room", systemImage: "scope")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(LabActionButtonStyle(color: LabTheme.cobalt))
            .disabled(!plugin.isConnected)
            .opacity(plugin.isConnected ? 1.0 : 0.45)

            Button {
                plugin.toggleLocalSimulation(context: context)
            } label: {
                Label(plugin.isLocalSimulating ? "Stop Sim" : "Preview Sim", systemImage: "waveform.path.ecg")
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(
                LabActionButtonStyle(
                    color: LabTheme.amber,
                    isActive: plugin.isLocalSimulating
                )
            )
        }
    }
}

// MARK: - Full-Screen Radar Cover

private struct WiFiRSSIFullScreenView: View {
    @ObservedObject var plugin: WiFiRSSIRadarPlugin
    @ObservedObject var context: SharedSensorContext
    let accent: Color
    let onDismiss: () -> Void

    @State private var priorIdleTimerDisabled = false

    var body: some View {
        ZStack {
            Color(red: 0.03, green: 0.05, blue: 0.07).ignoresSafeArea()

            VStack(spacing: 12) {
                HStack(spacing: 8) {
                    Circle()
                        .fill(plugin.isLocalSimulating ? .orange : (plugin.isConnected ? accent : .red))
                        .frame(width: 8, height: 8)
                    Text("\(plugin.latest.backend) · \(plugin.statusLine)")
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.75))
                        .lineLimit(1)
                    Spacer()
                    Button {
                        onDismiss()
                    } label: {
                        Image(systemName: "arrow.down.right.and.arrow.up.left")
                            .font(.system(size: 12, weight: .bold))
                            .padding(9)
                            .background(Color.white.opacity(0.10), in: RoundedRectangle(cornerRadius: 8))
                            .foregroundStyle(.white)
                    }
                    .accessibilityLabel("Exit full-screen radar")
                }

                RadarScopeCanvas(
                    frame: plugin.latest,
                    hz: plugin.sampleRateHz,
                    accent: accent,
                    isAnimating: plugin.isRunning
                )
                .frame(maxWidth: .infinity, maxHeight: .infinity)
                .contentShape(Rectangle())
                .onTapGesture { onDismiss() }

                LiveRSSIGraph(samples: plugin.history, accent: accent, hintText: "TAP RADAR TO EXIT")
                    .frame(height: 160)

                HStack(spacing: 8) {
                    DarkStatTile(title: plugin.latest.displayLabel, value: String(format: "%.1f", plugin.latest.displayValue), unit: plugin.latest.displayUnit, accent: .cyan)
                    DarkStatTile(title: "BASE", value: String(format: "%.1f", plugin.latest.baselineRSSI), unit: plugin.latest.displayUnit, accent: .white.opacity(0.7))
                    DarkStatTile(title: "ENERGY", value: String(format: "%.0f%%", plugin.latest.motionEnergy * 100), unit: "", accent: accent)
                    DarkStatTile(title: "Z-SCORE", value: String(format: "%.1fσ", plugin.latest.zScore), unit: "", accent: accent)
                }

                HStack(spacing: 10) {
                    Button {
                        plugin.triggerLaptopRecalibrate()
                    } label: {
                        Label("Recalibrate Room", systemImage: "scope")
                            .font(.system(.caption, design: .monospaced).weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(Color.white.opacity(0.09), in: RoundedRectangle(cornerRadius: 10))
                            .foregroundStyle(.white)
                    }
                    .disabled(!plugin.isConnected)
                    .opacity(plugin.isConnected ? 1.0 : 0.45)

                    Button {
                        plugin.toggleLocalSimulation(context: context)
                    } label: {
                        Label(plugin.isLocalSimulating ? "Stop Sim" : "Preview Sim", systemImage: "waveform.path.ecg")
                            .font(.system(.caption, design: .monospaced).weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                            .background(plugin.isLocalSimulating ? Color.orange.opacity(0.24) : Color.white.opacity(0.09), in: RoundedRectangle(cornerRadius: 10))
                            .foregroundStyle(plugin.isLocalSimulating ? .orange : .white)
                    }
                }
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
        }
        .statusBarHidden(true)
        .preferredColorScheme(.dark)
        .onAppear {
            priorIdleTimerDisabled = UIApplication.shared.isIdleTimerDisabled
            UIApplication.shared.isIdleTimerDisabled = true
        }
        .onDisappear {
            UIApplication.shared.isIdleTimerDisabled = priorIdleTimerDisabled
        }
    }
}

// MARK: - Radar Scope Canvas

private struct RadarScopeCanvas: View {
    let frame: WiFiRSSIFrame
    let hz: Double
    let accent: Color
    let isAnimating: Bool

    var body: some View {
        TimelineView(.animation(paused: !isAnimating)) { timeline in
            let angle = isAnimating
                ? (timeline.date.timeIntervalSinceReferenceDate * 1.5).truncatingRemainder(dividingBy: .pi * 2)
                : -Double.pi / 4.0

            ZStack {
                RoundedRectangle(cornerRadius: 14, style: .continuous)
                    .fill(Color(red: 0.03, green: 0.05, blue: 0.07))
                    .overlay(
                        RoundedRectangle(cornerRadius: 14, style: .continuous)
                            .stroke(accent.opacity(0.32), lineWidth: 1)
                    )

                Canvas { ctx, size in
                    let center = CGPoint(x: size.width / 2, y: size.height / 2)
                    let maxR = min(size.width, size.height) * 0.42
                    for i in 1...4 {
                        let r = maxR * CGFloat(i) / 4.0
                        ctx.stroke(
                            Path(ellipseIn: CGRect(x: center.x - r, y: center.y - r, width: r * 2, height: r * 2)),
                            with: .color(accent.opacity(0.18)),
                            lineWidth: 1
                        )
                    }
                    var cross = Path()
                    cross.move(to: CGPoint(x: center.x - maxR, y: center.y))
                    cross.addLine(to: CGPoint(x: center.x + maxR, y: center.y))
                    cross.move(to: CGPoint(x: center.x, y: center.y - maxR))
                    cross.addLine(to: CGPoint(x: center.x, y: center.y + maxR))
                    ctx.stroke(cross, with: .color(accent.opacity(0.10)), lineWidth: 1)

                    let glowR = max(16, maxR * CGFloat(0.14 + min(1.0, max(0.0, frame.motionEnergy)) * 0.86))
                    ctx.fill(
                        Path(ellipseIn: CGRect(x: center.x - glowR, y: center.y - glowR, width: glowR * 2, height: glowR * 2)),
                        with: .radialGradient(
                            Gradient(colors: [accent.opacity(0.45), accent.opacity(0.10), .clear]),
                            center: center,
                            startRadius: 2,
                            endRadius: glowR
                        )
                    )

                    var beam = Path()
                    beam.move(to: center)
                    beam.addLine(to: CGPoint(x: center.x + cos(angle) * maxR, y: center.y + sin(angle) * maxR))
                    ctx.stroke(beam, with: .color(accent.opacity(0.80)), lineWidth: 2)
                }

                VStack {
                    HStack {
                        Text(String(format: "%.1f %@", frame.displayValue, frame.displayUnit))
                        Spacer()
                        if frame.anomaly {
                            Text("ANOMALY")
                                .fontWeight(.bold)
                                .foregroundStyle(.red)
                        }
                        Spacer()
                        Text(String(format: "%.1f Hz", hz))
                    }
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.68))
                    .padding(12)

                    Spacer()

                    let badge = frame.calibrating ? "CALIBRATING \(Int(frame.calibrationProgress * 100))%" : frame.state
                    Text(badge)
                        .font(.system(.caption, design: .monospaced).weight(.bold))
                        .foregroundStyle(accent)
                        .padding(.horizontal, 14)
                        .padding(.vertical, 5)
                        .background(accent.opacity(0.18), in: Capsule())
                        .padding(.bottom, 12)
                }
            }
        }
    }
}

// MARK: - Live Dual Signal Graph (Motion Energy + RSSI Deviation)

private struct LiveRSSIGraph: View {
    let samples: [WiFiRSSIFrame]
    let accent: Color
    var hintText: String = "TAP RADAR FOR FULLSCREEN"

    var body: some View {
        ZStack(alignment: .topLeading) {
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .fill(Color(red: 0.03, green: 0.05, blue: 0.07))
                .overlay(
                    RoundedRectangle(cornerRadius: 12, style: .continuous)
                        .stroke(Color.white.opacity(0.10), lineWidth: 1)
                )

            Canvas { ctx, size in
                let padTop: CGFloat = 26
                let padBottom: CGFloat = 10
                let plotH = max(10, size.height - padTop - padBottom)
                for i in 0...3 {
                    let y = padTop + plotH * CGFloat(i) / 3.0
                    var g = Path()
                    g.move(to: CGPoint(x: 8, y: y))
                    g.addLine(to: CGPoint(x: size.width - 8, y: y))
                    ctx.stroke(g, with: .color(.white.opacity(0.07)), lineWidth: 1)
                }
                guard samples.count > 1 else { return }
                let stepX = (size.width - 16) / CGFloat(samples.count - 1)

                var energyLine = Path()
                var energyFill = Path()
                var rssiLine = Path()

                for (i, s) in samples.enumerated() {
                    let x = 8 + CGFloat(i) * stepX
                    let eY = padTop + plotH * (1.0 - CGFloat(min(1.0, max(0.0, s.motionEnergy))))
                    let deltaNorm = min(1.0, max(0.0, 0.5 + ((s.displayValue - s.baselineRSSI) / 12.0)))
                    let rY = padTop + plotH * (1.0 - CGFloat(deltaNorm))

                    if i == 0 {
                        energyLine.move(to: CGPoint(x: x, y: eY))
                        energyFill.move(to: CGPoint(x: x, y: padTop + plotH))
                        energyFill.addLine(to: CGPoint(x: x, y: eY))
                        rssiLine.move(to: CGPoint(x: x, y: rY))
                    } else {
                        energyLine.addLine(to: CGPoint(x: x, y: eY))
                        energyFill.addLine(to: CGPoint(x: x, y: eY))
                        rssiLine.addLine(to: CGPoint(x: x, y: rY))
                    }
                }

                let lastX = 8 + CGFloat(samples.count - 1) * stepX
                energyFill.addLine(to: CGPoint(x: lastX, y: padTop + plotH))
                energyFill.closeSubpath()

                ctx.fill(
                    energyFill,
                    with: .linearGradient(
                        Gradient(colors: [accent.opacity(0.32), .clear]),
                        startPoint: CGPoint(x: 0, y: padTop),
                        endPoint: CGPoint(x: 0, y: padTop + plotH)
                    )
                )
                ctx.stroke(rssiLine, with: .color(.cyan.opacity(0.70)), lineWidth: 1.3)
                ctx.stroke(energyLine, with: .color(accent), lineWidth: 2)
            }

            HStack {
                Text("LIVE SIGNAL GRAPH · ENERGY / SIGNAL Δ")
                    .font(.system(size: 9.5, design: .monospaced).weight(.semibold))
                    .foregroundStyle(.white.opacity(0.65))
                Spacer()
                Text(hintText)
                    .font(.system(size: 8.5, design: .monospaced))
                    .foregroundStyle(.white.opacity(0.45))
            }
            .padding(.horizontal, 12)
            .padding(.top, 8)
        }
    }
}

private struct DarkStatTile: View {
    let title: String
    let value: String
    let unit: String
    let accent: Color

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(title)
                .font(.system(size: 9, design: .monospaced))
                .foregroundStyle(.white.opacity(0.55))
            HStack(alignment: .lastTextBaseline, spacing: 2) {
                Text(value)
                    .font(.system(size: 14.5, weight: .bold, design: .monospaced))
                    .monospacedDigit()
                    .foregroundStyle(accent)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                if !unit.isEmpty {
                    Text(unit)
                        .font(.system(size: 8, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.55))
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(9)
        .background(Color.white.opacity(0.06), in: RoundedRectangle(cornerRadius: 10))
    }
}
