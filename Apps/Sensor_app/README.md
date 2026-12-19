# iPhone Sensor Hub

A native SwiftUI hardware telemetry workbench and multi-instrument dashboard for iPhone Pro devices. Built with a light, scientific-forward interface (`LabTheme` v2) free of decorative gradients, it consolidates **40 instruments** (15 core dashboard cards + 25 drop-in plugins) across optics, LiDAR/RoomPlan/Object Capture 3D scanning, RF/wireless diagnostics, acoustics & audio AI, inertial kinematics/activity/HealthKit, orbital geometry, Darwin kernel telemetry, multitouch/Face ID, and an on-device Python/C/R script workbench.

## Architecture

The project uses a **Drop-In Plugin Architecture** backed by centralized hardware arbitration (`iOS 18.6+`, verified with `iPhoneOS 26.2 SDK`):

- `SensorHubCore.swift` — Design tokens (`LabTheme`), persistent layout store (`DashboardLayoutStore` v5 with migration from v3/v4), and the core hardware/DSP/network managers including the **single shared** `CMMotionManager`, `CMAltimeter`, and `CMPedometer` owner (`MotionSensorManager`) with ref-counted 20/50/100 Hz fan-out.
- `SensorHubLabs.swift` — Absorbed domain lab engines: `CameraExtrasManager` (ProRAW DNG inspector & macro focus bracket), `NavigationTrackManager` (GPX/KML track recorder & Indoor PDR), `MotionLabAnalyzers` (100 Hz vibration FFT, calibrated EMF anomaly scope, QNH variometer), and `ComputeBenchManager` (Metal GPU & `vDSP_mmul` benchmarks + CoreML accelerator summary).
- `SensorHubUI.swift` — `@main` app entry point, redesigned dashboard (category filter chips, search, live active-hardware stop strip, collapsible cards, tabbed merged labs, background `scenePhase` cleanup), fullscreen viewfinders (LiDAR, Celestial Sky Map, Color-Temperature Lightbox), 3D orthographic wireframe globe, finger-scrubbing Local Data Viewer (`.csv`, `.json`, `.gpx`, `.kml`), and 1024×1024 flat dial App Icon PNG exporter.
- `PluginSystem/InstrumentPlugin.swift` — `InstrumentPlugin` protocol, `HardwareResource` arbitration (`.camera`, `.torch`, `.audioInput`, `.audioOutput`, `.nfc`), `SharedCameraQueue`, `SharedAudioSessionHelper`, `SharedTorchHelper`, `LabFormatters`, `SharedSensorContext` (including `AVAudioSession.interruptionNotification` handling), `LabSegmentBar`, `LabActionButtonStyle`, and `PluginWidgetCard`.
- `PluginSystem/InstrumentRegistry.swift` — Central registry of the 25 plugins with safe `pauseAll`/`resumeAll` (restores only safe passive monitors) and `pauseForBackground`.
- `ScriptWorkbench/` — Pure-Swift sandboxed AST interpreters (`ScriptEngine.swift`, `PythonInterpreter.swift`, `CInterpreter.swift`, `RInterpreter.swift`) with line-by-line debugging, watch expressions, inline plot output, and sandboxed file I/O against `Documents/Scripts/` and `Documents/SensorLogs/`.
- `Instruments/` — Self-contained drop-in `.swift` files (25 modules across 5 domains). Add a future instrument by dropping one `.swift` file into `Instruments/` and appending it to `InstrumentRegistry.plugins` (`PBXFileSystemSynchronizedRootGroup` picks up files automatically).

## Hardware Arbitration & Lifecycle Safety

- **Exclusive Hardware Leases**: `SharedSensorContext.acquireResources(_:ownerID:label:onRevoke:)` enforces conflict rules (`camera`↔`torch`, `audioInput`↔`audioOutput`, `nfc`), automatically stopping the previous owner cleanly and showing live one-tap Stop pills at the top of the dashboard.
- **Single Motion Pipeline**: `MotionSensorManager` owns the app's sole `CMMotionManager`, `CMAltimeter`, and `CMPedometer`. Core cards, `MotionLabAnalyzers`, `NavigationTrackManager`, `VehicleGGTimerPlugin`, and `PhysicsLabPlugin` subscribe via ref-counted rate requests (20/50/100 Hz) instead of competing for CoreMotion hardware.
- **Serialized Camera & Safe Torch**: Camera start/stop work flows through `SharedCameraQueue` with generation guards; torch access uses `SharedTorchHelper` so `unlockForConfiguration()` only runs after a successful lock.
- **Audio Session Safety**: `SharedAudioSessionHelper` configures and deactivates `AVAudioSession` only when idle, and interruption notifications release `.audioInput`/`.audioOutput` leases cleanly.
- **Background & Master Pause**: Leaving the app (`scenePhase`) stops active foreground hardware cleanly; Master Pause remembers and restores only safe passive monitors (`MDNSInspectorPlugin`, `AnomalyLoggerPlugin`).

