import SwiftUI
import Foundation
import Combine
import CoreLocation
import CoreMotion
@preconcurrency import AVFoundation
import AVKit
import UIKit
import simd
import UniformTypeIdentifiers

// MARK: - App Entry Point

@main
struct iPhoneSensorHubApp: App {
    var body: some Scene {
        WindowGroup {
            SensorHubDashboardView()
                .preferredColorScheme(.light)
        }
    }
}

// MARK: - Dashboard Filter & Tab Enums

private enum DashboardFilter: String, CaseIterable, Identifiable {
    case all = "All"
    case active = "Live"
    case opticsVision = "Optics & AR"
    case acousticsDSP = "Acoustics"
    case motionPhysics = "Motion & Nav"
    case rfConnectivity = "RF & Net"
    case siliconSystem = "System"

    var id: String { rawValue }

    var category: InstrumentCategory? {
        switch self {
        case .all, .active:   return nil
        case .opticsVision:   return .opticsVision
        case .acousticsDSP:   return .acousticsDSP
        case .motionPhysics:  return .motionPhysics
        case .rfConnectivity: return .rfConnectivity
        case .siliconSystem:  return .siliconSystem
        }
    }
}

private enum PowerThermalTab: String, CaseIterable, Identifiable {
    case power = "Power & PMU"
    case thermal = "Thermal & Air"
    var id: String { rawValue }
}

private enum CameraLabTab: String, CaseIterable, Identifiable {
    case manual = "Photo / Long Exp"
    case proRAW = "ProRAW DNG"
    case bracket = "Macro Bracket"
    var id: String { rawValue }
}

private enum GNSSTrackTab: String, CaseIterable, Identifiable {
    case globe = "Globe & Fix"
    case gpx = "GPX & Waypts"
    case pdr = "Indoor PDR"
    var id: String { rawValue }
}

private enum MotionLabTab: String, CaseIterable, Identifiable {
    case overview = "Overview"
    case vibFFT = "Vib FFT"
    case magScope = "EMF Scope"
    case vario = "Vario / QNH"
    var id: String { rawValue }
}

private enum AcousticLabTab: String, CaseIterable, Identifiable {
    case fft = "48-Band FFT"
    case waterfall = "Waterfall"
    case lockIn = "Lock-In"
    case tuner = "Tuner"
    var id: String { rawValue }
}

private enum ComputeLabTab: String, CaseIterable, Identifiable {
    case live = "Live Telemetry"
    case bench = "GPU & vDSP"
    var id: String { rawValue }
}

// MARK: - Main Scientific Light Dashboard

struct SensorHubDashboardView: View {
    @Environment(\.scenePhase) private var scenePhase

    @StateObject private var layout = DashboardLayoutStore()
    @StateObject private var atomicTime = AtomicTimeManager()
    @StateObject private var power = PowerTelemetryManager()
    @StateObject private var temperature = TemperatureTelemetryManager()
    @StateObject private var location = LocationSensorManager()
    @StateObject private var optical = OpticalDepthManager()
    @StateObject private var manualCam = ManualCameraManager()
    @StateObject private var cameraExtras = CameraExtrasManager()
    @StateObject private var navTrack = NavigationTrackManager()
    @StateObject private var motion = MotionSensorManager()
    @StateObject private var motionLab = MotionLabAnalyzers()
    @StateObject private var headphone = HeadphoneMotionSensorManager()
    @StateObject private var audio = AudioSensorManager()
    @StateObject private var taptic = TapticResonanceManager()
    @StateObject private var sysRadio = SystemRadioManager()
    @StateObject private var computeBench = ComputeBenchManager()
    @StateObject private var radioScanner = RadioStationManager()
    @StateObject private var nfcRfid = NFCRFIDManager()
    @StateObject private var flashlight = FlashlightLabManager()
    @StateObject private var satellite = SatelliteRadarManager()
    @StateObject private var recorder = TelemetryRecorderManager()
    @StateObject private var logLibrary = LocalLogLibraryManager()
    @StateObject private var registry = InstrumentRegistry()
    @StateObject private var sharedContext = SharedSensorContext()

    @State private var isAllPaused: Bool = false
    @State private var pausedCoreState: (atomic: Bool, loc: Bool, mot: Bool, hp: Bool, varioAudio: Bool) = (true, true, true, false, false)
    @State private var activeFilter: DashboardFilter = .all
    @State private var searchText: String = ""

    @State private var showCustomizeSheet: Bool = false
    @State private var showRecorderSheet: Bool = false
    @State private var showDataViewerSheet: Bool = false
    @State private var showStarMapPage: Bool = false
    @State private var showFullscreenLiDAR: Bool = false
    @State private var showLightboxScreen: Bool = false
    @State private var showAppIconSheet: Bool = false
    @State private var showAllGuideSheet: Bool = false

    @State private var powerTab: PowerThermalTab = .power
    @State private var cameraTab: CameraLabTab = .manual
    @State private var gnssTab: GNSSTrackTab = .globe
    @State private var motionTab: MotionLabTab = .overview
    @State private var selectedIMUGraph: Int = 0
    @State private var acousticTab: AcousticLabTab = .fft
    @State private var computeTab: ComputeLabTab = .live
    @State private var globeLockToGPS: Bool = true
    @State private var manualGlobeLat: Double = 45.14
    @State private var manualGlobeLon: Double = -93.15

    private let slowTick = Timer.publish(every: 1.0, on: .main, in: .common).autoconnect()

    private var totalInstrumentCount: Int {
        SensorWidgetID.allCases.count + registry.plugins.count
    }

    private var filteredWidgets: [SensorWidgetConfig] {
        let query = searchText.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        return layout.visibleWidgets.filter { cfg in
            let meta = metadata(for: cfg.id)
            if activeFilter == .active {
                guard isInstrumentActive(cfg.id) else { return false }
            } else if let cat = activeFilter.category {
                guard meta.category == cat else { return false }
            }
            if !query.isEmpty {
                let haystack = "\(meta.title) \(meta.subtitle) \(meta.category.rawValue) \(meta.hardware)".lowercased()
                return haystack.contains(query)
            }
            return true
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                LazyVStack(spacing: 12) {
                    if isAllPaused {
                        pausedBanner
                    }

                    statusStrip

                    if !sharedContext.activeLeases.isEmpty {
                        activeHardwareStrip
                    }

                    categoryFilterBar

                    if filteredWidgets.isEmpty {
                        emptyFilteredState
                    } else {
                        ForEach(filteredWidgets) { config in
                            widgetView(for: config)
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
                    onToggleRecord: toggleRecording,
                    onOpenViewer: {
                        logLibrary.refreshFiles()
                        showRecorderSheet = false
                        showDataViewerSheet = true
                    }
                )
            }
            .sheet(isPresented: $showDataViewerSheet) {
                LocalDataViewerSheet(library: logLibrary)
            }
            .sheet(isPresented: $showAppIconSheet) {
                AppIconExporterSheet()
            }
            .sheet(isPresented: $showAllGuideSheet) {
                AllSensorsGuideSheet(registry: registry)
            }
            .fullScreenCover(isPresented: $showStarMapPage) {
                StarMapView(location: location, motion: motion, atomicTime: atomicTime)
            }
            .fullScreenCover(isPresented: $showFullscreenLiDAR) {
                LiDARFullscreenView(optical: optical)
            }
            .fullScreenCover(isPresented: $showLightboxScreen) {
                LightboxFullscreenView(flashlight: flashlight)
            }
            .onAppear {
                wireSharedContext()
                layout.syncPlugins(registry.plugins)
                motion.onVibrationSample = { [weak taptic] vibG in
                    taptic?.recordChassisVibration(vibG)
                }
                refreshSatelliteGeometry()
            }
            .onReceive(slowTick) { _ in
                guard !isAllPaused, scenePhase == .active else { return }
                temperature.recordThermalEnvelope(stateIndex: power.thermalLevelIndex, batteryTempC: power.batteryTempC)
                refreshSatelliteGeometry()
            }
            .onChange(of: scenePhase) { _, phase in
                handleScenePhaseChange(phase)
            }
        }
        .tint(LabTheme.cobalt)
    }

    private func wireSharedContext() {
        sharedContext.bindIfNeeded(
            atomicTime: atomicTime,
            location: location,
            motion: motion,
            power: power,
            temperature: temperature,
            sysRadio: sysRadio,
            audio: audio,
            optical: optical,
            manualCam: manualCam,
            flashlight: flashlight,
            radioScanner: radioScanner,
            nfcRfid: nfcRfid,
            recorder: recorder,
            logLibrary: logLibrary
        )
        optical.sharedContext = sharedContext
        manualCam.sharedContext = sharedContext
        cameraExtras.sharedContext = sharedContext
        navTrack.sharedContext = sharedContext
        motionLab.sharedContext = sharedContext
        audio.sharedContext = sharedContext
        radioScanner.sharedContext = sharedContext
        nfcRfid.sharedContext = sharedContext
        flashlight.sharedContext = sharedContext
    }

    private func refreshSatelliteGeometry() {
        satellite.updateGeometry(
            latDeg: location.latitude,
            lonDeg: location.longitude,
            date: atomicTime.atomicDate,
            phoneAzDeg: location.trueHeadingDeg ?? location.magneticHeadingDeg,
            phonePitchDeg: motion.pitchDeg
        )
    }

    private func handleScenePhaseChange(_ phase: ScenePhase) {
        switch phase {
        case .background:
            // Safety: turn off torch/strobe/camera/AR/mic/NFC/taptic when app moves to background.
            optical.setMode(.off)
            manualCam.stopCamera()
            cameraExtras.stopAll()
            flashlight.stopAll()
            audio.stop()
            motionLab.stopVarioAudio()
            radioScanner.stopPlayback()
            nfcRfid.stop()
            taptic.stopAll()
            sysRadio.proximityMonitoringEnabled = false
            registry.pauseForBackground(context: sharedContext)
        case .active:
            if !isAllPaused {
                if !atomicTime.isActive { atomicTime.start() }
                power.start()
                sysRadio.start()
                if !location.isActive { location.start() }
                if !motion.isActive { motion.start() }
            }
        default:
            break
        }
    }

    private func metadata(for id: String) -> (title: String, subtitle: String, icon: String, accent: Color, category: InstrumentCategory, hardware: String) {
        if let builtIn = SensorWidgetID(rawValue: id) {
            return (builtIn.title, builtIn.subtitle, builtIn.icon, builtIn.accent, builtIn.category, builtIn.hardwareSource)
        }
        if let plugin = registry.plugin(for: id) {
            return (plugin.title, plugin.subtitle, plugin.icon, plugin.accent, plugin.category, plugin.hardwareSource)
        }
        return (id, "Plugin", "puzzlepiece.extension", LabTheme.slate, .siliconSystem, "")
    }

    private func isInstrumentActive(_ id: String) -> Bool {
        if let builtIn = SensorWidgetID(rawValue: id) {
            switch builtIn {
            case .atomicTime:   return atomicTime.isActive
            case .powerThermal: return true
            case .opticalDepth: return optical.mode != .off
            case .manualCamera: return manualCam.isSessionRunning || cameraExtras.isCapturingRAW || cameraExtras.isBracketing
            case .gnssLocation: return location.isActive || navTrack.isRecordingTrack || navTrack.isPDRActive
            case .satellite:    return location.isActive && !satellite.trackedSatellites.isEmpty
            case .level:        return motion.isActive
            case .motionIMU:    return motion.isActive || motionLab.isVibFFTActive || motionLab.isMagScopeActive || motionLab.varioAudioEnabled
            case .headphoneIMU: return headphone.isActive
            case .acousticFFT:  return audio.isActive
            case .tapticLab:    return taptic.isContinuousActive || taptic.isMetronomeActive || taptic.isSweeping
            case .computeNet:   return computeBench.isRunning || !isAllPaused
            case .radiosBLE:    return radioScanner.playingStationID != nil || sysRadio.proximityMonitoringEnabled
            case .nfcRfid:      return nfcRfid.isSessionActive
            case .flashlight:   return flashlight.isAnyTorchModeActive
            }
        }
        if sharedContext.activePluginIDs.contains(id) { return true }
        return registry.plugin(for: id)?.isRunning ?? false
    }

    // MARK: Toolbars, Status Strip & Filter Controls

    private var leadingToolbarMenu: some View {
        Menu {
            Button { showCustomizeSheet = true } label: {
                Label("Arrange & Toggle Instruments...", systemImage: "square.grid.2x2")
            }

            Menu("Apply Instrument Preset") {
                ForEach(DashboardPreset.allCases) { preset in
                    Button(preset.rawValue) { layout.applyPreset(preset, plugins: registry.plugins) }
                }
            }

            Divider()

            Button {
                logLibrary.refreshFiles()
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
                if optical.mode != .lidarAR {
                    optical.setMode(.lidarAR)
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

            Button { toggleMasterPause() } label: {
                HStack(spacing: 4) {
                    Image(systemName: isAllPaused ? "play.fill" : "pause.fill")
                        .font(.system(size: 11, weight: .bold))
                    Text(isAllPaused ? "Resume" : "Pause")
                        .font(.system(size: 12, weight: .bold))
                }
                .padding(.horizontal, 10)
                .padding(.vertical, 7)
                .background(isAllPaused ? LabTheme.emerald : LabTheme.amber.opacity(0.16))
                .foregroundStyle(isAllPaused ? .white : LabTheme.amber)
                .clipShape(Capsule())
            }
            .accessibilityLabel(isAllPaused ? "Resume All Sensors" : "Pause All Sensors")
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
                Text("Hardware stopped safely. Passive monitors restore on resume.")
                    .font(.system(size: 11))
                    .foregroundStyle(LabTheme.secondaryText)
            }
            Spacer()
            Button("Resume") { toggleMasterPause() }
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
                    text: "\(sysRadio.liveRefreshHz) Hz",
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
                    text: "\(layout.visibleWidgets.count)/\(totalInstrumentCount)",
                    color: LabTheme.navy
                )
            }
            .padding(.vertical, 2)
        }
    }

