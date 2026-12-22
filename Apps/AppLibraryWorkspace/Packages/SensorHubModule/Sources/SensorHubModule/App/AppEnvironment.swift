import Foundation
import Combine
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

    let registry: InstrumentRegistry
    let layout = DashboardLayoutStore()
    let lifecycle: LifecycleCoordinator

    init() {
        // Point ScriptKit at SensorLogStore's Documents/SensorLogs directory without creating a package dependency.
        ScriptFileStore.configureDataDirectory {
            LocalLogLibraryManager.logsDirectoryURL()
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

        // Assemble unified registry across all 8 domains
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
            BatchedVibrationFFTPlugin(),
            GamepadIMUPlugin(),
            EMFAnomalyInstrument(engine: emfAnomaly),
            VariometerInstrument(engine: variometer),
            AirPodsIMUInstrument(headphone: headphone, motion: motion),
            TapticInstrument(taptic: taptic, motion: motion),
            VehicleGGTimerPlugin(),
            PhysicsLabPlugin(),
            PPGHeartRatePlugin(),

            // Optics & Imaging
            ManualCameraInstrument(manualCam: manualCam, location: location),
            ProRAWInstrument(cameraExtras: cameraExtras),
            MacroBracketInstrument(cameraExtras: cameraExtras),
            LightMeterInstrument(optical: optical),
            OpticalFlickerPlugin(),
            TorchStrobeInstrument(flashlight: flashlight),
            CameraScopesColorPlugin(),
            VisionOCRBarcodePlugin(),

            // 3D & Spatial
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
            NetworkDiagnosticsPlugin(),
            MDNSInspectorPlugin(),
            MultipeerArrayPlugin(),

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

        layout.syncDescriptors(registry.descriptors)
        refreshSatelliteGeometry()
    }

    func makeCurrentTelemetrySample() -> TelemetrySample {
        let motionActive = motion.isActive
        let lidarActive = optical.mode == .lidarAR
        let luxActive = optical.mode == .lightMeter || optical.mode == .photometerSweep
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
            pressureHPa: motionActive ? motion.pressureKPa.map { $0 * 10.0 } : nil,
            lidarCenterM: lidarActive ? optical.centerDistanceM : nil,
            mainLux: luxActive ? optical.lensReadings["back-wide"]?.lux : nil,
            estSPL: audioFFT.isActive ? audioFFT.estimatedSPL : nil,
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
