# iPhone Sensor Hub

A native SwiftUI hardware telemetry workbench and multi-instrument dashboard for iPhone Pro devices. Built with a light, scientific-forward interface (`LabTheme`) free of decorative gradients, it organizes **40 instruments** (expanded into standalone suite tabs across **8 domains**) backed by a unified `InstrumentPlugin` + `InstrumentDescriptor` architecture, centralized hardware arbitration, and the local `ScriptKit` Swift package (`iOS 18.6+`, verified with `iPhoneOS 26.2 SDK`).

## Architecture

```
iPhoneSensorHubApp/
├── iPhoneSensorHubApp/
│   ├── App/
│   │   ├── SensorHubApp.swift           // @main entry point only
│   │   ├── AppEnvironment.swift         // Composition root wiring hubs, engines & registry
│   │   └── LifecycleCoordinator.swift   // scenePhase cleanup & Master Pause (isPassiveSafe)
│   ├── DesignSystem/
│   │   ├── LabTheme.swift, LabFormatters.swift, SensorTheoryReference.swift
│   │   ├── Components/                  // LabSegmentBar, LabActionButtonStyle, PluginWidgetCard, SuiteWidgetCard, MetricCell, StatusPill, HardwareBridges, SensorTheoryViews
│   │   └── Charts/                      // SparklineChartView, ScopeChartView, HeatmapChartView, WaterfallChartView
│   ├── Platform/                        // UI-free hardware hubs & arbitration (no instrument imports)
│   │   ├── Arbitration/                 // HardwareResource, HardwareLease, SharedSensorContext
│   │   ├── Motion/                      // MotionHub (sole CMMotionManager/CMAltimeter/CMPedometer owner)
│   │   ├── Location/                    // LocationHub (ref-counted CLLocationManager, heading & iBeacon ranging)
│   │   ├── Audio/                       // SharedAudioSessionHelper, AudioEngineHub (shared input-tap fan-out)
│   │   ├── Camera/                      // SharedCameraQueue, SharedTorchHelper
│   │   ├── Permissions/                 // Permission, DeviceRequirement, PermissionService
│   │   └── Storage/                     // SensorLogStore (TelemetryRecorderManager, LocalLogLibraryManager)
│   ├── Instruments/
│   │   ├── InstrumentDescriptor.swift, InstrumentPlugin.swift, InstrumentRegistry.swift
│   │   ├── NavigationSky/  MotionBody/  OpticsImaging/  Spatial3D/
│   │   ├── AudioAcoustics/ WirelessNetwork/ SiliconSystem/ DataTools/
│   │   └── <Domain>/<InstrumentName>/
│   │         ├── <Name>Engine.swift      // Logic only — no `import SwiftUI`
│   │         ├── <Name>Instrument.swift  // Descriptor metadata + view factory
│   │         └── <Name>View.swift        // SwiftUI only (fullscreen views included)
│   ├── Dashboard/
│   │   ├── DashboardView.swift, DashboardFilterBar.swift, ActiveHardwareStrip.swift, DashboardSheets.swift
│   │   ├── LayoutStore.swift            // DashboardLayoutStore v6 (alias-map migration from v3/v4/v5)
│   │   └── Presets.swift                // Tag-query presets (no hardcoded ID lists)
│   ├── Resources/                       // Info.plist, iPhoneSensorHubApp.entitlements, star_catalog.json (54 stars, 8 constellations), sensor_theory_reference.json (27 entries)
│   └── Assets.xcassets/
├── Packages/ScriptKit/                  // Pure-Swift sandboxed Python / C / R AST interpreters + unit tests
└── Tests/                               // Standalone architecture tests (leases, ref-counting, v6 migration, presets, catalog)
```

See [AGENTS.md](AGENTS.md) for enforced dependency rules (`App → Dashboard → Instruments → Platform → DesignSystem`).

## Key Design Details

- **Unified Protocol & Rich Metadata**: Every instrument (including former "core cards") implements `InstrumentPlugin` with a pure-Foundation `InstrumentDescriptor` (`id`, `category`, `tags`, `resources`, `permissions`, `requirements`, `isPassiveSafe`).
- **Tabbed Suites**: `InstrumentSuite` groups independent instruments into tabbed dashboard cards (`Atomic Time + Sky Map`, `GNSS + GPX + Indoor PDR`, `Motion + Vib FFT + EMF + Vario`, `Manual Camera + ProRAW + Macro Bracket`) while keeping every tab in its own file with its own lifecycle.
- **Hardware Leases (`HardwareResource`)**:
  - `.camera`, `.torch`, and `.arSession` conflict mutually.
  - Audio uses session-mode leases: `.audioRecord`, `.audioPlayback`, and `.audioPlayAndRecord` (duplex for RT60, Sonar, DTMF). Shared `.audioRecord` tap consumers (`isSharedAudioTap: true`) coexist via `AudioEngineHub`.
  - `.bluetooth`, `.nfc`, and `.heavyCompute` are isolated explicitly.
