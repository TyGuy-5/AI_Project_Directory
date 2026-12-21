import SwiftUI
import Combine
import RocketCore

struct ReplayView: View {
    let record: FlightRecord
    let ghost: FlightRecord?
    let showGhost: Bool

    @State private var scrubTime: Double = 0
    @State private var isPlaying: Bool = false

    private let playTimer = Timer.publish(every: 0.05, on: .main, in: .common).autoconnect()

    private var currentFrame: TelemetryFrame? {
        record.telemetry.min(by: { abs($0.time - scrubTime) < abs($1.time - scrubTime) })
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("FLIGHT TRAJECTORY REPLAY")
                    .font(.caption.monospaced().bold())
                    .foregroundStyle(BlueprintTheme.accentCyan)
                Spacer()
                if let frame = currentFrame {
                    Text(String(format: "T+%.1fs • Alt %.0fm • %.0fm/s", frame.time, frame.y, frame.speed))
                        .font(.caption2.monospaced())
                        .foregroundStyle(BlueprintTheme.textSecondary)
                }
            }

            // 2D trajectory canvas with Ghost overlay + scrubbed rocket position + anomaly pin
            GeometryReader { geo in
                Canvas { context, size in
                    let allFrames = record.telemetry + (showGhost ? (ghost?.telemetry ?? []) : [])
                    let maxAlt = max(100.0, allFrames.map(\.y).max() ?? 100.0)
                    let minX = min(-50.0, allFrames.map(\.x).min() ?? -50.0)
                    let maxX = max(50.0, allFrames.map(\.x).max() ?? 50.0)
                    let spanX = max(100.0, maxX - minX)

                    func project(_ x: Double, _ y: Double) -> CGPoint {
                        let pad: CGFloat = 20
                        let normX = (x - minX) / spanX
                        let normY = y / maxAlt
                        return CGPoint(
                            x: pad + normX * (size.width - pad * 2),
                            y: size.height - pad - normY * (size.height - pad * 2)
                        )
                    }

                    // Ground line
                    var ground = Path()
                    ground.move(to: CGPoint(x: 0, y: size.height - 20))
                    ground.addLine(to: CGPoint(x: size.width, y: size.height - 20))
                    context.stroke(ground, with: .color(BlueprintTheme.panelBorder), lineWidth: 1)

                    // Ghost path
                    if showGhost, let ghost, ghost.telemetry.count > 1 {
                        var gPath = Path()
                        for (i, f) in ghost.telemetry.enumerated() {
                            let pt = project(f.x, f.y)
                            if i == 0 { gPath.move(to: pt) } else { gPath.addLine(to: pt) }
                        }
                        context.stroke(
                            gPath,
                            with: .color(.white.opacity(0.32)),
                            style: StrokeStyle(lineWidth: 1.5, dash: [6, 4])
                        )
                    }

                    // Active path
                    if record.telemetry.count > 1 {
                        var path = Path()
                        for (i, f) in record.telemetry.enumerated() {
                            let pt = project(f.x, f.y)
                            if i == 0 { path.move(to: pt) } else { path.addLine(to: pt) }
                        }
                        context.stroke(path, with: .color(BlueprintTheme.accentCyan), lineWidth: 2.2)
                    }

                    // Anomaly marker
                    if let anomaly = record.firstAnomalyEvent,
                       let af = record.telemetry.min(by: { abs($0.time - anomaly.time) < abs($1.time - anomaly.time) }) {
                        let pt = project(af.x, af.y)
                        let dot = CGRect(x: pt.x - 6, y: pt.y - 6, width: 12, height: 12)
                        context.fill(Path(ellipseIn: dot), with: .color(BlueprintTheme.cpRed))
                    }

                    // Current scrubbed rocket vector
                    if let f = currentFrame {
                        let pt = project(f.x, f.y)
                        let tip = CGPoint(x: pt.x + sin(f.angle) * 14, y: pt.y - cos(f.angle) * 14)
                        var arrow = Path()
                        arrow.move(to: pt)
                        arrow.addLine(to: tip)
                        context.stroke(arrow, with: .color(BlueprintTheme.comYellow), lineWidth: 3)

                        let marker = CGRect(x: pt.x - 4, y: pt.y - 4, width: 8, height: 8)
                        context.fill(Path(ellipseIn: marker), with: .color(BlueprintTheme.comYellow))
                    }
                }
            }
            .frame(height: 190)
            .background(BlueprintTheme.background)
            .clipShape(RoundedRectangle(cornerRadius: 10))

            HStack(spacing: 10) {
                Button {
                    if scrubTime >= record.duration { scrubTime = 0 }
                    isPlaying.toggle()
                } label: {
                    Image(systemName: isPlaying ? "pause.fill" : "play.fill")
                }
                .buttonStyle(.borderedProminent)
                .tint(BlueprintTheme.accentCyan)
                .foregroundStyle(.black)
                .accessibilityLabel(isPlaying ? "Pause Trajectory Replay" : "Play Trajectory Replay")

                Slider(value: $scrubTime, in: 0...max(0.1, record.duration))
                    .tint(BlueprintTheme.accentCyan)
                    .accessibilityLabel("Replay Timeline")

                if let anomalyTime = record.diagnosis.anomalyTime {
                    Button("Jump Anomaly") {
                        isPlaying = false
                        scrubTime = anomalyTime
                    }
                    .font(.caption2.bold())
                    .buttonStyle(.bordered)
                    .tint(BlueprintTheme.cpRed)
                }
            }
        }
        .blueprintCard()
        .onReceive(playTimer) { _ in
            guard isPlaying else { return }
            scrubTime += max(0.05, record.duration / 120.0)
            if scrubTime >= record.duration {
                scrubTime = record.duration
                isPlaying = false
            }
        }
    }
}
