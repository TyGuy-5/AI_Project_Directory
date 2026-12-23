import SwiftUI
import Combine
import SpriteKit
import Charts
import SwiftData
import RocketCore

struct PadView: View {
    @Environment(AppState.self) private var appState
    @Environment(\.modelContext) private var modelContext

    @State private var scene: FlightScene = {
        let s = FlightScene(size: CGSize(width: 800, height: 1200))
        s.scaleMode = .resizeFill
        return s
    }()

    @State private var simulator: RocketSimulator?
    @State private var isLaunched = false
    @State private var isPaused = false
    @State private var isMapView = false
    @State private var mapZoom: CGFloat = 1.0
    @State private var timeWarp: Double = 1.0
    @State private var throttle: Double = 1.0
    @State private var steering: Double = 0.0
    @State private var autopilotConfig = AutopilotConfig()
    @State private var flightSeed: UInt64 = UInt64.random(in: 1...999_999)
    @State private var showConditionsSheet = false
    @State private var staticFireSamples: [StaticFireSample] = []
    @State private var showStaticFireSheet = false
    @State private var accumulator: Double = 0
    @State private var lastTick: Date = Date()
    @State private var announcedEventCount: Int = 0

    // 60 FPS driver running exact 1/120 s RocketCore physics substeps
    private let frameTimer = Timer.publish(every: 1.0 / 60.0, on: .main, in: .common).autoconnect()

    var body: some View {
        ZStack {
            SpriteView(scene: scene, isPaused: !isLaunched || isPaused)
                .ignoresSafeArea(edges: .top)

            HUDView(
                simulator: simulator,
                isLaunched: isLaunched,
                isPaused: isPaused,
                isMapView: isMapView,
                timeWarp: timeWarp,
                throttle: throttle,
                steering: steering,
                criticalWarningCount: appState.currentStats.warnings.filter { $0.severity == .critical }.count,
                environment: appState.environment,
                onLaunch: startLaunch,
                onStaticFire: runStaticFire,
                onMECO: triggerMECO,
                onStage: triggerStaging,
                onDeployChute: triggerChute,
                onToggleLegs: toggleLegs,
                onToggleSolar: toggleSolar,
                onTogglePause: { isPaused.toggle() },
                onToggleMapView: toggleMapView,
                onZoomMap: zoomMap,
                onChangeTimeWarp: { timeWarp = $0 },
                onChangeThrottle: { newVal in
                    throttle = newVal
                    simulator?.setThrottle(newVal)
                },
                onChangeSteering: { newVal in
                    if abs(newVal) > 0.05 && autopilotConfig.enabled {
                        autopilotConfig.enabled = false
                    }
                    steering = newVal
                    simulator?.setSteering(newVal)
                },
                onToggleRCS: toggleRCS,
                onCycleSAS: setSASMode,
                onSkipToApogee: skipToApogee,
                onSkipToLanding: skipToLanding,
                onCompleteOrbit: completeOrbit,
                autopilotEnabled: autopilotConfig.enabled,
                onToggleAutopilot: { autopilotConfig.enabled.toggle() },
                onRestart: resetPad,
                onOpenConditions: { showConditionsSheet = true }
            )
        }
        .onAppear {
            if !isLaunched {
                preparePadSnapshot()
            }
        }
        .onChange(of: appState.activeDesign) { _, _ in
            if !isLaunched {
                preparePadSnapshot()
            }
        }
        .onChange(of: appState.environment) { _, _ in
            if !isLaunched {
                preparePadSnapshot()
            }
        }
        .onReceive(frameTimer) { now in
            stepSimulationFrame(now: now)
        }
        .sheet(isPresented: $showConditionsSheet) {
            environmentConditionsSheet
        }
        .sheet(isPresented: $showStaticFireSheet) {
            staticFireSheet
        }
    }

    private func preparePadSnapshot() {
        let snapshot = appState.activeDesign
        let sim = RocketSimulator(
            design: snapshot,
            environment: appState.environment,
            seed: flightSeed,
            catalog: appState.catalog,
            mission: appState.activeMission
        )
        simulator = sim
        announcedEventCount = sim.events.count
        scene.configure(
            design: snapshot,
            environment: appState.environment,
            catalog: appState.catalog,
            ghostRecord: appState.latestFlight
        )
        scene.setMapView(isMapView, zoom: mapZoom)
        scene.render(simulator: sim)
    }

