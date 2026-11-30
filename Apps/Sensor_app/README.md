# iPhone Sensor Hub

A native SwiftUI hardware telemetry workbench and multi-instrument dashboard for iPhone Pro devices. Built with a light, scientific-forward interface (`LabTheme`) free of decorative gradients, it exposes 17 configurable instruments spanning optics, LiDAR 3D scanning, RF/wireless diagnostics, acoustics, inertial kinematics, orbital geometry, and Darwin kernel telemetry.

## Architecture

The project uses a **Drop-In Plugin Architecture (Option A)** on top of the core workbench (`iOS 18.6+`, verified with `iPhoneOS 26.2 SDK`):

- `SensorHubCore.swift` — Design tokens (`LabTheme`), persistent layout store (`DashboardLayoutStore`), and the 17 core hardware/DSP/network managers.
- `SensorHubUI.swift` — `@main` app entry point, main customizable dashboard, fullscreen viewfinders (LiDAR, Celestial Sky Map, Color-Temperature Lightbox), 3D orthographic wireframe globe, finger-scrubbing Local Data Viewer, and 1024x1024 flat dial App Icon PNG exporter.
- `PluginSystem/InstrumentPlugin.swift` — `InstrumentPlugin` protocol, `SharedSensorContext` (shared live sensor access + hardware exclusivity helpers), and `PluginWidgetCard`.
- `PluginSystem/InstrumentRegistry.swift` — Single central registry list (`plugins`) where drop-in instruments are registered.
- `Instruments/` — Self-contained drop-in `.swift` files (34 expansion instruments across 5 hardware domains). To add a future instrument, drop one `.swift` file into `Instruments/` and append one line to `InstrumentRegistry.plugins`.

## Expansion Instrument Plugins (34 Modules in `Instruments/`)

- **RF, Wireless & Spatial Connectivity**: `UWBRadarPlugin` (`NearbyInteraction` + `MultipeerConnectivity`), `BLEGATTExplorerPlugin`, `BLEBeaconSimulatorPlugin`, `NetworkDiagnosticsPlugin` (DNS/TCP/TLS/HTTP/WoL/Subnet Sweep), `MDNSInspectorPlugin`.
- **Optics, Computer Vision & Computational Imaging**: `LiDARMeshScannerPlugin` (`.obj`/`.stl`/`.usdz` + Quick Look), `ARCaliperPlugin`, `VideoScopesPlugin` (RGB Parade, Luma Wave, Vectorscope, Zebras, Sobel Focus Peaking), `ProRAWInspectorPlugin`, `OpticalColorimeterPlugin` (CIE $L^*a^*b^*$/XYZ/HEX + Lee/Rosco/RAL match), `PPGHeartRatePlugin`, `StrobeTachometerPlugin`, `VisionOCRBarcodePlugin`, `MacroFocusStackPlugin`.
- **Acoustics & DSP Signal Processing**: `WaterfallSpectrogramPlugin`, `SignalGeneratorPlugin` (Stereo Sine/Square/Tri/Saw/Chirp/White/Pink/Brown), `RoomRT60Plugin`, `UltrasonicSonarPlugin`, `DTMFModemPlugin` (Goertzel DTMF + Morse + FSK), `SpatialMicMatrixPlugin`.
- **Motion, Physics & Field Navigation**: `VibrationFFTPlugin` (100 Hz 3-axis accel FFT), `VehicleGGTimerPlugin` (G-G friction circle + 0–60/0–100/1/4-mile), `VariometerQNHPlugin`, `MagneticAnomalyPlugin`, `IndoorPDRPlugin`, `GPXTrackCompassPlugin`, `PhysicsLabPlugin` (Free-Fall drop timer & Pendulum $g$).
- **Silicon, External I/O & System Integrations**: `MetalNeuralBenchPlugin`, `USBExternalIOPlugin`, `LiveActivitiesPlugin` (`ActivityKit`), `ActionButtonIntentsPlugin` (`AppIntents`), `MultipeerArrayPlugin`, `TelemetryStreamerPlugin` (UDP/TCP JSON & OSC), `AnomalyLoggerPlugin`.

## Instrument Inventory (17 Modules)