    private var activeHardwareStrip: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(sharedContext.activeLeases) { lease in
                    Button {
                        withAnimation(.snappy(duration: 0.2)) {
                            sharedContext.stopOwner(lease.ownerID)
                        }
                    } label: {
                        HStack(spacing: 6) {
                            Circle()
                                .fill(lease.primaryResource.accent)
                                .frame(width: 7, height: 7)
                            Text("\(lease.badgeText) · \(lease.label)")
                                .font(.system(size: 11, weight: .bold, design: .monospaced))
                                .foregroundStyle(LabTheme.primaryText)
                            Image(systemName: "xmark.circle.fill")
                                .font(.system(size: 13))
                                .foregroundStyle(LabTheme.crimson)
                        }
                        .padding(.horizontal, 10)
                        .padding(.vertical, 6)
                        .background(lease.primaryResource.accent.opacity(0.10))
                        .overlay(Capsule().stroke(lease.primaryResource.accent.opacity(0.4), lineWidth: 1))
                        .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel("Stop \(lease.label)")
                }
            }
            .padding(.vertical, 2)
        }
    }

    private var categoryFilterBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: 8) {
                ForEach(DashboardFilter.allCases) { filter in
                    let isSelected = activeFilter == filter
                    let count = countForFilter(filter)
                    Button {
                        withAnimation(.snappy(duration: 0.2)) {
                            activeFilter = filter
                        }
                    } label: {
                        HStack(spacing: 5) {
                            Text(filter.rawValue)
                                .font(.system(size: 12, weight: isSelected ? .bold : .semibold))
                            Text("\(count)")
                                .font(.system(size: 10, weight: .bold, design: .monospaced))
                                .padding(.horizontal, 5)
                                .padding(.vertical, 1)
                                .background(isSelected ? Color.white.opacity(0.24) : LabTheme.wellSurface)
                                .clipShape(Capsule())
                        }
                        .padding(.horizontal, 12)
                        .padding(.vertical, 7)
                        .background(isSelected ? LabTheme.primaryText : LabTheme.cardSurface)
                        .foregroundStyle(isSelected ? .white : LabTheme.primaryText)
                        .overlay(Capsule().stroke(isSelected ? Color.clear : LabTheme.hairline, lineWidth: 1))
                        .clipShape(Capsule())
                    }
                    .buttonStyle(.plain)
                }
            }
            .padding(.vertical, 2)
        }
    }

    private func countForFilter(_ filter: DashboardFilter) -> Int {
        if filter == .all { return layout.visibleWidgets.count }
        if filter == .active { return layout.visibleWidgets.filter { isInstrumentActive($0.id) }.count }
        guard let cat = filter.category else { return 0 }
        return layout.visibleWidgets.filter { metadata(for: $0.id).category == cat }.count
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

    @ViewBuilder
    private func widgetView(for config: SensorWidgetConfig) -> some View {
        if let builtIn = SensorWidgetID(rawValue: config.id) {
            switch builtIn {
            case .atomicTime:   atomicTimeCard(compact: config.isCompact)
            case .powerThermal: powerThermalCard(compact: config.isCompact)
            case .opticalDepth: opticalDepthCard(compact: config.isCompact)
            case .manualCamera: manualCameraCard(compact: config.isCompact)
            case .gnssLocation: gnssLocationCard(compact: config.isCompact)
            case .satellite:    satelliteCard(compact: config.isCompact)
            case .level:        levelCard(compact: config.isCompact)
            case .motionIMU:    motionAndBarometerCard(compact: config.isCompact)
            case .headphoneIMU: headphoneIMUCard(compact: config.isCompact)
            case .acousticFFT:  acousticAnalyzerCard(compact: config.isCompact)
            case .tapticLab:    tapticResonanceCard(compact: config.isCompact)
            case .computeNet:   computeAndNetworkCard(compact: config.isCompact)
            case .radiosBLE:    radiosAndSystemCard(compact: config.isCompact)
            case .nfcRfid:      nfcRfidCard(compact: config.isCompact)
            case .flashlight:   flashlightCard(compact: config.isCompact)
            }
        } else if let plugin = registry.plugin(for: config.id) {
            PluginWidgetCard(
                plugin: plugin,
                layout: layout,
                context: sharedContext,
                isCompact: config.isCompact
            )
        }
    }

    // MARK: Card 1 — Atomic Time, Sun, Moon & Sky Planetarium (Merged)

    private func atomicTimeCard(compact: Bool) -> some View {
        WidgetCard(id: .atomicTime, layout: layout, isActive: atomicTime.isActive, onStop: { atomicTime.stop() }) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(alignment: .center) {
                    VStack(alignment: .leading, spacing: 3) {
                        Text(LabFormatters.localClock.string(from: atomicTime.atomicDate))
                            .font(.system(size: 28, weight: .bold, design: .monospaced))
                            .monospacedDigit()
                            .foregroundStyle(LabTheme.primaryText)
                            .minimumScaleFactor(0.75)
                            .lineLimit(1)
                        Text("UTC \(LabFormatters.utcClock.string(from: atomicTime.atomicDate))")
                            .font(.system(size: 11.5, design: .monospaced))
                            .monospacedDigit()
                            .foregroundStyle(LabTheme.cobalt)
                    }
                    Spacer()
                    Button {
                        if !atomicTime.isActive { atomicTime.start() } else { atomicTime.syncNow() }
                    } label: {
                        Label("Sync", systemImage: "arrow.clockwise")
                    }
                    .buttonStyle(LabActionButtonStyle(color: LabTheme.cobalt))
                }

                if !compact {
                    HStack(spacing: 8) {
                        MetricCell(label: "CLOCK DRIFT", value: String(format: "%+.1f ms", atomicTime.offsetMs))
                        MetricCell(label: "NETWORK RTT", value: String(format: "%.1f ms", atomicTime.roundTripMs))
                        MetricCell(label: "STRATUM", value: atomicTime.stratum > 0 ? "L\(atomicTime.stratum)" : "--")
                    }

                    Text(atomicTime.syncStatus)
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(LabTheme.secondaryText)

                    if let sun = location.solarPosition {
                        HStack(spacing: 8) {
                            MetricCell(label: "SOLAR ELEV", value: String(format: "%.1f°", sun.elevationDeg))
                            MetricCell(label: "SOLAR AZ", value: String(format: "%.1f°", sun.azimuthDeg))
                            MetricCell(label: "SKY PHASE", value: sun.phaseLabel)
                        }
                    }

                    moonPhaseStrip

                    Button { showStarMapPage = true } label: {
                        Label("Launch Celestial Sky Map", systemImage: "star.circle.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(LabActionButtonStyle(color: LabTheme.navy, isActive: true))
                }
            }
        }
    }

    private var moonPhaseStrip: some View {
        let moon = location.moonTelemetry
        let posText: String = {
            if let az = moon.azimuthDeg, let el = moon.elevationDeg {
                return String(format: "Az %.0f° | El %+.1f°", az, el)
            }
            return "Awaiting GPS"
        }()

        return HStack(spacing: 12) {
            Image(systemName: moon.sfSymbol)
                .font(.system(size: 22))
                .foregroundStyle(LabTheme.navy)
                .frame(width: 38, height: 38)
                .background(LabTheme.cardSurface)
                .overlay(Circle().stroke(LabTheme.hairline, lineWidth: 1))
                .clipShape(Circle())

            VStack(alignment: .leading, spacing: 2) {
                Text(moon.phaseName)
                    .font(.system(size: 13, weight: .bold))
                    .foregroundStyle(LabTheme.primaryText)
                Text(String(format: "Illum %.1f%% | Age %.1f d | %@", moon.illuminationPct, moon.ageDays, posText))
                    .font(.system(size: 10.5, design: .monospaced))
                    .foregroundStyle(LabTheme.secondaryText)
            }
            Spacer(minLength: 0)
        }
        .padding(10)
        .background(LabTheme.wellSurface)
        .overlay(RoundedRectangle(cornerRadius: 10, style: .continuous).stroke(LabTheme.hairline, lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 10, style: .continuous))
    }

    // MARK: Card 2 — Power, PMU & Thermal (Merged)

    private func powerThermalCard(compact: Bool) -> some View {
        let wattValueText: String = {
            if let w = power.netWatts { return String(format: "%+.2f W", w) }
            if let ceilW = power.estimatedUpperBoundW { return String(format: "< %.1f W", ceilW) }
            return "-- W"
        }()

        return WidgetCard(id: .powerThermal, layout: layout, isActive: true) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 8) {
                    MetricCell(label: "BATTERY", value: "\(power.batteryPercent)% · \(power.batteryStateText)")
                    MetricCell(label: power.isDirectPMUAvailable ? "NET WATTS" : "EST WATTS", value: wattValueText)
                    MetricCell(label: "THERMAL", value: power.thermalStateText, accent: power.thermalColor)
                }

                if !compact {
                    LabSegmentBar(items: PowerThermalTab.allCases, selection: $powerTab, title: \.rawValue, accent: powerTab == .power ? LabTheme.emerald : LabTheme.crimson)

                    if powerTab == .power {
                        powerDetailRows
                        SparklineChartView(
                            values: power.wattageHistory,
                            color: LabTheme.emerald,
                            title: power.isDirectPMUAvailable ? "LIVE PMU POWER (WATTS)" : "ESTIMATED POWER RATE (WATTS)",
                            unit: "W"
                        )
                        Text(power.pmuAccessMode)
                            .font(.system(size: 10.5, design: .monospaced))
                            .foregroundStyle(LabTheme.secondaryText)
                    } else {
                        HStack(spacing: 8) {
                            MetricCell(label: "INTERNAL PROBE", value: power.batteryTempC != nil ? temperature.formatTemp(power.batteryTempC) : "Sandboxed")
                            MetricCell(label: "LOCAL AIR", value: temperature.formatTemp(temperature.ambientTempC))
                            MetricCell(label: "FEELS LIKE", value: temperature.formatTemp(temperature.apparentTempC))
                        }
                        HStack(spacing: 8) {
                            MetricCell(label: "DIE ENVELOPE", value: temperature.estimatedDieEnvelopeRangeC(for: power.thermalLevelIndex))
                            MetricCell(label: "DEW POINT", value: temperature.formatTemp(temperature.dewPointC))
                        }
                        HStack(spacing: 8) {
                            MetricCell(label: "HUMIDITY", value: temperature.relativeHumidityPct.map { String(format: "%.0f%%", $0) } ?? "--")
                            MetricCell(label: "STATION PRESS", value: temperature.stationPressureHPa.map { String(format: "%.1f hPa", $0) } ?? "--")
                        }
                        HStack(spacing: 8) {
                            Button {
                                temperature.fetchLocalAmbientTemperature(lat: location.latitude, lon: location.longitude)
                            } label: {
                                Label(temperature.isFetchingAmbient ? "Querying..." : "Fetch Local Air Temp", systemImage: "cloud.sun")
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(LabActionButtonStyle(color: LabTheme.crimson))
                            .disabled(temperature.isFetchingAmbient)

                            Button(temperature.useFahrenheit ? "°F" : "°C") {
                                temperature.useFahrenheit.toggle()
                            }
                            .buttonStyle(LabActionButtonStyle(color: LabTheme.slate))
                        }
                        SparklineChartView(
                            values: temperature.thermalEnvelopeHistory,
                            color: power.thermalColor,
                            title: power.batteryTempC != nil ? "INTERNAL BATTERY TEMP (C)" : "THERMAL STATE INDEX (0-3)",
                            unit: power.batteryTempC != nil ? "C" : "lvl"
                        )
                        Text(temperature.ambientStatusText)
                            .font(.system(size: 10.5, design: .monospaced))
                            .foregroundStyle(LabTheme.secondaryText)
                    }
                }
            }
        }
    }

    private var powerDetailRows: some View {
        let voltText = power.voltageV.map { String(format: "%.2f V", $0) } ?? "--"
        let ampText = power.amperageA.map { String(format: "%+.2f A", $0) } ?? "--"
        let tempText = power.batteryTempC.map { temperature.formatTemp($0) } ?? (power.isLowPowerMode ? "Low Power ON" : "Std Mode")
        let adapterOrTimer = power.adapterWatts.map { String(format: "%.0f W PD", $0) } ?? "\(power.stepElapsedSec)s step"
        let cycleOrEta = power.cycleCount.map { "\($0) cycles" } ?? power.estimatedTimeRemainingText

        return HStack(spacing: 8) {
            MetricCell(label: power.isDirectPMUAvailable ? "VOLT / AMP" : "STEP TIMER", value: power.isDirectPMUAvailable ? "\(voltText) / \(ampText)" : adapterOrTimer)
            MetricCell(label: power.isDirectPMUAvailable ? "BATT TEMP" : "POWER MODE", value: tempText)
            MetricCell(label: power.isDirectPMUAvailable ? "CYCLES" : "EST TIME", value: cycleOrEta)
        }
    }

    // MARK: Card 3 — LiDAR Depth, Lux & Light Meter

    private func opticalDepthCard(compact: Bool) -> some View {
        WidgetCard(id: .opticalDepth, layout: layout, isActive: optical.mode != .off, onStop: { optical.setMode(.off) }) {
            VStack(alignment: .leading, spacing: 12) {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(OpticalMode.allCases) { m in
                            Button {
                                withAnimation(.snappy(duration: 0.18)) {
                                    optical.setMode(m)
                                }
                            } label: {
                                Text(m.rawValue)
                                    .font(.system(size: 12, weight: optical.mode == m ? .bold : .semibold))
                                    .padding(.horizontal, 12)
                                    .frame(minHeight: 34)
                                    .background(optical.mode == m ? LabTheme.teal : LabTheme.wellSurface)
                                    .foregroundStyle(optical.mode == m ? .white : LabTheme.primaryText)
                                    .overlay(RoundedRectangle(cornerRadius: 8).stroke(optical.mode == m ? Color.clear : LabTheme.hairline, lineWidth: 1))
                                    .clipShape(RoundedRectangle(cornerRadius: 8))
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }

                Text(optical.statusText)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(LabTheme.secondaryText)

                if !compact {
                    switch optical.mode {
                    case .lidarAR:
                        lidarDepthAndScanSection
                    case .photometerSweep, .multiCamDual:
                        photometerSection
                    case .lightMeter:
                        lightMeterSection
                    case .trueDepthFace:
                        trueDepthFaceSection
                    case .off:
                        EmptyView()
                    }
                }
            }
        }
    }

    private var lidarDepthAndScanSection: some View {
        VStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: 12, style: .continuous)
                    .fill(Color(red: 0.08, green: 0.10, blue: 0.13))
                    .frame(height: 230)

                if let img = optical.depthBitmap {
                    Image(uiImage: img)
                        .resizable()
                        .aspectRatio(contentMode: .fit)
                        .frame(maxWidth: .infinity, maxHeight: 222)
                        .clipShape(RoundedRectangle(cornerRadius: 10))
                } else {
                    Text("Awaiting LiDAR Float32 Depth Frames...")
                        .font(.system(size: 12, design: .monospaced))
                        .foregroundStyle(.white.opacity(0.75))
                }

                VStack(spacing: 6) {
                    ZStack {
                        Circle().strokeBorder(Color.white, lineWidth: 1.5).frame(width: 26, height: 26)
                        Rectangle().fill(Color.white).frame(width: 10, height: 1.5)
                        Rectangle().fill(Color.white).frame(width: 1.5, height: 10)
                    }
                    if let c = optical.centerDistanceM {
                        Text(String(format: "%.2f m (%d mm)", c, Int((c * 1000).rounded())))
                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                            .padding(.horizontal, 10)
                            .padding(.vertical, 4)
                            .background(Color.black.opacity(0.78))
                            .foregroundStyle(.white)
                            .clipShape(RoundedRectangle(cornerRadius: 6))
                    }
                }

                VStack {
                    HStack {
                        Spacer()
                        Button { showFullscreenLiDAR = true } label: {
                            Label("Fullscreen", systemImage: "arrow.up.left.and.arrow.down.right")
                                .font(.system(size: 11, weight: .bold))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(Color.black.opacity(0.72))
                                .foregroundStyle(.white)
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                        }
                    }
                    Spacer()
                }
                .padding(10)
            }

            lidarBottomMetrics

            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("3D OBJECT SCANNER (POINT CLOUD)")
                        .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                        .foregroundStyle(LabTheme.teal)
                    Spacer()
                    Text("\(optical.scannedPointCount) pts")
                        .font(.system(size: 12, weight: .bold, design: .monospaced))
                        .monospacedDigit()
                        .foregroundStyle(LabTheme.primaryText)
                }

                HStack {
                    Text(String(format: "Max Range: %.1f m", optical.scanMaxRangeM))
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(LabTheme.secondaryText)
                    Slider(value: $optical.scanMaxRangeM, in: 0.5...5.0, step: 0.25)
                }

                HStack(spacing: 8) {
                    Button {
                        if optical.isScanning3D { optical.stop3DObjectScan() } else { optical.start3DObjectScan() }
                    } label: {
                        Label(optical.isScanning3D ? "Stop Scan" : "Start 3D Scan", systemImage: optical.isScanning3D ? "stop.circle.fill" : "cube.transparent")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(LabActionButtonStyle(color: optical.isScanning3D ? LabTheme.crimson : LabTheme.teal, isActive: true))

                    Button("Clear") { optical.clear3DScan() }
                        .buttonStyle(LabActionButtonStyle(color: LabTheme.slate))
                }

                HStack(spacing: 6) {
                    ForEach(PointCloudExportFormat.allCases) { fmt in
                        Button(fmt.rawValue) { optical.exportPointCloud(format: fmt) }
                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                            .frame(maxWidth: .infinity, minHeight: 36)
                            .background(optical.selectedExportFormat == fmt ? LabTheme.cobalt.opacity(0.14) : LabTheme.cardSurface)
                            .foregroundStyle(optical.selectedExportFormat == fmt ? LabTheme.cobalt : LabTheme.primaryText)
                            .overlay(RoundedRectangle(cornerRadius: 8).stroke(LabTheme.hairline, lineWidth: 1))
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                            .disabled(optical.scannedPointCount == 0)
                    }
                }

                Text(optical.scanStatusText)
                    .font(.system(size: 10.5, design: .monospaced))
                    .foregroundStyle(LabTheme.secondaryText)

                if let url = optical.exportedScanURL {
                    ShareLink(item: url) {
                        Label("Share \(url.lastPathComponent)", systemImage: "square.and.arrow.up")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(LabActionButtonStyle(color: LabTheme.emerald, isActive: true))
                }
            }
            .padding(12)
            .background(LabTheme.wellSurface)
            .overlay(RoundedRectangle(cornerRadius: 12, style: .continuous).stroke(LabTheme.hairline, lineWidth: 1))
            .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        }
    }

    private var lidarBottomMetrics: some View {
        let nearText = optical.minDistanceM.map { String(format: "%.2f m", $0) } ?? "--"
        let farText = optical.maxDistanceM.map { String(format: "%.2f m", $0) } ?? "--"
        let lightText = optical.arAmbientLumens.map { String(format: "%.0f lm", $0) } ?? "--"
        let kelvinVal = optical.arColorTempKelvin
        let kelvinText = kelvinVal.map { String(format: "%.0f K", $0) } ?? "--"
        let miredText = kelvinVal.map { String(format: "%.0f MK-1", 1_000_000.0 / Swift.max($0, 1000.0)) } ?? "--"

        return VStack(spacing: 8) {
            HStack(spacing: 8) {
                MetricCell(label: "NEAREST", value: nearText)
                MetricCell(label: "FARTHEST", value: farText)
                MetricCell(label: "AR LIGHT", value: lightText)
            }
            HStack(spacing: 8) {
                MetricCell(label: "COLOR TEMP", value: kelvinText)
                MetricCell(label: "MIREDS", value: miredText)
                MetricCell(label: "SPECTRUM", value: kelvinDescriptor(kelvinVal ?? 5500))
            }
        }
    }

    private var lightMeterSection: some View {
        let res = optical.computedExposureResult()
        let lux = optical.activeLuxForLightMeter

        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                MetricCell(label: "MEASURED LUX", value: formatLux(lux))
                MetricCell(label: "EV100", value: String(format: "%.2f EV", res.ev100))
            }
            HStack(spacing: 8) {
                exposureSolutionBox(title: "ISO", value: "\(Int(res.iso.rounded()))", isSolved: optical.lightMeterPriority == .isoPriority)
                exposureSolutionBox(title: "SHUTTER", value: OpticalDepthManager.formatShutter(res.shutter), isSolved: optical.lightMeterPriority == .aperturePriority)
                exposureSolutionBox(title: "F-STOP", value: String(format: "f/%.1f", res.aperture), isSolved: optical.lightMeterPriority == .shutterPriority)
            }
            LabSegmentBar(items: LightMeterPriority.allCases, selection: $optical.lightMeterPriority, title: \.rawValue, accent: LabTheme.teal)
            VStack(alignment: .leading, spacing: 10) {
                if optical.lightMeterPriority != .isoPriority {
                    parameterChipStrip(label: "TARGET ISO: \(Int(optical.meterISO))", values: OpticalDepthManager.standardISOs, active: optical.meterISO, format: { "\(Int($0))" }, onPick: { optical.meterISO = $0 })
                }
                if optical.lightMeterPriority != .shutterPriority {
                    parameterChipStrip(label: String(format: "TARGET APERTURE: f/%.1f", optical.meterAperture), values: OpticalDepthManager.standardApertures, active: optical.meterAperture, format: { String(format: "f/%.1f", $0) }, onPick: { optical.meterAperture = $0 })
                }
                if optical.lightMeterPriority != .aperturePriority {
                    parameterChipStrip(label: "TARGET SHUTTER: \(OpticalDepthManager.formatShutter(optical.meterShutterSeconds))", values: OpticalDepthManager.standardShutters, active: optical.meterShutterSeconds, format: { OpticalDepthManager.formatShutter($0) }, onPick: { optical.meterShutterSeconds = $0 })
                }
                HStack {
                    Text(String(format: "EV Comp: %+.1f", optical.meterEVComp)).font(.system(size: 11, weight: .bold, design: .monospaced))
                    Slider(value: $optical.meterEVComp, in: -3.0...3.0, step: 0.33)
                }
                Toggle("Manual Lux Override", isOn: $optical.meterUseManualLux).font(.system(size: 12, weight: .semibold))
                if optical.meterUseManualLux {
                    HStack {
                        Text(formatLux(optical.meterManualLux)).font(.system(size: 11, design: .monospaced)).frame(width: 72, alignment: .leading)
                        Slider(value: $optical.meterManualLux, in: 1...50000)
                    }
                }
            }
        }
    }

    private func parameterChipStrip(label: String, values: [Double], active: Double, format: @escaping (Double) -> String, onPick: @escaping (Double) -> Void) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(label).font(.system(size: 10.5, weight: .bold, design: .monospaced)).foregroundStyle(LabTheme.secondaryText)
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(values, id: \.self) { val in
                        Button(format(val)) { onPick(val) }
                            .font(.system(size: 11.5, weight: .bold, design: .monospaced))
                            .padding(.horizontal, 10)
                            .frame(minHeight: 32)
                            .background(abs(active - val) < 1e-6 ? LabTheme.cobalt : LabTheme.wellSurface)
                            .foregroundStyle(abs(active - val) < 1e-6 ? .white : LabTheme.primaryText)
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                    }
                }
            }
        }
    }

    private func exposureSolutionBox(title: String, value: String, isSolved: Bool) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(isSolved ? "\(title) (CALC)" : title)
                .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                .foregroundStyle(isSolved ? .white.opacity(0.85) : LabTheme.secondaryText)
            Text(value)
                .font(.system(size: 17, weight: .bold, design: .monospaced))
                .monospacedDigit()
                .foregroundStyle(isSolved ? .white : LabTheme.primaryText)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .padding(10)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(isSolved ? LabTheme.teal : LabTheme.wellSurface)
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(isSolved ? LabTheme.teal : LabTheme.hairline, lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 10))
    }

    private var photometerSection: some View {
        let orderedIDs = ["back-wide", "back-ultra", "back-tele", "front-true"]
        return VStack(alignment: .leading, spacing: 10) {
            Text("ACTIVE LENS: \(optical.activeSweepLensName)")
                .font(.system(size: 11, weight: .bold, design: .monospaced))
                .foregroundStyle(LabTheme.teal)
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                ForEach(orderedIDs, id: \.self) { id in photometerLensTile(id: id) }
            }
        }
    }

    @ViewBuilder
    private func photometerLensTile(id: String) -> some View {
        if let r = optical.lensReadings[id] {
            let shutterDenom = 1.0 / Swift.max(r.shutterSeconds, 1e-6)
            VStack(alignment: .leading, spacing: 4) {
                HStack {
                    Circle().fill(kelvinSwatchColor(Double(r.kelvin))).frame(width: 9, height: 9).overlay(Circle().stroke(LabTheme.hairline, lineWidth: 1))
                    Text(r.label).font(.system(size: 12, weight: .bold)).foregroundStyle(LabTheme.primaryText).lineLimit(1)
                    Spacer()
                    Text(r.positionLabel).font(.system(size: 9.5, weight: .bold, design: .monospaced)).foregroundStyle(LabTheme.teal)
                }
                Text(formatLux(r.lux)).font(.system(size: 16, weight: .bold, design: .monospaced)).foregroundStyle(LabTheme.cobalt)
                Text(String(format: "%.1f fc | EV %.1f | ISO %.0f", r.footCandles, r.ev100, r.iso)).font(.system(size: 9.5, design: .monospaced)).foregroundStyle(LabTheme.secondaryText).lineLimit(1)
                Text(String(format: "%.0fK | Tint %+.0f | %.0f MK-1", r.kelvin, r.tint, r.mireds)).font(.system(size: 9.5, design: .monospaced)).foregroundStyle(LabTheme.teal).lineLimit(1)
                Text(String(format: "RGB %.1f/%.1f/%.1f | 1/%.0fs", r.redGain, r.greenGain, r.blueGain, shutterDenom)).font(.system(size: 9.5, design: .monospaced)).foregroundStyle(LabTheme.secondaryText).lineLimit(1)
            }
            .padding(10)
            .background(LabTheme.wellSurface)
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(LabTheme.hairline, lineWidth: 1))
            .clipShape(RoundedRectangle(cornerRadius: 10))
        } else {
            VStack(alignment: .leading, spacing: 4) {
                Text(id).font(.system(size: 12, weight: .bold))
                Text("Sampling...").font(.system(size: 10.5, design: .monospaced)).foregroundStyle(LabTheme.secondaryText)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(10)
            .background(LabTheme.wellSurface)
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(LabTheme.hairline, lineWidth: 1))
            .clipShape(RoundedRectangle(cornerRadius: 10))
        }
    }

    private var trueDepthFaceSection: some View {
        let distText = optical.faceDistanceMM.map { String(format: "%.0f mm (%.1f cm)", $0, $0 / 10.0) } ?? "--"
        let gazeText = String(format: "X:%+.2f Y:%+.2f", optical.gazeVector.x, optical.gazeVector.y)
        let kelvinText = optical.arColorTempKelvin.map { String(format: "%.0f K", $0) } ?? "--"

        return VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                MetricCell(label: "EYE DISTANCE", value: optical.faceDetected ? distText : "No Face")
                MetricCell(label: "GAZE VECTOR", value: optical.faceDetected ? gazeText : "--")
                MetricCell(label: "AMBIENT K", value: kelvinText)
            }
            if !optical.blendshapes.isEmpty {
                LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                    ForEach(optical.blendshapes) { shape in
                        VStack(alignment: .leading, spacing: 4) {
                            HStack {
                                Text(shape.label).font(.system(size: 11, weight: .semibold)).foregroundStyle(LabTheme.primaryText)
                                Spacer()
                                Text("\(Int((shape.value * 100).rounded()))%").font(.system(size: 11, design: .monospaced)).foregroundStyle(LabTheme.teal)
                            }
                            ProgressView(value: Double(shape.value), total: 1.0).tint(LabTheme.teal)
                        }
                        .padding(9)
                        .background(LabTheme.wellSurface)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                    }
                }
            }
        }
    }

    // MARK: Card 4 — Manual Camera, ProRAW DNG & Macro Focus-Bracket Lab (Merged)

    private func manualCameraCard(compact: Bool) -> some View {
        let anyActive = manualCam.isSessionRunning || cameraExtras.isCapturingRAW || cameraExtras.isBracketing
        return WidgetCard(id: .manualCamera, layout: layout, isActive: anyActive, onStop: {
            manualCam.stopCamera()
            cameraExtras.stopAll()
        }) {
            VStack(alignment: .leading, spacing: 12) {
                LabSegmentBar(items: CameraLabTab.allCases, selection: $cameraTab, title: \.rawValue, accent: LabTheme.slate)

                if !compact {
                    switch cameraTab {
                    case .manual: manualPhotoBenchSection
                    case .proRAW: proRAWInspectorSection
                    case .bracket: macroFocusBracketSection
                    }
                } else {
                    Text(cameraTab == .manual ? manualCam.statusText : (cameraTab == .proRAW ? cameraExtras.rawStatusText : cameraExtras.bracketStatusText))
                        .font(.system(size: 11, design: .monospaced))
                        .foregroundStyle(LabTheme.secondaryText)
                }
            }
        }
    }

    private var manualPhotoBenchSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(manualCam.statusText)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(LabTheme.secondaryText)
                    .lineLimit(2)
                Spacer()
                Button(manualCam.isSessionRunning ? "Stop" : "Open Cam") {
                    if manualCam.isSessionRunning { manualCam.stopCamera() } else { manualCam.startCamera() }
                }
                .buttonStyle(LabActionButtonStyle(color: manualCam.isSessionRunning ? LabTheme.crimson : LabTheme.slate, isActive: manualCam.isSessionRunning, filledWhenInactive: true))
            }
            if manualCam.isSessionRunning {
                VolumeShutterBridge(isEnabled: true) {
                    manualCam.capturePhoto(currentLocation: location.lastLocation)
                }
                .frame(width: 0, height: 0)
            }

            ZStack {
                if manualCam.isSessionRunning {
                    CameraPreviewView(session: manualCam.captureSession)
                        .frame(height: 210)
                        .clipShape(RoundedRectangle(cornerRadius: 12))
                } else {
                    RoundedRectangle(cornerRadius: 12)
                        .fill(LabTheme.wellSurface)
                        .frame(height: 110)
                        .overlay(Text("Tap Open Cam to engage Manual Photonic Bench").font(.system(size: 12, design: .monospaced)).foregroundStyle(LabTheme.secondaryText))
                }
                if manualCam.isCapturing {
                    VStack(spacing: 6) {
                        ProgressView(value: manualCam.captureProgress).tint(.white).frame(width: 140)
                        Text(manualCam.longExposureStackEnabled ? "Stacking Long Exposure..." : "Capturing...").font(.system(size: 11, weight: .bold, design: .monospaced)).foregroundStyle(.white)
                    }
                    .padding(12)
                    .background(Color.black.opacity(0.75))
                    .clipShape(RoundedRectangle(cornerRadius: 10))
                }
            }

            LabSegmentBar(items: ManualCameraLens.allCases, selection: Binding(get: { manualCam.selectedLens }, set: { manualCam.selectLens($0) }), title: \.rawValue, accent: LabTheme.slate)

            HStack(spacing: 8) {
                MetricCell(label: "NATIVE F-STOP", value: String(format: "f/%.2f (Fixed)", manualCam.physicalAperture))
                VStack(alignment: .leading, spacing: 4) {
                    Text("FLASH").font(.system(size: 9.5, weight: .bold, design: .monospaced)).foregroundStyle(LabTheme.secondaryText)
                    LabSegmentBar(items: ManualFlashSetting.allCases, selection: $manualCam.flashMode, title: \.rawValue, accent: LabTheme.amber)
                }
            }

            VStack(alignment: .leading, spacing: 8) {
                Toggle("Manual Shutter & ISO", isOn: $manualCam.manualExposureEnabled)
                    .font(.system(size: 12, weight: .bold))
                    .onChange(of: manualCam.manualExposureEnabled) { _, _ in manualCam.applyExposureSettings() }

                if manualCam.manualExposureEnabled {
                    HStack {
                        Text("ISO \(Int(manualCam.isoValue))").font(.system(size: 11, weight: .bold, design: .monospaced)).frame(width: 78, alignment: .leading)
                        Slider(value: $manualCam.isoValue, in: manualCam.minISO...Swift.max(manualCam.minISO + 1, manualCam.maxISO))
                            .onChange(of: manualCam.isoValue) { _, _ in manualCam.applyExposureSettings() }
                    }
                    HStack {
                        Text("Shutter \(OpticalDepthManager.formatShutter(manualCam.shutterSeconds))").font(.system(size: 11, weight: .bold, design: .monospaced)).frame(width: 112, alignment: .leading)
                        Slider(value: $manualCam.shutterSeconds, in: manualCam.minShutterSeconds...Swift.max(manualCam.minShutterSeconds + 0.01, manualCam.maxShutterSeconds))
                            .onChange(of: manualCam.shutterSeconds) { _, _ in manualCam.applyExposureSettings() }
                    }
                }
            }
            .padding(10)
            .background(LabTheme.wellSurface)
            .clipShape(RoundedRectangle(cornerRadius: 10))

            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                Toggle("Photonic Engine", isOn: $manualCam.photonicEngineEnabled).font(.system(size: 12, weight: .semibold))
                Toggle("Long Exposure", isOn: $manualCam.longExposureStackEnabled).font(.system(size: 12, weight: .semibold))
                Toggle("HDR Capture", isOn: $manualCam.hdrEnabled).font(.system(size: 12, weight: .semibold))
                    .onChange(of: manualCam.hdrEnabled) { _, _ in manualCam.applyExposureSettings() }
                Toggle(manualCam.appleLogSupported ? "Apple Log" : "P3 Wide", isOn: $manualCam.appleLogEnabled).font(.system(size: 12, weight: .semibold))
                    .onChange(of: manualCam.appleLogEnabled) { _, _ in manualCam.applyExposureSettings() }
                Toggle("Stabilization", isOn: $manualCam.autoStabilizationEnabled).font(.system(size: 12, weight: .semibold))
                    .onChange(of: manualCam.autoStabilizationEnabled) { _, _ in manualCam.applyExposureSettings() }
                Toggle("GPS Geotag", isOn: $manualCam.geotaggingEnabled).font(.system(size: 12, weight: .semibold))
            }
            .padding(10)
            .background(LabTheme.wellSurface)
            .clipShape(RoundedRectangle(cornerRadius: 10))

            if manualCam.longExposureStackEnabled {
                HStack {
                    Text(String(format: "Exposure Duration: %.1fs", manualCam.longExposureTotalSeconds)).font(.system(size: 11, weight: .bold, design: .monospaced))
                    Slider(value: $manualCam.longExposureTotalSeconds, in: 1.0...15.0, step: 0.5)
                }
            }

            HStack(spacing: 10) {
                Button { manualCam.capturePhoto(currentLocation: location.lastLocation) } label: {
                    Label(manualCam.longExposureStackEnabled ? "Capture Long Exp" : "Capture Photo", systemImage: "camera.shutter.button")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(LabActionButtonStyle(color: LabTheme.cobalt, isActive: manualCam.isSessionRunning))
                .disabled(!manualCam.isSessionRunning || manualCam.isCapturing)

                if let thumb = manualCam.lastCapturedImage {
                    Image(uiImage: thumb).resizable().aspectRatio(contentMode: .fill).frame(width: 44, height: 44).clipShape(RoundedRectangle(cornerRadius: 8)).overlay(RoundedRectangle(cornerRadius: 8).stroke(LabTheme.hairline, lineWidth: 1))
                }
            }
        }
    }

    private var proRAWInspectorSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(cameraExtras.rawStatusText)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(LabTheme.secondaryText)
                    .lineLimit(2)
                Spacer()
                Button(cameraExtras.isCapturingRAW ? "Shooting..." : "Capture DNG") { cameraExtras.captureRAW() }
                    .buttonStyle(LabActionButtonStyle(color: LabTheme.navy, isActive: cameraExtras.isCapturingRAW, filledWhenInactive: true))
                    .disabled(cameraExtras.isCapturingRAW || cameraExtras.isBracketing)
            }
            HStack(spacing: 12) {
                Toggle("Prefer ProRAW", isOn: $cameraExtras.preferAppleProRAW).font(.system(size: 12, weight: .semibold))
                Toggle("Save to Photos", isOn: $cameraExtras.saveDNGToPhotos).font(.system(size: 12, weight: .semibold))
            }
            HStack(spacing: 8) {
                MetricCell(label: "DNG SIZE", value: cameraExtras.dngSizeBytes > 0 ? String(format: "%.1f MB", Double(cameraExtras.dngSizeBytes) / 1_048_576.0) : "--")
                MetricCell(label: "BIT DEPTH", value: cameraExtras.bitDepthText)
                MetricCell(label: "TAGS", value: "\(cameraExtras.metadataRows.count)")
            }
            if let url = cameraExtras.dngFileURL {
                ShareLink(item: url) {
                    Label("Share \(url.lastPathComponent)", systemImage: "square.and.arrow.up").frame(maxWidth: .infinity)
                }
                .buttonStyle(LabActionButtonStyle(color: LabTheme.emerald, isActive: true))
            }
            if !cameraExtras.metadataRows.isEmpty {
                ScrollView {
                    LazyVStack(spacing: 4) {
                        ForEach(cameraExtras.metadataRows.prefix(60)) { row in
                            HStack(alignment: .top) {
                                Text("[\(row.section)] \(row.key)").font(.system(size: 10, weight: .bold, design: .monospaced)).foregroundStyle(LabTheme.navy).frame(width: 145, alignment: .leading).lineLimit(1)
                                Text(row.value).font(.system(size: 10, design: .monospaced)).foregroundStyle(LabTheme.primaryText).lineLimit(1)
                                Spacer()
                            }
                            .padding(.horizontal, 8).padding(.vertical, 4).background(LabTheme.wellSurface).clipShape(RoundedRectangle(cornerRadius: 6))
                        }
                    }
                }
                .frame(maxHeight: 140)
            }
        }
    }

    private var macroFocusBracketSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(cameraExtras.bracketStatusText)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(LabTheme.secondaryText)
                Spacer()
                Button(cameraExtras.isBracketing ? "Stop" : "Run Bracket") {
                    if cameraExtras.isBracketing { cameraExtras.stopAll() } else { cameraExtras.startFocusBracket() }
                }
                .buttonStyle(LabActionButtonStyle(color: cameraExtras.isBracketing ? LabTheme.crimson : LabTheme.teal, isActive: cameraExtras.isBracketing, filledWhenInactive: true))
            }
            HStack {
                Text(String(format: "Near: %.2f", cameraExtras.nearPosition)).font(.system(size: 11, design: .monospaced)).frame(width: 72, alignment: .leading)
                Slider(value: $cameraExtras.nearPosition, in: 0.0...0.95)
            }
            HStack {
                Text(String(format: "Far: %.2f", cameraExtras.farPosition)).font(.system(size: 11, design: .monospaced)).frame(width: 72, alignment: .leading)
                Slider(value: $cameraExtras.farPosition, in: 0.05...1.0)
            }
            HStack {
                Stepper("Slices: \(cameraExtras.bracketSteps)", value: $cameraExtras.bracketSteps, in: 2...15).font(.system(size: 12, weight: .semibold))
                Spacer()
                Toggle("Photos", isOn: $cameraExtras.saveBracketsToPhotos).font(.system(size: 12, weight: .semibold)).fixedSize()
            }
            if !cameraExtras.lastThumbnails.isEmpty {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 6) {
                        ForEach(Array(cameraExtras.lastThumbnails.enumerated()), id: \.offset) { _, img in
                            Image(uiImage: img).resizable().aspectRatio(contentMode: .fill).frame(width: 56, height: 56).clipShape(RoundedRectangle(cornerRadius: 8))
                        }
                    }
                }
            }
        }
    }

    // MARK: Card 5 — GNSS, 3D Globe, GPX/KML Tracks & Indoor PDR (Merged)

    private func gnssLocationCard(compact: Bool) -> some View {
        let lat = location.latitude
        let lon = location.longitude
        let latText = lat.map { String(format: "%.6f°", $0) } ?? "--"
        let lonText = lon.map { String(format: "%.6f°", $0) } ?? "--"
        let altText = location.altitudeMeters.map { String(format: "%.1f m", $0) } ?? "--"
        let speedText = location.speedMps.map { String(format: "%.1f m/s", $0) } ?? "--"
        let headingText = location.trueHeadingDeg.map { String(format: "%.1f° T", $0) } ?? (location.magneticHeadingDeg.map { String(format: "%.1f° M", $0) } ?? "--")

        return WidgetCard(id: .gnssLocation, layout: layout, isActive: location.isActive || navTrack.isRecordingTrack || navTrack.isPDRActive) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 8) {
                    MetricCell(label: "LATITUDE", value: latText)
                    MetricCell(label: "LONGITUDE", value: lonText)
                }

                if !compact {
                    LabSegmentBar(items: GNSSTrackTab.allCases, selection: $gnssTab, title: \.rawValue, accent: LabTheme.cobalt)

                    switch gnssTab {
                    case .globe:
                        VStack(spacing: 8) {
                            HStack {
                                Text("3D WIREFRAME GLOBE").font(.system(size: 10, weight: .bold, design: .monospaced)).foregroundStyle(LabTheme.cobalt)
                                Spacer()
                                Button(globeLockToGPS ? "Locked to GPS" : "Manual Drag") {
                                    globeLockToGPS.toggle()
                                    if let la = lat, let lo = lon { manualGlobeLat = la; manualGlobeLon = lo }
                                }
                                .font(.system(size: 10.5, weight: .bold, design: .monospaced))
                                .padding(.horizontal, 9).padding(.vertical, 5)
                                .background(globeLockToGPS ? LabTheme.cobalt.opacity(0.14) : LabTheme.cardSurface)
                                .foregroundStyle(globeLockToGPS ? LabTheme.cobalt : LabTheme.primaryText)
                                .overlay(RoundedRectangle(cornerRadius: 6).stroke(LabTheme.hairline, lineWidth: 1))
                                .clipShape(RoundedRectangle(cornerRadius: 6))
                            }
                            WireframeGlobeView(
                                centerLatDeg: globeLockToGPS ? (lat ?? 45.14) : manualGlobeLat,
                                centerLonDeg: globeLockToGPS ? (lon ?? -93.15) : manualGlobeLon,
                                gpsLatDeg: lat, gpsLonDeg: lon,
                                headingDeg: location.trueHeadingDeg ?? location.magneticHeadingDeg
                            )
                            .frame(height: 185)
                            .gesture(DragGesture().onChanged { val in
                                globeLockToGPS = false
                                manualGlobeLon = (manualGlobeLon - Double(val.translation.width) * 0.03).truncatingRemainder(dividingBy: 360.0)
                                manualGlobeLat = Swift.max(-85.0, Swift.min(85.0, manualGlobeLat + Double(val.translation.height) * 0.025))
                            })
                        }
                        .padding(10)
                        .background(LabTheme.wellSurface)
                        .overlay(RoundedRectangle(cornerRadius: 12).stroke(LabTheme.hairline, lineWidth: 1))
                        .clipShape(RoundedRectangle(cornerRadius: 12))

                        HStack(spacing: 8) {
                            MetricCell(label: "ALT (MSL)", value: altText)
                            MetricCell(label: "SPEED", value: speedText)
                            MetricCell(label: "COMPASS", value: headingText)
                        }
                        gnssAccuracyText
                        solarAlignmentBanner

                    case .gpx:
                        gpxTrackSection

                    case .pdr:
                        indoorPDRSection
                    }
                }
            }
        }
    }

    private var gpxTrackSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(navTrack.gpxStatusText)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(LabTheme.secondaryText)
                    .lineLimit(1)
                Spacer()
                Button(navTrack.isRecordingTrack ? "Stop" : "Record Track") { navTrack.toggleRecording() }
                    .buttonStyle(LabActionButtonStyle(color: navTrack.isRecordingTrack ? LabTheme.crimson : LabTheme.cobalt, isActive: navTrack.isRecordingTrack, filledWhenInactive: true))
            }
            HStack(spacing: 8) {
                MetricCell(label: "POINTS", value: "\(navTrack.trackPoints.count)")
                MetricCell(label: "DISTANCE", value: String(format: "%.0f m", navTrack.totalDistanceM))
                MetricCell(label: "ELEV GAIN", value: String(format: "+%.0f m", navTrack.elevationGainM))
            }
            if let wpDist = navTrack.waypointDistanceM, let wpBrg = navTrack.waypointBearingDeg {
                let relAngle = wpBrg - (location.trueHeadingDeg ?? location.magneticHeadingDeg ?? 0)
                HStack(spacing: 12) {
                    Image(systemName: "location.north.fill")
                        .font(.system(size: 22))
                        .foregroundStyle(LabTheme.cobalt)
                        .rotationEffect(.degrees(relAngle))
                        .frame(width: 40, height: 40)
                        .background(LabTheme.cobalt.opacity(0.12))
                        .clipShape(Circle())
                    VStack(alignment: .leading, spacing: 2) {
                        Text(navTrack.waypoints.first(where: { $0.id == navTrack.activeWaypointID })?.name ?? "Waypoint")
                            .font(.system(size: 13, weight: .bold))
                        Text(String(format: "%.0f m away · True Brg %.0f°", wpDist, wpBrg))
                            .font(.system(size: 11, design: .monospaced))
                            .foregroundStyle(LabTheme.secondaryText)
                    }
                    Spacer()
                }
                .padding(10).background(LabTheme.wellSurface).clipShape(RoundedRectangle(cornerRadius: 10))
            }
            HStack(spacing: 8) {
                Button("Drop Waypoint") { navTrack.dropWaypoint() }
                    .buttonStyle(LabActionButtonStyle(color: LabTheme.teal))
                    .frame(maxWidth: .infinity)
                Button("Export GPX") { navTrack.exportGPX() }
                    .buttonStyle(LabActionButtonStyle(color: LabTheme.cobalt))
                Button("Export KML") { navTrack.exportKML() }
                    .buttonStyle(LabActionButtonStyle(color: LabTheme.slate))
            }
            if let url = navTrack.exportURL {
                ShareLink(item: url) {
                    Label("Share \(url.lastPathComponent)", systemImage: "square.and.arrow.up").frame(maxWidth: .infinity)
                }
                .buttonStyle(LabActionButtonStyle(color: LabTheme.emerald, isActive: true))
            }
            if !navTrack.waypoints.isEmpty {
                ScrollView {
                    VStack(spacing: 5) {
                        ForEach(navTrack.waypoints) { wp in
                            HStack {
                                Button {
                                    navTrack.selectWaypoint(wp.id)
                                } label: {
                                    HStack {
                                        Image(systemName: navTrack.activeWaypointID == wp.id ? "mappin.circle.fill" : "mappin.circle")
                                            .foregroundStyle(navTrack.activeWaypointID == wp.id ? LabTheme.cobalt : LabTheme.secondaryText)
                                        Text(wp.name).font(.system(size: 12, weight: .bold)).foregroundStyle(LabTheme.primaryText)
                                        Spacer()
                                        Text(String(format: "%.4f, %.4f", wp.lat, wp.lon)).font(.system(size: 10, design: .monospaced)).foregroundStyle(LabTheme.secondaryText)
                                    }
                                }
                                .buttonStyle(.plain)
                                Button(role: .destructive) { navTrack.deleteWaypoint(wp.id) } label: {
                                    Image(systemName: "trash").font(.system(size: 12)).foregroundStyle(LabTheme.crimson)
                                }
                            }
                            .padding(.horizontal, 10).padding(.vertical, 6)
                            .background(LabTheme.wellSurface).clipShape(RoundedRectangle(cornerRadius: 8))
                        }
                    }
                }
                .frame(maxHeight: 110)
            }
        }
    }

    private var indoorPDRSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(navTrack.pdrStatusText)
                    .font(.system(size: 11, design: .monospaced))
                    .foregroundStyle(LabTheme.secondaryText)
                Spacer()
                Button(navTrack.isPDRActive ? "Stop" : "Start PDR") { navTrack.togglePDR() }
                    .buttonStyle(LabActionButtonStyle(color: navTrack.isPDRActive ? LabTheme.crimson : LabTheme.teal, isActive: navTrack.isPDRActive))
            }
            Canvas { ctx, size in
                let pts = navTrack.pdrPath
                let xs = pts.map(\.x), ys = pts.map(\.y)
                let minX = xs.min() ?? -1, maxX = xs.max() ?? 1
                let minY = ys.min() ?? -1, maxY = ys.max() ?? 1
                let span = Swift.max(4.0, Swift.max(maxX - minX, maxY - minY) * 1.3)
                let midX = (minX + maxX) / 2, midY = (minY + maxY) / 2
                func map(_ p: CGPoint) -> CGPoint {
                    CGPoint(x: size.width / 2 + ((p.x - midX) / span) * (size.width - 20), y: size.height / 2 - ((p.y - midY) / span) * (size.height - 20))
                }
                var path = Path()
                for (i, p) in pts.enumerated() {
                    let m = map(p)
                    if i == 0 { path.move(to: m) } else { path.addLine(to: m) }
                }
                ctx.stroke(path, with: .color(LabTheme.cobalt), lineWidth: 2.2)
                if let origin = pts.first {
                    let o = map(origin)
                    ctx.fill(Path(ellipseIn: CGRect(x: o.x - 4, y: o.y - 4, width: 8, height: 8)), with: .color(LabTheme.emerald))
                }
                if let cur = pts.last {
                    let c = map(cur)
                    ctx.fill(Path(ellipseIn: CGRect(x: c.x - 5, y: c.y - 5, width: 10, height: 10)), with: .color(LabTheme.crimson))
                }
            }
            .frame(height: 140)
            .background(LabTheme.wellSurface)
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(LabTheme.hairline, lineWidth: 1))
            .clipShape(RoundedRectangle(cornerRadius: 10))
            HStack {
                Text(String(format: "Stride: %.2f m", navTrack.strideLengthM)).font(.system(size: 11, design: .monospaced))
                Slider(value: $navTrack.strideLengthM, in: 0.45...1.15, step: 0.02)
                Button("Reset") { navTrack.resetPDRPath() }
                    .buttonStyle(LabActionButtonStyle(color: LabTheme.slate))
            }
        }
    }

    private var gnssAccuracyText: some View {
        let hAcc = location.horizontalAccuracyM.map { String(format: "±%.1f m", $0) } ?? "--"
        let vAcc = location.verticalAccuracyM.map { String(format: "±%.1f m", $0) } ?? "--"
        let city = location.resolvedCity.map { " · \($0)" } ?? ""
        return Text("H-Acc: \(hAcc) | V-Acc: \(vAcc)\(city)")
            .font(.system(size: 11, design: .monospaced))
            .foregroundStyle(LabTheme.secondaryText)
    }

    @ViewBuilder
    private var solarAlignmentBanner: some View {
        if let sun = location.solarPosition, let heading = location.trueHeadingDeg {
            let rawDiff = abs(sun.azimuthDeg - heading)
            let diff = Swift.min(rawDiff, 360.0 - rawDiff)
            let aligned = diff < 12.0
            HStack(spacing: 8) {
                Image(systemName: aligned ? "sun.max.fill" : "safari").foregroundStyle(aligned ? LabTheme.amber : LabTheme.cobalt)
                Text(aligned ? "Aligned with Solar Azimuth (\(String(format: "%.0f°", sun.azimuthDeg)))" : String(format: "Sun is %.0f° off heading", diff))
                    .font(.system(size: 12, weight: .semibold)).foregroundStyle(LabTheme.primaryText)
                Spacer()
            }
            .padding(10).background(LabTheme.wellSurface).clipShape(RoundedRectangle(cornerRadius: 10))
        }
    }

    // MARK: Card 6 — Satellite Link & Modeled Orbital Radar

    private func satelliteCard(compact: Bool) -> some View {
        WidgetCard(id: .satellite, layout: layout, isActive: location.isActive && !satellite.trackedSatellites.isEmpty) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 8) {
                    MetricCell(label: "SATELLITE HW", value: satellite.hardwareSupportsSatellite ? "Supported" : "Check Model")
                    MetricCell(label: "OFF-GRID", value: sysRadio.isOffline ? "Off-Grid" : "Terrestrial")
                    MetricCell(label: "ABOVE 5°", value: "\(satellite.trackedSatellites.count) Sats")
                }

                if !compact {
                    Text(satellite.statusText)
                        .font(.system(size: 11, weight: .semibold, design: .monospaced))
                        .foregroundStyle(satellite.isAlignedWithTarget ? LabTheme.emerald : LabTheme.navy)
                    Text("Modeled representative LEO/MEO ephemeris (not live TLE feeds).")
                        .font(.system(size: 10))
                        .foregroundStyle(LabTheme.secondaryText)

                    HStack(spacing: 12) {
                        SatelliteSkyRadarView(
                            satellites: satellite.trackedSatellites,
                            phoneAzDeg: location.trueHeadingDeg ?? location.magneticHeadingDeg,
                            phonePitchDeg: motion.pitchDeg,
                            isAligned: satellite.isAlignedWithTarget
                        )
                        .frame(width: 140, height: 140)

                        VStack(alignment: .leading, spacing: 8) {
                            if let target = satellite.primaryTarget {
                                MetricCell(label: "PRIMARY TARGET", value: target.name)
                                MetricCell(label: "AZ / ELEV", value: String(format: "%.0f° / %.0f°", target.azimuthDeg, target.elevationDeg))
                                MetricCell(label: "SLANT RANGE", value: String(format: "%.0f km", target.slantRangeKm))
                            } else {
                                MetricCell(label: "STATUS", value: "Awaiting pass > 5°")
                            }
                            if let delta = satellite.alignmentDeltaDeg {
                                MetricCell(label: "AIM ERROR", value: String(format: "%.1f°", delta))
                            }
                        }
                    }

                    if !satellite.trackedSatellites.isEmpty {
                        ScrollView {
                            VStack(spacing: 5) {
                                ForEach(satellite.trackedSatellites) { sat in
                                    HStack {
                                        VStack(alignment: .leading, spacing: 1) {
                                            Text(sat.name).font(.system(size: 12, weight: .bold))
                                            Text(sat.constellation).font(.system(size: 9.5, design: .monospaced)).foregroundStyle(sat.isEmergencyRelay ? LabTheme.cobalt : LabTheme.secondaryText)
                                        }
                                        Spacer()
                                        Text(String(format: "Az %03.0f° | El %02.0f° | %.0f km", sat.azimuthDeg, sat.elevationDeg, sat.slantRangeKm))
                                            .font(.system(size: 10.5, design: .monospaced))
                                    }
                                    .padding(.horizontal, 10).padding(.vertical, 6)
                                    .background(LabTheme.cardSurface).overlay(RoundedRectangle(cornerRadius: 8).stroke(LabTheme.hairline, lineWidth: 1)).clipShape(RoundedRectangle(cornerRadius: 8))
                                }
                            }
                        }
                        .frame(maxHeight: 130).padding(6).background(LabTheme.wellSurface).clipShape(RoundedRectangle(cornerRadius: 10))
                    }
                }
            }
        }
    }

    // MARK: Card 7 — Dual-Axis Spirit Level

    private func levelCard(compact: Bool) -> some View {
        let p = motion.calibratedPitchDeg
        let r = motion.calibratedRollDeg
        let tilt = motion.combinedTiltDeg
        let isLevel = tilt < 0.8

        return WidgetCard(id: .level, layout: layout, isActive: motion.isActive) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 8) {
                    MetricCell(label: "PITCH (Y)", value: String(format: "%+.1f°", p))
                    MetricCell(label: "ROLL (X)", value: String(format: "%+.1f°", r))
                    MetricCell(label: "ORIENT", value: motion.deviceOrientationText, accent: isLevel ? LabTheme.emerald : nil)
                }

                if !compact {
                    HStack(spacing: 14) {
                        Canvas { ctx, size in
                            let c = CGPoint(x: size.width / 2, y: size.height / 2)
                            let rad = Swift.min(size.width, size.height) / 2 - 6
                            ctx.fill(Path(ellipseIn: CGRect(x: c.x - rad, y: c.y - rad, width: rad * 2, height: rad * 2)), with: .color(LabTheme.wellSurface))
                            ctx.stroke(Path(ellipseIn: CGRect(x: c.x - rad, y: c.y - rad, width: rad * 2, height: rad * 2)), with: .color(LabTheme.hairline), lineWidth: 1.5)
                            ctx.stroke(Path(ellipseIn: CGRect(x: c.x - rad * 0.5, y: c.y - rad * 0.5, width: rad, height: rad)), with: .color(LabTheme.hairline), lineWidth: 1)
                            ctx.stroke(Path(ellipseIn: CGRect(x: c.x - 14, y: c.y - 14, width: 28, height: 28)), with: .color(isLevel ? LabTheme.emerald : LabTheme.cobalt), lineWidth: 1.5)
                            var cross = Path()
                            cross.move(to: CGPoint(x: c.x - rad, y: c.y)); cross.addLine(to: CGPoint(x: c.x + rad, y: c.y))
                            cross.move(to: CGPoint(x: c.x, y: c.y - rad)); cross.addLine(to: CGPoint(x: c.x, y: c.y + rad))
                            ctx.stroke(cross, with: .color(LabTheme.hairline), lineWidth: 1)
                            let nx = Swift.max(-1.0, Swift.min(1.0, -r / 25.0))
                            let ny = Swift.max(-1.0, Swift.min(1.0, p / 25.0))
                            let mag = Darwin.sqrt(nx * nx + ny * ny)
                            let scale = mag > 1.0 ? (1.0 / mag) : 1.0
                            let bx = c.x + CGFloat(nx * scale) * (rad - 12)
                            let by = c.y + CGFloat(ny * scale) * (rad - 12)
                            ctx.fill(Path(ellipseIn: CGRect(x: bx - 11, y: by - 11, width: 22, height: 22)), with: .color(isLevel ? LabTheme.emerald : LabTheme.cobalt))
                            ctx.stroke(Path(ellipseIn: CGRect(x: bx - 11, y: by - 11, width: 22, height: 22)), with: .color(.white), lineWidth: 2)
                        }
                        .frame(width: 132, height: 132)

                        VStack(alignment: .leading, spacing: 10) {
                            VStack(alignment: .leading, spacing: 4) {
                                Text("HORIZONTAL AXIS").font(.system(size: 9.5, weight: .bold, design: .monospaced)).foregroundStyle(LabTheme.secondaryText)
                                GeometryReader { geo in
                                    let frac = Swift.max(0.0, Swift.min(1.0, (-r + 45.0) / 90.0))
                                    let xPos = CGFloat(frac) * (geo.size.width - 14) + 7
                                    ZStack(alignment: .leading) {
                                        RoundedRectangle(cornerRadius: 6).fill(LabTheme.wellSurface).overlay(RoundedRectangle(cornerRadius: 6).stroke(LabTheme.hairline, lineWidth: 1))
                                        Rectangle().fill(LabTheme.hairline).frame(width: 2).offset(x: geo.size.width / 2 - 1)
                                        Circle().fill(abs(r) < 0.8 ? LabTheme.emerald : LabTheme.cobalt).frame(width: 14, height: 14).offset(x: xPos - 7)
                                    }
                                }
                                .frame(height: 24)
                            }
                            HStack(spacing: 8) {
                                Button("Zero Cal") { motion.calibrateLevelZero() }
                                    .buttonStyle(LabActionButtonStyle(color: LabTheme.emerald))
                                    .frame(maxWidth: .infinity)
                                Button("Reset") { motion.resetLevelCalibration() }
                                    .buttonStyle(LabActionButtonStyle(color: LabTheme.slate))
                            }
                        }
                    }
                }
            }
        }
    }

    // MARK: Card 8 — Motion, Vibration FFT, EMF Scope & Barometric Variometer (Merged)

    private func motionAndBarometerCard(compact: Bool) -> some View {
        let pressText = motion.pressureKPa.map { String(format: "%.1f hPa", $0 * 10.0) } ?? "--"
        let active = motion.isActive || motionLab.isVibFFTActive || motionLab.isMagScopeActive || motionLab.varioAudioEnabled

        return WidgetCard(id: .motionIMU, layout: layout, isActive: active, onStop: {
            motionLab.stopAll()
        }) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 8) {
                    MetricCell(label: "TOTAL / VIB", value: String(format: "%.2fg · %.3fg", motion.totalG, motion.userVibrationG))
                    MetricCell(label: "MAG EMF", value: String(format: "%.1f uT", motion.magMagnitudeUT))
                    MetricCell(label: "BAROMETER", value: pressText)
                }

                if !compact {
                    LabSegmentBar(items: MotionLabTab.allCases, selection: $motionTab, title: \.rawValue, accent: LabTheme.copper)
                        .onChange(of: motionTab) { _, next in
                            if next == .vario { motionLab.ensureVarioSubscribed() }
                        }

                    switch motionTab {
                    case .overview:
                        Picker("IMU Scope", selection: $selectedIMUGraph) {
                            Text("Seismograph").tag(0)
                            Text("EMF (uT)").tag(1)
                            Text("Barometer").tag(2)
                        }
                        .pickerStyle(.segmented)
                        if selectedIMUGraph == 0 {
                            SparklineChartView(values: motion.seismographHistory, color: LabTheme.copper, title: "CHASSIS VIBRATION (g)", unit: "g")
                        } else if selectedIMUGraph == 1 {
                            SparklineChartView(values: motion.magHistory, color: LabTheme.teal, title: "MAGNETIC FLUX / EMF (uT)", unit: "uT")
                        } else {
                            SparklineChartView(values: motion.pressureHistory, color: LabTheme.cobalt, title: "BAROMETRIC TREND (hPa)", unit: "hPa")
                        }
                        HStack(spacing: 8) {
                            MetricCell(label: "PITCH / ROLL", value: String(format: "%+.0f° / %+.0f°", motion.pitchDeg, motion.rollDeg))
                            MetricCell(label: "GYRO (rad/s)", value: String(format: "%.1f, %.1f, %.1f", motion.gyroX, motion.gyroY, motion.gyroZ))
                        }
                        HStack(spacing: 8) {
                            MetricCell(label: "REL ALT", value: motion.relativeAltitudeM.map { String(format: "%+.2f m", $0) } ?? "--")
                            MetricCell(label: "STEPS TODAY", value: motion.stepCount.map { "\($0)" } ?? "--")
                            MetricCell(label: "YAW", value: String(format: "%+.0f°", motion.yawDeg))
                        }
                        HStack(spacing: 8) {
                            MetricCell(label: "ACTIVITY", value: motion.activityLabel, accent: LabTheme.emerald)
                            MetricCell(label: "CONFIDENCE", value: motion.activityConfidence)
                            MetricCell(label: "ORIENT / SHAKE", value: "\(motion.deviceOrientationText) · \(motion.shakeCount)")
                        }
                        HStack(spacing: 8) {
                            Button {
                                motion.toggleIMULogging { logLibrary.refreshFiles() }
                            } label: {
                                Label(motion.isLoggingIMU ? "Stop Log (\(motion.imuLogCount))" : "Record IMU (10 Hz)", systemImage: motion.isLoggingIMU ? "stop.circle.fill" : "record.circle")
                                    .frame(maxWidth: .infinity)
                            }
                            .buttonStyle(LabActionButtonStyle(color: motion.isLoggingIMU ? LabTheme.crimson : LabTheme.copper, isActive: motion.isLoggingIMU))
                            Button {
                                logLibrary.refreshFiles()
                                showDataViewerSheet = true
                            } label: {
                                Label("Viewer", systemImage: "chart.xyaxis.line")
                            }
                            .buttonStyle(LabActionButtonStyle(color: LabTheme.slate))
                        }
                        if let msg = motion.lastIMULogMessage {
                            Text(msg).font(.system(size: 10.5, design: .monospaced)).foregroundStyle(LabTheme.secondaryText)
                        }

                    case .vibFFT:
                        vibFFTSection

                    case .magScope:
                        magScopeSection

                    case .vario:
                        variometerSection
                    }
                }
            }
        }
    }

    private var vibFFTSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(String(format: "Peak: %.1f Hz (%.0f RPM)", motionLab.vibDominantHz, motionLab.vibDominantHz * 60.0))
                        .font(.system(size: 15, weight: .bold, design: .monospaced))
                        .monospacedDigit()
                    Text(motionLab.isVibFFTActive ? String(format: "100 Hz Shared IMU | Peak %.3f g", motionLab.vibPeakAmplitudeG) : "Shared IMU idle (tap Start for 100 Hz FFT)")
                        .font(.system(size: 10.5, design: .monospaced))
                        .foregroundStyle(LabTheme.secondaryText)
                }
                Spacer()
                Button(motionLab.isVibFFTActive ? "Stop" : "Start FFT") { motionLab.toggleVibFFT() }
                    .buttonStyle(LabActionButtonStyle(color: motionLab.isVibFFTActive ? LabTheme.crimson : LabTheme.copper, isActive: motionLab.isVibFFTActive))
            }
            if motionLab.isVibFFTActive && motionLab.vibBufferProgress < 1.0 {
                ProgressView(value: motionLab.vibBufferProgress).tint(LabTheme.copper)
            }
            HStack(alignment: .bottom, spacing: 2) {
                ForEach(0..<motionLab.vibSpectrumBins.count, id: \.self) { idx in
                    let v = CGFloat(motionLab.vibSpectrumBins[idx])
                    RoundedRectangle(cornerRadius: 1.5)
                        .fill(v > 0.7 ? LabTheme.crimson : LabTheme.copper)
                        .frame(height: Swift.max(3, v * 68))
                        .frame(maxWidth: .infinity)
                }
            }
            .frame(height: 74, alignment: .bottom)
            .padding(6)
            .background(LabTheme.wellSurface)
            .clipShape(RoundedRectangle(cornerRadius: 8))
            HStack(spacing: 8) {
                MetricCell(label: "X PEAK", value: String(format: "%.1f Hz", motionLab.vibPeakXHz))
                MetricCell(label: "Y PEAK", value: String(format: "%.1f Hz", motionLab.vibPeakYHz))
                MetricCell(label: "Z PEAK", value: String(format: "%.1f Hz", motionLab.vibPeakZHz))
            }
        }
    }

    private var magScopeSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(String(format: "|ΔB| = %.1f µT", motionLab.magAnomalyUT))
                        .font(.system(size: 16, weight: .bold, design: .monospaced))
                        .foregroundStyle(motionLab.magAnomalyUT > 60 ? LabTheme.crimson : LabTheme.teal)
                    Text(motionLab.magStatusText).font(.system(size: 10.5, design: .monospaced)).foregroundStyle(LabTheme.secondaryText)
                }
                Spacer()
                Button(motionLab.isMagScopeActive ? "Stop" : "Start Scope") { motionLab.toggleMagScope() }
                    .buttonStyle(LabActionButtonStyle(color: motionLab.isMagScopeActive ? LabTheme.crimson : LabTheme.teal, isActive: motionLab.isMagScopeActive))
            }
            HStack(spacing: 8) {
                MetricCell(label: "ΔX", value: String(format: "%+.1f µT", motionLab.magDeltaX))
                MetricCell(label: "ΔY", value: String(format: "%+.1f µT", motionLab.magDeltaY))
                MetricCell(label: "ΔZ", value: String(format: "%+.1f µT", motionLab.magDeltaZ))
            }
            SparklineChartView(values: motionLab.magHistory, color: LabTheme.teal, title: "CALIBRATED ANOMALY MAGNITUDE (µT)", unit: "µT")
            Button("Zero Baseline Now") { motionLab.zeroMagBaseline() }
                .buttonStyle(LabActionButtonStyle(color: LabTheme.slate))
                .frame(maxWidth: .infinity)
        }
    }

    private var variometerSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(String(format: "%+.2f m/s (%+.0f fpm)", motionLab.verticalSpeedMps, motionLab.verticalSpeedMps * 196.85))
                        .font(.system(size: 15, weight: .bold, design: .monospaced))
                        .foregroundStyle(motionLab.verticalSpeedMps > 0.25 ? LabTheme.emerald : (motionLab.verticalSpeedMps < -0.5 ? LabTheme.crimson : LabTheme.primaryText))
                    Text(motionLab.varioStatusText).font(.system(size: 10.5, design: .monospaced)).foregroundStyle(LabTheme.secondaryText)
                }
                Spacer()
                Button(motionLab.varioAudioEnabled ? "Mute Tone" : "Audio Cue") { motionLab.toggleVarioAudio() }
                    .buttonStyle(LabActionButtonStyle(color: motionLab.varioAudioEnabled ? LabTheme.crimson : LabTheme.cobalt, isActive: motionLab.varioAudioEnabled))
            }
            HStack(spacing: 8) {
                MetricCell(label: "ALT (QNH)", value: String(format: "%.1f m", motionLab.calibratedAltM))
                MetricCell(label: "ALT (FT)", value: String(format: "%.0f ft", motionLab.calibratedAltM * 3.28084))
                MetricCell(label: "PRESSURE", value: String(format: "%.1f hPa", motionLab.rawPressureHPa))
            }
            HStack {
                Text(String(format: "QNH: %.2f hPa", motionLab.qnhHPa)).font(.system(size: 11, design: .monospaced))
                Slider(value: $motionLab.qnhHPa, in: 950...1050, step: 0.25)
            }
            SparklineChartView(values: motionLab.varioHistory, color: LabTheme.emerald, title: "VERTICAL SPEED (m/s)", unit: "m/s")
        }
        .onAppear { motionLab.ensureVarioSubscribed() }
    }

    // MARK: Card 9 — AirPods Spatial IMU

    private func headphoneIMUCard(compact: Bool) -> some View {
        let relYaw = headphone.headYawDeg - motion.yawDeg
        return WidgetCard(id: .headphoneIMU, layout: layout, isActive: headphone.isActive, onStop: { headphone.stop() }) {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text(headphone.statusText).font(.system(size: 11, design: .monospaced)).foregroundStyle(LabTheme.secondaryText)
                    Spacer()
                    Button(headphone.isActive ? "Stop" : "Start") { headphone.toggle() }
                        .buttonStyle(LabActionButtonStyle(color: headphone.isActive ? LabTheme.crimson : LabTheme.slate, isActive: headphone.isActive))
                }
                if !compact {
                    HStack(spacing: 8) {
                        MetricCell(label: "HEAD PITCH", value: String(format: "%+.1f°", headphone.headPitchDeg))
                        MetricCell(label: "HEAD ROLL", value: String(format: "%+.1f°", headphone.headRollDeg))
                        MetricCell(label: "HEAD YAW", value: String(format: "%+.1f°", headphone.headYawDeg))
                    }
                    HStack(spacing: 8) {
                        MetricCell(label: "HEAD ACCEL", value: String(format: "%.3f g", headphone.headAccelG))
                        MetricCell(label: "DELTA YAW", value: String(format: "%+.1f°", relYaw))
                    }
                }
            }
        }
    }

    // MARK: Card 10 — Acoustic FFT, Waterfall Spectrogram, Lock-In & Tuner (Merged)

    private func acousticAnalyzerCard(compact: Bool) -> some View {
        WidgetCard(id: .acousticFFT, layout: layout, isActive: audio.isActive, onStop: { audio.stop() }) {
            VStack(alignment: .leading, spacing: 12) {
                HStack {
                    Text(audio.statusText).font(.system(size: 11, design: .monospaced)).foregroundStyle(LabTheme.secondaryText)
                    Spacer()
                    Button(audio.isActive ? "Stop Mic" : "Start Mic") { audio.toggle() }
                        .buttonStyle(LabActionButtonStyle(color: LabTheme.crimson, isActive: audio.isActive))
                }

                LabSegmentBar(items: AcousticLabTab.allCases, selection: $acousticTab, title: \.rawValue, accent: LabTheme.crimson)

                switch acousticTab {
                case .fft:       acousticFFTSection(compact: compact)
                case .waterfall: acousticWaterfallSection
                case .lockIn:    acousticLockInSection
                case .tuner:     acousticTunerSection
                }

                if !compact {
                    HStack(spacing: 8) {
                        Button {
                            audio.toggleAudioLogging { logLibrary.refreshFiles() }
                        } label: {
                            Label(audio.isLoggingAudio ? "Stop Log (\(audio.audioLogCount))" : "Record Audio (10 Hz)", systemImage: audio.isLoggingAudio ? "stop.circle.fill" : "record.circle")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(LabActionButtonStyle(color: LabTheme.crimson, isActive: audio.isLoggingAudio))

                        Button {
                            logLibrary.refreshFiles()
                            showDataViewerSheet = true
                        } label: {
                            Label("Viewer", systemImage: "chart.xyaxis.line")
                        }
                        .buttonStyle(LabActionButtonStyle(color: LabTheme.slate))
                    }
                    if let msg = audio.lastAudioLogMessage {
                        Text(msg).font(.system(size: 10.5, design: .monospaced)).foregroundStyle(LabTheme.secondaryText)
                    }
                    HStack(spacing: 8) {
                        MetricCell(label: "INPUT", value: audio.inputPortName)
                        MetricCell(label: "OUTPUT", value: audio.outputPortName)
                        MetricCell(label: "VOL / RATE", value: "\(audio.outputVolumePct)% · \(audio.sampleRateHz / 1000)kHz")
                    }
                }
            }
        }
    }

    @ViewBuilder
    private func acousticFFTSection(compact: Bool) -> some View {
        HStack(alignment: .bottom, spacing: 2) {
            ForEach(0..<audio.spectrumBars.count, id: \.self) { idx in
                let barVal = CGFloat(audio.spectrumBars[idx])
                let holdVal = idx < audio.peakHoldBars.count ? CGFloat(audio.peakHoldBars[idx]) : barVal
                ZStack(alignment: .bottom) {
                    RoundedRectangle(cornerRadius: 1.5)
                        .fill(barVal > 0.72 ? LabTheme.crimson : (barVal > 0.42 ? LabTheme.amber : LabTheme.cobalt))
                        .frame(height: Swift.max(3, barVal * 80))
                    Rectangle().fill(LabTheme.primaryText).frame(height: 2).offset(y: -Swift.max(3, holdVal * 80))
                }
            }
        }
        .frame(height: 86, alignment: .bottom)
        .frame(maxWidth: .infinity)
        .padding(8)
        .background(LabTheme.wellSurface)
        .overlay(RoundedRectangle(cornerRadius: 10).stroke(LabTheme.hairline, lineWidth: 1))
        .clipShape(RoundedRectangle(cornerRadius: 10))

        HStack(spacing: 8) {
            MetricCell(label: "RMS / SPL", value: String(format: "%.0f dB · %.0f SPL", audio.rmsDBFS, audio.estimatedSPL))
            MetricCell(label: "PEAK FREQ", value: String(format: "%.1f Hz", audio.dominantFrequencyHz))
            MetricCell(label: "CENTROID", value: String(format: "%.0f Hz", audio.spectralCentroidHz))
        }

        if !compact {
            if !audio.topPeaks.isEmpty {
                HStack(spacing: 8) {
                    ForEach(audio.topPeaks) { pk in
                        MetricCell(label: "H\(pk.id + 1) · \(String(format: "%.1f dB", pk.dbFS))", value: String(format: "%.1f Hz", pk.frequencyHz), accent: LabTheme.crimson)
                    }
                }
            }
            SparklineChartView(values: audio.splHistory, color: LabTheme.crimson, title: "SOUND PRESSURE (dB SPL)", unit: "dB")
        }
    }

    private var acousticWaterfallSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text(String(format: "Max %.1f kHz", audio.waterfallMaxFreqHz / 1000.0))
                    .font(.system(size: 10, weight: .bold, design: .monospaced)).foregroundStyle(LabTheme.secondaryText)
                Spacer()
                Text("Window: \(Int(audio.waterfallWindowSeconds))s")
                    .font(.system(size: 10, weight: .bold, design: .monospaced)).foregroundStyle(LabTheme.cobalt)
            }
            if let wf = audio.waterfallImage {
                Image(uiImage: wf)
                    .resizable()
                    .interpolation(.none)
                    .frame(height: 150)
                    .clipShape(RoundedRectangle(cornerRadius: 10))
            } else {
                RoundedRectangle(cornerRadius: 10)
                    .fill(Color(red: 0.06, green: 0.09, blue: 0.16))
                    .frame(height: 150)
                    .overlay(Text("Tap Start Mic to stream scrolling spectrogram").font(.system(size: 11, design: .monospaced)).foregroundStyle(.white.opacity(0.75)))
            }
            HStack {
                Text("50 Hz").font(.system(size: 9.5, design: .monospaced)).foregroundStyle(LabTheme.secondaryText)
                Slider(value: $audio.waterfallWindowSeconds, in: 10...30, step: 1)
                Text("30s").font(.system(size: 9.5, design: .monospaced)).foregroundStyle(LabTheme.secondaryText)
            }
        }
    }

    private var acousticLockInSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 12) {
                Canvas { ctx, size in
                    let center = CGPoint(x: size.width / 2, y: size.height / 2)
                    let radius = Swift.min(size.width, size.height) / 2 - 6
                    ctx.stroke(Path(ellipseIn: CGRect(x: center.x - radius, y: center.y - radius, width: radius * 2, height: radius * 2)), with: .color(LabTheme.hairline), lineWidth: 1.5)
                    var axes = Path()
                    axes.move(to: CGPoint(x: center.x - radius, y: center.y)); axes.addLine(to: CGPoint(x: center.x + radius, y: center.y))
                    axes.move(to: CGPoint(x: center.x, y: center.y - radius)); axes.addLine(to: CGPoint(x: center.x, y: center.y + radius))
                    ctx.stroke(axes, with: .color(LabTheme.hairline), lineWidth: 1)
                    let normMag = Swift.min(Swift.max((audio.lockInMagnitudeDB + 95.0) / 85.0, 0.05), 1.0)
                    let rad = audio.lockInPhaseDeg * Double.pi / 180.0
                    let tip = CGPoint(x: center.x + CGFloat(Darwin.cos(rad) * normMag) * radius, y: center.y - CGFloat(Darwin.sin(rad) * normMag) * radius)
                    var vec = Path(); vec.move(to: center); vec.addLine(to: tip)
                    ctx.stroke(vec, with: .color(LabTheme.crimson), lineWidth: 2.5)
                    ctx.fill(Path(ellipseIn: CGRect(x: tip.x - 4, y: tip.y - 4, width: 8, height: 8)), with: .color(LabTheme.cobalt))
                }
                .frame(width: 96, height: 96)
                .background(LabTheme.wellSurface)
                .overlay(RoundedRectangle(cornerRadius: 10).stroke(LabTheme.hairline, lineWidth: 1))
                .clipShape(RoundedRectangle(cornerRadius: 10))
                VStack(spacing: 6) {
                    MetricCell(label: "LOCK-IN MAG", value: String(format: "%.1f dBFS", audio.lockInMagnitudeDB))
                    MetricCell(label: "PHASE", value: String(format: "%+.1f°", audio.lockInPhaseDeg))
                    MetricCell(label: "I / Q", value: String(format: "%.4f, %.4f", audio.lockInX, audio.lockInY))
                }
            }
            HStack(spacing: 6) {
                ForEach([60.0, 440.0, 1000.0], id: \.self) { freq in
                    Button("\(Int(freq))Hz") { audio.lockInRefFreqHz = freq }
                        .font(.system(size: 11.5, weight: .bold, design: .monospaced))
                        .frame(maxWidth: .infinity, minHeight: 34)
                        .background(abs(audio.lockInRefFreqHz - freq) < 1 ? LabTheme.crimson : LabTheme.wellSurface)
                        .foregroundStyle(abs(audio.lockInRefFreqHz - freq) < 1 ? .white : LabTheme.primaryText)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                }
                Button("Lock Peak") { audio.lockToCurrentPeak() }
                    .font(.system(size: 11.5, weight: .bold))
                    .frame(maxWidth: .infinity, minHeight: 34)
                    .background(LabTheme.cobalt.opacity(0.14))
                    .foregroundStyle(LabTheme.cobalt)
                    .clipShape(RoundedRectangle(cornerRadius: 8))
            }
            HStack {
                Text(String(format: "Ref: %.1f Hz", audio.lockInRefFreqHz)).font(.system(size: 11, weight: .bold, design: .monospaced))
                Spacer()
                Text(String(format: "τ = %.2fs", audio.lockInTimeConstantSec)).font(.system(size: 11, weight: .bold, design: .monospaced)).foregroundStyle(LabTheme.crimson)
            }
            Slider(value: $audio.lockInRefFreqHz, in: 40...4000)
            Slider(value: $audio.lockInTimeConstantSec, in: 0.05...2.0)
            SparklineChartView(values: audio.lockInHistory, color: LabTheme.cobalt, title: "LOCK-IN AMPLITUDE (dBFS)", unit: "dB")
        }
    }

    private var acousticTunerSection: some View {
        let inTune = audio.tunerHasSignal && abs(audio.tunerCents) <= 5.0
        let accentColor: Color = !audio.tunerHasSignal ? LabTheme.secondaryText : (inTune ? LabTheme.emerald : LabTheme.amber)
        let noteDisplay = audio.tunerHasSignal ? "\(audio.tunerNoteName)\(audio.tunerOctave)" : "--"
        let centsDisplay = audio.tunerHasSignal ? String(format: "%+.1f cents", audio.tunerCents) : "Play a note"

        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Picker("Instrument", selection: $audio.selectedInstrument) {
                    ForEach(TunerInstrument.allCases) { inst in Text(inst.rawValue).tag(inst) }
                }
                .pickerStyle(.menu)
                Spacer()
                Menu("A4 \(Int(audio.tunerA4Hz)) Hz") {
                    Button("A4 = 432 Hz") { audio.tunerA4Hz = 432.0 }
                    Button("A4 = 440 Hz") { audio.tunerA4Hz = 440.0 }
                    Button("A4 = 442 Hz") { audio.tunerA4Hz = 442.0 }
                }
                .font(.system(size: 12, weight: .bold, design: .monospaced))
            }
            VStack(spacing: 10) {
                HStack(alignment: .firstTextBaseline) {
                    Text(noteDisplay).font(.system(size: 40, weight: .heavy, design: .monospaced)).foregroundStyle(accentColor)
                    Spacer()
                    VStack(alignment: .trailing, spacing: 3) {
                        Text(inTune ? "IN TUNE" : centsDisplay).font(.system(size: 14, weight: .bold, design: .monospaced)).foregroundStyle(accentColor)
                        Text(audio.tunerHasSignal ? String(format: "%.2f Hz", audio.tunerLockedFreqHz) : "-- Hz").font(.system(size: 11.5, design: .monospaced)).foregroundStyle(LabTheme.secondaryText)
                    }
                }
                GeometryReader { geo in
                    let mid = geo.size.width / 2
                    let norm = CGFloat((audio.tunerCents + 50.0) / 100.0)
                    let posX = Swift.max(8, Swift.min(geo.size.width - 8, norm * geo.size.width))
                    ZStack(alignment: .leading) {
                        Capsule().fill(LabTheme.hairline).frame(height: 8)
                        RoundedRectangle(cornerRadius: 4).fill(LabTheme.emerald.opacity(0.3)).frame(width: geo.size.width * 0.10, height: 14).offset(x: mid - geo.size.width * 0.05)
                        Rectangle().fill(LabTheme.primaryText).frame(width: 2, height: 20).offset(x: mid - 1)
                        RoundedRectangle(cornerRadius: 3).fill(accentColor).frame(width: 6, height: 26).offset(x: posX - 3)
                    }
                }
                .frame(height: 28)
            }
            .padding(12).background(LabTheme.wellSurface).clipShape(RoundedRectangle(cornerRadius: 10))
            if !audio.selectedInstrument.targets.isEmpty {
                HStack(spacing: 6) {
                    ForEach(audio.selectedInstrument.targets, id: \.name) { target in
                        let isNear = audio.tunerHasSignal && abs(12.0 * Darwin.log2(audio.tunerLockedFreqHz / target.hz)) < 0.7
                        VStack(spacing: 2) {
                            Text(target.name).font(.system(size: 12, weight: .bold, design: .monospaced)).foregroundStyle(isNear ? .white : LabTheme.primaryText)
                            Text("\(Int(target.hz))Hz").font(.system(size: 9.5, design: .monospaced)).foregroundStyle(isNear ? .white.opacity(0.85) : LabTheme.secondaryText)
                        }
                        .frame(maxWidth: .infinity, minHeight: 38).background(isNear ? LabTheme.emerald : LabTheme.wellSurface).clipShape(RoundedRectangle(cornerRadius: 8))
                    }
                }
            }
        }
    }

    // MARK: Card 11 — Taptic Resonance Lab

    private func tapticResonanceCard(compact: Bool) -> some View {
        let active = taptic.isContinuousActive || taptic.isMetronomeActive || taptic.isSweeping
        return WidgetCard(id: .tapticLab, layout: layout, isActive: active, onStop: { taptic.stopAll() }) {
            VStack(alignment: .leading, spacing: 12) {
                Text(taptic.statusText).font(.system(size: 11, design: .monospaced)).foregroundStyle(LabTheme.secondaryText)
                HStack(spacing: 8) {
                    Button { taptic.fireTransientPulse() } label: { Label("Pulse", systemImage: "bolt.horizontal.fill").frame(maxWidth: .infinity) }
                        .buttonStyle(LabActionButtonStyle(color: LabTheme.amber))
                    Button { taptic.toggleContinuousDrive() } label: { Label(taptic.isContinuousActive ? "Stop" : "Drive", systemImage: taptic.isContinuousActive ? "stop.fill" : "infinity").frame(maxWidth: .infinity) }
                        .buttonStyle(LabActionButtonStyle(color: taptic.isContinuousActive ? LabTheme.crimson : LabTheme.emerald, isActive: taptic.isContinuousActive))
                    Button { taptic.fireResonanceSweep() } label: { Label(taptic.isSweeping ? "\(taptic.currentSweepSharpnessPct)%" : "Sweep", systemImage: "waveform").frame(maxWidth: .infinity) }
                        .buttonStyle(LabActionButtonStyle(color: LabTheme.cobalt, isActive: taptic.isSweeping))
                }
                if !compact {
                    VStack(spacing: 6) {
                        HStack {
                            Text(String(format: "Intensity: %.0f%%", taptic.intensity * 100)).font(.system(size: 11, weight: .bold, design: .monospaced))
                            Spacer()
                            Text(String(format: "Sweep: %.1fs", taptic.sweepDurationSec)).font(.system(size: 11, weight: .bold, design: .monospaced)).foregroundStyle(LabTheme.cobalt)
                        }
                        Slider(value: $taptic.intensity, in: 0.1...1.0)
                        HStack { Text(String(format: "Sharpness: %.0f%%", taptic.sharpness * 100)).font(.system(size: 11, weight: .bold, design: .monospaced)); Spacer() }
                        Slider(value: $taptic.sharpness, in: 0.0...1.0)
                        Slider(value: $taptic.sweepDurationSec, in: 0.5...5.0, step: 0.5)
                    }
                    LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible()), GridItem(.flexible())], spacing: 6) {
                        ForEach(TapticPatternPreset.allCases) { preset in
                            Button(preset.rawValue) { taptic.firePattern(preset) }
                                .font(.system(size: 11, weight: .bold)).lineLimit(1).minimumScaleFactor(0.8)
                                .frame(maxWidth: .infinity, minHeight: 36).background(LabTheme.wellSurface).foregroundStyle(LabTheme.primaryText)
                                .overlay(RoundedRectangle(cornerRadius: 8).stroke(LabTheme.hairline, lineWidth: 1)).clipShape(RoundedRectangle(cornerRadius: 8))
                        }
                    }
                    HStack(spacing: 10) {
                        Button { taptic.toggleMetronome() } label: { Label(taptic.isMetronomeActive ? "Stop BPM" : "Metronome", systemImage: "metronome") }
                            .buttonStyle(LabActionButtonStyle(color: LabTheme.amber, isActive: taptic.isMetronomeActive))
                        VStack(alignment: .leading, spacing: 2) {
                            Text("\(Int(taptic.metronomeBPM)) BPM").font(.system(size: 11, weight: .bold, design: .monospaced))
                            Slider(value: $taptic.metronomeBPM, in: 40...200, step: 2)
                        }
                    }
                    HStack(spacing: 8) {
                        MetricCell(label: "PEAK G", value: String(format: "%.3f g", taptic.peakMeasuredG))
                        MetricCell(label: "RESONANCE", value: taptic.peakMeasuredG > 0 ? "\(taptic.peakResonanceSharpnessPct)% Sharp" : "--")
                        MetricCell(label: "LIVE VIB", value: String(format: "%.3f g", motion.userVibrationG))
                    }
                }
            }
        }
    }

    // MARK: Card 12 — CPU, Metal GPU Bench & ProMotion Display (Merged)

    private func computeAndNetworkCard(compact: Bool) -> some View {
        WidgetCard(id: .computeNet, layout: layout, isActive: computeBench.isRunning || !isAllPaused) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 8) {
                    MetricCell(label: "TOTAL CPU", value: String(format: "%.0f%%", sysRadio.totalCPUPct))
                    MetricCell(label: "DOWN / UP", value: "\(formatThroughput(sysRadio.netDownKBps)) / \(formatThroughput(sysRadio.netUpKBps))")
                    MetricCell(label: "PROMOTION", value: "\(sysRadio.liveRefreshHz)/\(sysRadio.maxRefreshHz) Hz")
                }

                if !compact {
                    LabSegmentBar(items: ComputeLabTab.allCases, selection: $computeTab, title: \.rawValue, accent: LabTheme.teal)

                    if computeTab == .live {
                        perCoreCPUBars
                        SparklineChartView(values: sysRadio.netDownHistory, color: LabTheme.teal, title: "NETWORK DOWNLOAD (KB/s)", unit: "KB/s")
                        HStack(spacing: 8) {
                            MetricCell(label: "RAM USED", value: String(format: "%.1f / %.1f GB", sysRadio.ramUsedGB, sysRadio.ramTotalGB))
                            MetricCell(label: "FREE STORAGE", value: String(format: "%.1f GB", sysRadio.freeStorageGB))
                            MetricCell(label: "UPTIME / BRI", value: "\(sysRadio.systemUptimeText) · \(sysRadio.brightnessPct)%")
                        }
                    } else {
                        HStack {
                            Text(computeBench.statusText)
                                .font(.system(size: 11, design: .monospaced))
                                .foregroundStyle(LabTheme.secondaryText)
                                .lineLimit(2)
                            Spacer()
                            Button(computeBench.isRunning ? "Cancel" : "Run Bench") {
                                if computeBench.isRunning { computeBench.cancel() } else { computeBench.runBenchmark() }
                            }
                            .buttonStyle(LabActionButtonStyle(color: computeBench.isRunning ? LabTheme.crimson : LabTheme.teal, isActive: computeBench.isRunning, filledWhenInactive: true))
                        }
                        HStack(spacing: 8) {
                            MetricCell(label: "METAL GPU", value: computeBench.gpuGFLOPS > 0 ? String(format: "%.0f GF", computeBench.gpuGFLOPS) : "--")
                            MetricCell(label: "vDSP 512³", value: computeBench.matrixGFLOPS > 0 ? String(format: "%.0f GF", computeBench.matrixGFLOPS) : "--")
                            MetricCell(label: "GPU TIME", value: computeBench.metalLatencyMs > 0 ? String(format: "%.2f ms", computeBench.metalLatencyMs) : "--")
                        }
                        HStack(spacing: 8) {
                            MetricCell(label: "GPU DEVICE", value: computeBench.gpuDeviceName)
                            MetricCell(label: "COREML DEVS", value: computeBench.computeDevicesSummary)
                        }
                    }
                }
            }
        }
    }

    private var perCoreCPUBars: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text("PER-CORE CPU (\(sysRadio.perCoreCPU.count) CORES)")
                .font(.system(size: 10, weight: .bold, design: .monospaced)).foregroundStyle(LabTheme.secondaryText)
            HStack(spacing: 6) {
                ForEach(0..<sysRadio.perCoreCPU.count, id: \.self) { idx in
                    let pct = sysRadio.perCoreCPU[idx]
                    VStack(spacing: 4) {
                        ZStack(alignment: .bottom) {
                            RoundedRectangle(cornerRadius: 4).fill(LabTheme.cardSurface).overlay(RoundedRectangle(cornerRadius: 4).stroke(LabTheme.hairline, lineWidth: 1)).frame(height: 44)
                            RoundedRectangle(cornerRadius: 4).fill(pct > 75 ? LabTheme.crimson : LabTheme.teal).frame(height: Swift.max(4, CGFloat(pct / 100.0) * 44))
                        }
                        Text("C\(idx)").font(.system(size: 9.5, design: .monospaced)).foregroundStyle(LabTheme.secondaryText)
                    }
                    .frame(maxWidth: .infinity)
                }
            }
            .padding(10).background(LabTheme.wellSurface).clipShape(RoundedRectangle(cornerRadius: 10))
        }
    }

    // MARK: Card 13 — Cellular, Local Broadcast IP Radio & IR Proximity (De-duplicated!)

    private func radiosAndSystemCard(compact: Bool) -> some View {
        let active = radioScanner.playingStationID != nil || sysRadio.proximityMonitoringEnabled
        return WidgetCard(id: .radiosBLE, layout: layout, isActive: active, onStop: {
            radioScanner.stopPlayback()
            sysRadio.proximityMonitoringEnabled = false
        }) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 8) {
                    MetricCell(label: "NETWORK", value: sysRadio.activeInterface)
                    MetricCell(label: "LOCAL IP", value: sysRadio.localIPv4)
                    MetricCell(label: "CELLULAR", value: sysRadio.cellularRadio)
                }

                if !compact {
                    radioStationScanSection
                    Divider().overlay(LabTheme.hairline)
                    proximityToggleSection
                    Text("Tip: Use the Bluetooth & iBeacon Lab and mDNS Inspector cards for GATT exploration, beacons, and LAN service resolution.")
                        .font(.system(size: 10.5))
                        .foregroundStyle(LabTheme.secondaryText)
                }
            }
        }
    }

    private var radioStationScanSection: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("LOCAL BROADCAST RADIO (\(radioScanner.stations.count))")
                        .font(.system(size: 10.5, weight: .bold, design: .monospaced)).foregroundStyle(LabTheme.copper)
                    Text(radioScanner.statusText).font(.system(size: 11)).foregroundStyle(LabTheme.secondaryText)
                }
                Spacer()
                Button(radioScanner.isScanning ? "..." : "Scan FM") {
                    radioScanner.scanNearbyStations(lat: location.latitude, lon: location.longitude, countryCode: location.resolvedCountryCode, state: location.resolvedState)
                }
                .buttonStyle(LabActionButtonStyle(color: LabTheme.copper))
                .disabled(radioScanner.isScanning)
            }
            if !radioScanner.stations.isEmpty {
                ScrollView {
                    LazyVStack(spacing: 6) {
                        ForEach(radioScanner.stations) { st in
                            let isPlaying = radioScanner.playingStationID == st.id
                            Button { radioScanner.togglePlay(st) } label: {
                                HStack(spacing: 10) {
                                    Image(systemName: isPlaying ? "stop.circle.fill" : "play.circle.fill")
                                        .font(.system(size: 20)).foregroundStyle(isPlaying ? LabTheme.emerald : LabTheme.copper)
                                    VStack(alignment: .leading, spacing: 2) {
                                        Text(st.name).font(.system(size: 12, weight: .semibold)).foregroundStyle(LabTheme.primaryText).lineLimit(1)
                                        let distStr = st.distanceKm.map { String(format: "%.0f km · ", $0) } ?? ""
                                        Text("\(distStr)\(st.codec) \(st.bitrate > 0 ? "\(st.bitrate)k" : "") · \(st.state)").font(.system(size: 10, design: .monospaced)).foregroundStyle(LabTheme.secondaryText).lineLimit(1)
                                    }
                                    Spacer()
                                }
                                .frame(minHeight: 42).padding(.horizontal, 8)
                                .background(isPlaying ? LabTheme.emerald.opacity(0.12) : LabTheme.cardSurface)
                                .overlay(RoundedRectangle(cornerRadius: 8).stroke(LabTheme.hairline, lineWidth: 1))
                                .clipShape(RoundedRectangle(cornerRadius: 8))
                            }
                        }
                    }
                }
                .frame(maxHeight: 200).padding(6).background(LabTheme.wellSurface).clipShape(RoundedRectangle(cornerRadius: 10))
            }
        }
    }

    private var proximityToggleSection: some View {
        Toggle(isOn: $sysRadio.proximityMonitoringEnabled) {
            VStack(alignment: .leading, spacing: 2) {
                Text("IR Proximity Test (Dims Screen)").font(.system(size: 13, weight: .semibold)).foregroundStyle(LabTheme.primaryText)
                Text(sysRadio.proximityMonitoringEnabled ? (sysRadio.proximityNear ? "Object Near Earpiece" : "Clear") : "Off by default to prevent accidental dimming")
                    .font(.system(size: 11)).foregroundStyle(LabTheme.secondaryText)
            }
        }
        .tint(LabTheme.teal)
    }

    // MARK: Card 14 — NFC & 13.56 MHz RFID Lab

    private func nfcRfidCard(compact: Bool) -> some View {
        WidgetCard(id: .nfcRfid, layout: layout, isActive: nfcRfid.isSessionActive, onStop: { nfcRfid.stop() }) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 8) {
                    MetricCell(label: "CARRIER", value: "13.56 MHz HF")
                    MetricCell(label: "RANGE", value: "~4–10 cm")
                    MetricCell(label: "TAGS LOGGED", value: "\(nfcRfid.scannedTags.count)")
                }
                Text(nfcRfid.statusText).font(.system(size: 11, design: .monospaced)).foregroundStyle(LabTheme.secondaryText)

                if !compact {
                    HStack(spacing: 8) {
                        Button {
                            if nfcRfid.isSessionActive { nfcRfid.stop() } else { nfcRfid.startRFIDTagScan() }
                        } label: {
                            Label(nfcRfid.isSessionActive ? "Cancel NFC" : "Scan RFID / NFC Tag", systemImage: nfcRfid.isSessionActive ? "stop.circle.fill" : "wave.3.right.circle")
                                .frame(maxWidth: .infinity)
                        }
                        .buttonStyle(LabActionButtonStyle(color: nfcRfid.isSessionActive ? LabTheme.crimson : LabTheme.navy, isActive: true))
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        Text("CUSTOM 13.56 MHz PAYLOAD").font(.system(size: 10, weight: .bold, design: .monospaced)).foregroundStyle(LabTheme.navy)
                        Picker("Pass Profile", selection: Binding(get: { nfcRfid.selectedProfile }, set: { nfcRfid.selectProfile($0) })) {
                            ForEach(NFCPayloadProfile.allCases) { prof in Text(prof.rawValue).tag(prof) }
                        }.pickerStyle(.menu)
                        HStack(spacing: 8) {
                            Text("AID").font(.system(size: 11, weight: .bold, design: .monospaced)).frame(width: 34, alignment: .leading)
                            TextField("Hex AID", text: $nfcRfid.customAIDHex).font(.system(size: 12, design: .monospaced)).textFieldStyle(.roundedBorder)
                                .textInputAutocapitalization(.characters).autocorrectionDisabled()
                                .onChange(of: nfcRfid.customAIDHex) { _, _ in nfcRfid.rebuildCustomAPDU() }
                        }
                        HStack(spacing: 8) {
                            Text("DATA").font(.system(size: 11, weight: .bold, design: .monospaced)).frame(width: 34, alignment: .leading)
                            TextField("Payload", text: $nfcRfid.customPayloadText).font(.system(size: 12, design: .monospaced)).textFieldStyle(.roundedBorder)
                                .onChange(of: nfcRfid.customPayloadText) { _, _ in nfcRfid.rebuildCustomAPDU() }
                        }
                        Text(nfcRfid.generatedAPDUHex).font(.system(size: 10, design: .monospaced)).padding(8).frame(maxWidth: .infinity, alignment: .leading).background(LabTheme.cardSurface).overlay(RoundedRectangle(cornerRadius: 8).stroke(LabTheme.hairline, lineWidth: 1)).clipShape(RoundedRectangle(cornerRadius: 8))
                        HStack(spacing: 8) {
                            Button { nfcRfid.writeCustomPayloadToTag() } label: { Label("Write Tag", systemImage: "square.and.arrow.down").frame(maxWidth: .infinity) }
                                .buttonStyle(LabActionButtonStyle(color: LabTheme.cobalt, isActive: true))
                            Button("HCE Status") { nfcRfid.triggerActiveHCECheck() }
                                .buttonStyle(LabActionButtonStyle(color: LabTheme.slate))
                        }
                    }
                    .padding(10).background(LabTheme.wellSurface).clipShape(RoundedRectangle(cornerRadius: 10))

                    if !nfcRfid.scannedTags.isEmpty {
                        ScrollView {
                            VStack(spacing: 6) {
                                ForEach(nfcRfid.scannedTags) { tag in
                                    VStack(alignment: .leading, spacing: 2) {
                                        HStack {
                                            Text(tag.standard).font(.system(size: 11, weight: .bold)).foregroundStyle(LabTheme.navy)
                                            Spacer()
                                            Text(tag.frequencyMHz).font(.system(size: 10, weight: .bold, design: .monospaced)).foregroundStyle(LabTheme.teal)
                                        }
                                        Text("UID: \(tag.uidHex) · \(tag.details)").font(.system(size: 10, design: .monospaced))
                                        Text(tag.ndefSummary).font(.system(size: 10, design: .monospaced)).foregroundStyle(LabTheme.secondaryText).lineLimit(2)
                                    }
                                    .padding(8).frame(maxWidth: .infinity, alignment: .leading).background(LabTheme.cardSurface).overlay(RoundedRectangle(cornerRadius: 8).stroke(LabTheme.hairline, lineWidth: 1)).clipShape(RoundedRectangle(cornerRadius: 8))
                                }
                            }
                        }
                        .frame(maxHeight: 150).padding(6).background(LabTheme.wellSurface).clipShape(RoundedRectangle(cornerRadius: 10))
                    }
                }
            }
        }
    }

    // MARK: Card 15 — Optical Torch, 1–60 Hz Strobe RPM Tachometer & Morse TX (Merged)

    private func flashlightCard(compact: Bool) -> some View {
        WidgetCard(id: .flashlight, layout: layout, isActive: flashlight.isAnyTorchModeActive, onStop: { flashlight.stopAll() }) {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 8) {
                    Button { flashlight.toggleTorch() } label: {
                        Label(flashlight.isTorchOn && !flashlight.isStrobeActive && !flashlight.isMorseActive ? "Torch Off" : "Torch On", systemImage: flashlight.isTorchOn ? "flashlight.on.fill" : "flashlight.off.fill")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(LabActionButtonStyle(color: LabTheme.amber, isActive: flashlight.isTorchOn && !flashlight.isStrobeActive && !flashlight.isMorseActive))

                    Button { flashlight.toggleStrobe() } label: {
                        Label(flashlight.isStrobeActive ? "Stop Strobe" : "Strobe RPM", systemImage: "bolt.circle")
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(LabActionButtonStyle(color: flashlight.isStrobeActive ? LabTheme.crimson : LabTheme.cobalt, isActive: flashlight.isStrobeActive))

                    Button { showLightboxScreen = true } label: {
                        Label("Box", systemImage: "rectangle.inset.filled")
                    }
                    .buttonStyle(LabActionButtonStyle(color: LabTheme.slate))
                }

                Text(flashlight.statusText).font(.system(size: 11, design: .monospaced)).foregroundStyle(LabTheme.secondaryText)

                if !compact {
                    HStack(spacing: 8) {
                        MetricCell(label: "STROBE HZ", value: String(format: "%.2f Hz", flashlight.strobeHz))
                        MetricCell(label: "EQUIV RPM", value: String(format: "%.0f RPM", flashlight.strobeRPM))
                        MetricCell(label: "DUTY", value: String(format: "%.0f%%", flashlight.strobeDutyCycle * 100))
                    }

                    VStack(spacing: 6) {
                        HStack {
                            Text(String(format: "LED Output: %.0f%%", flashlight.brightness * 100)).font(.system(size: 11, weight: .bold, design: .monospaced))
                            Spacer()
                            Button("÷2") { flashlight.multiplyStrobe(0.5) }.font(.system(size: 11, weight: .bold, design: .monospaced)).padding(.horizontal, 9).padding(.vertical, 4).background(LabTheme.wellSurface).clipShape(RoundedRectangle(cornerRadius: 6))
                            Button("×2") { flashlight.multiplyStrobe(2.0) }.font(.system(size: 11, weight: .bold, design: .monospaced)).padding(.horizontal, 9).padding(.vertical, 4).background(LabTheme.wellSurface).clipShape(RoundedRectangle(cornerRadius: 6))
                        }
                        Slider(value: $flashlight.brightness, in: 0.05...1.0)
                        Slider(value: $flashlight.strobeHz, in: 1.0...60.0, step: 0.25)
                        HStack {
                            Text("Duty Cycle").font(.system(size: 10.5, design: .monospaced)).foregroundStyle(LabTheme.secondaryText)
                            Slider(value: $flashlight.strobeDutyCycle, in: 0.10...0.80, step: 0.05)
                        }
                    }

                    VStack(alignment: .leading, spacing: 8) {
                        HStack {
                            Text("OPTICAL MORSE TRANSMITTER").font(.system(size: 10, weight: .bold, design: .monospaced)).foregroundStyle(LabTheme.amber)
                            Spacer()
                            Text("TX: \(flashlight.activeMorseSymbol)").font(.system(size: 11, weight: .bold, design: .monospaced))
                        }
                        HStack(spacing: 8) {
                            TextField("Morse Text", text: $flashlight.morseMessage).font(.system(size: 12, design: .monospaced)).textFieldStyle(.roundedBorder)
                            Button(flashlight.isMorseActive ? "Stop" : "Send") { flashlight.toggleMorse() }
                                .buttonStyle(LabActionButtonStyle(color: flashlight.isMorseActive ? LabTheme.crimson : LabTheme.amber, isActive: true))
                            Button("SOS") { flashlight.toggleMorse(presetText: "SOS") }
                                .buttonStyle(LabActionButtonStyle(color: LabTheme.crimson))
                        }
                        HStack {
                            Text("Speed: \(Int(flashlight.morseWPM)) WPM").font(.system(size: 11, design: .monospaced)).foregroundStyle(LabTheme.secondaryText)
                            Slider(value: $flashlight.morseWPM, in: 5...20, step: 1)
                        }
                    }
                    .padding(10).background(LabTheme.wellSurface).clipShape(RoundedRectangle(cornerRadius: 10))
                }
            }
        }
    }

    // MARK: Actions & Formatters

    private func toggleMasterPause() {
        isAllPaused.toggle()
        if isAllPaused {
            pausedCoreState = (
                atomic: atomicTime.isActive,
                loc: location.isActive,
                mot: motion.isActive,
                hp: headphone.isActive,
                varioAudio: motionLab.varioAudioEnabled
            )
            atomicTime.stop()
            power.stop()
            location.stop()
            navTrack.stopAll()
            optical.setMode(.off)
            manualCam.stopCamera()
            cameraExtras.stopAll()
            motionLab.stopAll()
            motion.stop()
            headphone.stop()
            audio.stop()
            taptic.stopAll()
            computeBench.cancel()
            radioScanner.stopPlayback()
            nfcRfid.stop()
            flashlight.stopAll()
            sysRadio.stop()
            registry.pauseAll(rememberPassive: true, context: sharedContext)
        } else {
            if pausedCoreState.atomic { atomicTime.start() }
            power.start()
            if pausedCoreState.loc { location.start() }
            if pausedCoreState.mot { motion.start() }
            if pausedCoreState.hp { headphone.start() }
            sysRadio.start()
            registry.resumeAll(context: sharedContext)
        }
    }

    private func toggleRecording() {
        if recorder.isRecording {
            recorder.stopRecording()
            logLibrary.refreshFiles()
        } else {
            recorder.startRecording {
                TelemetrySample(
                    timestampISO: recorder.isoTimestamp(for: atomicTime.atomicDate),
                    offsetMs: atomicTime.offsetMs,
                    batteryPct: power.batteryPercent,
                    netWatts: power.netWatts,
                    lat: location.latitude,
                    lon: location.longitude,
                    altM: location.altitudeMeters,
                    speedMps: location.speedMps,
                    headingDeg: location.trueHeadingDeg,
                    totalG: motion.totalG,
                    vibG: motion.userVibrationG,
                    magUT: motion.magMagnitudeUT,
                    pressureHPa: motion.pressureKPa.map { $0 * 10.0 },
                    lidarCenterM: optical.centerDistanceM,
                    mainLux: optical.lensReadings["back-wide"]?.lux,
                    estSPL: audio.estimatedSPL,
                    cpuPct: sysRadio.totalCPUPct,
                    netDownKBps: sysRadio.netDownKBps,
                    liveHz: sysRadio.liveRefreshHz
                )
            }
        }
    }

    private func kelvinDescriptor(_ k: Double) -> String {
        if k < 3000 { return "Warm Candle" }
        if k < 4200 { return "Warm White" }
        if k < 5800 { return "Neutral Day" }
        if k < 7200 { return "Cool Shade" }
        return "Blue Sky"
    }

    private func kelvinSwatchColor(_ kelvin: Double) -> Color {
        let k = Swift.max(1800.0, Swift.min(kelvin, 10000.0)) / 100.0
        let r: Double = k <= 66 ? 255.0 : Swift.min(Swift.max(329.698727 * Darwin.pow(k - 60.0, -0.1332047592), 0), 255)
        let g: Double = k <= 66
            ? Swift.min(Swift.max(99.4708025861 * Darwin.log(k) - 161.1195681661, 0), 255)
            : Swift.min(Swift.max(288.1221695283 * Darwin.pow(k - 60.0, -0.0755148492), 0), 255)
        let b: Double = k >= 66 ? 255.0 : (k <= 19 ? 0.0 : Swift.min(Swift.max(138.5177312231 * Darwin.log(k - 10.0) - 305.0447927307, 0), 255))
        return Color(red: r / 255.0, green: g / 255.0, blue: b / 255.0)
    }

    private func formatLux(_ lux: Double) -> String {
        if lux >= 10000 { return String(format: "%.1fk lx", lux / 1000.0) }
        if lux >= 100 { return String(format: "%.0f lx", lux) }
        return String(format: "%.1f lx", lux)
    }

    private func formatThroughput(_ kbps: Double) -> String {
        if kbps >= 1024.0 { return String(format: "%.1f MB/s", kbps / 1024.0) }
        return String(format: "%.0f KB/s", kbps)
    }
}