- **Single Hardware Owners**:
  - `MotionHub` owns the sole `CMMotionManager`, `CMAltimeter`, and `CMPedometer` with 20/50/100 Hz ref-counted fan-out.
  - `LocationHub` owns the sole `CLLocationManager` (including iBeacon ranging previously in `BluetoothLab`).
  - `AudioEngineHub` provides ref-counted `AVAudioEngine` input-tap fan-out.
- **Capability Flags**: Set in `SWIFT_ACTIVE_COMPILATION_CONDITIONS`: `NFC_ENABLED`, `HEALTHKIT_ENABLED`, `SHAZAMKIT_ENABLED`. Removing flags cleanly compiles out the gated capability for free Personal Team builds.
- **Tag-Query Presets & Safe Master Pause**: Presets query `InstrumentDescriptor.tags`; Master Pause remembers/resumes only instruments declaring `isPassiveSafe == true`.
- **LayoutStore v6 Migration**: Legacy v3/v4/v5 merged card IDs fan out through `DashboardLayoutStore.legacyAliases` so splitting suites preserves visibility, compact state, and order.
- **Sensor Theory Reference**: `Resources/sensor_theory_reference.json` provides a searchable 27-entry field guide (6 domains, equations, history, use cases, app limits, sampling/aliasing & accuracy tables, and further reading) inside `AllSensorsGuideSheet` (`Theory Ref` tab) and linked contextually inside every instrument's `PluginInfoSheet`.

## Instrument Domains (8 Categories)

| Category | Instruments |
| :--- | :--- |
| **Navigation & Sky** | Atomic Time/Sun/Moon & Celestial Sky Map (suite), GNSS & 3D Globe / GPX & KML / Indoor PDR (suite), Satellite Link & Orbital Radar |
| **Motion & Body** | Spirit Level, 9-Axis IMU / Vib FFT / EMF Anomaly / Variometer (suite), AirPods IMU, Taptic Lab, Vehicle G-G, Physics Lab, HealthKit (`HEALTHKIT_ENABLED`), PPG Heart Rate |
| **Optics & Imaging** | Manual Camera / ProRAW DNG / Macro Bracket (suite), Light Meter & 4-Lens Photometer, Torch / Strobe RPM / Morse & Lightbox, Camera Scopes & Colorimeter, Vision OCR / Pose |
| **3D & Spatial** | LiDAR Depth & 3D Scan, TrueDepth Face & Gaze, LiDAR AR Measure, Spatial Capture, UWB Radar |
| **Audio & Acoustics** | Acoustic FFT / Waterfall / Lock-In / Tuner, Signal Generator, Room RT60, Ultrasonic Sonar, DTMF/Modem, Spatial Mic Matrix, Audio Intelligence (`SHAZAMKIT_ENABLED` for Shazam tab), Local Broadcast IP Radio |
| **Wireless & Network** | Cellular/IPv4, NFC & 13.56 MHz RFID (`NFC_ENABLED`), Bluetooth Lab (BLE/GATT/iBeacon RX/TX via `LocationHub`), Network Diagnostics, mDNS Inspector, Multipeer Array |
| **Silicon & System** | Power/PMU & Thermal, CPU/GPU Bench & ProMotion, IR Proximity Sensor, USB External I/O, Touch & Auth (Face ID), System Integrations |
| **Data & Tools** | Script Workbench (`ScriptKit`), Anomaly Trigger Logger, Telemetry Streamer, Local Data Viewer, App Icon Exporter |

## Notes

- **Build & Physical Device Validation**: Open `iPhoneSensorHubApp/iPhoneSensorHubApp.xcodeproj` in Xcode (targeting `iOS 18.6+`). For a free Personal Team Apple ID, remove `NFC_ENABLED`, `HEALTHKIT_ENABLED`, and/or `SHAZAMKIT_ENABLED` from `SWIFT_ACTIVE_COMPILATION_CONDITIONS` and drop the matching entitlements from `Resources/iPhoneSensorHubApp.entitlements`.
- Hardware-dependent features (LiDAR, RoomPlan, Object Capture, Spatial Video, UWB, NFC, torch strobe, CoreMotion, BLE/iBeacon, Face ID, HealthKit, live audio) must be validated on a physical iPhone.
