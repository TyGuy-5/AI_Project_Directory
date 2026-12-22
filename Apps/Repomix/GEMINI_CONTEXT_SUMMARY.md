# AppLibraryWorkspace & Sensor Hub — Complete Context Brief for Gemini

Use this file alongside the 4 Repomix XML bundles in `Apps/Repomix/`. All four bundles were generated cleanly from the live `AppLibraryWorkspace` with build artifacts, PNGs, asset catalogs, `.pbxproj`, and legacy monoliths (`SensorHubCore.swift`, `SensorHubUI.swift`) excluded.

## 1. Environment & Toolchain
- macOS with **Xcode 26.3** (Build `17C529`) and **Swift 6.2.4** (`xcodegen` installed at `/usr/local/bin/xcodegen`).
- Monorepo root: `Apps/AppLibraryWorkspace/`
- Host Xcode project: `Apps/AppLibraryWorkspace/AppLibraryHost.xcodeproj` (generated from `project.yml`)
- Deployment target: **iOS 18.0** (required by `ScriptKit`)
- Original standalone apps in `Apps/` (`Sensor_app`, `Assistant/jarvis-ios`, `Rocket Sim`, `GameSim`, `OfflineMapProject`) were **NOT** modified when creating `AppLibraryWorkspace`.

## 2. Repomix Bundles Generated
| File | Size | Contents |
|---|---|---|
| `repomix-0-host-and-manifests.xml` | 353 KB (32 files, 87,631 tokens) | `project.yml`, `AppLibraryHost/` (`AppLibraryHostApp.swift`, `MiniAppRegistry.swift`, `LibraryHomeView.swift`, `Info.plist`), all 6 `Package.swift` manifests, all 4 `*EntryView.swift` wrappers, `ScriptKit`, `RocketCore`. |
| `repomix-1-sensorhub-core.xml` | 288 KB (42 files) | `SensorHubModule`: `App/`, `Dashboard/`, `DesignSystem/`, `Platform/`, `Instruments/*.swift`, `SensorHubEntryView.swift`, `Resources/Info.plist`, `Resources/iPhoneSensorHubApp.entitlements`. |
| `repomix-2-sensorhub-instruments-a.xml` | 547 KB (104 files, 135,862 tokens) | `SensorHubModule`: `AudioAcoustics/` (incl. `DopplerVelocimeter`), `MotionBody/` (incl. `BatchedVibrationFFT`, `GamepadIMU`), `NavigationSky/`, `OpticsImaging/` (incl. `OpticalFlicker`). |
| `repomix-3-sensorhub-instruments-b.xml` | 465 KB (67 files, 106,360 tokens) | `SensorHubModule`: `DataTools/`, `SiliconSystem/` (incl. `DisplayEDR`), `Spatial3D/`, `WirelessNetwork/`. |

## 3. Monorepo Integration Fixes Already Applied
1. **`SensorHubEntryView.swift`**: Uses `DashboardView(environment: environment)` (not `.environmentObject(...)`) and pauses via `environment.lifecycle.toggleMasterPause()` (there is no `lifecycleCoordinator.pauseAll()`).
2. **`JarvisEntryView.swift`**: Calls `engine.visionManager.stop()` (not `stopSession()`) and stops `sensorSuite.registry`, `sharedContext`, `motion`, `audio`, and `flashlight` directly (there is no `sensorSuite.stopAll()`).
3. **`Bundle.main` → `Bundle.module` updated in 4 files**:
   - `SensorHubModule/.../DesignSystem/SensorTheoryReference.swift` (`instrument_design_guide.json`, `sensor_theory_reference.json`)
   - `SensorHubModule/.../Instruments/NavigationSky/AstronomySky/CelestialCatalog.swift` (`star_catalog.json`)
   - `JarvisModule/.../Core/ContextStore.swift` (`context.md`)
   - `ApogeeLabModule/.../Data/ResourceLoader.swift` (`parts.json`, `missions.json`)
4. **Platform & Concurrency**:
   - `SensorHubModule` and `AppLibraryHost` set to **iOS 18.0** to satisfy `ScriptKit`.
   - `SensorHubModule/Package.swift` and `GameSimModule/Package.swift` use `swift-tools-version: 6.2` with `.swiftLanguageMode(.v5)` and `.defaultIsolation(MainActor.self)` to match their original Xcode projects.
   - `Platform/Audio/AudioTapRegistry.swift`: marked `nonisolated final class AudioTapRegistry<Payload>: @unchecked Sendable` to fix a Swift 6.2.4 Release optimizer (`EarlyPerfInliner`) crash on its `deinit` under `.defaultIsolation(MainActor.self)`.
5. **Legacy Monoliths Excluded**: `SensorHubCore.swift` and `SensorHubUI.swift` (not referenced in `iPhoneSensorHubApp.xcodeproj`) are excluded in `SensorHubModule/Package.swift` and `.repomixignore`.
6. **Optional MLX LLM**: `JarvisModule/.../Core/LocalLLMService.swift` wraps `MLXLLM` / `MLXLMCommon` in `#if canImport(...)`, so `JarvisModule` builds offline without remote SwiftPM downloads.