// MARK: - Fullscreen LiDAR Depth & 3D Scan Viewfinder

struct LiDARFullscreenView: View {
    @ObservedObject var optical: OpticalDepthManager
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        ZStack {
            VolumeShutterBridge(isEnabled: true) {
                if optical.isScanning3D { optical.stop3DObjectScan() } else { optical.start3DObjectScan() }
            }
            .frame(width: 0, height: 0)
            Color(red: 0.05, green: 0.07, blue: 0.10).ignoresSafeArea()
            if let img = optical.depthBitmap {
                Image(uiImage: img).resizable().aspectRatio(contentMode: .fit).frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                Text("Streaming LiDAR Depth...").font(.system(size: 14, design: .monospaced)).foregroundStyle(.white.opacity(0.75))
            }
            VStack(spacing: 8) {
                ZStack {
                    Circle().strokeBorder(Color.white, lineWidth: 2).frame(width: 34, height: 34)
                    Rectangle().fill(Color.white).frame(width: 14, height: 1.5)
                    Rectangle().fill(Color.white).frame(width: 1.5, height: 14)
                }
                if let c = optical.centerDistanceM {
                    Text(String(format: "%.3f m (%d mm)", c, Int((c * 1000).rounded())))
                        .font(.system(size: 14, weight: .bold, design: .monospaced))
                        .padding(.horizontal, 12).padding(.vertical, 5)
                        .background(Color.black.opacity(0.78)).foregroundStyle(.white).clipShape(RoundedRectangle(cornerRadius: 8))
                }
            }
            VStack {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("LIDAR DEPTH & 3D POINT CLOUD").font(.system(size: 13, weight: .bold, design: .monospaced)).foregroundStyle(.white)
                        Text("Points: \(optical.scannedPointCount) | Near: \(optical.minDistanceM.map { String(format: "%.2fm", $0) } ?? "--") | Far: \(optical.maxDistanceM.map { String(format: "%.2fm", $0) } ?? "--")")
                            .font(.system(size: 11, design: .monospaced)).foregroundStyle(.white.opacity(0.8))
                    }
                    Spacer()
                    Button { dismiss() } label: {
                        Image(systemName: "xmark.circle.fill").font(.system(size: 28)).foregroundStyle(.white).frame(width: LabTheme.minTap, height: LabTheme.minTap)
                    }
                }
                .padding(16).background(Color.black.opacity(0.55))
                Spacer()
                VStack(spacing: 10) {
                    HStack(spacing: 8) {
                        Button {
                            if optical.isScanning3D { optical.stop3DObjectScan() } else { optical.start3DObjectScan() }
                        } label: {
                            Label(optical.isScanning3D ? "Stop 3D Scan" : "Start 3D Scan", systemImage: optical.isScanning3D ? "stop.circle.fill" : "cube.transparent")
                                .font(.system(size: 13, weight: .bold)).frame(maxWidth: .infinity, minHeight: LabTheme.minTap)
                                .background(optical.isScanning3D ? LabTheme.crimson : LabTheme.teal).foregroundStyle(.white).clipShape(RoundedRectangle(cornerRadius: 10))
                        }
                        Button { optical.clear3DScan() } label: {
                            Text("Clear").font(.system(size: 13, weight: .bold)).padding(.horizontal, 16).frame(minHeight: LabTheme.minTap)
                                .background(Color.white.opacity(0.18)).foregroundStyle(.white).clipShape(RoundedRectangle(cornerRadius: 10))
                        }
                    }
                    HStack(spacing: 6) {
                        ForEach(PointCloudExportFormat.allCases) { fmt in
                            Button(fmt.rawValue) { optical.exportPointCloud(format: fmt) }
                                .font(.system(size: 12, weight: .bold, design: .monospaced))
                                .frame(maxWidth: .infinity, minHeight: 38).background(Color.white.opacity(0.16)).foregroundStyle(.white)
                                .clipShape(RoundedRectangle(cornerRadius: 8)).disabled(optical.scannedPointCount == 0)
                        }
                    }
                    if let url = optical.exportedScanURL {
                        ShareLink(item: url) {
                            Label("Share \(url.lastPathComponent)", systemImage: "square.and.arrow.up")
                                .font(.system(size: 13, weight: .bold)).frame(maxWidth: .infinity, minHeight: 40)
                                .background(LabTheme.emerald).foregroundStyle(.white).clipShape(RoundedRectangle(cornerRadius: 8))
                        }
                    }
                }
                .padding(14).background(Color.black.opacity(0.72))
            }
        }
    }
}