    private func startLaunch() {
        flightSeed = UInt64.random(in: 1...999_999)
        preparePadSnapshot()
        throttle = 1.0
        steering = 0.0
        simulator?.setThrottle(1.0)
        simulator?.setSteering(0.0)
        isLaunched = true
        isPaused = false
        timeWarp = 1.0
        accumulator = 0
        lastTick = Date()
        HapticsManager.ignition()
        if let firstEvent = simulator?.events.last {
            AccessibilityNotification.Announcement(
                AccessibilityFormatter.flightStatusAnnouncement(event: firstEvent)
            ).post()
        }
    }

    private func resetPad() {
        isLaunched = false
        isPaused = false
        isMapView = false
        timeWarp = 1.0
        throttle = 1.0
        steering = 0.0
        preparePadSnapshot()
    }

    private func stepSimulationFrame(now: Date) {
        guard isLaunched, !isPaused, let sim = simulator, !sim.isFinished else {
            lastTick = now
            return
        }

        let dtFrame = min(0.05, now.timeIntervalSince(lastTick))
        lastTick = now

        // SFS-style automatic warp safety cap when under thrust or significant dynamic pressure
        let engineBurning = sim.telemetry.last?.engineBurning ?? false
        let effectiveWarp = (engineBurning || sim.currentDynamicPressure > 50.0) ? min(10.0, timeWarp) : timeWarp
        accumulator += dtFrame * effectiveWarp

        let fixedDt = RocketSimulator.fixedDeltaTime
        var steps = 0
        let maxStepsPerFrame = effectiveWarp > 10.0 ? 240 : 48
        while accumulator >= fixedDt && steps < maxStepsPerFrame && !sim.isFinished {
            if autopilotConfig.enabled {
                GuidanceComputer.stepAutopilot(sim: sim, config: autopilotConfig)
            }
            sim.step()
            accumulator -= fixedDt
            steps += 1
        }

        scene.render(simulator: sim)
        announceLatestFlightEventIfNeeded(for: sim)

        if sim.isFinished {
            finalizeFlight(sim)
        }
    }

    private func announceLatestFlightEventIfNeeded(for sim: RocketSimulator) {
        guard sim.events.count > announcedEventCount, let lastEvent = sim.events.last else { return }
        announcedEventCount = sim.events.count
        AccessibilityNotification.Announcement(
            AccessibilityFormatter.flightStatusAnnouncement(event: lastEvent)
        ).post()
    }

    private func toggleMapView() {
        isMapView.toggle()
        scene.setMapView(isMapView, zoom: mapZoom)
        if let sim = simulator {
            scene.render(simulator: sim)
        }
        HapticsManager.partSnap()
    }

    private func zoomMap(_ factor: CGFloat) {
        mapZoom = max(0.35, min(6.0, mapZoom * factor))
        scene.setMapView(isMapView, zoom: mapZoom)
        if let sim = simulator {
            scene.render(simulator: sim)
        }
    }

    private func toggleRCS() {
        simulator?.toggleRCS()
        HapticsManager.partSnap()
    }

    private func setSASMode(_ mode: SASMode) {
        simulator?.setSASMode(mode)
        HapticsManager.partSnap()
    }

    private func toggleLegs() {
        guard let sim = simulator else { return }
        sim.toggleLandingLegs()
        announceLatestFlightEventIfNeeded(for: sim)
        HapticsManager.partSnap()
    }

    private func toggleSolar() {
        guard let sim = simulator else { return }
        sim.toggleSolarPanels()
        announceLatestFlightEventIfNeeded(for: sim)
        HapticsManager.partSnap()
    }

    private func triggerMECO() {
        guard let sim = simulator else { return }
        sim.manualEngineCutoff()
        announceLatestFlightEventIfNeeded(for: sim)
        HapticsManager.partSnap()
    }

    private func triggerStaging() {
        guard let sim = simulator else { return }
        if sim.triggerStageSeparation() {
            HapticsManager.stageSeparation()
        } else {
            HapticsManager.warning()
        }
        announceLatestFlightEventIfNeeded(for: sim)
    }

    private func triggerChute() {
        guard let sim = simulator else { return }
        if sim.deployParachute() {
            HapticsManager.chuteDeploy()
        } else {
            HapticsManager.crash()
        }
        announceLatestFlightEventIfNeeded(for: sim)
    }

    private func skipToApogee() {
        guard let sim = simulator else { return }
        sim.skipToApogee()
        scene.render(simulator: sim)
        announceLatestFlightEventIfNeeded(for: sim)
        if sim.isFinished { finalizeFlight(sim) }
    }

    private func skipToLanding() {
        guard let sim = simulator else { return }
        sim.skipToLanding()
        scene.render(simulator: sim)
        announceLatestFlightEventIfNeeded(for: sim)
        if sim.isFinished { finalizeFlight(sim) }
    }