| Instrument | Core Capabilities | Primary Frameworks & Hardware |
| :--- | :--- | :--- |
| **Atomic Time, Sun & Moon** | UDP SNTP sync (`time.apple.com` / `time.nist.gov`) anchored to `CACurrentMediaTime` for 20 Hz readouts, offset/RTT/stratum telemetry, live Solar elevation/azimuth, and Lunar phase/illumination/age. | `Network`, `QuartzCore`, Meeus Ephemeris |
| **Celestial Sky Planetarium** | Fullscreen interactive planetarium projecting 55 bright J2000 stars, 8 constellations, Sun, and Moon via fused GPS, Local Sidereal Time, and 9-axis IMU rotation matrix (with manual drag mode). | `CoreLocation`, `CoreMotion`, `simd` |
| **Power & PMU Wattage** | Battery charge state, live wattage sparkline, dynamic IOKit `AppleSmartBattery` probe, and an automatic 5%-step wattage estimator calibrated per iPhone model (up through iPhone 17 Pro / Pro Max). | `IOKit` (dynamic), `UIDevice`, `ProcessInfo` |
| **Thermal & Ambient Temperature** | Silicon thermal state envelope, internal battery temperature probe (when accessible), C/F unit toggle, and on-demand GPS-matched local air temperature, feels-like temp, dew point, humidity, and station pressure. | `ProcessInfo.thermalState`, Open-Meteo API |
| **LiDAR 3D Scan, Lux & Light Meter** | Centered and fullscreen Float32 LiDAR depth heatmap with crosshair reticle; 3D point-cloud object scanner exporting to `.ply`, `.xyz`, `.asc`, and `.pts`; 4-lens photometric sweep (Lux, Foot-Candles, EV100, Kelvin, Tint, Mireds, RGB gains); Av/Tv/ISO photographic Light Meter; Dual MultiCam; Front TrueDepth face & gaze tracking. | `ARKit`, `AVFoundation`, `CoreImage` |
| **Manual Camera & Photonic Engine** | Live manual camera bench with lens selector (Main 48MP, Ultra Wide, Telephoto, Front), manual ISO and shutter speed, native f-stop telemetry, Photonic Engine (`.quality`), multi-frame computational long exposure (up to 15s), HDR, Apple Log / P3 wide color, Auto Image Stabilization, EXIF GPS geotagging, flash control, and Photos saving. | `AVFoundation`, `CoreImage`, `ImageIO`, `Photos` |
| **GNSS, Wireframe Globe & Compass** | Dual-frequency L1+L5 GNSS (6-decimal coordinates, MSL altitude, speed, H/V accuracy), True/Magnetic North heading, solar azimuth alignment, and an interactive 3D orthographic wireframe globe locked to live GPS or manual drag. | `CoreLocation`, `SwiftUI Canvas` |
| **Satellite Link & Orbital Radar** | Hardware satellite eligibility detection (iPhone 14+), off-grid terrestrial loss indicator, and a live polar sky-azimuth aiming radar tracking representative Globalstar LEO relay passes and GPS/Galileo MEO satellites. | `NWPathMonitor`, `CoreLocation`, `CoreMotion` |
| **Dual-Axis Spirit Level** | 20 Hz 2-axis bullseye bubble level and horizontal inclinometer with user-defined Zero calibration, reset, and haptic feedback. | `CoreMotion`, `UIKit` Haptics |
| **IMU, EMF & Barometer** | 20 Hz accelerometer, gyroscope, magnetometer EMF flux (uT), barometric pressure (hPa), relative/absolute altitude, pedometer, 3-channel oscilloscope, and dedicated 10 Hz CSV/JSON logger. | `CoreMotion` |
| **AirPods Spatial IMU** | Streams head pitch, roll, yaw, head acceleration, and delta-yaw relative to the iPhone from paired AirPods Pro, AirPods Max, or AirPods (3rd gen+). | `CMHeadphoneMotionManager` |
| **Acoustic FFT, Lock-In & Tuner** | 4096-point Hann-windowed vDSP FFT across 48 logarithmic bands with peak-hold bars and top 3 harmonics; real-time quadrature Lock-In Amplifier with phasor scope; chromatic/guitar/bass/ukulele tuner; audio route inspector; 10 Hz CSV/JSON logger. | `AVAudioEngine`, `Accelerate` (`vDSP`) |
| **Taptic Resonance Lab** | Transient pulses, continuous live intensity/sharpness modulation, configurable resonance frequency sweeps with closed-loop accelerometer peak-G detection, pattern bank, and BPM metronome. | `CoreHaptics`, `CoreMotion` |
| **CPU, Speed Test & ProMotion** | Per-core Darwin CPU load bars, live BSD network Down/Up KB/s, adaptive ProMotion OLED refresh rate (`CADisplayLink`), RAM/storage/uptime, and an active multi-file-type internet speed & latency tester (JSON, Image, Video/Binary, Archive). | `Darwin`, `CADisplayLink`, `URLSession` |
| **Radios, BLE 5.3 & LAN Radar** | Scrollable GPS-matched local broadcast stream scanner (Radio Browser IP playback), scrollable Bluetooth 5.3 RSSI scanner, scrollable Bonjour/Matter/Thread mDNS LAN radar, active cellular radio tech, local IPv4, and opt-in IR proximity test. | `CoreBluetooth`, `Network`, `CoreTelephony`, `AVPlayer` |
| **NFC & 13.56 MHz RFID Lab** | Multi-protocol 13.56 MHz HF RFID/NFC scanner (ISO 14443, ISO 15693, MIFARE, FeliCa, NDEF), custom APDU/payload builder (Tap-to-Pay EMV, Transit, Access Key, Loyalty, NDEF), and physical tag writer. | `CoreNFC` |
| **Optical Torch & Morse Lab** | Stepless LED torch dimmer (5–100%), calibrated frequency strobe (1–20 Hz), custom text-to-Morse optical transmitter with one-tap SOS and WPM control, and fullscreen color-temperature (2200K–9000K) screen lightbox. | `AVFoundation` Torch |

