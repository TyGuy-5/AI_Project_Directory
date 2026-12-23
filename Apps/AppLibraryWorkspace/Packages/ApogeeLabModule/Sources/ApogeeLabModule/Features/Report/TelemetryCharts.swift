import SwiftUI
import Charts
import RocketCore

struct TelemetryCharts: View {
    let record: FlightRecord
    let ghost: FlightRecord?
    let showGhost: Bool

    var body: some View {
        VStack(spacing: 14) {
            chartCard(title: "Altitude (m)", color: BlueprintTheme.accentCyan) { frame in
                frame.y
            }
            chartCard(title: "Speed (m/s)", color: BlueprintTheme.comYellow) { frame in
                frame.speed
            }
            chartCard(title: "Acceleration (G)", color: BlueprintTheme.okGreen) { frame in
                frame.accelerationG
            }
            chartCard(title: "Reentry Temp (°C)", color: BlueprintTheme.cpRed) { frame in
                frame.heatTempC
            }
        }
    }

    @ViewBuilder
    private func chartCard(
        title: String,
        color: Color,
        value: @escaping (TelemetryFrame) -> Double
    ) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Text(title)
                    .font(.caption.monospaced().bold())
                    .foregroundStyle(BlueprintTheme.textSecondary)
                Spacer()
                if showGhost, ghost != nil {
                    Text("Dashed: Ghost")
                        .font(.caption2.monospaced())
                        .foregroundStyle(.white.opacity(0.5))
                }
            }

            Chart {
                if showGhost, let ghost {
                    ForEach(ghost.telemetry, id: \.time) { frame in
                        LineMark(
                            x: .value("Time", frame.time),
                            y: .value(title, value(frame)),
                            series: .value("Flight", "Ghost")
                        )
                        .foregroundStyle(.white.opacity(0.35))
                        .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [5, 4]))
                    }
                }

                ForEach(record.telemetry, id: \.time) { frame in
                    LineMark(
                        x: .value("Time", frame.time),
                        y: .value(title, value(frame)),
                        series: .value("Flight", "Current")
                    )
                    .foregroundStyle(color)
                    .lineStyle(StrokeStyle(lineWidth: 2))
                }

                if let anomalyTime = record.diagnosis.anomalyTime {
                    RuleMark(x: .value("Anomaly", anomalyTime))
                        .foregroundStyle(BlueprintTheme.cpRed)
                        .lineStyle(StrokeStyle(lineWidth: 1.5, dash: [4, 3]))
                        .annotation(position: .top, alignment: .leading) {
                            Text("Anomaly")
                                .font(.system(size: 9, weight: .bold, design: .monospaced))
                                .foregroundStyle(BlueprintTheme.cpRed)
                        }
                }
            }
            .frame(height: 145)
            .chartXAxisLabel("T+ Seconds")
        }
        .blueprintCard()
    }
}
