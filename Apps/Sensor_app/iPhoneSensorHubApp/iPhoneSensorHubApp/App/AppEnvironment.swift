import Foundation
import Combine
import UIKit
import ScriptKit

/// Composition root: instantiates and wires Platform hubs, Instrument engines,
/// the unified InstrumentRegistry, DashboardLayoutStore (v6), and LifecycleCoordinator.
@MainActor
final class AppEnvironment: ObservableObject {
    // Platform hubs (UI-free, instrument-agnostic)
    let motion = MotionHub()
    let location = LocationHub()
    let audioHub = AudioEngineHub()
    let recorder = TelemetryRecorderManager()
    let logLibrary = LocalLogLibraryManager()
    let sharedContext = SharedSensorContext()

    // Shared domain engines (owned here so cross-tab/cross-instrument sharing stays explicit)
    let atomicTime = AtomicTimeManager()
    let power = PowerTelemetryManager()
    let temperature = TemperatureTelemetryManager()
    let optical = OpticalDepthManager()
    let manualCam = ManualCameraManager()
    let cameraExtras = CameraExtrasManager()
    let navTrack = NavigationTrackManager()
    let vibrationFFT = VibrationFFTEngine()
    let emfAnomaly = EMFAnomalyEngine()
    let variometer = VariometerEngine()
    let headphone = HeadphoneMotionSensorManager()
    let audioFFT = AudioSensorManager()
    let taptic = TapticResonanceManager()
    let compute = ComputeProMotionEngine()
    let computeBench = ComputeBenchManager()
    let cellular = CellularIPEngine()
    let proximity = ProximityEngine()
    let radioScanner = RadioStationManager()
    #if NFC_ENABLED
    let nfcRfid = NFCRFIDManager()
    #endif
    let flashlight = FlashlightLabManager()
    let satellite = SatelliteRadarManager()

    private let liveSensorCache = LiveSensorCache()
    private var liveCacheTimer: Timer?
    let registry: InstrumentRegistry
    let layout = DashboardLayoutStore()
    let lifecycle: LifecycleCoordinator

