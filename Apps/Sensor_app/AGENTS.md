# iPhoneSensorHubApp — Architecture & Dependency Rules

These rules apply whenever adding, modifying, or refactoring files under `Apps/Sensor_app/iPhoneSensorHubApp/`.

## Module / Folder Layout

```
iPhoneSensorHubApp/
├── App/               // @main entry, AppEnvironment (composition root), LifecycleCoordinator
├── DesignSystem/      // LabTheme, LabFormatters, reusable Components/, Charts/
├── Platform/          // UI-free hardware hubs & arbitration (knows nothing about instruments)
│   ├── Arbitration/   // HardwareResource, HardwareLease, SharedSensorContext
│   ├── Motion/        // MotionHub (sole owner of CMMotionManager, CMAltimeter, CMPedometer)
│   ├── Location/      // LocationHub (sole owner of CLLocationManager, CLGeocoder, CLBeacon ranging)
│   ├── Audio/         // SharedAudioSessionHelper, AudioEngineHub (shared input-tap fan-out)
│   ├── Camera/        // SharedCameraQueue, SharedTorchHelper
│   ├── Permissions/   // Permission, DeviceRequirement, PermissionService
│   └── Storage/       // SensorLogStore (TelemetryRecorderManager, LocalLogLibraryManager)
├── Instruments/
│   ├── InstrumentDescriptor.swift, InstrumentPlugin.swift, InstrumentRegistry.swift
│   └── <Domain>/<InstrumentName>/
│         ├── <Name>Engine.swift      // Logic only — NO `import SwiftUI`
│         ├── <Name>Instrument.swift  // InstrumentDescriptor + InstrumentPlugin conformance
│         └── <Name>View.swift        // SwiftUI only (fullscreen views live here too)
├── Dashboard/         // DashboardView, DashboardFilterBar, ActiveHardwareStrip, DashboardSheets, LayoutStore (v6), Presets
├── Resources/         // Info.plist, iPhoneSensorHubApp.entitlements, star_catalog.json
├── Assets.xcassets/
├── Packages/ScriptKit/ // Local Swift Package for pure-Swift Python/C/R AST interpreters
└── Tests/              // Unit tests for Platform, LayoutStore, Presets, Registry & Catalog
```

## Hard Dependency Rules

1. **Direction**: `App → Dashboard → Instruments → Platform → DesignSystem` (plus `ScriptKit` for script execution).
2. **`Platform/` never imports `SwiftUI` views or references `Instruments/` types.** Cross-layer reads (like multi-sensor snapshots or passive SPL monitoring) use injected closures wired in `App/AppEnvironment.swift`.
3. **Every `<Name>Engine.swift` must NOT `import SwiftUI`.** Keep UI colors, `AnyView`, and `View` types inside `<Name>Instrument.swift` and `<Name>View.swift`.
4. **No duplicate hardware owners.**
   - Use `MotionHub` — never instantiate a second `CMMotionManager`, `CMAltimeter`, or `CMPedometer`.
   - Use `LocationHub` — never instantiate a second `CLLocationManager` (including for iBeacon ranging).
   - Use `AudioEngineHub` for shared `.audioRecord` input taps (pass `isSharedAudioTap: true`).
   - Use `SharedCameraQueue` and `SharedTorchHelper` for camera/torch access.
5. **Hardware lease rules (`HardwareResource`).**
   - `.camera`, `.torch`, and `.arSession` conflict mutually.
   - Use `.arSession` for ARKit sessions (LiDAR, TrueDepth, AR Measure, RoomPlan, Object Capture).
   - Use `.audioRecord`, `.audioPlayback`, or `.audioPlayAndRecord` (duplex) accurately; never acquire `.audioInput`/`.audioOutput`.
   - Note: `AVAudioSession` forbids `.mixWithOthers` with category `.record` (use `SharedAudioSessionHelper.configure(for:)`).
   - Use `.bluetooth` for CoreBluetooth central/peripheral sessions and `.heavyCompute` for GPU/vDSP benchmarks.
6. **Capability flags.**
   - Gate entitlement-requiring frameworks with `#if NFC_ENABLED`, `#if HEALTHKIT_ENABLED`, and `#if SHAZAMKIT_ENABLED` so omitting flags produces a clean Personal Team build.
7. **Presets & Master Pause.**
   - `DashboardPreset` must remain tag queries against `InstrumentDescriptor.tags` — never hardcode instrument ID lists.
   - Master Pause resume must rely strictly on `InstrumentDescriptor.isPassiveSafe` — never hardcode instrument names.
8. **Adding a new instrument.**
   - Place `<Name>Engine.swift`, `<Name>Instrument.swift`, and `<Name>View.swift` under the matching domain folder (`NavigationSky`, `MotionBody`, `OpticsImaging`, `Spatial3D`, `AudioAcoustics`, `WirelessNetwork`, `SiliconSystem`, `DataTools`). Both `OpticsImaging` and `Spatial3D` instruments use the combined `.optics3D` ("Optics & 3D") category tab.
   - Assign an explicit `InstrumentDescriptor` with stable `id` (`instrument.*` or `plugin.*`), `tags`, `resources`, `permissions`, `requirements`, and `isPassiveSafe`.
   - Register it in `App/AppEnvironment.swift` (`allInstruments`) and, if it belongs in a tabbed card, list its ID in `InstrumentRegistry.defaultSuites`.
   - Add an explicit `import` for every framework used (`SWIFT_UPCOMING_FEATURE_MEMBER_IMPORT_VISIBILITY = YES`).
9. **Project file hygiene.**
   - `iPhoneSensorHubApp/iPhoneSensorHubApp/` uses `PBXFileSystemSynchronizedRootGroup`; keep non-code files like `Resources/Info.plist` and `Resources/iPhoneSensorHubApp.entitlements` listed in `membershipExceptions`.
   - Keep `Packages/` and `Tests/` outside `iPhoneSensorHubApp/iPhoneSensorHubApp/` so they are not compiled into the app target.