// MARK: - Fullscreen Color-Temperature Screen Lightbox

struct LightboxFullscreenView: View {
    @ObservedObject var flashlight: FlashlightLabManager
    @Environment(\.dismiss) private var dismiss
    @State private var previousBrightness: CGFloat = 0.5

    var body: some View {
        ZStack {
            kelvinColor(flashlight.lightboxKelvin).ignoresSafeArea()
            VStack {
                HStack {
                    Text(String(format: "SCREEN LIGHTBOX | %.0f K", flashlight.lightboxKelvin))
                        .font(.system(size: 13, weight: .bold, design: .monospaced)).foregroundStyle(.black)
                        .padding(.horizontal, 10).padding(.vertical, 6).background(Color.white.opacity(0.85)).clipShape(RoundedRectangle(cornerRadius: 8))
                    Spacer()
                    Button { dismiss() } label: {
                        Image(systemName: "xmark.circle.fill").font(.system(size: 28)).foregroundStyle(.black).frame(width: LabTheme.minTap, height: LabTheme.minTap)
                    }
                }
                .padding(16)
                Spacer()
                VStack(spacing: 8) {
                    Slider(value: $flashlight.lightboxKelvin, in: 2200...9000, step: 100)
                    HStack {
                        Text("2200K Warm"); Spacer(); Text("5500K Daylight"); Spacer(); Text("9000K Cool")
                    }
                    .font(.system(size: 11, design: .monospaced)).foregroundStyle(.black)
                }
                .padding(14).background(Color.white.opacity(0.85)).clipShape(RoundedRectangle(cornerRadius: 12)).padding(16)
            }
        }
        .onAppear {
            previousBrightness = UIScreen.main.brightness
            UIScreen.main.brightness = 1.0
        }
        .onDisappear {
            UIScreen.main.brightness = previousBrightness
        }
    }

