import SwiftUI
import Combine

private enum DashboardEntry: Identifiable {
    case suite(InstrumentSuite, members: [any InstrumentPlugin], isCompact: Bool)
    case single(any InstrumentPlugin, isCompact: Bool)

    var id: String {
        switch self {
        case .suite(let s, _, _): return s.id
        case .single(let p, _):   return p.id
        }
    }

    var memberIDs: [String] {
        switch self {
        case .suite(_, let members, _): return members.map(\.id)
        case .single(let p, _):         return [p.id]
        }
    }
}

struct DashboardView: View {
    @Environment(\.scenePhase) private var scenePhase

    @ObservedObject var environment: AppEnvironment
    @ObservedObject private var layout: DashboardLayoutStore
    @ObservedObject private var registry: InstrumentRegistry
    @ObservedObject private var sharedContext: SharedSensorContext
    @ObservedObject private var lifecycle: LifecycleCoordinator
    @ObservedObject private var atomicTime: AtomicTimeManager
    @ObservedObject private var power: PowerTelemetryManager
    @ObservedObject private var compute: ComputeProMotionEngine
    @ObservedObject private var motion: MotionHub
    @ObservedObject private var recorder: TelemetryRecorderManager

    @State private var activeFilter: DashboardFilter = .all
    @State private var searchText: String = ""

    @State private var showCustomizeSheet: Bool = false
    @State private var showRecorderSheet: Bool = false
    @State private var showDataViewerSheet: Bool = false
    @State private var showStarMapPage: Bool = false
    @State private var showFullscreenLiDAR: Bool = false
    @State private var showAppIconSheet: Bool = false
    @State private var showAllGuideSheet: Bool = false

    private let slowTick = Timer.publish(every: 1.0, on: .main, in: .common).autoconnect()

    init(environment: AppEnvironment) {
        self.environment = environment
        self._layout = ObservedObject(wrappedValue: environment.layout)
        self._registry = ObservedObject(wrappedValue: environment.registry)
        self._sharedContext = ObservedObject(wrappedValue: environment.sharedContext)
        self._lifecycle = ObservedObject(wrappedValue: environment.lifecycle)
        self._atomicTime = ObservedObject(wrappedValue: environment.atomicTime)
        self._power = ObservedObject(wrappedValue: environment.power)
        self._compute = ObservedObject(wrappedValue: environment.compute)
        self._motion = ObservedObject(wrappedValue: environment.motion)
        self._recorder = ObservedObject(wrappedValue: environment.recorder)
    }

