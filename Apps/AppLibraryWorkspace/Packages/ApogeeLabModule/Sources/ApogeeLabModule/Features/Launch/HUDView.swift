import SwiftUI
import RocketCore

struct HUDView: View {
    let simulator: OrbitalSimulator?
    let isLaunched: Bool
    @Binding var isMapView: Bool
    @Binding var throttle: Double
    @Binding var engineOn: Bool
    @Binding var rcsOn: Bool
    let autopilotEnabled: Bool
    let timeWarp: Double
    let isRailWarp: Bool
    let onRotateTap: (Double) -> Void
    let onRotateChanged: (Double) -> Void
    let onRCSTranslate: (Double, Double) -> Void
    let onToggleAutopilot: () -> Void
    let onLaunch: () -> Void
    let onStaticFire: () -> Void
    let onStage: () -> Void
    let onDeployChute: () -> Void
    let onToggleLegs: () -> Void
    let onToggleSolar: () -> Void
    let onJettisonFairing: () -> Void
    let onTimeWarpDown: () -> Void
    let onTimeWarpUp: () -> Void
    let onZoomMap: (CGFloat) -> Void
    let onSkipApogee: () -> Void
    let onCompleteOrbit: () -> Void
    let onRecoverAndReport: () -> Void
    let onOpenMenu: () -> Void

    @State private var steeringHeldDir: Double = 0