    private func kelvinColor(_ kelvin: Double) -> Color {
        let k = Swift.max(1800.0, Swift.min(kelvin, 10000.0)) / 100.0
        let r = k <= 66 ? 255.0 : Swift.min(Swift.max(329.698727 * Darwin.pow(k - 60.0, -0.1332047592), 0), 255)
        let g = k <= 66 ? Swift.min(Swift.max(99.4708025861 * Darwin.log(k) - 161.1195681661, 0), 255) : Swift.min(Swift.max(288.1221695283 * Darwin.pow(k - 60.0, -0.0755148492), 0), 255)
        let b = k >= 66 ? 255.0 : (k <= 19 ? 0.0 : Swift.min(Swift.max(138.5177312231 * Darwin.log(k - 10.0) - 305.0447927307, 0), 255))
        return Color(red: r / 255.0, green: g / 255.0, blue: b / 255.0)
    }
}

// MARK: - Live Manual Camera Preview UIViewRepresentable

struct CameraPreviewView: UIViewRepresentable {
    let session: AVCaptureSession

    final class PreviewHostView: UIView {
        override class var layerClass: AnyClass { AVCaptureVideoPreviewLayer.self }
        var previewLayer: AVCaptureVideoPreviewLayer { layer as! AVCaptureVideoPreviewLayer }
    }

