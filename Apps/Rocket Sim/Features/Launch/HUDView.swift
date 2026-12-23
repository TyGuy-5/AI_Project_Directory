import SwiftUI
import RocketCore

struct HUDView: View {
    let simulator: RocketSimulator?
    let isLaunched: Bool
    let isPaused: Bool
    let isMapView: Bool
    let timeWarp: Double
    let throttle: Double
    let steering: Double
    let criticalWarningCount: Int
    let environment: SimulationEnvironment
    let onLaunch: () -> Void
    let onStaticFire: () -> Void
    let onMECO: () -> Void
    let onStage: () -> Void
    let onDeployChute: () -> Void
    let onToggleLegs: () -> Void
    let onToggleSolar: () -> Void
    let onTogglePause: () -> Void
    let onToggleMapView: () -> Void
    let onZoomMap: (CGFloat) -> Void
    let onChangeTimeWarp: (Double) -> Void
    let onChangeThrottle: (Double) -> Void
    let onChangeSteering: (Double) -> Void
    let onToggleRCS: () -> Void
    let onCycleSAS: (SASMode) -> Void
    let onSkipToApogee: () -> Void
    let onSkipToLanding: () -> Void
    let onCompleteOrbit: () -> Void
    let autopilotEnabled: Bool
    let onToggleAutopilot: () -> Void
    let onRestart: () -> Void
    let onOpenConditions: () -> Void

    @State private var steerPressStart: Date? = nil
    @State private var steerReleaseTask: Task<Void, Never>? = nil