    private var filteredConfigs: [InstrumentLayoutConfig] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return layout.visibleWidgets.filter { cfg in
            guard let plugin = registry.plugin(for: cfg.id) else { return false }
            if activeFilter == .active {
                guard isInstrumentActive(plugin) else { return false }
            } else if let cat = activeFilter.category {
                guard plugin.category == cat else { return false }
            }
            if !query.isEmpty {
                let haystack = "\(plugin.title) \(plugin.subtitle) \(plugin.category.rawValue) \(plugin.hardwareSource)".lowercased()
                return haystack.contains(query)
            }
            return true
        }
    }

    private var dashboardEntries: [DashboardEntry] {
        let configs = filteredConfigs
        let configByID = Dictionary(uniqueKeysWithValues: configs.map { ($0.id, $0) })
        var emittedSuites = Set<String>()
        var entries: [DashboardEntry] = []

        for cfg in configs {
            guard let plugin = registry.plugin(for: cfg.id) else { continue }
            if let suite = registry.suite(containing: cfg.id) {
                guard !emittedSuites.contains(suite.id) else { continue }
                emittedSuites.insert(suite.id)
                let visibleMembers = suite.tabIDs.compactMap { tid -> (any InstrumentPlugin)? in
                    guard configByID[tid] != nil else { return nil }
                    return registry.plugin(for: tid)
                }
                if visibleMembers.count > 1 {
                    let compact = visibleMembers.allSatisfy { configByID[$0.id]?.isCompact ?? false }
                    entries.append(.suite(suite, members: visibleMembers, isCompact: compact))
                } else if let solo = visibleMembers.first {
                    entries.append(.single(solo, isCompact: configByID[solo.id]?.isCompact ?? false))
                }
            } else {
                entries.append(.single(plugin, isCompact: cfg.isCompact))
            }
        }
        return entries
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(spacing: 12) {
                    if lifecycle.isAllPaused {
                        pausedBanner
                    }

                    statusStrip

                    if !sharedContext.activeLeases.isEmpty {
                        ActiveHardwareStrip(context: sharedContext)
                    }

                    DashboardFilterBar(activeFilter: $activeFilter, countForFilter: countForFilter)

                    if dashboardEntries.isEmpty {
                        emptyFilteredState
                    } else {
                        let entries = dashboardEntries
                        ForEach(Array(entries.enumerated()), id: \.element.id) { idx, entry in
                            let prevIDs: [String]? = idx > 0 ? entries[idx - 1].memberIDs : nil
                            let nextIDs: [String]? = idx + 1 < entries.count ? entries[idx + 1].memberIDs : nil
                            switch entry {
                            case .suite(let suite, let members, let isCompact):
                                SuiteWidgetCard(
                                    suite: suite,
                                    members: members,
                                    layout: layout,
                                    context: sharedContext,
                                    isCompact: isCompact,
                                    onMoveUp: prevIDs.map { target in { layout.moveBlock(entry.memberIDs, before: target) } },
                                    onMoveDown: nextIDs.map { target in { layout.moveBlock(entry.memberIDs, after: target) } }
                                )
                            case .single(let plugin, let isCompact):
                                PluginWidgetCard(
                                    plugin: plugin,
                                    layout: layout,
                                    context: sharedContext,
                                    isCompact: isCompact,
                                    onMoveUp: prevIDs.map { target in { layout.moveBlock(entry.memberIDs, before: target) } },
                                    onMoveDown: nextIDs.map { target in { layout.moveBlock(entry.memberIDs, after: target) } }
                                )
                            }
                        }
                    }
                }
                .padding(.horizontal, 16)
                .padding(.vertical, 10)
            }
            .background(LabTheme.canvas.ignoresSafeArea())
            .navigationTitle("Sensor Hub")
            .navigationBarTitleDisplayMode(.large)
            .searchable(text: $searchText, placement: .navigationBarDrawer(displayMode: .automatic), prompt: "Search instruments or hardware")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { leadingToolbarMenu }
                ToolbarItemGroup(placement: .topBarTrailing) { trailingToolbarButtons }
            }
            .sheet(isPresented: $showCustomizeSheet) {
                CustomizeWidgetsSheet(layout: layout, registry: registry)
            }
            .sheet(isPresented: $showRecorderSheet) {
                TelemetryRecorderSheet(
                    recorder: recorder,
                    onToggleRecord: environment.toggleRecording,
                    onOpenViewer: {
                        environment.logLibrary.refreshFiles()
                        showRecorderSheet = false
                        showDataViewerSheet = true
                    }
                )
            }
            .sheet(isPresented: $showDataViewerSheet) {
                LocalDataViewerSheet(library: environment.logLibrary)
            }
            .sheet(isPresented: $showAppIconSheet) {
                AppIconExporterSheet()
            }
            .sheet(isPresented: $showAllGuideSheet) {
                AllSensorsGuideSheet(registry: registry)
            }
            .fullScreenCover(isPresented: $showStarMapPage) {
                StarMapView(location: environment.location, motion: environment.motion, atomicTime: environment.atomicTime)
            }
            .fullScreenCover(isPresented: $showFullscreenLiDAR) {
                LiDARFullscreenView(optical: environment.optical)
            }
            .onReceive(slowTick) { _ in
                guard !lifecycle.isAllPaused, scenePhase == .active else { return }
                environment.temperature.recordThermalEnvelope(
                    stateIndex: power.thermalLevelIndex,
                    batteryTempC: power.batteryTempC
                )
                environment.refreshSatelliteGeometry()
            }
            .onChange(of: scenePhase) { _, phase in
                lifecycle.handleScenePhaseChange(phase)
            }
        }
        .tint(LabTheme.cobalt)
    }

    private func isInstrumentActive(_ plugin: any InstrumentPlugin) -> Bool {
        sharedContext.activePluginIDs.contains(plugin.id) || plugin.isRunning
    }

    private func countForFilter(_ filter: DashboardFilter) -> Int {
        if filter == .all { return layout.visibleWidgets.count }
        if filter == .active {
            return layout.visibleWidgets.filter { cfg in
                guard let p = registry.plugin(for: cfg.id) else { return false }
                return isInstrumentActive(p)
            }.count
        }
        guard let cat = filter.category else { return 0 }
        return layout.visibleWidgets.filter { registry.descriptor(for: $0.id)?.category == cat }.count
    }

    private var leadingToolbarMenu: some View {
        Menu {
            Button { showCustomizeSheet = true } label: {
                Label("Arrange & Toggle Instruments...", systemImage: "square.grid.2x2")
            }

            Menu("Apply Instrument Preset") {
                ForEach(DashboardPreset.allCases) { preset in
                    Button(preset.rawValue) { layout.applyPreset(preset, descriptors: registry.descriptors) }
                }
            }

            Divider()

            Button {
                environment.logLibrary.refreshFiles()
                showDataViewerSheet = true
            } label: {
                Label("Data Viewer (CSV / JSON / GPX)...", systemImage: "chart.xyaxis.line")
            }

            Button { showRecorderSheet = true } label: {
                Label(
                    recorder.isRecording ? "Stop & Export Log (\(recorder.samples.count))" : "Black-Box Telemetry Recorder...",
                    systemImage: recorder.isRecording ? "record.circle.fill" : "waveform.and.magnifyingglass"
                )
            }

            Divider()

            Button { showStarMapPage = true } label: {
                Label("Launch Celestial Sky Map", systemImage: "star.circle")
            }

            Button {
                if environment.optical.mode != .lidarAR {
                    environment.optical.setMode(.lidarAR)
                }
                showFullscreenLiDAR = true
            } label: {
                Label("Launch Fullscreen LiDAR", systemImage: "arrow.up.left.and.arrow.down.right")
            }

            Button { showAppIconSheet = true } label: {
                Label("Export App Icon PNG", systemImage: "app.badge")
            }

            Button { showAllGuideSheet = true } label: {
                Label("All Instruments Guide", systemImage: "info.circle")
            }
        } label: {
            Image(systemName: "line.3.horizontal.decrease.circle")
                .font(.system(size: 19, weight: .semibold))
                .foregroundStyle(LabTheme.cobalt)
                .frame(minWidth: LabTheme.minTap, minHeight: LabTheme.minTap)
                .contentShape(Rectangle())
        }
        .accessibilityLabel("Instrument Menu")
    }

    private var trailingToolbarButtons: some View {
        HStack(spacing: 2) {
            Button { showCustomizeSheet = true } label: {
                Image(systemName: "slider.horizontal.3")
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(LabTheme.cobalt)
                    .frame(minWidth: 40, minHeight: LabTheme.minTap)
                    .contentShape(Rectangle())
            }
            .accessibilityLabel("Customize Instruments")

            Button { lifecycle.toggleMasterPause() } label: {
                HStack(spacing: 4) {
                    Image(systemName: lifecycle.isAllPaused ? "play.fill" : "pause.fill")
                        .font(.system(size: 11, weight: .bold))
                    Text(lifecycle.isAllPaused ? "Resume" : "Pause")
                        .font(.system(size: 12, weight: .bold))
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(lifecycle.isAllPaused ? LabTheme.emerald : LabTheme.amber.opacity(0.16))
                .foregroundStyle(lifecycle.isAllPaused ? .white : LabTheme.amber)
                .clipShape(Capsule())
            }
            .accessibilityLabel(lifecycle.isAllPaused ? "Resume All Sensors" : "Pause All Sensors")
        }
    }

    private var pausedBanner: some View {
        HStack(spacing: 10) {
            Image(systemName: "pause.circle.fill")
                .font(.system(size: 20))
                .foregroundStyle(LabTheme.amber)
            VStack(alignment: .leading, spacing: 1) {
                Text("Bench Paused")
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(LabTheme.primaryText)
                Text("Hardware stopped safely. Passive-safe instruments restore on resume.")
                    .font(.system(size: 11))
                    .foregroundStyle(LabTheme.secondaryText)
            }
            Spacer()
            Button("Resume") { lifecycle.toggleMasterPause() }
                .font(.system(size: 12, weight: .bold))
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(LabTheme.emerald)
                .foregroundStyle(.white)
                .clipShape(Capsule())
        }
        .padding(12)
        .background(LabTheme.amber.opacity(0.10))
        .overlay(RoundedRectangle(cornerRadius: 14, style: .continuous).stroke(LabTheme.amber.opacity(0.35), lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }

    private var statusStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                StatusPill(
                    icon: atomicTime.isSynced ? "clock.badge.checkmark" : "clock",
                    text: atomicTime.isSynced ? String(format: "%+.0fms", atomicTime.offsetMs) : "Syncing",
                    color: atomicTime.isSynced ? LabTheme.cobalt : LabTheme.amber
                )
                StatusPill(
                    icon: power.isChargingOrFull ? "bolt.fill" : "battery.75",
                    text: "\(power.batteryPercent)%",
                    color: power.isChargingOrFull ? LabTheme.emerald : LabTheme.teal
                )
                StatusPill(
                    icon: "thermometer.medium",
                    text: power.thermalStateText,
                    color: power.thermalColor
                )
                StatusPill(
                    icon: "display",
                    text: "\(compute.liveRefreshHz) Hz",
                    color: LabTheme.slate
                )
                StatusPill(
                    icon: "waveform.path.ecg",
                    text: "\(Int(motion.effectiveDeviceMotionHz)) Hz IMU",
                    color: LabTheme.copper
                )
                if recorder.isRecording {
                    StatusPill(icon: "record.circle.fill", text: "REC \(recorder.samples.count)", color: LabTheme.crimson)
                }
                StatusPill(
                    icon: "square.grid.2x2",
                    text: "\(layout.visibleWidgets.count)/\(registry.plugins.count)",
                    color: LabTheme.navy
                )
            }
            .padding(.vertical, 2)
        }
    }

    private var emptyFilteredState: some View {
        VStack(spacing: 12) {
            Image(systemName: layout.visibleWidgets.isEmpty ? "square.grid.2x2" : "line.3.horizontal.decrease.circle")
                .font(.system(size: 32))
                .foregroundStyle(LabTheme.cobalt)
            Text(layout.visibleWidgets.isEmpty ? "All Instruments Hidden" : "No Matching Instruments")
                .font(.headline)
                .foregroundStyle(LabTheme.primaryText)
            Text(layout.visibleWidgets.isEmpty ? "Open Customize to choose which panels appear." : "Try clearing your search or selecting the All category.")
                .font(.subheadline)
                .foregroundStyle(LabTheme.secondaryText)
                .multilineTextAlignment(.center)
            Button {
                if layout.visibleWidgets.isEmpty {
                    showCustomizeSheet = true
                } else {
                    searchText = ""
                    activeFilter = .all
                }
            } label: {
                Text(layout.visibleWidgets.isEmpty ? "Customize Instruments" : "Show All")
                    .frame(minWidth: 140)
            }
            .buttonStyle(LabActionButtonStyle(color: LabTheme.cobalt, isActive: true))
        }
        .padding(24)
        .frame(maxWidth: .infinity)
        .background(LabTheme.cardSurface)
        .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(LabTheme.hairline, lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
    }
}
