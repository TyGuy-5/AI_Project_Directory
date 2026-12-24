import SwiftUI
import RocketCore

struct HUDView: View {
    let simulator: OrbitalSimulator?
    let isLaunched: Bool
    let isPaused: Bool
    @Binding var isMapView: Bool
    @Binding var throttle: Double
    @Binding var engineOn: Bool
    @Binding var rcsOn: Bool
    let sasMode: SASMode
    let autopilotEnabled: Bool
    let timeWarp: Double
    let isRailWarp: Bool
    let isMuted: Bool
    let onToggleMute: () -> Void
    let onSelectTargetBody: (CelestialBodyID?) -> Void
    let onSelectStationTarget: () -> Void
    let onResetTimeWarp: () -> Void
    let onRotateTap: (Double) -> Void
    let onRotateChanged: (Double) -> Void
    let onRCSTranslate: (Double, Double) -> Void
    let onRoverDrive: (Double) -> Void
    let onCycleSAS: () -> Void
    let onToggleAutopilot: () -> Void
    let onTogglePause: () -> Void
    let onRevertPad: () -> Void
    let onMECO: () -> Void
    let onMaxThrottle: () -> Void
    let onLaunch: () -> Void
    let onStaticFire: () -> Void
    let onStage: () -> Void
    let onDeployChute: () -> Void
    let onToggleLegs: () -> Void
    let onToggleSolar: () -> Void
    let onJettisonFairing: () -> Void
    let onTimeWarpDown: () -> Void
    let onTimeWarpUp: () -> Void
    let onZoomOut: () -> Void
    let onZoomIn: () -> Void
    let onResetZoom: () -> Void
    let onSkipApogee: () -> Void
    let onCompleteOrbit: () -> Void
    let onRecoverAndReport: () -> Void
    let onOpenMenu: () -> Void

    @State private var steeringHeldDir: Double = 0

