import Foundation
import Combine

/// Central registry for all non-redundant drop-in instrument plugins.
/// Duplicate hardware/domain instruments have been merged into core labs or unified plugins.
@MainActor
final class InstrumentRegistry: ObservableObject {
    let plugins: [any InstrumentPlugin] = [
        // RF, Wireless & Spatial Connectivity (4)
        UWBRadarPlugin(),
        BluetoothLabPlugin(),          // Merged: BLE GATT Explorer + BLE/iBeacon TX Simulator
        NetworkDiagnosticsPlugin(),    // Upgraded: DNS/TCP/TLS/HTTP/WoL/Sweep + Multi-File Speed Test
        MDNSInspectorPlugin(),         // Single source of truth (removed duplicate core LAN radar)

        // Optics, AR & Computational Imaging (5)
        LiDARARMeasurePlugin(),        // Merged: LiDAR 3D Room Mesh + AR Caliper/Area/Volume
        SpatialCapturePlugin(),        // Spatial Video + RoomPlan Floor Plans + Object Capture
        CameraScopesColorPlugin(),     // Merged: Video Scopes/Focus Peaking + CIE Lab Colorimeter
        VisionOCRBarcodePlugin(),      // Barcodes, OCR, Body Pose & Hand Pose
        PPGHeartRatePlugin(),

        // Acoustics & DSP Signal Processing (6)
        SignalGeneratorPlugin(),
        RoomRT60Plugin(),
        UltrasonicSonarPlugin(),
        DTMFModemPlugin(),
        SpatialMicMatrixPlugin(),
        AudioIntelligencePlugin(),     // SoundAnalysis + Speech Recognition + ShazamKit

        // Motion, Physics & Vehicle (3)
        VehicleGGTimerPlugin(),
        PhysicsLabPlugin(),
        HealthKitPlugin(),             // Read-only HealthKit gait/audio/Watch telemetry

        // Silicon, External I/O & System Integrations (7)
        USBExternalIOPlugin(),
        ScriptWorkbenchPlugin(),       // On-device Python / C / R IDE, debugger, plots & SensorLogs I/O
        TouchAndAuthPlugin(),          // Multitouch Inspector + Face ID (LocalAuthentication)
        SystemIntegrationsPlugin(),    // Merged: Live Activities + Action Button / Shortcuts Intents
        MultipeerArrayPlugin(),
        TelemetryStreamerPlugin(),
        AnomalyLoggerPlugin()
    ]

    private var pausedPassivePluginIDs: Set<String> = []

    func plugin(for id: String) -> (any InstrumentPlugin)? {
        plugins.first(where: { $0.id == id })
    }

    func pauseAll(rememberPassive: Bool = true, context: SharedSensorContext? = nil) {
        if rememberPassive {
            pausedPassivePluginIDs = Set(
                plugins
                    .filter { $0.isRunning && $0.shouldResumeAfterMasterPause }
                    .map(\.id)
            )
        }
        for plugin in plugins {
            plugin.pause()
            context?.setPluginActive(plugin.id, isActive: false)
        }
    }

    func resumeAll(context: SharedSensorContext? = nil) {
        let toRestore = pausedPassivePluginIDs
        pausedPassivePluginIDs.removeAll()
        for plugin in plugins where toRestore.contains(plugin.id) {
            plugin.resume()
            context?.setPluginActive(plugin.id, isActive: plugin.isRunning)
        }
    }

    func pauseForBackground(context: SharedSensorContext? = nil) {
        // Safely stop camera, torch, audio, and active foreground timers when leaving app.
        for plugin in plugins {
            plugin.pause()
            context?.setPluginActive(plugin.id, isActive: false)
        }
    }
}
