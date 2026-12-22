import SwiftUI
import RocketCore

struct HUDView: View {
    let simulator: RocketSimulator?
    let isLaunched: Bool
    let isPaused: Bool
    let timeWarp: Double
    let throttle: Double
    let criticalWarningCount: Int
    let environment: SimulationEnvironment
    let onLaunch: () -> Void
    let onStaticFire: () -> Void
    let onMECO: () -> Void
    let onStage: () -> Void
    let onDeployChute: () -> Void
    let onTogglePause: () -> Void
    let onChangeTimeWarp: (Double) -> Void
    let onChangeThrottle: (Double) -> Void
    let onSkipToApogee: () -> Void
    let onSkipToLanding: () -> Void
    let onRestart: () -> Void
    let onOpenConditions: () -> Void

    var body: some View {
        VStack {
            // Top Telemetry Bar
            HStack(spacing: 8) {
                telemetryPill("ALT", formatAltitude(simulator?.y ?? 0), spokenLabel: "Altitude")
                telemetryPill("SPD", String(format: "%.0f m/s", hypot(simulator?.vx ?? 0, simulator?.vy ?? 0)), spokenLabel: "Speed")
                telemetryPill("G", String(format: "%.1f g", simulator?.telemetry.last?.accelerationG ?? 1.0), spokenLabel: "Acceleration")
                telemetryPill("T+", String(format: "%.1fs", simulator?.time ?? 0), spokenLabel: "Mission Elapsed Time")

                Spacer()

                Button(action: onOpenConditions) {
                    Image(systemName: "slider.horizontal.3")
                        .font(.subheadline.bold())
                        .padding(8)
                        .background(BlueprintTheme.panel.opacity(0.9))
                        .clipShape(Circle())
                }
                .accessibilityLabel("Launch Conditions")
            }
            .padding(.horizontal, 12)
            .padding(.top, 8)

            // Active Stage, Pred. Apogee, Mach & Latest Event Strip
            if let sim = simulator {
                HStack(spacing: 8) {
                    Text("S\(sim.activeStageIndex + 1)/\(max(1, sim.initialStats.stages.count)) • \(Int(sim.activeStageFuelRemaining))kg")
                        .font(.caption2.monospaced().bold())
                        .foregroundStyle(BlueprintTheme.accentCyan)
                    if isLaunched {
                        Text("AP \(formatAltitude(sim.predictedApogee))")
                            .font(.caption2.monospaced().bold())
                            .foregroundStyle(BlueprintTheme.comYellow)
                        if sim.environment.body != .moon && sim.currentMach > 0.15 {
                            Text(String(format: "M%.2f", sim.currentMach))
                                .font(.caption2.monospaced().bold())
                                .foregroundStyle(sim.currentMach >= 0.9 && sim.currentMach <= 1.1 ? BlueprintTheme.warnAmber : BlueprintTheme.textPrimary)
                        }
                    }
                    Spacer()
                    if let lastEvent = sim.events.last {
                        Text(lastEvent.message)
                            .font(.caption2)
                            .lineLimit(1)
                            .foregroundStyle(lastEvent.isAnomaly ? BlueprintTheme.cpRed : BlueprintTheme.textSecondary)
                    }
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(BlueprintTheme.panel.opacity(0.84))
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .padding(.horizontal, 12)
            }

            if !isLaunched && criticalWarningCount > 0 {
                HStack(spacing: 6) {
                    Image(systemName: "exclamationmark.octagon.fill")
                        .foregroundStyle(BlueprintTheme.cpRed)
                    Text("\(criticalWarningCount) critical pre-flight issue\(criticalWarningCount == 1 ? "" : "s") — check Build tab")
                        .font(.caption2.bold())
                        .foregroundStyle(BlueprintTheme.textPrimary)
                    Spacer()
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 6)
                .background(BlueprintTheme.cpRed.opacity(0.20))
                .overlay(RoundedRectangle(cornerRadius: 8).stroke(BlueprintTheme.cpRed.opacity(0.5), lineWidth: 1))
                .clipShape(RoundedRectangle(cornerRadius: 8))
                .padding(.horizontal, 12)
            }

            Spacer()

            // Bottom Flight Controls
            VStack(spacing: 8) {
                if isLaunched {
                    // Time warp & Fast Skip bar
                    HStack(spacing: 6) {
                        Button(action: onTogglePause) {
                            Image(systemName: isPaused ? "play.fill" : "pause.fill")
                                .frame(width: 34, height: 30)
                        }
                        .buttonStyle(.bordered)
                        .accessibilityLabel(isPaused ? "Resume Flight" : "Pause Flight")

                        ForEach([0.25, 1.0, 4.0], id: \.self) { warp in
                            Button(warp == 0.25 ? "¼x" : "\(Int(warp))x") {
                                onChangeTimeWarp(warp)
                            }
                            .font(.caption.monospaced().bold())
                            .buttonStyle(.borderedProminent)
                            .tint(timeWarp == warp ? BlueprintTheme.accentCyan : BlueprintTheme.panel)
                            .foregroundStyle(timeWarp == warp ? .black : BlueprintTheme.textPrimary)
                            .accessibilityLabel(warp == 0.25 ? "Quarter speed time warp" : "\(Int(warp))x speed time warp")
                        }

                        Spacer()

                        if let sim = simulator, !sim.hasPassedApogee && sim.hasLiftedOff {
                            Button("Skip Apogee", action: onSkipToApogee)
                                .font(.caption2.bold())
                                .buttonStyle(.bordered)
                        }
                        if let sim = simulator, sim.hasLiftedOff && !sim.isFinished {
                            Button("Skip Land", action: onSkipToLanding)
                                .font(.caption2.bold())
                                .buttonStyle(.bordered)
                        }
                    }

                    // Live Throttle Slider
                    HStack(spacing: 8) {
                        Text("THR")
                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                            .foregroundStyle(BlueprintTheme.comYellow)
                        Slider(
                            value: Binding(
                                get: { throttle },
                                set: { onChangeThrottle($0) }
                            ),
                            in: 0...1.0,
                            step: 0.05
                        )
                        .tint(BlueprintTheme.comYellow)
                        .accessibilityLabel("Engine Throttle")
                        Text("\(Int(throttle * 100))%")
                            .font(.caption2.monospaced().bold())
                            .frame(width: 36, alignment: .trailing)
                            .foregroundStyle(BlueprintTheme.textPrimary)
                    }

                    // Action Buttons (MECO, Stage, Parachute, Restart)
                    HStack(spacing: 8) {
                        Button(action: onMECO) {
                            Label("MECO", systemImage: "stop.circle.fill")
                                .font(.caption.bold())
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(BlueprintTheme.warnAmber)
                        .foregroundStyle(.black)
                        .disabled(simulator?.engineCutoffRequested ?? true)
                        .accessibilityLabel("Manual Engine Cutoff")

                        Button(action: onStage) {
                            Label("Stage", systemImage: "arrow.up.and.down.circle.fill")
                                .font(.caption.bold())
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(BlueprintTheme.accentCyan)
                        .foregroundStyle(.black)
                        .disabled(!(simulator?.canStage ?? false))
                        .accessibilityLabel("Separate Stage")

                        Button(action: onDeployChute) {
                            Label(simulator?.nextChuteLabel ?? "Chute", systemImage: "umbrella.fill")
                                .font(.caption.bold())
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(.orange)
                        .foregroundStyle(.black)
                        .disabled(!(simulator?.canDeployChute ?? false))
                        .accessibilityLabel("Deploy \(simulator?.nextChuteLabel ?? "Parachute")")

                        Button(action: onRestart) {
                            Image(systemName: "arrow.counterclockwise")
                        }
                        .buttonStyle(.bordered)
                        .accessibilityLabel("Restart on Launch Pad")
                    }
                } else {
                    // Pre-launch buttons
                    HStack(spacing: 10) {
                        Button(action: onStaticFire) {
                            Label("Static Fire", systemImage: "waveform.path.ecg")
                                .font(.subheadline.bold())
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 4)
                        }
                        .buttonStyle(.bordered)
                        .tint(BlueprintTheme.comYellow)

                        Button(action: onLaunch) {
                            Label("LAUNCH (\(environment.body.displayName))", systemImage: "flame.fill")
                                .font(.subheadline.bold())
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 4)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(BlueprintTheme.okGreen)
                        .foregroundStyle(.black)
                    }
                }
            }
            .padding(12)
            .background(.ultraThinMaterial)
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(BlueprintTheme.panelBorder, lineWidth: 1))
            .clipShape(RoundedRectangle(cornerRadius: 16))
            .padding(.horizontal, 12)
            .padding(.bottom, 10)
        }
    }

    private func telemetryPill(_ label: String, _ value: String, spokenLabel: String) -> some View {
        VStack(alignment: .leading, spacing: 1) {
            Text(label)
                .font(.system(size: 9, weight: .bold, design: .monospaced))
                .foregroundStyle(BlueprintTheme.textSecondary)
            Text(value)
                .font(.caption.monospaced().bold())
                .foregroundStyle(BlueprintTheme.textPrimary)
        }
        .padding(.horizontal, 8)
        .padding(.vertical, 5)
        .background(BlueprintTheme.panel.opacity(0.9))
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(spokenLabel) \(value)")
    }

    private func formatAltitude(_ meters: Double) -> String {
        meters >= 1000 ? String(format: "%.2f km", meters / 1000.0) : "\(Int(meters)) m"
    }
}