## 4. Sensor Hub P0/DSP Fixes Already Applied (in `SensorHubModule`)
1. `RoomRT60Engine.swift` — 350 ms Farina log-sine sweep + FFT inverse-filter deconvolution + 25 ms pre-trigger ring buffer + tail noise-floor subtraction before Schroeder T20/EDT regression.
2. `EMFAnomalyEngine.swift` + `EMFAnomalyView.swift` — orientation-independent `Scalar |B|` default mode, 10-sample baseline warm-up, and `LabSegmentBar` toggle (`Scalar |B|` vs. `Vector ΔXYZ`).
3. `VehicleGGEngine.swift` — gravity-aligned orthonormal `simd` mount basis (`zeroMount()`) + ref-counted `requestLocation`/`releaseLocation` lease handling.
4. `PPGHeartRateEngine.swift` — 60 fps capture format selection, automatic AE/AWB lock after 1.0 s stable finger placement, `dt`-adaptive bandpass filter, and parabolic sub-frame peak interpolation.
5. `ComputeBenchEngine.swift` — releases `.heavyCompute` lease on normal completion with a `benchGeneration` guard.

## 5. Five New Physical Sensors Added & Registered (in `SensorHubModule`)
- `plugin.batchedVibFFT` — `Instruments/MotionBody/BatchedVibrationFFT/`
  - **SDK Catch Fixed**: `CMBatchedSensorManager.accelerometerUpdates()` is **unavailable in iOS** (it is a watchOS 10+ async overlay). Bridged `manager.startAccelerometerUpdates(handler:)` into an `AsyncThrowingStream` so it compiles on iOS and gracefully reports unsupported on iPhone hardware where `isAccelerometerSupported == false`.
- `plugin.opticalFlicker` — `Instruments/OpticsImaging/OpticalFlicker/`
- `plugin.dopplerRadar` — `Instruments/AudioAcoustics/DopplerVelocimeter/`
- `plugin.displayEDR` — `Instruments/SiliconSystem/DisplayEDR/DisplayEDRPlugin.swift`
- `plugin.gamepadIMU` — `Instruments/MotionBody/GamepadIMU/GamepadIMUPlugin.swift`

Registered in `AppEnvironment.swift`, `InstrumentRegistry.swift`, and `SensorTheoryReference.swift`.

## 6. Build & IPA Status (`Apps/IPAs/`)
| IPA | Timestamp | Size | Status vs. Source |
|---|---|---|---|
| `ApogeeLab.ipa` | 2026-12-22 01:14 | 1.7 MB | Up to date (newest source: `2026-12-22 01:11:36`) |
| `GameSim.ipa` | 2026-12-22 00:06 | 759 KB | Up to date (newest source: `2026-12-20 15:33:12`) |
| `JARVIS.ipa` | 2026-12-22 00:14 | 7.3 MB | Up to date (newest source: `2026-12-20 15:33:03`) |
| `MyOfflineMapApp.ipa` | 2026-12-22 00:11 | 9.7 MB | Up to date (newest source: `2026-12-22 00:09:33`) |
| `iPhoneSensorHubApp.ipa` | 2026-12-20 16:16 | 4.4 MB | Up to date vs. standalone `Apps/Sensor_app/` (does NOT contain the 5 new fixes/5 new sensors in `AppLibraryWorkspace`) |
| `sss.ipa` | 2026-12-20 16:09 | 4.4 MB | Older duplicate of `iPhoneSensorHubApp.ipa` |
| `AppLibraryHost.ipa` | 2026-12-22 11:28 | 8.0 MB | **Up to date** — combined 4-app unsigned Release device build from `AppLibraryWorkspace` |

## 7. Remaining Audit Items Not Yet Applied
- `AudioIntelligenceEngine.swift`: remove manual `SharedAudioSessionHelper.deactivateIfIdle()` from `pause()`.
- `SpatialMicMatrixEngine.swift`: check `.audioPlayAndRecord` instead of `.audioRecord` in `pause()`.
- `LocationHub.swift`: remove eager `requestLocation(ownerID: "app.default", needsHeading: true)` from `init()`.
- `SystemIntegrationsEngine.swift`: route `ToggleTorchBeaconIntent` through lease revocation / `torchToggleHandler`.
- `OpticalDepthEngine.swift` & `LiDARARMeasureEngine.swift`: lock `scanMaxRangeMirror` with `didSet`, make `arView` lazy, call `logLibrary.refreshFiles()` after export.
- `NavigationTrackEngine.swift`: stop permanent 1.5 s `navTimer` when no waypoint is active.
- Repo hygiene: delete duplicate root `Info.plist`, `AppIcon-1024 1.png`, unused entitlements (`wireless-configuration`, `inter-app-audio`), and fix 3 factual typos in the shipped JSON reference guides.