    var body: some View {
        VStack(spacing: 6) {
            // Top Telemetry Bar
            HStack(spacing: 6) {
                telemetryPill("ALT", formatAltitude(simulator?.y ?? 0), spokenLabel: "Altitude")
                telemetryPill("SPD", String(format: "%.0f m/s", hypot(simulator?.vx ?? 0, simulator?.vy ?? 0)), spokenLabel: "Speed")
                if let sim = simulator {
                    telemetryPill("PITCH", String(format: "%+.0f°", sim.pitchDegreesFromUp), spokenLabel: "Pitch angle")
                }
                telemetryPill("T+", String(format: "%.1fs", simulator?.time ?? 0), spokenLabel: "Mission Elapsed Time")

                Spacer()

                Button(action: onToggleMapView) {
                    Image(systemName: isMapView ? "airplane" : "globe.americas.fill")
                        .font(.subheadline.bold())
                        .padding(8)
                        .background(isMapView ? BlueprintTheme.accentCyan : BlueprintTheme.panel.opacity(0.9))
                        .foregroundStyle(isMapView ? .black : BlueprintTheme.textPrimary)
                        .clipShape(Circle())
                }
                .accessibilityLabel(isMapView ? "Switch to Flight View" : "Switch to Orbital Map View")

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

            // Active Stage, Fuel Bar, Orbital AP/PE, Heat & Event Strip
            if let sim = simulator {
                VStack(spacing: 4) {
                    HStack(spacing: 8) {
                        Text("S\(sim.activeStageIndex + 1)/\(max(1, sim.initialStats.stages.count))")
                            .font(.caption2.monospaced().bold())
                            .foregroundStyle(BlueprintTheme.accentCyan)

                        let fuelCap = max(1.0, sim.activeStageFuelCapacity)
                        let fuelFrac = max(0.0, min(1.0, sim.activeStageFuelRemaining / fuelCap))
                        ProgressView(value: fuelFrac)
                            .tint(fuelFrac < 0.15 ? BlueprintTheme.cpRed : BlueprintTheme.okGreen)
                            .frame(width: 56)

                        if isLaunched {
                            Text("AP \(formatAltitude(sim.predictedApogee))")
                                .font(.caption2.monospaced().bold())
                                .foregroundStyle(BlueprintTheme.comYellow)
                            if sim.environment.orbitalMode {
                                let peStr = sim.orbitInfo.periapsis > 0 ? formatAltitude(sim.orbitInfo.periapsis) : "SUB"
                                Text("PE \(peStr)")
                                    .font(.caption2.monospaced().bold())
                                    .foregroundStyle(sim.orbitInfo.isOrbiting ? BlueprintTheme.okGreen : BlueprintTheme.textSecondary)
                            }
                            if sim.orbitInfo.isOrbiting {
                                Text("ORBIT")
                                    .font(.system(size: 9, weight: .black, design: .monospaced))
                                    .padding(.horizontal, 5)
                                    .padding(.vertical, 2)
                                    .background(BlueprintTheme.okGreen)
                                    .foregroundStyle(.black)
                                    .clipShape(Capsule())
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

                    if isLaunched && (sim.reentryHeatRatio > 0.08 || (sim.environment.body != .moon && sim.currentMach > 0.15)) {
                        HStack(spacing: 10) {
                            Text(String(format: "Vx %+.0f • Vy %+.0f m/s", sim.orbitInfo.localHorizontalSpeed, sim.orbitInfo.localVerticalSpeed))
                                .font(.system(size: 10, weight: .medium, design: .monospaced))
                                .foregroundStyle(BlueprintTheme.textSecondary)
                            if sim.environment.body != .moon && sim.currentMach > 0.15 {
                                Text(String(format: "M%.2f", sim.currentMach))
                                    .font(.system(size: 10, weight: .bold, design: .monospaced))
                                    .foregroundStyle(sim.currentMach >= 0.9 && sim.currentMach <= 1.1 ? BlueprintTheme.warnAmber : BlueprintTheme.textPrimary)
                            }
                            Spacer()
                            if sim.reentryHeatRatio > 0.08 {
                                HStack(spacing: 4) {
                                    Text("HEAT")
                                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                                        .foregroundStyle(sim.reentryHeatRatio > 0.6 ? BlueprintTheme.cpRed : .orange)
                                    ProgressView(value: sim.reentryHeatRatio)
                                        .tint(sim.reentryHeatRatio > 0.6 ? BlueprintTheme.cpRed : .orange)
                                        .frame(width: 54)
                                }
                            }
                        }
                    }

                    if isLaunched {
                        let guidance = GuidanceComputer.compute(for: sim)
                        HStack(spacing: 8) {
                            if sim.environment.orbitalMode && guidance.circularizeDeltaV > 0.5 && !sim.orbitInfo.isOrbiting {
                                Text(String(format: "CIRC Δv %.0f m/s (%.1fs)", guidance.circularizeDeltaV, guidance.circularizeBurnSec))
                                    .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                                    .foregroundStyle(BlueprintTheme.accentCyan)
                            }
                            if let alt = guidance.suicideBurnAltM, let margin = guidance.suicideBurnMarginM {
                                let sbColor: Color = margin < 30 ? BlueprintTheme.cpRed : (margin < 150 ? BlueprintTheme.warnAmber : BlueprintTheme.okGreen)
                                Text(String(format: "SB %.0fm (Δ %+.0fm)", alt, margin))
                                    .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                                    .foregroundStyle(sbColor)
                            }
                            Spacer()
                            Button(action: onToggleAutopilot) {
                                Text(autopilotEnabled ? "AUTO ON" : "AUTO")
                                    .font(.system(size: 9, weight: .black, design: .monospaced))
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 2)
                                    .background(autopilotEnabled ? BlueprintTheme.accentCyan : BlueprintTheme.panel)
                                    .foregroundStyle(autopilotEnabled ? .black : BlueprintTheme.textPrimary)
                                    .clipShape(Capsule())
                            }
                        }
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

            // Map zoom controls (visible in Orbital Map View)
            if isMapView {
                HStack {
                    Spacer()
                    VStack(spacing: 6) {
                        Button { onZoomMap(1.35) } label: {
                            Image(systemName: "plus")
                                .frame(width: 34, height: 34)
                                .background(BlueprintTheme.panel.opacity(0.9))
                                .clipShape(Circle())
                        }
                        .accessibilityLabel("Zoom in map")
                        Button { onZoomMap(0.74) } label: {
                            Image(systemName: "minus")
                                .frame(width: 34, height: 34)
                                .background(BlueprintTheme.panel.opacity(0.9))
                                .clipShape(Circle())
                        }
                        .accessibilityLabel("Zoom out map")
                    }
                    .padding(.trailing, 14)
                }
            }

            // Bottom Flight Controls
            VStack(spacing: 8) {
                if isLaunched {
                    // Time warp & Fast Skip bar
                    HStack(spacing: 4) {
                        Button(action: onTogglePause) {
                            Image(systemName: isPaused ? "play.fill" : "pause.fill")
                                .frame(width: 30, height: 28)
                        }
                        .buttonStyle(.bordered)
                        .accessibilityLabel(isPaused ? "Resume Flight" : "Pause Flight")

                        ForEach([0.25, 1.0, 4.0, 10.0, 50.0, 100.0], id: \.self) { warp in
                            Button(warp == 0.25 ? "¼x" : "\(Int(warp))x") {
                                onChangeTimeWarp(warp)
                            }
                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                            .buttonStyle(.borderedProminent)
                            .tint(timeWarp == warp ? BlueprintTheme.accentCyan : BlueprintTheme.panel)
                            .foregroundStyle(timeWarp == warp ? .black : BlueprintTheme.textPrimary)
                        }

                        Spacer()

                        if let sim = simulator, !sim.hasPassedApogee && sim.hasLiftedOff {
                            Button("Ap", action: onSkipToApogee)
                                .font(.caption2.bold())
                                .buttonStyle(.bordered)
                                .accessibilityLabel("Skip to Apogee")
                        }
                        if let sim = simulator, sim.hasAchievedOrbit && !sim.isFinished {
                            Button("Finish Orbit", action: onCompleteOrbit)
                                .font(.caption2.bold())
                                .buttonStyle(.borderedProminent)
                                .tint(BlueprintTheme.okGreen)
                                .foregroundStyle(.black)
                                .accessibilityLabel("Finish Flight in Orbit")
                        }
                        if let sim = simulator, sim.hasLiftedOff && !sim.isFinished {
                            Button("Land", action: onSkipToLanding)
                                .font(.caption2.bold())
                                .buttonStyle(.bordered)
                                .accessibilityLabel("Skip to Landing")
                        }
                    }

                    // SFS Steering, SAS & RCS Control Row
                    if let sim = simulator {
                        HStack(spacing: 8) {
                            steerButton(symbol: "arrow.turn.up.left", label: "Steer Left", value: -1.0, active: steering < -0.1)
                            steerButton(symbol: "arrow.turn.up.right", label: "Steer Right", value: 1.0, active: steering > 0.1)

                            if abs(steering) > 0.05 || abs(sim.currentGimbalAngle) > 0.005 {
                                Text(steering < -0.05 ? "◀ L" : (steering > 0.05 ? "R ▶" : String(format: "G %+.1f°", sim.currentGimbalAngle * 180.0 / .pi)))
                                    .font(.system(size: 10, weight: .black, design: .monospaced))
                                    .padding(.horizontal, 6)
                                    .padding(.vertical, 4)
                                    .background(BlueprintTheme.accentCyan.opacity(0.22))
                                    .foregroundStyle(BlueprintTheme.accentCyan)
                                    .clipShape(Capsule())
                            }

                            Spacer()

                            Menu {
                                ForEach(SASMode.allCases) { mode in
                                    Button(mode.displayName) {
                                        onCycleSAS(mode)
                                    }
                                }
                            } label: {
                                Text("SAS: \(sim.sasMode.shortLabel)")
                                    .font(.caption.monospaced().bold())
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 8)
                                    .background(sim.sasMode == .off ? BlueprintTheme.panel : BlueprintTheme.okGreen)
                                    .foregroundStyle(sim.sasMode == .off ? BlueprintTheme.textPrimary : .black)
                                    .clipShape(RoundedRectangle(cornerRadius: 8))
                            }
                            .accessibilityLabel("SAS Attitude Mode \(sim.sasMode.displayName)")

                            Button(action: onToggleRCS) {
                                Text("RCS")
                                    .font(.caption.monospaced().bold())
                                    .padding(.horizontal, 10)
                                    .padding(.vertical, 8)
                                    .background(sim.rcsEnabled ? BlueprintTheme.accentCyan : BlueprintTheme.panel)
                                    .foregroundStyle(sim.rcsEnabled ? .black : BlueprintTheme.textPrimary)
                                    .clipShape(RoundedRectangle(cornerRadius: 8))
                            }
                            .accessibilityLabel(sim.rcsEnabled ? "Disable RCS thrusters" : "Enable RCS thrusters")
                        }
                    }

                    // Live Throttle Slider with SFS 0% / 100% quick buttons
                    HStack(spacing: 6) {
                        Button("OFF") { onChangeThrottle(0.0) }
                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                            .buttonStyle(.bordered)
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
                        Button("MAX") { onChangeThrottle(1.0) }
                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                            .buttonStyle(.bordered)
                        Text("\(Int(throttle * 100))%")
                            .font(.caption2.monospaced().bold())
                            .frame(width: 34, alignment: .trailing)
                            .foregroundStyle(BlueprintTheme.textPrimary)
                    }

                    // Action Buttons (MECO, Stage, Chute, Legs, Solar, Restart)
                    HStack(spacing: 6) {
                        Button(action: onMECO) {
                            Label("MECO", systemImage: "stop.circle.fill")
                                .font(.caption2.bold())
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(BlueprintTheme.warnAmber)
                        .foregroundStyle(.black)
                        .disabled(simulator?.engineCutoffRequested ?? true)

                        Button(action: onStage) {
                            Label("Stage", systemImage: "arrow.up.and.down.circle.fill")
                                .font(.caption2.bold())
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(.borderedProminent)
                        .tint(BlueprintTheme.accentCyan)
                        .foregroundStyle(.black)
                        .disabled(!(simulator?.canStage ?? false))

                        if simulator?.canDeployChute ?? false {
                            Button(action: onDeployChute) {
                                Label(simulator?.nextChuteLabel ?? "Chute", systemImage: "umbrella.fill")
                                    .font(.caption2.bold())
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(.orange)
                            .foregroundStyle(.black)
                        }

                        if let sim = simulator, sim.hasLandingLegs {
                            Button(action: onToggleLegs) {
                                Label("Legs", systemImage: sim.legsDeployed ? "arrow.down.to.line" : "arrow.up.to.line")
                                    .font(.caption2.bold())
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(sim.legsDeployed ? BlueprintTheme.okGreen : BlueprintTheme.panel)
                            .foregroundStyle(sim.legsDeployed ? .black : BlueprintTheme.textPrimary)
                        }

                        if let sim = simulator, sim.hasSolarPanels {
                            Button(action: onToggleSolar) {
                                Image(systemName: "sun.max.fill")
                            }
                            .buttonStyle(.borderedProminent)
                            .tint(sim.solarDeployed ? BlueprintTheme.comYellow : BlueprintTheme.panel)
                            .foregroundStyle(sim.solarDeployed ? .black : BlueprintTheme.textPrimary)
                            .accessibilityLabel("Toggle Solar Panels")
                        }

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
            .padding(10)
            .background(.ultraThinMaterial)
            .overlay(RoundedRectangle(cornerRadius: 16).stroke(BlueprintTheme.panelBorder, lineWidth: 1))
            .clipShape(RoundedRectangle(cornerRadius: 16))
            .padding(.horizontal, 10)
            .padding(.bottom, 8)
        }
    }

    private func steerButton(symbol: String, label: String, value: Double, active: Bool) -> some View {
        Image(systemName: symbol)
            .font(.title3.bold())
            .frame(width: 60, height: 40)
            .background(active ? BlueprintTheme.accentCyan : BlueprintTheme.panel)
            .foregroundStyle(active ? .black : BlueprintTheme.textPrimary)
            .overlay(
                RoundedRectangle(cornerRadius: 10)
                    .stroke(active ? BlueprintTheme.accentCyan : BlueprintTheme.panelBorder, lineWidth: active ? 2 : 1)
            )
            .clipShape(RoundedRectangle(cornerRadius: 10))
            .scaleEffect(active ? 0.94 : 1.0)
            .shadow(color: active ? BlueprintTheme.accentCyan.opacity(0.55) : .clear, radius: 8)
            .animation(.easeOut(duration: 0.08), value: active)
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { _ in
                        steerReleaseTask?.cancel()
                        steerReleaseTask = nil
                        if steering != value {
                            steerPressStart = Date()
                            HapticsManager.partSnap()
                            onChangeSteering(value)
                        }
                    }
                    .onEnded { _ in
                        let elapsed = steerPressStart.map { Date().timeIntervalSince($0) } ?? 1.0
                        steerPressStart = nil
                        // Quick taps deliver a crisp 0.18 s impulse so tapping visibly turns the rocket
                        if elapsed < 0.18 {
                            let remaining = 0.18 - elapsed
                            steerReleaseTask = Task { @MainActor in
                                try? await Task.sleep(for: .seconds(remaining))
                                guard !Task.isCancelled else { return }
                                onChangeSteering(0.0)
                            }
                        } else {
                            onChangeSteering(0.0)
                        }
                    }
            )
            .accessibilityLabel(label)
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
        .padding(.horizontal, 7)
        .padding(.vertical, 4)
        .background(BlueprintTheme.panel.opacity(0.9))
        .clipShape(RoundedRectangle(cornerRadius: 8))
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("\(spokenLabel) \(value)")
    }

    private func formatAltitude(_ meters: Double) -> String {
        meters >= 1000 ? String(format: "%.2f km", meters / 1000.0) : "\(Int(meters)) m"
    }
}
