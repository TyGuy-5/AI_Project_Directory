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
    @State private var timeWarp: Double = 1.0
    @State private var throttle: Double = 1.0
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
            SpriteView(scene: scene)
                .ignoresSafeArea(edges: .top)

            HUDView(
                simulator: simulator,
                isLaunched: isLaunched,
                isPaused: isPaused,
                timeWarp: timeWarp,
                throttle: throttle,
                criticalWarningCount: appState.currentStats.warnings.filter { $0.severity == .critical }.count,
                environment: appState.environment,
                onLaunch: startLaunch,
                onStaticFire: runStaticFire,
                onMECO: triggerMECO,
                onStage: triggerStaging,
                onDeployChute: triggerChute,
                onTogglePause: { isPaused.toggle() },
                onChangeTimeWarp: { timeWarp = $0 },
                onChangeThrottle: { newVal in
                    throttle = newVal
                    simulator?.setThrottle(newVal)
                },
                onSkipToApogee: skipToApogee,
                onSkipToLanding: skipToLanding,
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
            // Flights use a snapshot; only refresh pad preview if rocket hasn't launched yet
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
        scene.render(simulator: sim)
    }

    private func startLaunch() {
        flightSeed = UInt64.random(in: 1...999_999)
        preparePadSnapshot()
        throttle = 1.0
        simulator?.setThrottle(1.0)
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
        timeWarp = 1.0
        throttle = 1.0
        preparePadSnapshot()
    }

    private func stepSimulationFrame(now: Date) {
        guard isLaunched, !isPaused, let sim = simulator, !sim.isFinished else {
            lastTick = now
            return
        }

        let dtFrame = min(0.05, now.timeIntervalSince(lastTick))
        lastTick = now
        accumulator += dtFrame * timeWarp

        let fixedDt = RocketSimulator.fixedDeltaTime
        var steps = 0
        while accumulator >= fixedDt && steps < 48 && !sim.isFinished {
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

    private func finalizeFlight(_ sim: RocketSimulator) {
        isLaunched = false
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
        .presentationDetents([.medium])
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