## Core Instrument Cards (15 Modules)

| Instrument | Core Capabilities | Primary Frameworks & Hardware |
| :--- | :--- | :--- |
| **Atomic Time, Sun, Moon & Sky** | UDP SNTP sync (`time.apple.com` / `time.nist.gov` fallback) anchored to `CACurrentMediaTime`, offset/RTT/stratum telemetry, live Solar/Lunar ephemeris, and merged fullscreen Celestial Sky Planetarium (55 J2000 stars, 8 constellations). | `Network`, `QuartzCore`, `CoreLocation`, `CoreMotion`, `simd` |
| **Power, PMU & Thermal** | Merged battery wattage sparkline, dynamic IOKit `AppleSmartBattery` probe / 5%-step estimator, silicon thermal state envelope, C/F toggle, and cancellable GPS-matched ambient weather/dew point lookup. | `IOKit` (dynamic), `UIDevice`, `ProcessInfo`, Open-Meteo API |
| **LiDAR Depth, Lux & Light Meter** | Centered & fullscreen Float32 LiDAR depth heatmap, 3D point-cloud export (`.ply`/`.xyz`/`.asc`/`.pts`), 4-lens photometric sweep (Lux, FC, EV100, Kelvin, Tint, Mireds), Av/Tv/ISO Light Meter, Dual MultiCam, and TrueDepth face/gaze tracking. | `ARKit`, `AVFoundation`, `CoreImage` |
| **Manual Camera & ProRAW Lab** | Tabbed manual camera (lens selector, ISO/shutter, Photonic Engine, multi-frame long exposure, HDR, Apple Log / P3, GPS EXIF, opt-in Photos save), **ProRAW DNG inspector** (merged), and **Macro focus bracket stack** (merged). | `AVFoundation`, `CoreImage`, `ImageIO`, `Photos` |
| **GNSS, Globe, GPX & PDR** | Dual-frequency L1+L5 GNSS, True/Magnetic heading, interactive 3D wireframe globe, **GPX/KML track recorder & waypoint compass** (merged), and **Indoor PDR** dead-reckoning path (merged). | `CoreLocation`, shared `CMPedometer`, `SwiftUI Canvas` |
| **Satellite Link & Orbital Radar** | Off-grid/satellite eligibility indicator and polar sky-azimuth radar tracking representative Globalstar LEO relay passes and GPS/Galileo MEO satellites (without synthetic elevation clamping). | `NWPathMonitor`, `CoreLocation`, `CoreMotion` |
| **Dual-Axis Spirit Level** | 20 Hz 2-axis bullseye bubble level and inclinometer with Zero calibration, reset, and haptic feedback. | Shared `MotionSensorManager`, `UIKit` Haptics |
| **Motion, Vib FFT, EMF & Vario** | Tabbed 9-axis IMU/EMF/Barometer oscilloscope & save-on-stop 10 Hz logger, **Activity Recognition (`CMMotionActivityManager`)**, **Device Orientation & Shake detector**, **100 Hz 3-axis Vibration FFT** (merged), **calibrated EMF anomaly scope** (merged), and **QNH Variometer** with smooth audio-arbitrated vario tone (merged). | Shared `MotionSensorManager`, `Accelerate` (`vDSP`), `AVAudioEngine` |
| **AirPods Spatial IMU** | Head pitch, roll, yaw, head acceleration, and delta-yaw relative to iPhone from paired AirPods Pro/Max/3+. | `CMHeadphoneMotionManager` |
| **Acoustic FFT, Waterfall & Tuner** | 4096-pt Hann-windowed `vDSP` FFT (48 log bands, peak hold, harmonics), **10–30 s scrolling Waterfall Spectrogram** (merged), quadrature Lock-In Amplifier phasor scope, instrument tuner, route inspector, and save-on-stop 10 Hz logger. | `AVAudioEngine`, `Accelerate` (`vDSP`) |
| **Taptic Resonance Lab** | Transient pulses, continuous intensity/sharpness drive, resonance sweeps with closed-loop accel peak-G readout, pattern bank, and jitter-free BPM metronome. | `CoreHaptics`, shared `MotionSensorManager` |
| **CPU, GPU Bench & ProMotion** | Per-core Darwin CPU bars, BSD network throughput, adaptive ProMotion refresh rate (`CADisplayLink` via weak proxy), RAM/storage/uptime, and **Metal GPU + `vDSP_mmul` compute benchmarks** (merged). | `Darwin`, `CADisplayLink`, `Metal`, `Accelerate`, `CoreML` |
| **Cellular, Local Radio & Proximity** | Cellular radio tech, local IPv4, scrollable GPS-matched internet broadcast radio scanner, and opt-in IR proximity sensor (duplicate BLE/mDNS scanners and speed test moved to plugins). | `CoreTelephony`, `AVPlayer`, `UIDevice` |
| **NFC & 13.56 MHz RFID Lab** | Multi-protocol 13.56 MHz RFID/NFC scanner & tag writer (ISO 14443, ISO 15693, MIFARE, FeliCa, NDEF) with validated even-length hex AID/APDU builder and NFC lease arbitration. | `CoreNFC` |
| **Torch, Strobe RPM & Morse Lab** | Stepless LED torch dimmer (5–100%), **1–60 Hz RPM tachometer strobe** with duty-cycle & multiplier controls (merged), text-to-Morse optical TX with SOS, and fullscreen 2200K–9000K screen lightbox. | `AVFoundation` Torch (`SharedTorchHelper`) |

