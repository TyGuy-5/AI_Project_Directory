import SwiftUI
import Combine

private enum DashboardEntry: Identifiable, Hashable {
    case suite(id: String, memberIDs: [String])
    case single(id: String)

    var id: String {
        switch self {
        case .suite(let id, _): return id
        case .single(let id):   return id
        }
    }

    var memberIDs: [String] {
        switch self {
        case .suite(_, let ids): return ids
        case .single(let id):    return [id]
        }
    }
}

private enum DashboardSheetRoute: String, Identifiable {
    case customize
    case recorder
    case dataViewer
    case guide

    var id: String { rawValue }
}

private enum DashboardCoverRoute: String, Identifiable {
    case starMap
    case lidar

    var id: String { rawValue }
}

struct DashboardView: View {
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    let environment: AppEnvironment
    @ObservedObject private var layout: DashboardLayoutStore
    @ObservedObject private var registry: InstrumentRegistry
    @ObservedObject private var sharedContext: SharedSensorContext
    @ObservedObject private var lifecycle: LifecycleCoordinator

    @State private var activeFilter: DashboardFilter = .all
    @State private var searchText: String = ""
    @State private var activeSheet: DashboardSheetRoute? = nil
    @State private var pendingSheetAfterDismiss: DashboardSheetRoute? = nil
    @State private var activeCover: DashboardCoverRoute? = nil
    @State private var navigationPath: [DashboardEntry] = []

    private var isRegularWidth: Bool {
        horizontalSizeClass == .regular
    }

    private static let developerToolIDs: Set<String> = [
        "plugin.scriptWorkbench",
        "plugin.telemetryStreamer"
    ]

    private let compactGridColumns = [
        GridItem(.flexible(), spacing: 10),
        GridItem(.flexible(), spacing: 10)
    ]

    private let regularGridColumns = [
        GridItem(.adaptive(minimum: 195, maximum: 280), spacing: 12)
    ]

    init(environment: AppEnvironment) {
        self.environment = environment
        self._layout = ObservedObject(wrappedValue: environment.layout)
        self._registry = ObservedObject(wrappedValue: environment.registry)
        self._sharedContext = ObservedObject(wrappedValue: environment.sharedContext)
        self._lifecycle = ObservedObject(wrappedValue: environment.lifecycle)
    }

