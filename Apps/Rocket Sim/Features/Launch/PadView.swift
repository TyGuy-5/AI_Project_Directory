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

    @State private var simulator: OrbitalSimulator?
    @State private var isLaunched = false
    @State private var isPaused = false
    @State private var isMapView = false
    @State private var userZoom: CGFloat = 1.0
    @State private var mapZoom: CGFloat = 1.0
    @State private var mapPanOffset: CGPoint = .zero
    @State private var lastPinchFactor: CGFloat = 1.0
    @State private var lastPanTranslation: CGSize = .zero
    @State private var throttle: Double = 1.0
    @State private var engineOn: Bool = true
    @State private var rcsOn: Bool = false
    @State private var sasMode: SASMode = .off
    @State private var autopilotConfig = AutopilotConfig()
    @State private var timeWarpIndex: Int = 2 // 1.0x
    @State private var flightSeed: UInt64 = UInt64.random(in: 1...999_999)
    @State private var showMenuSheet = false
    @State private var staticFireSamples: [StaticFireSample] = []
    @State private var showStaticFireSheet = false
    @State private var accumulator: Double = 0
    @State private var lastTick: Date = Date()
    @State private var tapPulseTask: Task<Void, Never>?
    @State private var announcedEventCount: Int = 0
    @State private var isAudioMuted: Bool = FlightAudioEngine.shared.isMuted

    private let warpSteps: [Double] = [0.25, 0.5, 1, 2, 3, 5, 25, 100, 1_000, 10_000, 100_000]
    private let frameTimer = Timer.publish(every: 1.0 / 60.0, on: .main, in: .common).autoconnect()

    private var activeWarp: Double { warpSteps[timeWarpIndex] }
    private var usingRailWarp: Bool { (simulator?.canRailWarp ?? false) && activeWarp > 3.0 }

    var body: some View {
        ZStack {
            // Keep SpriteView active so pad zoom/pan/lighting always render smoothly!
            SpriteView(scene: scene, isPaused: isPaused)
                .ignoresSafeArea(edges: .top)
                .contentShape(Rectangle())
                .simultaneousGesture(
                    MagnificationGesture()
                        .onChanged { value in
                            let delta = value / max(0.01, lastPinchFactor)
                            lastPinchFactor = value
                            applyZoomDelta(delta)
                        }
                        .onEnded { _ in
                            lastPinchFactor = 1.0
                        }
                )
                .simultaneousGesture(
                    DragGesture(minimumDistance: 6)
                        .onChanged { value in
                            guard isMapView else { return }
                            let dx = value.translation.width - lastPanTranslation.width
                            let dy = value.translation.height - lastPanTranslation.height
                            lastPanTranslation = value.translation
                            mapPanOffset = CGPoint(x: mapPanOffset.x + dx, y: mapPanOffset.y + dy)
                            scene.mapPanOffset = mapPanOffset
                            if let sim = simulator { scene.render(simulator: sim) }
                        }
                        .onEnded { _ in
                            lastPanTranslation = .zero
                        }
                )
                .onTapGesture(count: 2) {
                    resetZoom()
                }

            HUDView(
                simulator: simulator,
                isLaunched: isLaunched,
                isPaused: isPaused,
                isMapView: $isMapView,
                throttle: $throttle,
                engineOn: $engineOn,
                rcsOn: $rcsOn,
                sasMode: sasMode,
                autopilotEnabled: autopilotConfig.enabled,
                timeWarp: activeWarp,
                isRailWarp: usingRailWarp,
                isMuted: isAudioMuted,
                onToggleMute: {
                    isAudioMuted.toggle()
                    FlightAudioEngine.shared.isMuted = isAudioMuted
                },
                onSelectTargetBody: { bodyId in
                    appState.targetBodyId = bodyId
                    if bodyId != nil { appState.targetVesselId = nil }
                    simulator?.targetBodyId = appState.targetBodyId
                    simulator?.targetVesselId = appState.targetVesselId
                    if let sim = simulator { scene.render(simulator: sim) }
                },
                onSelectStationTarget: {
                    if let first = appState.worldVessels.first(where: { !$0.isDebris }) {
                        appState.targetVesselId = (appState.targetVesselId == first.id) ? nil : first.id
                        if appState.targetVesselId != nil { appState.targetBodyId = nil }
                        simulator?.targetVesselId = appState.targetVesselId
                        simulator?.targetBodyId = appState.targetBodyId
                        if let sim = simulator { scene.render(simulator: sim) }
                    }
                },
                onResetTimeWarp: { timeWarpIndex = 2 },
                onRotateTap: { dir in
                    if autopilotConfig.enabled { autopilotConfig.enabled = false }
                    if sasMode != .off { sasMode = .off; simulator?.setSASMode(.off) }
                    tapPulseTask?.cancel()
                    simulator?.controls.rotateInput = dir
                    HapticsManager.partSnap()
                    tapPulseTask = Task { @MainActor in
                        try? await Task.sleep(for: .milliseconds(180))
                        guard !Task.isCancelled else { return }
                        simulator?.controls.rotateInput = 0
                    }
                },
                onRotateChanged: { val in
                    if abs(val) > 0.05 {
                        if autopilotConfig.enabled { autopilotConfig.enabled = false }
                        if sasMode == .prograde || sasMode == .retrograde {
                            sasMode = .off; simulator?.setSASMode(.off)
                        }
                    }
                    tapPulseTask?.cancel()
                    simulator?.controls.rotateInput = val
                },
                onRCSTranslate: { rx, ry in
                    simulator?.controls.rcsTranslateX = rx
                    simulator?.controls.rcsTranslateY = ry
                    if abs(rx) > 0.1 || abs(ry) > 0.1 {
                        FlightAudioEngine.shared.pulseRCS()
                    }
                },
                onRoverDrive: { dir in
                    simulator?.controls.roverDrive = dir
                },
                onCycleSAS: cycleSAS,
                onToggleAutopilot: { autopilotConfig.enabled.toggle() },
                onTogglePause: { isPaused.toggle() },
                onRevertPad: resetPad,
                onMECO: {
                    throttle = 0
                    engineOn = false
                    simulator?.manualEngineCutoff()
                    HapticsManager.partSnap()
                },
                onMaxThrottle: {
                    engineOn = true
                    throttle = 1.0
                    simulator?.toggleEngine(true)
                    simulator?.controls.throttle = 1.0
                    HapticsManager.partSnap()
                },
                onLaunch: startLaunch,
                onStaticFire: runStaticFire,
                onStage: triggerStaging,
                onDeployChute: triggerChute,
                onToggleLegs: { simulator?.toggleLandingLegs(); HapticsManager.partSnap() },
                onToggleSolar: { simulator?.toggleSolarPanels(); HapticsManager.partSnap() },
                onJettisonFairing: {
                    simulator?.jettisonFairings()
                    FlightAudioEngine.shared.playStageSeparation()
                    HapticsManager.stageSeparation()
                },
                onTimeWarpDown: { timeWarpIndex = max(0, timeWarpIndex - 1) },
                onTimeWarpUp: {
                    let maxAllowedIdx = (simulator?.canRailWarp ?? false) ? (warpSteps.count - 1) : 4
                    timeWarpIndex = min(maxAllowedIdx, timeWarpIndex + 1)
                },
                onZoomOut: { applyZoomDelta(0.74) },
                onZoomIn: { applyZoomDelta(1.35) },
                onResetZoom: resetZoom,
                onSkipApogee: skipToApogee,
                onCompleteOrbit: completeOrbit,
                onRecoverAndReport: recoverAndReport,
                onOpenMenu: { showMenuSheet = true }
            )
        }
        .onAppear {
            if !isLaunched { preparePadSnapshot() }
        }
        .onDisappear {
            FlightAudioEngine.shared.stopAll()
        }
        .onChange(of: isMapView) { _, enabled in
            scene.setMapView(enabled, zoom: mapZoom)
            scene.mapPanOffset = mapPanOffset
            if let sim = simulator { scene.render(simulator: sim) }
        }
        .onChange(of: throttle) { _, val in simulator?.controls.throttle = val }
        .onChange(of: engineOn) { _, val in simulator?.toggleEngine(val) }
        .onChange(of: rcsOn) { _, val in simulator?.controls.rcsOn = val }
        .onChange(of: appState.activeDesign) { _, _ in if !isLaunched { preparePadSnapshot() } }
        .onChange(of: appState.launchBodyId) { _, _ in if !isLaunched { preparePadSnapshot() } }
        .onChange(of: appState.difficulty) { _, _ in if !isLaunched { preparePadSnapshot() } }
        .onReceive(frameTimer) { now in stepSimulationFrame(now: now) }
        .sheet(isPresented: $showMenuSheet) { flightMenuSheet }
        .sheet(isPresented: $showStaticFireSheet) { staticFireSheet }
    }

    private func applyZoomDelta(_ factor: CGFloat) {
        if isMapView {
            mapZoom = max(0.15, min(16.0, mapZoom * factor))
            scene.mapZoom = mapZoom
        } else {
            userZoom = max(0.25, min(4.5, userZoom * factor))
            scene.userZoom = userZoom
        }
        if let sim = simulator { scene.render(simulator: sim) }
    }

    private func resetZoom() {
        if isMapView {
            mapZoom = 1.0
            mapPanOffset = .zero
            scene.mapZoom = 1.0
            scene.mapPanOffset = .zero
        } else {
            userZoom = 1.0
            scene.userZoom = 1.0
        }
        if let sim = simulator { scene.render(simulator: sim) }
        HapticsManager.partSnap()
    }

    private func cycleSAS() {
        let all = SASMode.allCases
        let nextIdx = ((all.firstIndex(of: sasMode) ?? 0) + 1) % all.count
        sasMode = all[nextIdx]
        simulator?.setSASMode(sasMode)
        HapticsManager.partSnap()
    }

    private func preparePadSnapshot() {
        let snapshot = appState.activeDesign
        let sim = OrbitalSimulator(
            design: snapshot,
            bodyId: appState.launchBodyId,
            difficulty: appState.difficulty,
            windSpeed: appState.environment.windSpeed,
            airDensityMultiplier: appState.environment.airDensityMultiplier,
            randomFailuresEnabled: appState.environment.randomFailuresEnabled,
            cheats: appState.cheats,
            seed: flightSeed,
            catalog: appState.catalog,
            solarSystem: appState.solarSystem,
            worldVessels: appState.worldVessels,
            mission: appState.activeMission
        )
        sim.targetVesselId = appState.targetVesselId
        sim.targetBodyId = appState.targetBodyId
        sim.controls.throttle = throttle
        sim.controls.engineOn = engineOn
        sim.controls.rcsOn = rcsOn
        sim.setSASMode(sasMode)
        simulator = sim
        announcedEventCount = sim.events.count
        scene.userZoom = userZoom
        scene.mapZoom = mapZoom
        scene.mapPanOffset = mapPanOffset
        scene.configure(
            design: snapshot,
            body: appState.solarSystem.body(appState.launchBodyId),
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
        engineOn = true
        isPaused = false
        simulator?.controls.throttle = 1.0
        simulator?.controls.engineOn = true
        isLaunched = true
        timeWarpIndex = 2
        accumulator = 0
        lastTick = Date()
        FlightAudioEngine.shared.playIgnition()
        HapticsManager.ignition()
    }

    private func resetPad() {
        FlightAudioEngine.shared.stopAll()
        isLaunched = false
        isPaused = false
        isMapView = false
        timeWarpIndex = 2
        throttle = 1.0
        engineOn = true
        rcsOn = false
        sasMode = .off
        userZoom = 1.0
        mapZoom = 1.0
        mapPanOffset = .zero
        autopilotConfig.enabled = false
        preparePadSnapshot()
    }

    private func stepSimulationFrame(now: Date) {
        guard isLaunched, !isPaused, let sim = simulator, !sim.isFinished else {
            FlightAudioEngine.shared.stopAll()
            lastTick = now
            return
        }
        sim.cheats = appState.cheats
        sim.targetVesselId = appState.targetVesselId
        sim.targetBodyId = appState.targetBodyId

        let dtFrame = min(0.05, now.timeIntervalSince(lastTick))
        lastTick = now

        if usingRailWarp {
            sim.railWarp(seconds: dtFrame * activeWarp)
            appState.worldVessels = sim.worldVessels
        } else {
            let cappedWarp = min(3.0, activeWarp)
            if !sim.canRailWarp && timeWarpIndex > 4 { timeWarpIndex = 4 }
            accumulator += dtFrame * cappedWarp
            let fixedDt = OrbitalSimulator.fixedDeltaTime
            var steps = 0
            while accumulator >= fixedDt && steps < 48 && !sim.isFinished {
                if autopilotConfig.enabled {
                    GuidanceComputer.stepAutopilot(sim: sim, config: autopilotConfig)
                    throttle = sim.controls.throttle
                }
                sim.step()
                accumulator -= fixedDt
                steps += 1
            }
            appState.worldVessels = sim.worldVessels
        }

        scene.render(simulator: sim)
        let airRatio = sim.currentBody.baseAirDensity > 0
            ? max(0, min(1, sim.currentDynamicPressure / 25_000.0))
            : 0.0
        let engineFiring = !usingRailWarp && sim.controls.engineOn && sim.controls.throttle > 0.01 && sim.activeStageFuelFraction > 0
        FlightAudioEngine.shared.updateEngine(throttle: sim.controls.throttle, engineActive: engineFiring, airDensityRatio: airRatio)
        announceLatestEvent(for: sim)

        if sim.isFinished { finalizeFlight(sim) }
    }

    private func announceLatestEvent(for sim: OrbitalSimulator) {
        guard sim.events.count > announcedEventCount, let ev = sim.events.last else { return }
        announcedEventCount = sim.events.count
        AccessibilityNotification.Announcement(AccessibilityFormatter.flightStatusAnnouncement(event: ev)).post()
    }

    private func triggerStaging() {
        guard let sim = simulator else { return }
        if sim.triggerStageSeparation() {
            FlightAudioEngine.shared.playStageSeparation()
            HapticsManager.stageSeparation()
        } else {
            HapticsManager.warning()
        }
        announceLatestEvent(for: sim)
    }

    private func triggerChute() {
        guard let sim = simulator else { return }
        if sim.deployParachute() {
            FlightAudioEngine.shared.playChuteDeploy()
            HapticsManager.chuteDeploy()
        } else {
            HapticsManager.crash()
        }
        announceLatestEvent(for: sim)
    }

    private func skipToApogee() {
        guard let sim = simulator else { return }
        sim.skipToApogee()
        scene.render(simulator: sim)
        if sim.isFinished { finalizeFlight(sim) }
    }

    private func completeOrbit() {
        guard let sim = simulator else { return }
        sim.completeFlightInOrbit()
        if sim.isFinished { finalizeFlight(sim) }
    }

    private func recoverAndReport() {
        guard let sim = simulator else { return }
        if !sim.isFinished && !sim.currentOrbit.isStableOrbit {
            sim.skipToLanding()
        } else if !sim.isFinished {
            sim.completeFlightInOrbit()
        }
        finalizeFlight(sim)
    }

    private func finalizeFlight(_ sim: OrbitalSimulator) {
        FlightAudioEngine.shared.stopAll()
        isLaunched = false
        isPaused = false
        autopilotConfig.enabled = false
        if sim.outcome == .landedSafely { HapticsManager.success() } else { HapticsManager.crash() }
        appState.recordCompletedFlight(sim.buildFlightRecord(), context: modelContext)
    }

    private func runStaticFire() {
        staticFireSamples = OrbitalSimulator.runStaticFire(design: appState.activeDesign, catalog: appState.catalog)
        HapticsManager.ignition()
        showStaticFireSheet = true
    }

    private var flightMenuSheet: some View {
        @Bindable var state = appState
        let missionLocked = appState.activeMission != nil

        return NavigationStack {
            Form {
                Section("World & Mode") {
                    TextField("World Name", text: $state.worldName)
                    Picker("Game Mode", selection: $state.gameMode) {
                        ForEach(GameMode.allCases) { Text($0.rawValue).tag($0) }
                    }
                    Picker("Difficulty Scale", selection: $state.difficulty) {
                        ForEach(DifficultyMode.allCases) { Text($0.displayName).tag($0) }
                    }
                    .disabled(missionLocked || isLaunched)
                    Picker("Launch Body", selection: Binding(
                        get: { appState.launchBodyId },
                        set: { appState.setLaunchBody($0) }
                    )) {
                        ForEach(CelestialBodyID.allCases) { id in
                            Text(appState.solarSystem.body(id).name).tag(id)
                        }
                    }
                    .disabled(missionLocked || isLaunched)
                }

                Section("Target (Hohmann Window & Docking)") {
                    Picker("Target Vessel", selection: $state.targetVesselId) {
                        Text("None").tag(UUID?.none)
                        ForEach(appState.worldVessels.filter { !$0.isDebris }) { v in
                            Text(v.name).tag(UUID?.some(v.id))
                        }
                    }
                    Picker("Target Body", selection: $state.targetBodyId) {
                        Text("None").tag(CelestialBodyID?.none)
                        ForEach(CelestialBodyID.allCases) { id in
                            Text(appState.solarSystem.body(id).name).tag(CelestialBodyID?.some(id))
                        }
                    }
                }

                if let sim = simulator, isLaunched {
                    Section("Flight Controls & Fuel Transfer") {
                        Button("Save Quicksave") {
                            let slot = sim.createQuicksave(label: "T+\(Int(sim.time))s • \(sim.currentBody.name)")
                            appState.quicksaves.insert(slot, at: 0)
                            HapticsManager.success()
                        }
                        if sim.stageFuelRemaining.count > 1 && sim.canStage {
                            Button("Transfer 1,000 kg Upper → Active Stage") {
                                sim.transferFuel(fromStage: sim.activeStageIndex + 1, toStage: sim.activeStageIndex, amountKg: 1000)
                                HapticsManager.partSnap()
                            }
                        }
                        Button("Revert to Launch Pad", role: .destructive) {
                            resetPad()
                            showMenuSheet = false
                        }
                    }
                }

                if !appState.quicksaves.isEmpty {
                    Section("Quicksaves") {
                        ForEach(appState.quicksaves) { slot in
                            Button("Load \(slot.label)") {
                                if !isLaunched { startLaunch() }
                                simulator?.restoreQuicksave(slot)
                                showMenuSheet = false
                            }
                        }
                    }
                }

                Section("SFS Cheats (disables Challenge Mode)") {
                    Toggle("Infinite Build Area", isOn: cheatBinding(\.infiniteBuildArea))
                    Toggle("Infinite Fuel", isOn: cheatBinding(\.infiniteFuel))
                    Toggle("No Atmospheric Drag", isOn: cheatBinding(\.noAtmosphericDrag))
                    Toggle("No Gravity", isOn: cheatBinding(\.noGravity))
                    Toggle("No Collision Damage", isOn: cheatBinding(\.noCollisionDamage))
                    Toggle("No Heat Damage", isOn: cheatBinding(\.noHeatDamage))
                    Toggle("No Burn Marks", isOn: cheatBinding(\.noBurnMarks))
                    Toggle("Part Clipping", isOn: cheatBinding(\.partClipping))
                }

                Section("Atmosphere & Fleet") {
                    VStack(alignment: .leading) {
                        Text(String(format: "Crosswind: %+.1f m/s", state.environment.windSpeed)).font(.caption.monospaced())
                        Slider(value: $state.environment.windSpeed, in: -20...20, step: 0.5)
                    }
                    VStack(alignment: .leading) {
                        Text(String(format: "Air Density: %.0f%%", state.environment.airDensityMultiplier * 100)).font(.caption.monospaced())
                        Slider(value: $state.environment.airDensityMultiplier, in: 0...2.0, step: 0.1)
                    }
                    Toggle("Seeded Random Failures", isOn: $state.environment.randomFailuresEnabled)
                    Button("Clear Orbital Debris") { appState.clearDebris() }
                }
            }
            .navigationTitle("World & Flight Menu")
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Done") { showMenuSheet = false } } }
        }
        .presentationDetents([.medium, .large])
    }

    private func cheatBinding(_ keyPath: WritableKeyPath<CheatSettings, Bool>) -> Binding<Bool> {
        Binding(
            get: { appState.cheats[keyPath: keyPath] },
            set: { newValue in appState.updateCheats { $0[keyPath: keyPath] = newValue } }
        )
    }

    private var staticFireSheet: some View {
        NavigationStack {
            VStack(alignment: .leading, spacing: 14) {
                if staticFireSamples.isEmpty {
                    Text("No Stage 1 engine or fuel found for static fire.")
                        .foregroundStyle(BlueprintTheme.cpRed)
                } else {
                    Text("Hold-Down Thrust Curve (Stage 1)").font(.headline)
                    Chart(staticFireSamples, id: \.time) { sample in
                        AreaMark(x: .value("Time (s)", sample.time), y: .value("Thrust (kN)", sample.thrust / 1000.0))
                            .foregroundStyle(BlueprintTheme.comYellow.opacity(0.28))
                        LineMark(x: .value("Time (s)", sample.time), y: .value("Thrust (kN)", sample.thrust / 1000.0))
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
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Close") { showStaticFireSheet = false } } }
        }
        .presentationDetents([.medium])
    }
}