    func makeUIView(context: Context) -> PreviewHostView {
        let v = PreviewHostView()
        v.previewLayer.session = session
        v.previewLayer.videoGravity = .resizeAspectFill
        return v
    }

    func updateUIView(_ uiView: PreviewHostView, context: Context) {
        if uiView.previewLayer.session !== session { uiView.previewLayer.session = session }
    }
}

// MARK: - 3D Orthographic Wireframe Globe

struct WireframeGlobeView: View {
    let centerLatDeg: Double
    let centerLonDeg: Double
    let gpsLatDeg: Double?
    let gpsLonDeg: Double?
    let headingDeg: Double?

    private static let continents: [[(Double, Double)]] = [
        [(60, -140), (70, -160), (68, -95), (52, -55), (30, -81), (20, -97), (15, -85), (32, -117), (49, -125), (60, -140)],
        [(10, -75), (5, -50), (-15, -39), (-35, -54), (-54, -68), (-40, -74), (-5, -81), (10, -75)],
        [(36, -9), (51, 2), (60, 10), (70, 28), (55, 38), (42, 28), (36, -9)],
        [(35, -6), (32, 32), (12, 51), (-34, 25), (-34, 18), (5, -10), (20, -17), (35, -6)],
        [(42, 28), (68, 60), (72, 130), (55, 160), (35, 138), (22, 114), (8, 77), (25, 58), (42, 28)],
        [(-12, 130), (-20, 149), (-38, 148), (-34, 115), (-20, 114), (-12, 130)]
    ]

    var body: some View {
        Canvas { ctx, size in
            let cx = size.width / 2, cy = size.height / 2
            let r = Swift.min(size.width, size.height) * 0.44
            let degToRad = Double.pi / 180.0
            let lat0 = centerLatDeg * degToRad, lon0 = centerLonDeg * degToRad
            func project(latDeg: Double, lonDeg: Double) -> (pt: CGPoint, visible: Bool) {
                let lat = latDeg * degToRad, lon = lonDeg * degToRad, dLon = lon - lon0
                let cosC = Darwin.sin(lat0) * Darwin.sin(lat) + Darwin.cos(lat0) * Darwin.cos(lat) * Darwin.cos(dLon)
                let x = Darwin.cos(lat) * Darwin.sin(dLon)
                let y = Darwin.cos(lat0) * Darwin.sin(lat) - Darwin.sin(lat0) * Darwin.cos(lat) * Darwin.cos(dLon)
                return (CGPoint(x: cx + CGFloat(x) * r, y: cy - CGFloat(y) * r), cosC >= 0)
            }
            ctx.fill(Path(ellipseIn: CGRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2)), with: .color(LabTheme.cardSurface))
            ctx.stroke(Path(ellipseIn: CGRect(x: cx - r, y: cy - r, width: r * 2, height: r * 2)), with: .color(LabTheme.cobalt), lineWidth: 1.5)
            for lat in stride(from: -60.0, through: 60.0, by: 30.0) {
                var p = Path(); var pen = false
                for lon in stride(from: -180.0, through: 180.0, by: 6.0) {
                    let pr = project(latDeg: lat, lonDeg: lon)
                    if pr.visible { if !pen { p.move(to: pr.pt); pen = true } else { p.addLine(to: pr.pt) } } else { pen = false }
                }
                ctx.stroke(p, with: .color(lat == 0 ? LabTheme.cobalt.opacity(0.45) : LabTheme.hairline), lineWidth: lat == 0 ? 1.2 : 0.8)
            }
            for lon in stride(from: -180.0, to: 180.0, by: 30.0) {
                var p = Path(); var pen = false
                for lat in stride(from: -90.0, through: 90.0, by: 6.0) {
                    let pr = project(latDeg: lat, lonDeg: lon)
                    if pr.visible { if !pen { p.move(to: pr.pt); pen = true } else { p.addLine(to: pr.pt) } } else { pen = false }
                }
                ctx.stroke(p, with: .color(lon == 0 ? LabTheme.cobalt.opacity(0.45) : LabTheme.hairline), lineWidth: lon == 0 ? 1.2 : 0.8)
            }
            for poly in Self.continents {
                var p = Path(); var pen = false
                for (la, lo) in poly {
                    let pr = project(latDeg: la, lonDeg: lo)
                    if pr.visible { if !pen { p.move(to: pr.pt); pen = true } else { p.addLine(to: pr.pt) } } else { pen = false }
                }
                ctx.stroke(p, with: .color(LabTheme.teal.opacity(0.85)), lineWidth: 1.2)
            }
            if let gLat = gpsLatDeg, let gLon = gpsLonDeg {
                let pr = project(latDeg: gLat, lonDeg: gLon)
                if pr.visible {
                    if let hdg = headingDeg {
                        let hRad = hdg * degToRad
                        let tip = CGPoint(x: pr.pt.x + CGFloat(Darwin.sin(hRad)) * 22.0, y: pr.pt.y - CGFloat(Darwin.cos(hRad)) * 22.0)
                        var arrow = Path(); arrow.move(to: pr.pt); arrow.addLine(to: tip)
                        ctx.stroke(arrow, with: .color(LabTheme.crimson), lineWidth: 2.2)
                    }
                    ctx.fill(Path(ellipseIn: CGRect(x: pr.pt.x - 5, y: pr.pt.y - 5, width: 10, height: 10)), with: .color(LabTheme.crimson))
                    ctx.stroke(Path(ellipseIn: CGRect(x: pr.pt.x - 5, y: pr.pt.y - 5, width: 10, height: 10)), with: .color(.white), lineWidth: 1.5)
                }
            }
        }
    }
}

// MARK: - Polar Sky Satellite Aiming Radar

struct SatelliteSkyRadarView: View {
    let satellites: [TrackedSatellite]
    let phoneAzDeg: Double?
    let phonePitchDeg: Double
    let isAligned: Bool

    var body: some View {
        Canvas { ctx, size in
            let c = CGPoint(x: size.width / 2, y: size.height / 2)
            let rad = Swift.min(size.width, size.height) / 2 - 12
            ctx.fill(Path(ellipseIn: CGRect(x: c.x - rad, y: c.y - rad, width: rad * 2, height: rad * 2)), with: .color(LabTheme.wellSurface))
            for frac in [1.0, 0.66, 0.33] {
                let r = rad * CGFloat(frac)
                ctx.stroke(Path(ellipseIn: CGRect(x: c.x - r, y: c.y - r, width: r * 2, height: r * 2)), with: .color(LabTheme.hairline), lineWidth: 1)
            }
            var axes = Path()
            axes.move(to: CGPoint(x: c.x - rad, y: c.y)); axes.addLine(to: CGPoint(x: c.x + rad, y: c.y))
            axes.move(to: CGPoint(x: c.x, y: c.y - rad)); axes.addLine(to: CGPoint(x: c.x, y: c.y + rad))
            ctx.stroke(axes, with: .color(LabTheme.hairline), lineWidth: 1)
            ctx.draw(Text("N").font(.system(size: 10, weight: .bold, design: .monospaced)).foregroundStyle(LabTheme.navy), at: CGPoint(x: c.x, y: c.y - rad - 6))
            ctx.draw(Text("S").font(.system(size: 10, weight: .bold, design: .monospaced)).foregroundStyle(LabTheme.secondaryText), at: CGPoint(x: c.x, y: c.y + rad + 6))
            ctx.draw(Text("E").font(.system(size: 10, weight: .bold, design: .monospaced)).foregroundStyle(LabTheme.secondaryText), at: CGPoint(x: c.x + rad + 6, y: c.y))
            ctx.draw(Text("W").font(.system(size: 10, weight: .bold, design: .monospaced)).foregroundStyle(LabTheme.secondaryText), at: CGPoint(x: c.x - rad - 6, y: c.y))
            func skyPoint(azDeg: Double, elDeg: Double) -> CGPoint {
                let rFrac = Swift.max(0.0, Swift.min(1.0, (90.0 - elDeg) / 90.0))
                let azRad = azDeg * Double.pi / 180.0
                return CGPoint(x: c.x + CGFloat(Darwin.sin(azRad) * rFrac) * rad, y: c.y - CGFloat(Darwin.cos(azRad) * rFrac) * rad)
            }
            for sat in satellites {
                let pt = skyPoint(azDeg: sat.azimuthDeg, elDeg: sat.elevationDeg)
                let col = sat.isEmergencyRelay ? LabTheme.cobalt : LabTheme.teal
                let sz: CGFloat = sat.isEmergencyRelay ? 8 : 6
                ctx.fill(Path(ellipseIn: CGRect(x: pt.x - sz / 2, y: pt.y - sz / 2, width: sz, height: sz)), with: .color(col))
            }
            if let az = phoneAzDeg {
                let aimPt = skyPoint(azDeg: az, elDeg: Swift.max(0.0, Swift.min(90.0, phonePitchDeg)))
                ctx.stroke(Path(ellipseIn: CGRect(x: aimPt.x - 8, y: aimPt.y - 8, width: 16, height: 16)), with: .color(isAligned ? LabTheme.emerald : LabTheme.crimson), lineWidth: 2)
            }
        }
    }
}

// MARK: - Reusable Scientific Light UI Components (v2)

struct WidgetCard<Content: View>: View {
    let id: SensorWidgetID
    @ObservedObject var layout: DashboardLayoutStore
    var isActive: Bool = false
    var onStop: (() -> Void)? = nil
    @ViewBuilder let content: Content
    @State private var showInfoSheet: Bool = false

    private var isCompact: Bool { layout.isCompact(id) }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                ZStack(alignment: .bottomTrailing) {
                    Image(systemName: id.icon)
                        .font(.system(size: 15, weight: .bold))
                        .foregroundStyle(id.accent)
                        .frame(width: 34, height: 34)
                        .background(id.accent.opacity(0.12))
                        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
                    if isActive {
                        Circle()
                            .fill(LabTheme.emerald)
                            .frame(width: 9, height: 9)
                            .overlay(Circle().stroke(Color.white, lineWidth: 1.5))
                            .offset(x: 2, y: 2)
                    }
                }

                VStack(alignment: .leading, spacing: 2) {
                    Text(id.title)
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(LabTheme.primaryText)
                        .lineLimit(1)
                    HStack(spacing: 6) {
                        Text(id.category.rawValue)
                            .font(.system(size: 10.5, weight: .semibold))
                            .foregroundStyle(LabTheme.secondaryText)
                        if isActive {
                            Text("LIVE")
                                .font(.system(size: 9, weight: .heavy, design: .monospaced))
                                .padding(.horizontal, 5).padding(.vertical, 1)
                                .background(LabTheme.emerald.opacity(0.14))
                                .foregroundStyle(LabTheme.emerald)
                                .clipShape(Capsule())
                        }
                    }
                }

                Spacer(minLength: 4)

                Button {
                    withAnimation(.snappy(duration: 0.22)) { layout.toggleCompact(id) }
                } label: {
                    Image(systemName: isCompact ? "chevron.down" : "chevron.up")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundStyle(LabTheme.secondaryText)
                        .frame(width: 34, height: 34)
                        .background(LabTheme.wellSurface)
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(isCompact ? "Expand \(id.title)" : "Compact \(id.title)")

                Menu {
                    Button { showInfoSheet = true } label: { Label("Technical Specs", systemImage: "info.circle") }
                    if isActive, let onStop {
                        Button(role: .destructive) { onStop() } label: { Label("Stop Instrument", systemImage: "stop.circle") }
                    }
                    Divider()
                    Button { layout.toggleCompact(id) } label: {
                        Label(isCompact ? "Expand Instrument" : "Compact Instrument", systemImage: isCompact ? "arrow.up.left.and.arrow.down.right" : "arrow.down.right.and.arrow.up.left")
                    }
                    Button { layout.moveWidget(id, direction: -1) } label: { Label("Move Up", systemImage: "arrow.up") }
                    Button { layout.moveWidget(id, direction: 1) } label: { Label("Move Down", systemImage: "arrow.down") }
                    Divider()
                    Button(role: .destructive) {
                        onStop?()
                        layout.toggleEnabled(id)
                    } label: { Label("Hide Instrument", systemImage: "eye.slash") }
                } label: {
                    Image(systemName: "ellipsis")
                        .font(.system(size: 14, weight: .bold))
                        .foregroundStyle(LabTheme.secondaryText)
                        .frame(width: 34, height: 34)
                        .contentShape(Rectangle())
                }
                .accessibilityLabel("\(id.title) Options")
            }

            content
        }
        .padding(14)
        .background(LabTheme.cardSurface)
        .overlay(
            RoundedRectangle(cornerRadius: 16, style: .continuous)
                .stroke(isActive ? id.accent.opacity(0.35) : LabTheme.hairline, lineWidth: isActive ? 1.3 : 1)
        )
        .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
        .shadow(color: Color.black.opacity(0.035), radius: 8, x: 0, y: 2)
        .sheet(isPresented: $showInfoSheet) {
            WidgetInfoSheet(widgetID: id)
        }
    }
}

struct VolumeShutterBridge: UIViewRepresentable {
    var isEnabled: Bool
    var onTrigger: () -> Void

    final class Coordinator {
        var onTrigger: () -> Void
        var interaction: AVCaptureEventInteraction?
        init(onTrigger: @escaping () -> Void) { self.onTrigger = onTrigger }
    }

    func makeCoordinator() -> Coordinator {
        Coordinator(onTrigger: onTrigger)
    }