    private func computeEntries() -> (primary: [DashboardEntry], devTools: [DashboardEntry]) {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        let configs = layout.visibleWidgets.filter { cfg in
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

        let configByID = Set(configs.map(\.id))
        var emittedSuites = Set<String>()
        var primary: [DashboardEntry] = []
        var devTools: [DashboardEntry] = []

        for cfg in configs {
            guard registry.plugin(for: cfg.id) != nil else { continue }
            if let suite = registry.suite(containing: cfg.id) {
                guard !emittedSuites.contains(suite.id) else { continue }
                emittedSuites.insert(suite.id)
                let visibleMemberIDs = suite.tabIDs.filter { configByID.contains($0) && registry.plugin(for: $0) != nil }
                if visibleMemberIDs.count > 1 {
                    primary.append(.suite(id: suite.id, memberIDs: visibleMemberIDs))
                } else if let soloID = visibleMemberIDs.first {
                    let entry = DashboardEntry.single(id: soloID)
                    if Self.developerToolIDs.contains(soloID) {
                        devTools.append(entry)
                    } else {
                        primary.append(entry)
                    }
                }
            } else {
                let entry = DashboardEntry.single(id: cfg.id)
                if Self.developerToolIDs.contains(cfg.id) {
                    devTools.append(entry)
                } else {
                    primary.append(entry)
                }
            }
        }
        return (primary, devTools)
    }

    var body: some View {
        let grouped = computeEntries()
        Group {
            if isRegularWidth {
                NavigationSplitView {
                    iPadFilterSidebar
                } detail: {
                    dashboardNavigationStack(grouped: grouped, showFilterMenu: false, columns: regularGridColumns)
                }
            } else {
                dashboardNavigationStack(grouped: grouped, showFilterMenu: true, columns: compactGridColumns)
            }
        }
        .tint(LabTheme.cobalt)
        .sheet(item: $activeSheet, onDismiss: {
            if let next = pendingSheetAfterDismiss {
                pendingSheetAfterDismiss = nil
                activeSheet = next
            }
        }) { route in
            switch route {
            case .customize:
                CustomizeWidgetsSheet(layout: layout, registry: registry)
            case .recorder:
                TelemetryRecorderSheet(
                    recorder: environment.recorder,
                    onToggleRecord: environment.toggleRecording,
                    onOpenViewer: {
                        environment.logLibrary.refreshFiles()
                        pendingSheetAfterDismiss = .dataViewer
                        activeSheet = nil
                    }
                )
            case .dataViewer:
                LocalDataViewerSheet(library: environment.logLibrary)
            case .guide:
                AllSensorsGuideSheet(registry: registry)
            }
        }
        .fullScreenCover(item: $activeCover) { route in
            switch route {
            case .starMap:
                StarMapView(location: environment.location, motion: environment.motion, atomicTime: environment.atomicTime)
            case .lidar:
                LiDARFullscreenView(optical: environment.optical)
            }
        }
        .background(
            DashboardSlowTicker(
                environment: environment,
                lifecycle: lifecycle,
                isSceneActive: scenePhase == .active
            )
        )
        .onChange(of: scenePhase) { _, phase in
            lifecycle.handleScenePhaseChange(phase)
        }
    }

    private var iPadFilterSidebar: some View {
        List(selection: Binding(
            get: { Optional(activeFilter) },
            set: { newValue in
                if let newValue {
                    activeFilter = newValue
                    navigationPath.removeAll()
                }
            }
        )) {
            Section("Instruments") {
                ForEach(DashboardFilter.allCases) { filter in
                    HStack {
                        Text(filter.rawValue)
                            .font(.body.weight(activeFilter == filter ? .semibold : .regular))
                        Spacer()
                        Text("\(countForFilter(filter))")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                    .tag(filter)
                }
            }

            Section("Tools") {
                Button { activeSheet = .recorder } label: {
                    Label("Telemetry Recorder", systemImage: "record.circle")
                }
                Button {
                    environment.logLibrary.refreshFiles()
                    activeSheet = .dataViewer
                } label: {
                    Label("Saved Logs", systemImage: "folder")
                }
                Button { activeSheet = .customize } label: {
                    Label("Customize Grid", systemImage: "square.grid.2x2")
                }
                Button { activeSheet = .guide } label: {
                    Label("Sensor Guide", systemImage: "book")
                }
            }
        }
        .navigationTitle("Sensor Hub")
    }

    private func dashboardNavigationStack(
        grouped: (primary: [DashboardEntry], devTools: [DashboardEntry]),
        showFilterMenu: Bool,
        columns: [GridItem]
    ) -> some View {
        NavigationStack(path: $navigationPath) {
            ScrollView {
                LazyVStack(alignment: .leading, spacing: 12) {
                    if let warning = layout.lastLoadWarning {
                        layoutWarningBanner(warning)
                    }

                    if lifecycle.isAllPaused {
                        pausedBanner
                    }

                    HStack(spacing: 8) {
                        DashboardStatusLine(
                            atomicTime: environment.atomicTime,
                            power: environment.power,
                            compute: environment.compute,
                            motion: environment.motion,
                            recorder: environment.recorder,
                            visibleCount: validVisibleCount(),
                            totalCount: registry.plugins.count
                        )
                        Spacer(minLength: 4)
                        if showFilterMenu {
                            DashboardFilterMenu(
                                activeFilter: $activeFilter,
                                context: sharedContext,
                                countForFilter: countForFilter
                            )
                        }
                    }

                    if !sharedContext.activeLeases.isEmpty {
                        ActiveHardwareStrip(context: sharedContext)
                    }

                    if grouped.primary.isEmpty && grouped.devTools.isEmpty {
                        emptyFilteredState
                    } else {
                        if !grouped.primary.isEmpty {
                            LazyVGrid(columns: columns, spacing: isRegularWidth ? 12 : 10) {
                                ForEach(grouped.primary) { entry in
                                    tileLink(for: entry)
                                }
                            }
                        }

                        if !grouped.devTools.isEmpty {
                            Text("DEVELOPER & TOOLS")
                                .font(.caption2.monospaced().weight(.bold))
                                .foregroundStyle(LabTheme.secondaryText)
                                .padding(.top, 6)
                            LazyVGrid(columns: columns, spacing: isRegularWidth ? 12 : 10) {
                                ForEach(grouped.devTools) { entry in
                                    tileLink(for: entry)
                                }
                            }
                        }
                    }
                }
                .padding(.horizontal, isRegularWidth ? 20 : 16)
                .padding(.vertical, 8)
            }
            .background(LabTheme.canvas.ignoresSafeArea())
            .navigationTitle(isRegularWidth ? activeFilter.rawValue : "Sensor Hub")
            .navigationBarTitleDisplayMode(.inline)
            .searchable(text: $searchText, placement: .navigationBarDrawer(displayMode: .automatic), prompt: "Search instruments")
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { leadingToolbarMenu }
                ToolbarItem(placement: .topBarTrailing) { pauseResumeButton }
            }
            .navigationDestination(for: DashboardEntry.self) { entry in
                InstrumentDetailView(
                    entry: entry,
                    registry: registry,
                    context: sharedContext
                )
            }
        }
    }

    @ViewBuilder
    private func tileLink(for entry: DashboardEntry) -> some View {
        NavigationLink(value: entry) {
            switch entry {
            case .suite(let suiteID, let memberIDs):
                if let suite = registry.suites.first(where: { $0.id == suiteID }) {
                    let anyActive = memberIDs.contains { id in
                        guard let p = registry.plugin(for: id) else { return false }
                        return isInstrumentActive(p)
                    }
                    DashboardTileView(
                        title: suite.title,
                        subtitle: "\(memberIDs.count) instruments",
                        symbol: suite.symbol,
                        isActive: anyActive,
                        isUnavailable: false,
                        badgeText: "\(memberIDs.count)"
                    )
                }
            case .single(let id):
                if let plugin = registry.plugin(for: id) {
                    let unsatisfied = PermissionService.unsatisfiedRequirements(for: plugin.descriptor.requirements)
                    let tierBadge: String? = {
                        switch plugin.descriptor.validationTier {
                        case .validated: return "VAL"
                        case .simulation: return "SIM"
                        case .experimental: return nil
                        }
                    }()
                    DashboardTileView(
                        title: plugin.title,
                        subtitle: unsatisfied.isEmpty ? plugin.category.rawValue : "Needs \(unsatisfied[0].displayName)",
                        symbol: plugin.icon,
                        isActive: isInstrumentActive(plugin),
                        isUnavailable: !unsatisfied.isEmpty,
                        badgeText: tierBadge
                    )
                }
            }
        }
        .buttonStyle(.plain)
    }

    private func isInstrumentActive(_ plugin: any InstrumentPlugin) -> Bool {
        sharedContext.activePluginIDs.contains(plugin.id) || plugin.isRunning
    }

    private func validVisibleCount() -> Int {
        layout.visibleWidgets.reduce(0) { count, cfg in
            count + (registry.plugin(for: cfg.id) != nil ? 1 : 0)
        }
    }

    private func countForFilter(_ filter: DashboardFilter) -> Int {
        if filter == .all { return validVisibleCount() }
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
            Button { activeSheet = .customize } label: {
                Label("Arrange & Toggle Instruments...", systemImage: "square.grid.2x2")
            }

            Menu("Apply Preset") {
                ForEach(DashboardPreset.allCases) { preset in
                    Button(preset.rawValue) { layout.applyPreset(preset, descriptors: registry.descriptors) }
                }
            }

            Divider()

            Button {
                environment.logLibrary.refreshFiles()
                activeSheet = .dataViewer
            } label: {
                Label("Universal File Viewer...", systemImage: "folder")
            }

            Button { activeSheet = .recorder } label: {
                Label("Telemetry Recorder...", systemImage: "waveform.and.magnifyingglass")
            }

            Divider()

            Button { activeCover = .starMap } label: {
                Label("Celestial Sky Map", systemImage: "star.circle")
            }

            Button { activeCover = .lidar } label: {
                Label("Fullscreen LiDAR", systemImage: "camera.metering.center.weighted")
            }

            Button { activeSheet = .guide } label: {
                Label("All Instruments Guide", systemImage: "info.circle")
            }
        } label: {
            Image(systemName: "ellipsis.circle")
                .font(.body.weight(.semibold))
                .foregroundStyle(LabTheme.cobalt)
                .frame(minWidth: LabTheme.minTap, minHeight: LabTheme.minTap)
                .contentShape(Rectangle())
        }
        .accessibilityLabel("Tools and Menu")
    }