    var body: some View {
        ZStack {
            VStack(spacing: 0) {
                // MARK: Top Telemetry Row (SFS Layout)
                HStack(alignment: .top, spacing: 8) {
                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 6) {
                            Button {
                                isMapView.toggle()
                            } label: {
                                Label(isMapView ? "Rocket" : "Map", systemImage: isMapView ? "airplane" : "globe")
                                    .font(.caption.bold())
                                    .padding(.horizontal, 10).padding(.vertical, 6)
                                    .background(isMapView ? BlueprintTheme.accentCyan : BlueprintTheme.panel.opacity(0.92))
                                    .foregroundStyle(isMapView ? .black : BlueprintTheme.textPrimary)
                                    .clipShape(RoundedRectangle(cornerRadius: 8))
                            }

                            if let sim = simulator {
                                Text(String(format: "Angle %.0f° / %.0f°", sim.pitchFromVerticalDeg, sim.recommendedGravityTurnDeg))
                                    .font(.caption2.monospaced().bold())
                                    .padding(.horizontal, 8).padding(.vertical, 6)
                                    .background(BlueprintTheme.panel.opacity(0.88))
                                    .foregroundStyle(abs(sim.pitchFromVerticalDeg - sim.recommendedGravityTurnDeg) < 12 ? BlueprintTheme.okGreen : BlueprintTheme.comYellow)
                                    .clipShape(RoundedRectangle(cornerRadius: 8))
                            }
                        }

                        if let sim = simulator {
                            VStack(alignment: .leading, spacing: 2) {
                                Text("\(sim.currentBody.name) • Height: \(formatDist(sim.altitude))")
                                Text(String(format: "Velocity: %.1f m/s", sim.speed))
                                if sim.currentOrbit.apoapsisAltitude > 1000 {
                                    Text(String(format: "Ap: %.1f km • Pe: %.1f km", sim.currentOrbit.apoapsisAltitude / 1000, sim.currentOrbit.periapsisAltitude / 1000))
                                        .foregroundStyle(sim.currentOrbit.isStableOrbit ? BlueprintTheme.okGreen : BlueprintTheme.accentCyan)
                                }
                                if sim.heatTempC > 120 {
                                    Text(String(format: "Heat: %.0f °C", sim.heatTempC))
                                        .foregroundStyle(sim.heatTempC > 750 ? BlueprintTheme.cpRed : BlueprintTheme.warnAmber)
                                }
                                if let docked = sim.dockedTargetName {
                                    Text("DOCKED: \(docked)").foregroundStyle(BlueprintTheme.okGreen)
                                }
                            }
                            .font(.caption2.monospaced().bold())
                            .padding(8)
                            .background(BlueprintTheme.panel.opacity(0.85))
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                        }
                    }

                    Spacer()

                    VStack(alignment: .trailing, spacing: 6) {
                        HStack(spacing: 4) {
                            Button(action: onTimeWarpDown) {
                                Image(systemName: "backward.fill")
                                    .padding(7).background(BlueprintTheme.panel.opacity(0.9)).clipShape(RoundedRectangle(cornerRadius: 7))
                            }
                            Text(formatWarp(timeWarp) + (isRailWarp ? " R" : ""))
                                .font(.caption.monospaced().bold())
                                .frame(minWidth: 50)
                                .padding(.vertical, 6)
                                .background(isRailWarp ? BlueprintTheme.accentCyan.opacity(0.25) : BlueprintTheme.panel.opacity(0.9))
                                .foregroundStyle(isRailWarp ? BlueprintTheme.accentCyan : BlueprintTheme.textPrimary)
                                .clipShape(RoundedRectangle(cornerRadius: 7))
                            Button(action: onTimeWarpUp) {
                                Image(systemName: "forward.fill")
                                    .padding(7).background(BlueprintTheme.panel.opacity(0.9)).clipShape(RoundedRectangle(cornerRadius: 7))
                            }
                            Button(action: onOpenMenu) {
                                Image(systemName: "line.3.horizontal")
                                    .padding(7).background(BlueprintTheme.panel.opacity(0.9)).clipShape(RoundedRectangle(cornerRadius: 7))
                            }
                        }

                        if isMapView {
                            HStack(spacing: 6) {
                                Button { onZoomMap(0.65) } label: { Image(systemName: "minus.magnifyingglass").padding(6).background(BlueprintTheme.panel.opacity(0.9)).clipShape(RoundedRectangle(cornerRadius: 7)) }
                                Button { onZoomMap(1.55) } label: { Image(systemName: "plus.magnifyingglass").padding(6).background(BlueprintTheme.panel.opacity(0.9)).clipShape(RoundedRectangle(cornerRadius: 7)) }
                            }
                        }

                        if let sim = simulator, let target = sim.worldVessels.first(where: { $0.id == sim.targetVesselId && $0.bodyId == sim.bodyId }) {
                            let dist = hypot(sim.px - target.px, sim.py - target.py)
                            let relV = hypot(sim.vx - target.vx, sim.vy - target.vy)
                            VStack(alignment: .trailing, spacing: 2) {
                                Text("TGT: \(target.name)").foregroundStyle(BlueprintTheme.comYellow)
                                Text("Dist: \(formatDist(dist))")
                                Text(String(format: "Rel Vel: %.1f m/s", relV))
                            }
                            .font(.caption2.monospaced().bold())
                            .padding(7)
                            .background(BlueprintTheme.panel.opacity(0.88))
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                        }

                        if let sim = simulator, let plan = sim.activeTransferPlan(), isMapView {
                            VStack(alignment: .trailing, spacing: 2) {
                                Text(plan.isInWindow ? "TRANSFER WINDOW OPEN" : "TARGET: \(plan.targetName.uppercased())")
                                    .foregroundStyle(plan.isInWindow ? BlueprintTheme.okGreen : .orange)
                                Text(String(format: "Burn 1: %.0f m/s • Burn 2: %.0f m/s", abs(plan.burn1DeltaV), abs(plan.burn2DeltaV)))
                            }
                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                            .padding(7)
                            .background(BlueprintTheme.panel.opacity(0.9))
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                        }
                    }
                }
                .padding(.horizontal, 12)
                .padding(.top, 8)

                Spacer()

                // MARK: Middle Left & Right Controls
                HStack(alignment: .bottom) {
                    VStack(spacing: 9) {
                        Button {
                            engineOn.toggle()
                        } label: {
                            Text(engineOn ? "ON" : "OFF")
                                .font(.caption.monospaced().bold())
                                .frame(width: 48, height: 32)
                                .background(engineOn ? BlueprintTheme.okGreen : BlueprintTheme.cpRed)
                                .foregroundStyle(.black)
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                        }

                        VerticalThrottleSlider(value: $throttle)
                            .frame(width: 42, height: 145)

                        Text("\(Int(throttle * 100))%")
                            .font(.caption2.monospaced().bold())
                            .padding(.horizontal, 6).padding(.vertical, 3)
                            .background(BlueprintTheme.panel.opacity(0.9))
                            .clipShape(Capsule())

                        if let sim = simulator {
                            Text(String(format: "Fuel %.0f%%", fuelPercent(sim) * 100))
                                .font(.system(size: 9, weight: .bold, design: .monospaced))
                                .foregroundStyle(BlueprintTheme.accentCyan)
                        }

                        Button(action: onStage) {
                            Label("Stage", systemImage: "arrow.up.and.down.circle.fill")
                                .font(.caption2.bold())
                                .padding(.horizontal, 8).padding(.vertical, 8)
                                .background((simulator?.canStage ?? false) ? BlueprintTheme.accentCyan : BlueprintTheme.panel.opacity(0.6))
                                .foregroundStyle((simulator?.canStage ?? false) ? .black : BlueprintTheme.textSecondary)
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                        }
                        .disabled(!(simulator?.canStage ?? false))
                    }

                    Spacer()

                    VStack(alignment: .trailing, spacing: 7) {
                        if let sim = simulator, sim.hasRCS {
                            Button {
                                rcsOn.toggle()
                            } label: {
                                Text("RCS")
                                    .font(.caption.monospaced().bold())
                                    .padding(.horizontal, 12).padding(.vertical, 7)
                                    .background(rcsOn ? BlueprintTheme.comYellow : BlueprintTheme.panel.opacity(0.9))
                                    .foregroundStyle(rcsOn ? .black : BlueprintTheme.textPrimary)
                                    .clipShape(RoundedRectangle(cornerRadius: 8))
                            }
                        }

                        if isLaunched {
                            Button(action: onToggleAutopilot) {
                                Text(autopilotEnabled ? "AUTO ON" : "AUTO")
                                    .font(.caption2.monospaced().bold())
                                    .padding(.horizontal, 10).padding(.vertical, 7)
                                    .background(autopilotEnabled ? BlueprintTheme.okGreen : BlueprintTheme.panel.opacity(0.9))
                                    .foregroundStyle(autopilotEnabled ? .black : BlueprintTheme.textPrimary)
                                    .clipShape(RoundedRectangle(cornerRadius: 8))
                            }
                        }

                        if let sim = simulator, sim.hasFairing {
                            quickActionButton("Fairing", icon: "chevron.left.forwardslash.chevron.right", color: .cyan, action: onJettisonFairing)
                        }
                        if let sim = simulator, sim.canDeployChute {
                            quickActionButton("Chute", icon: "umbrella.fill", color: .orange, action: onDeployChute)
                        }
                        if let sim = simulator, sim.hasLandingLegs {
                            quickActionButton(sim.legsDeployed ? "Legs In" : "Legs Out", icon: "arrow.down.to.line", color: .mint, action: onToggleLegs)
                        }
                        if let sim = simulator, sim.hasSolarPanels {
                            quickActionButton(sim.solarDeployed ? "Solar In" : "Solar Out", icon: "sun.max.fill", color: .yellow, action: onToggleSolar)
                        }
                        if isLaunched, let sim = simulator, sim.currentOrbit.isStableOrbit || sim.dockedTargetName != nil {
                            quickActionButton("Finish Orbit", icon: "checkmark.seal.fill", color: BlueprintTheme.okGreen, action: onCompleteOrbit)
                        } else if isLaunched, let sim = simulator, !sim.hasPassedApogee {
                            quickActionButton("Skip Ap", icon: "forward.end.fill", color: .gray, action: onSkipApogee)
                        }
                        if isLaunched {
                            quickActionButton("Recover / Graph", icon: "chart.xyaxis.line", color: BlueprintTheme.okGreen, action: onRecoverAndReport)
                        }
                    }
                }
                .padding(.horizontal, 12)
                .padding(.bottom, 10)

                // MARK: Bottom Controls
                if !isLaunched {
                    HStack(spacing: 12) {
                        Button(action: onStaticFire) {
                            Label("Static Fire", systemImage: "waveform.path.ecg")
                                .font(.subheadline.bold()).frame(maxWidth: .infinity).padding(.vertical, 8)
                        }
                        .buttonStyle(.bordered).tint(BlueprintTheme.comYellow)

                        Button(action: onLaunch) {
                            Label("LAUNCH", systemImage: "flame.fill")
                                .font(.subheadline.bold()).frame(maxWidth: .infinity).padding(.vertical, 8)
                        }
                        .buttonStyle(.borderedProminent).tint(BlueprintTheme.okGreen).foregroundStyle(.black)
                    }
                    .padding(.horizontal, 14).padding(.bottom, 12)
                } else if rcsOn {
                    HStack(spacing: 10) {
                        steerHoldButton(icon: "rotate.left", label: "CCW", dir: -1, wide: false)
                        VStack(spacing: 6) {
                            rcsPadButton(icon: "arrow.up") { onRCSTranslate(0, $0 ? 1 : 0) }
                            HStack(spacing: 6) {
                                rcsPadButton(icon: "arrow.left") { onRCSTranslate($0 ? -1 : 0, 0) }
                                rcsPadButton(icon: "arrow.down") { onRCSTranslate(0, $0 ? -1 : 0) }
                                rcsPadButton(icon: "arrow.right") { onRCSTranslate($0 ? 1 : 0, 0) }
                            }
                        }
                        steerHoldButton(icon: "rotate.right", label: "CW", dir: 1, wide: false)
                    }
                    .padding(.bottom, 10)
                } else {
                    HStack(spacing: 12) {
                        steerHoldButton(icon: "arrow.counterclockwise", label: "LEFT", dir: -1, wide: true)
                        if let sim = simulator {
                            let gimbalDeg = sim.currentGimbalAngle * 180.0 / .pi
                            Text(abs(gimbalDeg) > 0.1 ? String(format: "TVC %+.1f°", gimbalDeg) : (steeringHeldDir < 0 ? "◀ L" : (steeringHeldDir > 0 ? "R ▶" : "SAS")))
                                .font(.caption2.monospaced().bold())
                                .foregroundStyle(steeringHeldDir != 0 ? BlueprintTheme.comYellow : BlueprintTheme.textSecondary)
                                .padding(.horizontal, 10).padding(.vertical, 6)
                                .background(BlueprintTheme.panel.opacity(0.85))
                                .clipShape(Capsule())
                        }
                        steerHoldButton(icon: "arrow.clockwise", label: "RIGHT", dir: 1, wide: true)
                    }
                    .padding(.horizontal, 20).padding(.bottom, 12)
                }
            }
        }
    }

    private func quickActionButton(_ title: String, icon: String, color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Label(title, systemImage: icon)
                .font(.caption2.bold())
                .padding(.horizontal, 10).padding(.vertical, 7)
                .background(color.opacity(0.88))
                .foregroundStyle(.black)
                .clipShape(RoundedRectangle(cornerRadius: 8))
        }
    }

    private func steerHoldButton(icon: String, label: String, dir: Double, wide: Bool) -> some View {
        let active = steeringHeldDir == dir
        return HStack(spacing: 4) {
            Image(systemName: icon)
            Text(label).font(.caption2.bold())
        }
        .frame(width: wide ? 104 : 58, height: 44)
        .background(active ? BlueprintTheme.comYellow : BlueprintTheme.panel.opacity(0.92))
        .foregroundStyle(active ? .black : BlueprintTheme.textPrimary)
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(active ? BlueprintTheme.comYellow : BlueprintTheme.panelBorder, lineWidth: active ? 2 : 1))
        .clipShape(RoundedRectangle(cornerRadius: 10))
        .onTapGesture { onRotateTap(dir) }
        .gesture(
            DragGesture(minimumDistance: 0)
                .onChanged { _ in
                    if steeringHeldDir != dir {
                        steeringHeldDir = dir
                        onRotateChanged(dir)
                    }
                }
                .onEnded { _ in
                    steeringHeldDir = 0
                    onRotateChanged(0)
                }
        )
    }

    private func rcsPadButton(icon: String, onChanged: @escaping (Bool) -> Void) -> some View {
        Image(systemName: icon)
            .frame(width: 48, height: 40)
            .background(BlueprintTheme.panel.opacity(0.92))
            .foregroundStyle(BlueprintTheme.textPrimary)
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(BlueprintTheme.panelBorder, lineWidth: 1))
            .clipShape(RoundedRectangle(cornerRadius: 10))
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { _ in onChanged(true) }
                    .onEnded { _ in onChanged(false) }
            )
    }

    private func fuelPercent(_ sim: OrbitalSimulator) -> Double {
        guard sim.activeStageIndex < sim.initialStats.stages.count else { return 0 }
        let maxF = sim.initialStats.stages[sim.activeStageIndex].fuelMass
        return maxF > 0 ? sim.activeStageFuelRemaining / maxF : 0
    }

    private func formatDist(_ m: Double) -> String {
        if m >= 1_000_000 { return String(format: "%.2f Mm", m / 1_000_000) }
        if m >= 1_000 { return String(format: "%.2f km", m / 1_000) }
        return String(format: "%.0f m", m)
    }

    private func formatWarp(_ w: Double) -> String {
        if w < 1 { return String(format: "%.2gx", w) }
        if w >= 1000 { return "\(Int(w / 1000))kx" }
        return "\(Int(w))x"
    }
}

private struct VerticalThrottleSlider: View {
    @Binding var value: Double
    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .bottom) {
                RoundedRectangle(cornerRadius: 10)
                    .fill(BlueprintTheme.panel.opacity(0.9))
                    .overlay(RoundedRectangle(cornerRadius: 10).stroke(BlueprintTheme.panelBorder, lineWidth: 1))
                RoundedRectangle(cornerRadius: 8)
                    .fill(LinearGradient(colors: [.orange, .yellow], startPoint: .bottom, endPoint: .top))
                    .frame(height: max(6, geo.size.height * CGFloat(value)))
                    .padding(3)
            }
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { g in
                        let norm = 1.0 - Double(g.location.y / max(1, geo.size.height))
                        value = max(0, min(1, norm))
                    }
            )
        }
    }
}