    func makeUIView(context: Context) -> UIView {
        let view = UIView(frame: .zero)
        view.isUserInteractionEnabled = false
        let interaction = AVCaptureEventInteraction { event in
            if event.phase == .ended {
                context.coordinator.onTrigger()
            }
        }
        interaction.isEnabled = isEnabled
        view.addInteraction(interaction)
        context.coordinator.interaction = interaction
        return view
    }

    func updateUIView(_ uiView: UIView, context: Context) {
        context.coordinator.onTrigger = onTrigger
        context.coordinator.interaction?.isEnabled = isEnabled
    }
}

struct MetricCell: View {
    let label: String
    let value: String
    var accent: Color? = nil

    var body: some View {
        VStack(alignment: .leading, spacing: 3) {
            Text(label)
                .font(.system(size: 9.5, weight: .bold, design: .monospaced))
                .foregroundStyle(LabTheme.secondaryText)
                .lineLimit(1)
            Text(value)
                .font(.system(size: 12.5, weight: .bold, design: .monospaced))
                .monospacedDigit()
                .foregroundStyle(accent ?? LabTheme.primaryText)
                .lineLimit(1)
                .minimumScaleFactor(0.7)
        }
        .padding(.horizontal, 9)
        .padding(.vertical, 8)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(LabTheme.wellSurface)
        .overlay(RoundedRectangle(cornerRadius: 9, style: .continuous).stroke(LabTheme.hairline.opacity(0.7), lineWidth: 0.75))
        .clipShape(RoundedRectangle(cornerRadius: 9, style: .continuous))
    }
}

struct SparklineChartView: View {
    let values: [Double]
    let color: Color
    let title: String
    let unit: String

    var body: some View {
        let minVal = values.min() ?? 0
        let maxVal = values.max() ?? 1
        let latest = values.last ?? 0

        VStack(alignment: .leading, spacing: 5) {
            HStack {
                Text(title).font(.system(size: 9.5, weight: .bold, design: .monospaced)).foregroundStyle(LabTheme.secondaryText)
                Spacer()
                Text(String(format: "%.2f %@", latest, unit)).font(.system(size: 10, weight: .bold, design: .monospaced)).monospacedDigit().foregroundStyle(color)
            }
            Canvas { ctx, size in
                guard values.count >= 2 else { return }
                let span = Swift.max(maxVal - minVal, 1e-4)
                let stepX = size.width / CGFloat(values.count - 1)
                var mid = Path(); mid.move(to: CGPoint(x: 0, y: size.height / 2)); mid.addLine(to: CGPoint(x: size.width, y: size.height / 2))
                ctx.stroke(mid, with: .color(LabTheme.hairline), style: StrokeStyle(lineWidth: 0.8, dash: [4, 4]))
                var line = Path(); var fill = Path()
                for (i, v) in values.enumerated() {
                    let x = CGFloat(i) * stepX
                    let normY = (v - minVal) / span
                    let y = size.height - 6 - CGFloat(normY) * (size.height - 12)
                    if i == 0 { line.move(to: CGPoint(x: x, y: y)); fill.move(to: CGPoint(x: x, y: size.height)); fill.addLine(to: CGPoint(x: x, y: y)) }
                    else { line.addLine(to: CGPoint(x: x, y: y)); fill.addLine(to: CGPoint(x: x, y: y)) }
                }
                fill.addLine(to: CGPoint(x: size.width, y: size.height)); fill.closeSubpath()
                ctx.fill(fill, with: .color(color.opacity(0.11)))
                ctx.stroke(line, with: .color(color), lineWidth: 1.8)
            }
            .frame(height: 54)
            .background(LabTheme.wellSurface)
            .overlay(RoundedRectangle(cornerRadius: 8, style: .continuous).stroke(LabTheme.hairline, lineWidth: 1))
            .clipShape(RoundedRectangle(cornerRadius: 8, style: .continuous))
        }
    }
}

struct StatusPill: View {
    let icon: String
    let text: String
    let color: Color

    var body: some View {
        HStack(spacing: 5) {
            Image(systemName: icon).font(.system(size: 11, weight: .bold)).foregroundStyle(color)
            Text(text).font(.system(size: 11, weight: .bold, design: .monospaced)).monospacedDigit().foregroundStyle(LabTheme.primaryText)
        }
        .padding(.horizontal, 10).padding(.vertical, 6)
        .background(LabTheme.cardSurface)
        .overlay(Capsule().stroke(LabTheme.hairline, lineWidth: 1))
        .clipShape(Capsule())
    }
}

// MARK: - Customize Instruments Sheet

struct CustomizeWidgetsSheet: View {
    @ObservedObject var layout: DashboardLayoutStore
    @ObservedObject var registry: InstrumentRegistry
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section("Quick Bench Presets") {
                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 8) {
                            ForEach(DashboardPreset.allCases) { preset in
                                Button(preset.rawValue) { layout.applyPreset(preset, plugins: registry.plugins) }
                                    .font(.system(size: 12, weight: .bold))
                                    .padding(.horizontal, 12).frame(minHeight: 36)
                                    .background(LabTheme.cobalt.opacity(0.12)).foregroundStyle(LabTheme.cobalt)
                                    .clipShape(RoundedRectangle(cornerRadius: 8)).buttonStyle(.plain)
                            }
                        }
                        .padding(.vertical, 4)
                    }
                }
                Section("Drag to Reorder · Toggle Visibility & Size (\(layout.widgets.count))") {
                    ForEach($layout.widgets) { $item in
                        let meta = metadata(for: item.id)
                        HStack(spacing: 10) {
                            Image(systemName: meta.icon).font(.system(size: 16, weight: .bold)).foregroundStyle(meta.accent).frame(width: 24)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(meta.title).font(.system(size: 13, weight: .bold)).foregroundStyle(LabTheme.primaryText)
                                Text(meta.subtitle).font(.system(size: 11)).foregroundStyle(LabTheme.secondaryText).lineLimit(1)
                            }
                            Spacer(minLength: 4)
                            Button { item.isCompact.toggle() } label: {
                                Text(item.isCompact ? "Mini" : "Full")
                                    .font(.system(size: 11, weight: .bold, design: .monospaced))
                                    .padding(.horizontal, 10).frame(minHeight: 30)
                                    .background(item.isCompact ? LabTheme.amber.opacity(0.16) : LabTheme.wellSurface)
                                    .foregroundStyle(item.isCompact ? LabTheme.amber : LabTheme.primaryText)
                                    .clipShape(RoundedRectangle(cornerRadius: 6))
                            }
                            .buttonStyle(.plain)
                            Toggle("", isOn: $item.isEnabled).labelsHidden().tint(meta.accent)
                        }
                    }
                    .onMove { src, dst in layout.moveWidgets(fromOffsets: src, toOffset: dst) }
                }
            }
            .environment(\.editMode, .constant(.active))
            .navigationTitle("Customize Instruments")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) { Button("Reset") { layout.resetToDefault(plugins: registry.plugins) } }
                ToolbarItem(placement: .topBarTrailing) { Button("Done") { dismiss() }.fontWeight(.bold) }
            }
        }
    }

    private func metadata(for id: String) -> (title: String, subtitle: String, icon: String, accent: Color) {
        if let builtIn = SensorWidgetID(rawValue: id) { return (builtIn.title, builtIn.subtitle, builtIn.icon, builtIn.accent) }
        if let plugin = registry.plugin(for: id) { return (plugin.title, plugin.subtitle, plugin.icon, plugin.accent) }
        return (id, "Plugin", "puzzlepiece.extension", LabTheme.slate)
    }
}

// MARK: - Telemetry Recorder Sheet

struct TelemetryRecorderSheet: View {
    @ObservedObject var recorder: TelemetryRecorderManager
    let onToggleRecord: () -> Void
    let onOpenViewer: () -> Void
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            VStack(spacing: 18) {
                VStack(spacing: 8) {
                    Image(systemName: recorder.isRecording ? "record.circle.fill" : "waveform.and.magnifyingglass")
                        .font(.system(size: 42)).foregroundStyle(recorder.isRecording ? LabTheme.crimson : LabTheme.cobalt)
                    Text(recorder.isRecording ? "Recording Multi-Sensor Telemetry (2 Hz)" : "Black-Box Telemetry Logger")
                        .font(.headline).foregroundStyle(LabTheme.primaryText)
                    Text("\(recorder.samples.count) synchronized snapshots captured")
                        .font(.subheadline).foregroundStyle(LabTheme.secondaryText)
                }
                .padding(.top, 16)

                Button(action: onToggleRecord) {
                    Label(recorder.isRecording ? "Stop Recording & Save" : "Start Recording Session", systemImage: recorder.isRecording ? "stop.fill" : "record.circle")
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(LabActionButtonStyle(color: recorder.isRecording ? LabTheme.crimson : LabTheme.cobalt, isActive: true))

                if let csvURL = recorder.csvFileURL, let jsonURL = recorder.jsonFileURL, !recorder.isRecording {
                    VStack(spacing: 10) {
                        Button(action: onOpenViewer) {
                            Label("Open in Local Data Viewer", systemImage: "chart.xyaxis.line").frame(maxWidth: .infinity)
                        }.buttonStyle(LabActionButtonStyle(color: LabTheme.cobalt))
                        ShareLink(item: csvURL) { Label("Export CSV", systemImage: "tablecells").frame(maxWidth: .infinity) }
                            .buttonStyle(LabActionButtonStyle(color: LabTheme.emerald))
                        ShareLink(item: jsonURL) { Label("Export JSON", systemImage: "curlybraces").frame(maxWidth: .infinity) }
                            .buttonStyle(LabActionButtonStyle(color: LabTheme.amber))
                    }
                }
                Spacer()
            }
            .padding(20)
            .background(LabTheme.canvas.ignoresSafeArea())
            .navigationTitle("Telemetry Recorder")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Done") { dismiss() } } }
        }
    }
}

// MARK: - Technical Specs & Guide Sheets

struct WidgetInfoSheet: View {
    let widgetID: SensorWidgetID
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    HStack(spacing: 12) {
                        Image(systemName: widgetID.icon).font(.system(size: 24, weight: .bold)).foregroundStyle(widgetID.accent)
                            .frame(width: 50, height: 50).background(widgetID.accent.opacity(0.12)).clipShape(RoundedRectangle(cornerRadius: 12))
                        VStack(alignment: .leading, spacing: 3) {
                            Text(widgetID.title).font(.system(size: 17, weight: .bold)).foregroundStyle(LabTheme.primaryText)
                            Text(widgetID.subtitle).font(.system(size: 12)).foregroundStyle(LabTheme.secondaryText)
                        }
                    }
                    infoSection(title: "WHAT IT MEASURES", text: widgetID.infoOverview)
                    infoSection(title: "HARDWARE & FRAMEWORKS", text: widgetID.hardwareSource)
                    infoSection(title: "OPERATING NOTES", text: widgetID.usageTips)
                }
                .padding(16)
            }
            .background(LabTheme.canvas.ignoresSafeArea())
            .navigationTitle("Technical Specifications")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Done") { dismiss() } } }
        }
    }

    private func infoSection(title: String, text: String) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title).font(.system(size: 11, weight: .bold, design: .monospaced)).foregroundStyle(widgetID.accent)
            Text(text).font(.system(size: 14)).foregroundStyle(LabTheme.primaryText).lineSpacing(3)
        }
        .padding(14).frame(maxWidth: .infinity, alignment: .leading)
        .background(LabTheme.cardSurface).overlay(RoundedRectangle(cornerRadius: 14).stroke(LabTheme.hairline, lineWidth: 1)).clipShape(RoundedRectangle(cornerRadius: 14))
    }
}

struct AllSensorsGuideSheet: View {
    @ObservedObject var registry: InstrumentRegistry
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section("Core Instruments (\(SensorWidgetID.allCases.count))") {
                    ForEach(SensorWidgetID.allCases) { item in
                        VStack(alignment: .leading, spacing: 6) {
                            Label(item.title, systemImage: item.icon).font(.system(size: 14, weight: .bold)).foregroundStyle(item.accent)
                            Text(item.infoOverview).font(.system(size: 13)).foregroundStyle(LabTheme.primaryText)
                            Text(item.hardwareSource).font(.system(size: 11, design: .monospaced)).foregroundStyle(LabTheme.secondaryText)
                        }
                        .padding(.vertical, 6)
                    }
                }
                Section("Instrument Plugins (\(registry.plugins.count))") {
                    ForEach(registry.plugins, id: \.id) { plugin in
                        VStack(alignment: .leading, spacing: 6) {
                            Label(plugin.title, systemImage: plugin.icon).font(.system(size: 14, weight: .bold)).foregroundStyle(plugin.accent)
                            Text(plugin.infoOverview).font(.system(size: 13)).foregroundStyle(LabTheme.primaryText)
                            Text(plugin.hardwareSource).font(.system(size: 11, design: .monospaced)).foregroundStyle(LabTheme.secondaryText)
                        }
                        .padding(.vertical, 6)
                    }
                }
            }
            .navigationTitle("All Instruments Guide")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Done") { dismiss() } } }
        }
    }
}

// MARK: - Interactive Local CSV / JSON / GPX / KML Data Viewer

struct LocalDataViewerSheet: View {
    @ObservedObject var library: LocalLogLibraryManager
    @Environment(\.dismiss) private var dismiss

    @State private var activeDataset: ParsedDataset? = nil
    @State private var selectedColumn: String = ""
    @State private var scrubIndex: Int? = nil
    @State private var showFileImporter: Bool = false
    @State private var statusMessage: String? = nil

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    if let ds = activeDataset {
                        datasetChartCard(ds)
                    } else {
                        Text(statusMessage ?? "Select a saved recording below or import any CSV/JSON/GPX/KML file.")
                            .font(.system(size: 13)).foregroundStyle(LabTheme.secondaryText)
                            .padding(14).frame(maxWidth: .infinity, alignment: .leading)
                            .background(LabTheme.cardSurface).overlay(RoundedRectangle(cornerRadius: 12).stroke(LabTheme.hairline, lineWidth: 1)).clipShape(RoundedRectangle(cornerRadius: 12))
                    }
                    savedLogsSection
                }
                .padding(16)
            }
            .background(LabTheme.canvas.ignoresSafeArea())
            .navigationTitle("Local Data Viewer")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Done") { dismiss() } } }
            .fileImporter(isPresented: $showFileImporter, allowedContentTypes: [.commaSeparatedText, .json, .plainText, .xml]) { result in
                if case .success(let url) = result {
                    if let imported = library.importExternalFile(from: url) { loadDataset(from: imported.url) }
                    else { loadDataset(from: url) }
                }
            }
            .onAppear {
                library.refreshFiles()
                if activeDataset == nil, let first = library.files.first { loadDataset(from: first.url) }
            }
        }
    }

    @ViewBuilder
    private func datasetChartCard(_ ds: ParsedDataset) -> some View {
        let values = ds.columnValues[selectedColumn] ?? []
        let minV = values.min() ?? 0
        let maxV = values.max() ?? 1
        let meanV = values.isEmpty ? 0 : values.reduce(0, +) / Double(values.count)
        let activeIdx = Swift.min(Swift.max(0, scrubIndex ?? (ds.rowCount - 1)), Swift.max(0, ds.rowCount - 1))

        VStack(alignment: .leading, spacing: 12) {
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text(ds.fileName).font(.system(size: 13, weight: .bold, design: .monospaced)).lineLimit(1)
                    Text("\(ds.rowCount) rows · Drag chart to scrub exact sample").font(.system(size: 11)).foregroundStyle(LabTheme.cobalt)
                }
                Spacer()
                ShareLink(item: ds.fileURL) { Image(systemName: "square.and.arrow.up").foregroundStyle(LabTheme.cobalt).frame(width: LabTheme.minTap, height: LabTheme.minTap) }
            }
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 6) {
                    ForEach(ds.numericColumns, id: \.self) { col in
                        Button(col) { selectedColumn = col }
                            .font(.system(size: 11, weight: .bold, design: .monospaced))
                            .padding(.horizontal, 10).frame(minHeight: 34)
                            .background(selectedColumn == col ? LabTheme.cobalt : LabTheme.wellSurface)
                            .foregroundStyle(selectedColumn == col ? .white : LabTheme.primaryText)
                            .clipShape(RoundedRectangle(cornerRadius: 8))
                    }
                }
            }
            GeometryReader { geo in
                Canvas { ctx, size in
                    guard values.count >= 2 else { return }
                    let span = Swift.max(maxV - minV, 1e-6)
                    let padTop: CGFloat = 14, padBot: CGFloat = 14, plotH = size.height - padTop - padBot
                    for step in 0...2 {
                        let y = padTop + plotH * CGFloat(step) / 2.0
                        var grid = Path(); grid.move(to: CGPoint(x: 0, y: y)); grid.addLine(to: CGPoint(x: size.width, y: y))
                        ctx.stroke(grid, with: .color(LabTheme.hairline), lineWidth: 1)
                    }
                    var line = Path()
                    for (i, v) in values.enumerated() {
                        let x = size.width * CGFloat(i) / CGFloat(values.count - 1)
                        let y = padTop + plotH * (1.0 - CGFloat((v - minV) / span))
                        if i == 0 { line.move(to: CGPoint(x: x, y: y)) } else { line.addLine(to: CGPoint(x: x, y: y)) }
                    }
                    ctx.stroke(line, with: .color(LabTheme.cobalt), lineWidth: 2)
                    if activeIdx < values.count {
                        let sx = size.width * CGFloat(activeIdx) / CGFloat(Swift.max(1, values.count - 1))
                        let sy = padTop + plotH * (1.0 - CGFloat((values[activeIdx] - minV) / span))
                        var hair = Path(); hair.move(to: CGPoint(x: sx, y: 0)); hair.addLine(to: CGPoint(x: sx, y: size.height))
                        ctx.stroke(hair, with: .color(LabTheme.crimson), lineWidth: 1.5)
                        ctx.fill(Path(ellipseIn: CGRect(x: sx - 5, y: sy - 5, width: 10, height: 10)), with: .color(LabTheme.crimson))
                    }
                }
                .contentShape(Rectangle())
                .gesture(DragGesture(minimumDistance: 0).onChanged { gesture in
                    guard ds.rowCount > 1 else { return }
                    let frac = Swift.max(0.0, Swift.min(1.0, gesture.location.x / Swift.max(1.0, geo.size.width)))
                    scrubIndex = Int((frac * Double(ds.rowCount - 1)).rounded())
                })
            }
            .frame(height: 190).background(LabTheme.wellSurface).overlay(RoundedRectangle(cornerRadius: 10).stroke(LabTheme.hairline, lineWidth: 1)).clipShape(RoundedRectangle(cornerRadius: 10))
            if activeIdx < ds.timeLabels.count && activeIdx < values.count {
                HStack(spacing: 8) {
                    MetricCell(label: "TIMESTAMP", value: ds.timeLabels[activeIdx])
                    MetricCell(label: selectedColumn.uppercased(), value: String(format: "%.4f", values[activeIdx]))
                }
                HStack(spacing: 8) {
                    MetricCell(label: "MIN", value: String(format: "%.3f", minV))
                    MetricCell(label: "MEAN", value: String(format: "%.3f", meanV))
                    MetricCell(label: "MAX", value: String(format: "%.3f", maxV))
                }
            }
        }
        .padding(14).background(LabTheme.cardSurface).overlay(RoundedRectangle(cornerRadius: 14).stroke(LabTheme.hairline, lineWidth: 1)).clipShape(RoundedRectangle(cornerRadius: 14))
    }

    private var savedLogsSection: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("LOCAL SAVED LOGS (\(library.files.count))").font(.system(size: 11, weight: .bold, design: .monospaced)).foregroundStyle(LabTheme.secondaryText)
                Spacer()
                Button { showFileImporter = true } label: { Label("Import", systemImage: "folder.badge.plus") }
                    .buttonStyle(LabActionButtonStyle(color: LabTheme.cobalt))
            }
            if library.files.isEmpty {
                Text("No logs saved yet.").font(.system(size: 12)).foregroundStyle(LabTheme.secondaryText).padding(12).frame(maxWidth: .infinity, alignment: .leading).background(LabTheme.cardSurface).clipShape(RoundedRectangle(cornerRadius: 10))
            } else {
                ForEach(library.files) { item in
                    HStack(spacing: 10) {
                        Button { loadDataset(from: item.url) } label: {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.name).font(.system(size: 12, weight: .semibold, design: .monospaced)).foregroundStyle(LabTheme.primaryText).lineLimit(1)
                                Text("\(item.ext) · \(ByteCountFormatter.string(fromByteCount: item.byteSize, countStyle: .file))").font(.system(size: 11)).foregroundStyle(LabTheme.secondaryText)
                            }
                            .frame(maxWidth: .infinity, minHeight: LabTheme.minTap, alignment: .leading)
                        }
                        ShareLink(item: item.url) { Image(systemName: "square.and.arrow.up").foregroundStyle(LabTheme.cobalt).frame(width: 40, height: LabTheme.minTap) }
                        Button(role: .destructive) {
                            if activeDataset?.fileURL == item.url { activeDataset = nil }
                            library.deleteFile(item)
                        } label: { Image(systemName: "trash").foregroundStyle(LabTheme.crimson).frame(width: 40, height: LabTheme.minTap) }
                    }
                    .padding(.horizontal, 12).background(LabTheme.cardSurface).overlay(RoundedRectangle(cornerRadius: 10).stroke(LabTheme.hairline, lineWidth: 1)).clipShape(RoundedRectangle(cornerRadius: 10))
                }
            }
        }
    }

    private func loadDataset(from url: URL) {
        if let parsed = library.parseFile(at: url) {
            activeDataset = parsed
            selectedColumn = parsed.numericColumns.first(where: { !$0.lowercased().contains("elapsed") }) ?? parsed.numericColumns.first ?? ""
            scrubIndex = nil
            statusMessage = nil
        } else {
            statusMessage = "Could not parse numeric columns from \(url.lastPathComponent)."
        }
    }
}

// MARK: - Full-Screen Interactive Celestial Sky Map

private struct CatalogStar: Identifiable {
    let id: String; let name: String; let raHours: Double; let decDeg: Double; let magnitude: Double; let colorHex: UInt32
}

private struct CatalogConstellation {
    let name: String; let pairs: [(String, String)]
}