    init() {
        // Point ScriptKit at SensorLogStore's Documents/SensorLogs directory without creating a package dependency.
        ScriptFileStore.configureDataDirectory {
            LocalLogLibraryManager.logsDirectoryURL()
        }
        let cache = liveSensorCache
        ScriptFileStore.configureLiveSensorProvider {
            cache.snapshot()
        }

        sharedContext.bindIfNeeded(
            motion: motion,
            location: location,
            audioHub: audioHub,
            recorder: recorder,
            logLibrary: logLibrary
        )

        optical.sharedContext = sharedContext
        manualCam.sharedContext = sharedContext
        cameraExtras.sharedContext = sharedContext
        navTrack.sharedContext = sharedContext
        vibrationFFT.sharedContext = sharedContext
        emfAnomaly.sharedContext = sharedContext
        variometer.sharedContext = sharedContext
        audioFFT.sharedContext = sharedContext
        computeBench.sharedContext = sharedContext
        radioScanner.sharedContext = sharedContext
        #if NFC_ENABLED
        nfcRfid.sharedContext = sharedContext
        #endif
        flashlight.sharedContext = sharedContext

        motion.onVibrationSample = { [weak taptic] vibG in
            taptic?.recordChassisVibration(vibG)
        }

        // Assemble unified registry across all 7 domain tabs
        var allInstruments: [any InstrumentPlugin] = [
            // Navigation & Sky
            AtomicTimeInstrument(atomicTime: atomicTime, location: location, motion: motion),
            AstronomySkyInstrument(atomicTime: atomicTime, location: location, motion: motion),
            GNSSGlobeInstrument(location: location),
            GPXTrackInstrument(navTrack: navTrack, location: location, logLibrary: logLibrary),
            IndoorPDRInstrument(navTrack: navTrack),
            SatelliteRadarInstrument(satellite: satellite, location: location, motion: motion, cellular: cellular),

            // Motion & Body
            SpiritLevelInstrument(motion: motion),
            IMUEMFScopeInstrument(motion: motion, logLibrary: logLibrary),
            VibrationFFTInstrument(engine: vibrationFFT),
            MachineHealthPlugin(vibrationFFT: vibrationFFT),
            BatchedVibrationFFTPlugin(),
            GamepadIMUPlugin(),
            EMFAnomalyInstrument(engine: emfAnomaly),
            VariometerInstrument(engine: variometer),
            AirPodsIMUInstrument(headphone: headphone, motion: motion),
            TapticInstrument(taptic: taptic, motion: motion),
            VehicleGGTimerPlugin(),
            PhysicsLabPlugin(),
            PPGHeartRatePlugin(),

            // Optics & 3D
            ManualCameraInstrument(manualCam: manualCam, location: location),
            ProRAWInstrument(cameraExtras: cameraExtras),
            MacroBracketInstrument(cameraExtras: cameraExtras),
            LightMeterInstrument(optical: optical),
            OpticalFlickerPlugin(),
            TorchStrobeInstrument(flashlight: flashlight),
            CameraScopesColorPlugin(),
            VisionOCRBarcodePlugin(),

            // 3D Depth & Spatial (grouped under Optics & 3D)
            LiDARDepthInstrument(optical: optical),
            TrueDepthInstrument(optical: optical),
            LiDARARMeasurePlugin(),
            SpatialCapturePlugin(),
            UWBRadarPlugin(),

            // Audio & Acoustics
            AcousticFFTInstrument(audio: audioFFT, logLibrary: logLibrary),
            SignalGeneratorPlugin(),
            RoomRT60Plugin(),
            UltrasonicSonarPlugin(),
            DopplerVelocimeterPlugin(),
            DTMFModemPlugin(),
            SpatialMicMatrixPlugin(),
            AudioIntelligencePlugin(),
            InternetRadioInstrument(radioScanner: radioScanner, location: location),

            // Wireless & Network
            CellularIPInstrument(cellular: cellular),
            BluetoothLabPlugin(),
            WiFiRSSIRadarPlugin(),
            NetworkDiagnosticsPlugin(),
            MDNSInspectorPlugin(),
            MultipeerArrayPlugin(),
            TwoPhonePhysicsSyncPlugin(),

            // Silicon & System
            PowerThermalInstrument(power: power, temperature: temperature, location: location),
            ComputeProMotionInstrument(compute: compute, computeBench: computeBench),
            DisplayEDRPlugin(),
            ProximityInstrument(proximity: proximity),
            USBExternalIOPlugin(),
            TouchAndAuthPlugin(),
            SystemIntegrationsPlugin(),

            // Data & Tools
            ScriptWorkbenchPlugin(),
            AnomalyLoggerPlugin(),
            TriggerBuilderPlugin(),
            ExperimentNotebookPlugin(),
            CalibrationCenterPlugin(),
            DSPSelfTestPlugin(),
            TelemetryStreamerPlugin(),
            LocalDataViewerInstrument(logLibrary: logLibrary)
        ]

        #if HEALTHKIT_ENABLED
        allInstruments.append(HealthKitPlugin())
        #endif

        #if NFC_ENABLED
        allInstruments.append(NFCRFIDInstrument(nfcRfid: nfcRfid))
        #endif

        registry = InstrumentRegistry(plugins: allInstruments)
        lifecycle = LifecycleCoordinator(
            motion: motion,
            location: location,
            audioHub: audioHub,
            recorder: recorder,
            logLibrary: logLibrary,
            registry: registry,
            context: sharedContext
        )

        // Inject telemetry snapshot & SPL closures so Platform never imports Instruments.
        sharedContext.snapshotProvider = { [weak self] in
            guard let self else {
                return TelemetrySample(
                    timestampISO: LocalLogLibraryManager.isoFormatter.string(from: Date()),
                    offsetMs: 0, batteryPct: 0, netWatts: nil,
                    lat: nil, lon: nil, altM: nil, speedMps: nil, headingDeg: nil,
                    totalG: nil, vibG: nil, magUT: nil, pressureHPa: nil,
                    lidarCenterM: nil, mainLux: nil, estSPL: nil,
                    cpuPct: 0, netDownKBps: 0, liveHz: 60
                )
            }
            return self.makeCurrentTelemetrySample()
        }

        sharedContext.audioSPLProvider = { [weak audioFFT] in
            (isActive: audioFFT?.isActive ?? false, estimatedSPL: audioFFT?.estimatedSPL ?? 0)
        }
        sharedContext.atomicEpochProvider = { [weak atomicTime] in
            (atomicTime?.atomicDate ?? Date()).timeIntervalSince1970
        }
        sharedContext.localIPv4Provider = { [weak cellular] in
            cellular?.localIPv4 ?? "--"
        }
        sharedContext.torchToggleHandler = { [weak flashlight] in
            flashlight?.toggleTorch()
        }
        sharedContext.torchStopHandler = { [weak flashlight] in
            flashlight?.stopAll()
        }
        sharedContext.torchIsActiveProvider = { [weak flashlight] in
            flashlight?.isAnyTorchModeActive ?? false
        }
        ScriptFileStore.configureTorchHandler { [weak flashlight] level in
            Task { @MainActor [weak flashlight] in
                guard let flashlight else { return }
                if level > 0.01 {
                    if !flashlight.isAnyTorchModeActive {
                        flashlight.toggleTorch()
                    }
                } else {
                    flashlight.stopAll()
                }
            }
            return true
        }
        ScriptFileStore.configureHapticHandler { style in
            Task { @MainActor in
                switch style.lowercased() {
                case "success":
                    UINotificationFeedbackGenerator().notificationOccurred(.success)
                case "warning":
                    UINotificationFeedbackGenerator().notificationOccurred(.warning)
                case "error":
                    UINotificationFeedbackGenerator().notificationOccurred(.error)
                case "light":
                    UIImpactFeedbackGenerator(style: .light).impactOccurred()
                case "heavy":
                    UIImpactFeedbackGenerator(style: .heavy).impactOccurred()
                default:
                    UIImpactFeedbackGenerator(style: .medium).impactOccurred()
                }
            }
            return true
        }

        layout.syncDescriptors(registry.descriptors)
        refreshSatelliteGeometry()
        startLiveSensorCacheFeed()
    }