## Expansion Instrument Plugins (25 Modules in `Instruments/`)

- **RF, Wireless & Spatial Connectivity (4)**:
  - `UWBRadarPlugin` (`NearbyInteraction` + `MultipeerConnectivity`, range sparkline & deterministic invite tie-break)
  - `BluetoothLabPlugin` (merged BLE GATT Explorer + **iBeacon RX ranging** + iBeacon/GATT Peripheral TX Simulator)
  - `NetworkDiagnosticsPlugin` (DNS/TCP/TLS/HTTP Waterfall + merged multi-file **Speed Test** + WoL & /24 Subnet Sweep)
  - `MDNSInspectorPlugin` (single source of truth Bonjour/Matter/Thread mDNS radar with diff updates & TXT hex fallback)
- **Optics, AR & Computational Imaging (5)**:
  - `LiDARARMeasurePlugin` (merged LiDAR 3D Room Mesh `.obj`/`.stl`/`.usdz` + AR Caliper with 3D pins, Newell area, & volume)
  - `SpatialCapturePlugin` (**Spatial Video** stereo `.mov` + **RoomPlan** parametric floor plan `.usdz` + **RealityKit Object Capture**)
  - `CameraScopesColorPlugin` (merged Luma Waveform / RGB Parade / Rec.709 Vectorscope / Sobel Focus Peaking / Zebras + CIE L\*a\*b\*/XYZ/HEX Colorimeter)
  - `VisionOCRBarcodePlugin` (live barcodes, OCR, plus **2D Body Pose & Hand Pose** tracking skeletons)
  - `PPGHeartRatePlugin` (camera+torch PPG heart rate & unbiased `N-1` SDNN HRV)
- **Acoustics & DSP Signal Processing (6)**:
  - `SignalGeneratorPlugin` (click-free stereo Sine/Square/Tri/Saw/Chirp/White/Pink/Brown generator)
  - `RoomRT60Plugin` (180 ms log sweep pulse, noise-floor subtraction, least-squares EDT & T20)
  - `UltrasonicSonarPlugin` (matched-filter chirp sonar with corrected correlation direction & adjustable speed of sound)
  - `DTMFModemPlugin` (Goertzel DTMF, full A–Z/0–9 Morse encode/decode, and framed FSK modem)
  - `SpatialMicMatrixPlugin` (capsule selector, polar/beam diagnostics, mono-safe routing)
  - `AudioIntelligencePlugin` (**SoundAnalysis** 300+ classes + **Speech** live transcription + **ShazamKit** track matching)
- **Motion, Physics & Vehicle (3)**:
  - `VehicleGGTimerPlugin` (50 Hz shared IMU G-G friction circle + GPS-gated 0–60 / 0–100 / 1/4-mile timer)
  - `PhysicsLabPlugin` (100 Hz shared IMU Free-Fall drop timer & Pendulum `g` estimator)
  - `HealthKitPlugin` (read-only **HealthKit** steps, walking steadiness/gait, headphone audio exposure, & Watch-synced vitals)