private enum StarSkyCatalog {
    static let stars: [CatalogStar] = [
        CatalogStar(id: "betelgeuse", name: "Betelgeuse", raHours: 5.919, decDeg: 7.407, magnitude: 0.42, colorHex: 0xFFAE70),
        CatalogStar(id: "rigel", name: "Rigel", raHours: 5.242, decDeg: -8.202, magnitude: 0.13, colorHex: 0xB8D8FF),
        CatalogStar(id: "bellatrix", name: "Bellatrix", raHours: 5.419, decDeg: 6.350, magnitude: 1.64, colorHex: 0xC6DFFF),
        CatalogStar(id: "alnilam", name: "Alnilam", raHours: 5.603, decDeg: -1.202, magnitude: 1.69, colorHex: 0xC0DCFF),
        CatalogStar(id: "alnitak", name: "Alnitak", raHours: 5.679, decDeg: -1.943, magnitude: 1.77, colorHex: 0xC0DCFF),
        CatalogStar(id: "mintaka", name: "Mintaka", raHours: 5.533, decDeg: -0.299, magnitude: 2.23, colorHex: 0xC6DFFF),
        CatalogStar(id: "saiph", name: "Saiph", raHours: 5.796, decDeg: -9.670, magnitude: 2.09, colorHex: 0xC6DFFF),
        CatalogStar(id: "dubhe", name: "Dubhe", raHours: 11.062, decDeg: 61.751, magnitude: 1.79, colorHex: 0xFFD9A0),
        CatalogStar(id: "merak", name: "Merak", raHours: 11.031, decDeg: 56.382, magnitude: 2.37, colorHex: 0xE8F1FF),
        CatalogStar(id: "phecda", name: "Phecda", raHours: 11.897, decDeg: 53.695, magnitude: 2.44, colorHex: 0xE8F1FF),
        CatalogStar(id: "megrez", name: "Megrez", raHours: 12.257, decDeg: 57.033, magnitude: 3.31, colorHex: 0xEBF3FF),
        CatalogStar(id: "alioth", name: "Alioth", raHours: 12.900, decDeg: 55.960, magnitude: 1.77, colorHex: 0xE8F1FF),
        CatalogStar(id: "mizar", name: "Mizar", raHours: 13.399, decDeg: 54.925, magnitude: 2.23, colorHex: 0xEBF3FF),
        CatalogStar(id: "alkaid", name: "Alkaid", raHours: 13.792, decDeg: 49.313, magnitude: 1.86, colorHex: 0xC8E0FF),
        CatalogStar(id: "caph", name: "Caph", raHours: 0.153, decDeg: 59.150, magnitude: 2.27, colorHex: 0xFFF4D6),
        CatalogStar(id: "schedar", name: "Schedar", raHours: 0.675, decDeg: 56.537, magnitude: 2.23, colorHex: 0xFFD29A),
        CatalogStar(id: "gammacas", name: "Gamma Cas", raHours: 0.945, decDeg: 60.717, magnitude: 2.47, colorHex: 0xC4DDFF),
        CatalogStar(id: "ruchbah", name: "Ruchbah", raHours: 1.430, decDeg: 60.235, magnitude: 2.68, colorHex: 0xE5F0FF),
        CatalogStar(id: "segin", name: "Segin", raHours: 1.906, decDeg: 63.670, magnitude: 3.37, colorHex: 0xC6DFFF),
        CatalogStar(id: "deneb", name: "Deneb", raHours: 20.690, decDeg: 45.280, magnitude: 1.25, colorHex: 0xE6F1FF),
        CatalogStar(id: "sadr", name: "Sadr", raHours: 20.370, decDeg: 40.257, magnitude: 2.20, colorHex: 0xFFF2CC),
        CatalogStar(id: "gienahcyg", name: "Gienah Cyg", raHours: 20.770, decDeg: 33.970, magnitude: 2.46, colorHex: 0xFFD9A6),
        CatalogStar(id: "deltacyg", name: "Delta Cyg", raHours: 19.750, decDeg: 45.131, magnitude: 2.87, colorHex: 0xDCEBFF),
        CatalogStar(id: "albireo", name: "Albireo", raHours: 19.512, decDeg: 27.960, magnitude: 3.08, colorHex: 0xFFD496),
        CatalogStar(id: "vega", name: "Vega", raHours: 18.616, decDeg: 38.784, magnitude: 0.03, colorHex: 0xCFE4FF),
        CatalogStar(id: "sheliak", name: "Sheliak", raHours: 18.835, decDeg: 33.363, magnitude: 3.45, colorHex: 0xD4E6FF),
        CatalogStar(id: "sulafat", name: "Sulafat", raHours: 18.982, decDeg: 32.690, magnitude: 3.24, colorHex: 0xD8E9FF),
        CatalogStar(id: "epslyr", name: "Epsilon Lyr", raHours: 18.739, decDeg: 39.670, magnitude: 3.85, colorHex: 0xE8F1FF),
        CatalogStar(id: "antares", name: "Antares", raHours: 16.490, decDeg: -26.432, magnitude: 0.96, colorHex: 0xFF9666),
        CatalogStar(id: "shaula", name: "Shaula", raHours: 17.560, decDeg: -37.104, magnitude: 1.63, colorHex: 0xC0DCFF),
        CatalogStar(id: "sargas", name: "Sargas", raHours: 17.622, decDeg: -42.998, magnitude: 1.87, colorHex: 0xFFF3D4),
        CatalogStar(id: "dschubba", name: "Dschubba", raHours: 16.005, decDeg: -22.622, magnitude: 2.32, colorHex: 0xC2DDFF),
        CatalogStar(id: "graffias", name: "Graffias", raHours: 16.091, decDeg: -19.805, magnitude: 2.62, colorHex: 0xC6DFFF),
        CatalogStar(id: "larawag", name: "Larawag", raHours: 16.836, decDeg: -34.293, magnitude: 2.29, colorHex: 0xFFD29A),
        CatalogStar(id: "regulus", name: "Regulus", raHours: 10.139, decDeg: 11.967, magnitude: 1.35, colorHex: 0xCBE2FF),
        CatalogStar(id: "denebola", name: "Denebola", raHours: 11.818, decDeg: 14.572, magnitude: 2.14, colorHex: 0xE6F1FF),
        CatalogStar(id: "algieba", name: "Algieba", raHours: 10.333, decDeg: 19.841, magnitude: 2.08, colorHex: 0xFFD89E),
        CatalogStar(id: "zosma", name: "Zosma", raHours: 11.235, decDeg: 20.524, magnitude: 2.56, colorHex: 0xEBF3FF),
        CatalogStar(id: "chertan", name: "Chertan", raHours: 11.237, decDeg: 15.429, magnitude: 3.34, colorHex: 0xEBF3FF),
        CatalogStar(id: "adhafera", name: "Adhafera", raHours: 10.278, decDeg: 23.417, magnitude: 3.44, colorHex: 0xFFF3D4),
        CatalogStar(id: "aldebaran", name: "Aldebaran", raHours: 4.599, decDeg: 16.509, magnitude: 0.85, colorHex: 0xFFB878),
        CatalogStar(id: "elnath", name: "Elnath", raHours: 5.438, decDeg: 28.608, magnitude: 1.65, colorHex: 0xCBE2FF),
        CatalogStar(id: "alcyone", name: "Alcyone", raHours: 3.791, decDeg: 24.105, magnitude: 2.87, colorHex: 0xC8E0FF),
        CatalogStar(id: "zetatau", name: "Tianguan", raHours: 5.627, decDeg: 21.143, magnitude: 3.00, colorHex: 0xC6DFFF),
        CatalogStar(id: "ain", name: "Ain", raHours: 4.477, decDeg: 19.180, magnitude: 3.53, colorHex: 0xFFD8A0),
        CatalogStar(id: "sirius", name: "Sirius", raHours: 6.752, decDeg: -16.716, magnitude: -1.46, colorHex: 0xD2E8FF),
        CatalogStar(id: "canopus", name: "Canopus", raHours: 6.399, decDeg: -52.696, magnitude: -0.74, colorHex: 0xFFF7E6),
        CatalogStar(id: "arcturus", name: "Arcturus", raHours: 14.261, decDeg: 19.182, magnitude: -0.05, colorHex: 0xFFC282),
        CatalogStar(id: "capella", name: "Capella", raHours: 5.278, decDeg: 45.998, magnitude: 0.08, colorHex: 0xFFF0C2),
        CatalogStar(id: "procyon", name: "Procyon", raHours: 7.655, decDeg: 5.225, magnitude: 0.34, colorHex: 0xFFF6DE),
        CatalogStar(id: "altair", name: "Altair", raHours: 19.846, decDeg: 8.868, magnitude: 0.77, colorHex: 0xE6F1FF),
        CatalogStar(id: "spica", name: "Spica", raHours: 13.420, decDeg: -11.161, magnitude: 0.97, colorHex: 0xBEDBFF),
        CatalogStar(id: "pollux", name: "Pollux", raHours: 7.755, decDeg: 28.026, magnitude: 1.14, colorHex: 0xFFD699),
        CatalogStar(id: "polaris", name: "Polaris", raHours: 2.530, decDeg: 89.264, magnitude: 1.98, colorHex: 0xFFF5D9)
    ]

    static let constellations: [CatalogConstellation] = [
        CatalogConstellation(name: "Orion", pairs: [("betelgeuse", "bellatrix"), ("betelgeuse", "alnitak"), ("bellatrix", "mintaka"), ("mintaka", "alnilam"), ("alnilam", "alnitak"), ("alnitak", "saiph"), ("mintaka", "rigel"), ("rigel", "saiph")]),
        CatalogConstellation(name: "Ursa Major", pairs: [("dubhe", "merak"), ("merak", "phecda"), ("phecda", "megrez"), ("megrez", "dubhe"), ("megrez", "alioth"), ("alioth", "mizar"), ("mizar", "alkaid")]),
        CatalogConstellation(name: "Cassiopeia", pairs: [("caph", "schedar"), ("schedar", "gammacas"), ("gammacas", "ruchbah"), ("ruchbah", "segin")]),
        CatalogConstellation(name: "Cygnus", pairs: [("deneb", "sadr"), ("sadr", "albireo"), ("gienahcyg", "sadr"), ("sadr", "deltacyg")]),
        CatalogConstellation(name: "Lyra", pairs: [("vega", "epslyr"), ("vega", "sheliak"), ("sheliak", "sulafat"), ("sulafat", "vega")]),
        CatalogConstellation(name: "Scorpius", pairs: [("graffias", "dschubba"), ("dschubba", "antares"), ("antares", "larawag"), ("larawag", "sargas"), ("sargas", "shaula")]),
        CatalogConstellation(name: "Leo", pairs: [("regulus", "algieba"), ("algieba", "adhafera"), ("algieba", "zosma"), ("zosma", "denebola"), ("denebola", "chertan"), ("chertan", "regulus")]),
        CatalogConstellation(name: "Taurus", pairs: [("alcyone", "ain"), ("ain", "aldebaran"), ("ain", "elnath"), ("aldebaran", "zetatau")])
    ]

    static func localSiderealTimeDeg(date: Date, lonDeg: Double) -> Double {
        let jd = (date.timeIntervalSince1970 / 86400.0) + 2440587.5
        let d = jd - 2451545.0
        let gmst = (280.46061837 + 360.98564736629 * d).truncatingRemainder(dividingBy: 360.0)
        var lst = (gmst + lonDeg).truncatingRemainder(dividingBy: 360.0)
        if lst < 0 { lst += 360.0 }
        return lst
    }

    static func equatorialToHorizontal(raHours: Double, decDeg: Double, latDeg: Double, lstDeg: Double) -> (az: Double, alt: Double) {
        let d2r = Double.pi / 180.0, r2d = 180.0 / Double.pi
        var ha = (lstDeg - raHours * 15.0).truncatingRemainder(dividingBy: 360.0)
        if ha < -180 { ha += 360 }; if ha > 180 { ha -= 360 }
        let latR = latDeg * d2r, decR = decDeg * d2r, haR = ha * d2r
        let sinAlt = Darwin.sin(latR) * Darwin.sin(decR) + Darwin.cos(latR) * Darwin.cos(decR) * Darwin.cos(haR)
        let altR = Darwin.asin(Swift.min(Swift.max(sinAlt, -1.0), 1.0))
        let cosAz = (Darwin.sin(decR) - Darwin.sin(latR) * Darwin.sin(altR)) / Swift.max(Darwin.cos(latR) * Darwin.cos(altR), 1e-6)
        var az = Darwin.acos(Swift.min(Swift.max(cosAz, -1.0), 1.0)) * r2d
        if Darwin.sin(haR) > 0 { az = 360.0 - az }
        return (az, altR * r2d)
    }
}

struct StarMapView: View {
    @ObservedObject var location: LocationSensorManager
    @ObservedObject var motion: MotionSensorManager
    @ObservedObject var atomicTime: AtomicTimeManager
    @Environment(\.dismiss) private var dismiss

    @State private var manualDragMode: Bool = false
    @State private var manualAzDeg: Double = 180.0
    @State private var manualAltDeg: Double = 35.0
    @State private var showConstellations: Bool = true
    @State private var showLabels: Bool = true

    var body: some View {
        let lat = location.latitude ?? 45.14
        let lon = location.longitude ?? -93.15
        let now = atomicTime.atomicDate
        let lst = StarSkyCatalog.localSiderealTimeDeg(date: now, lonDeg: lon)
        let sun = LocationSensorManager.computeSolarPosition(latDeg: lat, lonDeg: lon, date: now)
        let moon = LocationSensorManager.computeMoonTelemetry(latDeg: lat, lonDeg: lon, date: now)
        let look = currentLookBasis()

        ZStack {
            Color(red: 0.04, green: 0.06, blue: 0.10).ignoresSafeArea()
            Canvas { ctx, size in
                let center = CGPoint(x: size.width / 2, y: size.height / 2)
                let fovScale = Swift.min(size.width, size.height) * 0.92
                func project(azDeg: Double, altDeg: Double) -> CGPoint? {
                    let vWorld = enuVector(azDeg: azDeg, altDeg: altDeg)
                    let z = simd_dot(vWorld, look.forward)
                    guard z > 0.15 else { return nil }
                    return CGPoint(x: center.x + CGFloat(simd_dot(vWorld, look.right) / z) * fovScale, y: center.y - CGFloat(simd_dot(vWorld, look.up) / z) * fovScale)
                }
                var horizon = Path(); var started = false
                for deg in stride(from: 0.0, through: 360.0, by: 6.0) {
                    if let pt = project(azDeg: deg, altDeg: 0.0) {
                        if !started { horizon.move(to: pt); started = true } else { horizon.addLine(to: pt) }
                    } else { started = false }
                }
                ctx.stroke(horizon, with: .color(.white.opacity(0.35)), style: StrokeStyle(lineWidth: 1.2, dash: [6, 6]))
                for (lbl, az) in [("N", 0.0), ("NE", 45.0), ("E", 90.0), ("SE", 135.0), ("S", 180.0), ("SW", 225.0), ("W", 270.0), ("NW", 315.0)] {
                    if let pt = project(azDeg: az, altDeg: 1.5) {
                        ctx.draw(Text(lbl).font(.system(size: 12, weight: .bold, design: .monospaced)).foregroundStyle(.white.opacity(0.8)), at: pt)
                    }
                }
                var starPts: [String: CGPoint] = [:]
                for star in StarSkyCatalog.stars {
                    let h = StarSkyCatalog.equatorialToHorizontal(raHours: star.raHours, decDeg: star.decDeg, latDeg: lat, lstDeg: lst)
                    if let pt = project(azDeg: h.az, altDeg: h.alt) { starPts[star.id] = pt }
                }
                if showConstellations {
                    for c in StarSkyCatalog.constellations {
                        var lines = Path()
                        for (a, b) in c.pairs {
                            if let pa = starPts[a], let pb = starPts[b] { lines.move(to: pa); lines.addLine(to: pb) }
                        }
                        ctx.stroke(lines, with: .color(Color(red: 0.35, green: 0.58, blue: 0.85).opacity(0.65)), lineWidth: 1.1)
                    }
                }
                for star in StarSkyCatalog.stars {
                    guard let pt = starPts[star.id] else { continue }
                    let r = Swift.max(2.0, CGFloat(4.6 - star.magnitude * 0.8))
                    ctx.fill(Path(ellipseIn: CGRect(x: pt.x - r, y: pt.y - r, width: r * 2, height: r * 2)), with: .color(hexColor(star.colorHex)))
                    if showLabels && star.magnitude < 2.2 {
                        ctx.draw(Text(star.name).font(.system(size: 11, weight: .semibold)).foregroundStyle(.white.opacity(0.85)), at: CGPoint(x: pt.x, y: pt.y - r - 9))
                    }
                }
                if let sp = project(azDeg: sun.azimuthDeg, altDeg: sun.elevationDeg) {
                    ctx.fill(Path(ellipseIn: CGRect(x: sp.x - 10, y: sp.y - 10, width: 20, height: 20)), with: .color(.yellow))
                    ctx.draw(Text("SUN").font(.system(size: 10, weight: .bold, design: .monospaced)).foregroundStyle(.yellow), at: CGPoint(x: sp.x, y: sp.y - 17))
                }
                if let mAz = moon.azimuthDeg, let mEl = moon.elevationDeg, let mp = project(azDeg: mAz, altDeg: mEl) {
                    ctx.fill(Path(ellipseIn: CGRect(x: mp.x - 8, y: mp.y - 8, width: 16, height: 16)), with: .color(.white))
                    ctx.draw(Text("MOON \(Int(moon.illuminationPct))%").font(.system(size: 10, weight: .bold, design: .monospaced)).foregroundStyle(.white), at: CGPoint(x: mp.x, y: mp.y - 15))
                }
                ctx.stroke(Path(ellipseIn: CGRect(x: center.x - 16, y: center.y - 16, width: 32, height: 32)), with: .color(.white.opacity(0.55)), lineWidth: 1.2)
            }
            .gesture(DragGesture().onChanged { val in
                guard manualDragMode || motion.attitudeMatrix == nil else { return }
                manualAzDeg = (manualAzDeg - Double(val.translation.width) * 0.04).truncatingRemainder(dividingBy: 360.0)
                if manualAzDeg < 0 { manualAzDeg += 360.0 }
                manualAltDeg = Swift.max(-40.0, Swift.min(89.0, manualAltDeg + Double(val.translation.height) * 0.03))
            })
            VStack {
                HStack {
                    VStack(alignment: .leading, spacing: 2) {
                        Text("CELESTIAL SKY MAP").font(.system(size: 14, weight: .bold, design: .monospaced)).foregroundStyle(.white)
                        Text(String(format: "Az %.0f° | Alt %+.0f° | %@", look.azDeg, look.altDeg, (manualDragMode || motion.attitudeMatrix == nil) ? "Manual" : "Live IMU"))
                            .font(.system(size: 11, design: .monospaced)).foregroundStyle(.white.opacity(0.78))
                    }
                    Spacer()
                    Button { dismiss() } label: {
                        Image(systemName: "xmark.circle.fill").font(.system(size: 28)).foregroundStyle(.white).frame(width: LabTheme.minTap, height: LabTheme.minTap)
                    }
                }
                .padding(16)
                Spacer()
                HStack(spacing: 10) {
                    Toggle("Lines", isOn: $showConstellations).toggleStyle(.button).tint(LabTheme.cobalt)
                    Toggle("Labels", isOn: $showLabels).toggleStyle(.button).tint(LabTheme.cobalt)
                    Toggle(manualDragMode ? "Manual" : "Live IMU", isOn: $manualDragMode).toggleStyle(.button).tint(LabTheme.teal)
                }
                .padding(12).background(Color.black.opacity(0.7)).clipShape(RoundedRectangle(cornerRadius: 12)).padding(.bottom, 16)
            }
        }
    }

    private func enuVector(azDeg: Double, altDeg: Double) -> SIMD3<Double> {
        let az = azDeg * .pi / 180.0, alt = altDeg * .pi / 180.0
        return SIMD3<Double>(Darwin.cos(alt) * Darwin.sin(az), Darwin.cos(alt) * Darwin.cos(az), Darwin.sin(alt))
    }

    private func currentLookBasis() -> (forward: SIMD3<Double>, right: SIMD3<Double>, up: SIMD3<Double>, azDeg: Double, altDeg: Double) {
        if manualDragMode || motion.attitudeMatrix == nil {
            let fwd = enuVector(azDeg: manualAzDeg, altDeg: manualAltDeg)
            let right = simd_normalize(simd_cross(fwd, SIMD3<Double>(0, 0, 1)))
            let up = simd_normalize(simd_cross(right, fwd))
            return (fwd, right, up, manualAzDeg, manualAltDeg)
        }
        let r = motion.attitudeMatrix!
        func toENU(_ v: SIMD3<Double>) -> SIMD3<Double> { simd_normalize(SIMD3<Double>(-v.y, v.x, v.z)) }
        let fwd = toENU(SIMD3<Double>(-r.m13, -r.m23, -r.m33))
        let right = toENU(SIMD3<Double>(r.m11, r.m21, r.m31))
        let up = toENU(SIMD3<Double>(r.m12, r.m22, r.m32))
        var az = Darwin.atan2(fwd.x, fwd.y) * 180.0 / .pi
        if az < 0 { az += 360.0 }
        let alt = Darwin.asin(Swift.max(-1.0, Swift.min(1.0, fwd.z))) * 180.0 / .pi
        return (fwd, right, up, az, alt)
    }

    private func hexColor(_ hex: UInt32) -> Color {
        Color(red: Double((hex >> 16) & 0xFF) / 255.0, green: Double((hex >> 8) & 0xFF) / 255.0, blue: Double(hex & 0xFF) / 255.0)
    }
}

// MARK: - 1024x1024 Precision Instrument App Icon Exporter

struct AppIconArtworkView: View {
    private let bgPaper = Color(red: 0.96, green: 0.965, blue: 0.975)
    private let dialFace = Color.white
    private let dialBorder = Color(red: 0.78, green: 0.81, blue: 0.86)
    private let majorInk = Color(red: 0.08, green: 0.11, blue: 0.16)
    private let minorInk = Color(red: 0.45, green: 0.50, blue: 0.58)
    private let signalCobalt = Color(red: 0.07, green: 0.33, blue: 0.72)

    var body: some View {
        Canvas { ctx, size in
            let rect = CGRect(origin: .zero, size: size)
            let center = CGPoint(x: 512, y: 512)
            ctx.fill(Path(rect), with: .color(bgPaper))
            let dialRect = CGRect(x: center.x - 364, y: center.y - 364, width: 728, height: 728)
            ctx.fill(Path(ellipseIn: dialRect), with: .color(dialFace))
            ctx.stroke(Path(ellipseIn: dialRect), with: .color(dialBorder), lineWidth: 8)
            ctx.fill(Path(roundedRect: CGRect(x: 501, y: 176, width: 22, height: 60), cornerRadius: 4), with: .color(signalCobalt))
            for step in 1..<12 {
                let angle = Double(step) * 30.0 * .pi / 180.0
                let isCard = (step % 3 == 0)
                let p1 = CGPoint(x: center.x + CGFloat(Darwin.sin(angle) * 328), y: center.y - CGFloat(Darwin.cos(angle) * 328))
                let p2 = CGPoint(x: center.x + CGFloat(Darwin.sin(angle) * (isCard ? 282 : 296)), y: center.y - CGFloat(Darwin.cos(angle) * (isCard ? 282 : 296)))
                var tick = Path(); tick.move(to: p1); tick.addLine(to: p2)
                ctx.stroke(tick, with: .color(isCard ? majorInk : minorInk), style: StrokeStyle(lineWidth: isCard ? 18 : 10, lineCap: .round))
            }
            var axis = Path(); axis.move(to: CGPoint(x: 240, y: 512)); axis.addLine(to: CGPoint(x: 784, y: 512))
            ctx.stroke(axis, with: .color(dialBorder), lineWidth: 6)
            var wave = Path()
            wave.move(to: CGPoint(x: 252, y: 512)); wave.addLine(to: CGPoint(x: 368, y: 512))
            wave.addLine(to: CGPoint(x: 452, y: 348)); wave.addLine(to: CGPoint(x: 572, y: 676))
            wave.addLine(to: CGPoint(x: 656, y: 512)); wave.addLine(to: CGPoint(x: 772, y: 512))
            ctx.stroke(wave, with: .color(majorInk), style: StrokeStyle(lineWidth: 34, lineCap: .round, lineJoin: .round))
            ctx.fill(Path(ellipseIn: CGRect(x: center.x - 36, y: center.y - 36, width: 72, height: 72)), with: .color(dialFace))
            ctx.fill(Path(ellipseIn: CGRect(x: center.x - 22, y: center.y - 22, width: 44, height: 44)), with: .color(signalCobalt))
        }
        .frame(width: 1024, height: 1024)
    }
}

struct AppIconExporterSheet: View {
    @Environment(\.dismiss) private var dismiss
    @State private var exportedURL: URL? = nil

    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                AppIconArtworkView().scaleEffect(0.22).frame(width: 225, height: 225)
                    .clipShape(RoundedRectangle(cornerRadius: 48)).overlay(RoundedRectangle(cornerRadius: 48).stroke(LabTheme.hairline, lineWidth: 1))
                Text("Export the 1024x1024 PNG icon, AirDrop to your Mac, and drag into Xcode Assets -> AppIcon.")
                    .font(.system(size: 13)).foregroundStyle(LabTheme.secondaryText).multilineTextAlignment(.center).padding(.horizontal, 24)
                if let url = exportedURL {
                    ShareLink(item: url) { Label("Share AppIcon-1024.png", systemImage: "square.and.arrow.up").frame(maxWidth: .infinity) }
                        .buttonStyle(LabActionButtonStyle(color: LabTheme.cobalt, isActive: true))
                        .padding(.horizontal, 24)
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(LabTheme.canvas.ignoresSafeArea())
            .navigationTitle("App Icon Exporter")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar { ToolbarItem(placement: .topBarTrailing) { Button("Done") { dismiss() } } }
            .onAppear {
                let renderer = ImageRenderer(content: AppIconArtworkView())
                renderer.scale = 1.0
                if let uiImg = renderer.uiImage, let data = uiImg.pngData() {
                    let url = FileManager.default.temporaryDirectory.appendingPathComponent("AppIcon-1024.png")
                    try? data.write(to: url)
                    exportedURL = url
                }
            }
        }
    }
}