    func makeCurrentTelemetrySample() -> TelemetrySample {
        let motionActive = motion.isActive
        let lidarActive = optical.mode == .lidarAR
        let luxActive = optical.mode == .lightMeter || optical.mode == .photometerSweep
        let cal = CalibrationStore.shared
        return TelemetrySample(
            timestampISO: recorder.isoTimestamp(for: atomicTime.atomicDate),
            offsetMs: atomicTime.offsetMs,
            batteryPct: power.batteryPercent,
            netWatts: power.netWatts,
            lat: location.latitude,
            lon: location.longitude,
            altM: location.altitudeMeters,
            speedMps: location.speedMps,
            headingDeg: location.trueHeadingDeg,
            totalG: motionActive ? motion.totalG : nil,
            vibG: motionActive ? motion.userVibrationG : nil,
            magUT: motionActive ? motion.magMagnitudeUT : nil,
            pressureHPa: motionActive ? motion.pressureKPa.map { cal.applyBarometer($0 * 10.0) } : nil,
            lidarCenterM: lidarActive ? optical.centerDistanceM : nil,
            mainLux: luxActive ? optical.lensReadings["back-wide"].map { cal.applyLux($0.lux) } : nil,
            estSPL: audioFFT.isActive ? cal.applySPL(audioFFT.estimatedSPL) : nil,
            cpuPct: compute.totalCPUPct,
            netDownKBps: compute.netDownKBps,
            liveHz: compute.liveRefreshHz
        )
    }

    func refreshSatelliteGeometry() {
        satellite.updateGeometry(
            latDeg: location.latitude,
            lonDeg: location.longitude,
            date: atomicTime.atomicDate,
            phoneAzDeg: location.trueHeadingDeg ?? location.magneticHeadingDeg,
            phonePitchDeg: motion.pitchDeg
        )
    }

    private func startLiveSensorCacheFeed() {
        liveCacheTimer?.invalidate()
        liveCacheTimer = Timer.scheduledTimer(withTimeInterval: 0.05, repeats: true) { [weak self] _ in
            Task { @MainActor [weak self] in
                guard let self else { return }
                var d: [String: Double] = [
                    "battery_pct": Double(self.power.batteryPercent),
                    "cpu_pct": self.compute.totalCPUPct,
                    "live_hz": Double(self.compute.liveRefreshHz)
                ]
                if self.motion.isActive {
                    d["total_g"] = self.motion.totalG
                    d["vib_g"] = self.motion.userVibrationG
                    d["mag_ut"] = self.motion.magMagnitudeUT
                    d["pitch_deg"] = self.motion.pitchDeg
                    d["roll_deg"] = self.motion.rollDeg
                    if let p = self.motion.pressureKPa { d["pressure_hpa"] = p * 10.0 }
                }
                if let lat = self.location.latitude, let lon = self.location.longitude {
                    d["lat"] = lat
                    d["lon"] = lon
                }
                if let alt = self.location.altitudeMeters { d["alt_m"] = alt }
                if let hdg = self.location.trueHeadingDeg { d["heading_deg"] = hdg }
                if self.audioFFT.isActive { d["spl_db"] = Double(self.audioFFT.estimatedSPL) }
                if let lidar = self.optical.centerDistanceM { d["lidar_m"] = Double(lidar) }
                self.liveSensorCache.update(d)
            }
        }
    }

    func toggleRecording() {
        if recorder.isRecording {
            recorder.stopRecording()
            logLibrary.refreshFiles()
        } else {
            recorder.startRecording { [weak self] in
                self?.makeCurrentTelemetrySample() ?? TelemetrySample(
                    timestampISO: LocalLogLibraryManager.isoFormatter.string(from: Date()),
                    offsetMs: 0, batteryPct: 0, netWatts: nil,
                    lat: nil, lon: nil, altM: nil, speedMps: nil, headingDeg: nil,
                    totalG: nil, vibG: nil, magUT: nil, pressureHPa: nil,
                    lidarCenterM: nil, mainLux: nil, estSPL: nil,
                    cpuPct: 0, netDownKBps: 0, liveHz: 60
                )
            }
        }
    }
}

private nonisolated final class LiveSensorCache: @unchecked Sendable {
    private let lock = NSLock()
    private var values: [String: Double] = [:]

    func update(_ next: [String: Double]) {
        lock.lock()
        values = next
        lock.unlock()
    }

    func snapshot() -> [String: Double] {
        lock.lock()
        defer { lock.unlock() }
        return values
    }
}