    var body: some View {
        VStack(spacing: 0) {
            // MARK: Top Row (Compact, Zero Clutter, Clear of Rocket)
            HStack(alignment: .top, spacing: 6) {
                // Top-Left: Map toggle + Angle + Telemetry
                VStack(alignment: .leading, spacing: 5) {
                    HStack(spacing: 5) {
                        Button { isMapView.toggle() } label: {
                            Label(isMapView ? "Rocket" : "Map", systemImage: isMapView ? "airplane" : "globe")
                                .font(.system(size: 11, weight: .bold))
                                .padding(.horizontal, 9).padding(.vertical, 6)
                                .background(isMapView ? BlueprintTheme.accentCyan : BlueprintTheme.panel.opacity(0.92))
                                .foregroundStyle(isMapView ? .black : BlueprintTheme.textPrimary)
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                        }

                        if isLaunched, let sim = simulator {
                            Text(String(format: "%.0f° / %.0f°", sim.pitchFromVerticalDeg, sim.recommendedGravityTurnDeg))
                                .font(.system(size: 10, weight: .bold, design: .monospaced))
                                .padding(.horizontal, 7).padding(.vertical, 6)
                                .background(BlueprintTheme.panel.opacity(0.88))
                                .foregroundStyle(abs(sim.pitchFromVerticalDeg - sim.recommendedGravityTurnDeg) < 12 ? BlueprintTheme.okGreen : BlueprintTheme.comYellow)
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                        }
                    }

                    if let sim = simulator {
                        VStack(alignment: .leading, spacing: 1.5) {
                            Text("\(sim.currentBody.name) • \(formatDist(sim.altitude))")
                            Text(String(format: "V: %.1f m/s", sim.speed))
                            if sim.currentOrbit.apoapsisAltitude > 1000 {
                                Text(String(format: "Ap %.1f • Pe %.1f km", sim.currentOrbit.apoapsisAltitude / 1000, sim.currentOrbit.periapsisAltitude / 1000))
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
                        .font(.system(size: 10, weight: .bold, design: .monospaced))
                        .padding(.horizontal, 8).padding(.vertical, 6)
                        .background(BlueprintTheme.panel.opacity(0.85))
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                    }
                }

                Spacer(minLength: 4)

                if isLaunched, let sim = simulator, !isMapView {
                    NavIndicatorView(simulator: sim)
                }

                Spacer(minLength: 4)

                // Top-Right: Warp + Utility Buttons (Pause, Revert, Zoom -/+/Fit, Menu)
                VStack(alignment: .trailing, spacing: 5) {
                    if isLaunched {
                        HStack(spacing: 3) {
                            iconBtn("backward.fill", size: 28, action: onTimeWarpDown)
                            Text(formatWarp(timeWarp) + (isRailWarp ? " R" : ""))
                                .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                                .frame(minWidth: 42, minHeight: 28)
                                .background(isRailWarp ? BlueprintTheme.accentCyan.opacity(0.28) : BlueprintTheme.panel.opacity(0.92))
                                .foregroundStyle(isRailWarp ? BlueprintTheme.accentCyan : BlueprintTheme.textPrimary)
                                .clipShape(RoundedRectangle(cornerRadius: 7))
                            iconBtn("forward.fill", size: 28, action: onTimeWarpUp)
                        }
                    }

                    HStack(spacing: 4) {
                        if isLaunched {
                            iconBtn(isPaused ? "play.fill" : "pause.fill", size: 28, tint: isPaused ? BlueprintTheme.okGreen : nil, action: onTogglePause)
                            iconBtn("arrow.counterclockwise", size: 28, action: onRevertPad)
                        }
                        iconBtn("minus.magnifyingglass", size: 28, action: onZoomOut)
                        iconBtn("plus.magnifyingglass", size: 28, action: onZoomIn)
                        iconBtn("scope", size: 28, action: onResetZoom)
                        iconBtn(isMuted ? "speaker.slash.fill" : "speaker.wave.2.fill", size: 28, tint: isMuted ? .gray : nil, action: onToggleMute)
                        iconBtn("line.3.horizontal", size: 28, action: onOpenMenu)
                    }

                    if let sim = simulator, let target = sim.worldVessels.first(where: { $0.id == sim.targetVesselId && $0.bodyId == sim.bodyId }), isLaunched || isMapView {
                        let dist = hypot(sim.px - target.px, sim.py - target.py)
                        let relV = hypot(sim.vx - target.vx, sim.vy - target.vy)
                        VStack(alignment: .trailing, spacing: 1) {
                            Text("TGT: \(target.name)").foregroundStyle(BlueprintTheme.comYellow).lineLimit(1)
                            Text("\(formatDist(dist)) • \(String(format: "%.1f", relV)) m/s")
                        }
                        .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                        .padding(.horizontal, 7).padding(.vertical, 4)
                        .background(BlueprintTheme.panel.opacity(0.88))
                        .clipShape(RoundedRectangle(cornerRadius: 7))
                    }

                    if let sim = simulator, let plan = sim.activeTransferPlan(), isMapView {
                        VStack(alignment: .trailing, spacing: 1) {
                            Text(plan.isInWindow ? "WINDOW OPEN" : "TGT: \(plan.targetName.uppercased())")
                                .foregroundStyle(plan.isInWindow ? BlueprintTheme.okGreen : .orange)
                            Text(String(format: "Δv₁ %.0f • Δv₂ %.0f m/s", abs(plan.burn1DeltaV), abs(plan.burn2DeltaV)))
                        }
                        .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                        .padding(.horizontal, 7).padding(.vertical, 4)
                        .background(BlueprintTheme.panel.opacity(0.9))
                        .clipShape(RoundedRectangle(cornerRadius: 7))
                    }
                }
            }
            .padding(.horizontal, 10)
            .padding(.top, 8)

            Spacer()

            if isMapView {
                mapQuickBar
                    .padding(.bottom, 6)
            }

            // MARK: Mid-Flight Controls (HIDDEN Pre-Launch so Pad & Rocket stay crystal clear!)
            if isLaunched {
                HStack(alignment: .bottom) {
                    // Left Side: Compact Throttle Column + MAX/MECO + Stage with live fuel bar
                    VStack(spacing: 6) {
                        HStack(spacing: 4) {
                            Button("MAX") { onMaxThrottle() }
                                .font(.system(size: 9, weight: .bold, design: .monospaced))
                                .frame(width: 34, height: 24)
                                .background(BlueprintTheme.panel.opacity(0.9))
                                .foregroundStyle(BlueprintTheme.comYellow)
                                .clipShape(RoundedRectangle(cornerRadius: 6))

                            Button("CUT") { onMECO() }
                                .font(.system(size: 9, weight: .bold, design: .monospaced))
                                .frame(width: 34, height: 24)
                                .background(BlueprintTheme.panel.opacity(0.9))
                                .foregroundStyle(BlueprintTheme.cpRed)
                                .clipShape(RoundedRectangle(cornerRadius: 6))
                        }

                        Button {
                            engineOn.toggle()
                        } label: {
                            Text(engineOn ? "ENG ON" : "ENG OFF")
                                .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                                .frame(width: 72, height: 26)
                                .background(engineOn ? BlueprintTheme.okGreen : BlueprintTheme.cpRed)
                                .foregroundStyle(.black)
                                .clipShape(RoundedRectangle(cornerRadius: 7))
                        }

                        VerticalThrottleSlider(value: $throttle)
                            .frame(width: 34, height: 112)

                        Text("\(Int(throttle * 100))%")
                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                            .padding(.horizontal, 6).padding(.vertical, 2)
                            .background(BlueprintTheme.panel.opacity(0.9))
                            .clipShape(Capsule())

                        if let sim = simulator {
                            let fuel = sim.activeStageFuelFraction
                            Button(action: onStage) {
                                VStack(spacing: 2) {
                                    Text("STAGE \(sim.activeStageIndex + 1)")
                                        .font(.system(size: 9, weight: .bold, design: .monospaced))
                                    ZStack(alignment: .leading) {
                                        Capsule().fill(Color.black.opacity(0.4)).frame(width: 58, height: 4)
                                        Capsule().fill(fuel > 0.2 ? BlueprintTheme.okGreen : BlueprintTheme.cpRed).frame(width: 58 * fuel, height: 4)
                                    }
                                }
                                .padding(.horizontal, 7).padding(.vertical, 6)
                                .background(sim.canStage ? BlueprintTheme.accentCyan : BlueprintTheme.panel.opacity(0.75))
                                .foregroundStyle(sim.canStage ? .black : BlueprintTheme.textSecondary)
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                            }
                            .disabled(!sim.canStage)
                        }
                    }

                    Spacer()

                    // Right Side: Compact 2-Column Action Grid (never towers into top/bottom!)
                    VStack(alignment: .trailing, spacing: 5) {
                        HStack(spacing: 5) {
                            if let sim = simulator, sim.hasRCS {
                                chipToggle("RCS", active: rcsOn, activeColor: BlueprintTheme.comYellow) { rcsOn.toggle() }
                            }
                            chipToggle("SAS:\(sasMode.shortLabel)", active: sasMode != .off, activeColor: BlueprintTheme.accentCyan, action: onCycleSAS)
                            chipToggle(autopilotEnabled ? "AUTO ON" : "AUTO", active: autopilotEnabled, activeColor: BlueprintTheme.okGreen, action: onToggleAutopilot)
                        }

                        if let sim = simulator {
                            LazyVGrid(columns: [GridItem(.fixed(68), spacing: 5), GridItem(.fixed(68), spacing: 5)], alignment: .trailing, spacing: 5) {
                                if sim.hasFairing {
                                    compactAction("Fairing", icon: "chevron.left.forwardslash.chevron.right", color: .cyan, action: onJettisonFairing)
                                }
                                if sim.canDeployChute {
                                    compactAction("Chute", icon: "umbrella.fill", color: .orange, action: onDeployChute)
                                }
                                if sim.hasLandingLegs {
                                    compactAction(sim.legsDeployed ? "Legs In" : "Legs", icon: "arrow.down.to.line", color: .mint, action: onToggleLegs)
                                }
                                if sim.hasSolarPanels {
                                    compactAction(sim.solarDeployed ? "Solar In" : "Solar", icon: "sun.max.fill", color: .yellow, action: onToggleSolar)
                                }
                            }
                        }

                        HStack(spacing: 5) {
                            if let sim = simulator, sim.currentOrbit.isStableOrbit || sim.dockedTargetName != nil {
                                compactAction("Finish Orbit", icon: "checkmark.seal.fill", color: BlueprintTheme.okGreen, action: onCompleteOrbit)
                            } else if let sim = simulator, !sim.hasPassedApogee {
                                compactAction("Skip Ap", icon: "forward.end.fill", color: .gray, action: onSkipApogee)
                            }
                            compactAction("Report", icon: "chart.xyaxis.line", color: BlueprintTheme.okGreen, action: onRecoverAndReport)
                        }
                    }
                }
                .padding(.horizontal, 10)
                .padding(.bottom, 8)
            }

            // MARK: Bottom Bar (Clean Pre-Launch OR Steering / 3x2 RCS / Rover Drive)
            if !isLaunched {
                VStack(spacing: 6) {
                    if let sim = simulator {
                        Text(String(format: "%@ • Mass %.1f t • TWR %.2f • Δv %d m/s", sim.currentBody.name, sim.initialStats.wetMass / 1000.0, sim.initialStats.launchTWR, Int(sim.initialStats.totalDeltaV)))
                            .font(.system(size: 10, weight: .bold, design: .monospaced))
                            .foregroundStyle(BlueprintTheme.textSecondary)
                            .padding(.horizontal, 10).padding(.vertical, 4)
                            .background(BlueprintTheme.panel.opacity(0.86))
                            .clipShape(Capsule())
                    }
                    HStack(spacing: 10) {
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
                    .padding(.horizontal, 14)
                }
                .padding(.bottom, 10)
            } else if rcsOn {
                HStack(spacing: 10) {
                    steerHoldButton(icon: "rotate.left", label: "CCW", dir: -1, wide: false)
                    VStack(spacing: 5) {
                        rcsPadButton(icon: "arrow.up") { onRCSTranslate(0, $0 ? 1 : 0) }
                        HStack(spacing: 5) {
                            rcsPadButton(icon: "arrow.left") { onRCSTranslate($0 ? -1 : 0, 0) }
                            rcsPadButton(icon: "arrow.down") { onRCSTranslate(0, $0 ? -1 : 0) }
                            rcsPadButton(icon: "arrow.right") { onRCSTranslate($0 ? 1 : 0, 0) }
                        }
                    }
                    steerHoldButton(icon: "rotate.right", label: "CW", dir: 1, wide: false)
                }
                .padding(.bottom, 10)
            } else if simulator?.canDriveRover == true {
                HStack(spacing: 16) {
                    rcsPadButton(icon: "backward.fill") { onRoverDrive($0 ? -1 : 0) }
                    Text("ROVER").font(.caption2.monospaced().bold()).foregroundStyle(BlueprintTheme.comYellow)
                    rcsPadButton(icon: "forward.fill") { onRoverDrive($0 ? 1 : 0) }
                }
                .padding(.bottom, 10)
            } else {
                HStack(spacing: 12) {
                    steerHoldButton(icon: "arrow.counterclockwise", label: "LEFT", dir: -1, wide: true)
                    if let sim = simulator {
                        let gimbalDeg = sim.currentGimbalAngle * 180.0 / .pi
                        Text(abs(gimbalDeg) > 0.1 ? String(format: "TVC %+.1f°", gimbalDeg) : (steeringHeldDir < 0 ? "◀ L" : (steeringHeldDir > 0 ? "R ▶" : sasMode.shortLabel)))
                            .font(.caption2.monospaced().bold())
                            .foregroundStyle(steeringHeldDir != 0 ? BlueprintTheme.comYellow : BlueprintTheme.textSecondary)
                            .padding(.horizontal, 10).padding(.vertical, 6)
                            .background(BlueprintTheme.panel.opacity(0.88))
                            .clipShape(Capsule())
                    }
                    steerHoldButton(icon: "arrow.clockwise", label: "RIGHT", dir: 1, wide: true)
                }
                .padding(.horizontal, 16)
                .padding(.bottom, 10)
            }
        }
    }

    private func iconBtn(_ symbol: String, size: CGFloat, tint: Color? = nil, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Image(systemName: symbol)
                .font(.system(size: 11.5, weight: .bold))
                .frame(width: size, height: size)
                .background((tint ?? BlueprintTheme.panel).opacity(0.92))
                .foregroundStyle(tint != nil ? .black : BlueprintTheme.textPrimary)
                .clipShape(RoundedRectangle(cornerRadius: 7))
        }
    }

    private func chipToggle(_ title: String, active: Bool, activeColor: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                .padding(.horizontal, 8).padding(.vertical, 6)
                .background(active ? activeColor : BlueprintTheme.panel.opacity(0.90))
                .foregroundStyle(active ? .black : BlueprintTheme.textPrimary)
                .clipShape(RoundedRectangle(cornerRadius: 7))
        }
    }

    private func compactAction(_ title: String, icon: String, color: Color, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 3) {
                Image(systemName: icon).font(.system(size: 9, weight: .bold))
                Text(title).font(.system(size: 9.5, weight: .bold)).lineLimit(1)
            }
            .padding(.horizontal, 7).padding(.vertical, 6)
            .background(color.opacity(0.9))
            .foregroundStyle(.black)
            .clipShape(RoundedRectangle(cornerRadius: 7))
        }
    }

    private func steerHoldButton(icon: String, label: String, dir: Double, wide: Bool) -> some View {
        let active = steeringHeldDir == dir
        return HStack(spacing: 4) {
            Image(systemName: icon)
            Text(label).font(.caption2.bold())
        }
        .frame(width: wide ? 98 : 54, height: 42)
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
            .frame(width: 44, height: 36)
            .background(BlueprintTheme.panel.opacity(0.92))
            .foregroundStyle(BlueprintTheme.textPrimary)
            .overlay(RoundedRectangle(cornerRadius: 9).stroke(BlueprintTheme.panelBorder, lineWidth: 1))
            .clipShape(RoundedRectangle(cornerRadius: 9))
            .gesture(
                DragGesture(minimumDistance: 0)
                    .onChanged { _ in onChanged(true) }
                    .onEnded { _ in onChanged(false) }
            )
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

    private var mapQuickBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 6) {
                chipToggle("Station", active: simulator?.targetVesselId != nil, activeColor: BlueprintTheme.comYellow, action: onSelectStationTarget)
                chipToggle("Moon", active: simulator?.targetBodyId == .moon, activeColor: .cyan) {
                    onSelectTargetBody(simulator?.targetBodyId == .moon ? nil : .moon)
                }
                chipToggle("Mars", active: simulator?.targetBodyId == .mars, activeColor: .orange) {
                    onSelectTargetBody(simulator?.targetBodyId == .mars ? nil : .mars)
                }
                if simulator?.targetBodyId != nil || simulator?.targetVesselId != nil {
                    chipToggle("Clear Tgt", active: false, activeColor: .gray) {
                        onSelectTargetBody(nil)
                    }
                }
                if isLaunched, let sim = simulator, !sim.hasPassedApogee {
                    compactAction("Warp → Ap", icon: "forward.end.fill", color: BlueprintTheme.accentCyan, action: onSkipApogee)
                }
                if isLaunched && timeWarp != 1.0 {
                    compactAction("1x", icon: "play.fill", color: .white, action: onResetTimeWarp)
                }
            }
            .padding(.horizontal, 10)
        }
    }
}