## Data Logging, Export & Customization

- **Layout Customization**: Drag to reorder, toggle individual instruments on/off, switch any card between Full and Mini modes, or apply one-tap presets (`All Instruments`, `Field & Navigation`, `Optics, LiDAR & Camera`, `RF, Network & Hardware`, `Low Power Essentials`).
- **Local Data Viewer**: Inspect recorded IMU (10 Hz), Audio (10 Hz), Black-Box Multi-Sensor (2 Hz), or externally imported CSV/JSON datasets on an interactive finger-scrubbing graph with min/mean/max statistics.
- **3D Point Cloud Export**: Captures world-space RGB-colored LiDAR vertices and shares them directly as `.ply`, `.xyz`, `.asc`, or `.pts` files.
- **App Icon Exporter**: Generates a flat 1024x1024 precision dial PNG for Xcode `Assets.xcassets -> AppIcon`.

## Xcode Setup & Deployment

1. **Create / Open Project**: iOS App (SwiftUI, Swift), Minimum Deployment `iOS 17.0` or `iOS 18.0`.
2. **Add Source Files**: Place `SensorHubCore.swift` and `SensorHubUI.swift` in the app target (ensure no duplicate `@main` file exists).
3. **Device Preparation**: On your iPhone, enable **Settings -> Privacy & Security -> Developer Mode**.
4. **Required `Info.plist` Privacy Keys** (Target -> **Info** -> *Custom iOS Target Properties*):
   - `NSLocationWhenInUseUsageDescription`
   - `NSCameraUsageDescription`
   - `NSMicrophoneUsageDescription`
   - `NSMotionUsageDescription`
   - `NSBluetoothAlwaysUsageDescription`
   - `NSLocalNetworkUsageDescription`
   - `NSPhotoLibraryAddUsageDescription`
   - `NFCReaderUsageDescription` (required if enabling NFC scanning/writing)
   - `com.apple.developer.nfc.readersession.iso7816.select-identifiers` (optional Array of String AIDs)
5. **Signing & Capabilities**:
   - Select your Apple ID under **Signing & Capabilities -> Team**.
   - **NFC Note**: `Near Field Communication Tag Reading` requires a paid Apple Developer Program membership. On a free Personal Team Apple ID, omit that capability; all other 16 instruments build and run natively.
6. **Clean & Run**: Select your physical iPhone, press `Shift + Cmd + K`, then `Cmd + R`.

## Hardware & iOS Sandbox Notes

- **PMU Wattage**: iOS 18+ sandboxes direct IOKit `AppleSmartBattery` access for personal builds; the Power module automatically engages the calibrated 5%-step estimator.
- **Camera Aperture**: iPhone lenses have fixed physical apertures; selecting a lens sets its native f-stop, while the Light Meter calculates equivalent exposure triangles for external cameras.
- **Ambient Temperature**: iPhones lack an external air temperature sensor; local ambient readings are fetched via GPS meteorological data while internal readings monitor silicon thermal state.
- **Radio & Satellite RF**: iPhones have no physical FM tuner chip and Apple restricts direct satellite RF transmission and contactless Host Card Emulation (`com.apple.developer.nfc.hce`) to system services or specially entitled enterprise apps.