- **Silicon, External I/O & System Integrations (7)**:
  - `USBExternalIOPlugin` (external storage picker & 32 MB `F_NOCACHE` uncached read/write benchmark)
  - `ScriptWorkbenchPlugin` (on-device Python / C / R IDE, breakpoint & step debugger, watch expressions, inline line/histogram plots, and read/edit/save access to `Scripts/` & `SensorLogs/`)
  - `TouchAndAuthPlugin` (**Multitouch** live coordinates/radius inspector + **Face ID / LocalAuthentication** pass/fail test)
  - `SystemIntegrationsPlugin` (merged ActivityKit Live Activities controls + Action Button / Shortcuts `AppIntents`)
  - `MultipeerArrayPlugin` (encrypted peer telemetry array with Δt epoch & pressure display)
  - `TelemetryStreamerPlugin` (validated UDP/TCP JSON & OSC streamer with live rate reschedule)
  - `AnomalyLoggerPlugin` (passive IMU/Mic anomaly watcher with per-rule cooldowns & `ShareLink` export)

## Data Logging, Export & Customization

- **Layout Customization**: Drag to reorder, toggle individual instruments on/off, switch between Full and Mini modes, or apply one-tap presets (`All Instruments`, `Field & Navigation`, `Optics, LiDAR & Camera`, `RF, Network & Hardware`, `Low Power Essentials`). `DashboardLayoutStore` v5 automatically migrates saved v3/v4 layouts.
- **Local Data Viewer**: Inspect recorded IMU (10 Hz), Audio (10 Hz), Black-Box Multi-Sensor (2 Hz), GPX/KML tracks, or imported CSV/JSON files on an interactive finger-scrubbing graph with min/mean/max statistics.
- **3D Export**: LiDAR point clouds (`.ply`, `.xyz`, `.asc`, `.pts`) and reconstructed meshes (`.obj`, `.stl`, `.usdz`).
- **App Icon Exporter**: Generates a flat 1024×1024 precision dial PNG for Xcode `Assets.xcassets -> AppIcon`.

## Xcode Setup & Deployment

1. Open `iPhoneSensorHubApp/iPhoneSensorHubApp.xcodeproj` in Xcode (targeting `iOS 18.6+`).
2. Select your Apple ID under **Signing & Capabilities -> Team**.
3. `Info.plist` includes required privacy keys (`NSLocationWhenInUseUsageDescription`, `NSCameraUsageDescription`, `NSMicrophoneUsageDescription`, `NSMotionUsageDescription`, `NSBluetoothAlwaysUsageDescription`, `NSLocalNetworkUsageDescription`, `NSPhotoLibraryAddUsageDescription`, `NFCReaderUsageDescription`), properly nested `com.apple.developer.nfc.readersession.iso7816.select-identifiers` AIDs, and `NSBonjourServices` entries (including `_sensorhub-uwb._udp` and `_sensorhub-ary._udp`).
4. On a free Personal Team Apple ID, omit the `Near Field Communication Tag Reading` capability; all other modules build and run natively.

## Hardware, Entitlement & Target Notes

- **Live Activities UI**: ActivityKit controls are wired inside `SystemIntegrationsPlugin`, but rendering Lock Screen / Dynamic Island widgets requires adding a dedicated Widget Extension target to the Xcode project.
- **Restricted Entitlements**: Host Card Emulation (`com.apple.developer.nfc.hce`), user-assigned device names, and LAN broadcast/multicast WoL (`255.255.255.255`) require special Apple entitlements / `.entitlements` configuration.
- **PMU Wattage & Ambient Temp**: iOS sandboxes direct IOKit `AppleSmartBattery` reads on personal builds (engaging the calibrated 5%-step estimator), and ambient temperature uses GPS meteorological data rather than an external thermistor.
- **Fixed Optics & Radio Chips**: iPhone lenses have fixed apertures, and iPhones lack an FM tuner chip or direct third-party satellite RF transmit access.
- **HealthKit & ShazamKit Capabilities**: Reading HealthKit on a physical device requires adding the **HealthKit** capability in Xcode Signing & Capabilities; ShazamKit catalog matching requires enabling the **ShazamKit** app service for your Bundle ID in Apple Developer portal.
- **Physical Device Validation**: Hardware-dependent features (LiDAR, RoomPlan, Object Capture, Spatial Video, UWB, NFC, torch strobe timing, CoreMotion/Activity, BLE/iBeacon RX/TX, Face ID, HealthKit, and live audio/speech routing) must be verified on a physical iPhone.