/// Compact SFS-style attitude & velocity vector dial (Rocket heading, Prograde, Retrograde, and V/S).
private struct NavIndicatorView: View {
    let simulator: OrbitalSimulator

    var body: some View {
        let r = max(1.0, hypot(simulator.px, simulator.py))
        let ux = simulator.px / r
        let uy = simulator.py / r
        let ex = uy
        let ey = -ux
        let vRad = simulator.vx * ux + simulator.vy * uy
        let vTan = simulator.vx * ex + simulator.vy * ey
        let speed = hypot(vRad, vTan)
        let localVert = atan2(simulator.px, simulator.py)
        let rocketPitchRad = simulator.angle - localVert
        let progradeRad = atan2(vTan, vRad)

        VStack(spacing: 2) {
            ZStack {
                Circle()
                    .fill(BlueprintTheme.panel.opacity(0.90))
                    .frame(width: 46, height: 46)
                    .overlay(Circle().stroke(BlueprintTheme.panelBorder, lineWidth: 1.2))

                // Horizon line
                Rectangle()
                    .fill(BlueprintTheme.textSecondary.opacity(0.35))
                    .frame(width: 38, height: 1)

                // Prograde & Retrograde markers when moving
                if speed > 3.0 {
                    Circle()
                        .stroke(BlueprintTheme.okGreen, lineWidth: 1.8)
                        .frame(width: 8, height: 8)
                        .offset(y: -15)
                        .rotationEffect(.radians(progradeRad))

                    Image(systemName: "xmark")
                        .font(.system(size: 7, weight: .black))
                        .foregroundStyle(BlueprintTheme.warnAmber)
                        .offset(y: -15)
                        .rotationEffect(.radians(progradeRad + .pi))
                }

                // Rocket heading needle
                Image(systemName: "location.north.fill")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(BlueprintTheme.accentCyan)
                    .rotationEffect(.radians(rocketPitchRad))
            }

            Text(String(format: "V/S %+.0f", vRad))
                .font(.system(size: 8.5, weight: .bold, design: .monospaced))
                .foregroundStyle(vRad >= 0 ? BlueprintTheme.okGreen : BlueprintTheme.warnAmber)
                .padding(.horizontal, 5)
                .padding(.vertical, 1.5)
                .background(BlueprintTheme.panel.opacity(0.88))
                .clipShape(Capsule())
        }
    }
}

private struct VerticalThrottleSlider: View {
    @Binding var value: Double
    var body: some View {
        GeometryReader { geo in
            ZStack(alignment: .bottom) {
                RoundedRectangle(cornerRadius: 8)
                    .fill(BlueprintTheme.panel.opacity(0.9))
                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(BlueprintTheme.panelBorder, lineWidth: 1))
                RoundedRectangle(cornerRadius: 6)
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