    private var pauseResumeButton: some View {
        Button { lifecycle.toggleMasterPause() } label: {
            HStack(spacing: 5) {
                Image(systemName: lifecycle.isAllPaused ? "play.fill" : "pause.fill")
                    .font(.caption.weight(.bold))
                Text(lifecycle.isAllPaused ? "Resume" : "Pause")
                    .font(.caption.weight(.bold))
            }
            .padding(.horizontal, 12)
            .frame(minWidth: LabTheme.minTap, minHeight: 34)
            .background(lifecycle.isAllPaused ? LabTheme.emerald : LabTheme.amber.opacity(0.16))
            .foregroundStyle(lifecycle.isAllPaused ? .white : LabTheme.amber)
            .clipShape(Capsule())
            .frame(minWidth: LabTheme.minTap, minHeight: LabTheme.minTap)
            .contentShape(Rectangle())
        }
        .accessibilityLabel(lifecycle.isAllPaused ? "Resume All Sensors" : "Pause All Sensors")
    }

    private func layoutWarningBanner(_ message: String) -> some View {
        HStack(spacing: 10) {
            Image(systemName: "exclamationmark.triangle.fill")
                .foregroundStyle(LabTheme.amber)
            Text(message)
                .font(.caption)
                .foregroundStyle(LabTheme.primaryText)
            Spacer()
            Button("Dismiss") { layout.lastLoadWarning = nil }
                .font(.caption.weight(.bold))
                .foregroundStyle(LabTheme.cobalt)
        }
        .padding(12)
        .background(LabTheme.amber.opacity(0.10))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(LabTheme.amber.opacity(0.35), lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private var pausedBanner: some View {
        HStack(spacing: 10) {
            Image(systemName: "pause.circle.fill")
                .font(.title3)
                .foregroundStyle(LabTheme.amber)
            VStack(alignment: .leading, spacing: 1) {
                Text("Bench Paused")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(LabTheme.primaryText)
                Text("Hardware stopped. Passive instruments restore on resume.")
                    .font(.caption)
                    .foregroundStyle(LabTheme.secondaryText)
            }
            Spacer()
            Button("Resume") { lifecycle.toggleMasterPause() }
                .font(.caption.weight(.bold))
                .padding(.horizontal, 12)
                .frame(minHeight: 34)
                .background(LabTheme.emerald)
                .foregroundStyle(.white)
                .clipShape(Capsule())
        }
        .padding(12)
        .background(LabTheme.amber.opacity(0.10))
        .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(LabTheme.amber.opacity(0.35), lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
    }

    private var emptyFilteredState: some View {
        let noneVisible = validVisibleCount() == 0
        return VStack(spacing: 12) {
            Image(systemName: noneVisible ? "square.grid.2x2" : "line.3.horizontal.decrease.circle")
                .font(.largeTitle)
                .foregroundStyle(LabTheme.cobalt)
            Text(noneVisible ? "All Instruments Hidden" : "No Matching Instruments")
                .font(.headline)
                .foregroundStyle(LabTheme.primaryText)
            Text(noneVisible ? "Open Arrange & Toggle to choose which instruments appear." : "Try clearing your search or choosing All in the filter menu.")
                .font(.subheadline)
                .foregroundStyle(LabTheme.secondaryText)
                .multilineTextAlignment(.center)
            Button {
                if noneVisible {
                    activeSheet = .customize
                } else {
                    searchText = ""
                    activeFilter = .all
                }
            } label: {
                Text(noneVisible ? "Arrange Instruments" : "Show All")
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

// MARK: - Self-observing Status Line (keeps 20 Hz ticks off DashboardView)

private struct DashboardStatusLine: View {
    @ObservedObject var atomicTime: AtomicTimeManager
    @ObservedObject var power: PowerTelemetryManager
    @ObservedObject var compute: ComputeProMotionEngine
    @ObservedObject var motion: MotionHub
    @ObservedObject var recorder: TelemetryRecorderManager
    let visibleCount: Int
    let totalCount: Int

    private static let timeFormatter: DateFormatter = {
        let f = DateFormatter()
        f.dateFormat = "HH:mm:ss"
        return f
    }()

    var body: some View {
        HStack(spacing: 5) {
            if recorder.isRecording {
                Circle()
                    .fill(LabTheme.crimson)
                    .frame(width: 7, height: 7)
                Text("REC \(recorder.samples.count)")
                    .foregroundStyle(LabTheme.crimson)
                Text("·")
            }
            Text(Self.timeFormatter.string(from: atomicTime.atomicDate))
                .foregroundStyle(atomicTime.isSynced ? LabTheme.primaryText : LabTheme.amber)
            Text("·")
            Text("\(power.batteryPercent)%")
                .foregroundStyle(power.isChargingOrFull ? LabTheme.emerald : LabTheme.primaryText)
            Text("·")
            Text(power.thermalStateText)
                .foregroundStyle(power.thermalLevelIndex == 0 ? LabTheme.secondaryText : power.thermalColor)
            Text("·")
            Text("\(compute.liveRefreshHz) Hz")
                .foregroundStyle(LabTheme.secondaryText)
            if motion.isActive {
                Text("· \(Int(motion.effectiveDeviceMotionHz)) Hz IMU")
                    .foregroundStyle(LabTheme.secondaryText)
                    .lineLimit(1)
            }
        }
        .font(.caption2.monospacedDigit().weight(.semibold))
        .foregroundStyle(LabTheme.secondaryText)
        .lineLimit(1)
        .minimumScaleFactor(0.75)
        .accessibilityLabel("Status \(power.batteryPercent) percent, \(power.thermalStateText), \(compute.liveRefreshHz) hertz, \(visibleCount) of \(totalCount) instruments")
    }
}

// MARK: - Isolated 1 Hz Ticker

private struct DashboardSlowTicker: View {
    let environment: AppEnvironment
    @ObservedObject var lifecycle: LifecycleCoordinator
    let isSceneActive: Bool

    private let slowTick = Timer.publish(every: 1.0, on: .main, in: .common).autoconnect()

    var body: some View {
        Color.clear
            .frame(width: 0, height: 0)
            .onReceive(slowTick) { _ in
                guard !lifecycle.isAllPaused, isSceneActive else { return }
                environment.temperature.recordThermalEnvelope(
                    stateIndex: environment.power.thermalLevelIndex,
                    batteryTempC: environment.power.batteryTempC
                )
                environment.refreshSatelliteGeometry()
            }
    }
}

// MARK: - Compact Launcher Tile

private struct DashboardTileView: View {
    let title: String
    let subtitle: String
    let symbol: String
    let isActive: Bool
    let isUnavailable: Bool
    let badgeText: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top) {
                Image(systemName: symbol)
                    .font(.body.weight(.semibold))
                    .foregroundStyle(isUnavailable ? LabTheme.secondaryText : LabTheme.cobalt)
                    .frame(width: 34, height: 34)
                    .background((isUnavailable ? LabTheme.secondaryText : LabTheme.cobalt).opacity(0.10))
                    .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))

                Spacer()

                if isActive {
                    Circle()
                        .fill(LabTheme.emerald)
                        .frame(width: 8, height: 8)
                        .padding(.top, 4)
                        .accessibilityLabel("Active")
                } else if let badgeText {
                    Text(badgeText)
                        .font(.caption2.monospaced().weight(.bold))
                        .foregroundStyle(LabTheme.secondaryText)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(LabTheme.wellSurface)
                        .clipShape(Capsule())
                }
            }

            VStack(alignment: .leading, spacing: 2) {
                Text(title)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(isUnavailable ? LabTheme.secondaryText : LabTheme.primaryText)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                Text(subtitle)
                    .font(.caption)
                    .foregroundStyle(LabTheme.secondaryText)
                    .lineLimit(1)
            }

            Spacer(minLength: 0)
        }
        .padding(12)
        .frame(maxWidth: .infinity, minHeight: 108, alignment: .topLeading)
        .background(LabTheme.cardSurface)
        .overlay(
            RoundedRectangle(cornerRadius: 14, style: .continuous)
                .stroke(isActive ? LabTheme.emerald.opacity(0.45) : LabTheme.hairline, lineWidth: 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
    }
}

// MARK: - Pushed Instrument Detail View

private struct SuiteTabOption: Identifiable, Hashable {
    let id: String
}

private struct InstrumentDetailView: View {
    let entry: DashboardEntry
    @ObservedObject var registry: InstrumentRegistry
    @ObservedObject var context: SharedSensorContext

    @State private var selectedTabID: String
    @State private var showInfoSheet: Bool = false

    init(entry: DashboardEntry, registry: InstrumentRegistry, context: SharedSensorContext) {
        self.entry = entry
        self.registry = registry
        self.context = context
        self._selectedTabID = State(initialValue: entry.memberIDs.first ?? "")
    }

    private var activePlugin: (any InstrumentPlugin)? {
        switch entry {
        case .single(let id):
            return registry.plugin(for: id)
        case .suite(_, let memberIDs):
            return registry.plugin(for: selectedTabID) ?? memberIDs.first.flatMap { registry.plugin(for: $0) }
        }
    }

    private var navTitle: String {
        switch entry {
        case .single(let id):
            return registry.plugin(for: id)?.title ?? "Instrument"
        case .suite(let suiteID, _):
            return registry.suites.first(where: { $0.id == suiteID })?.title ?? "Suite"
        }
    }

    private var disablesOuterScroll: Bool {
        activePlugin?.id == "plugin.touchAuth"
    }

    var body: some View {
        Group {
            if disablesOuterScroll {
                detailContent
                    .padding(16)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
            } else {
                ScrollView {
                    detailContent
                        .padding(16)
                }
            }
        }
        .background(LabTheme.canvas.ignoresSafeArea())
        .navigationTitle(navTitle)
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                if let plugin = activePlugin {
                    Button { showInfoSheet = true } label: {
                        Image(systemName: "info.circle")
                            .frame(minWidth: LabTheme.minTap, minHeight: LabTheme.minTap)
                    }
                    .accessibilityLabel("Technical Specs for \(plugin.title)")
                }
            }
        }
        .sheet(isPresented: $showInfoSheet) {
            if let plugin = activePlugin {
                PluginInfoSheet(plugin: plugin)
            }
        }
    }

    @ViewBuilder
    private var detailContent: some View {
        VStack(alignment: .leading, spacing: 14) {
            if case .suite(let suiteID, let memberIDs) = entry,
               let suite = registry.suites.first(where: { $0.id == suiteID }),
               memberIDs.count > 1 {
                let options = memberIDs.map(SuiteTabOption.init(id:))
                let binding = Binding<SuiteTabOption>(
                    get: { SuiteTabOption(id: selectedTabID) },
                    set: { selectedTabID = $0.id }
                )
                LabSegmentBar(
                    items: options,
                    selection: binding,
                    title: { opt in
                        suite.tabLabels[opt.id] ?? registry.plugin(for: opt.id)?.title ?? opt.id
                    },
                    accent: LabTheme.cobalt
                )
            }

            if let plugin = activePlugin {
                let tier = plugin.descriptor.validationTier
                let tierColor: Color = tier == .validated ? LabTheme.emerald : (tier == .simulation ? LabTheme.crimson : LabTheme.slate)
                HStack(spacing: 6) {
                    Text(tier.rawValue.uppercased())
                        .font(.caption2.monospaced().weight(.bold))
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(tierColor.opacity(0.12))
                        .foregroundStyle(tierColor)
                        .clipShape(Capsule())
                    Text(plugin.hardwareSource)
                        .font(.caption2.monospaced())
                        .foregroundStyle(LabTheme.secondaryText)
                        .lineLimit(1)
                    Spacer()
                }
                plugin.makeBody(compact: false, context: context)
                    .padding(14)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .background(LabTheme.cardSurface)
                    .overlay(RoundedRectangle(cornerRadius: 16, style: .continuous).stroke(LabTheme.hairline, lineWidth: 1))
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
            }
        }
    }
}