    private func completeOrbit() {
        guard let sim = simulator else { return }
        sim.completeFlightInOrbit()
        scene.render(simulator: sim)
        announceLatestFlightEventIfNeeded(for: sim)
        if sim.isFinished { finalizeFlight(sim) }
    }

    private func finalizeFlight(_ sim: RocketSimulator) {
        isLaunched = false
        steering = 0.0
        if sim.outcome == .landedSafely {
            HapticsManager.success()
        } else {
            HapticsManager.crash()
        }
        let record = sim.buildFlightRecord()
        appState.recordCompletedFlight(record, context: modelContext)
    }

    private func runStaticFire() {
        staticFireSamples = RocketSimulator.runStaticFire(design: appState.activeDesign, catalog: appState.catalog)
        HapticsManager.ignition()
        showStaticFireSheet = true
    }

    private var environmentConditionsSheet: some View {
        @Bindable var state = appState
        let isMissionLocked = appState.activeMission != nil

        return NavigationStack {
            Form {
                Section("Flight Physics") {
                    Toggle("Orbital Mode (Curved Planet)", isOn: $state.environment.orbitalMode)
                    Text("Scales planets to SFS proportions (Earth R=315 km, Moon R=100 km, Mars R=200 km) so you can steer into orbit.")
                        .font(.caption2)
                        .foregroundStyle(BlueprintTheme.textSecondary)
                }
                .disabled(isMissionLocked)

                Section("Celestial Body") {
                    Picker("Gravity", selection: $state.environment.body) {
                        ForEach(CelestialBody.allCases) { body in
                            Text("\(body.displayName) (\(String(format: "%.2f", body.gravity)) m/s²)").tag(body)
                        }
                    }
                    .disabled(isMissionLocked)
                }

                Section("Atmosphere & Wind") {
                    VStack(alignment: .leading) {
                        Text(String(format: "Crosswind: %+.1f m/s", state.environment.windSpeed))
                            .font(.caption.monospaced())
                        Slider(value: $state.environment.windSpeed, in: -20...20, step: 0.5)
                    }
                    VStack(alignment: .leading) {
                        Text(String(format: "Air Density: %.0f%%", state.environment.airDensityMultiplier * 100))
                            .font(.caption.monospaced())
                        Slider(value: $state.environment.airDensityMultiplier, in: 0...2.0, step: 0.1)
                    }
                }
                .disabled(isMissionLocked)

                Section("Reliability") {
                    Toggle("Random Part Failures (Seeded)", isOn: $state.environment.randomFailuresEnabled)
                    Text("Seed #\(flightSeed) — identical seed reproduces exact failures.")
                        .font(.caption2.monospaced())
                        .foregroundStyle(BlueprintTheme.textSecondary)
                }
                .disabled(isMissionLocked)
            }
            .navigationTitle("Launch Conditions")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Done") { showConditionsSheet = false }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private var staticFireSheet: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 14) {
                if staticFireSamples.isEmpty {
                    Text("No Stage 1 engine or fuel found for static fire.")
                        .foregroundStyle(BlueprintTheme.cpRed)
                } else {
                    Text("Hold-Down Thrust Curve (Stage 1)")
                        .font(.headline)
                    Chart(staticFireSamples, id: \.time) { sample in
                        AreaMark(
                            x: .value("Time (s)", sample.time),
                            y: .value("Thrust (kN)", sample.thrust / 1000.0)
                        )
                        .foregroundStyle(BlueprintTheme.comYellow.opacity(0.28))

                        LineMark(
                            x: .value("Time (s)", sample.time),
                            y: .value("Thrust (kN)", sample.thrust / 1000.0)
                        )
                        .foregroundStyle(BlueprintTheme.comYellow)
                    }
                    .frame(height: 220)
                    .chartXAxisLabel("Time (s)")
                    .chartYAxisLabel("Thrust (kN)")

                    let peakKN = (staticFireSamples.map(\.thrust).max() ?? 0) / 1000.0
                    Text(String(format: "Peak Thrust: %.1f kN • Launch TWR: %.2f", peakKN, appState.currentStats.launchTWR))
                        .font(.caption.monospaced().bold())
                        .foregroundStyle(BlueprintTheme.accentCyan)
                }
                Spacer()
            }
            .padding()
            .background(BlueprintTheme.background)
            .navigationTitle("Static Engine Test")
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button("Close") { showStaticFireSheet = false }
                }
            }
        }
        .presentationDetents([.medium])
    }
}
